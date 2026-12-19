-- Fase 2b-2 · Alta con series, baja y reactivación de pacientes (ESPECIFICACION §3.2, §3.3, §3.4, §6.5, §7.4).
-- La baja pasa a ser solo por función (N-21: un update directo de activo dejaba los turnos futuros ya generados):
-- authenticated pierde UPDATE sobre pacientes.activo y reactiva con public.reactivar_paciente, que respeta el trigger
-- de límite del plan. El alta directa (insert) sigue permitida para el alta sin series; con series va por función.

-- Alta con una o más series (§3.2, §3.4) y la primera sesión.
--   p_paciente: {apellido, nombre, telefono, email, nombre_tutor, telefono_tutor, honorario, duracion_min, modalidad,
--               link_videollamada}; honorario por defecto, el del profesional.
--   p_series:   [{tipo, dia_semana, hora_local, intervalo_semanas, ordinal, semanas, duracion_min}], hasta 10; tipo,
--               dia_semana y hora_local obligatorios (si no, 22023 series_invalidas);
--               '[]' = "Sin horario fijo". Sin ordinal, mensual_ordinal toma el de la primera fecha de su día
--               (la 5ª semana pasa a -1, "el último", §3.3).
--   p_primera / p_primera_hora: la primera sesión. Siempre se agenda en esa fecha (§3.2): si encaja en el patrón de una
--               serie (a esa hora, o a la de la serie si no se da hora) es su ocurrencia; si no, queda como extra (a
--               p_primera_hora o a la hora de la primera serie) y las series arrancan en la próxima ocurrencia.
--               Un choque, un bloqueo o una fecha pasada rechazan el alta entera (validar_horario).
--   Ancla de cada serie: la primera fecha de su día desde la primera sesión (o desde hoy si no hay). Para cada_n_semanas
--   es la paridad (§3.3, "cada 14 días desde la primera sesión").
-- Después genera hasta el horizonte (los choques de las ocurrencias siguientes quedan en conflictos_agenda).
create function interno.alta_paciente(
  p_profesional_id uuid,
  p_paciente jsonb,
  p_series jsonb,
  p_primera date,
  p_primera_hora time,
  p_referencia timestamptz
)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_zona text := interno.abrir_operacion(p_profesional_id);
  v_series jsonb := coalesce(p_series, '[]'::jsonb);
  v_hoy date := (p_referencia at time zone v_zona)::date;
  v_base date;
  v_paciente uuid;
  v_ids uuid[] := '{}'::uuid[];
  v_id uuid;
  v_ancla date;
  v_serie public.recurrencias%rowtype;
  v_encaja uuid;
  v_hora time;
  v_duracion smallint;
  v_inicio timestamptz;
  v_fin timestamptz;
  v_ajustado boolean;
  v_turno uuid;
  s jsonb;
begin
  if pg_catalog.jsonb_typeof(p_paciente) is distinct from 'object' or exists (
       select 1 from pg_catalog.jsonb_object_keys(p_paciente) k
       where k not in ('apellido', 'nombre', 'telefono', 'email', 'nombre_tutor', 'telefono_tutor', 'honorario',
                       'duracion_min', 'modalidad', 'link_videollamada')) then
    raise exception using errcode = '22023', message = 'paciente_invalido';
  end if;
  if pg_catalog.jsonb_typeof(v_series) <> 'array' or pg_catalog.jsonb_array_length(v_series) > 10 or exists (
       select 1 from pg_catalog.jsonb_array_elements(v_series) e
       where pg_catalog.jsonb_typeof(e) <> 'object'
         or e ->> 'tipo' is null or e ->> 'dia_semana' is null or e ->> 'hora_local' is null
         or exists (
         select 1 from pg_catalog.jsonb_object_keys(e) k
         where k not in ('tipo', 'dia_semana', 'hora_local', 'intervalo_semanas', 'ordinal', 'semanas', 'duracion_min')
       )) then
    raise exception using errcode = '22023', message = 'series_invalidas';
  end if;
  if p_primera < v_hoy then
    raise exception using errcode = '22023', message = 'fecha_pasada';
  end if;
  v_base := coalesce(p_primera, v_hoy);

  -- El trigger de límite del plan corre en este insert (P0001 limite_plan).
  insert into public.pacientes (
    profesional_id, apellido, nombre, telefono, email, nombre_tutor, telefono_tutor, honorario, duracion_min, modalidad,
    link_videollamada
  )
  select p_profesional_id, p_paciente ->> 'apellido', p_paciente ->> 'nombre', p_paciente ->> 'telefono',
         p_paciente ->> 'email', p_paciente ->> 'nombre_tutor', p_paciente ->> 'telefono_tutor',
         coalesce((p_paciente ->> 'honorario')::numeric, pr.honorario), (p_paciente ->> 'duracion_min')::smallint,
         p_paciente ->> 'modalidad', p_paciente ->> 'link_videollamada'
  from public.profesionales pr where pr.id = p_profesional_id
  returning id into v_paciente;

  for s in select e from pg_catalog.jsonb_array_elements(v_series) with ordinality as a (e, n) order by a.n loop
    v_ancla := v_base + (((s ->> 'dia_semana')::integer - extract(isodow from v_base)::integer + 7) % 7);
    insert into public.recurrencias (
      profesional_id, paciente_id, tipo, dia_semana, hora_local, duracion_min, ancla, intervalo_semanas, ordinal,
      semanas, vigente_desde
    ) values (
      p_profesional_id, v_paciente, s ->> 'tipo', (s ->> 'dia_semana')::smallint, (s ->> 'hora_local')::time,
      (s ->> 'duracion_min')::smallint, v_ancla, (s ->> 'intervalo_semanas')::smallint,
      case when s ->> 'tipo' = 'mensual_ordinal' then coalesce(
        (s ->> 'ordinal')::smallint,
        case when (extract(day from v_ancla)::integer + 6) / 7 = 5 then -1
             else ((extract(day from v_ancla)::integer + 6) / 7)::smallint end
      ) end,
      case when pg_catalog.jsonb_typeof(s -> 'semanas') = 'array'
        then array(select pg_catalog.jsonb_array_elements_text(s -> 'semanas')::smallint) end,
      v_base
    )
    returning id into v_id;
    v_ids := v_ids || v_id;
  end loop;

  if p_primera is not null then
    -- ¿Encaja en alguna serie (en orden), a la hora pedida o a la suya?
    foreach v_id in array v_ids loop
      select r.* into v_serie from public.recurrencias r where r.id = v_id;
      if (p_primera_hora is null or p_primera_hora = v_serie.hora_local) and exists (
           select 1 from interno.ocurrencias(
             v_serie.tipo, v_serie.dia_semana, v_serie.ancla, v_serie.intervalo_semanas, v_serie.ordinal,
             v_serie.semanas, v_serie.vigente_desde, v_serie.vigente_hasta, p_primera, p_primera)) then
        v_encaja := v_id;
        exit;
      end if;
    end loop;

    if v_encaja is not null then
      select r.* into v_serie from public.recurrencias r where r.id = v_encaja;
      v_hora := v_serie.hora_local;
    else
      select r.* into v_serie from public.recurrencias r where r.id = v_ids[1];
      v_hora := coalesce(p_primera_hora, v_serie.hora_local);
      if v_hora is null then
        raise exception using errcode = '22023', message = 'hora_requerida';
      end if;
      update public.recurrencias r set vigente_desde = p_primera + 1 where r.id = any (v_ids);
    end if;

    select coalesce(v_serie.duracion_min, pa.duracion_min, pr.duracion_min) into v_duracion
    from public.pacientes pa join public.profesionales pr on pr.id = pa.profesional_id
    where pa.id = v_paciente;
    select i.inicio, i.ajustado_dst into v_inicio, v_ajustado
    from interno.instante_local(p_primera, v_hora, v_zona) i;
    v_fin := v_inicio + pg_catalog.make_interval(mins => v_duracion);
    perform interno.validar_horario(p_profesional_id, v_inicio, v_fin, v_zona, null, p_referencia);

    insert into public.turnos (
      profesional_id, paciente_id, recurrencia_id, fecha_ocurrencia, origen, inicio, fin, honorario, ajustado_dst
    )
    select p_profesional_id, v_paciente, v_encaja, case when v_encaja is not null then p_primera end,
           case when v_encaja is not null then 'serie' else 'extra' end, v_inicio, v_fin, pa.honorario, v_ajustado
    from public.pacientes pa where pa.id = v_paciente
    returning id into v_turno;
    perform interno.evento_turno(v_turno, p_profesional_id, 'primera_sesion', null);
  end if;

  perform interno.generar_turnos_profesional(p_profesional_id, null, p_referencia);

  return pg_catalog.jsonb_build_object(
    'paciente_id', v_paciente,
    'primera_turno_id', v_turno,
    'primera_como_extra', p_primera is not null and v_encaja is null,
    'turnos', (select pg_catalog.count(*) from public.turnos t
               where t.paciente_id = v_paciente and t.profesional_id = p_profesional_id),
    'conflictos', (select pg_catalog.count(*) from public.conflictos_agenda c
                   where c.paciente_id = v_paciente and c.profesional_id = p_profesional_id and c.resuelto is null)
  );
end
$$;
revoke execute on function interno.alta_paciente(uuid, jsonb, jsonb, date, time, timestamptz)
  from public, anon, authenticated;

-- Baja (§6.5): activo = false, cancela los turnos confirmados que todavía no empezaron ('cancelado_profesional', §3.14:
-- la baja la decide el profesional), cierra sus series el día anterior a hoy, marca resueltos sus conflictos abiertos
-- (N-21) y borra sus suscripciones a avisos (§7.4). Sin aviso al paciente. Idempotente.
create function interno.baja_paciente(p_profesional_id uuid, p_paciente_id uuid, p_referencia timestamptz)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_zona text := interno.abrir_operacion(p_profesional_id);
  v_hoy date := (p_referencia at time zone v_zona)::date;
  v_activo boolean;
  v_turnos integer := 0;
  v_series integer;
  v_conflictos integer;
  v_antes jsonb;
  t record;
begin
  select pa.activo into v_activo from public.pacientes pa
  where pa.id = p_paciente_id and pa.profesional_id = p_profesional_id
  for update;
  if not found then
    raise exception using errcode = '42501', message = 'sin_permiso';
  end if;

  update public.pacientes pa set activo = false where pa.id = p_paciente_id and pa.activo;

  for t in
    select x.id from public.turnos x
    where x.paciente_id = p_paciente_id and x.profesional_id = p_profesional_id
      and x.estado = 'confirmado' and x.inicio >= p_referencia
    order by x.inicio
    for update
  loop
    v_antes := interno.foto_turno(t.id);
    update public.turnos x set estado = 'cancelado_profesional' where x.id = t.id;
    perform interno.evento_turno(t.id, p_profesional_id, 'baja_paciente', v_antes);
    v_turnos := v_turnos + 1;
  end loop;

  update public.recurrencias r set vigente_hasta = greatest(v_hoy - 1, r.vigente_desde - 1)
  where r.paciente_id = p_paciente_id and r.profesional_id = p_profesional_id
    and (r.vigente_hasta is null or r.vigente_hasta > greatest(v_hoy - 1, r.vigente_desde - 1));
  get diagnostics v_series = row_count;

  update public.conflictos_agenda c set resuelto = p_referencia
  where c.paciente_id = p_paciente_id and c.profesional_id = p_profesional_id and c.resuelto is null;
  get diagnostics v_conflictos = row_count;

  delete from public.suscripciones_push s where s.paciente_id = p_paciente_id and s.profesional_id = p_profesional_id;

  return pg_catalog.jsonb_build_object(
    'paciente_id', p_paciente_id, 'turnos_cancelados', v_turnos, 'series_cerradas', v_series,
    'conflictos_resueltos', v_conflictos, 'ya_estaba_de_baja', not v_activo
  );
end
$$;
revoke execute on function interno.baja_paciente(uuid, uuid, timestamptz) from public, anon, authenticated;

-- Reactivación: solo activo = true, con el trigger de límite del plan. Sus series quedaron cerradas en la baja: los
-- horarios fijos nuevos llegan con el cambio de plan (2b-2b); mientras tanto queda "sin horario fijo".
create function interno.reactivar_paciente(p_profesional_id uuid, p_paciente_id uuid)
returns void
language plpgsql
set search_path = ''
as $$
begin
  perform interno.abrir_operacion(p_profesional_id);
  perform 1 from public.pacientes pa
  where pa.id = p_paciente_id and pa.profesional_id = p_profesional_id
  for update;
  if not found then
    raise exception using errcode = '42501', message = 'sin_permiso';
  end if;
  update public.pacientes pa set activo = true where pa.id = p_paciente_id and not pa.activo;
end
$$;
revoke execute on function interno.reactivar_paciente(uuid, uuid) from public, anon, authenticated;

-- ---------- RPC de public ----------

create function public.alta_paciente(
  p_paciente jsonb,
  p_series jsonb default '[]'::jsonb,
  p_primera date default null,
  p_primera_hora time default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_profesional uuid := interno.profesional_de_sesion('agenda');
begin
  return interno.alta_paciente(v_profesional, p_paciente, p_series, p_primera, p_primera_hora, pg_catalog.now());
end
$$;

create function public.dar_de_baja_paciente(p_paciente_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_profesional uuid := interno.profesional_de_sesion('agenda');
begin
  return interno.baja_paciente(v_profesional, p_paciente_id, pg_catalog.now());
end
$$;

create function public.reactivar_paciente(p_paciente_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_profesional uuid := interno.profesional_de_sesion('agenda');
begin
  perform interno.reactivar_paciente(v_profesional, p_paciente_id);
end
$$;

revoke execute on function public.alta_paciente(jsonb, jsonb, date, time) from public, anon;
revoke execute on function public.dar_de_baja_paciente(uuid) from public, anon;
revoke execute on function public.reactivar_paciente(uuid) from public, anon;
grant execute on function public.alta_paciente(jsonb, jsonb, date, time) to authenticated;
grant execute on function public.dar_de_baja_paciente(uuid) to authenticated;
grant execute on function public.reactivar_paciente(uuid) to authenticated;

-- activo y honorario dejan de ser editables directo (columnas protegidas, §6.3): baja y reactivación solo por las
-- funciones de arriba; el honorario, por public.cambiar_honorario (desde una fecha, §3.10), para que los turnos
-- futuros no queden con un valor distinto del paciente.
revoke update (activo, honorario) on public.pacientes from authenticated;
