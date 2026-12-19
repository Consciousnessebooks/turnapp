-- Backtesting de las operaciones de agenda (ESPECIFICACION §3.2, §3.5, §3.9, §3.10, §3.14, §7.6, §8.3; Fase 2b-2).
-- Escenarios: altas (serie que encaja, primera sesión en 5ª semana como extra, último del mes, sin horario fijo,
-- rechazos), extras sobre días con serie y en huecos, sesiones movidas y el generador corriendo después, cancelaciones
-- con la regla de cobertura, bloqueos de día, franja y rango que cancelan y no se regeneran, realizado/ausente, cambio
-- de honorario a mitad de mes y bajas. Al final, las invariantes de §8.3 y los textos de los avisos (CLAUDE.md regla 12).
-- Reloj simulado con los núcleos de interno: R1 = '2027-01-01 03:15-03' (viernes, horizonte 14/03/2027),
-- R2 = '2027-02-01 03:15-03' (horizonte 14/04/2027), R3 = '2027-03-01 03:15-03' (horizonte 14/05/2027).
-- Datos propios del test (no usa seed.sql).
begin;
create extension if not exists pgtap with schema extensions;

select plan(99);

insert into public.profesionales (id, nombre, apellido, email, activo, honorario, duracion_min, zona_horaria, plan, limite)
values
  ('b7000000-0000-4000-8000-000000000001', 'Operaciones', 'Backtest', 'op.backtest@qa.test', true, 9000, 50,
   'America/Argentina/Buenos_Aires', 'fundador', null),
  ('b7000000-0000-4000-8000-000000000002', 'Limite', 'Lleno', 'op.limite@qa.test', true, 9000, 50,
   'America/Argentina/Buenos_Aires', 'starter', 1);
insert into public.pacientes (profesional_id, apellido, nombre)
values ('b7000000-0000-4000-8000-000000000002', 'Lleno', 'Uno');

-- SQLSTATE, mensaje y detalle de un error (para leer el próximo hueco sugerido en el DETAIL).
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

create temporary table altas (clave text primary key, r jsonb);
create function pg_temp.pac(p_clave text) returns uuid language sql as $f$
  select (r ->> 'paciente_id')::uuid from altas where clave = p_clave
$f$;
create function pg_temp.turno(p_clave text, p_inicio timestamptz) returns uuid language sql as $f$
  select t.id from public.turnos t where t.paciente_id = pg_temp.pac(p_clave) and t.inicio = p_inicio
$f$;
create function pg_temp.generar(p_referencia timestamptz) returns text language sql as $f$
  select g.creados || '/' || g.conflictos
  from interno.generar_turnos_profesional('b7000000-0000-4000-8000-000000000001', null, p_referencia) g
$f$;

-- ======================= R1: altas =======================
insert into altas
select 'p1', interno.alta_paciente('b7000000-0000-4000-8000-000000000001',
  '{"apellido":"Uno","nombre":"P","honorario":9500}',
  '[{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":2,"hora_local":"10:00"}]',
  '2027-01-05', null, '2027-01-01 03:15-03');
-- Opción 3 {1,2,3} con la primera sesión el 5º viernes de enero: queda como extra y la serie arranca después.
insert into altas
select 'p2', interno.alta_paciente('b7000000-0000-4000-8000-000000000001',
  '{"apellido":"Dos","nombre":"P"}',
  '[{"tipo":"semanas_del_mes","semanas":[1,2,3],"dia_semana":5,"hora_local":"15:00"}]',
  '2027-01-29', null, '2027-01-01 03:15-03');
-- Opción 1 con la primera sesión el 5º viernes: ordinal -1 ("el último viernes"), sin preguntar.
insert into altas
select 'p3', interno.alta_paciente('b7000000-0000-4000-8000-000000000001',
  '{"apellido":"Tres","nombre":"P"}',
  '[{"tipo":"mensual_ordinal","dia_semana":5,"hora_local":"17:00"}]',
  '2027-01-29', null, '2027-01-01 03:15-03');
-- Sin horario fijo: solo la primera sesión, como extra.
insert into altas
select 'p4', interno.alta_paciente('b7000000-0000-4000-8000-000000000001',
  '{"apellido":"Cuatro","nombre":"P","nombre_tutor":"Responsable"}', '[]', '2027-01-06', '18:00', '2027-01-01 03:15-03');

select is(
  (select r - 'paciente_id' - 'primera_turno_id' from altas where clave = 'p1'),
  '{"turnos": 10, "conflictos": 0, "primera_como_extra": false}'::jsonb,
  'alta opción 4 con primera sesión en el patrón: 10 martes hasta el horizonte, sin conflictos'
);
select is(
  (select t.origen || ' ' || t.fecha_ocurrencia from public.turnos t
   where t.id = (select (r ->> 'primera_turno_id')::uuid from altas where clave = 'p1')),
  'serie 2027-01-05', 'la primera sesión que encaja es la ocurrencia de la serie'
);
select is(
  (select r - 'paciente_id' - 'primera_turno_id' from altas where clave = 'p2'),
  '{"turnos": 6, "conflictos": 0, "primera_como_extra": true}'::jsonb,
  'primera sesión en 5ª semana con {1,2,3}: extra el 29/01 y la serie desde febrero (5 ocurrencias)'
);
select is(
  (select pg_catalog.string_agg(t.origen || ' ' || (t.inicio at time zone 'America/Argentina/Buenos_Aires')::date, ', '
                                order by t.inicio)
   from public.turnos t where t.paciente_id = pg_temp.pac('p2')),
  'extra 2027-01-29, serie 2027-02-05, serie 2027-02-12, serie 2027-02-19, serie 2027-03-05, serie 2027-03-12',
  'la serie arranca en la próxima ocurrencia y respeta 1ª, 2ª y 3ª semana'
);
select is(
  (select r.vigente_desde || ' ' || r.ancla from public.recurrencias r where r.paciente_id = pg_temp.pac('p2')),
  '2027-01-30 2027-01-29', 'la serie de la primera sesión como extra empieza el día siguiente'
);
select is(
  (select r.ordinal || ' ' || (a.r ->> 'turnos') || ' ' || (a.r ->> 'primera_como_extra')
   from public.recurrencias r join altas a on a.clave = 'p3' where r.paciente_id = pg_temp.pac('p3')),
  '-1 2 false', 'opción 1 con primera sesión en 5ª semana: el último viernes del mes (29/01 y 26/02)'
);
select is(
  (select r - 'paciente_id' - 'primera_turno_id' from altas where clave = 'p4'),
  '{"turnos": 1, "conflictos": 0, "primera_como_extra": true}'::jsonb,
  'sin horario fijo: un turno extra y ninguna serie'
);
select is(
  (select pg_catalog.count(*) from public.turnos_eventos e join public.turnos t on t.id = e.turno_id
   where t.profesional_id = 'b7000000-0000-4000-8000-000000000001' and e.evento = 'primera_sesion'),
  4::bigint, 'cada alta registra el evento de su primera sesión'
);
select is(
  pg_temp.error_de($$ select interno.alta_paciente('b7000000-0000-4000-8000-000000000001',
    '{"apellido":"Cinco","nombre":"P"}', '[]', '2027-01-05', '10:20', '2027-01-01 03:15-03') $$),
  '23P01 choque_horario 2027-01-05T13:50:00Z',
  'una primera sesión que choca rechaza el alta y sugiere el próximo hueco (10:50)'
);
select is(
  (select pg_catalog.count(*) from public.pacientes where apellido = 'Cinco'), 0::bigint,
  'el alta rechazada no deja paciente'
);
select throws_ok(
  $$ select interno.alta_paciente('b7000000-0000-4000-8000-000000000001', '{"apellido":"Seis","nombre":"P"}', '[]',
       '2026-12-31', '10:00', '2027-01-01 03:15-03') $$,
  '22023', 'fecha_pasada', 'una primera sesión en el pasado se rechaza'
);
select throws_ok(
  $$ select interno.alta_paciente('b7000000-0000-4000-8000-000000000001', '{"apellido":"Siete","nombre":"P","diagnostico":"x"}',
       '[]', null, null, '2027-01-01 03:15-03') $$,
  '22023', 'paciente_invalido', 'el alta rechaza campos que no existen'
);
select throws_ok(
  $$ select interno.alta_paciente('b7000000-0000-4000-8000-000000000002', '{"apellido":"Ocho","nombre":"P"}', '[]',
       null, null, '2027-01-01 03:15-03') $$,
  'P0001', 'limite_plan', 'el alta respeta el límite del plan'
);
select throws_ok(
  $$ select interno.alta_paciente('b7000000-0000-4000-8000-000000000001', '{"apellido":"Nueve","nombre":"P"}', '[]',
       '2027-01-07', null, '2027-01-01 03:15-03') $$,
  '22023', 'hora_requerida', 'sin horario fijo, la primera sesión necesita hora'
);
select is(
  (select pg_catalog.string_agg(pg_temp.error_de(pg_catalog.format(
     $q$ select interno.alta_paciente('b7000000-0000-4000-8000-000000000001', '{"apellido":"Diez","nombre":"P"}',
           %L, null, null, '2027-01-01 03:15-03') $q$, v.series)), ',')
   from (values ('[{"dia_semana":2,"hora_local":"10:00","intervalo_semanas":1}]'),
                ('[{"tipo":"cada_n_semanas","hora_local":"10:00","intervalo_semanas":1}]'),
                ('[{"tipo":"cada_n_semanas","dia_semana":2,"intervalo_semanas":1}]')) as v (series)),
  '22023 series_invalidas ,22023 series_invalidas ,22023 series_invalidas ',
  'una serie sin tipo, día o hora responde series_invalidas (no 23502)'
);

-- ======================= R1: sesiones extra =======================
create temporary table extras (clave text primary key, id uuid);
insert into extras values
  ('e1', interno.agregar_extra('b7000000-0000-4000-8000-000000000001', pg_temp.pac('p1'), '2027-01-12', '11:00', null, null,
                               '2027-01-01 03:15-03')),
  ('e2', interno.agregar_extra('b7000000-0000-4000-8000-000000000001', pg_temp.pac('p4'), '2027-01-13', '09:00', null, 5000,
                               '2027-01-01 03:15-03')),
  -- Más allá del horizonte, en el horario de la serie de P1 (16/03) y de P2 (02/04): lo que ya está en la agenda gana.
  ('e3', interno.agregar_extra('b7000000-0000-4000-8000-000000000001', pg_temp.pac('p4'), '2027-03-16', '10:00', null, null,
                               '2027-01-01 03:15-03')),
  ('e4', interno.agregar_extra('b7000000-0000-4000-8000-000000000001', pg_temp.pac('p4'), '2027-04-02', '15:00', null, null,
                               '2027-01-01 03:15-03'));
select is(
  (select t.origen || ' ' || t.honorario || ' ' || coalesce(t.recurrencia_id::text, 'sin serie')
   from public.turnos t where t.id = (select id from extras where clave = 'e1')),
  'extra 9500.00 sin serie', 'extra en un día con serie, en un hueco: hereda el honorario del paciente'
);
select is(
  (select t.honorario from public.turnos t where t.id = (select id from extras where clave = 'e2')),
  5000.00, 'extra en un día sin serie con honorario editado'
);
select is(
  pg_temp.error_de($$ select interno.agregar_extra('b7000000-0000-4000-8000-000000000001',
    pg_temp.pac('p4'), '2027-01-19', '10:20', null, null, '2027-01-01 03:15-03') $$),
  '23P01 choque_horario 2027-01-19T13:50:00Z', 'una extra sobre una sesión de la serie choca y sugiere las 10:50'
);
select is(
  pg_temp.error_de($$ select interno.agregar_extra('b7000000-0000-4000-8000-000000000001',
    pg_temp.pac('p4'), '2027-01-19', '10:00', 900::smallint, null, '2027-01-01 03:15-03') $$),
  '22023 datos_invalidos ', 'una duración fuera de 10 a 240 minutos se rechaza'
);
select is(
  (select pg_catalog.count(*) from public.notificaciones where profesional_id = 'b7000000-0000-4000-8000-000000000001'),
  0::bigint, 'una extra sin resumen del mes enviado no genera aviso'
);
select is(pg_temp.generar('2027-01-01 03:15-03'), '0/0', 'el generador después de las extras no cambia nada');

-- ======================= R1: mover =======================
select is(
  (select r ->> 'cobertura' from (select interno.mover_turno('b7000000-0000-4000-8000-000000000001',
     pg_temp.turno('p1', '2027-01-26 10:00-03'), '2027-01-28', '18:00', '2027-01-01 03:15-03') as r) x),
  'sin_avisos', 'mover devuelve el estado del canal del paciente'
);
select is(
  (select t.recurrencia_id = r.id and t.fecha_ocurrencia = '2027-01-26' and t.movido_desde = '2027-01-26 10:00-03'
          and t.inicio = '2027-01-28 18:00-03' and t.fin = '2027-01-28 18:50-03'
   from public.turnos t join public.recurrencias r on r.paciente_id = t.paciente_id
   where t.paciente_id = pg_temp.pac('p1') and t.fecha_ocurrencia = '2027-01-26'),
  true, 'la sesión movida conserva serie y ocurrencia, guarda movido_desde y mantiene la duración'
);
select is(
  (select titulo || ' | ' || cuerpo from public.notificaciones
   where paciente_id = pg_temp.pac('p1') and tipo = 'cambio'),
  'Tu turno cambió de día | Tu turno del martes 26 de enero a las 10:00 pasa al jueves 28 de enero a las 18:00.',
  'aviso "Tu turno cambió de día" con las dos fechas completas'
);
select lives_ok(
  $$ select interno.mover_turno('b7000000-0000-4000-8000-000000000001', pg_temp.turno('p1', '2027-01-28 18:00-03'),
       '2027-01-28', '19:00', '2027-01-01 03:15-03') $$,
  'mover otra vez la misma sesión'
);
select is(
  (select t.movido_desde from public.turnos t where t.paciente_id = pg_temp.pac('p1') and t.fecha_ocurrencia = '2027-01-26'),
  '2027-01-26 10:00-03'::timestamptz, 'movido_desde sigue siendo el horario original'
);
select is(
  (select pg_catalog.string_agg(titulo, ', ' order by creada_en, titulo) from public.notificaciones
   where paciente_id = pg_temp.pac('p1') and tipo = 'cambio'),
  'Tu turno cambió de día, Tu turno cambió de horario', 'dentro del mismo día el aviso dice "cambió de horario"'
);
select is(
  pg_temp.error_de($$ select interno.mover_turno('b7000000-0000-4000-8000-000000000001',
    pg_temp.turno('p1', '2027-02-09 10:00-03'), '2027-01-29', '15:20', '2027-01-01 03:15-03') $$),
  '23P01 choque_horario 2027-01-29T18:50:00Z', 'mover sobre otro turno choca y sugiere el próximo hueco'
);
select is(pg_temp.generar('2027-01-01 03:15-03'), '0/0', 'el generador después de mover no recrea la ocurrencia');
select is(
  (select pg_catalog.count(*) from public.turnos where paciente_id = pg_temp.pac('p1') and fecha_ocurrencia = '2027-01-26'),
  1::bigint, 'un solo turno para la ocurrencia movida'
);

-- ======================= R1: cancelar y regla de cobertura =======================
select is(
  (select r ->> 'cobertura' from (select interno.cancelar_turno('b7000000-0000-4000-8000-000000000001',
     pg_temp.turno('p1', '2027-02-02 10:00-03'), '2027-01-01 03:15-03') as r) x),
  'sin_avisos', 'cancelar a un paciente sin avisos activos lo informa'
);
select is(
  (select titulo || ' | ' || cuerpo || ' | ' || dedupe_key from public.notificaciones
   where turno_id = pg_temp.turno('p1', '2027-02-02 10:00-03')),
  'Turno cancelado | Se canceló tu turno del martes 2 de febrero a las 10:00. Te van a escribir para reprogramar. | '
    || 'cancelacion_profesional:' || pg_temp.turno('p1', '2027-02-02 10:00-03'),
  'aviso de cancelación del profesional con el texto de §4.8'
);
select is(
  (select pg_catalog.count(*) from public.alertas
   where turno_id = pg_temp.turno('p1', '2027-02-02 10:00-03') and tipo = 'fallo_entrega' and leida is null),
  1::bigint, 'sin avisos activos queda una alerta pendiente "Avisale por WhatsApp"'
);

insert into public.paciente_accesos (id, paciente_id, profesional_id, token_hash, origen)
values ('f7000000-0000-4000-8000-000000000001', pg_temp.pac('p1'), 'b7000000-0000-4000-8000-000000000001',
        extensions.digest('acceso-p1', 'sha256'), 'link'),
       ('f7000000-0000-4000-8000-000000000002', pg_temp.pac('p2'), 'b7000000-0000-4000-8000-000000000001',
        extensions.digest('acceso-p2', 'sha256'), 'link');
insert into public.suscripciones_push (endpoint, p256dh, auth, profesional_id, paciente_id, acceso_id)
select 'https://fcm.googleapis.com/fcm/send/qa-' || a.id, repeat('A', 87), repeat('B', 22),
       a.profesional_id, a.paciente_id, a.id
from public.paciente_accesos a where a.id::text like 'f7000000-%';

select is(
  (select r ->> 'cobertura' from (select interno.cancelar_turno('b7000000-0000-4000-8000-000000000001',
     pg_temp.turno('p1', '2027-02-16 10:00-03'), '2027-01-01 03:15-03') as r) x),
  'avisos_activos', 'con una suscripción activa: avisos activos'
);
select is(
  (select pg_catalog.count(*) from public.alertas where turno_id = pg_temp.turno('p1', '2027-02-16 10:00-03')),
  0::bigint, 'con avisos activos no hace falta alerta'
);
insert into public.notificaciones (profesional_id, paciente_id, destinatario, tipo, dedupe_key, titulo, cuerpo, estado,
                                   expira_en, terminada_en)
values ('b7000000-0000-4000-8000-000000000001', pg_temp.pac('p1'), 'paciente', 'prueba', 'prueba:qa-falla', 'Prueba',
        'Prueba', 'fallida', '2027-01-01 03:15-03', pg_catalog.now());
select is(
  (select r ->> 'cobertura' from (select interno.cancelar_turno('b7000000-0000-4000-8000-000000000001',
     pg_temp.turno('p1', '2027-01-19 10:00-03'), '2027-01-01 03:15-03') as r) x),
  'ultimo_aviso_fallo', 'si el último aviso terminado falló, lo informa'
);
select is(
  (select titulo from public.alertas where turno_id = pg_temp.turno('p1', '2027-01-19 10:00-03')),
  'Avisale por WhatsApp: el último aviso a tu paciente falló', 'y deja la alerta pendiente'
);
select throws_ok(
  $$ select interno.cancelar_turno('b7000000-0000-4000-8000-000000000001', pg_temp.turno('p1', '2027-02-02 10:00-03'),
       '2027-01-01 03:15-03') $$,
  'P0001', 'turno_no_confirmado', 'un turno ya cancelado no se cancela otra vez'
);
select is(pg_temp.generar('2027-01-01 03:15-03'), '0/0', 'el generador no recrea las sesiones canceladas');

-- ======================= R1: bloqueos =======================
select results_eq(
  $$ select turno_id, cobertura from interno.vista_previa_bloqueo('b7000000-0000-4000-8000-000000000001', 'dia',
       '2027-02-23', null, null, null, '2027-01-01 03:15-03') $$,
  $$ values (pg_temp.turno('p1', '2027-02-23 10:00-03'), 'ultimo_aviso_fallo'::text) $$,
  'vista previa de un día: el turno afectado y el estado del canal del paciente'
);
select is(
  (select pg_catalog.count(*) from public.bloqueos where profesional_id = 'b7000000-0000-4000-8000-000000000001')
    || ' ' || (select estado from public.turnos where id = pg_temp.turno('p1', '2027-02-23 10:00-03')),
  '0 confirmado', 'la vista previa no tiene efectos'
);
insert into altas
select 'b_dia', interno.crear_bloqueo('b7000000-0000-4000-8000-000000000001', 'dia', '2027-02-23', null, null, null,
                                      null, '2027-01-01 03:15-03');
select is(
  (select r -> 'afectados' from altas where clave = 'b_dia'),
  pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
    'paciente_id', pg_temp.pac('p1'), 'turnos', 1, 'cobertura', 'ultimo_aviso_fallo')),
  'bloqueo de un día: un paciente afectado con su cobertura'
);
select is(
  (select estado from public.turnos where id = pg_temp.turno('p1', '2027-02-23 10:00-03')),
  'cancelado_bloqueo', 'el turno del día bloqueado queda cancelado_bloqueo'
);
select is(
  (select titulo || ' | ' || cuerpo from public.notificaciones
   where dedupe_key = 'bloqueo:' || (select r ->> 'bloqueo_id' from altas where clave = 'b_dia') || ':' || pg_temp.pac('p1')),
  'Turno cancelado | Se canceló tu turno del martes 23 de febrero a las 10:00. Retomamos el martes 2 de marzo a las 10:00.',
  'aviso del bloqueo de un día con la próxima sesión del paciente'
);
insert into altas
select 'b_franja', interno.crear_bloqueo('b7000000-0000-4000-8000-000000000001', 'franja', '2027-02-19', null, '14:00',
                                         '16:00', null, '2027-01-01 03:15-03');
select is(
  (select estado from public.turnos where id = pg_temp.turno('p2', '2027-02-19 15:00-03'))
    || ' ' || (select pg_catalog.jsonb_array_length(r -> 'afectados') from altas where clave = 'b_franja'),
  'cancelado_bloqueo 1', 'bloqueo de una franja: cancela solo lo que cae en la franja'
);
insert into altas
select 'b_rango', interno.crear_bloqueo('b7000000-0000-4000-8000-000000000001', 'rango', '2027-03-01', '2027-03-12', null,
  null, 'No voy a atender del {desde} al {hasta}. Retomamos el {proxima}.', '2027-01-01 03:15-03');
select is(
  (select pg_catalog.string_agg((a ->> 'turnos'), ',' order by a ->> 'turnos')
   from altas, pg_catalog.jsonb_array_elements(r -> 'afectados') a where clave = 'b_rango'),
  '2,2', 'bloqueo de un rango: dos pacientes con dos turnos cada uno'
);
select is(
  (select pg_catalog.string_agg(titulo || ' | ' || cuerpo, ' || ' order by cuerpo)
   from public.notificaciones where tipo = 'bloqueo'
     and dedupe_key like 'bloqueo:' || (select r ->> 'bloqueo_id' from altas where clave = 'b_rango') || ':%'),
  'No hay turnos esos días | No voy a atender del lunes 1 de marzo al viernes 12 de marzo. Retomamos el martes 23 de marzo a las 10:00.'
    || ' || No hay turnos esos días | No voy a atender del lunes 1 de marzo al viernes 12 de marzo. Retomamos el viernes 19 de marzo a las 15:00.',
  'un aviso por paciente con el mensaje editable; {proxima} sale de la serie más allá del horizonte y saltea el 16/03 ocupado'
);
select throws_ok(
  $$ select interno.crear_bloqueo('b7000000-0000-4000-8000-000000000001', 'dia', '2027-02-09', null, null, null,
       'Hola. Esta semana no voy a poder atender porque estoy de viaje por un congreso. Retomamos el {proxima}. Cualquier '
       || 'cosa me escribís.', '2027-01-01 03:15-03') $$,
  '22023', 'mensaje_largo', 'un mensaje propio que pasa de 120 caracteres con los reemplazos rechaza el bloqueo'
);
select is(
  (select estado from public.turnos where id = pg_temp.turno('p1', '2027-02-09 10:00-03'))
    || ' ' || (select pg_catalog.count(*) from public.bloqueos where profesional_id = 'b7000000-0000-4000-8000-000000000001'),
  'confirmado 3', 'el bloqueo rechazado no deja nada'
);
select is(
  interno.texto_rango_fechas('2027-01-02', '2027-01-02') || ' / ' || interno.texto_rango_fechas('2027-01-02', '2027-01-15')
    || ' / ' || interno.texto_rango_fechas('2027-12-28', '2028-01-08'),
  'El 2 de enero / Del 2 al 15 de enero / Del 28 de diciembre al 8 de enero',
  'texto por defecto con fechas cortas (§4.8)'
);
select is(
  (select pg_catalog.max(pg_catalog.length(
     interno.texto_rango_fechas(d, d + 30) || ' no hay turnos. Retomamos el '
     || interno.texto_fecha_hora((d + 31 + time '23:59') at time zone 'America/Argentina/Buenos_Aires',
                                 'America/Argentina/Buenos_Aires') || '.'))
   from pg_catalog.generate_series(date '2027-01-01', date '2027-12-31', interval '1 day') as g (dd),
        lateral (select g.dd::date as d) x) <= 120
  and (select pg_catalog.max(pg_catalog.length(
     'Se canceló tu turno del ' || interno.texto_fecha_hora(i, 'UTC') || '. Retomamos el '
     || interno.texto_fecha_hora(i, 'UTC') || '.'))
   from pg_catalog.generate_series(timestamptz '2027-01-01 23:59Z', '2027-12-31 23:59Z', interval '1 day') as g (i)) <= 120,
  true, 'los textos por defecto del bloqueo entran en 120 caracteres en cualquier fecha del año'
);
select throws_ok(
  $$ select interno.crear_bloqueo('b7000000-0000-4000-8000-000000000001', 'dia', '2027-03-20', null, null, null,
       'Esta semana no hay sesión', '2027-01-01 03:15-03') $$,
  '22023', 'mensaje_no_permitido', 'el mensaje no puede llevar palabras prohibidas en los avisos'
);
select is(
  (select pg_catalog.string_agg(pg_temp.error_de(pg_catalog.format(
     $q$ select interno.crear_bloqueo('b7000000-0000-4000-8000-000000000001', 'dia', '2027-03-20', null, null, null,
           %L, '2027-01-01 03:15-03') $q$, m)), ',')
   from (values ('Sigue el tratamiento'), ('No hay consulta'), ('Saludos, Lic. Pérez'), ('Te escribe la Dra. Pérez'),
                ('Te escribe el Dr. Pérez'), ('Hablá con tu terapeuta'), ('Saludos, operaciones'),
                ('Saludos, BACKTEST')) as v (m)),
  pg_catalog.rtrim(pg_catalog.repeat('22023 mensaje_no_permitido ,', 8), ','),
  'rechaza tratamiento, consulta, títulos, terapeuta y el nombre y apellido del propio profesional'
);
select lives_ok(
  $$ select interno.validar_mensaje_bloqueo('b7000000-0000-4000-8000-000000000001',
       'Mañana no hay consultorio. Retomamos el {proxima}.') $$,
  'las palabras se comparan completas: "consultorio" no es "consulta"'
);
select throws_ok(
  $$ select interno.crear_bloqueo('b7000000-0000-4000-8000-000000000001', 'dia', '2026-12-30', null, null, null, null,
       '2027-01-01 03:15-03') $$,
  '22023', 'fecha_pasada', 'un bloqueo que ya terminó se rechaza'
);
select throws_ok(
  $$ select interno.crear_bloqueo('b7000000-0000-4000-8000-000000000001', 'franja', '2027-03-20', null, '12:00', '11:00',
       null, '2027-01-01 03:15-03') $$,
  '22023', 'bloqueo_invalido', 'una franja al revés se rechaza'
);
select throws_ok(
  $$ select interno.agregar_extra('b7000000-0000-4000-8000-000000000001', pg_temp.pac('p4'), '2027-02-23', '12:00',
       null, null, '2027-01-01 03:15-03') $$,
  'P0001', 'en_bloqueo', 'una extra dentro de un bloqueo se rechaza'
);
-- Rechazos de mover (§3.5): destino dentro de un bloqueo, destino en el pasado, turno cancelado y turno que ya pasó.
select throws_ok(
  $$ select interno.mover_turno('b7000000-0000-4000-8000-000000000001', pg_temp.turno('p1', '2027-02-09 10:00-03'),
       '2027-02-23', '12:00', '2027-01-01 03:15-03') $$,
  'P0001', 'en_bloqueo', 'mover una sesión a un día bloqueado se rechaza'
);
select throws_ok(
  $$ select interno.mover_turno('b7000000-0000-4000-8000-000000000001', pg_temp.turno('p1', '2027-02-09 10:00-03'),
       '2027-02-19', '15:30', '2027-01-01 03:15-03') $$,
  'P0001', 'en_bloqueo', 'mover una sesión adentro de una franja bloqueada se rechaza'
);
select throws_ok(
  $$ select interno.mover_turno('b7000000-0000-4000-8000-000000000001', pg_temp.turno('p1', '2027-02-09 10:00-03'),
       '2026-12-30', '10:00', '2027-01-01 03:15-03') $$,
  '22023', 'fecha_pasada', 'mover una sesión a una fecha anterior a hoy se rechaza'
);
select throws_ok(
  $$ select interno.mover_turno('b7000000-0000-4000-8000-000000000001', pg_temp.turno('p1', '2027-02-09 10:00-03'),
       '2027-01-01', '03:00', '2027-01-01 03:15-03') $$,
  '22023', 'fecha_pasada', 'mover una sesión a una hora de hoy que ya pasó se rechaza'
);
select throws_ok(
  $$ select interno.mover_turno('b7000000-0000-4000-8000-000000000001', pg_temp.turno('p1', '2027-02-02 10:00-03'),
       '2027-02-04', '10:00', '2027-01-01 03:15-03') $$,
  'P0001', 'turno_no_confirmado', 'un turno cancelado por el profesional no se mueve'
);
select throws_ok(
  $$ select interno.mover_turno('b7000000-0000-4000-8000-000000000001', pg_temp.turno('p1', '2027-02-23 10:00-03'),
       '2027-02-25', '10:00', '2027-01-01 03:15-03') $$,
  'P0001', 'turno_no_confirmado', 'un turno cancelado por un bloqueo no se mueve'
);
select throws_ok(
  $$ select interno.mover_turno('b7000000-0000-4000-8000-000000000001', pg_temp.turno('p1', '2027-02-09 10:00-03'),
       '2027-02-11', '10:00', '2027-02-09 12:00-03') $$,
  '22023', 'turno_pasado', 'un turno que ya pasó no se mueve'
);
select is(
  (select t.estado || ' ' || (t.inicio = '2027-02-09 10:00-03') || ' ' || (t.movido_desde is null)
   from public.turnos t where t.id = pg_temp.turno('p1', '2027-02-09 10:00-03'))
    || ' ' || (select pg_catalog.count(*) from public.turnos_eventos e
               where e.turno_id in (pg_temp.turno('p1', '2027-02-09 10:00-03'), pg_temp.turno('p1', '2027-02-02 10:00-03'),
                                    pg_temp.turno('p1', '2027-02-23 10:00-03'))
                 and e.evento = 'movido'),
  'confirmado true true 0', 'los movimientos rechazados no cambian el turno ni dejan eventos'
);
select is(pg_temp.generar('2027-01-01 03:15-03'), '0/0', 'el generador no regenera nada dentro de los bloqueos');

-- ======================= R2: realizado y ausente =======================
select lives_ok(
  $$ select interno.marcar_asistencia('b7000000-0000-4000-8000-000000000001', pg_temp.turno('p1', '2027-01-05 10:00-03'),
       'realizado', '2027-02-01 03:15-03'),
            interno.marcar_asistencia('b7000000-0000-4000-8000-000000000001', pg_temp.turno('p1', '2027-01-12 10:00-03'),
       'ausente', '2027-02-01 03:15-03') $$,
  'marca realizado y ausente en turnos que ya pasaron'
);
select lives_ok(
  $$ select interno.marcar_asistencia('b7000000-0000-4000-8000-000000000001', pg_temp.turno('p1', '2027-01-12 10:00-03'),
       'realizado', '2027-02-01 03:15-03'),
            interno.marcar_asistencia('b7000000-0000-4000-8000-000000000001', pg_temp.turno('p1', '2027-01-12 10:00-03'),
       'realizado', '2027-02-01 03:15-03') $$,
  'corrige ausente a realizado; repetir el mismo estado no hace nada'
);
select is(
  (select pg_catalog.count(*) from public.turnos_eventos where evento = 'asistencia'
     and turno_id = pg_temp.turno('p1', '2027-01-12 10:00-03')),
  2::bigint, 'dos eventos de asistencia (ausente y la corrección), no tres'
);
select throws_ok(
  $$ select interno.marcar_asistencia('b7000000-0000-4000-8000-000000000001', pg_temp.turno('p1', '2027-02-09 10:00-03'),
       'realizado', '2027-02-01 03:15-03') $$,
  '22023', 'turno_futuro', 'un turno futuro no se marca realizado'
);
select throws_ok(
  $$ select interno.marcar_asistencia('b7000000-0000-4000-8000-000000000001', pg_temp.turno('p1', '2027-01-19 10:00-03'),
       'ausente', '2027-02-01 03:15-03') $$,
  'P0001', 'turno_cancelado', 'un turno cancelado no se marca ausente'
);

-- ======================= R2: el generador avanza el horizonte =======================
select is(pg_temp.generar('2027-02-01 03:15-03'), '7/2', 'R2: siete turnos nuevos y dos ocurrencias que chocan con extras');
select set_eq(
  $$ select c.paciente_id, c.fecha_ocurrencia from public.conflictos_agenda c
     where c.profesional_id = 'b7000000-0000-4000-8000-000000000001' and c.resuelto is null $$,
  $$ values (pg_temp.pac('p1'), '2027-03-16'::date), (pg_temp.pac('p2'), '2027-04-02'::date) $$,
  'las extras que ya estaban en la agenda ganan: las ocurrencias quedan en conflictos_agenda'
);

-- ======================= R2: honorario a mitad de mes =======================
select is(
  interno.cambiar_honorario('b7000000-0000-4000-8000-000000000001', pg_temp.pac('p1'), 12000, '2027-02-15', true,
                            '2027-02-01 03:15-03'),
  4, 'cambio de honorario desde el 15/02: cuatro turnos confirmados desde esa fecha'
);
select is(
  (select pg_catalog.string_agg((t.inicio at time zone 'America/Argentina/Buenos_Aires')::date || ' ' || t.estado || ' '
                                || t.honorario, ', ' order by t.inicio)
   from public.turnos t where t.paciente_id = pg_temp.pac('p1') and t.inicio >= '2027-02-01'
     and t.inicio < '2027-03-24'),
  '2027-02-02 cancelado_profesional 9500.00, 2027-02-09 confirmado 9500.00, 2027-02-16 cancelado_profesional 9500.00, '
    || '2027-02-23 cancelado_bloqueo 9500.00, 2027-03-02 cancelado_bloqueo 9500.00, 2027-03-09 cancelado_bloqueo 9500.00, '
    || '2027-03-23 confirmado 12000.00',
  'antes del 15/02 y los cancelados conservan el honorario; los confirmados desde el 15/02 cambian'
);
select is(
  (select pg_catalog.count(*) from public.turnos where paciente_id = pg_temp.pac('p1') and honorario = 9500
     and inicio < '2027-02-01'),
  (select pg_catalog.count(*) from public.turnos where paciente_id = pg_temp.pac('p1') and inicio < '2027-02-01'),
  'los turnos pasados conservan su valor'
);
select is(
  (select cuerpo from public.notificaciones where paciente_id = pg_temp.pac('p1') and cuerpo like 'Desde el%'),
  'Desde el lunes 15 de febrero, el turno es de $ 12.000.', 'aviso inmediato del cambio de honorario (opcional)'
);
select is(
  (select pg_catalog.count(*) from public.turnos_eventos where evento = 'honorario'
     and turno_id in (select id from public.turnos where paciente_id = pg_temp.pac('p1'))),
  4::bigint, 'un evento por turno con el honorario cambiado'
);
select throws_ok(
  $$ select interno.cambiar_honorario('b7000000-0000-4000-8000-000000000001', pg_temp.pac('p1'), 13000, '2027-05-01',
       false, '2027-02-01 03:15-03') $$,
  '22023', 'fecha_fuera_de_horizonte', 'un cambio de honorario más allá del horizonte se rechaza'
);
select throws_ok(
  $$ select interno.cambiar_honorario('b7000000-0000-4000-8000-000000000001', pg_temp.pac('p1'), 13000, '2027-01-31',
       false, '2027-02-01 03:15-03') $$,
  '22023', 'fecha_pasada', 'un cambio de honorario desde antes de hoy se rechaza'
);

-- ======================= R2: baja =======================
create temporary table avisos_antes as
select pg_catalog.count(*) as n from public.notificaciones where paciente_id = pg_temp.pac('p2');
select is(
  interno.baja_paciente('b7000000-0000-4000-8000-000000000001', pg_temp.pac('p2'), '2027-02-01 03:15-03')
    - 'paciente_id',
  '{"turnos_cancelados": 4, "series_cerradas": 1, "conflictos_resueltos": 1, "ya_estaba_de_baja": false}'::jsonb,
  'baja: cancela los 4 turnos futuros, cierra la serie y resuelve su conflicto abierto'
);
select is(
  (select pa.activo::text || ' ' || r.vigente_hasta || ' '
          || (select pg_catalog.count(*) from public.suscripciones_push s where s.paciente_id = pa.id) || ' '
          || (select pg_catalog.count(*) from public.turnos t where t.paciente_id = pa.id and t.estado = 'confirmado'
                and t.inicio >= '2027-02-01 03:15-03')
   from public.pacientes pa join public.recurrencias r on r.paciente_id = pa.id where pa.id = pg_temp.pac('p2')),
  'false 2027-01-31 0 0', 'dado de baja, serie cerrada el día anterior, sin suscripciones ni turnos futuros'
);
select is(
  (select pg_catalog.count(*) from public.turnos where paciente_id = pg_temp.pac('p2') and estado = 'confirmado'
     and inicio < '2027-02-01 03:15-03'),
  1::bigint, 'el pasado queda como estaba (la primera sesión del 29/01)'
);
select is(
  (select pg_catalog.count(*) from public.notificaciones where paciente_id = pg_temp.pac('p2')),
  (select n from avisos_antes), 'la baja no avisa al paciente'
);
select is(
  interno.baja_paciente('b7000000-0000-4000-8000-000000000001', pg_temp.pac('p2'), '2027-02-01 03:15-03')
    ->> 'ya_estaba_de_baja',
  'true', 'la baja es idempotente'
);
select lives_ok(
  $$ select interno.reactivar_paciente('b7000000-0000-4000-8000-000000000001', pg_temp.pac('p2')) $$,
  'reactivar un paciente dado de baja'
);

-- ======================= R2: bloqueos con conflictos y más allá del horizonte =======================
insert into altas
select 'b_conflicto', interno.crear_bloqueo('b7000000-0000-4000-8000-000000000001', 'dia', '2027-03-16', null, null, null,
                                            null, '2027-02-01 03:15-03');
select is(
  (select (r ->> 'conflictos_resueltos') || ' ' || pg_catalog.jsonb_array_length(r -> 'afectados') from altas
   where clave = 'b_conflicto')
    || ' ' || (select (resuelto is not null)::text from public.conflictos_agenda
               where paciente_id = pg_temp.pac('p1') and fecha_ocurrencia = '2027-03-16'),
  '1 1 true', 'un bloqueo resuelve el conflicto abierto de la ocurrencia que cae adentro (y cancela la extra del día)'
);
insert into altas
select 'b_abril', interno.crear_bloqueo('b7000000-0000-4000-8000-000000000001', 'rango', '2027-04-12', '2027-04-13', null,
                                        null, null, '2027-02-01 03:15-03');
select is(
  (select titulo || ' | ' || cuerpo from public.notificaciones
   where dedupe_key = 'bloqueo:' || (select r ->> 'bloqueo_id' from altas where clave = 'b_abril') || ':' || pg_temp.pac('p1')),
  'No hay turnos esos días | Del 12 al 13 de abril no hay turnos. Retomamos el martes 20 de abril a las 10:00.',
  'texto por defecto del rango con fechas cortas; {proxima} es una ocurrencia que todavía no tiene turno'
);

-- ======================= R3: el generador después de bajas y cambios =======================
select is(pg_temp.generar('2027-03-01 03:15-03'), '5/0', 'R3: P1 (4 martes) y P3 (último viernes de abril) siguen');
select is(
  (select pg_catalog.count(*) from public.turnos where paciente_id = pg_temp.pac('p2') and inicio >= '2027-02-01 03:15-03'
     and estado = 'confirmado'),
  0::bigint, 'el paciente reactivado no recupera su serie cerrada'
);
select is(
  (select pg_catalog.min(honorario) || ' ' || pg_catalog.max(honorario) from public.turnos
   where paciente_id = pg_temp.pac('p1') and estado = 'confirmado' and inicio >= '2027-02-15 00:00-03'),
  '12000.00 12000.00', 'los turnos generados después del cambio copian el honorario nuevo'
);
select is(pg_temp.generar('2027-03-01 03:15-03'), '0/0', 'correr el generador otra vez no cambia nada');

-- Paciente con tutor (§4.8): el aviso dice de quién es el turno.
insert into altas
select 'm_tutor', interno.mover_turno('b7000000-0000-4000-8000-000000000001', (select id from extras where clave = 'e2'),
                                      '2027-01-14', '09:00', '2027-01-01 03:15-03');
select is(
  (select r ->> 'cobertura' from altas where clave = 'm_tutor')
    || ' | ' || (select titulo from public.notificaciones where paciente_id = pg_temp.pac('p4') and tipo = 'cambio'),
  'sin_avisos | Turno de P', 'con tutor, el título del aviso dice de quién es el turno'
);

-- ======================= Invariantes (§8.3) =======================
select is_empty(
  $$ select recurrencia_id, fecha_ocurrencia from public.turnos
     where profesional_id = 'b7000000-0000-4000-8000-000000000001' and recurrencia_id is not null
     group by 1, 2 having pg_catalog.count(*) > 1 $$,
  'cero duplicados por (recurrencia_id, fecha_ocurrencia)'
);
select is_empty(
  $$ select a.id from public.turnos a join public.turnos b
       on a.profesional_id = b.profesional_id and a.id < b.id and a.inicio < b.fin and b.inicio < a.fin
     where a.profesional_id = 'b7000000-0000-4000-8000-000000000001'
       and a.estado in ('confirmado', 'realizado', 'ausente') and b.estado in ('confirmado', 'realizado', 'ausente') $$,
  'cero solapamientos de turnos activos'
);
select is_empty(
  $$ select t.id from public.turnos t join public.bloqueos b
       on b.profesional_id = t.profesional_id and t.inicio < b.fin and t.fin > b.inicio
     where t.profesional_id = 'b7000000-0000-4000-8000-000000000001'
       and t.estado in ('confirmado', 'realizado', 'ausente') $$,
  'nada activo dentro de un bloqueo'
);
select is(
  (select pg_catalog.count(*) from public.turnos where profesional_id = 'b7000000-0000-4000-8000-000000000001'
     and recurrencia_id is not null and estado = 'cancelado_bloqueo'),
  7::bigint, 'las siete sesiones de serie bloqueadas siguen canceladas (no se regeneraron)'
);
select is_empty(
  $$ select n.id from public.notificaciones n
     where n.profesional_id = 'b7000000-0000-4000-8000-000000000001' and n.tipo <> 'prueba'
       and (pg_catalog.length(n.titulo) > 40 or pg_catalog.length(n.cuerpo) > 120
            or n.titulo || ' ' || n.cuerpo ~* '(terapia|psic[oó]log|psiquiatr|sesi[oó]n|operaciones|backtest|responsable)') $$,
  'avisos: título ≤ 40, cuerpo ≤ 120, sin palabras prohibidas ni el nombre del profesional ni del tutor'
);
select is(
  (select pg_catalog.array_agg(distinct actor) from public.turnos_eventos
   where profesional_id = 'b7000000-0000-4000-8000-000000000001'),
  array['profesional'], 'todos los eventos de las operaciones tienen actor profesional'
);

select * from finish();
rollback;
