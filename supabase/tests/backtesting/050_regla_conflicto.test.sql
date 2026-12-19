-- Backtesting de agenda (ESPECIFICACION §8.3, N-21): quién gana un horario disputado.
-- Regla: lo que ya está en la agenda siempre gana; entre ocurrencias nuevas de la misma corrida se inserta por fecha,
-- después por hora_local y después por alta de la serie (creada, id). La que pierde queda en conflictos_agenda.
-- Datos propios del test (no usa seed.sql). Reloj: '2027-01-01 03:15-03' (viernes), horizonte = 14/03/2027.
begin;
create extension if not exists pgtap with schema extensions;

select plan(12);

insert into public.profesionales (id, nombre, apellido, email, activo, honorario, duracion_min, zona_horaria) values
  ('b5000000-0000-4000-8000-000000000001', 'Regla', 'Conflicto', 'regla.conflicto@qa.test', true, 9000, 50,
   'America/Argentina/Buenos_Aires');
insert into public.pacientes (id, profesional_id, apellido, nombre)
select ('c5000000-0000-4000-8000-' || lpad(i::text, 12, '0'))::uuid, 'b5000000-0000-4000-8000-000000000001',
       'Regla' || i, 'P'
from generate_series(1, 9) as g (i);

insert into public.recurrencias (id, profesional_id, paciente_id, tipo, dia_semana, hora_local, duracion_min, ancla,
                                 intervalo_semanas, vigente_desde, creada) values
  -- Martes: la serie más antigua (10:30) contra una más nueva que empieza antes (10:00). Se solapan 10:30 a 10:50.
  ('d5000000-0000-4000-8000-000000000001', 'b5000000-0000-4000-8000-000000000001', 'c5000000-0000-4000-8000-000000000001',
   'cada_n_semanas', 2, '10:30', null, '2027-01-05', 1, '2027-01-05', '2026-11-01'),
  ('d5000000-0000-4000-8000-000000000002', 'b5000000-0000-4000-8000-000000000001', 'c5000000-0000-4000-8000-000000000002',
   'cada_n_semanas', 2, '10:00', null, '2027-01-05', 1, '2027-01-05', '2026-12-01'),
  -- Jueves 10:00, misma hora: gana la de alta más antigua.
  ('d5000000-0000-4000-8000-000000000003', 'b5000000-0000-4000-8000-000000000001', 'c5000000-0000-4000-8000-000000000003',
   'cada_n_semanas', 4, '10:00', null, '2027-01-07', 1, '2027-01-07', '2026-12-01'),
  ('d5000000-0000-4000-8000-000000000004', 'b5000000-0000-4000-8000-000000000001', 'c5000000-0000-4000-8000-000000000004',
   'cada_n_semanas', 4, '10:00', null, '2027-01-07', 1, '2027-01-07', '2026-11-01'),
  -- Viernes 10:00, misma hora y misma alta: desempata el id.
  ('d5000000-0000-4000-8000-000000000006', 'b5000000-0000-4000-8000-000000000001', 'c5000000-0000-4000-8000-000000000006',
   'cada_n_semanas', 5, '10:00', null, '2027-01-08', 1, '2027-01-08', '2026-11-01'),
  ('d5000000-0000-4000-8000-000000000005', 'b5000000-0000-4000-8000-000000000001', 'c5000000-0000-4000-8000-000000000005',
   'cada_n_semanas', 5, '10:00', null, '2027-01-08', 1, '2027-01-08', '2026-11-01'),
  -- La fecha va antes que la hora: martes 23:00 por 120 minutos (termina el miércoles 01:00) contra una serie más
  -- antigua del miércoles a las 00:30. Gana el martes aunque su hora sea mayor y su alta más nueva.
  ('d5000000-0000-4000-8000-000000000007', 'b5000000-0000-4000-8000-000000000001', 'c5000000-0000-4000-8000-000000000007',
   'cada_n_semanas', 2, '23:00', 120, '2027-01-05', 1, '2027-01-05', '2026-12-01'),
  ('d5000000-0000-4000-8000-000000000008', 'b5000000-0000-4000-8000-000000000001', 'c5000000-0000-4000-8000-000000000008',
   'cada_n_semanas', 3, '00:30', null, '2027-01-06', 1, '2027-01-06', '2026-11-01');

create function pg_temp.fechas_turnos(p_recurrencia uuid) returns date[] language sql as $$
  select coalesce(array_agg(fecha_ocurrencia order by fecha_ocurrencia), '{}') from public.turnos
  where recurrencia_id = p_recurrencia
$$;
create function pg_temp.fechas_conflictos(p_recurrencia uuid) returns date[] language sql as $$
  select coalesce(array_agg(fecha_ocurrencia order by fecha_ocurrencia), '{}') from public.conflictos_agenda
  where recurrencia_id = p_recurrencia and resuelto is null and motivo = 'choque_horario'
$$;
-- Los 10 martes, jueves, viernes y miércoles entre el reloj y el horizonte.
create function pg_temp.semanal(p_primero date) returns date[] language sql as $$
  select array_agg(d::date order by d) from generate_series(p_primero, date '2027-03-14', interval '7 days') as g (d)
$$;

select results_eq(
  $$ select creados, conflictos from interno.generar_turnos_profesional(
       'b5000000-0000-4000-8000-000000000001', null, '2027-01-01 03:15-03') $$,
  $$ values (40, 40) $$,
  'primera corrida: 4 pares de series, en cada par una agenda 10 fechas y la otra queda en conflicto'
);
select is(pg_temp.fechas_turnos('d5000000-0000-4000-8000-000000000002'), pg_temp.semanal('2027-01-05'),
  'martes: la serie de las 10:00 gana aunque se dio de alta después');
select is(pg_temp.fechas_conflictos('d5000000-0000-4000-8000-000000000001'), pg_temp.semanal('2027-01-05'),
  'martes: la serie más antigua de las 10:30 queda en conflicto en cada fecha');
select is(pg_temp.fechas_turnos('d5000000-0000-4000-8000-000000000004'), pg_temp.semanal('2027-01-07'),
  'jueves, misma hora: gana la serie de alta más antigua');
select is(pg_temp.fechas_conflictos('d5000000-0000-4000-8000-000000000003'), pg_temp.semanal('2027-01-07'),
  'jueves: la más nueva queda en conflicto');
select is(pg_temp.fechas_turnos('d5000000-0000-4000-8000-000000000005'), pg_temp.semanal('2027-01-08'),
  'viernes, misma hora y misma alta: gana el id menor');
select is(pg_temp.fechas_conflictos('d5000000-0000-4000-8000-000000000006'), pg_temp.semanal('2027-01-08'),
  'viernes: el id mayor queda en conflicto');
select ok(
  pg_temp.fechas_turnos('d5000000-0000-4000-8000-000000000007') = pg_temp.semanal('2027-01-05')
  and pg_temp.fechas_conflictos('d5000000-0000-4000-8000-000000000008') = pg_temp.semanal('2027-01-06')
  and pg_temp.fechas_turnos('d5000000-0000-4000-8000-000000000008') = '{}',
  'la fecha va antes que la hora y el alta: el martes 23:00 gana sobre el miércoles 00:30 más antiguo'
);

-- ---------- Lo que ya está en la agenda gana ----------
-- Serie nueva, la más antigua de todas y a la hora más temprana del martes (09:30 a 10:20): choca con los turnos de
-- las 10:00 que ya existen y pierde igual.
insert into public.recurrencias (id, profesional_id, paciente_id, tipo, dia_semana, hora_local, ancla,
                                 intervalo_semanas, vigente_desde, creada) values
  ('d5000000-0000-4000-8000-000000000009', 'b5000000-0000-4000-8000-000000000001', 'c5000000-0000-4000-8000-000000000009',
   'cada_n_semanas', 2, '09:30', '2027-01-05', 1, '2027-01-05', '2020-01-01');
create temp table antes on commit drop as
select md5(string_agg(t::text, '|' order by t.id)) as foto from public.turnos t
where t.profesional_id = 'b5000000-0000-4000-8000-000000000001';

select results_eq(
  $$ select creados, conflictos from interno.generar_turnos_profesional(
       'b5000000-0000-4000-8000-000000000001', null, '2027-01-01 03:15-03') $$,
  $$ values (0, 10) $$,
  'segunda corrida: la serie nueva no crea nada y registra 10 conflictos'
);
select is(pg_temp.fechas_conflictos('d5000000-0000-4000-8000-000000000009'), pg_temp.semanal('2027-01-05'),
  'la serie nueva, aunque sea la más antigua y la más temprana, pierde contra los turnos ya agendados');
select is(
  (select md5(string_agg(t::text, '|' order by t.id)) from public.turnos t
   where t.profesional_id = 'b5000000-0000-4000-8000-000000000001'),
  (select foto from antes), 'los turnos que ya estaban quedan idénticos'
);
select is_empty(
  $$ select a.id, b.id from public.turnos a join public.turnos b
       on a.profesional_id = b.profesional_id and a.id < b.id
      and tstzrange(a.inicio, a.fin, '[)') && tstzrange(b.inicio, b.fin, '[)')
     where a.profesional_id = 'b5000000-0000-4000-8000-000000000001' $$,
  'cero solapamientos'
);

select * from finish();
rollback;
