-- Matriz RLS por rol × operación × tabla (ESPECIFICACION §6.1, §6.3, §8; CLAUDE.md regla 12).
-- Roles: anon, authenticated sin profesional, profesional A, profesional B (Starter con límite),
-- profesional suspendido, Super Admin con aal1 y con aal2. Datos propios del test (no usa seed.sql).
-- El token del paciente y el token ics se prueban con las funciones portal_* (Fase 2c).
begin;
create extension if not exists pgtap with schema extensions;

select plan(77);

-- ---------- Datos (como dueño, sin RLS) ----------
insert into auth.users (id, email, aud, role) values
  ('a0000000-0000-4000-8000-00000000000a', 'qa.a@qa.test', 'authenticated', 'authenticated'),
  ('a0000000-0000-4000-8000-00000000000b', 'qa.b@qa.test', 'authenticated', 'authenticated'),
  ('a0000000-0000-4000-8000-00000000000c', 'qa.s@qa.test', 'authenticated', 'authenticated'),
  ('a0000000-0000-4000-8000-00000000000d', 'qa.admin@qa.test', 'authenticated', 'authenticated'),
  ('a0000000-0000-4000-8000-00000000000e', 'qa.nadie@qa.test', 'authenticated', 'authenticated');
insert into public.super_admin (user_id) values ('a0000000-0000-4000-8000-00000000000d');
insert into public.profesionales (id, user_id, nombre, apellido, email, plan, limite, activo, honorario) values
  ('b0000000-0000-4000-8000-00000000000a', 'a0000000-0000-4000-8000-00000000000a', 'QA', 'Ana', 'qa.a@qa.test', 'fundador', null, true, 9000),
  ('b0000000-0000-4000-8000-00000000000b', 'a0000000-0000-4000-8000-00000000000b', 'QA', 'Bruno', 'qa.b@qa.test', 'starter', 2, true, 8000),
  ('b0000000-0000-4000-8000-00000000000c', 'a0000000-0000-4000-8000-00000000000c', 'QA', 'Susp', 'qa.s@qa.test', 'starter', 15, false, 7000);
insert into public.pacientes (id, profesional_id, apellido, nombre, activo) values
  ('c0000000-0000-4000-8000-0000000000a1', 'b0000000-0000-4000-8000-00000000000a', 'Alfa', 'Uno', true),
  ('c0000000-0000-4000-8000-0000000000b1', 'b0000000-0000-4000-8000-00000000000b', 'Beta', 'Uno', true),
  ('c0000000-0000-4000-8000-0000000000b2', 'b0000000-0000-4000-8000-00000000000b', 'Beta', 'Dos', true),
  ('c0000000-0000-4000-8000-0000000000b3', 'b0000000-0000-4000-8000-00000000000b', 'Beta', 'Tres', false),
  ('c0000000-0000-4000-8000-0000000000c1', 'b0000000-0000-4000-8000-00000000000c', 'Susp', 'Uno', true);
insert into public.recurrencias (id, profesional_id, paciente_id, tipo, dia_semana, hora_local, ancla, intervalo_semanas, vigente_desde) values
  ('d0000000-0000-4000-8000-0000000000b1', 'b0000000-0000-4000-8000-00000000000b', 'c0000000-0000-4000-8000-0000000000b1',
   'cada_n_semanas', 1, '10:00', '2027-01-04', 1, '2027-01-04');
insert into public.turnos (id, profesional_id, paciente_id, origen, inicio, fin, honorario) values
  ('e0000000-0000-4000-8000-0000000000a1', 'b0000000-0000-4000-8000-00000000000a', 'c0000000-0000-4000-8000-0000000000a1',
   'extra', pg_catalog.now(), pg_catalog.now() + interval '50 minutes', 9000),
  ('e0000000-0000-4000-8000-0000000000b0', 'b0000000-0000-4000-8000-00000000000b', 'c0000000-0000-4000-8000-0000000000b1',
   'extra', pg_catalog.now(), pg_catalog.now() + interval '50 minutes', 8000),
  ('e0000000-0000-4000-8000-0000000000c1', 'b0000000-0000-4000-8000-00000000000c', 'c0000000-0000-4000-8000-0000000000c1',
   'extra', pg_catalog.now(), pg_catalog.now() + interval '50 minutes', 7000);
insert into public.turnos (id, profesional_id, paciente_id, recurrencia_id, fecha_ocurrencia, origen, inicio, fin, honorario) values
  ('e0000000-0000-4000-8000-0000000000b1', 'b0000000-0000-4000-8000-00000000000b', 'c0000000-0000-4000-8000-0000000000b1',
   'd0000000-0000-4000-8000-0000000000b1', '2027-01-04', 'serie',
   '2027-01-04 10:00-03', '2027-01-04 10:45-03', 8000);
insert into public.paciente_notas (profesional_id, paciente_id, texto) values
  ('b0000000-0000-4000-8000-00000000000b', 'c0000000-0000-4000-8000-0000000000b1', 'Nota de B');
insert into public.paciente_accesos (paciente_id, profesional_id, token_hash, origen) values
  ('c0000000-0000-4000-8000-0000000000b1', 'b0000000-0000-4000-8000-00000000000b', extensions.digest('token-b', 'sha256'), 'link'),
  ('c0000000-0000-4000-8000-0000000000b1', 'b0000000-0000-4000-8000-00000000000b', extensions.digest('token-b-ics', 'sha256'), 'ics');
insert into public.alertas (id, profesional_id, tipo, titulo) values
  ('f0000000-0000-4000-8000-000000000001', null, 'plataforma', 'Alerta de plataforma QA'),
  ('f0000000-0000-4000-8000-0000000000a1', 'b0000000-0000-4000-8000-00000000000a', 'conflicto', 'Alerta de A'),
  ('f0000000-0000-4000-8000-0000000000b1', 'b0000000-0000-4000-8000-00000000000b', 'conflicto', 'Alerta de B');
-- Suscripciones de avisos: dispositivo de A, dispositivo de B y una del paciente de B (por su acceso).
insert into public.suscripciones_push (id, endpoint, p256dh, auth, profesional_id, paciente_id, acceso_id) values
  ('90000000-0000-4000-8000-0000000000a1', 'https://push.qa.test/a1', repeat('A', 87), repeat('B', 22),
   'b0000000-0000-4000-8000-00000000000a', null, null),
  ('90000000-0000-4000-8000-0000000000b1', 'https://push.qa.test/b1', repeat('C', 87), repeat('D', 22),
   'b0000000-0000-4000-8000-00000000000b', null, null);
insert into public.suscripciones_push (id, endpoint, p256dh, auth, profesional_id, paciente_id, acceso_id)
select '90000000-0000-4000-8000-0000000000b2', 'https://push.qa.test/b2', repeat('E', 87), repeat('F', 22),
       pa.profesional_id, pa.paciente_id, pa.id
from public.paciente_accesos pa where pa.token_hash = extensions.digest('token-b', 'sha256');
insert into public.feriados (fecha, nombre, tipo) values ('2099-07-09', 'Feriado QA', 'inamovible')
  on conflict (fecha) do nothing;

-- ---------- Integridad de tenant por FK compuesta (sin RLS de por medio) ----------
select throws_ok(
  $$ insert into public.turnos (profesional_id, paciente_id, origen, inicio, fin, honorario)
     values ('b0000000-0000-4000-8000-00000000000a', 'c0000000-0000-4000-8000-0000000000b1', 'extra',
             '2027-02-01 10:00-03', '2027-02-01 11:00-03', 1) $$,
  '23503', null, 'FK compuesta: un turno de A no puede apuntar a un paciente de B'
);
select throws_ok(
  $$ insert into public.turnos (profesional_id, paciente_id, recurrencia_id, fecha_ocurrencia, origen, inicio, fin, honorario)
     values ('b0000000-0000-4000-8000-00000000000b', 'c0000000-0000-4000-8000-0000000000b2',
             'd0000000-0000-4000-8000-0000000000b1', '2027-01-11', 'serie', '2027-01-11 12:00-03', '2027-01-11 13:00-03', 1) $$,
  '23503', null, 'FK compuesta: un turno no puede colgar de la serie de otro paciente'
);
select throws_ok(
  $$ insert into public.alertas (profesional_id, paciente_id, tipo, titulo)
     values ('b0000000-0000-4000-8000-00000000000a', 'c0000000-0000-4000-8000-0000000000b1', 'conflicto', 'x') $$,
  '23503', null, 'FK compuesta: una alerta de A no puede nombrar a un paciente de B'
);
select throws_ok(
  $$ insert into public.notificaciones (profesional_id, turno_id, destinatario, tipo, dedupe_key, titulo, cuerpo, expira_en)
     values ('b0000000-0000-4000-8000-00000000000a', 'e0000000-0000-4000-8000-0000000000b0', 'profesional', 'prueba',
             'qa-fk', 'Aviso', 'Cuerpo', pg_catalog.now() + interval '1 day') $$,
  '23503', null, 'FK compuesta: un aviso de A no puede apuntar a un turno de B'
);
select throws_ok(
  $$ insert into public.turnos (profesional_id, paciente_id, origen, inicio, fin, honorario)
     values ('b0000000-0000-4000-8000-00000000000a', 'c0000000-0000-4000-8000-0000000000a1', 'extra',
             pg_catalog.now() + interval '10 minutes', pg_catalog.now() + interval '1 hour', 1) $$,
  '23P01', null, 'sin choques: dos turnos activos del mismo profesional no se solapan'
);

-- ---------- anon: 42501 en todo ----------
set local role anon;
select throws_ok($$ select 1 from public.pacientes $$, '42501', null, 'anon no lee pacientes');
select throws_ok($$ select 1 from public.turnos $$, '42501', null, 'anon no lee turnos');
select throws_ok($$ select 1 from public.profesionales $$, '42501', null, 'anon no lee profesionales');
select throws_ok($$ select 1 from public.feriados $$, '42501', null, 'anon no lee feriados');
select throws_ok($$ select 1 from public.v_turnos_hoy $$, '42501', null, 'anon no lee v_turnos_hoy');
select throws_ok($$ select 1 from public.super_admin $$, '42501', null, 'anon no lee super_admin');
select throws_ok($$ select 1 from public.paciente_accesos $$, '42501', null, 'anon no lee paciente_accesos');
select throws_ok(
  $$ insert into public.pacientes (profesional_id, apellido, nombre) values ('b0000000-0000-4000-8000-00000000000a', 'X', 'Y') $$,
  '42501', null, 'anon no crea pacientes'
);
select throws_ok($$ update public.alertas set leida = pg_catalog.now() $$, '42501', null, 'anon no modifica alertas');
select throws_ok($$ delete from public.paciente_notas $$, '42501', null, 'anon no borra notas');
-- El paciente no tiene rol propio en la base: llega como anon y solo opera por portal_*.
select throws_ok($$ delete from public.suscripciones_push $$, '42501', null, 'anon (y el paciente) no borra suscripciones de avisos');
select throws_ok($$ select interno.profesional_actual_id() $$, '42501', null, 'anon no ejecuta auxiliares de interno');
reset role;

-- ---------- authenticated sin fila de profesional ----------
set local role authenticated;
set local request.jwt.claims to '{"sub":"a0000000-0000-4000-8000-00000000000e","role":"authenticated","aal":"aal1"}';
select is((select count(*) from public.profesionales), 0::bigint, 'sin profesional: no ve profesionales');
select is((select count(*) from public.pacientes), 0::bigint, 'sin profesional: no ve pacientes');
select is((select count(*) from public.feriados), 0::bigint, 'sin profesional: no ve feriados');
select throws_ok(
  $$ insert into public.pacientes (profesional_id, apellido, nombre) values ('b0000000-0000-4000-8000-00000000000a', 'X', 'Y') $$,
  '42501', null, 'sin profesional: no crea pacientes en nombre de A'
);
reset role;

-- ---------- Profesional A (aal1) ----------
set local role authenticated;
set local request.jwt.claims to '{"sub":"a0000000-0000-4000-8000-00000000000a","role":"authenticated","aal":"aal1"}';
select results_eq($$ select id from public.profesionales $$,
  $$ values ('b0000000-0000-4000-8000-00000000000a'::uuid) $$, 'A ve solo su fila de profesionales');
select results_eq($$ select id from public.pacientes $$,
  $$ values ('c0000000-0000-4000-8000-0000000000a1'::uuid) $$, 'A ve solo sus pacientes');
select results_eq($$ select id from public.turnos $$,
  $$ values ('e0000000-0000-4000-8000-0000000000a1'::uuid) $$, 'A ve solo sus turnos');
select results_eq($$ select id from public.v_turnos_hoy $$,
  $$ values ('e0000000-0000-4000-8000-0000000000a1'::uuid) $$, 'v_turnos_hoy aplica la RLS de quien consulta');
select is((select count(*) from public.recurrencias), 0::bigint, 'A no ve series de B');
select is((select count(*) from public.paciente_notas), 0::bigint, 'A no ve notas de B');
select is((select count(*) from public.paciente_accesos), 0::bigint, 'A no ve accesos de B');
select is((select count(*) from public.super_admin), 0::bigint, 'A no ve super_admin');
select results_eq($$ select id from public.alertas $$,
  $$ values ('f0000000-0000-4000-8000-0000000000a1'::uuid) $$, 'A ve sus alertas y no las de B ni las de plataforma');
select ok((select count(*) from public.feriados) >= 1, 'A (activo) ve los feriados');
select is(interno.es_super_admin(), false, 'A no es Super Admin');
-- Columnas protegidas (§6.3): solo por admin_* o la Edge Function.
select throws_ok($$ update public.profesionales set plan = 'clinica' $$, '42501', null, 'A no cambia su plan');
select throws_ok($$ update public.profesionales set limite = null $$, '42501', null, 'A no cambia su límite');
select throws_ok($$ update public.profesionales set activo = true $$, '42501', null, 'A no cambia activo');
select throws_ok($$ update public.profesionales set email = 'otro@qa.test' $$, '42501', null, 'A no cambia su email');
select throws_ok($$ update public.profesionales set user_id = null $$, '42501', null, 'A no cambia user_id');
select throws_ok($$ update public.profesionales set zona_horaria = 'UTC' $$, '42501', null, 'A no cambia su zona horaria');
select throws_ok($$ update public.pacientes set profesional_id = 'b0000000-0000-4000-8000-00000000000b' $$,
  '42501', null, 'A no mueve un paciente a otro profesional');
select throws_ok($$ update public.pacientes set telefono_anterior = '+5491100000000' $$,
  '42501', null, 'A no escribe el teléfono anterior (solo el portal)');
select throws_ok($$ select token_hash from public.paciente_accesos $$, '42501', null, 'token_hash nunca sale de la base');
select throws_ok($$ select endpoint from public.suscripciones_push $$, '42501', null, 'A no lee endpoints de avisos');
select results_eq(
  $$ with x as (update public.profesionales set honorario = 9500 returning 1) select count(*) from x $$,
  $$ values (1::bigint) $$, 'A edita su honorario'
);
-- Escrituras sobre B: 0 filas o 42501.
select results_eq(
  $$ with x as (update public.pacientes set nombre = 'X' where id = 'c0000000-0000-4000-8000-0000000000b1' returning 1)
     select count(*) from x $$,
  $$ values (0::bigint) $$, 'A no modifica pacientes de B'
);
select results_eq(
  $$ with x as (update public.alertas set leida = pg_catalog.now() where id <> 'f0000000-0000-4000-8000-0000000000a1' returning 1)
     select count(*) from x $$,
  $$ values (0::bigint) $$, 'A no marca alertas de B ni de plataforma'
);
select results_eq(
  $$ with x as (delete from public.paciente_notas returning 1) select count(*) from x $$,
  $$ values (0::bigint) $$, 'A no borra notas de B'
);
select results_eq(
  $$ with x as (delete from public.suscripciones_push where profesional_id = 'b0000000-0000-4000-8000-00000000000b' returning 1)
     select count(*) from x $$,
  $$ values (0::bigint) $$, 'A no borra suscripciones de avisos de B (0 filas)'
);
select results_eq(
  $$ with x as (delete from public.suscripciones_push where id <> '90000000-0000-4000-8000-0000000000a1' returning 1)
     select count(*) from x $$,
  $$ values (0::bigint) $$, 'A no borra ninguna suscripción ajena, ni de dispositivos ni de pacientes'
);
select results_eq(
  $$ with x as (delete from public.suscripciones_push returning id) select id from x $$,
  $$ values ('90000000-0000-4000-8000-0000000000a1'::uuid) $$, 'A borra la suscripción de su dispositivo ("Salir")'
);
select throws_ok(
  $$ insert into public.pacientes (profesional_id, apellido, nombre) values ('b0000000-0000-4000-8000-00000000000b', 'X', 'Y') $$,
  '42501', null, 'A no crea pacientes para B'
);
select throws_ok(
  $$ insert into public.paciente_notas (profesional_id, paciente_id, texto)
     values ('b0000000-0000-4000-8000-00000000000b', 'c0000000-0000-4000-8000-0000000000b1', 'x') $$,
  '42501', null, 'A no escribe notas como B'
);
select throws_ok(
  $$ insert into public.paciente_notas (profesional_id, paciente_id, texto)
     values ('b0000000-0000-4000-8000-00000000000a', 'c0000000-0000-4000-8000-0000000000b1', 'x') $$,
  '23503', null, 'A no referencia un paciente de B (FK compuesta)'
);
select throws_ok(
  $$ insert into public.turnos (profesional_id, paciente_id, origen, inicio, fin, honorario)
     values ('b0000000-0000-4000-8000-00000000000a', 'c0000000-0000-4000-8000-0000000000a1', 'extra',
             '2027-03-01 10:00-03', '2027-03-01 11:00-03', 1) $$,
  '42501', null, 'A no inserta turnos directo (solo por funciones)'
);
select throws_ok($$ insert into public.admin_log (accion, entidad) values ('x', 'y') $$, '42501', null, 'A no escribe admin_log');
select throws_ok($$ select 1 from public.admin_log $$, '42501', null, 'A no lee admin_log');
reset role;

-- ---------- Límite del plan (B: Starter con límite 2 y 2 activos) ----------
set local role authenticated;
set local request.jwt.claims to '{"sub":"a0000000-0000-4000-8000-00000000000b","role":"authenticated","aal":"aal1"}';
select throws_ok(
  $$ insert into public.pacientes (profesional_id, apellido, nombre) values ('b0000000-0000-4000-8000-00000000000b', 'Nuevo', 'Activo') $$,
  'P0001', 'limite_plan', 'B en el límite no da de alta un paciente activo'
);
select results_eq(
  $$ with x as (delete from public.suscripciones_push where paciente_id is not null returning 1) select count(*) from x $$,
  $$ values (0::bigint) $$, 'B no borra la suscripción de su paciente (solo se va con el acceso)'
);
select results_eq(
  $$ with x as (delete from public.suscripciones_push returning id) select id from x $$,
  $$ values ('90000000-0000-4000-8000-0000000000b1'::uuid) $$, 'B borra solo la de su dispositivo'
);
select throws_ok(
  $$ select public.reactivar_paciente('c0000000-0000-4000-8000-0000000000b3') $$,
  'P0001', 'limite_plan', 'B en el límite no reactiva un paciente dado de baja'
);
select throws_ok(
  $$ update public.pacientes set activo = true where id = 'c0000000-0000-4000-8000-0000000000b3' $$,
  '42501', null, 'B no cambia activo directo: baja y reactivación solo por función (2b-2)'
);
select throws_ok(
  $$ update public.pacientes set honorario = 1 where id = 'c0000000-0000-4000-8000-0000000000b1' $$,
  '42501', null, 'B no cambia el honorario directo: solo con cambiar_honorario desde una fecha (2b-2)'
);
select lives_ok(
  $$ insert into public.pacientes (profesional_id, apellido, nombre, activo) values ('b0000000-0000-4000-8000-00000000000b', 'Nuevo', 'Inactivo', false) $$,
  'B en el límite puede cargar un paciente inactivo'
);
select lives_ok(
  $$ update public.pacientes set nombre = 'Uno bis' where id = 'c0000000-0000-4000-8000-0000000000b1' $$,
  'B en el límite puede editar un paciente activo'
);
select lives_ok(
  $$ select public.dar_de_baja_paciente('c0000000-0000-4000-8000-0000000000b2') $$,
  'B puede dar de baja'
);
select lives_ok(
  $$ select public.reactivar_paciente('c0000000-0000-4000-8000-0000000000b3') $$,
  'tras una baja, B reactiva otro paciente'
);
reset role;
set local role authenticated;
set local request.jwt.claims to '{"sub":"a0000000-0000-4000-8000-00000000000a","role":"authenticated","aal":"aal1"}';
select throws_ok(
  $$ select public.reactivar_paciente('c0000000-0000-4000-8000-0000000000b2') $$,
  '42501', 'sin_permiso', 'A no reactiva pacientes de B'
);
reset role;

-- ---------- Profesional suspendido ----------
set local role authenticated;
set local request.jwt.claims to '{"sub":"a0000000-0000-4000-8000-00000000000c","role":"authenticated","aal":"aal1"}';
select is(
  (select count(*) from public.profesionales) + (select count(*) from public.pacientes)
  + (select count(*) from public.turnos) + (select count(*) from public.feriados) + (select count(*) from public.alertas),
  0::bigint, 'suspendido ve 0 filas en profesionales, pacientes, turnos, feriados y alertas'
);
select results_eq(
  $$ with x as (update public.profesionales set honorario = 1 returning 1) select count(*) from x $$,
  $$ values (0::bigint) $$, 'suspendido no edita su perfil'
);
select results_eq(
  $$ with x as (delete from public.suscripciones_push returning 1) select count(*) from x $$,
  $$ values (0::bigint) $$, 'suspendido no borra suscripciones de avisos'
);
reset role;

-- ---------- Super Admin ----------
set local role authenticated;
set local request.jwt.claims to '{"sub":"a0000000-0000-4000-8000-00000000000d","role":"authenticated","aal":"aal1"}';
select is(interno.es_super_admin(), false, 'Super Admin con aal1 no es Super Admin');
select is((select count(*) from public.alertas), 0::bigint, 'Super Admin con aal1 no ve alertas de plataforma');
select is((select count(*) from public.feriados where fecha = '2099-07-09'), 0::bigint, 'Super Admin con aal1 no ve feriados');
reset role;
set local role authenticated;
set local request.jwt.claims to '{"sub":"a0000000-0000-4000-8000-00000000000d","role":"authenticated","aal":"aal2"}';
select is(interno.es_super_admin(), true, 'Super Admin con aal2 es Super Admin');
select results_eq($$ select id from public.alertas $$,
  $$ values ('f0000000-0000-4000-8000-000000000001'::uuid) $$, 'Super Admin con aal2 ve solo alertas de plataforma');
select is(
  (select count(*) from public.pacientes) + (select count(*) from public.turnos) + (select count(*) from public.paciente_notas),
  0::bigint, 'Super Admin con aal2 no ve pacientes, turnos ni notas (solo números agregados)'
);
reset role;
set local role authenticated;
set local request.jwt.claims to '{"sub":"a0000000-0000-4000-8000-00000000000a","role":"authenticated","aal":"aal2"}';
select is(interno.es_super_admin(), false, 'aal2 sin fila en super_admin no da el rol');
reset role;

-- Estado final visto como dueño: solo sobrevive la suscripción del paciente de B.
select results_eq($$ select id from public.suscripciones_push $$,
  $$ values ('90000000-0000-4000-8000-0000000000b2'::uuid) $$, 'los borrados por RLS no tocaron la suscripción del paciente');

select * from finish();
rollback;
