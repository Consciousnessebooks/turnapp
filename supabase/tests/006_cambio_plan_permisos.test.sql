-- Permisos del cambio de plan, resolver conflicto y borrar bloqueo (Fase 2b-2b; ESPECIFICACION §3.7, §6.3, §6.8).
-- anon no ejecuta ninguna; A no opera sobre pacientes, series, conflictos ni bloqueos de B (42501); un suspendido
-- tampoco; la propuesta cuenta en 'lectura' y la aplicación en 'agenda'. Datos propios (no usa seed.sql); las RPC usan
-- now(), así que las fechas son relativas a hoy.
begin;
create extension if not exists pgtap with schema extensions;

select plan(17);

insert into auth.users (id, email, aud, role) values
  ('a9000000-0000-4000-8000-00000000000a', 'plan.a@qa.test', 'authenticated', 'authenticated'),
  ('a9000000-0000-4000-8000-00000000000b', 'plan.b@qa.test', 'authenticated', 'authenticated'),
  ('a9000000-0000-4000-8000-00000000000c', 'plan.s@qa.test', 'authenticated', 'authenticated');
insert into public.profesionales (id, user_id, nombre, apellido, email, activo, honorario, duracion_min) values
  ('b9000000-0000-4000-8000-00000000000a', 'a9000000-0000-4000-8000-00000000000a', 'Plan', 'A', 'plan.a@qa.test', true, 9000, 50),
  ('b9000000-0000-4000-8000-00000000000b', 'a9000000-0000-4000-8000-00000000000b', 'Plan', 'B', 'plan.b@qa.test', true, 9000, 50),
  ('b9000000-0000-4000-8000-00000000000c', 'a9000000-0000-4000-8000-00000000000c', 'Plan', 'S', 'plan.s@qa.test', false, 9000, 50);

-- Próximo martes dentro de 7 a 13 días (hora de Buenos Aires).
create temporary table qa_f as
select d + ((2 - extract(isodow from d)::integer + 7) % 7) as martes
from (select (pg_catalog.now() at time zone 'America/Argentina/Buenos_Aires')::date + 7 as d) x;
grant select on qa_f to authenticated, anon;

-- B: un paciente semanal, un conflicto abierto y un bloqueo futuro (como dueño, con el reloj real).
create temporary table qa_b as
select (interno.alta_paciente('b9000000-0000-4000-8000-00000000000b', '{"apellido":"Beta","nombre":"Uno"}',
          '[{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":2,"hora_local":"10:00"}]',
          (select martes from qa_f), null, pg_catalog.now()) ->> 'paciente_id')::uuid as paciente;
insert into public.conflictos_agenda (id, profesional_id, paciente_id, recurrencia_id, fecha_ocurrencia, motivo)
select 'ca000000-0000-4000-8000-0000000000b1', r.profesional_id, r.paciente_id, r.id, (select martes from qa_f) + 7000,
       'choque_horario'
from public.recurrencias r where r.paciente_id = (select paciente from qa_b);
insert into public.bloqueos (id, profesional_id, tipo, inicio, fin)
values ('bb000000-0000-4000-8000-0000000000b1', 'b9000000-0000-4000-8000-00000000000b', 'dia',
        pg_catalog.now() + interval '300 days', pg_catalog.now() + interval '301 days');
create temporary table qa_b_serie as
select r.id from public.recurrencias r where r.paciente_id = (select paciente from qa_b);
grant select on qa_b, qa_b_serie to authenticated, anon;
create temporary table qa_b_antes as
select (select pg_catalog.count(*) from public.turnos where profesional_id = 'b9000000-0000-4000-8000-00000000000b'
          and estado = 'confirmado') as turnos;

-- ---------- anon ----------
set local role anon;
select throws_ok($$ select public.proponer_cambio_plan('ca000000-0000-4000-8000-0000000000b1', '[]') $$, '42501', null, 'anon no pide propuestas');
select throws_ok($$ select public.aplicar_cambio_plan('ca000000-0000-4000-8000-0000000000b1', '[]') $$, '42501', null, 'anon no cambia planes');
select throws_ok($$ select public.resolver_conflicto('ca000000-0000-4000-8000-0000000000b1', 'descartar') $$, '42501', null, 'anon no resuelve conflictos');
select throws_ok($$ select public.borrar_bloqueo('bb000000-0000-4000-8000-0000000000b1') $$, '42501', null, 'anon no borra bloqueos');
reset role;

-- ---------- A sobre B ----------
set local role authenticated;
set local request.jwt.claims to '{"sub":"a9000000-0000-4000-8000-00000000000a","role":"authenticated","aal":"aal1"}';
select throws_ok($$ select public.proponer_cambio_plan((select paciente from qa_b), '[]') $$, '42501', 'sin_permiso', 'A no ve la propuesta de un paciente de B');
select throws_ok($$ select public.aplicar_cambio_plan((select paciente from qa_b), '[]') $$, '42501', 'sin_permiso', 'A no cambia el plan de un paciente de B');
select throws_ok($$ select public.resolver_conflicto('ca000000-0000-4000-8000-0000000000b1', 'descartar') $$, '42501', 'sin_permiso', 'A no resuelve conflictos de B');
select throws_ok($$ select public.borrar_bloqueo('bb000000-0000-4000-8000-0000000000b1') $$, '42501', 'sin_permiso', 'A no borra bloqueos de B');

-- A sobre lo suyo: alta semanal, propuesta y aplicación de "cada 2 semanas".
create temporary table qa_a as
select (public.alta_paciente('{"apellido":"Alfa","nombre":"Uno"}',
          '[{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":2,"hora_local":"10:00"}]',
          (select martes from qa_f)) ->> 'paciente_id')::uuid as paciente;
select throws_ok(
  $$ select public.aplicar_cambio_plan((select paciente from qa_a), '[]', null,
       (select id from qa_b_serie)) $$,
  '42501', 'sin_permiso', 'A no usa una serie de B como p_recurrencia_id'
);
select is(
  public.proponer_cambio_plan((select paciente from qa_a),
    '[{"tipo":"cada_n_semanas","intervalo_semanas":2,"dia_semana":2,"hora_local":"10:00"}]') ->> 'sentido',
  'baja', 'A pide la propuesta de 4 a 2 por mes para su paciente'
);
select ok(
  (public.aplicar_cambio_plan((select paciente from qa_a),
    '[{"tipo":"cada_n_semanas","intervalo_semanas":2,"dia_semana":2,"hora_local":"10:00"}]',
    (select martes from qa_f) + 7) ->> 'turnos_cancelados')::integer > 0,
  'A aplica el cambio desde la semana siguiente'
);
reset role;
select is(
  (select pg_catalog.string_agg(grupo || '=' || llamadas, ' ' order by grupo) from interno.cuotas_llamadas
   where profesional_id = 'b9000000-0000-4000-8000-00000000000a'),
  'agenda=2 lectura=1', 'la propuesta cuenta en lectura; el alta y la aplicación en agenda; los rechazos no suman'
);

-- ---------- Suspendido ----------
set local role authenticated;
set local request.jwt.claims to '{"sub":"a9000000-0000-4000-8000-00000000000c","role":"authenticated","aal":"aal1"}';
select throws_ok($$ select public.proponer_cambio_plan((select paciente from qa_b), '[]') $$, '42501', 'sin_permiso', 'un suspendido no pide propuestas');
select throws_ok($$ select public.aplicar_cambio_plan((select paciente from qa_b), '[]') $$, '42501', 'sin_permiso', 'un suspendido no cambia planes');
select throws_ok($$ select public.resolver_conflicto('ca000000-0000-4000-8000-0000000000b1', 'descartar') $$, '42501', 'sin_permiso', 'un suspendido no resuelve conflictos');
select throws_ok($$ select public.borrar_bloqueo('bb000000-0000-4000-8000-0000000000b1') $$, '42501', 'sin_permiso', 'un suspendido no borra bloqueos');
reset role;

select is(
  (select pg_catalog.count(*) from public.turnos where profesional_id = 'b9000000-0000-4000-8000-00000000000b'
     and estado = 'confirmado')::text
    || ' ' || (select (resuelto is null)::text from public.conflictos_agenda where id = 'ca000000-0000-4000-8000-0000000000b1')
    || ' ' || (select pg_catalog.count(*) from public.bloqueos where id = 'bb000000-0000-4000-8000-0000000000b1')
    || ' ' || (select pg_catalog.count(*) from public.notificaciones where profesional_id = 'b9000000-0000-4000-8000-00000000000b'),
  (select turnos from qa_b_antes)::text || ' true 1 0',
  'B queda intacto: turnos, conflicto abierto, bloqueo y sin avisos'
);

select * from finish();
rollback;
