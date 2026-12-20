-- Permisos del cambio de plan, resolver conflicto y borrar bloqueo (Fase 2b-2b; ESPECIFICACION §3.7, §6.3, §6.8).
-- anon no ejecuta ninguna; A no opera sobre pacientes, series, conflictos ni bloqueos de B (42501); un suspendido
-- tampoco, ni sobre sus propios datos; la propuesta cuenta en 'lectura' y la aplicación en 'agenda'. Datos propios (no usa seed.sql); las RPC usan
-- now(), así que las fechas son relativas a hoy.
begin;
create extension if not exists pgtap with schema extensions;
-- Sin feriados (Fase 2b-3): las fechas son relativas a hoy y un feriado cargado no puede cambiar los conteos. Se borran
-- dentro de la transacción del test, que no se confirma.
delete from public.feriados;

select plan(23);

insert into auth.users (id, email, aud, role) values
  ('a9000000-0000-4000-8000-00000000000a', 'plan.a@qa.test', 'authenticated', 'authenticated'),
  ('a9000000-0000-4000-8000-00000000000b', 'plan.b@qa.test', 'authenticated', 'authenticated'),
  ('a9000000-0000-4000-8000-00000000000c', 'plan.s@qa.test', 'authenticated', 'authenticated');
insert into public.profesionales (id, user_id, nombre, apellido, email, activo, honorario, duracion_min) values
  ('b9000000-0000-4000-8000-00000000000a', 'a9000000-0000-4000-8000-00000000000a', 'Plan', 'A', 'plan.a@qa.test', true, 9000, 50),
  ('b9000000-0000-4000-8000-00000000000b', 'a9000000-0000-4000-8000-00000000000b', 'Plan', 'B', 'plan.b@qa.test', true, 9000, 50),
  ('b9000000-0000-4000-8000-00000000000c', 'a9000000-0000-4000-8000-00000000000c', 'Plan', 'S', 'plan.s@qa.test', true, 9000, 50);

-- Próximo martes dentro de 7 a 13 días (hora de Buenos Aires).
create temporary table qa_f as
select d + ((2 - extract(isodow from d)::integer + 7) % 7) as martes,
       interno.horizonte_agenda('America/Argentina/Buenos_Aires', pg_catalog.now()) as horizonte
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
-- S (activo mientras se arma): un paciente semanal, un conflicto abierto y un bloqueo futuro; después se suspende.
create temporary table qa_s as
select (interno.alta_paciente('b9000000-0000-4000-8000-00000000000c', '{"apellido":"Susp","nombre":"Uno"}',
          '[{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":2,"hora_local":"10:00"}]',
          (select martes from qa_f), null, pg_catalog.now()) ->> 'paciente_id')::uuid as paciente;
insert into public.conflictos_agenda (id, profesional_id, paciente_id, recurrencia_id, fecha_ocurrencia, motivo)
select 'ca000000-0000-4000-8000-0000000000c1', r.profesional_id, r.paciente_id, r.id, (select martes from qa_f) + 7000,
       'choque_horario'
from public.recurrencias r where r.paciente_id = (select paciente from qa_s);
insert into public.bloqueos (id, profesional_id, tipo, inicio, fin)
values ('bb000000-0000-4000-8000-0000000000c1', 'b9000000-0000-4000-8000-00000000000c', 'dia',
        pg_catalog.now() + interval '300 days', pg_catalog.now() + interval '301 days');
update public.profesionales set activo = false where id = 'b9000000-0000-4000-8000-00000000000c';
create temporary table qa_s_antes as
select (select pg_catalog.string_agg(t.id || t.estado, ',' order by t.id) from public.turnos t
        where t.profesional_id = 'b9000000-0000-4000-8000-00000000000c') as turnos,
       (select pg_catalog.count(*) from public.turnos_eventos e
        where e.profesional_id = 'b9000000-0000-4000-8000-00000000000c') as eventos,
       (select pg_catalog.count(*) from public.notificaciones n
        where n.profesional_id = 'b9000000-0000-4000-8000-00000000000c') as avisos;
grant select on qa_s to authenticated, anon;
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
select is(
  public.aplicar_cambio_plan((select paciente from qa_a),
    '[{"tipo":"cada_n_semanas","intervalo_semanas":2,"dia_semana":2,"hora_local":"10:00"}]',
    (select martes from qa_f) + 7) - 'series_nuevas',
  (select pg_catalog.jsonb_build_object(
     'desde', martes + 7, 'turnos_cancelados', (horizonte - (martes + 7)) / 7 + 1, 'series_cerradas', 1,
     'conflictos_resueltos', 0, 'turnos_nuevos', (horizonte - (martes + 7)) / 14 + 1, 'conflictos', 0,
     'cobertura', 'sin_avisos')
   from qa_f),
  'A aplica el cambio desde la semana siguiente: cancela cada martes hasta el horizonte y deja uno cada dos'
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
-- Sobre sus propios datos: el rechazo es por estar suspendido, no por ser ajenos.
select throws_ok($$ select public.proponer_cambio_plan((select paciente from qa_s), '[]') $$, '42501', 'sin_permiso', 'un suspendido no pide propuestas');
select throws_ok($$ select public.aplicar_cambio_plan((select paciente from qa_s), '[]') $$, '42501', 'sin_permiso', 'un suspendido no cambia planes');
select throws_ok($$ select public.resolver_conflicto('ca000000-0000-4000-8000-0000000000c1', 'descartar') $$, '42501', 'sin_permiso', 'un suspendido no resuelve conflictos');
select throws_ok($$ select public.borrar_bloqueo('bb000000-0000-4000-8000-0000000000c1') $$, '42501', 'sin_permiso', 'un suspendido no borra bloqueos');
reset role;
select is(
  (select pg_catalog.string_agg(t.id || t.estado, ',' order by t.id) from public.turnos t
   where t.profesional_id = 'b9000000-0000-4000-8000-00000000000c')
    || ' ' || (select pg_catalog.count(*) from public.recurrencias
               where paciente_id = (select paciente from qa_s) and vigente_hasta is null)
    || ' ' || (select (resuelto is null)::text from public.conflictos_agenda where id = 'ca000000-0000-4000-8000-0000000000c1')
    || ' ' || (select pg_catalog.count(*) from public.bloqueos where id = 'bb000000-0000-4000-8000-0000000000c1')
    || ' ' || (select pg_catalog.count(*) from public.turnos_eventos where profesional_id = 'b9000000-0000-4000-8000-00000000000c')
    || ' ' || (select pg_catalog.count(*) from public.notificaciones where profesional_id = 'b9000000-0000-4000-8000-00000000000c')
    || ' ' || (select pg_catalog.count(*) from interno.cuotas_llamadas where profesional_id = 'b9000000-0000-4000-8000-00000000000c'),
  (select turnos || ' 1 true 1 ' || eventos || ' ' || avisos || ' 0' from qa_s_antes),
  'los intentos del suspendido no tocan sus turnos, su serie, su conflicto ni su bloqueo, y no cuentan cuota'
);

-- ---------- Límite de llamadas en las RPC nuevas: propuesta en lectura (1200), el resto en agenda (600) ----------
update interno.cuotas_llamadas set llamadas = 600
where profesional_id = 'b9000000-0000-4000-8000-00000000000a' and grupo = 'agenda';
update interno.cuotas_llamadas set llamadas = 1200
where profesional_id = 'b9000000-0000-4000-8000-00000000000a' and grupo = 'lectura';
set local role authenticated;
set local request.jwt.claims to '{"sub":"a9000000-0000-4000-8000-00000000000a","role":"authenticated","aal":"aal1"}';
select throws_ok($$ select public.proponer_cambio_plan((select paciente from qa_a), '[]') $$,
  'P0001', 'limite_llamadas', 'la propuesta 1201 de la hora se rechaza');
select throws_ok($$ select public.aplicar_cambio_plan((select paciente from qa_a), '[]') $$,
  'P0001', 'limite_llamadas', 'aplicar_cambio_plan: la llamada 601 de la hora se rechaza');
select throws_ok($$ select public.resolver_conflicto('ca000000-0000-4000-8000-0000000000ff', 'descartar') $$,
  'P0001', 'limite_llamadas', 'resolver_conflicto: la llamada 601 de la hora se rechaza');
select throws_ok($$ select public.borrar_bloqueo('bb000000-0000-4000-8000-0000000000ff') $$,
  'P0001', 'limite_llamadas', 'borrar_bloqueo: la llamada 601 de la hora se rechaza');
reset role;
select is(
  (select pg_catalog.string_agg(grupo || '=' || llamadas, ' ' order by grupo) from interno.cuotas_llamadas
   where profesional_id = 'b9000000-0000-4000-8000-00000000000a'),
  'agenda=600 lectura=1200', 'los rechazos por límite no mueven la cuenta'
);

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
