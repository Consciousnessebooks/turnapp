-- Fase 2b-1 · Cálculo de ocurrencias, instante local y horizonte (ESPECIFICACION §3.1, §3.3, §3.6).
-- Funciones puras del esquema interno (no expuesto). Las fechas se calculan como fechas locales con aritmética de
-- date (enteros de días) y recién al final se convierten a instante con (fecha + hora_local) at time zone zona.
-- Ninguna lee now(): la fecha de referencia siempre es un parámetro (reloj simulado del backtesting, §8.3).

-- Fechas locales de una serie entre p_desde y p_hasta (inclusive), dentro de su vigencia (§3.6):
--   cada_n_semanas  → ((d - ancla) / 7) % intervalo_semanas = 0 (paridad anclada);
--   mensual_ordinal → ceil(día / 7) = ordinal, o ordinal = -1 y d + 7 cae en el mes siguiente (último del mes);
--   semanas_del_mes → ceil(día / 7) = any(semanas).
-- El rango empieza en greatest(vigente_desde, ancla, p_desde) y termina en least(vigente_hasta, p_hasta).
create function interno.ocurrencias(
  p_tipo text,
  p_dia_semana smallint,
  p_ancla date,
  p_intervalo_semanas smallint,
  p_ordinal smallint,
  p_semanas smallint[],
  p_vigente_desde date,
  p_vigente_hasta date,
  p_desde date,
  p_hasta date
)
returns setof date
language sql
immutable
parallel safe
set search_path = ''
as $$
  with rango as (
    select greatest(p_vigente_desde, p_ancla, p_desde) as desde,
           least(coalesce(p_vigente_hasta, p_hasta), p_hasta) as hasta
  ),
  primera as (
    -- Primera fecha del rango con el día de la semana de la serie (ISO 1 = lunes … 7 = domingo).
    select r.desde + ((p_dia_semana - extract(isodow from r.desde)::integer + 7) % 7) as d, r.hasta
    from rango r
  ),
  candidatas as (
    select p.d + 7 * s.n as d, p.hasta
    from primera p
    cross join lateral pg_catalog.generate_series(0, (p.hasta - p.d) / 7) as s (n)
  )
  select c.d
  from candidatas c
  where c.d <= c.hasta
    and case p_tipo
      when 'cada_n_semanas' then ((c.d - p_ancla) / 7) % p_intervalo_semanas = 0
      when 'mensual_ordinal' then
        case when p_ordinal = -1
          then extract(month from c.d + 7) <> extract(month from c.d)
          else (extract(day from c.d)::integer + 6) / 7 = p_ordinal
        end
      when 'semanas_del_mes' then ((extract(day from c.d)::integer + 6) / 7)::smallint = any (p_semanas)
      else false
    end
  order by c.d
$$;
revoke execute on function interno.ocurrencias(text, smallint, date, smallint, smallint, smallint[], date, date, date, date)
  from public, anon, authenticated;

-- Instante de una fecha y hora locales en una zona (§3.6). Nunca suma días a un timestamptz.
-- Hora inexistente (adelanto de hora): primera hora local válida posterior, con ajustado_dst = true.
--   Postgres la interpretaría con el desfase anterior (02:30 → 03:30); se busca minuto a minuto, sobre el
--   timestamp local, el primer instante que existe (02:30 → 03:00).
-- Hora ambigua (atraso de hora): la primera de las dos. Postgres elige la segunda; se prueba 30 y 60 minutos
--   antes (los únicos saltos que usa la base de zonas para cambios de horario de verano).
create function interno.instante_local(
  p_fecha date,
  p_hora time,
  p_zona text,
  out inicio timestamptz,
  out ajustado_dst boolean
)
language plpgsql
stable
set search_path = ''
as $$
declare
  v_local timestamp := p_fecha + p_hora;
  v_candidato timestamp;
  v_minutos integer;
begin
  inicio := v_local at time zone p_zona;
  ajustado_dst := false;

  if (inicio at time zone p_zona) = v_local then
    -- Existe: si además existe 30 o 60 minutos antes (en instante absoluto), es ambigua y vale la primera.
    foreach v_minutos in array array[60, 30] loop
      if ((inicio - pg_catalog.make_interval(mins => v_minutos)) at time zone p_zona) = v_local then
        inicio := inicio - pg_catalog.make_interval(mins => v_minutos);
        exit;
      end if;
    end loop;
    return;
  end if;

  for v_paso in 1 .. 240 loop
    v_candidato := v_local + pg_catalog.make_interval(mins => v_paso);
    if ((v_candidato at time zone p_zona) at time zone p_zona) = v_candidato then
      inicio := v_candidato at time zone p_zona;
      ajustado_dst := true;
      return;
    end if;
  end loop;

  raise exception using errcode = '22008', message = 'hora_local_sin_instante';
end
$$;
revoke execute on function interno.instante_local(date, time, text) from public, anon, authenticated;

-- Horizonte rodante (§3.6): último día del mes siguiente + 14 días, en la zona del profesional.
create function interno.horizonte_agenda(p_zona text, p_referencia timestamptz)
returns date
language sql
stable
set search_path = ''
as $$
  select (pg_catalog.date_trunc('month', p_referencia at time zone p_zona) + interval '2 months')::date - 1 + 14
$$;
revoke execute on function interno.horizonte_agenda(text, timestamptz) from public, anon, authenticated;
