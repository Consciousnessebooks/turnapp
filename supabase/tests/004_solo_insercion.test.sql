-- Solo inserción de turnos_eventos y admin_log (ESPECIFICACION §6.3, §3.14) con la excepción de 16f9d5d:
-- interno.rechazar_modificacion(col) deja pasar únicamente el UPDATE que pone esa columna en null sin tocar otra
-- (el `on delete set null` de la FK al borrar un acceso o un usuario de Auth). Corre como el dueño (postgres).
begin;
create extension if not exists pgtap with schema extensions;

select plan(22);

-- ---------- Datos ----------
insert into auth.users (id, email, aud, role) values
  ('a4000000-0000-4000-8000-00000000000a', 'qa4.a@qa.test', 'authenticated', 'authenticated'),
  ('a4000000-0000-4000-8000-00000000000d', 'qa4.admin@qa.test', 'authenticated', 'authenticated'),
  ('a4000000-0000-4000-8000-00000000000e', 'qa4.admin2@qa.test', 'authenticated', 'authenticated');
insert into public.profesionales (id, user_id, nombre, apellido, email, activo) values
  ('b4000000-0000-4000-8000-00000000000a', 'a4000000-0000-4000-8000-00000000000a', 'QA', 'Ana', 'qa4.a@qa.test', true);
insert into public.pacientes (id, profesional_id, apellido, nombre) values
  ('c4000000-0000-4000-8000-0000000000a1', 'b4000000-0000-4000-8000-00000000000a', 'Alfa', 'Uno'),
  ('c4000000-0000-4000-8000-0000000000a2', 'b4000000-0000-4000-8000-00000000000a', 'Alfa', 'Dos');
insert into public.turnos (id, profesional_id, paciente_id, origen, inicio, fin, honorario) values
  ('e4000000-0000-4000-8000-0000000000a1', 'b4000000-0000-4000-8000-00000000000a', 'c4000000-0000-4000-8000-0000000000a1',
   'extra', '2027-02-01 10:00-03', '2027-02-01 10:50-03', 9000),
  ('e4000000-0000-4000-8000-0000000000a2', 'b4000000-0000-4000-8000-00000000000a', 'c4000000-0000-4000-8000-0000000000a2',
   'extra', '2027-02-01 11:00-03', '2027-02-01 11:50-03', 9000);
insert into public.paciente_accesos (id, paciente_id, profesional_id, token_hash, origen) values
  ('34000000-0000-4000-8000-0000000000a1', 'c4000000-0000-4000-8000-0000000000a1', 'b4000000-0000-4000-8000-00000000000a',
   extensions.digest('qa4-token-1', 'sha256'), 'link'),
  ('34000000-0000-4000-8000-0000000000a2', 'c4000000-0000-4000-8000-0000000000a1', 'b4000000-0000-4000-8000-00000000000a',
   extensions.digest('qa4-token-2', 'sha256'), 'dispositivo'),
  ('34000000-0000-4000-8000-0000000000a3', 'c4000000-0000-4000-8000-0000000000a2', 'b4000000-0000-4000-8000-00000000000a',
   extensions.digest('qa4-token-3', 'sha256'), 'link');
insert into public.turnos_eventos (turno_id, profesional_id, actor, acceso_id, evento, antes, despues) values
  ('e4000000-0000-4000-8000-0000000000a1', 'b4000000-0000-4000-8000-00000000000a', 'paciente',
   '34000000-0000-4000-8000-0000000000a1', 'qa4_cancelado', '{"estado":"confirmado"}', '{"estado":"cancelado_paciente"}'),
  ('e4000000-0000-4000-8000-0000000000a1', 'b4000000-0000-4000-8000-00000000000a', 'paciente',
   '34000000-0000-4000-8000-0000000000a2', 'qa4_visto', null, null),
  ('e4000000-0000-4000-8000-0000000000a1', 'b4000000-0000-4000-8000-00000000000a', 'profesional', null, 'qa4_creado', null, null),
  ('e4000000-0000-4000-8000-0000000000a2', 'b4000000-0000-4000-8000-00000000000a', 'paciente',
   '34000000-0000-4000-8000-0000000000a3', 'qa4_otro_paciente', null, null);
insert into public.admin_log (admin_user_id, accion, entidad, detalle) values
  ('a4000000-0000-4000-8000-00000000000d', 'qa4_suspender', 'profesional', '{"motivo":"qa"}'),
  ('a4000000-0000-4000-8000-00000000000e', 'qa4_activar', 'profesional', '{}');

create temporary table qa4_antes on commit drop as
  select id, pg_catalog.to_jsonb(e) - 'acceso_id' as fila from public.turnos_eventos e where evento like 'qa4\_%';
create temporary table qa4_log_antes on commit drop as
  select id, pg_catalog.to_jsonb(l) - 'admin_user_id' as fila from public.admin_log l where accion like 'qa4\_%';

-- ---------- turnos_eventos: on delete set null del acceso ----------
select lives_ok(
  $$ delete from public.paciente_accesos where id = '34000000-0000-4000-8000-0000000000a1' $$,
  'borrar un acceso con eventos funciona (el set null de la FK pasa la guarda)');
select is(
  (select acceso_id from public.turnos_eventos where evento = 'qa4_cancelado'), null,
  'el evento del acceso borrado queda con acceso_id en null');
select is(
  (select acceso_id from public.turnos_eventos where evento = 'qa4_visto'),
  '34000000-0000-4000-8000-0000000000a2'::uuid, 'el evento de otro acceso conserva su acceso_id');
select set_eq(
  $$ select id, pg_catalog.to_jsonb(e) - 'acceso_id' from public.turnos_eventos e where evento like 'qa4\_%' $$,
  $$ select id, fila from qa4_antes $$,
  'el resto de cada evento (turno, actor, evento, antes, después, creado) queda intacto');

-- ---------- turnos_eventos: cualquier otro UPDATE, incluso como dueño ----------
select throws_ok($$ update public.turnos_eventos set evento = 'cambiado' where evento = 'qa4_creado' $$,
  '42501', 'solo_insercion', 'turnos_eventos: el dueño no cambia el evento');
select throws_ok($$ update public.turnos_eventos set despues = '{}' where evento = 'qa4_cancelado' $$,
  '42501', 'solo_insercion', 'turnos_eventos: el dueño no reescribe "después"');
select throws_ok(
  $$ update public.turnos_eventos set acceso_id = null, evento = 'borrado' where evento = 'qa4_visto' $$,
  '42501', 'solo_insercion', 'turnos_eventos: poner acceso_id en null y cambiar otra columna se rechaza');
select throws_ok(
  $$ update public.turnos_eventos set acceso_id = '34000000-0000-4000-8000-0000000000a3' where evento = 'qa4_visto' $$,
  '42501', 'solo_insercion', 'turnos_eventos: cambiar acceso_id por otro acceso se rechaza');
select throws_ok(
  $$ update public.turnos_eventos set acceso_id = '34000000-0000-4000-8000-0000000000a2' where evento = 'qa4_creado' $$,
  '42501', 'solo_insercion', 'turnos_eventos: completar un acceso_id null se rechaza');
select throws_ok(
  $$ update public.turnos_eventos set acceso_id = null where evento = 'qa4_creado' $$,
  '42501', 'solo_insercion', 'turnos_eventos: un UPDATE sin cambios sobre acceso_id ya null se rechaza');
select throws_ok($$ truncate public.turnos_eventos $$, '42501', 'solo_insercion', 'turnos_eventos: el dueño no vacía la tabla');
set local role service_role;
select throws_ok($$ update public.turnos_eventos set evento = 'x' $$, '42501', null, 'turnos_eventos: service_role no modifica');
select throws_ok($$ delete from public.turnos_eventos $$, '42501', null, 'turnos_eventos: service_role no borra');
reset role;

-- La eliminación definitiva del paciente (§6.5) borra sus eventos en cascada aunque sus accesos se vayan a la vez.
select lives_ok(
  $$ delete from public.pacientes where id = 'c4000000-0000-4000-8000-0000000000a2' $$,
  'borrar un paciente con accesos y eventos funciona (cascada sin chocar con solo_insercion)');
select is((select count(*) from public.turnos_eventos where evento = 'qa4_otro_paciente'), 0::bigint,
  'los eventos del paciente eliminado se fueron con sus turnos');

-- ---------- admin_log: on delete set null del usuario de Auth ----------
select lives_ok(
  $$ delete from auth.users where id = 'a4000000-0000-4000-8000-00000000000d' $$,
  'borrar de auth.users a un usuario con registros de administración funciona');
select is((select admin_user_id from public.admin_log where accion = 'qa4_suspender'), null,
  'su registro queda con admin_user_id en null');
select set_eq(
  $$ select id, pg_catalog.to_jsonb(l) - 'admin_user_id' from public.admin_log l where accion like 'qa4\_%' $$,
  $$ select id, fila from qa4_log_antes $$,
  'el resto de cada registro de administración queda intacto');
select is((select admin_user_id from public.admin_log where accion = 'qa4_activar'),
  'a4000000-0000-4000-8000-00000000000e'::uuid, 'el registro de otro administrador conserva su usuario');
select throws_ok(
  $$ update public.admin_log set admin_user_id = null, accion = 'tapado' where accion = 'qa4_activar' $$,
  '42501', 'solo_insercion', 'admin_log: poner admin_user_id en null y cambiar otra columna se rechaza');
select throws_ok(
  $$ update public.admin_log set detalle = '{"motivo":"otro"}' where accion = 'qa4_suspender' $$,
  '42501', 'solo_insercion', 'admin_log: el dueño no reescribe el detalle');
select throws_ok($$ truncate public.admin_log $$, '42501', 'solo_insercion', 'admin_log: el dueño no vacía la tabla');

select * from finish();
rollback;
