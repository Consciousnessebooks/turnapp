-- Backtesting de agenda (ESPECIFICACION §8.3), parte 2: generar_turnos con reloj simulado.
-- Bloqueos de día, franja y rango; dos pacientes por el mismo horario; dos series del mismo paciente ("Más": martes y
-- jueves); "sin horario fijo" con una extra sobre una serie; sesiones movidas y canceladas; dos corridas sin cambios;
-- horizonte rodante; duración en cascada; honorario copiado; DST (America/New_York y America/Santiago); quién ejecuta.
-- Datos propios del test (no usa seed.sql). Reloj: '2027-01-01 03:15-03' (viernes), horizonte = 14/03/2027.
begin;
create extension if not exists pgtap with schema extensions;

select plan(48);

insert into auth.users (id, email, aud, role) values
  ('a1000000-0000-4000-8000-00000000000a', 'gen.a@qa.test', 'authenticated', 'authenticated'),
  ('a1000000-0000-4000-8000-00000000000b', 'gen.b@qa.test', 'authenticated', 'authenticated'),
  ('a1000000-0000-4000-8000-00000000000e', 'gen.nadie@qa.test', 'authenticated', 'authenticated');
insert into public.profesionales (id, user_id, nombre, apellido, email, activo, honorario, duracion_min, zona_horaria) values
  ('b1000000-0000-4000-8000-00000000000a', 'a1000000-0000-4000-8000-00000000000a', 'Gen', 'A', 'gen.a@qa.test', true, 9000, 50,
   'America/Argentina/Buenos_Aires'),
  ('b1000000-0000-4000-8000-00000000000b', 'a1000000-0000-4000-8000-00000000000b', 'Gen', 'B', 'gen.b@qa.test', true, 9000, 50,
   'America/Argentina/Buenos_Aires'),
  ('b1000000-0000-4000-8000-00000000000c', null, 'Gen', 'Inactivo', 'gen.i@qa.test', false, 9000, 50,
   'America/Argentina/Buenos_Aires'),
  ('b1000000-0000-4000-8000-00000000000d', null, 'Gen', 'NuevaYork', 'gen.ny@qa.test', true, 9000, 50, 'America/New_York'),
  ('b1000000-0000-4000-8000-00000000000f', null, 'Gen', 'Santiago', 'gen.scl@qa.test', true, 9000, 50, 'America/Santiago');

insert into public.pacientes (id, profesional_id, apellido, nombre, honorario, duracion_min, activo) values
  ('c1000000-0000-4000-8000-000000000001', 'b1000000-0000-4000-8000-00000000000a', 'Uno', 'P', 9500, null, true),
  ('c1000000-0000-4000-8000-000000000002', 'b1000000-0000-4000-8000-00000000000a', 'Dos', 'P', 9000, null, true),
  ('c1000000-0000-4000-8000-000000000003', 'b1000000-0000-4000-8000-00000000000a', 'Tres', 'P', 9000, 45, true),
  ('c1000000-0000-4000-8000-000000000004', 'b1000000-0000-4000-8000-00000000000a', 'Cuatro', 'P', 9000, null, true),
  ('c1000000-0000-4000-8000-000000000005', 'b1000000-0000-4000-8000-00000000000a', 'Cinco', 'P', 9000, null, false),
  ('c1000000-0000-4000-8000-000000000006', 'b1000000-0000-4000-8000-00000000000a', 'Seis', 'P', 9000, null, true),
  ('c1000000-0000-4000-8000-000000000007', 'b1000000-0000-4000-8000-00000000000a', 'Siete', 'P', 9000, null, true),
  ('c1000000-0000-4000-8000-0000000000c1', 'b1000000-0000-4000-8000-00000000000c', 'Inactivo', 'P', 9000, null, true),
  ('c1000000-0000-4000-8000-0000000000d1', 'b1000000-0000-4000-8000-00000000000d', 'NY', 'P', 9000, null, true),
  ('c1000000-0000-4000-8000-0000000000f1', 'b1000000-0000-4000-8000-00000000000f', 'SCL', 'P', 9000, null, true);

-- Series (opción 4 = cada semana). P2 se da de alta después que P1 y compite por el mismo horario.
insert into public.recurrencias (id, profesional_id, paciente_id, tipo, dia_semana, hora_local, duracion_min, ancla,
                                 intervalo_semanas, vigente_desde, creada) values
  ('d1000000-0000-4000-8000-000000000001', 'b1000000-0000-4000-8000-00000000000a', 'c1000000-0000-4000-8000-000000000001',
   'cada_n_semanas', 2, '10:00', null, '2027-01-05', 1, '2027-01-05', '2026-12-01'),
  ('d1000000-0000-4000-8000-000000000002', 'b1000000-0000-4000-8000-00000000000a', 'c1000000-0000-4000-8000-000000000002',
   'cada_n_semanas', 2, '10:00', null, '2027-01-05', 1, '2027-01-05', '2026-12-02'),
  -- "Más": martes y jueves del mismo paciente; martes con duración propia (30), jueves con la del paciente (45).
  ('d1000000-0000-4000-8000-000000000031', 'b1000000-0000-4000-8000-00000000000a', 'c1000000-0000-4000-8000-000000000003',
   'cada_n_semanas', 2, '12:00', 30, '2027-01-05', 1, '2027-01-05', '2026-12-01'),
  ('d1000000-0000-4000-8000-000000000032', 'b1000000-0000-4000-8000-00000000000a', 'c1000000-0000-4000-8000-000000000003',
   'cada_n_semanas', 4, '12:00', null, '2027-01-07', 1, '2027-01-07', '2026-12-01'),
  ('d1000000-0000-4000-8000-000000000004', 'b1000000-0000-4000-8000-00000000000a', 'c1000000-0000-4000-8000-000000000004',
   'cada_n_semanas', 3, '09:00', null, '2027-01-06', 1, '2027-01-06', '2026-12-01'),
  ('d1000000-0000-4000-8000-000000000005', 'b1000000-0000-4000-8000-00000000000a', 'c1000000-0000-4000-8000-000000000005',
   'cada_n_semanas', 1, '09:00', null, '2027-01-04', 1, '2027-01-04', '2026-12-01'),
  -- Viernes 02:00: la del 01/01 ya empezó a la hora del reloj (03:15) y no se crea.
  ('d1000000-0000-4000-8000-000000000007', 'b1000000-0000-4000-8000-00000000000a', 'c1000000-0000-4000-8000-000000000007',
   'cada_n_semanas', 5, '02:00', null, '2027-01-01', 1, '2027-01-01', '2026-12-01'),
  ('d1000000-0000-4000-8000-0000000000c1', 'b1000000-0000-4000-8000-00000000000c', 'c1000000-0000-4000-8000-0000000000c1',
   'cada_n_semanas', 1, '09:00', null, '2027-01-04', 1, '2027-01-04', '2026-12-01'),
  -- Domingo 02:30 en Nueva York: el 14/03/2027 esa hora no existe.
  ('d1000000-0000-4000-8000-0000000000d1', 'b1000000-0000-4000-8000-00000000000d', 'c1000000-0000-4000-8000-0000000000d1',
   'cada_n_semanas', 7, '02:30', null, '2027-03-07', 1, '2027-03-07', '2026-12-01'),
  -- Domingo 01:30 en Nueva York: el 07/11/2027 esa hora existe dos veces.
  ('d1000000-0000-4000-8000-0000000000d2', 'b1000000-0000-4000-8000-00000000000d', 'c1000000-0000-4000-8000-0000000000d1',
   'cada_n_semanas', 7, '01:30', null, '2027-10-31', 1, '2027-10-31', '2026-12-01'),
  -- Domingo 00:30 en Santiago: el 05/09/2027 esa hora no existe.
  ('d1000000-0000-4000-8000-0000000000f1', 'b1000000-0000-4000-8000-00000000000f', 'c1000000-0000-4000-8000-0000000000f1',
   'cada_n_semanas', 7, '00:30', null, '2027-08-29', 1, '2027-08-29', '2026-12-01'),
  -- Sábado 23:30 en Santiago: el 03/04/2027 esa hora existe dos veces (a las 24:00 vuelve a las 23:00).
  ('d1000000-0000-4000-8000-0000000000f2', 'b1000000-0000-4000-8000-00000000000f', 'c1000000-0000-4000-8000-0000000000f1',
   'cada_n_semanas', 6, '23:30', null, '2027-03-27', 1, '2027-03-27', '2026-12-01');
-- La serie del sábado 23:30 termina en abril: en septiembre chocaría con la del domingo 00:30 corrida a la 01:00.
update public.recurrencias set vigente_hasta = '2027-04-30' where id = 'd1000000-0000-4000-8000-0000000000f2';

-- Bloqueos de A: día completo (martes 12/01), franja (martes 19/01 de 09:30 a 10:30) y rango (01/02 al 14/02).
insert into public.bloqueos (profesional_id, tipo, inicio, fin) values
  ('b1000000-0000-4000-8000-00000000000a', 'dia', '2027-01-12 00:00-03', '2027-01-13 00:00-03'),
  ('b1000000-0000-4000-8000-00000000000a', 'franja', '2027-01-19 09:30-03', '2027-01-19 10:30-03'),
  ('b1000000-0000-4000-8000-00000000000a', 'rango', '2027-02-01 00:00-03', '2027-02-15 00:00-03');

-- "Sin horario fijo": P6 solo tiene una extra, que cae sobre el jueves 28/01 12:00 de la serie de P3.
insert into public.turnos (profesional_id, paciente_id, origen, inicio, fin, honorario) values
  ('b1000000-0000-4000-8000-00000000000a', 'c1000000-0000-4000-8000-000000000006', 'extra',
   '2027-01-28 12:00-03', '2027-01-28 12:50-03', 9000);

create function pg_temp.foto() returns text language sql as $$
  select md5(coalesce(string_agg(t::text, '|' order by t.id), '')) from public.turnos t
$$;
create function pg_temp.turnos_de(p_recurrencia uuid) returns bigint language sql as $$
  select count(*) from public.turnos t where t.recurrencia_id = p_recurrencia
$$;

-- ---------- Primera corrida ----------
select results_eq(
  $$ select creados, conflictos from interno.generar_turnos_profesional(
       'b1000000-0000-4000-8000-00000000000a', null, '2027-01-01 03:15-03') $$,
  $$ values (36, 7) $$,
  'primera corrida: 36 turnos y 7 conflictos'
);
select ok(
  exists (select 1 from pg_catalog.pg_locks l where l.locktype = 'advisory' and l.pid = pg_catalog.pg_backend_pid()
          and l.mode = 'ExclusiveLock' and l.granted),
  'el generador tomó el lock advisory de transacción del profesional'
);
select is(
  (select array_agg(fecha_ocurrencia order by fecha_ocurrencia) from public.turnos
   where recurrencia_id = 'd1000000-0000-4000-8000-000000000001'),
  array['2027-01-05', '2027-01-26', '2027-02-16', '2027-02-23', '2027-03-02', '2027-03-09']::date[],
  'P1 (martes 10:00): saltea el día bloqueado, la franja y el rango, y llega al horizonte (14/03)'
);
select is(pg_temp.turnos_de('d1000000-0000-4000-8000-000000000002'), 0::bigint,
  'P2 compite por el mismo horario y no tiene ningún turno');
select is(
  (select array_agg(fecha_ocurrencia order by fecha_ocurrencia) from public.conflictos_agenda
   where recurrencia_id = 'd1000000-0000-4000-8000-000000000002' and resuelto is null and motivo = 'choque_horario'),
  array['2027-01-05', '2027-01-26', '2027-02-16', '2027-02-23', '2027-03-02', '2027-03-09']::date[],
  'P2: cada ocurrencia que choca queda en conflictos_agenda (ninguna se pierde en silencio)'
);
select is(
  (select count(*) from public.alertas where profesional_id = 'b1000000-0000-4000-8000-00000000000a'
     and tipo = 'conflicto' and paciente_id = 'c1000000-0000-4000-8000-000000000002'),
  6::bigint, 'P2: una alerta de conflicto por ocurrencia'
);
select is_empty(
  $$ select titulo || detalle from public.alertas
     where profesional_id = 'b1000000-0000-4000-8000-00000000000a' and tipo = 'conflicto'
       and (titulo || ' ' || detalle) ~* '\m(uno|dos|tres|seis|gen)\M' $$,
  'las alertas de conflicto no nombran pacientes ni profesionales'
);
select is(
  (select array_agg(fecha_ocurrencia order by fecha_ocurrencia) from public.turnos
   where recurrencia_id = 'd1000000-0000-4000-8000-000000000031'),
  array['2027-01-05', '2027-01-19', '2027-01-26', '2027-02-16', '2027-02-23', '2027-03-02', '2027-03-09']::date[],
  'P3 martes 12:00: la franja de las 09:30 no lo toca; el día y el rango sí'
);
select is(
  (select array_agg(fecha_ocurrencia order by fecha_ocurrencia) from public.turnos
   where recurrencia_id = 'd1000000-0000-4000-8000-000000000032'),
  array['2027-01-07', '2027-01-14', '2027-01-21', '2027-02-18', '2027-02-25', '2027-03-04', '2027-03-11']::date[],
  'P3 jueves 12:00: 10 jueves menos 04/02 y 11/02 (rango) y 28/01 (choca con la extra de P6)');
select is(
  (select fecha_ocurrencia from public.conflictos_agenda where recurrencia_id = 'd1000000-0000-4000-8000-000000000032'),
  '2027-01-28'::date, 'P3: la ocurrencia que choca con la extra queda registrada'
);
select is(
  (select count(distinct recurrencia_id) from public.turnos where paciente_id = 'c1000000-0000-4000-8000-000000000003'),
  2::bigint, 'dos series del mismo paciente generan cada una sus turnos'
);
select is(
  (select array_agg(distinct (extract(epoch from fin - inicio) / 60)::integer) from public.turnos
   where recurrencia_id = 'd1000000-0000-4000-8000-000000000031'),
  array[30], 'duración de la serie (30) antes que la del paciente'
);
select is(
  (select array_agg(distinct (extract(epoch from fin - inicio) / 60)::integer) from public.turnos
   where recurrencia_id = 'd1000000-0000-4000-8000-000000000032'),
  array[45], 'sin duración en la serie, la del paciente (45)'
);
select is(
  (select array_agg(distinct (extract(epoch from fin - inicio) / 60)::integer) from public.turnos
   where recurrencia_id = 'd1000000-0000-4000-8000-000000000001'),
  array[50], 'sin duración en la serie ni en el paciente, la del profesional (50)'
);
select is(
  (select array_agg(distinct honorario) from public.turnos where recurrencia_id = 'd1000000-0000-4000-8000-000000000001'),
  array[9500.00]::numeric[], 'honorario del paciente copiado al turno'
);
select is_empty(
  $$ select id from public.turnos
     where profesional_id = 'b1000000-0000-4000-8000-00000000000a' and recurrencia_id is not null
       and (origen <> 'serie' or estado <> 'confirmado' or ajustado_dst
            or (inicio at time zone 'America/Argentina/Buenos_Aires') <> fecha_ocurrencia + (
                 select s.hora_local from public.recurrencias s where s.id = recurrencia_id)) $$,
  'cada turno generado: origen serie, confirmado, en su fecha y hora local exactas'
);
select is(
  (select array_agg(fecha_ocurrencia order by fecha_ocurrencia) from public.turnos
   where recurrencia_id = 'd1000000-0000-4000-8000-000000000004'),
  array['2027-01-06', '2027-01-13', '2027-01-20', '2027-01-27', '2027-02-17', '2027-02-24', '2027-03-03',
        '2027-03-10']::date[],
  'P4 (miércoles 09:00): 10 miércoles menos 03/02 y 10/02 (rango)');
select is(pg_temp.turnos_de('d1000000-0000-4000-8000-000000000005'), 0::bigint, 'paciente inactivo: ningún turno');
select is(
  (select min(fecha_ocurrencia) from public.turnos where recurrencia_id = 'd1000000-0000-4000-8000-000000000007'),
  '2027-01-08'::date, 'una ocurrencia que ya empezó a la hora del reloj no se crea'
);
select is(
  (select count(*) from public.turnos where paciente_id = 'c1000000-0000-4000-8000-000000000006'),
  1::bigint, '"sin horario fijo": el generador no toca al paciente que solo tiene extras'
);
select is_empty(
  $$ select t.id from public.turnos t join public.bloqueos b on b.profesional_id = t.profesional_id
     where t.profesional_id = 'b1000000-0000-4000-8000-00000000000a'
       and t.estado in ('confirmado', 'realizado', 'ausente') and t.recurrencia_id is not null
       and b.inicio < t.fin and b.fin > t.inicio $$,
  'ningún turno generado dentro de un bloqueo'
);

-- ---------- Sesiones movidas y canceladas; segunda corrida sin cambios ----------
update public.turnos set inicio = '2027-01-14 09:00-03', fin = '2027-01-14 09:50-03', movido_desde = inicio
where recurrencia_id = 'd1000000-0000-4000-8000-000000000004' and fecha_ocurrencia = '2027-01-13';
update public.turnos set estado = 'cancelado_profesional'
where recurrencia_id = 'd1000000-0000-4000-8000-000000000004' and fecha_ocurrencia = '2027-01-20';
create temp table antes on commit drop as
select pg_temp.foto() as turnos,
       (select count(*) from public.conflictos_agenda) as conflictos,
       (select count(*) from public.alertas) as alertas;

select results_eq(
  $$ select creados, conflictos from interno.generar_turnos_profesional(
       'b1000000-0000-4000-8000-00000000000a', null, '2027-01-01 03:15-03') $$,
  $$ values (0, 0) $$,
  'segunda corrida con el mismo reloj: nada nuevo'
);
select is(pg_temp.foto(), (select turnos from antes), 'segunda corrida: los turnos quedan idénticos');
select is((select count(*) from public.conflictos_agenda), (select conflictos from antes),
  'segunda corrida: no duplica conflictos');
select is((select count(*) from public.alertas), (select alertas from antes), 'segunda corrida: no repite alertas');
select is(
  (select inicio from public.turnos where recurrencia_id = 'd1000000-0000-4000-8000-000000000004'
     and fecha_ocurrencia = '2027-01-13'),
  '2027-01-14 09:00-03'::timestamptz, 'la sesión movida no se recrea en su fecha original'
);
select is(
  (select estado from public.turnos where recurrencia_id = 'd1000000-0000-4000-8000-000000000004'
     and fecha_ocurrencia = '2027-01-20'),
  'cancelado_profesional', 'la sesión cancelada no se recrea'
);

-- ---------- Un horario que se libera no se ocupa solo mientras el conflicto siga abierto ----------
update public.turnos set estado = 'cancelado_paciente'
where recurrencia_id = 'd1000000-0000-4000-8000-000000000001' and fecha_ocurrencia = '2027-01-26';
select results_eq(
  $$ select creados, conflictos from interno.generar_turnos_profesional(
       'b1000000-0000-4000-8000-00000000000a', null, '2027-01-01 03:15-03') $$,
  $$ values (0, 0) $$,
  'con el conflicto abierto, el horario liberado no se asigna solo a P2'
);
update public.conflictos_agenda set resuelto = '2027-01-02 10:00-03'
where recurrencia_id = 'd1000000-0000-4000-8000-000000000002' and fecha_ocurrencia = '2027-01-26';
select results_eq(
  $$ select creados, conflictos from interno.generar_turnos_profesional(
       'b1000000-0000-4000-8000-00000000000a', null, '2027-01-01 03:15-03') $$,
  $$ values (1, 0) $$,
  'resuelto el conflicto sin turno, la corrida siguiente lo agenda en el horario libre'
);

-- ---------- Horizonte rodante ----------
select results_eq(
  $$ select creados > 0 from interno.generar_turnos_profesional(
       'b1000000-0000-4000-8000-00000000000a', '2030-01-01', '2027-02-01 03:15-03') $$,
  $$ values (true) $$,
  'un mes después, el horizonte avanza'
);
select is(
  (select max(fecha_ocurrencia) from public.turnos where recurrencia_id = 'd1000000-0000-4000-8000-000000000001'),
  '2027-04-13'::date, 'el horizonte llega al último martes antes del 14/04 y p_hasta no lo pasa'
);
select is(
  (select max(fecha_ocurrencia) from public.turnos where profesional_id = 'b1000000-0000-4000-8000-00000000000a'),
  '2027-04-14'::date, 'ningún turno después del horizonte (último día del mes siguiente + 14)'
);
select is(
  (select count(*) from public.turnos where recurrencia_id = 'd1000000-0000-4000-8000-000000000001'
     and fecha_ocurrencia = '2027-01-26'),
  1::bigint, 'la ocurrencia cancelada sigue siendo una sola fila'
);

-- ---------- Profesional inactivo ----------
select results_eq(
  $$ select creados, conflictos from interno.generar_turnos_profesional(
       'b1000000-0000-4000-8000-00000000000c', null, '2027-01-01 03:15-03') $$,
  $$ values (0, 0) $$,
  'profesional inactivo: no genera nada'
);

-- ---------- DST ----------
select results_eq(
  $$ select creados > 0 from interno.generar_turnos_profesional(
       'b1000000-0000-4000-8000-00000000000d', null, '2027-03-01 00:00-05') $$,
  $$ values (true) $$,
  'Nueva York genera con su propia zona'
);
select results_eq(
  $$ select fecha_ocurrencia, inicio, ajustado_dst from public.turnos
     where recurrencia_id = 'd1000000-0000-4000-8000-0000000000d1' and fecha_ocurrencia <= '2027-03-21'
     order by fecha_ocurrencia $$,
  $$ values ('2027-03-07'::date, '2027-03-07 07:30+00'::timestamptz, false),
            ('2027-03-14'::date, '2027-03-14 07:00+00'::timestamptz, true),
            ('2027-03-21'::date, '2027-03-21 06:30+00'::timestamptz, false) $$,
  'hora inexistente (02:30 del 14/03 en Nueva York): primera hora válida, 03:00, con ajustado_dst'
);
select is(
  (select array_agg(distinct (extract(epoch from fin - inicio) / 60)::integer) from public.turnos
   where recurrencia_id = 'd1000000-0000-4000-8000-0000000000d1'),
  array[50], 'la duración se mantiene en minutos reales a través del cambio de hora'
);
select results_eq(
  $$ select creados > 0 from interno.generar_turnos_profesional(
       'b1000000-0000-4000-8000-00000000000d', null, '2027-10-20 00:00-04') $$,
  $$ values (true) $$,
  'Nueva York en octubre'
);
select results_eq(
  $$ select inicio, ajustado_dst from public.turnos
     where recurrencia_id = 'd1000000-0000-4000-8000-0000000000d2' and fecha_ocurrencia = '2027-11-07' $$,
  $$ values ('2027-11-07 05:30+00'::timestamptz, false) $$,
  'hora ambigua (01:30 del 07/11 en Nueva York): la primera de las dos'
);
select results_eq(
  $$ select creados > 0 from interno.generar_turnos_profesional(
       'b1000000-0000-4000-8000-00000000000f', null, '2027-08-20 00:00-04') $$,
  $$ values (true) $$,
  'Santiago genera con su propia zona'
);
select results_eq(
  $$ select fecha_ocurrencia, inicio, ajustado_dst from public.turnos
     where recurrencia_id = 'd1000000-0000-4000-8000-0000000000f1' and fecha_ocurrencia <= '2027-09-12'
     order by fecha_ocurrencia $$,
  $$ values ('2027-08-29'::date, '2027-08-29 04:30+00'::timestamptz, false),
            ('2027-09-05'::date, '2027-09-05 04:00+00'::timestamptz, true),
            ('2027-09-12'::date, '2027-09-12 03:30+00'::timestamptz, false) $$,
  'hora inexistente (00:30 del 05/09 en Santiago): 01:00 con ajustado_dst'
);
select results_eq(
  $$ select creados > 0 from interno.generar_turnos_profesional(
       'b1000000-0000-4000-8000-00000000000f', null, '2027-03-20 00:00-03') $$,
  $$ values (true) $$,
  'Santiago en marzo, antes de volver a la hora de invierno'
);
select results_eq(
  $$ select fecha_ocurrencia, inicio, ajustado_dst from public.turnos
     where recurrencia_id = 'd1000000-0000-4000-8000-0000000000f2' and fecha_ocurrencia <= '2027-04-10'
     order by fecha_ocurrencia $$,
  $$ values ('2027-03-27'::date, '2027-03-28 02:30+00'::timestamptz, false),
            ('2027-04-03'::date, '2027-04-04 02:30+00'::timestamptz, false),
            ('2027-04-10'::date, '2027-04-11 03:30+00'::timestamptz, false) $$,
  'hora ambigua (23:30 del 03/04 en Santiago): la primera de las dos (-03), no la de invierno (-04)'
);

-- ---------- Quién ejecuta ----------
set local role anon;
select throws_ok(
  $$ select * from public.generar_turnos('b1000000-0000-4000-8000-00000000000a') $$,
  '42501', null, 'anon no ejecuta generar_turnos'
);
reset role;
set local role authenticated;
set local request.jwt.claims to '{"sub":"a1000000-0000-4000-8000-00000000000e","role":"authenticated","aal":"aal1"}';
select throws_ok(
  $$ select * from public.generar_turnos('b1000000-0000-4000-8000-00000000000a') $$,
  '42501', 'sin_permiso', 'un usuario sin consultorio no genera turnos'
);
reset role;
set local role authenticated;
set local request.jwt.claims to '{"sub":"a1000000-0000-4000-8000-00000000000b","role":"authenticated","aal":"aal1"}';
select throws_ok(
  $$ select * from public.generar_turnos('b1000000-0000-4000-8000-00000000000a') $$,
  '42501', 'sin_permiso', 'B no genera la agenda de A'
);
select throws_ok(
  $$ select * from interno.generar_turnos_profesional('b1000000-0000-4000-8000-00000000000b', null, '2020-01-01') $$,
  '42501', null, 'el núcleo con reloj elegible no es ejecutable por authenticated'
);
select lives_ok(
  $$ select * from public.generar_turnos('b1000000-0000-4000-8000-00000000000b') $$,
  'B genera su propia agenda'
);
reset role;

select * from finish();
rollback;
