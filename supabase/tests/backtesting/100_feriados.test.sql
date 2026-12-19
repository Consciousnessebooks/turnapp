-- Backtesting de feriados, resumen del mes y horario de atención (ESPECIFICACION §3.8, §3.11, §3.12, §8.3; Fase 2b-3).
-- Feriados ficticios (los reales se cargan en otra migración; acá se borran dentro de la transacción):
--   lunes 22/03/2027 puente, miércoles 24/03 inamovible, jueves 1/04 no_laborable, viernes 2/04 inamovible.
-- Pregunta (be..01, "Preguntarme", sin no laborables): lunes, miércoles, jueves y viernes a las 10:00.
--   22/03 sin respuesta (preguntas 14, 7 y 1 día antes; una extra posterior entra en la misma pregunta);
--   24/03 "No atiendo" (bloqueo de día completo con el texto de §3.8); 2/04 "Atiendo"; 1/04 no laborable: nunca pregunta.
-- Auto (be..02, "No atiendo nunca", con no laborables): jueves 11:00; el job bloquea y avisa 14 días antes.
-- Reloj simulado con la hora del job (12:00 UTC). Datos propios del test (no usa seed.sql).
begin;
create extension if not exists pgtap with schema extensions;

select plan(34);

delete from public.feriados;
insert into public.feriados (fecha, nombre, tipo) values
  ('2027-03-22', 'Puente de prueba', 'puente'),
  ('2027-03-24', 'Feriado A', 'inamovible'),
  ('2027-04-01', 'No laborable de prueba', 'no_laborable'),
  ('2027-04-02', 'Feriado B', 'inamovible');
insert into public.profesionales (id, nombre, apellido, email, activo, honorario, duracion_min, feriados_modo,
                                  feriados_no_laborables) values
  ('be000000-0000-4000-8000-000000000001', 'Fer', 'Pregunta', 'fer.pregunta@qa.test', true, 9000, 50, 'preguntar', false),
  ('be000000-0000-4000-8000-000000000002', 'Fer', 'Auto', 'fer.auto@qa.test', true, 9000, 50, 'no_atiendo', true);

create temporary table r (clave text primary key, v jsonb);
create function pg_temp.pac(p_clave text) returns uuid language sql as $f$
  select (v ->> 'paciente_id')::uuid from r where clave = p_clave
$f$;
create function pg_temp.job(p_profesional uuid, p_referencia timestamptz) returns text language sql as $f$
  select f.preguntas || '/' || f.bloqueados from interno.feriados_profesional(p_profesional, p_referencia) f
$f$;
create function pg_temp.estado(p_clave text, p_fecha date) returns text language sql as $f$
  select pg_catalog.string_agg(t.estado, ',' order by t.inicio) from public.turnos t
  where t.paciente_id = pg_temp.pac(p_clave)
    and (t.inicio at time zone 'America/Argentina/Buenos_Aires')::date = p_fecha
$f$;

-- ======================= Altas (1/03) =======================
insert into r select 'lun', interno.alta_paciente('be000000-0000-4000-8000-000000000001', '{"apellido":"Lunes","nombre":"P"}',
  '[{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":1,"hora_local":"10:00"}]', '2027-03-01', null,
  '2027-03-01 12:00Z');
insert into r select 'mie', interno.alta_paciente('be000000-0000-4000-8000-000000000001', '{"apellido":"Miercoles","nombre":"P"}',
  '[{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":3,"hora_local":"10:00"}]', '2027-03-03', null,
  '2027-03-01 12:00Z');
insert into r select 'jue', interno.alta_paciente('be000000-0000-4000-8000-000000000001', '{"apellido":"Jueves","nombre":"P"}',
  '[{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":4,"hora_local":"10:00"}]', '2027-03-04', null,
  '2027-03-01 12:00Z');
insert into r select 'vie', interno.alta_paciente('be000000-0000-4000-8000-000000000001', '{"apellido":"Viernes","nombre":"P"}',
  '[{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":5,"hora_local":"10:00"}]', '2027-03-05', null,
  '2027-03-01 12:00Z');
insert into r select 'auto', interno.alta_paciente('be000000-0000-4000-8000-000000000002', '{"apellido":"Auto","nombre":"P"}',
  '[{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":4,"hora_local":"11:00"}]', '2027-03-04', null,
  '2027-03-01 12:00Z');
select is(
  pg_temp.estado('lun', '2027-03-22') || ' ' || pg_temp.estado('mie', '2027-03-24') || ' ' || pg_temp.estado('jue', '2027-04-01')
    || ' ' || pg_temp.estado('vie', '2027-04-02') || ' ' || pg_temp.estado('auto', '2027-04-01'),
  'confirmado confirmado confirmado confirmado confirmado',
  'el generador no cancela feriados: todos los turnos de los feriados nacen confirmados'
);

-- ======================= Modo "Preguntarme" =======================
select is(pg_temp.job('be000000-0000-4000-8000-000000000001', '2027-03-07 12:00Z'), '0/0', '15 días antes: nada');
select is(pg_temp.job('be000000-0000-4000-8000-000000000001', '2027-03-08 12:00Z'), '1/0', '14 días antes del puente: primera pregunta');
select is(
  (select titulo || ' | ' || cuerpo || ' | ' || destinatario || ' | ' || (paciente_id is null) from public.notificaciones
   where dedupe_key = 'feriado:be000000-0000-4000-8000-000000000001:2027-03-22:1'),
  'Feriado: ¿atendés? | El lunes 22 de marzo es feriado (Puente de prueba). Tenés 1 turno. ¿Atendés? | profesional | true',
  'aviso al profesional con el texto de §3.8, sin datos de pacientes'
);
select is(pg_temp.job('be000000-0000-4000-8000-000000000001', '2027-03-09 12:00Z'), '0/0', 'al día siguiente no repite');
select is(pg_temp.job('be000000-0000-4000-8000-000000000001', '2027-03-10 12:00Z'), '1/0', '14 días antes del 24/03: su pregunta');
-- Una extra el mismo día del puente, después de la primera pregunta: entra en la misma pregunta (7 días antes).
select lives_ok(
  $$ select interno.agregar_extra('be000000-0000-4000-8000-000000000001', pg_temp.pac('lun'), '2027-03-22', '15:00', null,
       null, '2027-03-12 12:00Z') $$,
  'una extra en el puente después de la pregunta'
);
select is(
  interno.responder_feriado('be000000-0000-4000-8000-000000000001', '2027-03-24', 'no_atiendo', '2027-03-11 12:00Z') ->> 'respuesta',
  'no_atiendo', '"No atiendo" el 24/03'
);
select is(
  pg_temp.estado('mie', '2027-03-24') || ' | ' || (select titulo || ' | ' || cuerpo from public.notificaciones
    where paciente_id = pg_temp.pac('mie') and tipo = 'bloqueo')
    || ' | ' || (select mensaje from public.bloqueos b join public.respuestas_feriado r on r.bloqueo_id = b.id
                 where r.profesional_id = 'be000000-0000-4000-8000-000000000001' and r.fecha = '2027-03-24'),
  'cancelado_bloqueo | Cambió tu turno | El miércoles 24 de marzo no hay turno (feriado). Retomamos el miércoles 31 de marzo a las 10:00.'
    || ' | Ese día es feriado y no hay consultorio. Retomamos el {proxima}.',
  'el bloqueo (mensaje de §3.8) cancela el turno y avisa al paciente con el texto de §4.8 y la próxima sesión'
);
select is(
  (select pg_catalog.count(*) from public.alertas where paciente_id = pg_temp.pac('mie') and tipo = 'fallo_entrega'),
  1::bigint, 'y aplica la regla de cobertura (sin avisos activos)'
);
select throws_ok(
  $$ select interno.agregar_extra('be000000-0000-4000-8000-000000000001', pg_temp.pac('lun'), '2027-03-24', '15:00', null,
       null, '2027-03-12 12:00Z') $$,
  'P0001', 'en_bloqueo', 'después del "No atiendo", el bloqueo evita turnos nuevos ese día'
);
select throws_ok(
  $$ select interno.responder_feriado('be000000-0000-4000-8000-000000000001', '2027-03-24', 'atiendo', '2027-03-12 12:00Z') $$,
  'P0001', 'feriado_ya_respondido', 'un "No atiendo" aplicado no se deshace por acá'
);
select is(pg_temp.job('be000000-0000-4000-8000-000000000001', '2027-03-15 12:00Z'), '1/0', '7 días antes del puente sin respuesta: segunda pregunta (el 24/03 ya respondido no)');
select is(
  (select cuerpo from public.notificaciones where dedupe_key = 'feriado:be000000-0000-4000-8000-000000000001:2027-03-22:2'),
  'El lunes 22 de marzo es feriado (Puente de prueba). Tenés 2 turnos. ¿Atendés?',
  'la extra agendada después entra en la misma pregunta'
);
select is(pg_temp.job('be000000-0000-4000-8000-000000000001', '2027-03-19 12:00Z'), '1/0', '14 días antes del 2/04: su pregunta (el 1/04 no laborable no)');
select is(
  interno.responder_feriado('be000000-0000-4000-8000-000000000001', '2027-04-02', 'atiendo', '2027-03-20 12:00Z') ->> 'respuesta',
  'atiendo', '"Atiendo" el 2/04'
);
select is(pg_temp.job('be000000-0000-4000-8000-000000000001', '2027-03-21 12:00Z'), '1/0', 'el día anterior al puente: tercera pregunta');
select is(pg_temp.job('be000000-0000-4000-8000-000000000001', '2027-03-22 12:00Z'), '0/0', 'el mismo día del feriado no pregunta más');
select is(pg_temp.job('be000000-0000-4000-8000-000000000001', '2027-03-26 12:00Z'), '0/0', 'el 2/04 respondido "Atiendo" no se vuelve a preguntar');
select is(
  pg_temp.estado('lun', '2027-03-22') || ' | ' || pg_temp.estado('vie', '2027-04-02') || ' | ' || pg_temp.estado('jue', '2027-04-01')
    || ' | ' || (select preguntas_enviadas || ' ' || respuesta from public.respuestas_feriado
                 where profesional_id = 'be000000-0000-4000-8000-000000000001' and fecha = '2027-03-22')
    || ' | ' || (select pg_catalog.count(*) from public.respuestas_feriado
                 where profesional_id = 'be000000-0000-4000-8000-000000000001' and fecha = '2027-04-01'),
  'confirmado,confirmado | confirmado | confirmado | 3 pendiente | 0',
  'sin respuesta y con "Atiendo" los turnos quedan; el no laborable no cuenta para quien no lo activó'
);
select is(
  (select pg_catalog.count(*) from public.alertas
   where profesional_id = 'be000000-0000-4000-8000-000000000001' and tipo = 'feriado'),
  5::bigint, 'una alerta por pregunta: 3 del puente, 1 del 24/03 y 1 del 2/04'
);

-- ======================= Modo automático ("No atiendo nunca", con no laborables) =======================
select is(pg_temp.job('be000000-0000-4000-8000-000000000002', '2027-03-18 12:00Z'), '0/3',
  '14 días antes: bloquea el puente, el 24/03 y el no laborable del 1/04 sin preguntar');
select is(pg_temp.job('be000000-0000-4000-8000-000000000002', '2027-03-19 12:00Z'), '0/1', 'al día siguiente solo el 2/04');
select is(pg_temp.job('be000000-0000-4000-8000-000000000002', '2027-03-20 12:00Z'), '0/0', 'y no repite');
select is(
  pg_temp.estado('auto', '2027-04-01') || ' | ' || (select titulo || ' | ' || cuerpo from public.notificaciones
    where paciente_id = pg_temp.pac('auto') and tipo = 'bloqueo'),
  'cancelado_bloqueo | Cambió tu turno | El jueves 1 de abril no hay turno (feriado). Retomamos el jueves 8 de abril a las 11:00.',
  'el automático cancela y avisa al paciente igual que "No atiendo"'
);

-- ======================= Invariante =======================
select is_empty(
  $$ select t.id from public.turnos t
     join public.profesionales p on p.id = t.profesional_id
     join public.feriados f on f.fecha = (t.inicio at time zone p.zona_horaria)::date
     where t.profesional_id::text like 'be000000-%' and t.estado like 'cancelado%'
       and not exists (select 1 from public.respuestas_feriado r
                       where r.profesional_id = t.profesional_id and r.fecha = f.fecha and r.respuesta = 'no_atiendo'
                         and r.bloqueo_id is not null) $$,
  'ningún feriado cancelado sin "No atiendo" o el modo automático (que también deja su respuesta y su bloqueo)'
);

-- ======================= Feriados faltantes =======================
select is(
  interno.revisar_feriados_cargados('2027-10-01 12:00Z') || ' ' || interno.revisar_feriados_cargados('2027-11-02 12:00Z')
    || ' ' || interno.revisar_feriados_cargados('2027-11-01 12:00Z') || ' ' || interno.revisar_feriados_cargados('2027-12-01 12:00Z'),
  '0 0 1 0', 'el 1/11 avisa que falta 2028 (una sola alerta sin leer); otros días u otros meses no'
);
select is(
  (select pg_catalog.string_agg(titulo, ',') from public.alertas where profesional_id is null and tipo = 'plataforma'
     and titulo like 'Revisá los feriados%'),
  'Revisá los feriados de 2028', 'alerta al Super Admin sin datos de profesionales ni pacientes'
);

-- ======================= Resumen del mes =======================
select lives_ok(
  $$ select interno.cambiar_honorario('be000000-0000-4000-8000-000000000001', pg_temp.pac('lun'), 10000, '2027-03-15', false,
       '2027-03-10 12:00Z') $$,
  'honorario de Lunes: 10.000 desde el 15/03'
);
select is(
  (select (x ->> 'cantidad') || ' ' || coalesce(x ->> 'honorario_por_turno', 'por_fecha') || ' ' || (x ->> 'total') || ' '
          || ((x ->> 'total')::numeric = (select pg_catalog.sum(t.honorario) from public.turnos t
                                           where t.paciente_id = pg_temp.pac('lun') and t.estado = 'confirmado'
                                             and t.inicio >= '2027-03-01 00:00-03' and t.inicio < '2027-04-01 00:00-03'))
          || ' ' || (select pg_catalog.string_agg(f ->> 'feriado_pendiente', ',' order by f ->> 'inicio')
                     from pg_catalog.jsonb_array_elements(x -> 'fechas') f)
   from (select interno.resumen_mes('be000000-0000-4000-8000-000000000001', pg_temp.pac('lun'), '2027-03-10') as x) y),
  '6 por_fecha 58000.00 true false,false,false,true,true,false',
  'marzo: 5 lunes y la extra; 2 a 9.000 y 4 a 10.000, igual a la suma real; el puente pendiente va marcado'
);
-- N-23: con el resumen de abril ya enviado, una extra en abril encola el aviso de cambios (uno por transacción).
insert into public.notificaciones (profesional_id, paciente_id, destinatario, tipo, dedupe_key, titulo, cuerpo, expira_en)
values ('be000000-0000-4000-8000-000000000001', pg_temp.pac('lun'), 'paciente', 'resumen_mensual',
        'resumen_mensual:' || pg_temp.pac('lun') || ':2027-04', 'Tus turnos de abril', 'Lunes 5, 12, 19 y 26 a las 10:00.',
        '2027-05-01 00:00-03');
create temporary table extra_abril as
select interno.agregar_extra('be000000-0000-4000-8000-000000000001', pg_temp.pac('lun'), '2027-04-07', '15:00', null, null,
                             '2027-03-26 12:00Z') as v;
select is(
  (select pg_catalog.string_agg(titulo || ' | ' || cuerpo, ' / ') from public.notificaciones
   where dedupe_key like 'resumen_cambio:' || pg_temp.pac('lun') || ':%'),
  'Cambió tu turno | Hay cambios en tus turnos de abril. Tocá para ver tus fechas.',
  'con el resumen de abril enviado, la extra de abril encola un solo aviso de cambios (marzo no tiene resumen)'
);

-- ======================= Horario de atención (§3.12) =======================
-- Auto atiende lunes 9:00-13:00 y 15:00-19:00, y jueves 11:00-12:00 (su paciente de los jueves ocupa 11:00-11:50).
select is(
  interno.guardar_horario_atencion('be000000-0000-4000-8000-000000000002',
    '[{"dia_semana":1,"desde":"09:00","hasta":"13:00"},{"dia_semana":1,"desde":"15:00","hasta":"19:00"},
      {"dia_semana":4,"desde":"11:00","hasta":"12:00"}]'),
  3, 'guarda tres rangos'
);
select is(
  interno.proximo_hueco('be000000-0000-4000-8000-000000000002', '2027-03-15 08:00-03', 3000,
                        'America/Argentina/Buenos_Aires', null)::text
    || ' | ' || interno.fuera_de_horario('be000000-0000-4000-8000-000000000002', '2027-03-15 14:00-03',
                                         '2027-03-15 14:50-03', 'America/Argentina/Buenos_Aires')
    || ' ' || interno.fuera_de_horario('be000000-0000-4000-8000-000000000002', '2027-03-15 09:00-03',
                                       '2027-03-15 09:50-03', 'America/Argentina/Buenos_Aires'),
  ('2027-03-15 09:00-03'::timestamptz)::text || ' | true false',
  'el hueco del día empieza con el horario de atención; las 14:00 del lunes están fuera (solo aviso), las 9:00 no'
);
select is(
  (select pg_catalog.array_agg(h order by h) from interno.proximos_huecos('be000000-0000-4000-8000-000000000002',
     '2027-03-18 11:00-03', 3000, 'America/Argentina/Buenos_Aires', null, 3, 14) h),
  array['2027-03-29 09:00-03', '2027-03-29 09:50-03', '2027-03-29 10:40-03']::timestamptz[],
  'próximos huecos en otros días: saltea los jueves ocupados y el lunes 22 bloqueado por el feriado'
);

select * from finish();
rollback;
