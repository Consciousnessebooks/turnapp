-- Backtesting de agenda (ESPECIFICACION §8.3), parte 1: patrones de §3.3 y §3.4 sobre interno.ocurrencias.
-- Cada patrón se compara con un oráculo independiente (los días del mes contados uno por uno) para los 7 días de la
-- semana durante 24 meses (2027-2028): cubre meses de 4 y 5 semanas, febrero 2027, 29/02/2028 y diciembre → enero.
-- Funciones puras: no usa datos, now() ni seed.sql.
begin;
create extension if not exists pgtap with schema extensions;

select plan(32);

-- Ocurrencias de una serie que arranca en el ancla, sin fin, en [p_desde, p_hasta].
create function pg_temp.oc(
  p_tipo text, p_dia integer, p_ancla date, p_intervalo integer, p_ordinal integer, p_semanas integer[],
  p_desde date default '2027-01-01', p_hasta date default '2028-12-31'
) returns date[] language sql as $$
  select coalesce(array_agg(o order by o), '{}')
  from interno.ocurrencias(p_tipo, p_dia::smallint, p_ancla, p_intervalo::smallint, p_ordinal::smallint,
                           p_semanas::smallint[], p_ancla, null, p_desde, p_hasta) as o
$$;

-- Oráculo: cada día de 2027-2028 con su día de la semana, su n-ésimo de mes y si es el último de su mes.
create temp table dias on commit drop as
select d::date as d,
       extract(isodow from d)::integer as dow,
       date_trunc('month', d)::date as mes,
       row_number() over (partition by date_trunc('month', d), extract(isodow from d) order by d)::integer as n,
       count(*) over (partition by date_trunc('month', d), extract(isodow from d))::integer as total
from generate_series('2027-01-01'::date, '2028-12-31'::date, interval '1 day') as g (d);

-- Primera fecha con ese día de la semana desde 2027-01-01 (ancla de las series del oráculo).
create function pg_temp.ancla(p_dia integer) returns date language sql as $$
  select min(d) from dias where dow = p_dia
$$;

-- ---------- Opción 1: mensual_ordinal 1–4 y 5º → último (-1) ----------
select is_empty(
  $$ select k, dia from generate_series(1, 4) k cross join generate_series(1, 7) dia
     where array(select d from dias where dow = dia and n = k order by d)
           is distinct from pg_temp.oc('mensual_ordinal', dia,
                                       (select min(d) from dias where dow = dia and n = k), null, k, null) $$,
  'opción 1: ordinal 1 a 4, para los 7 días de la semana, es el n-ésimo de cada mes durante 24 meses'
);
select is_empty(
  $$ select dia from generate_series(1, 7) dia
     where array(select d from dias where dow = dia and n = total order by d)
           is distinct from pg_temp.oc('mensual_ordinal', dia, pg_temp.ancla(dia), null, -1, null) $$,
  'opción 1: ordinal -1 es el último de cada mes (5º si hay, 4º si no) para los 7 días de la semana'
);
select is(
  pg_temp.oc('mensual_ordinal', 2, '2027-01-26', null, -1, null, '2027-01-01', '2027-06-30'),
  array['2027-01-26', '2027-02-23', '2027-03-30', '2027-04-27', '2027-05-25', '2027-06-29']::date[],
  'opción 1: "último martes" en 2027 alterna entre 4º y 5º martes'
);
select is(
  (select count(*)::integer from unnest(pg_temp.oc('mensual_ordinal', 3, '2027-01-13', null, 2, null)) o),
  24, 'opción 1: exactamente 1 sesión por mes durante 24 meses'
);

-- ---------- Opción 1 alternativa: cada 4 semanas ----------
select is(
  pg_temp.oc('cada_n_semanas', 2, '2027-01-05', 4, null, null, '2027-01-01', '2027-04-30'),
  array['2027-01-05', '2027-02-02', '2027-03-02', '2027-03-30', '2027-04-27']::date[],
  'opción 1 "cada 4 semanas": marzo 2027 tiene 2 sesiones'
);
select is_empty(
  $$ select o from unnest(pg_temp.oc('cada_n_semanas', 2, '2027-01-05', 4, null, null)) o
     where (o - '2027-01-05'::date) % 28 <> 0 $$,
  'opción 1 "cada 4 semanas": todas a múltiplos exactos de 28 días del ancla'
);

-- ---------- Opción 2: cada 2 semanas (meses de 3) y "1ª y 3ª" ----------
select is(
  pg_temp.oc('cada_n_semanas', 2, '2027-01-05', 2, null, null, '2027-01-01', '2027-03-31'),
  array['2027-01-05', '2027-01-19', '2027-02-02', '2027-02-16', '2027-03-02', '2027-03-16', '2027-03-30']::date[],
  'opción 2: cada 2 semanas desde el 05/01/2027, con 3 sesiones en marzo'
);
select is_empty(
  $$ select o from unnest(pg_temp.oc('cada_n_semanas', 4, '2027-01-07', 2, null, null)) o
     where (o - '2027-01-07'::date) % 14 <> 0 $$,
  'opción 2: paridad anclada durante 24 meses (múltiplos de 14 días)'
);
select is(
  (select count(*)::integer from unnest(pg_temp.oc('cada_n_semanas', 4, '2027-01-07', 2, null, null)) o),
  (select count(*)::integer from dias where dow = 4 and (d - '2027-01-07'::date) % 14 = 0 and d >= '2027-01-07'),
  'opción 2: ninguna quincena salteada en 24 meses'
);
select is_empty(
  $$ select dia from generate_series(1, 7) dia
     where array(select d from dias where dow = dia and n in (1, 3) order by d)
           is distinct from pg_temp.oc('semanas_del_mes', dia, pg_temp.ancla(dia), null, null, array[1, 3]) $$,
  'opción 2 "1ª y 3ª": exactamente la 1ª y la 3ª de cada mes, para los 7 días'
);
select is_empty(
  $$ select date_trunc('month', o) from unnest(pg_temp.oc('semanas_del_mes', 5, '2027-01-01', null, null, array[1, 3])) o
     group by 1 having count(*) <> 2 $$,
  'opción 2 "1ª y 3ª": siempre 2 por mes'
);

-- ---------- Opción 3: {1,2,3} y {2,3,4} ----------
select is_empty(
  $$ select dia from generate_series(1, 7) dia
     where array(select d from dias where dow = dia and n in (1, 2, 3) order by d)
           is distinct from pg_temp.oc('semanas_del_mes', dia, pg_temp.ancla(dia), null, null, array[1, 2, 3]) $$,
  'opción 3 {1,2,3}: 1ª, 2ª y 3ª de cada mes, para los 7 días'
);
select is_empty(
  $$ select dia from generate_series(1, 7) dia
     where array(select d from dias where dow = dia and n in (2, 3, 4) and d >= pg_temp.ancla(dia) order by d)
           is distinct from pg_temp.oc('semanas_del_mes', dia, pg_temp.ancla(dia), null, null, array[2, 3, 4]) $$,
  'opción 3 {2,3,4}: 2ª, 3ª y 4ª de cada mes, para los 7 días'
);
select is_empty(
  $$ select date_trunc('month', o) from unnest(pg_temp.oc('semanas_del_mes', 2, '2027-01-05', null, null, array[2, 3, 4])) o
     group by 1 having count(*) <> 3 $$,
  'opción 3: siempre 3 por mes'
);

-- ---------- Opción 4: todas las semanas (5ª incluida) y "máximo 4" ----------
select is_empty(
  $$ select dia from generate_series(1, 7) dia
     where array(select d from dias where dow = dia order by d)
           is distinct from pg_temp.oc('cada_n_semanas', dia, pg_temp.ancla(dia), 1, null, null) $$,
  'opción 4: cada semana, con la 5ª en los meses que la tienen, para los 7 días'
);
select is(
  (select count(*)::integer from unnest(pg_temp.oc('cada_n_semanas', 2, '2027-01-05', 1, null, null, '2027-03-01', '2027-03-31')) o),
  5, 'opción 4: marzo 2027 tiene 5 martes y 5 sesiones'
);
select is_empty(
  $$ select dia from generate_series(1, 7) dia
     where array(select d from dias where dow = dia and n <= 4 order by d)
           is distinct from pg_temp.oc('semanas_del_mes', dia, pg_temp.ancla(dia), null, null, array[1, 2, 3, 4]) $$,
  'opción 4 "máximo 4": nunca la 5ª, para los 7 días'
);
select is_empty(
  $$ select date_trunc('month', o) from unnest(pg_temp.oc('semanas_del_mes', 2, '2027-01-05', null, null, array[1, 2, 3, 4])) o
     group by 1 having count(*) <> 4 $$,
  'opción 4 "máximo 4": siempre 4 por mes'
);

-- ---------- "Más": cada 8 semanas (martes y jueves se prueba en el generador) ----------
select is(
  pg_temp.oc('cada_n_semanas', 3, '2027-01-06', 8, null, null, '2027-01-01', '2027-07-31'),
  array['2027-01-06', '2027-03-03', '2027-04-28', '2027-06-23']::date[],
  '"Más": cada 8 semanas'
);

-- ---------- Meses de 4 y 5 semanas por día de la semana ----------
select is(
  (select array_agg(c order by dia) from (
     select dia, count(*)::integer as c from generate_series(1, 7) dia
     cross join lateral unnest(pg_temp.oc('cada_n_semanas', dia, pg_temp.ancla(dia), 1, null, null, '2027-02-01', '2027-02-28')) o
     group by dia) t),
  array[4, 4, 4, 4, 4, 4, 4],
  'febrero 2027 (28 días, empieza lunes): 4 de cada día de la semana'
);
select is(
  (select array_agg(c order by dia) from (
     select dia, count(*)::integer as c from generate_series(1, 7) dia
     cross join lateral unnest(pg_temp.oc('cada_n_semanas', dia, pg_temp.ancla(dia), 1, null, null, '2028-02-01', '2028-02-29')) o
     group by dia) t),
  array[4, 5, 4, 4, 4, 4, 4],
  'febrero 2028 (bisiesto, empieza martes): 5 martes y 4 del resto'
);
select is(
  pg_temp.oc('mensual_ordinal', 2, '2028-01-25', null, -1, null, '2028-02-01', '2028-02-29'),
  array['2028-02-29']::date[], '29/02/2028 es el último martes de febrero'
);
select is(
  pg_temp.oc('mensual_ordinal', 2, '2028-01-25', null, 4, null, '2028-02-01', '2028-02-29'),
  array['2028-02-22']::date[], 'el 4º martes de febrero 2028 no es el último'
);
select is(
  pg_temp.oc('mensual_ordinal', 7, '2027-01-31', null, -1, null, '2027-02-01', '2027-02-28'),
  array['2027-02-28']::date[], 'febrero 2027: el último domingo es el 28 (4º)'
);
select is(
  pg_temp.oc('semanas_del_mes', 2, '2028-01-04', null, null, array[1, 2, 3, 4], '2028-02-01', '2028-02-29'),
  array['2028-02-01', '2028-02-08', '2028-02-15', '2028-02-22']::date[],
  '"máximo 4" en febrero 2028 deja afuera el 29'
);

-- ---------- Cruce diciembre → enero ----------
select is(
  pg_temp.oc('cada_n_semanas', 2, '2027-12-14', 2, null, null, '2027-12-01', '2028-01-31'),
  array['2027-12-14', '2027-12-28', '2028-01-11', '2028-01-25']::date[],
  'cada 2 semanas cruza diciembre → enero sin perder la paridad'
);
select is(
  pg_temp.oc('mensual_ordinal', 5, '2027-12-31', null, -1, null, '2027-12-01', '2028-02-29'),
  array['2027-12-31', '2028-01-28', '2028-02-25']::date[],
  'último viernes: 31/12/2027 y después enero y febrero 2028'
);
select is(
  pg_temp.oc('semanas_del_mes', 6, '2027-12-04', null, null, array[1], '2027-12-01', '2028-01-31'),
  array['2027-12-04', '2028-01-01']::date[],
  '1er sábado: 04/12/2027 y 01/01/2028'
);

-- ---------- Vigencia ----------
select is(
  (select array_agg(o order by o) from interno.ocurrencias('cada_n_semanas', 2::smallint, '2027-01-05', 2::smallint,
     null, null, '2027-02-01', '2027-03-01', '2027-01-01', '2027-12-31') o),
  array['2027-02-02', '2027-02-16']::date[],
  'vigente_desde posterior al ancla conserva la paridad y vigente_hasta corta la serie'
);
select is(
  (select count(*)::integer from interno.ocurrencias('cada_n_semanas', 2::smallint, '2027-01-05', 1::smallint,
     null, null, '2027-01-05', '2027-01-04', '2027-01-01', '2027-12-31') o),
  0, 'serie cerrada el día anterior a su inicio (cambio de plan, §3.7) no tiene ocurrencias'
);
select is(
  (select count(*)::integer from interno.ocurrencias('cada_n_semanas', 2::smallint, '2027-01-05', 1::smallint,
     null, null, '2027-01-05', null, '2027-01-10', '2027-01-11') o),
  0, 'rango sin ningún martes: ninguna ocurrencia'
);
select is(
  (select array_agg(o order by o) from interno.ocurrencias('cada_n_semanas', 2::smallint, '2027-01-05', 1::smallint,
     null, null, '2027-01-05', null, '2027-01-12', '2027-01-12') o),
  array['2027-01-12']::date[], 'rango de un solo día que coincide: una ocurrencia (bordes inclusivos)'
);

select * from finish();
rollback;
