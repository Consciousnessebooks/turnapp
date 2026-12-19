-- Backtesting del cambio de plan, resolver conflicto y borrar bloqueo (ESPECIFICACION §3.7, §3.9, §8.3; Fase 2b-2b).
-- Escenarios: 4 → 2 con opciones de qué ocurrencias quedan, 2 → 4 con un choque ("ocupado" y hueco sugerido), 1 → 2,
-- cambio a mitad de mes en America/Santiago cruzando el fin del horario de verano, conflictos resueltos a mano
-- (mover y descartar) y bloqueos borrados (lo cancelado no revive; lo que no tenía turno se genera).
-- Reloj simulado: R1 = '2027-01-01 03:15-03' (horizonte 14/03/2027) y R2 = '2027-02-01 03:15-03' (horizonte 14/04/2027).
-- Datos propios del test (no usa seed.sql).
begin;
create extension if not exists pgtap with schema extensions;

select plan(86);

insert into public.profesionales (id, nombre, apellido, email, activo, honorario, duracion_min, zona_horaria) values
  ('ba000000-0000-4000-8000-000000000001', 'Cambio', 'Plan', 'cambio.plan@qa.test', true, 9000, 50,
   'America/Argentina/Buenos_Aires'),
  ('ba000000-0000-4000-8000-000000000002', 'Cambio', 'Santiago', 'cambio.scl@qa.test', true, 9000, 50, 'America/Santiago'),
  ('ba000000-0000-4000-8000-000000000003', 'Borra', 'Rango', 'borra.rango@qa.test', true, 9000, 50,
   'America/Argentina/Buenos_Aires');

create function pg_temp.error_de(p_sql text) returns text language plpgsql as $f$
declare
  v_detalle text;
begin
  execute p_sql;
  return 'sin error';
exception when others then
  get stacked diagnostics v_detalle = pg_exception_detail;
  return sqlstate || ' ' || sqlerrm || ' ' || coalesce(v_detalle, '');
end
$f$;
create temporary table r (clave text primary key, v jsonb);
create function pg_temp.pac(p_clave text) returns uuid language sql as $f$
  select (v ->> 'paciente_id')::uuid from r where clave = p_clave
$f$;
create function pg_temp.generar(p_referencia timestamptz) returns text language sql as $f$
  select g.creados || '/' || g.conflictos
  from interno.generar_turnos_profesional('ba000000-0000-4000-8000-000000000001', null, p_referencia) g
$f$;
create function pg_temp.fechas(p_clave text, p_estado text) returns text language sql as $f$
  select pg_catalog.string_agg(pg_catalog.to_char(t.inicio at time zone 'America/Argentina/Buenos_Aires', 'MM-DD'), ','
                               order by t.inicio)
  from public.turnos t where t.paciente_id = pg_temp.pac(p_clave) and t.estado = p_estado
$f$;

-- ======================= R1: altas =======================
insert into r select 'p1', interno.alta_paciente('ba000000-0000-4000-8000-000000000001', '{"apellido":"Uno","nombre":"P"}',
  '[{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":2,"hora_local":"10:00"}]', '2027-01-05', null,
  '2027-01-01 03:15-03');
insert into r select 'p2', interno.alta_paciente('ba000000-0000-4000-8000-000000000001', '{"apellido":"Dos","nombre":"P"}',
  '[{"tipo":"cada_n_semanas","intervalo_semanas":2,"dia_semana":4,"hora_local":"15:00"}]', '2027-01-07', null,
  '2027-01-01 03:15-03');
insert into r select 'p3', interno.alta_paciente('ba000000-0000-4000-8000-000000000001', '{"apellido":"Tres","nombre":"P"}',
  '[]', '2027-01-28', '15:00', '2027-01-01 03:15-03');
insert into r select 'p4', interno.alta_paciente('ba000000-0000-4000-8000-000000000001', '{"apellido":"Cuatro","nombre":"P"}',
  '[{"tipo":"mensual_ordinal","dia_semana":3,"hora_local":"09:00"}]', '2027-01-06', null, '2027-01-01 03:15-03');
select is(
  (select pg_catalog.string_agg(v ->> 'turnos', ',' order by clave) from r),
  '10,5,1,3', 'altas: semanal (10), cada 2 semanas (5), una extra (1) y 1 por mes (3)'
);

-- ======================= 4 → 2 (P1, desde el martes 2 de febrero) =======================
create temporary table antes as
select (select pg_catalog.count(*) from public.turnos) as turnos, (select pg_catalog.count(*) from public.recurrencias) as series,
       (select pg_catalog.count(*) from public.notificaciones) as avisos;
insert into r select 'prop_4a2', interno.proponer_cambio_plan('ba000000-0000-4000-8000-000000000001', pg_temp.pac('p1'),
  '[{"tipo":"cada_n_semanas","intervalo_semanas":2,"dia_semana":2,"hora_local":"10:00"}]', '2027-02-02', null,
  '2027-01-01 03:15-03');
select is(
  (select (v ->> 'sentido') || ' ' || pg_catalog.jsonb_array_length(v -> 'bajas') || ' '
          || pg_catalog.jsonb_array_length(v -> 'nuevas') || ' ' || pg_catalog.jsonb_array_length(v -> 'liberados') || ' '
          || pg_catalog.jsonb_array_length(v -> 'opciones') || ' ' || (v ->> 'hasta')
   from r where clave = 'prop_4a2'),
  'baja 9 5 4 2 2027-03-30', 'propuesta 4 → 2: 9 bajas, 5 nuevas, 4 horarios liberados y 2 opciones (8 semanas)'
);
select is(
  (select pg_catalog.array_agg((x #>> '{}')::timestamptz order by (x #>> '{}')::timestamptz)
   from r, pg_catalog.jsonb_array_elements(v -> 'liberados') x where clave = 'prop_4a2'),
  array['2027-02-09 10:00-03', '2027-02-23 10:00-03', '2027-03-09 10:00-03', '2027-03-23 10:00-03']::timestamptz[],
  'liberados: los martes 9 y 23 de febrero y 9 y 23 de marzo a las 10:00'
);
select is(
  (select v -> 'opciones' -> 1 -> 'fechas' from r where clave = 'prop_4a2'),
  '["2027-02-09", "2027-02-23", "2027-03-09", "2027-03-23"]'::jsonb,
  'la segunda opción deja los martes 9 y 23 (en vez de 2 y 16)'
);
select is(
  (select pg_catalog.count(*) from r, pg_catalog.jsonb_array_elements(v -> 'nuevas') x
   where clave = 'prop_4a2' and x ->> 'estado' <> 'libre'),
  0::bigint, 'los turnos que se dan de baja no cuentan como ocupados'
);
select is(
  (select pg_catalog.count(*) from public.turnos)::text || ' ' || (select pg_catalog.count(*) from public.recurrencias)
    || ' ' || (select pg_catalog.count(*) from public.notificaciones),
  (select turnos || ' ' || series || ' ' || avisos from antes), 'la propuesta no tiene efectos'
);
insert into r select 'apl_4a2', interno.aplicar_cambio_plan('ba000000-0000-4000-8000-000000000001', pg_temp.pac('p1'),
  '[{"tipo":"cada_n_semanas","intervalo_semanas":2,"dia_semana":2,"hora_local":"10:00","ancla":"2027-02-09"}]',
  '2027-02-02', null, '2027-01-01 03:15-03');
select is(
  (select v - 'series_nuevas' from r where clave = 'apl_4a2'),
  '{"desde": "2027-02-02", "turnos_cancelados": 6, "series_cerradas": 1, "conflictos_resueltos": 0, "turnos_nuevos": 3,
    "conflictos": 0, "cobertura": "sin_avisos"}'::jsonb,
  'aplicar 4 → 2 con la opción elegida: 6 cancelados, 3 nuevos'
);
select is(
  pg_temp.fechas('p1', 'confirmado') || ' | ' || pg_temp.fechas('p1', 'cancelado_cambio_plan'),
  '01-05,01-12,01-19,01-26,02-09,02-23,03-09 | 02-02,02-09,02-16,02-23,03-02,03-09',
  'el pasado queda; desde el 2/2 la serie vieja queda cancelado_cambio_plan y la nueva va 9, 23 y 9'
);
select is(
  (select pg_catalog.string_agg(coalesce(vigente_hasta::text, 'abierta') || '/' || vigente_desde, ' ' order by creada, vigente_desde)
   from public.recurrencias where paciente_id = pg_temp.pac('p1')),
  '2027-02-01/2027-01-05 abierta/2027-02-02', 'serie vieja cerrada el día anterior; la nueva desde el 2/2'
);
select is(
  (select pg_catalog.count(*) || ' | ' || pg_catalog.min(titulo) || ' | ' || pg_catalog.min(cuerpo) from public.notificaciones
   where paciente_id = pg_temp.pac('p1')),
  '1 | Cambió tu turno | Desde el martes 9 de febrero a las 10:00 cambian tus turnos. Tocá para ver tus fechas.',
  'un solo aviso "Cambió tu turno", nunca uno por turno'
);
select is(
  (select pg_catalog.count(*) from public.turnos_eventos e join public.turnos t on t.id = e.turno_id
   where t.paciente_id = pg_temp.pac('p1') and e.evento = 'cambio_plan' and e.actor = 'profesional'),
  6::bigint, 'un evento cambio_plan por turno cancelado'
);
select is(pg_temp.generar('2027-01-01 03:15-03'), '0/0', 'el generador después del cambio no recrea nada');

-- ======================= 2 → 4 con choque (P2, desde el jueves 14 de enero) =======================
insert into r select 'prop_2a4', interno.proponer_cambio_plan('ba000000-0000-4000-8000-000000000001', pg_temp.pac('p2'),
  '[{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":4,"hora_local":"15:00"}]', '2027-01-14', null,
  '2027-01-01 03:15-03');
select is(
  (select v ->> 'sentido' from r where clave = 'prop_2a4'), 'sube', 'propuesta 2 → 4: sube'
);
select is(
  (select x from r, pg_catalog.jsonb_array_elements(v -> 'nuevas') x
   where clave = 'prop_2a4' and x ->> 'estado' = 'ocupado'),
  pg_catalog.jsonb_build_object('serie', 1, 'fecha', '2027-01-28', 'inicio', '2027-01-28 15:00-03'::timestamptz,
    'fin', '2027-01-28 15:50-03'::timestamptz, 'estado', 'ocupado', 'hueco', '2027-01-28 15:50-03'::timestamptz),
  'el choque dice "ocupado", sin datos del otro paciente, y sugiere el hueco más cercano'
);
select is(
  (select pg_catalog.jsonb_array_length(v -> 'opciones') from r where clave = 'prop_2a4'), 0,
  'una serie semanal no tiene opciones de qué ocurrencias quedan'
);
insert into r select 'apl_2a4', interno.aplicar_cambio_plan('ba000000-0000-4000-8000-000000000001', pg_temp.pac('p2'),
  '[{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":4,"hora_local":"15:00"}]', '2027-01-14', null,
  '2027-01-01 03:15-03');
select is(
  (select (v ->> 'turnos_cancelados') || ' ' || (v ->> 'turnos_nuevos') || ' ' || (v ->> 'conflictos') from r
   where clave = 'apl_2a4'),
  '4 8 1', 'aplicar 2 → 4: 4 cancelados, 8 nuevos y el choque del 28/01 en conflictos_agenda'
);
select is(
  pg_temp.fechas('p2', 'confirmado'),
  '01-07,01-14,01-21,02-04,02-11,02-18,02-25,03-04,03-11', 'todos los jueves salvo el 28/01 (ocupado)'
);

-- ======================= 1 → 2 (P4) =======================
select is(
  interno.proponer_cambio_plan('ba000000-0000-4000-8000-000000000001', pg_temp.pac('p4'),
    '[{"tipo":"semanas_del_mes","semanas":[1,3],"dia_semana":3,"hora_local":"09:00"}]', null, null,
    '2027-01-01 03:15-03') ->> 'desde',
  '2027-01-06', 'sin fecha, el cambio va desde la próxima sesión'
);
select is(
  interno.proponer_cambio_plan('ba000000-0000-4000-8000-000000000001', pg_temp.pac('p4'),
    '[{"tipo":"semanas_del_mes","semanas":[1,3],"dia_semana":3,"hora_local":"09:00"}]', '2027-02-01', null,
    '2027-01-01 03:15-03') ->> 'sentido',
  'sube', 'propuesta 1 → 2: sube'
);
select throws_ok(
  $$ select interno.aplicar_cambio_plan('ba000000-0000-4000-8000-000000000001', pg_temp.pac('p4'), '[]', '2026-12-31',
       null, '2027-01-01 03:15-03') $$,
  '22023', 'fecha_pasada', 'un cambio desde una fecha pasada se rechaza'
);
select throws_ok(
  $$ select interno.aplicar_cambio_plan('ba000000-0000-4000-8000-000000000001', pg_temp.pac('p4'),
       '[{"tipo":"cada_n_semanas","dia_semana":3,"hora_local":"09:00"}]', '2027-02-01', null, '2027-01-01 03:15-03') $$,
  '22023', 'series_invalidas', 'una serie cada N semanas sin N se rechaza antes de tocar nada'
);
select throws_ok(
  $$ select interno.proponer_cambio_plan('ba000000-0000-4000-8000-000000000001', pg_temp.pac('p4'),
       '[{"tipo":"cada_n_semanas","intervalo_semanas":2,"dia_semana":3,"hora_local":"09:00","ancla":"2027-02-02"}]',
       '2027-02-01', null, '2027-01-01 03:15-03') $$,
  '22023', 'series_invalidas', 'un ancla que no cae en el día de la serie se rechaza'
);
select is(
  (select pg_catalog.count(*) filter (where e = '22023 series_invalidas ') || '/' || pg_catalog.count(*)
   from (values
     ('[{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":"lunes","hora_local":"09:00"}]'),
     ('[{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":8,"hora_local":"09:00"}]'),
     ('[{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":3,"hora_local":"25:00"}]'),
     ('[{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":3,"hora_local":"9 hs"}]'),
     ('[{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":3,"hora_local":"09:00","ancla":"2027-02-31"}]'),
     ('[{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":3,"hora_local":"09:00","ancla":"mañana"}]'),
     ('[{"tipo":"cada_n_semanas","intervalo_semanas":"dos","dia_semana":3,"hora_local":"09:00"}]'),
     ('[{"tipo":"cada_n_semanas","intervalo_semanas":13,"dia_semana":3,"hora_local":"09:00"}]'),
     ('[{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":3,"hora_local":"09:00","duracion_min":5}]'),
     ('[{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":3,"hora_local":"09:00","duracion_min":300}]'),
     ('[{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":3,"hora_local":"09:00","duracion_min":"media hora"}]'),
     ('[{"tipo":"mensual_ordinal","dia_semana":3,"hora_local":"09:00","ordinal":"primero"}]'),
     ('[{"tipo":"mensual_ordinal","dia_semana":3,"hora_local":"09:00","ordinal":5}]'),
     ('[{"tipo":"semanas_del_mes","dia_semana":3,"hora_local":"09:00","semanas":[1,1]}]'),
     ('[{"tipo":"semanas_del_mes","dia_semana":3,"hora_local":"09:00","semanas":[5]}]'),
     ('[{"tipo":"semanas_del_mes","dia_semana":3,"hora_local":"09:00","semanas":["x"]}]'),
     ('[{"tipo":"semanas_del_mes","dia_semana":3,"hora_local":"09:00","semanas":[]}]'),
     ('{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":3,"hora_local":"09:00"}'),
     ('[{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":3,"hora_local":"09:00","color":"rojo"}]')
   ) as v (plan)
   cross join lateral (select pg_temp.error_de(pg_catalog.format(
     $f$ select interno.proponer_cambio_plan('ba000000-0000-4000-8000-000000000001', pg_temp.pac('p4'), %L, '2027-02-01',
         null, '2027-01-01 03:15-03') $f$, v.plan)) as e) x),
  '19/19', 'formatos inválidos (día, hora, ancla, N, duración, ordinal, semanas, claves): siempre 22023 series_invalidas'
);
select is(
  pg_temp.error_de($$ select interno.proponer_cambio_plan('ba000000-0000-4000-8000-000000000001', pg_temp.pac('p4'),
    '[{"tipo":"semanas_del_mes","dia_semana":3,"hora_local":"09:00:00","semanas":["2","4"],"duracion_min":240}]',
    '2027-02-01', null, '2027-01-01 03:15-03') $$),
  'sin error', 'los bordes válidos pasan: hora con segundos, semanas como texto, 240 minutos'
);
insert into r select 'apl_1a2', interno.aplicar_cambio_plan('ba000000-0000-4000-8000-000000000001', pg_temp.pac('p4'),
  '[{"tipo":"semanas_del_mes","semanas":[1,3],"dia_semana":3,"hora_local":"09:00"}]', '2027-02-01', null,
  '2027-01-01 03:15-03');
select is(
  pg_temp.fechas('p4', 'confirmado') || ' | ' || pg_temp.fechas('p4', 'cancelado_cambio_plan'),
  '01-06,02-03,02-17,03-03 | 02-03,03-03', 'aplicar 1 → 2: 1ª y 3ª semana desde febrero'
);
select is(
  interno.aplicar_cambio_plan('ba000000-0000-4000-8000-000000000001', pg_temp.pac('p3'), '[]', '2027-02-01', null,
                              '2027-01-01 03:15-03')
    || pg_catalog.jsonb_build_object('avisos', (select pg_catalog.count(*) from public.notificaciones
                                                where paciente_id = pg_temp.pac('p3') and tipo = 'cambio')),
  '{"desde": "2027-02-01", "turnos_cancelados": 0, "series_cerradas": 0, "conflictos_resueltos": 0, "series_nuevas": [],
    "turnos_nuevos": 0, "conflictos": 0, "cobertura": null, "avisos": 0}'::jsonb,
  '"Sin horario fijo" a quien no tenía series: sin aviso "Cambió tu turno" ni cobertura'
);

-- ======================= Resolver conflictos =======================
select is(
  (select c.recurrencia_id = (r.v -> 'series_nuevas' ->> 0)::uuid and c.fecha_ocurrencia = '2027-01-28'
   from public.conflictos_agenda c, r
   where r.clave = 'apl_2a4' and c.paciente_id = pg_temp.pac('p2') and c.resuelto is null),
  true, 'el conflicto abierto es la ocurrencia del 28/01 de la serie nueva'
);
create temporary table conflicto as
select c.id from public.conflictos_agenda c where c.paciente_id = pg_temp.pac('p2') and c.resuelto is null;
select is(
  pg_temp.error_de($$ select interno.resolver_conflicto('ba000000-0000-4000-8000-000000000001',
    (select id from conflicto), 'mover', '2027-01-28', '15:20', '2027-01-01 03:15-03') $$),
  '23P01 choque_horario 2027-01-28T18:50:00Z', 'mover un conflicto a un horario ocupado choca y sugiere el hueco'
);
select throws_ok(
  $$ select interno.resolver_conflicto('ba000000-0000-4000-8000-000000000001', (select id from conflicto), 'olvidar',
       null, null, '2027-01-01 03:15-03') $$,
  '22023', 'accion_invalida', 'una acción desconocida se rechaza'
);
insert into r select 'res_mover', interno.resolver_conflicto('ba000000-0000-4000-8000-000000000001',
  (select id from conflicto), 'mover', '2027-01-28', '17:00', '2027-01-01 03:15-03');
select is(
  (select t.estado || ' ' || t.fecha_ocurrencia || ' ' || (t.movido_desde = '2027-01-28 15:00-03') || ' '
          || (t.inicio = '2027-01-28 17:00-03')
   from public.turnos t where t.id = (select (v ->> 'turno_id')::uuid from r where clave = 'res_mover')),
  'confirmado 2027-01-28 true true', 'mover el conflicto agenda la ocurrencia con movido_desde = horario del patrón'
);
select is(
  (select titulo || ' | ' || cuerpo from public.notificaciones
   where turno_id = (select (v ->> 'turno_id')::uuid from r where clave = 'res_mover')),
  'Tu turno cambió de horario | Tu turno del jueves 28 de enero a las 15:00 pasa al jueves 28 de enero a las 17:00.',
  'y avisa al paciente'
);
select throws_ok(
  $$ select interno.resolver_conflicto('ba000000-0000-4000-8000-000000000001', (select id from conflicto), 'descartar',
       null, null, '2027-01-01 03:15-03') $$,
  'P0001', 'conflicto_resuelto', 'un conflicto ya resuelto no se resuelve otra vez'
);

-- ======================= Bloqueos borrados =======================
insert into r select 'b_feb', interno.crear_bloqueo('ba000000-0000-4000-8000-000000000001', 'dia', '2027-02-17', null, null,
  null, null, '2027-01-01 03:15-03');
insert into r select 'b_mar', interno.crear_bloqueo('ba000000-0000-4000-8000-000000000001', 'dia', '2027-03-17', null, null,
  null, null, '2027-01-01 03:15-03');
insert into r select 'b_hoy', interno.crear_bloqueo('ba000000-0000-4000-8000-000000000001', 'dia', '2027-01-01', null, null,
  null, null, '2027-01-01 03:15-03');
select is(
  interno.borrar_bloqueo('ba000000-0000-4000-8000-000000000001', (select (v ->> 'bloqueo_id')::uuid from r where clave = 'b_feb'),
                         '2027-01-01 03:15-03'),
  pg_catalog.jsonb_build_object('bloqueo_id', (select (v ->> 'bloqueo_id')::uuid from r where clave = 'b_feb'),
                                'turnos_cancelados', 1, 'creados', 0, 'conflictos', 0, 'pacientes_avisados', 0),
  'borrar un bloqueo futuro: el turno que canceló sigue cancelado y no se regenera'
);
select is(
  (select estado from public.turnos where paciente_id = pg_temp.pac('p4') and fecha_ocurrencia = '2027-02-17'),
  'cancelado_bloqueo', 'el paciente ya fue avisado: el turno no revive solo'
);
select throws_ok(
  $$ select interno.borrar_bloqueo('ba000000-0000-4000-8000-000000000001',
       (select (v ->> 'bloqueo_id')::uuid from r where clave = 'b_hoy'), '2027-01-01 03:15-03') $$,
  '22023', 'bloqueo_empezado', 'un bloqueo que ya empezó no se borra'
);

-- ======================= R2: el generador, el bloqueo de marzo y descartar =======================
select is(
  pg_temp.generar('2027-02-01 03:15-03') || ' '
    || (select pg_catalog.count(*) from public.turnos where paciente_id = pg_temp.pac('p4') and fecha_ocurrencia = '2027-03-17'),
  '7/0 0', 'R2: el generador crea 7 turnos hasta el 14/04 (P1 2, P2 4, P4 1) y saltea el 17/03 bloqueado'
);
select is(
  (select v ->> 'creados' from (select interno.borrar_bloqueo('ba000000-0000-4000-8000-000000000001',
     (select (v ->> 'bloqueo_id')::uuid from r where clave = 'b_mar'), '2027-02-01 03:15-03') as v) x),
  '1', 'borrar el bloqueo genera la ocurrencia que no tenía turno'
);
select is(
  (select estado from public.turnos where paciente_id = pg_temp.pac('p4') and fecha_ocurrencia = '2027-03-17'),
  'confirmado', 'el 17/03 queda confirmado'
);
select is(
  (select pg_catalog.string_agg(titulo || ' | ' || cuerpo, ' / ') from public.notificaciones
   where paciente_id = pg_temp.pac('p4') and cuerpo like 'Tenés turno%'),
  'Cambió tu turno | Tenés turno el miércoles 17 de marzo a las 09:00. Tocá para ver tus fechas.',
  'y le avisa al paciente que vuelve a tener ese turno (nunca aparece en silencio)'
);
select lives_ok(
  $$ select interno.agregar_extra('ba000000-0000-4000-8000-000000000001', pg_temp.pac('p3'), '2027-04-15', '15:00', null,
       null, '2027-02-01 03:15-03') $$,
  'una extra más allá del horizonte en el horario de P2'
);
select is(pg_temp.generar('2027-03-01 03:15-03'), '8/1', 'R3: la ocurrencia del 15/04 de P2 queda en conflicto');
insert into r select 'res_desc', interno.resolver_conflicto('ba000000-0000-4000-8000-000000000001',
  (select c.id from public.conflictos_agenda c where c.paciente_id = pg_temp.pac('p2') and c.resuelto is null),
  'descartar', null, null, '2027-03-01 03:15-03');
select is(
  (select t.estado || ' ' || t.fecha_ocurrencia || ' ' || (t.inicio = '2027-04-15 15:00-03')
   from public.turnos t where t.id = (select (v ->> 'turno_id')::uuid from r where clave = 'res_desc')),
  'cancelado_profesional 2027-04-15 true', 'descartar deja la ocurrencia cancelada en su horario'
);
select is(pg_temp.generar('2027-03-01 03:15-03'), '0/0', 'y el generador no la vuelve a intentar');
select is(
  (select pg_catalog.count(*) from public.notificaciones
   where turno_id = (select (v ->> 'turno_id')::uuid from r where clave = 'res_desc')),
  0::bigint, 'descartar no avisa (esa sesión nunca se le confirmó)'
);
select is(
  (select pg_catalog.count(*) filter (where d.descartado) || ' ' || pg_catalog.count(*) filter (where not d.descartado)
   from public.turnos t
   cross join lateral (select exists (select 1 from public.turnos_eventos e
                                      where e.turno_id = t.id and e.profesional_id = t.profesional_id
                                        and e.evento = 'conflicto_descartado') as descartado) d
   where t.profesional_id = 'ba000000-0000-4000-8000-000000000001' and t.estado = 'cancelado_profesional'),
  '1 0', 'el turno de descartar se distingue de una cancelación real por su evento conflicto_descartado (predicado del portal)'
);

-- ======================= Santiago: cambio a mitad de mes cruzando el fin del horario de verano =======================
insert into r select 'scl', interno.alta_paciente('ba000000-0000-4000-8000-000000000002', '{"apellido":"Scl","nombre":"P"}',
  '[{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":1,"hora_local":"10:00"}]', '2027-03-01', null,
  '2027-03-01 09:00-03');
insert into r select 'scl_apl', interno.aplicar_cambio_plan('ba000000-0000-4000-8000-000000000002', pg_temp.pac('scl'),
  '[{"tipo":"cada_n_semanas","intervalo_semanas":2,"dia_semana":1,"hora_local":"18:00"}]', '2027-03-15', null,
  '2027-03-01 09:00-03');
select is(
  (select pg_catalog.string_agg(pg_catalog.to_char(t.inicio at time zone 'America/Santiago', 'MM-DD HH24:MI'), ','
                                order by t.inicio)
   from public.turnos t where t.paciente_id = pg_temp.pac('scl') and t.estado = 'confirmado'),
  '03-01 10:00,03-08 10:00,03-15 18:00,03-29 18:00,04-12 18:00,04-26 18:00,05-10 18:00',
  'Santiago: el pasado a las 10:00 y desde el 15/03 cada 2 semanas a las 18:00 locales'
);
select is(
  (select pg_catalog.count(distinct pg_catalog.to_char(t.inicio at time zone 'UTC', 'HH24:MI')) from public.turnos t
   where t.paciente_id = pg_temp.pac('scl') and t.estado = 'confirmado' and t.inicio >= '2027-03-15'),
  2::bigint, 'las 18:00 locales caen en dos horas UTC distintas antes y después del cambio de horario'
);
select is(
  (select pg_catalog.count(*) from public.turnos t where t.paciente_id = pg_temp.pac('scl')
     and t.estado = 'cancelado_cambio_plan'),
  9::bigint, 'los 9 lunes a las 10:00 desde el 15/03 hasta el horizonte (14/05) quedan cancelado_cambio_plan'
);

-- ======================= Santiago: próxima sesión cruzando el fin del horario de verano (N-22) =======================
-- El domingo 4/04/2027 Santiago pasa de -03 a -04. La serie nueva de Scl es cada 2 semanas los lunes a las 18:00.
select is(
  interno.proxima_sesion('ba000000-0000-4000-8000-000000000002', pg_temp.pac('scl'), '2027-03-30 00:00-03',
                         'America/Santiago'),
  '2027-04-12 18:00-04'::timestamptz, 'proxima_sesion después del cambio de hora: 18:00 locales con el offset -04'
);
select is(
  interno.proxima_sesion('ba000000-0000-4000-8000-000000000002', pg_temp.pac('scl'), '2027-05-11 00:00-04',
                         'America/Santiago'),
  '2027-05-24 18:00-04'::timestamptz, 'más allá del horizonte sale de la serie, con la misma paridad y hora local'
);
insert into r select 'scl_bloq', interno.crear_bloqueo('ba000000-0000-4000-8000-000000000002', 'rango', '2027-03-29',
  '2027-04-05', null, null, null, '2027-03-01 09:00-03');
select is(
  (select titulo || ' | ' || cuerpo from public.notificaciones
   where dedupe_key = 'bloqueo:' || (select v ->> 'bloqueo_id' from r where clave = 'scl_bloq') || ':' || pg_temp.pac('scl')),
  'No hay turnos esos días | Del 29 de marzo al 5 de abril no hay turnos. Retomamos el lunes 12 de abril a las 18:00.',
  'el aviso de un bloqueo que cruza el cambio de hora retoma a las 18:00 locales'
);

-- ======================= Bloqueo sin próxima sesión (N-22) =======================
-- Pacientes sin horario fijo con una sola extra, que cae adentro del bloqueo: no hay próxima sesión.
insert into r select 'p6', interno.alta_paciente('ba000000-0000-4000-8000-000000000001', '{"apellido":"Seis","nombre":"P"}',
  '[]', '2027-03-24', '11:00', '2027-03-01 03:15-03');
insert into r select 'p7', interno.alta_paciente('ba000000-0000-4000-8000-000000000001', '{"apellido":"Siete","nombre":"P"}',
  '[]', '2027-03-26', '11:00', '2027-03-01 03:15-03');
insert into r select 'b_p6', interno.crear_bloqueo('ba000000-0000-4000-8000-000000000001', 'dia', '2027-03-24', null, null,
  null, 'No atiendo ese día. Seguimos en el {proxima}.', '2027-03-01 03:15-03');
insert into r select 'b_p7', interno.crear_bloqueo('ba000000-0000-4000-8000-000000000001', 'dia', '2027-03-26', null, null,
  null, null, '2027-03-01 03:15-03');
select is(
  (select pg_catalog.jsonb_array_length(v -> 'afectados') from r where clave = 'b_p6')
    || ' ' || (select pg_catalog.jsonb_array_length(v -> 'afectados') from r where clave = 'b_p7'),
  '1 1', 'cada bloqueo afecta solo al paciente de la extra'
);
select is(
  (select cuerpo from public.notificaciones
   where dedupe_key = 'bloqueo:' || (select v ->> 'bloqueo_id' from r where clave = 'b_p6') || ':' || pg_temp.pac('p6')),
  'No atiendo ese día. Seguimos en el próximo turno que acordemos.',
  'mensaje propio con {proxima} y sin próxima sesión: "próximo turno que acordemos"'
);
select is(
  (select cuerpo from public.notificaciones
   where dedupe_key = 'bloqueo:' || (select v ->> 'bloqueo_id' from r where clave = 'b_p7') || ':' || pg_temp.pac('p7')),
  'Se canceló tu turno del viernes 26 de marzo a las 11:00.',
  'texto por defecto sin próxima sesión: no dice "Retomamos"'
);

-- ======================= Cambio de plan: no toca el pasado, las extras ni el turno que ya empezó =======================
insert into r select 'p5', interno.alta_paciente('ba000000-0000-4000-8000-000000000001', '{"apellido":"Cinco","nombre":"P"}',
  '[{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":5,"hora_local":"12:00"}]', '2027-03-05', null,
  '2027-03-01 03:15-03');
select lives_ok(
  $$ select interno.agregar_extra('ba000000-0000-4000-8000-000000000001', pg_temp.pac('p5'), '2027-03-17', '12:00', null,
       null, '2027-03-01 03:15-03'),
            interno.marcar_asistencia('ba000000-0000-4000-8000-000000000001',
       (select id from public.turnos where paciente_id = pg_temp.pac('p5') and fecha_ocurrencia = '2027-03-05'),
       'realizado', '2027-03-06 03:15-03') $$,
  'P5: una extra el 17/03 y la primera sesión marcada realizada'
);
create temporary table p5_antes as
select t.id, t.estado, t.inicio, t.fin, t.honorario from public.turnos t
where t.paciente_id = pg_temp.pac('p5') and (t.origen = 'extra' or t.inicio < '2027-03-12 12:20-03');
-- Referencia: viernes 12/03 a las 12:20, con la sesión de las 12:00 ya empezada; el cambio va desde ese mismo día.
-- N-23: la sesión de las 12:00 queda y la serie nueva arranca el 13/03 (nunca dos sesiones de plan el mismo día).
select is(
  (select pg_catalog.count(*) from pg_catalog.jsonb_array_elements(interno.proponer_cambio_plan(
     'ba000000-0000-4000-8000-000000000001', pg_temp.pac('p5'),
     '[{"tipo":"cada_n_semanas","intervalo_semanas":2,"dia_semana":5,"hora_local":"16:00"}]', '2027-03-12', null,
     '2027-03-12 12:20-03') -> 'nuevas') x where x ->> 'fecha' = '2027-03-12'),
  0::bigint, 'P5: la propuesta no lista el 12/03 como fecha nueva (ese día ya tiene su sesión empezada)'
);
insert into r select 'apl_p5', interno.aplicar_cambio_plan('ba000000-0000-4000-8000-000000000001', pg_temp.pac('p5'),
  '[{"tipo":"cada_n_semanas","intervalo_semanas":2,"dia_semana":5,"hora_local":"16:00"}]', '2027-03-12', null,
  '2027-03-12 12:20-03');
select is(
  (select v - 'series_nuevas' from r where clave = 'apl_p5'),
  '{"desde": "2027-03-12", "turnos_cancelados": 8, "series_cerradas": 1, "conflictos_resueltos": 0, "turnos_nuevos": 3,
    "conflictos": 0, "cobertura": "sin_avisos"}'::jsonb,
  'P5: 8 viernes futuros cancelados (19/03 a 14/05 sin el 26/03 bloqueado) y 3 nuevos cada 2 semanas a las 16:00'
);
select is(
  pg_temp.fechas('p5', 'realizado') || ' | ' || pg_temp.fechas('p5', 'confirmado'),
  '03-05 | 03-12,03-17,04-09,04-23,05-07',
  'el pasado y el turno que ya empezó quedan, la extra sigue y la serie nueva arranca el 13/03 (9/04, 23/04 y 7/05; el 26/03 está bloqueado)'
);
select is_empty(
  $$ select id, estado, inicio, fin, honorario from p5_antes
     except
     select t.id, t.estado, t.inicio, t.fin, t.honorario from public.turnos t where t.paciente_id = pg_temp.pac('p5') $$,
  'la extra, el realizado y la sesión empezada no cambian en nada'
);
select is(
  (select pg_catalog.count(*) from public.notificaciones where paciente_id = pg_temp.pac('p5'))
    || ' ' || (select pg_catalog.count(*) from public.alertas where paciente_id = pg_temp.pac('p5') and leida is null),
  '1 1', 'un solo aviso por el cambio entero y una sola alerta "Avisale por WhatsApp" (sin avisos activos)'
);
select is(
  (select cuerpo from public.notificaciones where paciente_id = pg_temp.pac('p5')),
  'Desde el viernes 9 de abril a las 16:00 cambian tus turnos. Tocá para ver tus fechas.',
  'P5: el aviso nombra la primera fecha nueva (desde nueva_desde, nunca el 12/03 que conserva su sesión)'
);

-- ======================= "Más": cambiar solo una de dos series (p_recurrencia_id) =======================
insert into r select 'p8', interno.alta_paciente('ba000000-0000-4000-8000-000000000001', '{"apellido":"Ocho","nombre":"P"}',
  '[{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":1,"hora_local":"11:00"},
    {"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":3,"hora_local":"11:00"}]', '2027-03-08', null,
  '2027-03-01 03:15-03');
create temporary table p8_series as
select r.id, r.dia_semana from public.recurrencias r where r.paciente_id = pg_temp.pac('p8');
create temporary table p8_lunes_antes as
select t.id, t.estado, t.inicio from public.turnos t
where t.recurrencia_id = (select id from p8_series where dia_semana = 1);
select throws_ok(
  $$ select interno.aplicar_cambio_plan('ba000000-0000-4000-8000-000000000001', pg_temp.pac('p8'), '[]', '2027-03-15',
       (select r.id from public.recurrencias r where r.paciente_id = pg_temp.pac('p5') and r.vigente_hasta is null),
       '2027-03-01 03:15-03') $$,
  '42501', 'sin_permiso', 'una serie de otro paciente del mismo consultorio no sirve como p_recurrencia_id'
);
insert into r select 'apl_p8', interno.aplicar_cambio_plan('ba000000-0000-4000-8000-000000000001', pg_temp.pac('p8'),
  '[{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":4,"hora_local":"11:00"}]', '2027-03-15',
  (select id from p8_series where dia_semana = 3), '2027-03-01 03:15-03');
select is(
  (select (v ->> 'series_cerradas') || ' ' || (v ->> 'turnos_cancelados') from r where clave = 'apl_p8')
    || ' ' || (select pg_catalog.string_agg(r.dia_semana || ':' || coalesce(r.vigente_hasta::text, 'abierta'), ' '
                                            order by r.dia_semana)
               from public.recurrencias r where r.paciente_id = pg_temp.pac('p8')),
  '1 8 1:abierta 3:2027-03-14 4:abierta',
  'solo se cierra la serie de los miércoles (8 cancelados desde el 17/03, el 24/03 estaba bloqueado); la de los lunes sigue abierta'
);
select is_empty(
  $$ select id, estado, inicio from p8_lunes_antes
     except
     select t.id, t.estado, t.inicio from public.turnos t where t.paciente_id = pg_temp.pac('p8') $$,
  'los turnos de los lunes no cambian'
);
select is(
  (select pg_catalog.count(*) from public.notificaciones where paciente_id = pg_temp.pac('p8')),
  1::bigint, 'cambiar una de dos series también deja un solo aviso'
);
select is(
  pg_temp.error_de($$ select interno.proponer_cambio_plan('ba000000-0000-4000-8000-000000000001', pg_temp.pac('p7'), '[]',
    '2027-03-15', null, '2027-03-01 03:15-03') $$)
    || '|' || pg_temp.error_de($$ select interno.baja_paciente('ba000000-0000-4000-8000-000000000001', pg_temp.pac('p7'),
    '2027-03-01 03:15-03') $$)
    || '|' || pg_temp.error_de($$ select interno.aplicar_cambio_plan('ba000000-0000-4000-8000-000000000001',
    pg_temp.pac('p7'), '[]', '2027-03-15', null, '2027-03-01 03:15-03') $$),
  'sin error|sin error|P0001 paciente_inactivo ', 'a un paciente dado de baja no se le cambia el plan'
);

-- ======================= Resolver conflicto: rechazos de mover y ocurrencia con turno =======================
insert into public.conflictos_agenda (id, profesional_id, paciente_id, recurrencia_id, fecha_ocurrencia, motivo)
select v.id::uuid, 'ba000000-0000-4000-8000-000000000001', pg_temp.pac('p8'), s.id, v.fecha::date, 'choque_horario'
from p8_series s cross join (values ('ca000000-0000-4000-8000-0000000000a1', '2027-06-07'),
                                    ('ca000000-0000-4000-8000-0000000000a2', '2027-03-22')) as v (id, fecha)
where s.dia_semana = 1;
select is(
  pg_temp.error_de($$ select interno.resolver_conflicto('ba000000-0000-4000-8000-000000000001',
    'ca000000-0000-4000-8000-0000000000a1', 'mover', '2027-03-24', '15:00', '2027-03-01 03:15-03') $$)
    || '|' || pg_temp.error_de($$ select interno.resolver_conflicto('ba000000-0000-4000-8000-000000000001',
    'ca000000-0000-4000-8000-0000000000a1', 'mover', '2027-02-26', '15:00', '2027-03-01 03:15-03') $$)
    || '|' || pg_temp.error_de($$ select interno.resolver_conflicto('ba000000-0000-4000-8000-000000000001',
    'ca000000-0000-4000-8000-0000000000a1', 'mover', null, null, '2027-03-01 03:15-03') $$)
    || '|' || pg_temp.error_de($$ select interno.resolver_conflicto('ba000000-0000-4000-8000-000000000001',
    'ca000000-0000-4000-8000-0000000000a2', 'descartar', null, null, '2027-03-01 03:15-03') $$),
  'P0001 en_bloqueo |22023 fecha_pasada |22023 datos_invalidos |P0001 ocurrencia_con_turno ',
  'resolver con mover: destino bloqueado, pasado o sin fecha; una ocurrencia que ya tiene turno no se resuelve'
);
select is(
  (select pg_catalog.count(*) from public.conflictos_agenda
   where id in ('ca000000-0000-4000-8000-0000000000a1', 'ca000000-0000-4000-8000-0000000000a2') and resuelto is null),
  2::bigint, 'los rechazos dejan los conflictos abiertos'
);
insert into public.conflictos_agenda (id, profesional_id, paciente_id, recurrencia_id, fecha_ocurrencia, motivo)
select 'ca000000-0000-4000-8000-0000000000a3', 'ba000000-0000-4000-8000-000000000001', pg_temp.pac('p8'), s.id,
       '2027-02-22', 'choque_horario'
from p8_series s where s.dia_semana = 1;
insert into r select 'res_pasado', interno.resolver_conflicto('ba000000-0000-4000-8000-000000000001',
  'ca000000-0000-4000-8000-0000000000a3', 'mover', '2027-03-03', '15:00', '2027-03-01 03:15-03');
select is(
  (select (v ->> 'cobertura') from r where clave = 'res_pasado') || ' '
    || (select (n.expira_en = '2027-03-03 15:00-03') || ' ' || (n.expira_en > '2027-03-01 03:15-03')
        from public.notificaciones n where n.turno_id = (select (v ->> 'turno_id')::uuid from r where clave = 'res_pasado'))
    || ' ' || (select pg_catalog.count(*) from public.alertas a
               where a.turno_id = (select (v ->> 'turno_id')::uuid from r where clave = 'res_pasado')
                 and a.tipo = 'fallo_entrega'),
  'sin_avisos true true 1',
  'un conflicto de fecha pasada movido al futuro: el aviso vence al empezar el turno nuevo (no nace vencido) y aplica cobertura'
);

-- ======================= Borrar un bloqueo que cruzaba el horizonte, con paciente avisado (Borra Rango) ===============
-- R1 (horizonte 14/03): lunes 10:00 desde el 4/01, un bloqueo del día 1/03 y otro del 1/03 al 21/03 (cancela el 8/03 y
-- avisa "Retomamos el 22/03"). R2 (horizonte 14/04): el job saltea el 15/03 bloqueado; borrar el bloqueo del rango crea
-- el 15/03 y le avisa con esa fecha. Los cancelados siguen cancelados y turnos_cancelados cuenta solo los de ese bloqueo.
insert into r select 'p9', interno.alta_paciente('ba000000-0000-4000-8000-000000000003', '{"apellido":"Nueve","nombre":"P"}',
  '[{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":1,"hora_local":"10:00"}]', '2027-01-04', null,
  '2027-01-01 03:15-03');
insert into r select 'b9_dia', interno.crear_bloqueo('ba000000-0000-4000-8000-000000000003', 'dia', '2027-03-01', null,
  null, null, null, '2027-01-01 03:15-03');
insert into r select 'b9_rango', interno.crear_bloqueo('ba000000-0000-4000-8000-000000000003', 'rango', '2027-03-01',
  '2027-03-21', null, null, null, '2027-01-01 03:15-03');
select is(
  (select cuerpo from public.notificaciones
   where dedupe_key = 'bloqueo:' || (select v ->> 'bloqueo_id' from r where clave = 'b9_rango') || ':' || pg_temp.pac('p9')),
  'Del 1 al 21 de marzo no hay turnos. Retomamos el lunes 22 de marzo a las 10:00.',
  'el bloqueo del rango cancela el 8/03 y avisa que retoma el 22/03 (más allá del horizonte)'
);
select is(
  (select g.creados || '/' || g.conflictos
   from interno.generar_turnos_profesional('ba000000-0000-4000-8000-000000000003', null, '2027-02-01 03:15-03') g),
  '4/0', 'R2: el job crea 22/03 a 12/04 y saltea el 15/03 bloqueado'
);
select is(
  interno.borrar_bloqueo('ba000000-0000-4000-8000-000000000003',
                         (select (v ->> 'bloqueo_id')::uuid from r where clave = 'b9_rango'), '2027-02-01 03:15-03')
    - 'bloqueo_id',
  '{"turnos_cancelados": 1, "creados": 1, "conflictos": 0, "pacientes_avisados": 1}'::jsonb,
  'borrar el bloqueo del rango: 1 cancelado por ESE bloqueo (el 1/03 es del otro), crea el 15/03 y avisa a 1 paciente'
);
select is(
  pg_temp.fechas('p9', 'cancelado_bloqueo') || ' | ' || pg_temp.fechas('p9', 'confirmado'),
  '03-01,03-08 | 01-04,01-11,01-18,01-25,02-01,02-08,02-15,02-22,03-15,03-22,03-29,04-05,04-12',
  'lo cancelado sigue cancelado (N-23) y el 15/03 vuelve a la agenda'
);
select is(
  (select pg_catalog.string_agg(n.titulo || ' | ' || n.cuerpo || ' | ' || (n.expira_en = '2027-03-15 10:00-03')
                                || ' | ' || (n.turno_id = t.id), ' / ')
   from public.notificaciones n
   join public.turnos t on t.paciente_id = n.paciente_id and t.fecha_ocurrencia = '2027-03-15'
   where n.paciente_id = pg_temp.pac('p9') and n.tipo = 'cambio'),
  'Cambió tu turno | Tenés turno el lunes 15 de marzo a las 10:00. Tocá para ver tus fechas. | true | true',
  'un solo aviso con la primera fecha nueva, que vence cuando empieza ese turno'
);
select is(
  (select pg_catalog.count(*) from public.turnos_eventos e join public.turnos t on t.id = e.turno_id
   where t.paciente_id = pg_temp.pac('p9') and e.evento = 'bloqueo_borrado' and t.fecha_ocurrencia = '2027-03-15'
     and e.actor = 'profesional')
    || ' ' || (select pg_catalog.count(*) from public.alertas a join public.turnos t on t.id = a.turno_id
               where t.paciente_id = pg_temp.pac('p9') and t.fecha_ocurrencia = '2027-03-15' and a.tipo = 'fallo_entrega'),
  '1 1', 'el turno nuevo lleva el evento bloqueo_borrado y la regla de cobertura deja su alerta (sin avisos activos)'
);

-- ======================= "Cambiar día y hora" cada 2 semanas desde la semana libre (paridad, N-23) =================
-- R2 (horizonte 14/04). P10: martes 10:00 cada 2 semanas desde el 2/02 (semanas del 1/02, 15/02, 1/03…). Se cambia a
-- jueves 17:00 desde el martes 9/03, que cae en la semana libre: sin alinear, el primer jueves sería el 11/03 (semana
-- siguiente al martes 2/03); alineado a la paridad vieja es el 18/03. P11: jueves 17:00 desde el 22/04 (más allá del
-- horizonte, solo con la primera sesión agendada): su 29/04 ocupa la nueva aunque no tenga turno. Un bloqueo el martes 27/04 saca esa
-- ocurrencia sin turno de las bajas.
insert into r select 'p10', interno.alta_paciente('ba000000-0000-4000-8000-000000000003', '{"apellido":"Diez","nombre":"P"}',
  '[{"tipo":"cada_n_semanas","intervalo_semanas":2,"dia_semana":2,"hora_local":"10:00"}]', '2027-02-02', null,
  '2027-02-01 03:15-03');
insert into r select 'p11', interno.alta_paciente('ba000000-0000-4000-8000-000000000003', '{"apellido":"Once","nombre":"P"}',
  '[{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":4,"hora_local":"17:00"}]', '2027-04-22', null,
  '2027-02-01 03:15-03');
insert into r select 'b10', interno.crear_bloqueo('ba000000-0000-4000-8000-000000000003', 'dia', '2027-04-27', null,
  null, null, null, '2027-02-01 03:15-03');
select is(
  (select pg_catalog.string_agg(clave || ':' || (v ->> 'turnos'), ' ' order by clave) from r where clave in ('p10', 'p11')),
  'p10:6 p11:1', 'P10 con 6 martes hasta el horizonte; P11 solo con su primera sesión del 22/04 (§3.2)'
);
insert into r select 'prop_p10', interno.proponer_cambio_plan('ba000000-0000-4000-8000-000000000003', pg_temp.pac('p10'),
  '[{"tipo":"cada_n_semanas","intervalo_semanas":2,"dia_semana":4,"hora_local":"17:00"}]', '2027-03-09',
  (select id from public.recurrencias where paciente_id = pg_temp.pac('p10')), '2027-02-01 03:15-03');
select is(
  (select (v ->> 'sentido') || ' ' || (v ->> 'hasta') || ' | '
          || (select pg_catalog.string_agg((b ->> 'fecha') || ' ' || pg_catalog.to_char(
                (b ->> 'inicio')::timestamptz at time zone 'America/Argentina/Buenos_Aires', 'HH24:MI'), ','
                ORDER BY b ->> 'fecha') from pg_catalog.jsonb_array_elements(v -> 'bajas') b) || ' | '
          || (select pg_catalog.string_agg((x ->> 'fecha') || ' ' || (x ->> 'estado') || ' '
                                           || coalesce(x ->> 'hueco', 'sin_hueco'), ',' order by x ->> 'fecha')
              from pg_catalog.jsonb_array_elements(v -> 'nuevas') x)
   from r where clave = 'prop_p10'),
  'sube 2027-05-04 | 2027-03-16 10:00,2027-03-30 10:00,2027-04-13 10:00 | 2027-03-18 libre sin_hueco,'
    || '2027-04-01 libre sin_hueco,2027-04-15 libre sin_hueco,2027-04-29 ocupado sin_hueco',
  'paridad alineada (18/03, no 11/03); el 27/04 bloqueado no es baja; el 29/04 de P11 (sin turno) cuenta como ocupado'
);
select is(
  (select pg_catalog.array_agg((x #>> '{}')::timestamptz order by (x #>> '{}')::timestamptz)
   from r, pg_catalog.jsonb_array_elements(v -> 'liberados') x where clave = 'prop_p10')::text
    || ' | ' || (select pg_catalog.string_agg(o ->> 'ancla', ',') from r, pg_catalog.jsonb_array_elements(v -> 'opciones') o
                 where clave = 'prop_p10'),
  (array['2027-03-16 10:00-03', '2027-03-30 10:00-03', '2027-04-13 10:00-03']::timestamptz[])::text
    || ' | 2027-03-18,2027-03-25',
  'liberados con fecha y hora; opciones de paridad aunque el sentido no sea "baja" (la primera es la alineada)'
);
insert into r select 'apl_p10', interno.aplicar_cambio_plan('ba000000-0000-4000-8000-000000000003', pg_temp.pac('p10'),
  '[{"tipo":"cada_n_semanas","intervalo_semanas":2,"dia_semana":4,"hora_local":"17:00"}]', '2027-03-09',
  (select id from public.recurrencias where paciente_id = pg_temp.pac('p10')), '2027-02-01 03:15-03');
select is(
  pg_temp.fechas('p10', 'confirmado') || ' | ' || pg_temp.fechas('p10', 'cancelado_cambio_plan'),
  '02-02,02-16,03-02,03-18,04-01 | 03-16,03-30,04-13',
  'aplicar sin ancla: la serie nueva sigue las semanas de la vieja (jueves 18/03 y 1/04)'
);

-- ======================= sentido desde nueva_desde =======================
-- P13: miércoles 9:00 semanal desde el 3/02. El turno del 10/02 se mueve al miércoles 17/02 a las 8:00, así el 17/02
-- queda con una sesión vieja que no se cancela y la serie nueva arranca el 18/02 (N-23). Semanal → semanal es "igual".
insert into r select 'p13', interno.alta_paciente('ba000000-0000-4000-8000-000000000003', '{"apellido":"Trece","nombre":"P"}',
  '[{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":3,"hora_local":"09:00"}]', '2027-02-03', null,
  '2027-02-01 03:15-03');
select lives_ok(
  $$ select interno.mover_turno('ba000000-0000-4000-8000-000000000003',
       (select id from public.turnos where paciente_id = pg_temp.pac('p13') and fecha_ocurrencia = '2027-02-10'),
       '2027-02-17', '08:00', '2027-02-01 03:15-03') $$,
  'P13: el turno del 10/02 pasa al 17/02 a las 8:00'
);
select is(
  (select (x ->> 'sentido') || ' ' || pg_catalog.jsonb_array_length(x -> 'bajas') || ' '
          || pg_catalog.jsonb_array_length(x -> 'nuevas')
   from (select interno.proponer_cambio_plan('ba000000-0000-4000-8000-000000000003', pg_temp.pac('p13'),
           '[{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":3,"hora_local":"11:00"}]', '2027-02-17', null,
           '2027-02-01 03:15-03') as x) y),
  'igual 9 8', 'el sentido compara desde nueva_desde (18/02): 8 viejas y 8 nuevas, aunque el 17/02 también se da de baja'
);

-- ======================= "Sin horario fijo" con la sesión de hoy ya empezada =======================
insert into r select 'p12', interno.alta_paciente('ba000000-0000-4000-8000-000000000003', '{"apellido":"Doce","nombre":"P"}',
  '[{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":5,"hora_local":"12:00"}]', '2027-02-05', null,
  '2027-02-01 03:15-03');
select lives_ok(
  $$ select interno.aplicar_cambio_plan('ba000000-0000-4000-8000-000000000003', pg_temp.pac('p12'), '[]', '2027-02-12',
       null, '2027-02-12 12:20-03') $$,
  'P12: sin horario fijo desde el viernes 12/02 con la sesión de las 12:00 ya empezada'
);
select is(
  (select cuerpo from public.notificaciones where paciente_id = pg_temp.pac('p12') and tipo = 'cambio'),
  'Desde el sábado 13 de febrero no tenés turnos fijos. Tocá para ver tus fechas.',
  'el aviso dice desde nueva_desde (13/02): el 12/02 conserva su sesión'
);

-- ======================= Invariantes =======================
select is_empty(
  $$ select recurrencia_id, fecha_ocurrencia from public.turnos where profesional_id::text like 'ba000000-%'
       and recurrencia_id is not null group by 1, 2 having pg_catalog.count(*) > 1 $$,
  'cero duplicados por (recurrencia_id, fecha_ocurrencia)'
);
select is_empty(
  $$ select a.id from public.turnos a join public.turnos b
       on a.profesional_id = b.profesional_id and a.id < b.id and a.inicio < b.fin and b.inicio < a.fin
     where a.profesional_id::text like 'ba000000-%'
       and a.estado in ('confirmado', 'realizado', 'ausente') and b.estado in ('confirmado', 'realizado', 'ausente') $$,
  'cero solapamientos de turnos activos'
);
select is_empty(
  $$ select n.id from public.notificaciones n where n.profesional_id::text like 'ba000000-%'
       and (pg_catalog.length(n.titulo) > 40 or pg_catalog.length(n.cuerpo) > 120
            or n.titulo || ' ' || n.cuerpo ~* ('(terapia|terapeuta|tratamiento|\mconsultas?\M|psic[oó]log|psiquiatr'
              || '|sesi[oó]n|diagn[oó]stic|especialidad|\mlic\.|\mlicenciad[oa]s?\M|\mdra?\.|\mdoctora?\M'
              || '|\mplan\M|\msantiago\M|\mrango\M)')) $$,
  'avisos dentro de los largos, sin las palabras de validar_mensaje_bloqueo ni el apellido del profesional'
);

select * from finish();
rollback;
