-- Fase 2b-3 · Resumen del mes (ESPECIFICACION §3.11) y aviso de cambios después del resumen (§3.7, §3.10; N-23).
-- Un solo cálculo en SQL para el job del día 25 (Fase 5), el portal (2c), la vista previa "Recordatorios" y los tests.

-- Turnos de un paciente en un mes local (cualquier día del mes en p_mes): las fechas no canceladas (series y extras;
-- confirmados, realizados y ausentes), el honorario de cada una, el honorario por turno si todos son iguales (si no,
-- null y va por fecha) y el total. Un feriado que le cuenta al profesional con la pregunta pendiente (o sin preguntar)
-- se incluye marcado: el turno sigue confirmado y el aviso posterior corrige (§3.11). Sin datos clínicos.
create function interno.resumen_mes(p_profesional_id uuid, p_paciente_id uuid, p_mes date)
returns jsonb
language sql
stable
set search_path = ''
as $$
  with base as (
    select p.zona_horaria as zona, pg_catalog.date_trunc('month', p_mes)::date as desde,
           (pg_catalog.date_trunc('month', p_mes) + interval '1 month')::date as hasta
    from public.profesionales p where p.id = p_profesional_id
  ),
  t as (
    select x.id, x.inicio, x.honorario, x.origen, (x.inicio at time zone b.zona)::date as fecha,
           interno.feriado_de(p_profesional_id, (x.inicio at time zone b.zona)::date) as feriado
    from base b
    join public.turnos x on x.paciente_id = p_paciente_id and x.profesional_id = p_profesional_id
    where x.estado in ('confirmado', 'realizado', 'ausente')
      and x.inicio >= (select i.inicio from interno.instante_local(b.desde, '00:00', b.zona) i)
      and x.inicio < (select i.inicio from interno.instante_local(b.hasta, '00:00', b.zona) i)
  )
  select pg_catalog.jsonb_build_object(
    'paciente_id', p_paciente_id,
    'mes', pg_catalog.to_char(p_mes, 'YYYY-MM'),
    'cantidad', (select pg_catalog.count(*) from t),
    'honorario_por_turno', (select case when pg_catalog.count(distinct t.honorario) = 1 then pg_catalog.min(t.honorario) end
                            from t),
    'total', (select coalesce(pg_catalog.sum(t.honorario), 0) from t),
    'fechas', (select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
                 'turno_id', t.id, 'inicio', t.inicio, 'honorario', t.honorario, 'origen', t.origen,
                 'feriado', t.feriado,
                 'feriado_pendiente', t.feriado is not null and not exists (
                   select 1 from public.respuestas_feriado r
                   where r.profesional_id = p_profesional_id and r.fecha = t.fecha
                     and r.respuesta in ('atiendo', 'no_atiendo'))
               ) order by t.inicio), '[]'::jsonb) from t)
  )
$$;
revoke execute on function interno.resumen_mes(uuid, uuid, date) from public, anon, authenticated;

-- Aviso de cambios cuando el resumen de ese mes ya salió (existe la notificación resumen_mensual:{paciente}:{AAAA-MM}).
-- Función común: la llama el trigger de turnos para extras nuevas, turnos movidos, cambios de honorario y turnos
-- cancelados por un cambio de plan, en el mes viejo y en el nuevo. Un paciente recibe un solo aviso por acción: si la
-- misma transacción ya le encoló cualquier aviso (el propio de mover, extra, honorario con aviso, cambio de plan,
-- borrar bloqueo, resolver conflicto o "No atiendo"), no encola nada. Dedupe por paciente, mes y día local: varias
-- ediciones sueltas el mismo día dan un solo aviso.
create function interno.avisar_cambio_resumen(p_profesional_id uuid, p_paciente_id uuid, p_mes date)
returns void
language plpgsql
set search_path = ''
as $$
declare
  v_mes text := pg_catalog.to_char(p_mes, 'YYYY-MM');
  v_zona text;
begin
  if not exists (select 1 from public.notificaciones n
                 where n.dedupe_key = 'resumen_mensual:' || p_paciente_id || ':' || v_mes)
     or exists (select 1 from public.notificaciones n
                where n.paciente_id = p_paciente_id and n.profesional_id = p_profesional_id
                  and n.destinatario = 'paciente' and n.creada_en = pg_catalog.now()
                  and n.dedupe_key not like 'resumen_mensual:%') then
    return;
  end if;
  select p.zona_horaria into v_zona from public.profesionales p where p.id = p_profesional_id;
  perform interno.encolar_aviso(
    p_profesional_id, p_paciente_id, null, 'cambio',
    'resumen_cambio:' || p_paciente_id || ':' || v_mes || ':' || (pg_catalog.now() at time zone v_zona)::date,
    'Cambió tu turno',
    'Hay cambios en tus turnos de '
      || (array['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre',
                'noviembre', 'diciembre'])[extract(month from p_mes)::integer]
      || '. Tocá para ver tus fechas.',
    (select i.inicio from interno.instante_local(
       (pg_catalog.date_trunc('month', p_mes) + interval '1 month')::date, '00:00', v_zona) i)
  );
end
$$;
revoke execute on function interno.avisar_cambio_resumen(uuid, uuid, date) from public, anon, authenticated;

create function interno.turnos_cambio_resumen()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_zona text;
begin
  if not (
    (tg_op = 'INSERT' and new.origen = 'extra' and new.estado = 'confirmado')
    or (tg_op = 'UPDATE' and (new.inicio is distinct from old.inicio or new.honorario is distinct from old.honorario
                              or (new.estado = 'cancelado_cambio_plan' and old.estado is distinct from new.estado)))
  ) then
    return null;
  end if;
  select p.zona_horaria into v_zona from public.profesionales p where p.id = new.profesional_id;
  perform interno.avisar_cambio_resumen(new.profesional_id, new.paciente_id, (new.inicio at time zone v_zona)::date);
  if tg_op = 'UPDATE' and pg_catalog.date_trunc('month', old.inicio at time zone v_zona)
                          <> pg_catalog.date_trunc('month', new.inicio at time zone v_zona) then
    perform interno.avisar_cambio_resumen(old.profesional_id, old.paciente_id, (old.inicio at time zone v_zona)::date);
  end if;
  return null;
end
$$;
revoke execute on function interno.turnos_cambio_resumen() from public, anon, authenticated;

-- Diferido al final de la transacción: así ve el aviso propio que la operación encola después de tocar el turno.
create constraint trigger turnos_cambio_resumen
after insert or update of inicio, estado, honorario on public.turnos
deferrable initially deferred
for each row execute function interno.turnos_cambio_resumen();

-- ---------- RPC de public ----------

-- El profesional ve el resumen de un paciente suyo (vista previa "Recordatorios"). p_mes: cualquier día del mes.
create function public.resumen_mes(p_paciente_id uuid, p_mes date)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_profesional uuid := interno.profesional_de_sesion('lectura');
begin
  if p_mes is null or not exists (select 1 from public.pacientes pa
                                  where pa.id = p_paciente_id and pa.profesional_id = v_profesional) then
    raise exception using errcode = '42501', message = 'sin_permiso';
  end if;
  return interno.resumen_mes(v_profesional, p_paciente_id, p_mes);
end
$$;

revoke execute on function public.resumen_mes(uuid, date) from public, anon;
grant execute on function public.resumen_mes(uuid, date) to authenticated;
