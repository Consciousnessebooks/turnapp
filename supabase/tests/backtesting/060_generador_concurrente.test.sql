-- Generador de agenda con dos sesiones concurrentes (ESPECIFICACION §3.6, N-21): interno.bloquear_profesional serializa
-- por consultorio con un lock advisory de transacción. Dos sesiones reales por dblink, como en 002:
--   A) generador contra generador sobre el mismo profesional (reloj simulado);
--   B) la RPC public.generar_turnos (como el profesional) contra el procedimiento del job.
-- La segunda sesión tiene que quedar esperando el lock (pg_locks) y, cuando la primera confirma, no crear nada: cero
-- duplicados por (recurrencia_id, fecha_ocurrencia), cero solapamientos y ningún 23P01 ni 23505 sin registrar.
--
-- pgTAP corre en una transacción que no se confirma, así que las otras sesiones no verían datos creados acá. Los datos
-- se crean y se borran por una tercera conexión dblink (qa_datos, autocommit) con ids fijos (prefijo b6000000); el
-- paso inicial borra restos de una corrida interrumpida y el final deja la base como estaba.
-- dblink usa la contraseña por defecto del stack local de Supabase (no es un secreto; no existe en producción).
begin;
create extension if not exists pgtap with schema extensions;
create extension if not exists dblink with schema extensions;

select plan(22);

create temporary table qa_conexion as
select pg_catalog.format(
  'host=%s port=%s dbname=%s user=postgres password=postgres',
  pg_catalog.host(pg_catalog.inet_server_addr()), pg_catalog.current_setting('port'), pg_catalog.current_database()
) as dsn;

select isnt((select dsn from qa_conexion), null, 'la sesión de test llega por TCP (dblink necesita la IP del servidor)');

select extensions.dblink_connect(c, (select dsn from qa_conexion))
from (values ('qa_datos'), ('qa_1'), ('qa_2'), ('qa_rpc')) as v(c);

-- A: profesional ...01 con dos pacientes que compiten por el martes 10:00 (gana la serie más antigua).
-- B: profesional ...02 con usuario, dos pacientes que compiten por el martes 10:00 desde el 01/12/2026 (fechas reales,
--    porque la RPC usa now()).
select lives_ok($q$
  select extensions.dblink_exec('qa_datos', $d$
    delete from public.alertas where profesional_id is null and detalle like 'Consultorio b6000000-%';
    delete from public.profesionales where id::text like 'b6000000-%';
    delete from auth.users where id = 'a6000000-0000-4000-8000-000000000002';
    insert into auth.users (id, email, aud, role)
      values ('a6000000-0000-4000-8000-000000000002', 'gen.concurrente@qa.test', 'authenticated', 'authenticated');
    insert into public.profesionales (id, user_id, nombre, apellido, email, activo, honorario, duracion_min, zona_horaria)
    values
      ('b6000000-0000-4000-8000-000000000001', null, 'Gen', 'Concurrente', 'gen.concurrente.a@qa.test', true, 9000, 50,
       'America/Argentina/Buenos_Aires'),
      ('b6000000-0000-4000-8000-000000000002', 'a6000000-0000-4000-8000-000000000002', 'Gen', 'Concurrente',
       'gen.concurrente@qa.test', true, 9000, 50, 'America/Argentina/Buenos_Aires');
    insert into public.pacientes (id, profesional_id, apellido, nombre) values
      ('c6000000-0000-4000-8000-000000000001', 'b6000000-0000-4000-8000-000000000001', 'Conc', 'Uno'),
      ('c6000000-0000-4000-8000-000000000002', 'b6000000-0000-4000-8000-000000000001', 'Conc', 'Dos'),
      ('c6000000-0000-4000-8000-000000000003', 'b6000000-0000-4000-8000-000000000002', 'Conc', 'Tres'),
      ('c6000000-0000-4000-8000-000000000004', 'b6000000-0000-4000-8000-000000000002', 'Conc', 'Cuatro');
    insert into public.recurrencias (id, profesional_id, paciente_id, tipo, dia_semana, hora_local, ancla,
                                     intervalo_semanas, vigente_desde, creada) values
      ('d6000000-0000-4000-8000-000000000001', 'b6000000-0000-4000-8000-000000000001',
       'c6000000-0000-4000-8000-000000000001', 'cada_n_semanas', 2, '10:00', '2027-01-05', 1, '2027-01-05', '2026-11-01'),
      ('d6000000-0000-4000-8000-000000000002', 'b6000000-0000-4000-8000-000000000001',
       'c6000000-0000-4000-8000-000000000002', 'cada_n_semanas', 2, '10:00', '2027-01-05', 1, '2027-01-05', '2026-11-02'),
      ('d6000000-0000-4000-8000-000000000003', 'b6000000-0000-4000-8000-000000000002',
       'c6000000-0000-4000-8000-000000000003', 'cada_n_semanas', 2, '10:00', '2026-12-01', 1, '2026-12-01', '2026-11-01'),
      ('d6000000-0000-4000-8000-000000000004', 'b6000000-0000-4000-8000-000000000002',
       'c6000000-0000-4000-8000-000000000004', 'cada_n_semanas', 2, '10:00', '2026-12-01', 1, '2026-12-01', '2026-11-02');
  $d$)
$q$, 'datos del test confirmados en una conexión aparte');

-- qa_rpc actúa como el profesional B (rol authenticated con su JWT), igual que desde la app.
select extensions.dblink_exec('qa_rpc', $s$
  set role authenticated;
  set request.jwt.claims to '{"sub":"a6000000-0000-4000-8000-000000000002","role":"authenticated","aal":"aal1"}';
$s$);

create temporary table qa_pid as
select p from extensions.dblink('qa_2', 'select pg_catalog.pg_backend_pid()') as t(p integer);

-- Espera activa acotada (10 s) hasta que la sesión 2 tenga un lock advisory pedido y no concedido.
create function pg_temp.espera_lock_advisory(p_pid integer) returns boolean
language plpgsql as $f$
begin
  for i in 1..200 loop
    if exists (select 1 from pg_catalog.pg_locks l
               where l.pid = p_pid and l.locktype = 'advisory' and not l.granted) then
      return true;
    end if;
    perform pg_catalog.pg_sleep(0.05);
  end loop;
  return false;
end
$f$;

-- Conteos confirmados de un profesional, vistos desde qa_datos: turnos, duplicados, solapamientos activos, conflictos
-- abiertos, alertas de conflicto y alertas de plataforma (fallas del job).
create function pg_temp.estado(p_profesional uuid)
returns table (turnos bigint, duplicados bigint, solapes bigint, conflictos bigint, alertas bigint, fallas bigint)
language sql as $f$
  select * from extensions.dblink('qa_datos', pg_catalog.format($s$
    select
      (select pg_catalog.count(*) from public.turnos where profesional_id = %1$L),
      (select pg_catalog.count(*) from (select 1 from public.turnos where profesional_id = %1$L
         group by recurrencia_id, fecha_ocurrencia having pg_catalog.count(*) > 1) d),
      (select pg_catalog.count(*) from public.turnos a join public.turnos b
         on a.profesional_id = b.profesional_id and a.id < b.id and a.inicio < b.fin and b.inicio < a.fin
       where a.profesional_id = %1$L and a.estado in ('confirmado', 'realizado', 'ausente')
         and b.estado in ('confirmado', 'realizado', 'ausente')),
      (select pg_catalog.count(*) from public.conflictos_agenda where profesional_id = %1$L and resuelto is null),
      (select pg_catalog.count(*) from public.alertas where profesional_id = %1$L and tipo = 'conflicto'),
      (select pg_catalog.count(*) from public.alertas where profesional_id is null and detalle like %2$L)
  $s$, p_profesional, 'Consultorio ' || p_profesional || '%'))
  as t(turnos bigint, duplicados bigint, solapes bigint, conflictos bigint, alertas bigint, fallas bigint)
$f$;

-- ---------- A: generador contra generador ----------
select is(extensions.dblink_exec('qa_1', 'begin'), 'BEGIN', 'A, sesión 1: abre la transacción');
select results_eq(
  $$ select * from extensions.dblink('qa_1', $s$
       select creados, conflictos from interno.generar_turnos_profesional(
         'b6000000-0000-4000-8000-000000000001', null, '2027-01-01 03:15-03') $s$) as t(creados integer, conflictos integer) $$,
  $$ values (10, 10) $$,
  'A, sesión 1: genera 10 martes y 10 conflictos, sin confirmar'
);
select is(
  extensions.dblink_send_query('qa_2', $s$
    select creados, conflictos from interno.generar_turnos_profesional(
      'b6000000-0000-4000-8000-000000000001', null, '2027-01-01 03:15-03')
  $s$),
  1, 'A, sesión 2: el mismo generador enviado en paralelo'
);
select ok(pg_temp.espera_lock_advisory((select p from qa_pid)), 'A, sesión 2 espera el lock advisory del profesional');
select is(extensions.dblink_is_busy('qa_2'), 1, 'A, sesión 2 sigue ocupada mientras la 1 no termina');
select is(extensions.dblink_exec('qa_1', 'commit'), 'COMMIT', 'A, sesión 1 confirma');
select results_eq(
  $$ select * from extensions.dblink_get_result('qa_2') as t(creados integer, conflictos integer) $$,
  $$ values (0, 0) $$,
  'A, sesión 2 termina sin error y no crea nada: ve lo confirmado por la 1'
);
select count(*) from extensions.dblink_get_result('qa_2', false) as t(r text);
select results_eq(
  $$ select * from pg_temp.estado('b6000000-0000-4000-8000-000000000001') $$,
  $$ values (10::bigint, 0::bigint, 0::bigint, 10::bigint, 10::bigint, 0::bigint) $$,
  'A: 10 turnos, cero duplicados, cero solapamientos, 10 conflictos y 10 alertas (no 20)'
);
select results_eq(
  $$ select * from extensions.dblink('qa_datos', $s$
       select recurrencia_id, pg_catalog.count(*) from public.turnos
       where profesional_id = 'b6000000-0000-4000-8000-000000000001' group by 1 $s$) as t(r uuid, n bigint) $$,
  $$ values ('d6000000-0000-4000-8000-000000000001'::uuid, 10::bigint) $$,
  'A: todos los turnos son de la serie más antigua'
);

-- ---------- B: RPC del profesional contra el procedimiento del job ----------
select is(extensions.dblink_exec('qa_rpc', 'begin'), 'BEGIN', 'B, sesión RPC: abre la transacción');
-- now() de la transacción de la RPC: el job corre con la misma referencia, así ambos ven el mismo horizonte.
create temporary table qa_ref as
select r from extensions.dblink('qa_rpc', 'select pg_catalog.now()') as t(r timestamptz);
select results_eq(
  $$ select creados > 0 and creados = conflictos from extensions.dblink('qa_rpc', $s$
       select creados, conflictos from public.generar_turnos('b6000000-0000-4000-8000-000000000002') $s$)
       as t(creados integer, conflictos integer) $$,
  $$ values (true) $$,
  'B, RPC como el profesional: crea turnos y un conflicto por cada uno, sin confirmar'
);
select is(
  extensions.dblink_send_query('qa_2', pg_catalog.format(
    'call interno.generar_horizonte_todos(%L, array[%L]::uuid[])',
    (select r from qa_ref), 'b6000000-0000-4000-8000-000000000002')),
  1, 'B, sesión 2: el procedimiento del job enviado en paralelo'
);
select ok(pg_temp.espera_lock_advisory((select p from qa_pid)), 'B, el job espera el lock advisory del profesional');
select is(extensions.dblink_is_busy('qa_2'), 1, 'B, el job sigue ocupado mientras la RPC no termina');
create temporary table qa_b_rpc as
select * from pg_temp.estado('b6000000-0000-4000-8000-000000000002');
select is(extensions.dblink_exec('qa_rpc', 'commit'), 'COMMIT', 'B, la RPC confirma');
select results_eq(
  $$ select * from extensions.dblink_get_result('qa_2') as t(r text) $$,
  $$ values ('CALL'::text) $$,
  'B, el job termina sin error'
);
select count(*) from extensions.dblink_get_result('qa_2', false) as t(r text);
select is(
  (select turnos from qa_b_rpc), 0::bigint,
  'B: mientras la RPC no confirma, nada de lo suyo es visible para otra sesión'
);
select ok(
  (select e.turnos > 0 and e.duplicados = 0 and e.solapes = 0 and e.conflictos = e.turnos
          and e.alertas = e.conflictos and e.fallas = 0
   from pg_temp.estado('b6000000-0000-4000-8000-000000000002') e),
  'B: turnos creados, cero duplicados, cero solapamientos, un conflicto y una alerta por choque, y el job no falló'
);
select is(
  (select n from extensions.dblink('qa_datos', $s$
     select pg_catalog.count(*) from public.turnos
     where recurrencia_id = 'd6000000-0000-4000-8000-000000000004' $s$) as t(n bigint)),
  0::bigint, 'B: la serie más nueva no tiene ningún turno (el job no la coló después de la RPC)'
);

-- ---------- Limpieza confirmada ----------
select extensions.dblink_exec('qa_datos', $d$
  delete from public.alertas where profesional_id is null and detalle like 'Consultorio b6000000-%';
  delete from public.profesionales where id::text like 'b6000000-%';
  delete from auth.users where id = 'a6000000-0000-4000-8000-000000000002';
$d$);
select is(
  (select n from extensions.dblink('qa_datos', $s$
     select (select pg_catalog.count(*) from public.turnos where profesional_id::text like 'b6000000-%')
          + (select pg_catalog.count(*) from public.conflictos_agenda where profesional_id::text like 'b6000000-%')
          + (select pg_catalog.count(*) from public.alertas where profesional_id::text like 'b6000000-%')
          + (select pg_catalog.count(*) from public.recurrencias where profesional_id::text like 'b6000000-%')
          + (select pg_catalog.count(*) from public.pacientes where id::text like 'c6000000-%')
          + (select pg_catalog.count(*) from public.profesionales where id::text like 'b6000000-%')
          + (select pg_catalog.count(*) from auth.users where id::text like 'a6000000-%') $s$)
     as t(n bigint)),
  0::bigint, 'limpieza: no quedan profesionales, pacientes, series, turnos, conflictos, alertas ni usuarios del test'
);
select extensions.dblink_disconnect(c) from (values ('qa_1'), ('qa_2'), ('qa_rpc'), ('qa_datos')) as v(c);

select * from finish();
rollback;
