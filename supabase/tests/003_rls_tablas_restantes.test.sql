-- Matriz A contra B en las tablas que 001 no cubre por comportamiento (ESPECIFICACION §6.3, §8; CLAUDE.md regla 12).
-- En cada tabla: A ve solo lo suyo y no inserta, modifica ni borra lo de B (0 filas o 42501); en las tablas sin
-- grants para authenticated, ningún acceso. También el Super Admin con aal2 y el índice único parcial de conflictos.
-- Datos propios del test (no usa seed.sql); todo se deshace con el rollback.
begin;
create extension if not exists pgtap with schema extensions;

select plan(69);

-- ---------- Datos (como dueño, sin RLS) ----------
insert into auth.users (id, email, aud, role) values
  ('a3000000-0000-4000-8000-00000000000a', 'qa3.a@qa.test', 'authenticated', 'authenticated'),
  ('a3000000-0000-4000-8000-00000000000b', 'qa3.b@qa.test', 'authenticated', 'authenticated'),
  ('a3000000-0000-4000-8000-00000000000d', 'qa3.admin@qa.test', 'authenticated', 'authenticated');
insert into public.super_admin (user_id) values ('a3000000-0000-4000-8000-00000000000d');
insert into public.profesionales (id, user_id, nombre, apellido, email, plan, limite, activo, honorario) values
  ('b3000000-0000-4000-8000-00000000000a', 'a3000000-0000-4000-8000-00000000000a', 'QA', 'Ana', 'qa3.a@qa.test', 'fundador', null, true, 9000),
  ('b3000000-0000-4000-8000-00000000000b', 'a3000000-0000-4000-8000-00000000000b', 'QA', 'Bruno', 'qa3.b@qa.test', 'fundador', null, true, 8000);
insert into public.pacientes (id, profesional_id, apellido, nombre) values
  ('c3000000-0000-4000-8000-0000000000a1', 'b3000000-0000-4000-8000-00000000000a', 'Alfa', 'Uno'),
  ('c3000000-0000-4000-8000-0000000000b1', 'b3000000-0000-4000-8000-00000000000b', 'Beta', 'Uno');
insert into public.recurrencias (id, profesional_id, paciente_id, tipo, dia_semana, hora_local, ancla, intervalo_semanas, vigente_desde) values
  ('d3000000-0000-4000-8000-0000000000a1', 'b3000000-0000-4000-8000-00000000000a', 'c3000000-0000-4000-8000-0000000000a1',
   'cada_n_semanas', 1, '10:00', '2027-01-04', 1, '2027-01-04'),
  ('d3000000-0000-4000-8000-0000000000b1', 'b3000000-0000-4000-8000-00000000000b', 'c3000000-0000-4000-8000-0000000000b1',
   'cada_n_semanas', 2, '11:00', '2027-01-05', 2, '2027-01-05');
insert into public.turnos (id, profesional_id, paciente_id, origen, inicio, fin, honorario) values
  ('e3000000-0000-4000-8000-0000000000a1', 'b3000000-0000-4000-8000-00000000000a', 'c3000000-0000-4000-8000-0000000000a1',
   'extra', '2027-02-01 10:00-03', '2027-02-01 10:50-03', 9000),
  ('e3000000-0000-4000-8000-0000000000b1', 'b3000000-0000-4000-8000-00000000000b', 'c3000000-0000-4000-8000-0000000000b1',
   'extra', '2027-02-01 10:00-03', '2027-02-01 10:50-03', 8000);
insert into public.horarios_atencion (id, profesional_id, dia_semana, desde, hasta) values
  ('13000000-0000-4000-8000-0000000000a1', 'b3000000-0000-4000-8000-00000000000a', 1, '09:00', '13:00'),
  ('13000000-0000-4000-8000-0000000000b1', 'b3000000-0000-4000-8000-00000000000b', 1, '09:00', '13:00');
insert into public.aceptaciones_legales (id, profesional_id, paciente_id, documento, version) values
  ('23000000-0000-4000-8000-0000000000a1', 'b3000000-0000-4000-8000-00000000000a', null, 'terminos', '1'),
  ('23000000-0000-4000-8000-0000000000b1', 'b3000000-0000-4000-8000-00000000000b', null, 'terminos', '1'),
  ('23000000-0000-4000-8000-0000000000b2', 'b3000000-0000-4000-8000-00000000000b', 'c3000000-0000-4000-8000-0000000000b1', 'aviso_paciente', '1');
insert into public.paciente_accesos (id, paciente_id, profesional_id, token_hash, origen) values
  ('33000000-0000-4000-8000-0000000000b1', 'c3000000-0000-4000-8000-0000000000b1', 'b3000000-0000-4000-8000-00000000000b',
   extensions.digest('qa3-token-b', 'sha256'), 'link');
insert into public.turnos_eventos (turno_id, profesional_id, actor, acceso_id, evento) values
  ('e3000000-0000-4000-8000-0000000000a1', 'b3000000-0000-4000-8000-00000000000a', 'profesional', null, 'qa3_evento_a'),
  ('e3000000-0000-4000-8000-0000000000b1', 'b3000000-0000-4000-8000-00000000000b', 'paciente',
   '33000000-0000-4000-8000-0000000000b1', 'qa3_evento_b');
insert into public.bloqueos (id, profesional_id, tipo, inicio, fin) values
  ('43000000-0000-4000-8000-0000000000a1', 'b3000000-0000-4000-8000-00000000000a', 'dia', '2027-03-01 00:00-03', '2027-03-02 00:00-03'),
  ('43000000-0000-4000-8000-0000000000b1', 'b3000000-0000-4000-8000-00000000000b', 'dia', '2027-03-01 00:00-03', '2027-03-02 00:00-03');
insert into public.feriados (fecha, nombre, tipo) values ('2099-12-25', 'Feriado QA 3', 'inamovible')
  on conflict (fecha) do nothing;
insert into public.respuestas_feriado (id, profesional_id, fecha) values
  ('53000000-0000-4000-8000-0000000000a1', 'b3000000-0000-4000-8000-00000000000a', '2099-12-25'),
  ('53000000-0000-4000-8000-0000000000b1', 'b3000000-0000-4000-8000-00000000000b', '2099-12-25');
insert into public.conflictos_agenda (id, profesional_id, paciente_id, recurrencia_id, fecha_ocurrencia, motivo) values
  ('63000000-0000-4000-8000-0000000000a1', 'b3000000-0000-4000-8000-00000000000a', 'c3000000-0000-4000-8000-0000000000a1',
   'd3000000-0000-4000-8000-0000000000a1', '2027-01-11', 'choque QA'),
  ('63000000-0000-4000-8000-0000000000b1', 'b3000000-0000-4000-8000-00000000000b', 'c3000000-0000-4000-8000-0000000000b1',
   'd3000000-0000-4000-8000-0000000000b1', '2027-01-19', 'choque QA');
insert into public.notificaciones (id, profesional_id, paciente_id, turno_id, destinatario, tipo, dedupe_key, titulo, cuerpo, expira_en) values
  ('73000000-0000-4000-8000-0000000000a1', 'b3000000-0000-4000-8000-00000000000a', null, null, 'profesional', 'prueba',
   'qa3-a', 'Aviso', 'Cuerpo', '2099-01-01 00:00-03'),
  ('73000000-0000-4000-8000-0000000000b1', 'b3000000-0000-4000-8000-00000000000b', 'c3000000-0000-4000-8000-0000000000b1',
   'e3000000-0000-4000-8000-0000000000b1', 'paciente', 'dia_anterior', 'qa3-b', 'Aviso', 'Cuerpo', '2099-01-01 00:00-03');
insert into public.push_log (notificacion_id, suscripcion_id, intento, http_status) values
  ('73000000-0000-4000-8000-0000000000b1', null, 1, 201);
insert into public.vinculaciones_pendientes (id, secreto_hash, codigo_hash, expira, paciente_id, profesional_id, aprobada) values
  ('83000000-0000-4000-8000-0000000000b1', extensions.digest('qa3-secreto', 'sha256'), extensions.digest('qa3-codigo', 'sha256'),
   pg_catalog.now() + interval '10 minutes', 'c3000000-0000-4000-8000-0000000000b1', 'b3000000-0000-4000-8000-00000000000b',
   pg_catalog.now());
insert into public.intentos_vinculacion (ip_hmac, exito) values (extensions.digest('qa3-ip', 'sha256'), false);

-- ---------- Profesional A (aal1) ----------
set local role authenticated;
set local request.jwt.claims to '{"sub":"a3000000-0000-4000-8000-00000000000a","role":"authenticated","aal":"aal1"}';

-- horarios_atencion: CRUD del dueño, nada sobre B.
select results_eq($$ select id from public.horarios_atencion $$,
  $$ values ('13000000-0000-4000-8000-0000000000a1'::uuid) $$, 'horarios_atencion: A ve solo los suyos');
select throws_ok(
  $$ insert into public.horarios_atencion (profesional_id, dia_semana, desde, hasta)
     values ('b3000000-0000-4000-8000-00000000000b', 2, '09:00', '10:00') $$,
  '42501', null, 'horarios_atencion: A no inserta para B');
select results_eq(
  $$ with x as (update public.horarios_atencion set hasta = '20:00' where id = '13000000-0000-4000-8000-0000000000b1' returning 1)
     select count(*) from x $$,
  $$ values (0::bigint) $$, 'horarios_atencion: A no modifica los de B');
select results_eq(
  $$ with x as (delete from public.horarios_atencion where id = '13000000-0000-4000-8000-0000000000b1' returning 1)
     select count(*) from x $$,
  $$ values (0::bigint) $$, 'horarios_atencion: A no borra los de B');
select throws_ok(
  $$ update public.horarios_atencion set profesional_id = 'b3000000-0000-4000-8000-00000000000b' $$,
  '42501', null, 'horarios_atencion: A no pasa un horario suyo a B (columna fuera del grant)');
select lives_ok(
  $$ insert into public.horarios_atencion (profesional_id, dia_semana, desde, hasta)
     values ('b3000000-0000-4000-8000-00000000000a', 2, '14:00', '18:00') $$,
  'horarios_atencion: A agrega un horario propio');
select results_eq(
  $$ with x as (update public.horarios_atencion set hasta = '19:00' where dia_semana = 2 returning 1) select count(*) from x $$,
  $$ values (1::bigint) $$, 'horarios_atencion: A modifica el suyo');
select results_eq(
  $$ with x as (delete from public.horarios_atencion where dia_semana = 2 returning 1) select count(*) from x $$,
  $$ values (1::bigint) $$, 'horarios_atencion: A borra el suyo');

-- aceptaciones_legales: A registra las suyas; nunca la de un paciente ni como B; sin update ni delete.
select results_eq($$ select id from public.aceptaciones_legales $$,
  $$ values ('23000000-0000-4000-8000-0000000000a1'::uuid) $$, 'aceptaciones_legales: A ve solo las suyas');
select throws_ok(
  $$ insert into public.aceptaciones_legales (profesional_id, documento, version)
     values ('b3000000-0000-4000-8000-00000000000b', 'privacidad', '1') $$,
  '42501', null, 'aceptaciones_legales: A no registra aceptaciones como B');
select throws_ok(
  $$ insert into public.aceptaciones_legales (profesional_id, paciente_id, documento, version)
     values ('b3000000-0000-4000-8000-00000000000a', 'c3000000-0000-4000-8000-0000000000a1', 'aviso_paciente', '1') $$,
  '42501', null, 'aceptaciones_legales: A no registra la aceptación de un paciente (paciente_id fuera del grant)');
select throws_ok(
  $$ insert into public.aceptaciones_legales (profesional_id, documento, version)
     values ('b3000000-0000-4000-8000-00000000000a', 'aviso_paciente', '2') $$,
  '42501', null, 'aceptaciones_legales: A no registra el documento del paciente como propio');
select throws_ok(
  $$ insert into public.aceptaciones_legales (profesional_id, documento, version)
     values ('b3000000-0000-4000-8000-00000000000a', 'contrato', '1') $$,
  '42501', null, 'aceptaciones_legales: A no registra un documento inválido');
select throws_ok(
  $$ update public.aceptaciones_legales set version = '9' where id = '23000000-0000-4000-8000-0000000000b1' $$,
  '42501', null, 'aceptaciones_legales: A no modifica (sin grant de update)');
select throws_ok(
  $$ delete from public.aceptaciones_legales where id = '23000000-0000-4000-8000-0000000000b1' $$,
  '42501', null, 'aceptaciones_legales: A no borra (sin grant de delete)');
select lives_ok(
  $$ insert into public.aceptaciones_legales (profesional_id, documento, version)
     values ('b3000000-0000-4000-8000-00000000000a', 'privacidad', '1') $$,
  'aceptaciones_legales: A registra su aceptación de Privacidad');

-- turnos_eventos: lectura del dueño, escritura solo por funciones.
select results_eq($$ select evento from public.turnos_eventos $$,
  $$ values ('qa3_evento_a'::text) $$, 'turnos_eventos: A ve solo los suyos');
select throws_ok(
  $$ insert into public.turnos_eventos (turno_id, profesional_id, actor, evento)
     values ('e3000000-0000-4000-8000-0000000000b1', 'b3000000-0000-4000-8000-00000000000b', 'profesional', 'x') $$,
  '42501', null, 'turnos_eventos: A no inserta eventos de B');
select throws_ok($$ update public.turnos_eventos set evento = 'x' where evento = 'qa3_evento_b' $$,
  '42501', null, 'turnos_eventos: A no modifica eventos de B');
select throws_ok($$ delete from public.turnos_eventos where evento = 'qa3_evento_b' $$,
  '42501', null, 'turnos_eventos: A no borra eventos de B');

-- bloqueos: lectura del dueño, escritura por funciones (Fase 2b).
select results_eq($$ select id from public.bloqueos $$,
  $$ values ('43000000-0000-4000-8000-0000000000a1'::uuid) $$, 'bloqueos: A ve solo los suyos');
select throws_ok(
  $$ insert into public.bloqueos (profesional_id, tipo, inicio, fin)
     values ('b3000000-0000-4000-8000-00000000000b', 'dia', '2027-04-01 00:00-03', '2027-04-02 00:00-03') $$,
  '42501', null, 'bloqueos: A no inserta bloqueos de B');
select throws_ok($$ update public.bloqueos set mensaje = 'x' where id = '43000000-0000-4000-8000-0000000000b1' $$,
  '42501', null, 'bloqueos: A no modifica bloqueos de B');
select throws_ok($$ delete from public.bloqueos where id = '43000000-0000-4000-8000-0000000000b1' $$,
  '42501', null, 'bloqueos: A no borra bloqueos de B');

-- respuestas_feriado
select results_eq($$ select id from public.respuestas_feriado $$,
  $$ values ('53000000-0000-4000-8000-0000000000a1'::uuid) $$, 'respuestas_feriado: A ve solo las suyas');
select throws_ok(
  $$ insert into public.respuestas_feriado (profesional_id, fecha) values ('b3000000-0000-4000-8000-00000000000b', '2099-12-25') $$,
  '42501', null, 'respuestas_feriado: A no inserta respuestas de B');
select throws_ok(
  $$ update public.respuestas_feriado set respuesta = 'no_atiendo' where id = '53000000-0000-4000-8000-0000000000b1' $$,
  '42501', null, 'respuestas_feriado: A no responde por B');
select throws_ok($$ delete from public.respuestas_feriado where id = '53000000-0000-4000-8000-0000000000b1' $$,
  '42501', null, 'respuestas_feriado: A no borra respuestas de B');

-- conflictos_agenda
select results_eq($$ select id from public.conflictos_agenda $$,
  $$ values ('63000000-0000-4000-8000-0000000000a1'::uuid) $$, 'conflictos_agenda: A ve solo los suyos');
select throws_ok(
  $$ insert into public.conflictos_agenda (profesional_id, paciente_id, fecha_ocurrencia, motivo)
     values ('b3000000-0000-4000-8000-00000000000b', 'c3000000-0000-4000-8000-0000000000b1', '2027-01-26', 'x') $$,
  '42501', null, 'conflictos_agenda: A no inserta conflictos de B');
select throws_ok(
  $$ update public.conflictos_agenda set resuelto = pg_catalog.now() where id = '63000000-0000-4000-8000-0000000000b1' $$,
  '42501', null, 'conflictos_agenda: A no resuelve conflictos de B');
select throws_ok($$ delete from public.conflictos_agenda where id = '63000000-0000-4000-8000-0000000000b1' $$,
  '42501', null, 'conflictos_agenda: A no borra conflictos de B');

-- notificaciones: la cola la maneja la Edge Function (service_role).
select results_eq($$ select id from public.notificaciones $$,
  $$ values ('73000000-0000-4000-8000-0000000000a1'::uuid) $$, 'notificaciones: A ve solo las suyas');
select throws_ok(
  $$ insert into public.notificaciones (profesional_id, destinatario, tipo, dedupe_key, titulo, cuerpo, expira_en)
     values ('b3000000-0000-4000-8000-00000000000b', 'profesional', 'prueba', 'qa3-x', 'Aviso', 'Cuerpo', '2099-01-01 00:00-03') $$,
  '42501', null, 'notificaciones: A no encola avisos para B');
select throws_ok(
  $$ update public.notificaciones set estado = 'descartada' where id = '73000000-0000-4000-8000-0000000000b1' $$,
  '42501', null, 'notificaciones: A no modifica avisos de B');
select throws_ok($$ delete from public.notificaciones where id = '73000000-0000-4000-8000-0000000000b1' $$,
  '42501', null, 'notificaciones: A no borra avisos de B');

-- Sin ningún acceso para authenticated: vinculaciones_pendientes, intentos_vinculacion, push_log.
select throws_ok($$ select 1 from public.vinculaciones_pendientes $$, '42501', null, 'vinculaciones_pendientes: A no lee');
select throws_ok(
  $$ insert into public.vinculaciones_pendientes (secreto_hash, codigo_hash, expira)
     values (extensions.digest('qa3-x1', 'sha256'), extensions.digest('qa3-x2', 'sha256'), pg_catalog.now() + interval '1 hour') $$,
  '42501', null, 'vinculaciones_pendientes: A no inserta');
select throws_ok(
  $$ update public.vinculaciones_pendientes set canjeada = pg_catalog.now() where id = '83000000-0000-4000-8000-0000000000b1' $$,
  '42501', null, 'vinculaciones_pendientes: A no aprueba ni canjea vinculaciones de B');
select throws_ok($$ delete from public.vinculaciones_pendientes $$, '42501', null, 'vinculaciones_pendientes: A no borra');
select throws_ok($$ select 1 from public.intentos_vinculacion $$, '42501', null, 'intentos_vinculacion: A no lee');
select throws_ok($$ insert into public.intentos_vinculacion (exito) values (true) $$, '42501', null, 'intentos_vinculacion: A no inserta');
select throws_ok($$ update public.intentos_vinculacion set exito = true $$, '42501', null, 'intentos_vinculacion: A no modifica');
select throws_ok($$ delete from public.intentos_vinculacion $$, '42501', null, 'intentos_vinculacion: A no borra');
select throws_ok($$ select 1 from public.push_log $$, '42501', null, 'push_log: A no lee');
select throws_ok(
  $$ insert into public.push_log (notificacion_id, intento) values ('73000000-0000-4000-8000-0000000000b1', 2) $$,
  '42501', null, 'push_log: A no inserta');
select throws_ok($$ update public.push_log set http_status = 500 $$, '42501', null, 'push_log: A no modifica');
select throws_ok($$ delete from public.push_log $$, '42501', null, 'push_log: A no borra');
reset role;

-- ---------- Profesional B: ve lo suyo (los 0 de A no son por tablas vacías) ----------
set local role authenticated;
set local request.jwt.claims to '{"sub":"a3000000-0000-4000-8000-00000000000b","role":"authenticated","aal":"aal1"}';
select results_eq(
  $$ select (select count(*) from public.horarios_atencion), (select count(*) from public.aceptaciones_legales),
            (select count(*) from public.turnos_eventos), (select count(*) from public.bloqueos),
            (select count(*) from public.respuestas_feriado), (select count(*) from public.conflictos_agenda),
            (select count(*) from public.notificaciones) $$,
  $$ values (1::bigint, 2::bigint, 1::bigint, 1::bigint, 1::bigint, 1::bigint, 1::bigint) $$,
  'B ve sus filas en las 7 tablas con lectura'
);
reset role;

-- ---------- Super Admin con aal2: no lee datos de consultorios ni escribe ----------
set local role authenticated;
set local request.jwt.claims to '{"sub":"a3000000-0000-4000-8000-00000000000d","role":"authenticated","aal":"aal2"}';
select is(interno.es_super_admin(), true, 'el Super Admin del test tiene aal2');
select is((select count(*) from public.profesionales), 0::bigint, 'Super Admin aal2 no lee profesionales');
select is((select count(*) from public.bloqueos), 0::bigint, 'Super Admin aal2 no lee bloqueos');
select is(
  (select count(*) from public.horarios_atencion) + (select count(*) from public.aceptaciones_legales)
  + (select count(*) from public.turnos_eventos) + (select count(*) from public.respuestas_feriado)
  + (select count(*) from public.conflictos_agenda) + (select count(*) from public.notificaciones),
  0::bigint, 'Super Admin aal2 no lee horarios, aceptaciones, eventos, feriados respondidos, conflictos ni avisos'
);
select results_eq(
  $$ with x as (update public.profesionales set honorario = 1 returning 1) select count(*) from x $$,
  $$ values (0::bigint) $$, 'Super Admin aal2 no edita profesionales (0 filas)');
select throws_ok(
  $$ insert into public.pacientes (profesional_id, apellido, nombre) values ('b3000000-0000-4000-8000-00000000000b', 'X', 'Y') $$,
  '42501', null, 'Super Admin aal2 no crea pacientes');
select throws_ok(
  $$ insert into public.horarios_atencion (profesional_id, dia_semana, desde, hasta)
     values ('b3000000-0000-4000-8000-00000000000b', 3, '09:00', '10:00') $$,
  '42501', null, 'Super Admin aal2 no crea horarios');
select throws_ok($$ delete from public.bloqueos $$, '42501', null, 'Super Admin aal2 no borra bloqueos');
select throws_ok(
  $$ insert into public.bloqueos (profesional_id, tipo, inicio, fin)
     values ('b3000000-0000-4000-8000-00000000000b', 'dia', '2027-05-01 00:00-03', '2027-05-02 00:00-03') $$,
  '42501', null, 'Super Admin aal2 no crea bloqueos');
select results_eq(
  $$ with x as (delete from public.horarios_atencion returning 1) select count(*) from x $$,
  $$ values (0::bigint) $$, 'Super Admin aal2 no borra horarios (0 filas)');
select throws_ok($$ select 1 from public.admin_log $$, '42501', null, 'Super Admin aal2 no lee admin_log directo (solo admin_*)');
reset role;

-- ---------- Estado final como dueño: nada de B cambió ----------
select results_eq(
  $$ select hasta from public.horarios_atencion where id = '13000000-0000-4000-8000-0000000000b1' $$,
  $$ values ('13:00'::time) $$, 'el horario de B sigue intacto');
select is((select count(*) from public.aceptaciones_legales where profesional_id = 'b3000000-0000-4000-8000-00000000000b'),
  2::bigint, 'las aceptaciones de B siguen intactas');
select results_eq(
  $$ select r.respuesta, c.resuelto is null, n.estado, (select count(*) from public.bloqueos b where b.profesional_id = r.profesional_id)
     from public.respuestas_feriado r
     join public.conflictos_agenda c on c.profesional_id = r.profesional_id
     join public.notificaciones n on n.profesional_id = r.profesional_id
     where r.profesional_id = 'b3000000-0000-4000-8000-00000000000b' $$,
  $$ values ('pendiente'::text, true, 'pendiente'::text, 1::bigint) $$,
  'respuesta, conflicto, aviso y bloqueo de B siguen intactos');
select results_eq(
  $$ select (select count(*) from public.vinculaciones_pendientes where canjeada is null),
            (select count(*) from public.intentos_vinculacion where ip_hmac = extensions.digest('qa3-ip', 'sha256')),
            (select count(*) from public.push_log where notificacion_id = '73000000-0000-4000-8000-0000000000b1') $$,
  $$ values (1::bigint, 1::bigint, 1::bigint) $$,
  'vinculación, intento y registro de entrega siguen intactos');

-- ---------- conflictos_agenda: un solo conflicto abierto por ocurrencia de una serie (a4be38f) ----------
select throws_ok(
  $$ insert into public.conflictos_agenda (profesional_id, paciente_id, recurrencia_id, fecha_ocurrencia, motivo)
     values ('b3000000-0000-4000-8000-00000000000b', 'c3000000-0000-4000-8000-0000000000b1',
             'd3000000-0000-4000-8000-0000000000b1', '2027-01-19', 'otra vez') $$,
  '23505', null, 'un segundo conflicto abierto para la misma ocurrencia falla');
select lives_ok(
  $$ insert into public.conflictos_agenda (profesional_id, paciente_id, recurrencia_id, fecha_ocurrencia, motivo, resuelto)
     values ('b3000000-0000-4000-8000-00000000000b', 'c3000000-0000-4000-8000-0000000000b1',
             'd3000000-0000-4000-8000-0000000000b1', '2027-01-19', 'ya resuelto', pg_catalog.now()) $$,
  'un conflicto resuelto de la misma ocurrencia convive con el abierto');
update public.conflictos_agenda set resuelto = pg_catalog.now() where id = '63000000-0000-4000-8000-0000000000b1';
select lives_ok(
  $$ insert into public.conflictos_agenda (profesional_id, paciente_id, recurrencia_id, fecha_ocurrencia, motivo)
     values ('b3000000-0000-4000-8000-00000000000b', 'c3000000-0000-4000-8000-0000000000b1',
             'd3000000-0000-4000-8000-0000000000b1', '2027-01-19', 'reaparece') $$,
  'resuelto el abierto, la ocurrencia puede volver a registrarse');
select lives_ok(
  $$ insert into public.conflictos_agenda (profesional_id, paciente_id, recurrencia_id, fecha_ocurrencia, motivo)
     values ('b3000000-0000-4000-8000-00000000000b', 'c3000000-0000-4000-8000-0000000000b1',
             'd3000000-0000-4000-8000-0000000000b1', '2027-02-02', 'otra fecha') $$,
  'otra ocurrencia de la misma serie no choca');
select lives_ok(
  $$ insert into public.conflictos_agenda (profesional_id, paciente_id, fecha_ocurrencia, motivo) values
     ('b3000000-0000-4000-8000-00000000000b', 'c3000000-0000-4000-8000-0000000000b1', '2027-01-19', 'sin serie 1'),
     ('b3000000-0000-4000-8000-00000000000b', 'c3000000-0000-4000-8000-0000000000b1', '2027-01-19', 'sin serie 2') $$,
  'los conflictos sin serie quedan fuera del índice parcial');

select * from finish();
rollback;
