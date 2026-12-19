-- Cambio de plan contra el generador en dos sesiones reales (ESPECIFICACION §3.6, §3.7; N-21, N-23). aplicar_cambio_plan
-- toma el lock advisory del profesional (interno.abrir_operacion, en su DECLARE) antes de leer el contexto y cancelar.
-- Dos órdenes, por dblink como en 060:
--   A) el generador tiene el lock y crea los turnos de la serie vieja sin confirmar; aplicar espera y, cuando el
--      generador confirma, los ve y los cancela;
--   B) aplicar tiene el lock (cierra la serie vieja y genera la nueva); el procedimiento del job
--      (interno.generar_horizonte_todos) espera y, cuando aplicar confirma, no crea nada de la serie cerrada.
-- Invariante en los dos: ningún turno confirmado de una serie cerrada con fecha_ocurrencia > vigente_hasta, cero
-- duplicados por (recurrencia_id, fecha_ocurrencia) y cero solapamientos de turnos activos.
--
-- pgTAP corre en una transacción que no se confirma: los datos se crean y se borran por la conexión qa_datos
-- (autocommit) con ids fijos (prefijo bc000000); el paso inicial borra restos de una corrida interrumpida y el final deja
-- la base como estaba. dblink usa la contraseña por defecto del stack local de Supabase (no existe en producción).
begin;
create extension if not exists pgtap with schema extensions;
create extension if not exists dblink with schema extensions;

select plan(20);

create temporary table qa_conexion as
select pg_catalog.format(
  'host=%s port=%s dbname=%s user=postgres password=postgres',
  pg_catalog.host(pg_catalog.inet_server_addr()), pg_catalog.current_setting('port'), pg_catalog.current_database()
) as dsn;

select isnt((select dsn from qa_conexion), null, 'la sesión de test llega por TCP (dblink necesita la IP del servidor)');

select extensions.dblink_connect(c, (select dsn from qa_conexion))
from (values ('qa_datos'), ('qa_1'), ('qa_2')) as v(c);

-- Dos consultorios, cada uno con un paciente semanal los martes 10:00 desde el 5/01/2027 y todavía sin turnos.
select lives_ok($q$
  select extensions.dblink_exec('qa_datos', $d$
    delete from public.alertas where profesional_id is null and detalle like 'Consultorio bc000000-%';
    delete from public.profesionales where id::text like 'bc000000-%';
    insert into public.profesionales (id, nombre, apellido, email, activo, honorario, duracion_min, zona_horaria)
    values
      ('bc000000-0000-4000-8000-000000000001', 'Plan', 'Concurrente', 'plan.concurrente.a@qa.test', true, 9000, 50,
       'America/Argentina/Buenos_Aires'),
      ('bc000000-0000-4000-8000-000000000002', 'Plan', 'Concurrente', 'plan.concurrente.b@qa.test', true, 9000, 50,
       'America/Argentina/Buenos_Aires');
    insert into public.pacientes (id, profesional_id, apellido, nombre) values
      ('cc000000-0000-4000-8000-000000000001', 'bc000000-0000-4000-8000-000000000001', 'Conc', 'Uno'),
      ('cc000000-0000-4000-8000-000000000002', 'bc000000-0000-4000-8000-000000000002', 'Conc', 'Dos');
    insert into public.recurrencias (id, profesional_id, paciente_id, tipo, dia_semana, hora_local, ancla,
                                     intervalo_semanas, vigente_desde) values
      ('dc000000-0000-4000-8000-000000000001', 'bc000000-0000-4000-8000-000000000001',
       'cc000000-0000-4000-8000-000000000001', 'cada_n_semanas', 2, '10:00', '2027-01-05', 1, '2027-01-05'),
      ('dc000000-0000-4000-8000-000000000002', 'bc000000-0000-4000-8000-000000000002',
       'cc000000-0000-4000-8000-000000000002', 'cada_n_semanas', 2, '10:00', '2027-01-05', 1, '2027-01-05');
  $d$)
$q$, 'datos del test confirmados en una conexión aparte');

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

-- Vistos desde qa_datos (lo confirmado): turnos confirmados de series cerradas después de su cierre, duplicados y
-- solapamientos activos del consultorio.
create function pg_temp.invariante(p_profesional uuid)
returns table (fuera_de_vigencia bigint, duplicados bigint, solapes bigint)
language sql as $f$
  select * from extensions.dblink('qa_datos', pg_catalog.format($s$
    select
      (select pg_catalog.count(*) from public.turnos t join public.recurrencias r on r.id = t.recurrencia_id
       where t.profesional_id = %1$L and t.estado = 'confirmado' and r.vigente_hasta is not null
         and t.fecha_ocurrencia > r.vigente_hasta),
      (select pg_catalog.count(*) from (select 1 from public.turnos where profesional_id = %1$L
         and recurrencia_id is not null group by recurrencia_id, fecha_ocurrencia having pg_catalog.count(*) > 1) d),
      (select pg_catalog.count(*) from public.turnos a join public.turnos b
         on a.profesional_id = b.profesional_id and a.id < b.id and a.inicio < b.fin and b.inicio < a.fin
       where a.profesional_id = %1$L and a.estado in ('confirmado', 'realizado', 'ausente')
         and b.estado in ('confirmado', 'realizado', 'ausente'))
  $s$, p_profesional))
  as t(fuera_de_vigencia bigint, duplicados bigint, solapes bigint)
$f$;

-- ---------- A: el generador tiene el lock, aplicar espera ----------
select is(extensions.dblink_exec('qa_1', 'begin'), 'BEGIN', 'A, sesión 1: abre la transacción');
select results_eq(
  $$ select * from extensions.dblink('qa_1', $s$
       select creados, conflictos from interno.generar_turnos_profesional(
         'bc000000-0000-4000-8000-000000000001', null, '2027-01-01 03:15-03') $s$) as t(creados integer, conflictos integer) $$,
  $$ values (10, 0) $$,
  'A, sesión 1: el generador crea los 10 martes de la serie vieja, sin confirmar'
);
select is(
  extensions.dblink_send_query('qa_2', $s$
    select interno.aplicar_cambio_plan('bc000000-0000-4000-8000-000000000001', 'cc000000-0000-4000-8000-000000000001',
      '[{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":4,"hora_local":"10:00"}]', '2027-02-02', null,
      '2027-01-01 03:15-03')
  $s$),
  1, 'A, sesión 2: aplicar_cambio_plan enviado en paralelo'
);
select ok(pg_temp.espera_lock_advisory((select p from qa_pid)), 'A, aplicar espera el lock advisory del profesional');
select is(extensions.dblink_is_busy('qa_2'), 1, 'A, aplicar sigue ocupado mientras el generador no confirma');
select is(extensions.dblink_exec('qa_1', 'commit'), 'COMMIT', 'A, el generador confirma');
select is(
  (select r - 'series_nuevas' - 'cobertura' from extensions.dblink_get_result('qa_2') as t(r jsonb)),
  '{"desde": "2027-02-02", "turnos_cancelados": 6, "series_cerradas": 1, "conflictos_resueltos": 0, "turnos_nuevos": 6,
    "conflictos": 0}'::jsonb,
  'A, aplicar ve lo que confirmó el generador: cancela los 6 martes desde el 2/02 y crea 6 jueves'
);
select count(*) from extensions.dblink_get_result('qa_2', false) as t(r text);
select results_eq(
  $$ select * from pg_temp.invariante('bc000000-0000-4000-8000-000000000001') $$,
  $$ values (0::bigint, 0::bigint, 0::bigint) $$,
  'A: ningún turno confirmado de la serie cerrada después de su cierre, cero duplicados y cero solapamientos'
);

-- ---------- B: aplicar tiene el lock, el job espera ----------
select is(extensions.dblink_exec('qa_1', 'begin'), 'BEGIN', 'B, sesión 1: abre la transacción');
select is(
  (select r ->> 'series_cerradas' from extensions.dblink('qa_1', $s$
     select interno.aplicar_cambio_plan('bc000000-0000-4000-8000-000000000002', 'cc000000-0000-4000-8000-000000000002',
       '[{"tipo":"cada_n_semanas","intervalo_semanas":1,"dia_semana":4,"hora_local":"10:00"}]', '2027-02-02', null,
       '2027-01-01 03:15-03') $s$) as t(r jsonb)),
  '1', 'B, sesión 1: aplicar cierra la serie vieja y genera la nueva, sin confirmar'
);
select is(
  extensions.dblink_send_query('qa_2',
    'call interno.generar_horizonte_todos(''2027-01-01 03:15-03'', array[''bc000000-0000-4000-8000-000000000002'']::uuid[])'),
  1, 'B, sesión 2: el procedimiento del job enviado en paralelo'
);
select ok(pg_temp.espera_lock_advisory((select p from qa_pid)), 'B, el job espera el lock advisory del profesional');
select is(extensions.dblink_is_busy('qa_2'), 1, 'B, el job sigue ocupado mientras aplicar no confirma');
select is(extensions.dblink_exec('qa_1', 'commit'), 'COMMIT', 'B, aplicar confirma');
select results_eq(
  $$ select * from extensions.dblink_get_result('qa_2') as t(r text) $$,
  $$ values ('CALL'::text) $$,
  'B, el job termina sin error'
);
select count(*) from extensions.dblink_get_result('qa_2', false) as t(r text);
select results_eq(
  $$ select * from pg_temp.invariante('bc000000-0000-4000-8000-000000000002') $$,
  $$ values (0::bigint, 0::bigint, 0::bigint) $$,
  'B: el job no coló turnos de la serie cerrada, cero duplicados y cero solapamientos'
);
select is(
  (select n from extensions.dblink('qa_datos', $s$
     select pg_catalog.string_agg(pg_catalog.to_char(t.fecha_ocurrencia, 'MM-DD'), ',' order by t.fecha_ocurrencia)
     from public.turnos t where t.recurrencia_id = 'dc000000-0000-4000-8000-000000000002' $s$) as t(n text)),
  '01-05,01-12,01-19,01-26', 'B: la serie vieja solo tiene sus turnos hasta el cierre (1/02)'
);

-- ---------- Limpieza confirmada ----------
select extensions.dblink_exec('qa_datos', $d$
  delete from public.alertas where profesional_id is null and detalle like 'Consultorio bc000000-%';
  delete from public.profesionales where id::text like 'bc000000-%';
$d$);
select is(
  (select n from extensions.dblink('qa_datos', $s$
     select (select pg_catalog.count(*) from public.turnos where profesional_id::text like 'bc000000-%')
          + (select pg_catalog.count(*) from public.conflictos_agenda where profesional_id::text like 'bc000000-%')
          + (select pg_catalog.count(*) from public.alertas where profesional_id::text like 'bc000000-%'
               or (profesional_id is null and detalle like 'Consultorio bc000000-%'))
          + (select pg_catalog.count(*) from public.notificaciones where profesional_id::text like 'bc000000-%')
          + (select pg_catalog.count(*) from public.recurrencias where profesional_id::text like 'bc000000-%')
          + (select pg_catalog.count(*) from public.pacientes where id::text like 'cc000000-%')
          + (select pg_catalog.count(*) from public.profesionales where id::text like 'bc000000-%') $s$)
     as t(n bigint)),
  0::bigint, 'limpieza: no quedan profesionales, pacientes, series, turnos, conflictos, avisos ni alertas del test'
);
select extensions.dblink_disconnect(c) from (values ('qa_1'), ('qa_2'), ('qa_datos')) as v(c);

select * from finish();
rollback;
