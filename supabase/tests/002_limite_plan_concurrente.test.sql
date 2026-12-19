-- Límite del plan con dos altas concurrentes (ESPECIFICACION §2.3, §6.3, §8).
-- interno.controlar_limite_pacientes() bloquea la fila del profesional con FOR UPDATE antes de contar.
-- Este test abre dos sesiones reales con dblink: la primera da de alta y retiene el bloqueo; la segunda
-- queda esperando (se comprueba en pg_locks) y, al confirmarse la primera, cuenta de nuevo y falla con
-- limite_plan. Control: si la primera se revierte, la segunda entra.
--
-- pgTAP corre en una transacción que no se confirma, así que las otras sesiones no verían datos creados
-- acá. Los datos se crean y se borran por una tercera conexión dblink (qa_datos, autocommit) con ids
-- fijos; el paso inicial borra restos de una corrida interrumpida y el final deja la base como estaba.
--
-- dblink exige que un rol no superusuario se autentique con contraseña: se usa la contraseña por defecto
-- del stack local de Supabase (no es un secreto; no existe en producción) contra la IP del servidor,
-- porque la conexión por loopback es "trust" y dblink la rechaza.
begin;
create extension if not exists pgtap with schema extensions;
create extension if not exists dblink with schema extensions;

select plan(16);

create temporary table qa_conexion as
select pg_catalog.format(
  'host=%s port=%s dbname=%s user=postgres password=postgres',
  pg_catalog.host(pg_catalog.inet_server_addr()), pg_catalog.current_setting('port'), pg_catalog.current_database()
) as dsn;

select isnt((select dsn from qa_conexion), null, 'la sesión de test llega por TCP (dblink necesita la IP del servidor)');

select extensions.dblink_connect('qa_datos', (select dsn from qa_conexion));
select extensions.dblink_connect('qa_1', (select dsn from qa_conexion));
select extensions.dblink_connect('qa_2', (select dsn from qa_conexion));

-- ---------- Datos confirmados: profesional Starter con límite 2 y 1 paciente activo ----------
select lives_ok($q$
  select extensions.dblink_exec('qa_datos', $d$
    delete from public.profesionales where id = 'b9000000-0000-4000-8000-000000000001';
    delete from auth.users where id = 'a9000000-0000-4000-8000-000000000001';
    insert into auth.users (id, email, aud, role)
      values ('a9000000-0000-4000-8000-000000000001', 'qa.concurrente@qa.test', 'authenticated', 'authenticated');
    insert into public.profesionales (id, user_id, nombre, apellido, email, plan, limite, activo, honorario)
      values ('b9000000-0000-4000-8000-000000000001', 'a9000000-0000-4000-8000-000000000001',
              'QA', 'Concurrente', 'qa.concurrente@qa.test', 'starter', 2, true, 8000);
    insert into public.pacientes (id, profesional_id, apellido, nombre, activo)
      values ('c9000000-0000-4000-8000-000000000001', 'b9000000-0000-4000-8000-000000000001', 'Previo', 'Uno', true);
  $d$)
$q$, 'datos del test confirmados en una conexión aparte');

-- Las dos sesiones actúan como el profesional (rol authenticated con su JWT), igual que desde la app.
select extensions.dblink_exec(c, $s$
  set role authenticated;
  set request.jwt.claims to '{"sub":"a9000000-0000-4000-8000-000000000001","role":"authenticated","aal":"aal1"}';
$s$) from (values ('qa_1'), ('qa_2')) as v(c);

create temporary table qa_pid as
select p from extensions.dblink('qa_2', 'select pg_catalog.pg_backend_pid()') as t(p integer);

-- Espera activa acotada (10 s) hasta que la sesión 2 tenga un bloqueo pedido y no concedido.
create function pg_temp.espera_bloqueo(p_pid integer) returns boolean
language plpgsql as $f$
begin
  for i in 1..200 loop
    if exists (select 1 from pg_catalog.pg_locks l where l.pid = p_pid and not l.granted) then
      return true;
    end if;
    perform pg_catalog.pg_sleep(0.05);
  end loop;
  return false;
end
$f$;

-- ---------- Caso 1: la primera confirma, la segunda choca con el límite ----------
select is(
  extensions.dblink_exec('qa_1', $s$
    begin;
    insert into public.pacientes (profesional_id, apellido, nombre)
      values ('b9000000-0000-4000-8000-000000000001', 'Concurrente', 'Uno');
  $s$),
  'INSERT 0 1', 'sesión 1: alta del segundo paciente (queda dentro del límite) con la transacción abierta'
);
select is(
  extensions.dblink_send_query('qa_2', $s$
    insert into public.pacientes (profesional_id, apellido, nombre)
      values ('b9000000-0000-4000-8000-000000000001', 'Concurrente', 'Dos')
  $s$),
  1, 'sesión 2: alta concurrente enviada'
);
select ok(pg_temp.espera_bloqueo((select p from qa_pid)), 'sesión 2 espera el bloqueo de la fila del profesional');
select is(extensions.dblink_is_busy('qa_2'), 1, 'sesión 2 sigue ocupada mientras la 1 no termina');
select is(extensions.dblink_exec('qa_1', 'commit'), 'COMMIT', 'sesión 1 confirma');
select throws_ok(
  $$ select * from extensions.dblink_get_result('qa_2') as t(r text) $$,
  'P0001', 'limite_plan', 'sesión 2 termina con limite_plan al recontar después del bloqueo'
);
select is(
  (select n from extensions.dblink('qa_datos', $s$
     select pg_catalog.count(*) from public.pacientes
     where profesional_id = 'b9000000-0000-4000-8000-000000000001' and activo $s$) as t(n bigint)),
  2::bigint, 'quedan 2 activos: nunca por encima del límite'
);
select is(
  (select n from extensions.dblink('qa_datos', $s$
     select pg_catalog.count(*) from public.pacientes
     where profesional_id = 'b9000000-0000-4000-8000-000000000001' and nombre = 'Dos' $s$) as t(n bigint)),
  0::bigint, 'el alta rechazada no quedó guardada'
);

-- ---------- Caso 2 (control): la primera se revierte, la segunda entra ----------
-- Vacía el resultado pendiente de la sesión 2 antes de reusarla.
select count(*) from extensions.dblink_get_result('qa_2', false) as t(r text);
select extensions.dblink_exec('qa_datos', $s$
  update public.pacientes set activo = false where id = 'c9000000-0000-4000-8000-000000000001'
$s$);
select is(
  extensions.dblink_exec('qa_1', $s$
    begin;
    insert into public.pacientes (profesional_id, apellido, nombre)
      values ('b9000000-0000-4000-8000-000000000001', 'Concurrente', 'Tres');
  $s$),
  'INSERT 0 1', 'sesión 1: alta que ocupa el último lugar, sin confirmar'
);
select is(
  extensions.dblink_send_query('qa_2', $s$
    insert into public.pacientes (profesional_id, apellido, nombre)
      values ('b9000000-0000-4000-8000-000000000001', 'Concurrente', 'Cuatro')
  $s$),
  1, 'sesión 2: alta concurrente por el mismo lugar'
);
select ok(pg_temp.espera_bloqueo((select p from qa_pid)), 'sesión 2 vuelve a esperar el bloqueo');
select is(extensions.dblink_exec('qa_1', 'rollback'), 'ROLLBACK', 'sesión 1 se revierte');
select results_eq(
  $$ select * from extensions.dblink_get_result('qa_2') as t(r text) $$,
  $$ values ('INSERT 0 1'::text) $$, 'sesión 2 entra al liberarse el lugar'
);
select results_eq(
  $$ select * from extensions.dblink('qa_datos', $s$
       select apellido || ' ' || nombre from public.pacientes
       where profesional_id = 'b9000000-0000-4000-8000-000000000001' and activo order by 1 $s$) as t(n text) $$,
  $$ values ('Concurrente Cuatro'::text), ('Concurrente Uno'::text) $$,
  'activos finales: la alta confirmada del caso 1 y la de la sesión 2; la revertida no está'
);

-- ---------- Limpieza confirmada ----------
select count(*) from extensions.dblink_get_result('qa_2', false) as t(r text);
select extensions.dblink_exec('qa_datos', $d$
  delete from public.profesionales where id = 'b9000000-0000-4000-8000-000000000001';
  delete from auth.users where id = 'a9000000-0000-4000-8000-000000000001';
$d$);
select extensions.dblink_disconnect(c) from (values ('qa_1'), ('qa_2'), ('qa_datos')) as v(c);

select * from finish();
rollback;
