-- Feriados cargados por 20261219101400 (N-24) y la revisión del día 1 (ESPECIFICACION §3.8). No borra la tabla: prueba
-- los datos reales de la migración. También el aviso de §4.8 sin próxima sesión. Datos propios del test.
begin;
create extension if not exists pgtap with schema extensions;

select plan(8);

select is(
  (select pg_catalog.count(*) from public.feriados where fecha between '2027-01-01' and '2027-12-31'),
  16::bigint, '2027: 16 feriados (sin el 20/11 ni días turísticos)'
);
select is(
  (select pg_catalog.string_agg(tipo || ':' || n, ' ' order by tipo) from (
     select tipo, pg_catalog.count(*) as n from public.feriados where fecha between '2027-01-01' and '2027-12-31'
     group by tipo) x),
  'inamovible:12 no_laborable:1 trasladable:3', '2027: 12 inamovibles, Jueves Santo no laborable y 3 trasladables'
);
select is(
  (select pg_catalog.string_agg(pg_catalog.to_char(fecha, 'MM-DD') || ':' || tipo, ' ' order by fecha) from public.feriados
   where fecha < '2027-01-01'),
  '12-07:no_laborable 12-08:inamovible 12-25:inamovible', '2026: solo desde diciembre'
);
select is_empty(
  $$ select fecha from public.feriados where fuente_url is null or fuente_url !~ '^https://www\.argentina\.gob\.ar/normativa/' $$,
  'todas las filas citan la norma en argentina.gob.ar'
);
select is(
  interno.revisar_feriados_cargados('2026-12-01 12:00Z') || ' ' || interno.revisar_feriados_cargados('2027-01-01 12:00Z')
    || ' ' || interno.revisar_feriados_cargados('2027-02-01 12:00Z'),
  '1 0 0',
  'desde noviembre del año anterior: el 1/12/2026 alerta que 2027 tiene trasladables incompletos (falta el 20/11), una sola vez'
);
select is(
  (select detalle from public.alertas where profesional_id is null and titulo = 'Revisá los feriados de 2027'),
  'Faltan feriados trasladables de 2027. Cargalos por migración desde la fuente oficial.',
  'la alerta al Super Admin dice qué falta'
);

-- "No atiendo" sin próxima sesión: el aviso no dice "Retomamos".
-- Consultorio llamado "Consultorio": el texto fijo del sistema no pasa por validar_mensaje_bloqueo.
insert into public.profesionales (id, nombre, apellido, email, activo, honorario, duracion_min, nombre_consultorio) values
  ('bf000000-0000-4000-8000-000000000001', 'Fer', 'Datos', 'fer.datos@qa.test', true, 9000, 50, 'Consultorio');
create temporary table p as
select (interno.alta_paciente('bf000000-0000-4000-8000-000000000001', '{"apellido":"Solo","nombre":"P"}', '[]',
          '2027-05-25', '10:00', '2027-05-01 12:00Z') ->> 'paciente_id')::uuid as id;
create temporary table resp as
select interno.responder_feriado('bf000000-0000-4000-8000-000000000001', '2027-05-25', 'no_atiendo', '2027-05-10 12:00Z') as v;
select is(
  (select titulo || ' | ' || cuerpo from public.notificaciones where paciente_id = (select id from p)),
  'Cambió tu turno | El martes 25 de mayo no hay turno (feriado).',
  'sin próxima sesión el aviso de §4.8 termina en "(feriado)." (y el consultorio "Consultorio" no lo rechaza)'
);
select is(
  (select pg_catalog.string_agg(pg_catalog.to_char(fecha, 'MM-DD'), ',' order by fecha) from public.feriados
   where fecha >= '2027-01-01' and not verificado),
  '02-08,02-09,03-25,03-26,06-21,08-16,10-11', 'no verificadas: Carnaval, Semana Santa y los trasladables calculados'
);

select * from finish();
rollback;
