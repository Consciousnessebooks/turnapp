-- Fase 2c-3 · Token ics del calendario (ESPECIFICACION §6.4, §7.6; N-28).
-- El paciente lo pide desde el portal ("Suscribirme"): portal_token_ics revoca el ics anterior y crea uno nuevo
-- (32 bytes, solo el hash, origen 'ics'). La Edge Function calendario (Fase 3) lo valida con portal_ics y arma el .ics.
-- Las demás portal_* lo siguen rechazando (interno.acceso_portal solo acepta link y dispositivo) y "Reenviar acceso" lo
-- revoca junto con todo lo demás (interno.revocar_accesos sin acceso_id). Vence sin uso a los 180 días, igual que un
-- dispositivo (lo revoca la limpieza diaria).

-- Validación del token ics, solo lectura de la agenda (sin lock del consultorio). Misma falla única 28000. Marca
-- ultimo_uso como mucho una vez por hora (el calendario consulta seguido; evita una escritura por consulta).
create function interno.acceso_ics(p_token text, p_referencia timestamptz, out o_paciente uuid, out o_profesional uuid)
language plpgsql
set search_path = ''
as $$
declare
  v_acceso uuid;
  v_uso timestamptz;
begin
  if p_token is null or p_token !~ '^[A-Za-z0-9_-]{43}$' then
    raise exception using errcode = '28000', message = 'acceso_invalido';
  end if;
  select a.id, a.paciente_id, a.profesional_id, a.ultimo_uso into v_acceso, o_paciente, o_profesional, v_uso
  from public.paciente_accesos a
  join public.pacientes pa on pa.id = a.paciente_id and pa.profesional_id = a.profesional_id
  join public.profesionales pr on pr.id = a.profesional_id
  where a.token_hash = interno.hash_token(p_token)
    and a.revocado is null
    and a.origen = 'ics'
    and coalesce(a.ultimo_uso, a.creado) > p_referencia - interval '180 days'
    and pa.activo and pr.activo;
  if not found then
    raise exception using errcode = '28000', message = 'acceso_invalido';
  end if;
  if v_uso is null or v_uso <= p_referencia - interval '1 hour' then
    update public.paciente_accesos a set ultimo_uso = p_referencia where a.id = v_acceso and a.revocado is null;
  end if;
end
$$;
revoke execute on function interno.acceso_ics(text, timestamptz) from public, anon, authenticated;

-- Eventos mínimos del feed (§7.6): uid estable (id del turno), inicio, fin, estado ('confirmado' o 'cancelado') y
-- sequence (cantidad de eventos del turno: crece con cada cambio). Desde 31 días atrás, como máximo 400 (priorizando los
-- futuros), ordenados por inicio, sin los descartados por conflicto (N-23). Dirección solo si la modalidad del paciente no es virtual. Nunca nombre del
-- profesional, especialidad, honorario, notas ni datos del paciente.
create function interno.datos_ics(p_profesional_id uuid, p_paciente_id uuid, p_referencia timestamptz)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select pg_catalog.jsonb_build_object(
    'zona_horaria', pr.zona_horaria,
    'direccion', case when pa.modalidad is distinct from 'virtual' then pr.direccion end,
    'eventos', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
               'uid', x.id, 'inicio', x.inicio, 'fin', x.fin,
               'estado', case when x.estado in ('confirmado', 'realizado', 'ausente') then 'confirmado' else 'cancelado' end,
               'sequence', x.secuencia
             ) order by x.inicio)
      from (
        select t.id, t.inicio, t.fin, t.estado,
               (select pg_catalog.count(*) from public.turnos_eventos e
                where e.turno_id = t.id and e.profesional_id = t.profesional_id) as secuencia
        from public.turnos t
        where t.paciente_id = pa.id and t.profesional_id = pa.profesional_id
          and t.inicio >= p_referencia - interval '31 days'
          and not exists (select 1 from public.turnos_eventos e
                          where e.turno_id = t.id and e.profesional_id = t.profesional_id
                            and e.evento = 'conflicto_descartado')
        -- Con más de 400, primero los que no terminaron (del más próximo al más lejano), después los pasados del más
        -- reciente al más viejo: se caen primero los pasados más viejos, nunca un turno futuro antes que uno pasado.
        order by t.fin < p_referencia, case when t.fin >= p_referencia then t.inicio end, t.inicio desc
        limit 400
      ) x
    ), '[]'::jsonb)
  )
  from public.pacientes pa
  join public.profesionales pr on pr.id = pa.profesional_id
  where pa.id = p_paciente_id and pa.profesional_id = p_profesional_id
$$;
revoke execute on function interno.datos_ics(uuid, uuid, timestamptz) from public, anon, authenticated;

-- Emite (o rota) el token ics: con un token de link o dispositivo, revoca los ics vigentes del paciente y crea uno.
-- Cuenta como escritura del portal (§6.8). Devuelve el token una sola vez.
create function interno.emitir_ics(p_token text, p_referencia timestamptz)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_acceso record;
begin
  select * into v_acceso from interno.acceso_portal(p_token, true, p_referencia);
  update public.paciente_accesos a set revocado = p_referencia
  where a.paciente_id = v_acceso.o_paciente and a.profesional_id = v_acceso.o_profesional
    and a.origen = 'ics' and a.revocado is null;
  return pg_catalog.jsonb_build_object(
    'token', interno.crear_acceso(v_acceso.o_profesional, v_acceso.o_paciente, 'ics')
  );
end
$$;
revoke execute on function interno.emitir_ics(text, timestamptz) from public, anon, authenticated;

create function public.portal_token_ics(p_token text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  return interno.emitir_ics(p_token, pg_catalog.now());
end
$$;

create function public.portal_ics(p_token text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_acceso record;
begin
  select * into v_acceso from interno.acceso_ics(p_token, pg_catalog.now());
  return interno.datos_ics(v_acceso.o_profesional, v_acceso.o_paciente, pg_catalog.now());
end
$$;

revoke execute on function public.portal_token_ics(text) from public;
revoke execute on function public.portal_ics(text) from public;
grant execute on function public.portal_token_ics(text) to anon, authenticated, service_role;
grant execute on function public.portal_ics(text) to anon, authenticated, service_role;
