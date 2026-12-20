-- Fase 2b-3 · Horario de atención (ESPECIFICACION §3.12). Expandir: horarios_atencion (2a) pasa a ser la fuente del
-- horario por día con varios rangos. Sirve para sugerir huecos; nunca impide agendar fuera (solo avisa).

-- Reconciliación con el esquema anterior (§3.13): si existe legado.profesionales con dias_laborales, horario_inicio y
-- horario_fin, copia un rango por día a los profesionales que existen en public con el mismo id y todavía no tienen
-- horario. El día 0 (domingo en el esquema anterior) pasa a 7 (ISO). En un entorno limpio no hace nada.
do $$
begin
  if pg_catalog.to_regclass('legado.profesionales') is not null
     and (select pg_catalog.count(*) from pg_catalog.pg_attribute a
          where a.attrelid = pg_catalog.to_regclass('legado.profesionales') and not a.attisdropped
            and a.attname in ('dias_laborales', 'horario_inicio', 'horario_fin')) = 3 then
    execute $q$
      insert into public.horarios_atencion (profesional_id, dia_semana, desde, hasta)
      select distinct p.id, case when d.dia = 0 then 7 else d.dia end, l.horario_inicio, l.horario_fin
      from legado.profesionales l
      join public.profesionales p on p.id = l.id
      cross join lateral pg_catalog.unnest(l.dias_laborales) as d (dia)
      where l.horario_inicio is not null and l.horario_fin is not null and l.horario_inicio < l.horario_fin
        and d.dia between 0 and 7
        and not exists (select 1 from public.horarios_atencion h where h.profesional_id = p.id)
      on conflict (profesional_id, dia_semana, desde) do nothing
    $q$;
  end if;
end
$$;

-- Rangos de atención de un día local en instantes. Sin ninguna fila de horario: p_por_defecto decide (true = lunes a
-- viernes de 8:00 a 18:00, los valores por defecto del esquema anterior; false = el día entero).
create function interno.rangos_atencion(p_profesional_id uuid, p_fecha date, p_zona text, p_por_defecto boolean)
returns table (inicio timestamptz, fin timestamptz)
language sql
stable
set search_path = ''
as $$
  select a.inicio, b.inicio
  from public.horarios_atencion h
  cross join lateral interno.instante_local(p_fecha, h.desde, p_zona) a
  cross join lateral interno.instante_local(p_fecha, h.hasta, p_zona) b
  where h.profesional_id = p_profesional_id and h.dia_semana = extract(isodow from p_fecha)
  union all
  select a.inicio, b.inicio
  from interno.instante_local(p_fecha, case when p_por_defecto then '08:00'::time else '00:00'::time end, p_zona) a
  cross join lateral interno.instante_local(case when p_por_defecto then p_fecha else p_fecha + 1 end,
                                            case when p_por_defecto then '18:00'::time else '00:00'::time end, p_zona) b
  where not exists (select 1 from public.horarios_atencion h where h.profesional_id = p_profesional_id)
    and (not p_por_defecto or extract(isodow from p_fecha) between 1 and 5)
  order by 1
$$;
revoke execute on function interno.rangos_atencion(uuid, date, text, boolean) from public, anon, authenticated;

-- Primer hueco libre en [p_desde, p_hasta] para p_segundos: salta turnos activos y bloqueos. null = no hay.
create function interno.hueco_en_rango(
  p_profesional_id uuid, p_desde timestamptz, p_hasta timestamptz, p_segundos integer, p_excluir uuid
)
returns timestamptz
language plpgsql
stable
set search_path = ''
as $$
declare
  v_inicio timestamptz := p_desde;
  v_fin timestamptz;
  v_salto timestamptz;
begin
  for v_paso in 1 .. 200 loop
    v_fin := v_inicio + pg_catalog.make_interval(secs => p_segundos);
    exit when v_fin > p_hasta;
    select pg_catalog.max(x.fin) into v_salto
    from (
      select t.fin from public.turnos t
      where t.profesional_id = p_profesional_id and t.estado in ('confirmado', 'realizado', 'ausente')
        and t.inicio < v_fin and t.fin > v_inicio and t.id is distinct from p_excluir
      union all
      select b.fin from public.bloqueos b
      where b.profesional_id = p_profesional_id and b.inicio < v_fin and b.fin > v_inicio
    ) x;
    if v_salto is null then
      return v_inicio;
    end if;
    v_inicio := v_salto;
  end loop;
  return null;
end
$$;
revoke execute on function interno.hueco_en_rango(uuid, timestamptz, timestamptz, integer, uuid)
  from public, anon, authenticated;

-- Próximo hueco del mismo día local (§3.5), ahora dentro del horario de atención de ese día si el profesional lo cargó
-- (§3.12). Sin horario cargado, el día entero como antes. Misma firma: lo usan validar_horario y la propuesta de cambio
-- de plan.
create or replace function interno.proximo_hueco(
  p_profesional_id uuid,
  p_desde timestamptz,
  p_segundos integer,
  p_zona text,
  p_excluir uuid
)
returns timestamptz
language plpgsql
stable
set search_path = ''
as $$
declare
  v_rango record;
  v_hueco timestamptz;
begin
  for v_rango in
    select r.inicio, r.fin
    from interno.rangos_atencion(p_profesional_id, (p_desde at time zone p_zona)::date, p_zona, false) r
    where r.fin > p_desde
  loop
    v_hueco := interno.hueco_en_rango(p_profesional_id, greatest(v_rango.inicio, p_desde), v_rango.fin, p_segundos,
                                      p_excluir);
    if v_hueco is not null then
      return v_hueco;
    end if;
  end loop;
  return null;
end
$$;

-- Próximos p_cantidad huecos desde p_desde, en ese día y los siguientes (hasta p_dias), dentro del horario de atención
-- (sin horario cargado: lunes a viernes de 8:00 a 18:00). Huecos que no se superponen entre sí.
create function interno.proximos_huecos(
  p_profesional_id uuid, p_desde timestamptz, p_segundos integer, p_zona text, p_excluir uuid, p_cantidad integer,
  p_dias integer
)
returns setof timestamptz
language plpgsql
stable
set search_path = ''
as $$
declare
  v_dia date := (p_desde at time zone p_zona)::date;
  v_rango record;
  v_hueco timestamptz;
  v_desde timestamptz;
  v_n integer := 0;
begin
  for v_d in 0 .. p_dias loop
    for v_rango in
      select r.inicio, r.fin from interno.rangos_atencion(p_profesional_id, v_dia + v_d, p_zona, true) r
      where r.fin > p_desde
    loop
      v_desde := greatest(v_rango.inicio, p_desde);
      loop
        v_hueco := interno.hueco_en_rango(p_profesional_id, v_desde, v_rango.fin, p_segundos, p_excluir);
        exit when v_hueco is null;
        return next v_hueco;
        v_n := v_n + 1;
        if v_n >= p_cantidad then
          return;
        end if;
        v_desde := v_hueco + pg_catalog.make_interval(secs => p_segundos);
      end loop;
    end loop;
  end loop;
end
$$;
revoke execute on function interno.proximos_huecos(uuid, timestamptz, integer, text, uuid, integer, integer)
  from public, anon, authenticated;

-- true si el profesional cargó horario y [p_inicio, p_fin) no entra entero en ninguno de sus rangos de ese día.
-- Sin horario cargado nunca avisa. Solo avisa: no impide agendar (§3.12).
create function interno.fuera_de_horario(p_profesional_id uuid, p_inicio timestamptz, p_fin timestamptz, p_zona text)
returns boolean
language sql
stable
set search_path = ''
as $$
  select exists (select 1 from public.horarios_atencion h where h.profesional_id = p_profesional_id)
    and not exists (
      select 1 from interno.rangos_atencion(p_profesional_id, (p_inicio at time zone p_zona)::date, p_zona, false) r
      where r.inicio <= p_inicio and r.fin >= p_fin
    )
$$;
revoke execute on function interno.fuera_de_horario(uuid, timestamptz, timestamptz, text) from public, anon, authenticated;

-- Guarda el horario completo (reemplaza el anterior): [{"dia_semana":1,"desde":"09:00","hasta":"13:00"}, ...], hasta 21
-- rangos, desde < hasta ("24:00" = hasta la medianoche), sin superposiciones en el mismo día. '[]' = sin horario. Error: 22023 horario_invalido.
create function interno.guardar_horario_atencion(p_profesional_id uuid, p_horario jsonb)
returns integer
language plpgsql
set search_path = ''
as $$
declare
  v_e jsonb;
  v_n integer;
begin
  if pg_catalog.jsonb_typeof(p_horario) is distinct from 'array' or pg_catalog.jsonb_array_length(p_horario) > 21 then
    raise exception using errcode = '22023', message = 'horario_invalido';
  end if;
  for v_e in select e from pg_catalog.jsonb_array_elements(p_horario) e loop
    if not coalesce(pg_catalog.jsonb_typeof(v_e) = 'object'
         and not exists (select 1 from pg_catalog.jsonb_object_keys(v_e) k where k not in ('dia_semana', 'desde', 'hasta'))
         and pg_catalog.jsonb_typeof(v_e -> 'dia_semana') in ('number', 'string') and (v_e ->> 'dia_semana') ~ '^[1-7]$'
         and pg_catalog.jsonb_typeof(v_e -> 'desde') = 'string'
         and (v_e ->> 'desde') ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'
         and pg_catalog.jsonb_typeof(v_e -> 'hasta') = 'string'
         and (v_e ->> 'hasta') ~ '^(([01][0-9]|2[0-3]):[0-5][0-9]|24:00)$', false) then
      raise exception using errcode = '22023', message = 'horario_invalido';
    end if;
    if (v_e ->> 'desde')::time >= (v_e ->> 'hasta')::time then
      raise exception using errcode = '22023', message = 'horario_invalido';
    end if;
  end loop;
  if exists (
    select 1
    from pg_catalog.jsonb_array_elements(p_horario) with ordinality a (e, i)
    join pg_catalog.jsonb_array_elements(p_horario) with ordinality b (e, j)
      on a.i < b.j and (a.e ->> 'dia_semana')::integer = (b.e ->> 'dia_semana')::integer
     and (a.e ->> 'desde')::time < (b.e ->> 'hasta')::time and (b.e ->> 'desde')::time < (a.e ->> 'hasta')::time
  ) then
    raise exception using errcode = '22023', message = 'horario_invalido';
  end if;

  delete from public.horarios_atencion h where h.profesional_id = p_profesional_id;
  insert into public.horarios_atencion (profesional_id, dia_semana, desde, hasta)
  select p_profesional_id, (e ->> 'dia_semana')::smallint, (e ->> 'desde')::time, (e ->> 'hasta')::time
  from pg_catalog.jsonb_array_elements(p_horario) e;
  get diagnostics v_n = row_count;
  return v_n;
end
$$;
revoke execute on function interno.guardar_horario_atencion(uuid, jsonb) from public, anon, authenticated;

-- ---------- RPC de public ----------

create function public.guardar_horario_atencion(p_horario jsonb)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_profesional uuid := interno.profesional_de_sesion('agenda');
begin
  return interno.guardar_horario_atencion(v_profesional, p_horario);
end
$$;

-- Para "Agregar turno" y "Mover": si el horario elegido está fuera del horario de atención (solo aviso) y los próximos
-- huecos libres desde ese momento (ese día y los 14 siguientes). Duración null = la del profesional.
create function public.sugerir_huecos(
  p_fecha date,
  p_hora time,
  p_duracion_min integer default null,
  p_cantidad integer default 3
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_profesional uuid := interno.profesional_de_sesion('lectura');
  v_zona text;
  v_duracion integer;
  v_inicio timestamptz;
begin
  if p_fecha is null or p_hora is null or p_cantidad is null or p_cantidad not between 1 and 10
     or (p_duracion_min is not null and p_duracion_min not between 10 and 240) then
    raise exception using errcode = '22023', message = 'datos_invalidos';
  end if;
  select p.zona_horaria, coalesce(p_duracion_min, p.duracion_min) into v_zona, v_duracion
  from public.profesionales p where p.id = v_profesional;
  select i.inicio into v_inicio from interno.instante_local(p_fecha, p_hora, v_zona) i;
  return pg_catalog.jsonb_build_object(
    'fuera_de_horario', interno.fuera_de_horario(
      v_profesional, v_inicio, v_inicio + pg_catalog.make_interval(mins => v_duracion), v_zona),
    'huecos', (select coalesce(pg_catalog.jsonb_agg(h order by h), '[]'::jsonb)
               from interno.proximos_huecos(v_profesional, greatest(v_inicio, pg_catalog.now()), v_duracion * 60, v_zona,
                                            null, p_cantidad, 14) h)
  );
end
$$;

revoke execute on function public.guardar_horario_atencion(jsonb) from public, anon;
revoke execute on function public.sugerir_huecos(date, time, integer, integer) from public, anon;
grant execute on function public.guardar_horario_atencion(jsonb) to authenticated;
grant execute on function public.sugerir_huecos(date, time, integer, integer) to authenticated;
