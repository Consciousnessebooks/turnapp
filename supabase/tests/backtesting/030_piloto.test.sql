-- Backtesting de agenda (ESPECIFICACION §8.3), parte 3: escala del piloto.
-- 1 profesional en America/Argentina/Buenos_Aires, 60 pacientes con todos los patrones de §3.3 y §3.4, 12 meses
-- simulados día por día (reloj simulado a las 03:15 locales, como el job). En el camino: vacaciones (rango), un día y
-- una franja bloqueados, un paciente que compite por el horario de otro, una sesión movida, una cancelada, una baja
-- y un alta. Al final, los invariantes de §8.3 que aplican a la 2b-1 y el paso del job por profesional.
-- Datos propios del test (no usa seed.sql).
begin;
create extension if not exists pgtap with schema extensions;

select plan(19);

insert into public.profesionales (id, nombre, apellido, email, activo, honorario, duracion_min, zona_horaria) values
  ('b2000000-0000-4000-8000-000000000001', 'Piloto', 'QA', 'piloto@qa.test', true, 8000, 50,
   'America/Argentina/Buenos_Aires');

-- Paciente i (1..60): día de la semana 1 + (i - 1) % 5 (lunes a viernes) y hora 08 + (i - 1) / 5 (08 a 19):
-- un horario distinto por paciente. Duración: del profesional (50), 45 o 60.
insert into public.pacientes (id, profesional_id, apellido, nombre, honorario, duracion_min)
select ('c2000000-0000-4000-8000-' || lpad(i::text, 12, '0'))::uuid, 'b2000000-0000-4000-8000-000000000001',
       'Piloto' || i, 'P', 8000 + 100 * (i % 5), (array[null, 45, 60])[1 + i % 3]
from generate_series(1, 61) as g (i);
update public.pacientes set activo = false where id = 'c2000000-0000-4000-8000-000000000061';

-- Patrón (i - 1) / 6, seis pacientes por patrón repartidos en los 5 días: opción 4, "máximo 4", opción 3 {1,2,3} y {2,3,4}, opción 2, "1ª y 3ª",
-- opción 1 con ordinal 1 a 4, opción 1 con último (-1), "cada 4 semanas" y "cada 8 semanas".
insert into public.recurrencias (id, profesional_id, paciente_id, tipo, dia_semana, hora_local, ancla,
                                 intervalo_semanas, ordinal, semanas, vigente_desde, creada)
select ('d2000000-0000-4000-8000-' || lpad(i::text, 12, '0'))::uuid, 'b2000000-0000-4000-8000-000000000001',
       ('c2000000-0000-4000-8000-' || lpad(i::text, 12, '0'))::uuid,
       case when p in (0, 4, 8, 9) then 'cada_n_semanas' when p in (6, 7) then 'mensual_ordinal' else 'semanas_del_mes' end,
       dia, make_time(hora, 0, 0), ancla,
       case p when 0 then 1 when 4 then 2 when 8 then 4 when 9 then 8 end,
       case p when 6 then 1 + i % 4 when 7 then -1 end,
       case p when 1 then array[1, 2, 3, 4] when 2 then array[1, 2, 3] when 3 then array[2, 3, 4] when 5 then array[1, 3] end,
       ancla, timestamptz '2026-12-01 00:00-03' + make_interval(mins => i)
from generate_series(1, 59) as g (i)
cross join lateral (select (i - 1) / 6 as p, 1 + (i - 1) % 5 as dia, 8 + (i - 1) / 5 as hora) x
cross join lateral (select date '2027-01-03' + dia as ancla) a;
-- El paciente 60 quiere el lunes 08:00 del paciente 1 (opción 4) y se dio de alta después: todo choca.
insert into public.recurrencias (id, profesional_id, paciente_id, tipo, dia_semana, hora_local, ancla,
                                 intervalo_semanas, vigente_desde, creada) values
  ('d2000000-0000-4000-8000-000000000060', 'b2000000-0000-4000-8000-000000000001', 'c2000000-0000-4000-8000-000000000060',
   'cada_n_semanas', 1, '08:00', '2027-01-04', 1, '2027-01-04', '2026-12-02');
-- "Más": los pacientes 5, 10, 15, 20 y 25 (viernes) además van los sábados (martes y jueves en 020).
insert into public.recurrencias (id, profesional_id, paciente_id, tipo, dia_semana, hora_local, ancla,
                                 intervalo_semanas, vigente_desde, creada)
select ('d2100000-0000-4000-8000-' || lpad(i::text, 12, '0'))::uuid, 'b2000000-0000-4000-8000-000000000001',
       ('c2000000-0000-4000-8000-' || lpad(i::text, 12, '0'))::uuid,
       'cada_n_semanas', 6, make_time(8 + i / 5, 0, 0), '2027-01-09', 1, '2027-01-09', '2026-12-01'
from generate_series(5, 25, 5) as g (i);

-- Bloqueos, todos en julio: un día (lunes 05/07), vacaciones (12/07 al 23/07) y una franja (miércoles 28/07, 10 a 13).
insert into public.bloqueos (profesional_id, tipo, inicio, fin) values
  ('b2000000-0000-4000-8000-000000000001', 'dia', '2027-07-05 00:00-03', '2027-07-06 00:00-03'),
  ('b2000000-0000-4000-8000-000000000001', 'rango', '2027-07-12 00:00-03', '2027-07-24 00:00-03'),
  ('b2000000-0000-4000-8000-000000000001', 'franja', '2027-07-28 10:00-03', '2027-07-28 13:00-03');

-- Ocurrencias que a la hora p_referencia deberían estar agendadas (hasta el horizonte) y no tienen turno, ni conflicto
-- abierto, ni un bloqueo que las cubra: tiene que dar 0 todos los días.
create function pg_temp.faltantes(p_referencia timestamptz) returns bigint language sql as $$
  select count(*)
  from public.recurrencias s
  join public.pacientes pa on pa.id = s.paciente_id and pa.activo
  join public.profesionales pr on pr.id = s.profesional_id
  cross join lateral interno.ocurrencias(s.tipo, s.dia_semana, s.ancla, s.intervalo_semanas, s.ordinal, s.semanas,
    s.vigente_desde, s.vigente_hasta, (p_referencia at time zone pr.zona_horaria)::date,
    interno.horizonte_agenda(pr.zona_horaria, p_referencia)) as o (fecha)
  cross join lateral interno.instante_local(o.fecha, s.hora_local, pr.zona_horaria) as i
  cross join lateral (select i.inicio + make_interval(mins => coalesce(s.duracion_min, pa.duracion_min, pr.duracion_min))
                      as fin) f
  where s.profesional_id = 'b2000000-0000-4000-8000-000000000001'
    and i.inicio >= p_referencia
    and not exists (select 1 from public.turnos t where t.recurrencia_id = s.id and t.fecha_ocurrencia = o.fecha)
    and not exists (select 1 from public.conflictos_agenda c
                    where c.recurrencia_id = s.id and c.fecha_ocurrencia = o.fecha and c.resuelto is null)
    and not exists (select 1 from public.bloqueos b
                    where b.profesional_id = s.profesional_id and b.inicio < f.fin and b.fin > i.inicio)
$$;

create temp table corridas (dia date primary key, creados integer, conflictos integer, faltantes bigint) on commit drop;
create temp table reloj (inicio timestamptz, fin timestamptz) on commit drop;
insert into reloj (inicio) values (clock_timestamp());

-- ---------- 12 meses, día por día ----------
do $$
declare
  v_dia date;
  v_ref timestamptz;
  g record;
begin
  for v_dia in select d::date from generate_series(date '2027-01-01', date '2027-12-31', interval '1 day') as s (d) loop
    v_ref := (v_dia + time '03:15') at time zone 'America/Argentina/Buenos_Aires';

    if v_dia = date '2027-03-10' then
      -- Se mueve la sesión del paciente 2 (opción 4, martes 08:00) del 06/04 a las 21:00 del mismo día.
      update public.turnos set movido_desde = inicio,
        inicio = '2027-04-06 21:00-03', fin = '2027-04-06 21:50-03'
      where recurrencia_id = 'd2000000-0000-4000-8000-000000000002' and fecha_ocurrencia = '2027-04-06';
      if not found then raise exception 'no se encontró la sesión a mover'; end if;
    elsif v_dia = date '2027-04-05' then
      update public.turnos set estado = 'cancelado_paciente'
      where recurrencia_id = 'd2000000-0000-4000-8000-000000000003' and fecha_ocurrencia = '2027-05-12';
      if not found then raise exception 'no se encontró la sesión a cancelar'; end if;
    elsif v_dia = date '2027-06-01' then
      update public.pacientes set activo = false where id = 'c2000000-0000-4000-8000-000000000004';
    elsif v_dia = date '2027-08-02' then
      -- Alta: el paciente 61 vuelve con una serie de lunes 20:00 desde el 09/08.
      update public.pacientes set activo = true where id = 'c2000000-0000-4000-8000-000000000061';
      insert into public.recurrencias (id, profesional_id, paciente_id, tipo, dia_semana, hora_local, ancla,
                                       intervalo_semanas, vigente_desde)
      values ('d2000000-0000-4000-8000-000000000061', 'b2000000-0000-4000-8000-000000000001',
              'c2000000-0000-4000-8000-000000000061', 'cada_n_semanas', 1, '20:00', '2027-08-09', 1, '2027-08-09');
    end if;

    select * into g from interno.generar_turnos_profesional('b2000000-0000-4000-8000-000000000001', null, v_ref);
    insert into corridas values (v_dia, g.creados, g.conflictos, pg_temp.faltantes(v_ref));
  end loop;
end
$$;
update reloj set fin = clock_timestamp();

select is((select count(*) from corridas), 365::bigint, 'se simularon 365 días');
select is((select coalesce(sum(faltantes), 0) from corridas), 0::numeric,
  'horizonte siempre cubierto: ninguna ocurrencia sin turno, conflicto o bloqueo, en ningún día');
select is_empty(
  $$ select recurrencia_id, fecha_ocurrencia from public.turnos where recurrencia_id is not null
     group by 1, 2 having count(*) > 1 $$,
  'cero duplicados por (recurrencia_id, fecha_ocurrencia)'
);
select is_empty(
  $$ select a.id, b.id from public.turnos a join public.turnos b
       on a.profesional_id = b.profesional_id and a.id < b.id
      and tstzrange(a.inicio, a.fin, '[)') && tstzrange(b.inicio, b.fin, '[)')
     where a.profesional_id = 'b2000000-0000-4000-8000-000000000001'
       and a.estado in ('confirmado', 'realizado', 'ausente') and b.estado in ('confirmado', 'realizado', 'ausente') $$,
  'cero solapamientos de turnos activos'
);
select is_empty(
  $$ select t.id from public.turnos t join public.bloqueos b on b.profesional_id = t.profesional_id
     where t.profesional_id = 'b2000000-0000-4000-8000-000000000001'
       and t.estado in ('confirmado', 'realizado', 'ausente') and b.inicio < t.fin and b.fin > t.inicio $$,
  'nada activo dentro de un bloqueo'
);
-- Comprobación independiente de interno.ocurrencias: cada turno cumple su patrón con la fórmula de §3.6.
select is_empty(
  $$ select t.id from public.turnos t join public.recurrencias s on s.id = t.recurrencia_id
     cross join lateral (select t.fecha_ocurrencia as d, (extract(day from t.fecha_ocurrencia)::integer + 6) / 7 as n) x
     where t.profesional_id = 'b2000000-0000-4000-8000-000000000001'
       and not (extract(isodow from x.d) = s.dia_semana and x.d >= s.vigente_desde
         and case s.tipo
           when 'cada_n_semanas' then (x.d - s.ancla) % (7 * s.intervalo_semanas) = 0
           when 'mensual_ordinal' then (s.ordinal = -1 and extract(month from x.d + 7) <> extract(month from x.d))
                                       or x.n = s.ordinal
           else x.n = any (s.semanas) end) $$,
  'ordinales, semanas e intervalos exactos según el patrón de cada serie'
);
select is_empty(
  $$ select s.id, date_trunc('month', t.fecha_ocurrencia) as mes, count(*)
     from public.turnos t join public.recurrencias s on s.id = t.recurrencia_id
     where t.profesional_id = 'b2000000-0000-4000-8000-000000000001'
       and s.tipo in ('mensual_ordinal', 'semanas_del_mes')
       and t.fecha_ocurrencia between '2027-02-01' and '2027-12-31'
       and extract(month from t.fecha_ocurrencia) <> 7
       and s.paciente_id not in ('c2000000-0000-4000-8000-000000000003', 'c2000000-0000-4000-8000-000000000004')
     group by 1, 2
     having count(*) <> case when s.tipo = 'mensual_ordinal' then 1 else cardinality(s.semanas) end $$,
  'cantidad exacta por mes donde el patrón la fija (1, "1ª y 3ª", 3, "máximo 4"), de febrero a diciembre sin julio'
);
-- Julio (los tres bloqueos) contra un oráculo independiente: los días de julio que cumplen el patrón (fórmula de
-- §3.6, sin interno.ocurrencias), de pacientes activos, menos los que se superponen con un bloqueo. Cada uno tiene que
-- ser un turno o un conflicto abierto, una sola vez (bag_eq), y nada más. El paciente 4 se dio de baja el 01/06 con
-- un update directo: conserva lo generado hasta el horizonte del día anterior (14/07); cancelar lo futuro en la baja
-- es una operación de la 2b-2.
select bag_eq(
  $$ select t.recurrencia_id, t.fecha_ocurrencia from public.turnos t
     where t.profesional_id = 'b2000000-0000-4000-8000-000000000001'
       and t.fecha_ocurrencia between '2027-07-01' and '2027-07-31'
     union all
     select c.recurrencia_id, c.fecha_ocurrencia from public.conflictos_agenda c
     where c.profesional_id = 'b2000000-0000-4000-8000-000000000001' and c.resuelto is null
       and c.fecha_ocurrencia between '2027-07-01' and '2027-07-31' $$,
  $$ select s.id, x.d
     from public.recurrencias s
     join public.pacientes pa on pa.id = s.paciente_id
     cross join lateral (select g::date as d, (extract(day from g)::integer + 6) / 7 as n
                         from generate_series(date '2027-07-01', date '2027-07-31', interval '1 day') g) x
     cross join lateral (select (x.d + s.hora_local) at time zone 'America/Argentina/Buenos_Aires' as inicio) i
     where s.profesional_id = 'b2000000-0000-4000-8000-000000000001'
       and (pa.activo or (pa.id = 'c2000000-0000-4000-8000-000000000004'
                          and x.d <= interno.horizonte_agenda('America/Argentina/Buenos_Aires', '2027-05-31 03:15-03')))
       and extract(isodow from x.d) = s.dia_semana and x.d >= s.vigente_desde
       and case s.tipo
             when 'cada_n_semanas' then (x.d - s.ancla) % (7 * s.intervalo_semanas) = 0
             when 'mensual_ordinal' then case when s.ordinal = -1 then extract(month from x.d + 7) <> 7
                                              else x.n = s.ordinal end
             else x.n = any (s.semanas) end
       and not exists (
         select 1 from public.bloqueos b
         where b.profesional_id = s.profesional_id
           and b.inicio < i.inicio + make_interval(mins => coalesce(s.duracion_min, pa.duracion_min, 50))
           and b.fin > i.inicio) $$,
  'julio: exactamente lo esperado por patrón menos lo bloqueado (día 05/07, rango 12 al 23/07, franja del 28/07)'
);
select is(
  (select array_agg(fecha_ocurrencia order by fecha_ocurrencia) from public.turnos
   where recurrencia_id = 'd2000000-0000-4000-8000-000000000001' and fecha_ocurrencia between '2027-07-01' and '2027-07-31'),
  array['2027-07-26']::date[], 'julio del lunes semanal 08:00: el 05 (día) y el 12 y 19 (rango) bloqueados, queda el 26'
);
select is(
  (select count(*) from public.turnos t join public.recurrencias s on s.id = t.recurrencia_id
   where s.tipo = 'cada_n_semanas' and s.intervalo_semanas = 1 and s.dia_semana = 2
     and t.profesional_id = 'b2000000-0000-4000-8000-000000000001'
     and t.fecha_ocurrencia between '2027-03-01' and '2027-03-31'),
  5::bigint, 'opción 4: marzo 2027 tiene 5 martes y el paciente de martes semanal tiene 5'
);
select is(
  (select count(*) from public.turnos where recurrencia_id = 'd2000000-0000-4000-8000-000000000060'),
  0::bigint, 'el paciente que compite por un horario ocupado no tiene turnos'
);
select is(
  (select count(*) from public.conflictos_agenda where recurrencia_id = 'd2000000-0000-4000-8000-000000000060'),
  (select count(*) from public.turnos where recurrencia_id = 'd2000000-0000-4000-8000-000000000001'),
  'cada ocurrencia del que compite quedó en conflictos_agenda (una por cada turno del que ganó)'
);
select is(
  (select count(*) from public.turnos where recurrencia_id = 'd2000000-0000-4000-8000-000000000002'
     and fecha_ocurrencia = '2027-04-06' and inicio = '2027-04-06 21:00-03'),
  1::bigint, 'la sesión movida sigue siendo una sola, en su horario nuevo'
);
select is(
  (select max(fecha_ocurrencia) from public.turnos where paciente_id = 'c2000000-0000-4000-8000-000000000004'),
  (select max(o) from interno.ocurrencias('cada_n_semanas', 4::smallint, '2027-01-07', 1::smallint, null, null,
     '2027-01-07', null, '2027-01-01', interno.horizonte_agenda('America/Argentina/Buenos_Aires', '2027-05-31 03:15-03')) o),
  'después de la baja (01/06) no se genera nada más para ese paciente'
);
select is(
  (select min(fecha_ocurrencia) from public.turnos where paciente_id = 'c2000000-0000-4000-8000-000000000061'),
  '2027-08-09'::date, 'el alta del 02/08 genera desde el primer lunes de su serie'
);

-- ---------- Correr el generador dos veces no cambia nada ----------
create temp table foto on commit drop as
select md5(string_agg(t::text, '|' order by t.id)) as turnos, (select count(*) from public.conflictos_agenda) as conflictos
from public.turnos t;
select results_eq(
  $$ select creados, conflictos from interno.generar_turnos_profesional(
       'b2000000-0000-4000-8000-000000000001', null, '2027-12-31 03:15-03') $$,
  $$ values (0, 0) $$,
  'el último día otra vez: nada nuevo'
);
select is(
  (select md5(string_agg(t::text, '|' order by t.id)) from public.turnos t) || '/'
    || (select count(*) from public.conflictos_agenda),
  (select turnos || '/' || conflictos from foto),
  'turnos y conflictos idénticos después de la segunda corrida'
);

-- ---------- Paso del job por profesional: su propio bloque de excepción (el procedimiento se prueba en 040) ----------
-- Desde la 2b-2 una zona inexistente se rechaza al guardar (trigger profesionales_zona_horaria). Para probar que el job
-- igual aguanta una fila mala (cargada antes de la validación), el trigger se apaga dentro de esta transacción.
alter table public.profesionales disable trigger profesionales_zona_horaria;
insert into public.profesionales (id, nombre, apellido, email, activo, zona_horaria) values
  ('b2000000-0000-4000-8000-000000000002', 'Zona', 'Rota', 'zona.rota@qa.test', true, 'Zona/Inexistente');
alter table public.profesionales enable trigger profesionales_zona_horaria;
select results_eq(
  $$ select interno.generar_horizonte_uno('b2000000-0000-4000-8000-000000000002', '2028-01-01 03:15-03'),
            interno.generar_horizonte_uno('b2000000-0000-4000-8000-000000000001', '2028-01-01 03:15-03') $$,
  $$ values ('22023'::text, null::text) $$,
  'un profesional que falla deja su código; el siguiente anda igual'
);
select is(
  (select count(*) from public.alertas where profesional_id is null
     and detalle = 'Consultorio b2000000-0000-4000-8000-000000000002, código 22023.'),
  1::bigint, 'el que falla deja una alerta de plataforma con su código, sin datos de pacientes'
);

select diag('backtesting del piloto: ' || (select count(*) from public.turnos
  where profesional_id = 'b2000000-0000-4000-8000-000000000001') || ' turnos, '
  || (select count(*) from public.conflictos_agenda where profesional_id = 'b2000000-0000-4000-8000-000000000001')
  || ' conflictos, 365 días en ' || (select round(extract(epoch from fin - inicio)::numeric, 1) from reloj) || ' s');

select * from finish();
rollback;
