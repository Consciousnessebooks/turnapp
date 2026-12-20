-- Fase 2c-1 · Funciones del portal del paciente, vista previa del profesional y ping (ESPECIFICACION §4.6, §6.2,
-- §6.8, §7.2, §8; N-26). Validación del token en interno.acceso_portal (20261220100000).
-- Nada clínico ni notas ni especialidad (§6.5, CLAUDE.md regla 12). Los turnos con evento 'conflicto_descartado'
-- quedan fuera con el predicado de N-23.

-- Lo que ve el paciente (§4.6), igual para portal_ver y profesional_vista_portal. Turnos desde el primer día del mes
-- local anterior (navegación y "Total de {mes}") hasta el final del horizonte, como máximo 400. Estados activos y
-- cancelados por el paciente o el profesional (para que vea que no tiene que ir). cancelable = confirmado y faltan al
-- menos las horas de anticipación del profesional. Dirección solo si la modalidad no es virtual; el link de
-- videollamada solo si lo es.
create function interno.datos_portal(p_profesional_id uuid, p_paciente_id uuid, p_referencia timestamptz)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select pg_catalog.jsonb_build_object(
    'paciente', pg_catalog.jsonb_build_object(
      'nombre', pa.nombre, 'apellido', pa.apellido, 'telefono', pa.telefono, 'nombre_tutor', pa.nombre_tutor,
      'modalidad', pa.modalidad,
      'link_videollamada', case when pa.modalidad = 'virtual' then pa.link_videollamada end,
      'privacidad_versiones', coalesce((
        select pg_catalog.jsonb_agg(al.version order by al.aceptado)
        from public.aceptaciones_legales al
        where al.paciente_id = pa.id and al.profesional_id = pa.profesional_id and al.documento = 'aviso_paciente'
      ), '[]'::jsonb)
    ),
    'consultorio', pg_catalog.jsonb_build_object(
      'nombre_consultorio', pr.nombre_consultorio,
      'direccion', case when pa.modalidad is distinct from 'virtual' then pr.direccion end,
      'telefono', pr.telefono,
      'anticipacion_cancelacion_horas', pr.anticipacion_cancelacion_horas,
      'zona_horaria', pr.zona_horaria
    ),
    'ahora', p_referencia,
    'turnos', coalesce((
      select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
               'id', x.id, 'inicio', x.inicio, 'fin', x.fin, 'honorario', x.honorario, 'estado', x.estado,
               'cancelable', x.estado = 'confirmado'
                 and x.inicio - pg_catalog.make_interval(hours => pr.anticipacion_cancelacion_horas) >= p_referencia
             ) order by x.inicio)
      from (
        select t.id, t.inicio, t.fin, t.honorario, t.estado
        from public.turnos t
        where t.paciente_id = pa.id and t.profesional_id = pa.profesional_id
          and t.inicio >= (
            pg_catalog.date_trunc('month', (p_referencia at time zone pr.zona_horaria)::date - interval '1 month')
          )::date::timestamp at time zone pr.zona_horaria
          and t.estado in ('confirmado', 'realizado', 'ausente', 'cancelado_paciente', 'cancelado_profesional',
                           'cancelado_bloqueo', 'cancelado_cambio_plan')
          and not exists (select 1 from public.turnos_eventos e
                          where e.turno_id = t.id and e.profesional_id = t.profesional_id
                            and e.evento = 'conflicto_descartado')
        order by t.inicio
        limit 400
      ) x
    ), '[]'::jsonb)
  )
  from public.pacientes pa
  join public.profesionales pr on pr.id = pa.profesional_id
  where pa.id = p_paciente_id and pa.profesional_id = p_profesional_id
$$;
revoke execute on function interno.datos_portal(uuid, uuid, timestamptz) from public, anon, authenticated;

-- Cancelar desde el portal (§3.5, §3.14, §6.2): mismo lock y validaciones que cancelar_turno de la 2b-2, con actor
-- 'paciente', el acceso en el evento y la anticipación del profesional controlada acá. El profesional se entera por
-- una alerta in-app (con el apellido) y un aviso sin nombre del paciente (regla 12: la pantalla bloqueada).
--   42501 sin_permiso        → el turno no es de este paciente;
--   P0001 turno_no_confirmado → ya estaba cancelado o pasó;
--   P0001 fuera_de_plazo     → faltan menos horas que la anticipación (DETAIL = horas).
create function interno.cancelar_portal(p_token text, p_turno_id uuid, p_referencia timestamptz)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_acceso record;
  v_zona text;
  v_turno public.turnos%rowtype;
  v_horas smallint;
  v_apellido text;
  v_antes jsonb;
  v_cuando text;
begin
  select * into v_acceso from interno.acceso_portal(p_token, true, p_referencia);
  v_zona := interno.abrir_operacion(v_acceso.o_profesional);

  select t.* into v_turno from public.turnos t
  where t.id = p_turno_id and t.profesional_id = v_acceso.o_profesional and t.paciente_id = v_acceso.o_paciente
  for update;
  if not found then
    raise exception using errcode = '42501', message = 'sin_permiso';
  end if;
  if v_turno.estado <> 'confirmado' or v_turno.inicio < p_referencia then
    raise exception using errcode = 'P0001', message = 'turno_no_confirmado';
  end if;
  select pr.anticipacion_cancelacion_horas into v_horas from public.profesionales pr where pr.id = v_acceso.o_profesional;
  if v_turno.inicio - pg_catalog.make_interval(hours => v_horas) < p_referencia then
    raise exception using errcode = 'P0001', message = 'fuera_de_plazo', detail = v_horas::text;
  end if;

  v_antes := interno.foto_turno(p_turno_id);
  update public.turnos t set estado = 'cancelado_paciente' where t.id = p_turno_id;
  insert into public.turnos_eventos (turno_id, profesional_id, actor, acceso_id, evento, antes, despues)
  values (p_turno_id, v_acceso.o_profesional, 'paciente', v_acceso.o_acceso, 'cancelado_paciente', v_antes,
          interno.foto_turno(p_turno_id));

  v_cuando := interno.texto_fecha_hora(v_turno.inicio, v_zona);
  select pa.apellido into v_apellido from public.pacientes pa where pa.id = v_acceso.o_paciente;
  insert into public.alertas (profesional_id, paciente_id, turno_id, tipo, titulo, detalle)
  values (v_acceso.o_profesional, v_acceso.o_paciente, p_turno_id, 'cancelacion',
          pg_catalog.left(v_apellido || ' canceló su turno', 120),
          'Turno del ' || v_cuando || '. Quedó libre ese horario.');
  insert into public.notificaciones (
    profesional_id, paciente_id, turno_id, destinatario, tipo, dedupe_key, titulo, cuerpo, prioridad, expira_en
  ) values (
    v_acceso.o_profesional, v_acceso.o_paciente, p_turno_id, 'profesional', 'cancelacion_paciente',
    'cancelacion_paciente:' || p_turno_id, 'Turno cancelado',
    pg_catalog.left('Un paciente canceló el turno del ' || v_cuando || '.', 120), 1, v_turno.inicio
  )
  on conflict (dedupe_key) do nothing;

  return pg_catalog.jsonb_build_object('turno_id', p_turno_id, 'estado', 'cancelado_paciente');
end
$$;
revoke execute on function interno.cancelar_portal(text, uuid, timestamptz) from public, anon, authenticated;

-- Cambio de teléfono desde el portal (§6.2): E.164 (el cliente normaliza con normalizarCelularAR); guarda el anterior
-- con fecha y alerta al profesional sin datos clínicos. El mismo número no cambia nada. 22023 telefono_invalido.
create function interno.editar_telefono_portal(p_token text, p_telefono text, p_referencia timestamptz)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_acceso record;
  v_anterior text;
  v_apellido text;
begin
  select * into v_acceso from interno.acceso_portal(p_token, true, p_referencia);
  if p_telefono is null or p_telefono !~ '^\+[1-9][0-9]{7,14}$' then
    raise exception using errcode = '22023', message = 'telefono_invalido';
  end if;
  select pa.telefono, pa.apellido into v_anterior, v_apellido from public.pacientes pa
  where pa.id = v_acceso.o_paciente and pa.profesional_id = v_acceso.o_profesional
  for update;
  if v_anterior is not distinct from p_telefono then
    return pg_catalog.jsonb_build_object('telefono', p_telefono, 'cambiado', false);
  end if;

  update public.pacientes pa
  set telefono_anterior = v_anterior, telefono_cambiado = p_referencia, telefono = p_telefono
  where pa.id = v_acceso.o_paciente and pa.profesional_id = v_acceso.o_profesional;
  insert into public.alertas (profesional_id, paciente_id, tipo, titulo)
  values (v_acceso.o_profesional, v_acceso.o_paciente, 'telefono',
          pg_catalog.left(v_apellido || ' cambió su teléfono de ' || coalesce(v_anterior, '(sin teléfono)')
                          || ' a ' || p_telefono, 120));
  return pg_catalog.jsonb_build_object('telefono', p_telefono, 'cambiado', true);
end
$$;
revoke execute on function interno.editar_telefono_portal(text, text, timestamptz) from public, anon, authenticated;

-- ---------- RPC de public: portal (anon) ----------

create function public.portal_ver(p_token text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_acceso record;
begin
  select * into v_acceso from interno.acceso_portal(p_token, false, pg_catalog.now());
  return interno.datos_portal(v_acceso.o_profesional, v_acceso.o_paciente, pg_catalog.now());
end
$$;

create function public.portal_cancelar(p_token text, p_turno_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  return interno.cancelar_portal(p_token, p_turno_id, pg_catalog.now());
end
$$;

create function public.portal_editar_telefono(p_token text, p_telefono text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  return interno.editar_telefono_portal(p_token, p_telefono, pg_catalog.now());
end
$$;

-- Aviso de privacidad del paciente (§4.6): "Entendido" registra fecha y versión. Idempotente por la clave única.
-- 22023 version_invalida.
create function public.portal_registrar_privacidad(p_token text, p_version text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_acceso record;
begin
  select * into v_acceso from interno.acceso_portal(p_token, true, pg_catalog.now());
  if p_version is null or p_version !~ '^[0-9A-Za-z._-]{1,20}$' then
    raise exception using errcode = '22023', message = 'version_invalida';
  end if;
  insert into public.aceptaciones_legales (profesional_id, paciente_id, documento, version)
  values (v_acceso.o_profesional, v_acceso.o_paciente, 'aviso_paciente', p_version)
  on conflict on constraint aceptaciones_legales_unica do nothing;
end
$$;

-- "Salir de este dispositivo" (§4.6): revoca ese acceso y sus suscripciones. Escritura (con el lock del consultorio)
-- que no cuenta para el límite: salir siempre tiene que poder hacerse.
create function public.portal_salir(p_token text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_acceso record;
begin
  select * into v_acceso from interno.acceso_portal(p_token, true, pg_catalog.now(), false);
  perform interno.revocar_accesos(v_acceso.o_profesional, v_acceso.o_paciente, v_acceso.o_acceso, pg_catalog.now());
end
$$;

revoke execute on function public.portal_ver(text) from public;
revoke execute on function public.portal_cancelar(text, uuid) from public;
revoke execute on function public.portal_editar_telefono(text, text) from public;
revoke execute on function public.portal_registrar_privacidad(text, text) from public;
revoke execute on function public.portal_salir(text) from public;
grant execute on function public.portal_ver(text) to anon, authenticated;
grant execute on function public.portal_cancelar(text, uuid) to anon, authenticated;
grant execute on function public.portal_editar_telefono(text, text) to anon, authenticated;
grant execute on function public.portal_registrar_privacidad(text, text) to anon, authenticated;
grant execute on function public.portal_salir(text) to anon, authenticated;

-- ---------- Vista previa del profesional y ping ----------

-- Vista previa (§6.2): solo un paciente propio, solo lectura, nunca usa ni regenera tokens. Cuenta como 'lectura'.
create function public.profesional_vista_portal(p_paciente_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_profesional uuid := interno.profesional_de_sesion('lectura');
  v_datos jsonb := interno.datos_portal(v_profesional, p_paciente_id, pg_catalog.now());
begin
  if v_datos is null then
    raise exception using errcode = '42501', message = 'sin_permiso';
  end if;
  return v_datos;
end
$$;
revoke execute on function public.profesional_vista_portal(uuid) from public, anon;
grant execute on function public.profesional_vista_portal(uuid) to authenticated;

-- ping (§5, §7.2): la base responde. Sin datos salvo version_minima (interno.plataforma).
create function public.ping()
returns jsonb
language sql
stable
security definer
set search_path = ''
as $$
  select pg_catalog.jsonb_build_object('ok', true, 'version_minima', p.version_minima)
  from interno.plataforma p
  where p.id
$$;
revoke execute on function public.ping() from public;
grant execute on function public.ping() to anon, authenticated;
