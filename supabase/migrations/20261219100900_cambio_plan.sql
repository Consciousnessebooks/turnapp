-- Fase 2b-2b · Cambio de sesiones por mes o de día y hora desde una fecha (ESPECIFICACION §3.3, §3.4, §3.7, §7.6; regla 7).
-- Mismo patrón que la 2b-2: núcleo en interno con la fecha de referencia (reloj simulado) y RPC security definer en public.
-- El "plan" de un paciente es el conjunto de sus series vigentes. Un cambio reemplaza todas desde p_desde, o solo una si
-- se da p_recurrencia_id ("Cambiar día y hora" de un horario fijo). nuevo_plan tiene el formato de las series del alta
-- ('[]' = "Sin horario fijo"), más 'ancla' opcional para elegir qué ocurrencias quedan (las opciones de la propuesta).

-- Series de un plan sin guardarlas: valida el jsonb y calcula ancla (la primera fecha de su día desde p_base, si no
-- viene) y ordinal (el de la ancla; la 5ª semana pasa a -1, §3.3). Cualquier dato faltante o fuera de rango: 22023
-- series_invalidas (así la propuesta, que no inserta, rechaza lo mismo que los CHECK de recurrencias).
create function interno.series_de_plan(p_plan jsonb, p_base date)
returns table (
  n integer, tipo text, dia_semana smallint, hora_local time, duracion_min smallint, ancla date,
  intervalo_semanas smallint, ordinal smallint, semanas smallint[]
)
language plpgsql
stable
set search_path = ''
as $$
#variable_conflict use_column
begin
  if pg_catalog.jsonb_typeof(p_plan) is distinct from 'array' or pg_catalog.jsonb_array_length(p_plan) > 10 or exists (
       select 1 from pg_catalog.jsonb_array_elements(p_plan) e
       where pg_catalog.jsonb_typeof(e) <> 'object'
          or e ->> 'tipo' is null or e ->> 'dia_semana' is null or e ->> 'hora_local' is null
          or e ->> 'tipo' not in ('cada_n_semanas', 'mensual_ordinal', 'semanas_del_mes')
          or (e ->> 'dia_semana')::integer not between 1 and 7
          or (e ->> 'tipo' = 'cada_n_semanas' and coalesce((e ->> 'intervalo_semanas')::integer, 0) not between 1 and 12)
          or (e ->> 'tipo' = 'semanas_del_mes' and pg_catalog.jsonb_typeof(e -> 'semanas') is distinct from 'array')
          or (e ->> 'tipo' = 'mensual_ordinal' and coalesce((e ->> 'ordinal')::integer, 1) not in (1, 2, 3, 4, -1))
          or (e ->> 'ancla' is not null and extract(isodow from (e ->> 'ancla')::date) <> (e ->> 'dia_semana')::integer)
          or exists (
            select 1 from pg_catalog.jsonb_object_keys(e) k
            where k not in ('tipo', 'dia_semana', 'hora_local', 'intervalo_semanas', 'ordinal', 'semanas', 'duracion_min',
                            'ancla')
          )) then
    raise exception using errcode = '22023', message = 'series_invalidas';
  end if;

  return query
    select a.n::integer, a.e ->> 'tipo', (a.e ->> 'dia_semana')::smallint, (a.e ->> 'hora_local')::time,
           (a.e ->> 'duracion_min')::smallint, x.ancla,
           case when a.e ->> 'tipo' = 'cada_n_semanas' then (a.e ->> 'intervalo_semanas')::smallint end,
           case when a.e ->> 'tipo' = 'mensual_ordinal' then coalesce(
             (a.e ->> 'ordinal')::smallint,
             case when (extract(day from x.ancla)::integer + 6) / 7 = 5 then -1
                  else (extract(day from x.ancla)::integer + 6) / 7 end::smallint
           ) end,
           case when a.e ->> 'tipo' = 'semanas_del_mes'
             then array(select pg_catalog.jsonb_array_elements_text(a.e -> 'semanas')::smallint) end
    from pg_catalog.jsonb_array_elements(p_plan) with ordinality as a (e, n)
    cross join lateral (
      select coalesce(
        (a.e ->> 'ancla')::date,
        p_base + (((a.e ->> 'dia_semana')::integer - extract(isodow from p_base)::integer + 7) % 7)
      ) as ancla
    ) as x
    order by a.n;
end
$$;
revoke execute on function interno.series_de_plan(jsonb, date) from public, anon, authenticated;

-- Contexto común de la propuesta y la aplicación: paciente del consultorio (42501) y activo, fecha desde (por defecto la
-- próxima sesión, interno.proxima_sesion; nunca antes de hoy) y series afectadas (vigentes en o después de desde).
-- nueva_desde (N-23): un cambio de plan nunca deja al paciente con dos sesiones de plan el mismo día. Si en desde queda
-- un turno activo de las series afectadas que no se cancela (ya empezó, realizado o ausente, o es una ocurrencia
-- anterior movida a ese día), la serie nueva arranca al día siguiente. Las viejas igual cierran en desde - 1 y el ancla
-- de la nueva se sigue calculando desde desde (la paridad cuenta ese día).
create function interno.contexto_cambio_plan(
  p_profesional_id uuid,
  p_paciente_id uuid,
  p_desde date,
  p_recurrencia_id uuid,
  p_zona text,
  p_referencia timestamptz,
  out desde date,
  out afectadas uuid[],
  out nueva_desde date
)
language plpgsql
stable
set search_path = ''
as $$
declare
  v_activo boolean;
  v_hoy date := (p_referencia at time zone p_zona)::date;
begin
  select pa.activo into v_activo from public.pacientes pa
  where pa.id = p_paciente_id and pa.profesional_id = p_profesional_id;
  if not found then
    raise exception using errcode = '42501', message = 'sin_permiso';
  end if;
  if not v_activo then
    raise exception using errcode = 'P0001', message = 'paciente_inactivo';
  end if;
  desde := coalesce(
    p_desde,
    (interno.proxima_sesion(p_profesional_id, p_paciente_id, p_referencia, p_zona) at time zone p_zona)::date,
    v_hoy
  );
  if desde < v_hoy then
    raise exception using errcode = '22023', message = 'fecha_pasada';
  end if;
  select coalesce(pg_catalog.array_agg(r.id order by r.creada, r.id), '{}'::uuid[]) into afectadas
  from public.recurrencias r
  where r.paciente_id = p_paciente_id and r.profesional_id = p_profesional_id
    and (r.vigente_hasta is null or r.vigente_hasta >= desde)
    and (p_recurrencia_id is null or r.id = p_recurrencia_id);
  if p_recurrencia_id is not null and pg_catalog.cardinality(afectadas) = 0 then
    raise exception using errcode = '42501', message = 'sin_permiso';
  end if;
  nueva_desde := desde + case when exists (
    select 1 from public.turnos t
    where t.recurrencia_id = any (afectadas) and t.profesional_id = p_profesional_id
      and t.estado in ('confirmado', 'realizado', 'ausente')
      and (t.inicio at time zone p_zona)::date = desde
      and (t.estado <> 'confirmado' or t.inicio < p_referencia or t.fecha_ocurrencia < desde)
  ) then 1 else 0 end;
end
$$;
revoke execute on function interno.contexto_cambio_plan(uuid, uuid, date, uuid, text, timestamptz)
  from public, anon, authenticated;

-- Propuesta (§3.7), solo lectura, entre desde y el horizonte (al menos 8 semanas):
--   bajas      → turnos confirmados (u ocurrencias todavía sin turno) de las series afectadas que se dan de baja;
--   nuevas     → ocurrencias del plan nuevo con estado 'libre', 'ocupado' (sin ningún dato del otro turno) o
--                'bloqueado'; las ocupadas traen el hueco libre más cercano de ese día (al subir, §3.7);
--   liberados  → horarios de las bajas que el plan nuevo no vuelve a usar;
--   opciones   → al bajar ("sentido": "baja"), qué ocurrencias quedan: para cada serie cada N semanas (N > 1), las N
--                anclas posibles con sus fechas; para "1ª y 3ª" / "2ª y 4ª", las dos combinaciones.
create function interno.proponer_cambio_plan(
  p_profesional_id uuid,
  p_paciente_id uuid,
  p_plan jsonb,
  p_desde date,
  p_recurrencia_id uuid,
  p_referencia timestamptz
)
returns jsonb
language plpgsql
stable
set search_path = ''
as $$
declare
  v_zona text;
  v_duracion smallint;
  v_ctx record;
  v_hasta date;
  v_bajas jsonb;
  v_viejas integer;
  v_nuevas_lista jsonb;
  v_nuevas integer;
  v_liberados jsonb;
  v_opciones jsonb := '[]'::jsonb;
begin
  select p.zona_horaria into v_zona from public.profesionales p where p.id = p_profesional_id and p.activo;
  if not found then
    raise exception using errcode = '42501', message = 'sin_permiso';
  end if;
  select c.desde, c.afectadas, c.nueva_desde into v_ctx
  from interno.contexto_cambio_plan(p_profesional_id, p_paciente_id, p_desde, p_recurrencia_id, v_zona, p_referencia) c;
  v_hasta := greatest(interno.horizonte_agenda(v_zona, p_referencia), v_ctx.desde + 56);
  select coalesce(pa.duracion_min, pr.duracion_min) into v_duracion
  from public.pacientes pa join public.profesionales pr on pr.id = pa.profesional_id where pa.id = p_paciente_id;

  select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object('fecha', v.fecha, 'inicio', v.inicio)
                                       order by v.inicio), '[]'::jsonb),
         pg_catalog.count(*)
    into v_bajas, v_viejas
  from (
    select o.fecha, coalesce(t.inicio, i.inicio) as inicio, coalesce(t.estado, 'confirmado') as estado
    from public.recurrencias r
    cross join lateral interno.ocurrencias(
      r.tipo, r.dia_semana, r.ancla, r.intervalo_semanas, r.ordinal, r.semanas, r.vigente_desde, r.vigente_hasta,
      v_ctx.desde, v_hasta) as o (fecha)
    cross join lateral interno.instante_local(o.fecha, r.hora_local, v_zona) as i
    left join public.turnos t on t.recurrencia_id = r.id and t.fecha_ocurrencia = o.fecha
    where r.id = any (v_ctx.afectadas)
  ) v
  where v.estado = 'confirmado' and v.inicio >= p_referencia;

  select coalesce(pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
           'serie', x.n, 'fecha', x.fecha, 'inicio', x.inicio, 'fin', x.fin, 'estado', x.estado,
           'hueco', case when x.estado = 'ocupado' then interno.proximo_hueco(
             p_profesional_id, x.inicio, extract(epoch from x.fin - x.inicio)::integer, v_zona, null) end
         ) order by x.inicio), '[]'::jsonb),
         pg_catalog.count(*)
    into v_nuevas_lista, v_nuevas
  from (
    select s.n, o.fecha, c.inicio, c.fin,
           case
             when exists (select 1 from public.bloqueos b
                          where b.profesional_id = p_profesional_id and b.inicio < c.fin and b.fin > c.inicio)
               then 'bloqueado'
             when exists (select 1 from public.turnos t
                          where t.profesional_id = p_profesional_id and t.estado in ('confirmado', 'realizado', 'ausente')
                            and t.inicio < c.fin and t.fin > c.inicio
                            and not coalesce(t.recurrencia_id = any (v_ctx.afectadas)
                                             and t.fecha_ocurrencia >= v_ctx.desde, false))
               then 'ocupado'
             else 'libre'
           end as estado
    from interno.series_de_plan(p_plan, v_ctx.desde) s
    cross join lateral interno.ocurrencias(
      s.tipo, s.dia_semana, s.ancla, s.intervalo_semanas, s.ordinal, s.semanas, v_ctx.nueva_desde, null,
      v_ctx.nueva_desde, v_hasta
    ) as o (fecha)
    cross join lateral interno.instante_local(o.fecha, s.hora_local, v_zona) as i
    cross join lateral (
      select i.inicio, i.inicio + pg_catalog.make_interval(mins => coalesce(s.duracion_min, v_duracion)) as fin
    ) as c
    where c.inicio >= p_referencia
  ) x;

  select coalesce(pg_catalog.jsonb_agg(b -> 'inicio'), '[]'::jsonb) into v_liberados
  from pg_catalog.jsonb_array_elements(v_bajas) b
  where not exists (select 1 from pg_catalog.jsonb_array_elements(v_nuevas_lista) x where x -> 'inicio' = b -> 'inicio');

  if v_nuevas < v_viejas then
    select coalesce(pg_catalog.jsonb_agg(op.opcion order by op.serie, op.orden), '[]'::jsonb) into v_opciones
    from (
      select s.n as serie, k as orden, pg_catalog.jsonb_build_object(
               'serie', s.n, 'ancla', s.ancla + 7 * k,
               'fechas', (select coalesce(pg_catalog.jsonb_agg(o.fecha order by o.fecha), '[]'::jsonb)
                          from interno.ocurrencias(s.tipo, s.dia_semana, s.ancla + 7 * k, s.intervalo_semanas, null, null,
                                                   v_ctx.nueva_desde, null, v_ctx.nueva_desde, v_hasta) as o (fecha))) as opcion
      from interno.series_de_plan(p_plan, v_ctx.desde) s
      cross join lateral pg_catalog.generate_series(0, s.intervalo_semanas - 1) as k
      where s.tipo = 'cada_n_semanas' and s.intervalo_semanas > 1
      union all
      select s.n, g.orden, pg_catalog.jsonb_build_object(
               'serie', s.n, 'semanas', pg_catalog.to_jsonb(g.semanas),
               'fechas', (select coalesce(pg_catalog.jsonb_agg(o.fecha order by o.fecha), '[]'::jsonb)
                          from interno.ocurrencias(s.tipo, s.dia_semana, s.ancla, null, null, g.semanas,
                                                   v_ctx.nueva_desde, null, v_ctx.nueva_desde, v_hasta) as o (fecha)))
      from interno.series_de_plan(p_plan, v_ctx.desde) s
      cross join (values (0, array[1, 3]::smallint[]), (1, array[2, 4]::smallint[])) as g (orden, semanas)
      where s.tipo = 'semanas_del_mes' and pg_catalog.cardinality(s.semanas) = 2
    ) op;
  end if;

  return pg_catalog.jsonb_build_object(
    'desde', v_ctx.desde, 'hasta', v_hasta,
    'sentido', case when v_nuevas < v_viejas then 'baja' when v_nuevas > v_viejas then 'sube' else 'igual' end,
    'bajas', v_bajas, 'nuevas', v_nuevas_lista, 'liberados', v_liberados, 'opciones', v_opciones
  );
end
$$;
revoke execute on function interno.proponer_cambio_plan(uuid, uuid, jsonb, date, uuid, timestamptz)
  from public, anon, authenticated;

-- Aplicación (§3.7), en una transacción con el lock:
--   cierra las series afectadas (vigente_hasta = desde - 1), marca 'cancelado_cambio_plan' sus turnos confirmados con
--   ocurrencia desde esa fecha que todavía no empezaron, resuelve sus conflictos abiertos desde esa fecha (N-21), crea
--   las series nuevas desde esa fecha y genera hasta el horizonte (los choques quedan en conflictos_agenda).
--   No toca el pasado ni las extras. Un solo aviso "Cambió tu turno" (nunca uno por turno) y la regla de cobertura.
create function interno.aplicar_cambio_plan(
  p_profesional_id uuid,
  p_paciente_id uuid,
  p_plan jsonb,
  p_desde date,
  p_recurrencia_id uuid,
  p_referencia timestamptz
)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_zona text := interno.abrir_operacion(p_profesional_id);
  v_ctx record;
  v_nuevas uuid[];
  v_cancelados integer := 0;
  v_series integer;
  v_conflictos integer;
  v_primer_cancelado timestamptz;
  v_primera timestamptz;
  v_antes jsonb;
  v_cobertura text;
  t record;
begin
  perform 1 from public.pacientes pa
  where pa.id = p_paciente_id and pa.profesional_id = p_profesional_id
  for update;
  select c.desde, c.afectadas, c.nueva_desde into v_ctx
  from interno.contexto_cambio_plan(p_profesional_id, p_paciente_id, p_desde, p_recurrencia_id, v_zona, p_referencia) c;
  -- Valida el plan antes de tocar nada.
  perform 1 from interno.series_de_plan(p_plan, v_ctx.desde);

  for t in
    select x.id, x.inicio from public.turnos x
    where x.recurrencia_id = any (v_ctx.afectadas) and x.profesional_id = p_profesional_id
      and x.fecha_ocurrencia >= v_ctx.desde and x.estado = 'confirmado' and x.inicio >= p_referencia
    order by x.inicio
    for update
  loop
    v_antes := interno.foto_turno(t.id);
    update public.turnos x set estado = 'cancelado_cambio_plan' where x.id = t.id;
    perform interno.evento_turno(t.id, p_profesional_id, 'cambio_plan', v_antes);
    v_cancelados := v_cancelados + 1;
    v_primer_cancelado := coalesce(v_primer_cancelado, t.inicio);
  end loop;

  update public.recurrencias r set vigente_hasta = greatest(v_ctx.desde - 1, r.vigente_desde - 1)
  where r.id = any (v_ctx.afectadas);
  get diagnostics v_series = row_count;

  update public.conflictos_agenda c set resuelto = p_referencia
  where c.recurrencia_id = any (v_ctx.afectadas) and c.fecha_ocurrencia >= v_ctx.desde and c.resuelto is null;
  get diagnostics v_conflictos = row_count;

  with nuevas as (
    insert into public.recurrencias (
      profesional_id, paciente_id, tipo, dia_semana, hora_local, duracion_min, ancla, intervalo_semanas, ordinal,
      semanas, vigente_desde
    )
    select p_profesional_id, p_paciente_id, s.tipo, s.dia_semana, s.hora_local, s.duracion_min, s.ancla,
           s.intervalo_semanas, s.ordinal, s.semanas, v_ctx.nueva_desde
    from interno.series_de_plan(p_plan, v_ctx.desde) s
    order by s.n
    returning id
  )
  select coalesce(pg_catalog.array_agg(n.id), '{}'::uuid[]) into v_nuevas from nuevas n;

  perform interno.generar_turnos_profesional(p_profesional_id, null, p_referencia);

  select pg_catalog.min(x.inicio) into v_primera
  from public.turnos x where x.recurrencia_id = any (v_nuevas) and x.estado = 'confirmado';

  perform interno.encolar_aviso(
    p_profesional_id, p_paciente_id, null, 'cambio', 'cambio:' || p_paciente_id || ':' || pg_catalog.gen_random_uuid(),
    'Cambió tu turno',
    case when v_primera is not null
      then 'Desde el ' || interno.texto_fecha_hora(v_primera, v_zona) || ' cambian tus turnos. Tocá para ver tus fechas.'
      else 'Desde el ' || interno.texto_fecha(v_ctx.desde) || ' no tenés turnos fijos. Tocá para ver tus fechas.' end,
    coalesce(least(v_primer_cancelado, v_primera), p_referencia + pg_catalog.make_interval(hours => 168))
  );
  v_cobertura := interno.aplicar_cobertura(
    p_profesional_id, p_paciente_id, null,
    'Cambiaste sus horarios fijos desde el ' || interno.texto_fecha(v_ctx.desde) || '.'
  );

  return pg_catalog.jsonb_build_object(
    'desde', v_ctx.desde, 'turnos_cancelados', v_cancelados, 'series_cerradas', v_series,
    'conflictos_resueltos', v_conflictos, 'series_nuevas', pg_catalog.to_jsonb(v_nuevas),
    'turnos_nuevos', (select pg_catalog.count(*) from public.turnos x where x.recurrencia_id = any (v_nuevas)),
    'conflictos', (select pg_catalog.count(*) from public.conflictos_agenda c
                   where c.recurrencia_id = any (v_nuevas) and c.resuelto is null),
    'cobertura', v_cobertura
  );
end
$$;
revoke execute on function interno.aplicar_cambio_plan(uuid, uuid, jsonb, date, uuid, timestamptz)
  from public, anon, authenticated;

-- ---------- RPC de public ----------

create function public.proponer_cambio_plan(
  p_paciente_id uuid,
  p_nuevo_plan jsonb,
  p_desde date default null,
  p_recurrencia_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_profesional uuid := interno.profesional_de_sesion('lectura');
begin
  return interno.proponer_cambio_plan(
    v_profesional, p_paciente_id, p_nuevo_plan, p_desde, p_recurrencia_id, pg_catalog.now()
  );
end
$$;

create function public.aplicar_cambio_plan(
  p_paciente_id uuid,
  p_nuevo_plan jsonb,
  p_desde date default null,
  p_recurrencia_id uuid default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_profesional uuid := interno.profesional_de_sesion('agenda');
begin
  return interno.aplicar_cambio_plan(
    v_profesional, p_paciente_id, p_nuevo_plan, p_desde, p_recurrencia_id, pg_catalog.now()
  );
end
$$;

revoke execute on function public.proponer_cambio_plan(uuid, jsonb, date, uuid) from public, anon;
revoke execute on function public.aplicar_cambio_plan(uuid, jsonb, date, uuid) from public, anon;
grant execute on function public.proponer_cambio_plan(uuid, jsonb, date, uuid) to authenticated;
grant execute on function public.aplicar_cambio_plan(uuid, jsonb, date, uuid) to authenticated;
