-- Backtesting del cambio de plan, resolver conflicto y borrar bloqueo (ESPECIFICACION §3.7, §3.9, §8.3; Fase 2b-2b).
-- Escenarios: 4 → 2 con opciones de qué ocurrencias quedan, 2 → 4 con un choque ("ocupado" y hueco sugerido), 1 → 2,
-- cambio a mitad de mes en America/Santiago cruzando el fin del horario de verano, conflictos resueltos a mano
-- (mover y descartar) y bloqueos borrados (lo cancelado no revive; lo que no tenía turno se genera).
-- Reloj simulado: R1 = '2027-01-01 03:15-03' (horizonte 14/03/2027) y R2 = '2027-02-01 03:15-03' (horizonte 14/04/2027).
-- Datos propios del test (no usa seed.sql).
begin;
create extension if not exists pgtap with schema extensions;

select plan(45);

insert into public.profesionales (id, nombre, apellido, email, activo, honorario, duracion_min, zona_horaria) values
  ('ba000000-0000-4000-8000-000000000001', 'Cambio', 'Plan', 'cambio.plan@qa.test', true, 9000, 50,
   'America/Argentina/Buenos_Aires'),
  ('ba000000-0000-4000-8000-000000000002', 'Cambio', 'Santiago', 'cambio.scl@qa.test', true, 9000, 50, 'America/Santiago');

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
  'al subir no hay opciones de qué ocurrencias quedan'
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
insert into r select 'apl_1a2', interno.aplicar_cambio_plan('ba000000-0000-4000-8000-000000000001', pg_temp.pac('p4'),
  '[{"tipo":"semanas_del_mes","semanas":[1,3],"dia_semana":3,"hora_local":"09:00"}]', '2027-02-01', null,
  '2027-01-01 03:15-03');
select is(
  pg_temp.fechas('p4', 'confirmado') || ' | ' || pg_temp.fechas('p4', 'cancelado_cambio_plan'),
  '01-06,02-03,02-17,03-03 | 02-03,03-03', 'aplicar 1 → 2: 1ª y 3ª semana desde febrero'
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
                                'turnos_cancelados', 1, 'creados', 0, 'conflictos', 0),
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
  pg_temp.generar('2027-02-01 03:15-03') is not null
    and not exists (select 1 from public.turnos where paciente_id = pg_temp.pac('p4') and fecha_ocurrencia = '2027-03-17'),
  true, 'R2: el generador saltea el 17/03 bloqueado'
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
            or n.titulo || ' ' || n.cuerpo ~* '(terapia|psic[oó]log|psiquiatr|sesi[oó]n|cambio plan|santiago)') $$,
  'avisos dentro de los largos y sin palabras prohibidas ni el nombre del profesional'
);

select * from finish();
rollback;
