-- Job del horizonte (ESPECIFICACION §3.6, §7.5): interno.generar_horizonte_todos hace commit después de cada
-- profesional, así que no puede correr dentro de begin/rollback como el resto de los tests. Este archivo trabaja con
-- datos propios confirmados (prefijo b4000000) y los borra al principio y al final, para poder correr varias veces.
-- Un espía (trigger temporal sobre turnos) cuenta los locks advisory que tiene la sesión en cada insert: si el lock
-- de un consultorio siguiera tomado al pasar al próximo, el segundo vería 2.
create extension if not exists pgtap with schema extensions;

delete from public.alertas where profesional_id is null and detalle like 'Consultorio b4000000-%';
delete from public.profesionales where email like 'job.%@qa.test';

select plan(8);

insert into public.profesionales (id, nombre, apellido, email, activo, zona_horaria) values
  ('b4000000-0000-4000-8000-000000000001', 'Job', 'Uno', 'job.uno@qa.test', true, 'America/Argentina/Buenos_Aires'),
  ('b4000000-0000-4000-8000-000000000002', 'Job', 'Rota', 'job.rota@qa.test', true, 'Zona/Inexistente'),
  ('b4000000-0000-4000-8000-000000000003', 'Job', 'Tres', 'job.tres@qa.test', true, 'America/Argentina/Buenos_Aires');
insert into public.pacientes (id, profesional_id, apellido, nombre) values
  ('c4000000-0000-4000-8000-000000000001', 'b4000000-0000-4000-8000-000000000001', 'Job', 'Uno'),
  ('c4000000-0000-4000-8000-000000000002', 'b4000000-0000-4000-8000-000000000002', 'Job', 'Dos'),
  ('c4000000-0000-4000-8000-000000000003', 'b4000000-0000-4000-8000-000000000003', 'Job', 'Tres');
insert into public.recurrencias (profesional_id, paciente_id, tipo, dia_semana, hora_local, ancla, intervalo_semanas,
                                 vigente_desde)
select p.profesional_id, p.id, 'cada_n_semanas', 2, '10:00', '2027-01-05', 1, '2027-01-05'
from public.pacientes p where p.id::text like 'c4000000-%';

create temp table espia (profesional_id uuid, locks bigint);
create function pg_temp.espiar() returns trigger language plpgsql set search_path = '' as $$
begin
  insert into pg_temp.espia
  select new.profesional_id, pg_catalog.count(*) from pg_catalog.pg_locks l
  where l.locktype = 'advisory' and l.pid = pg_catalog.pg_backend_pid() and l.granted;
  return new;
end
$$;
create trigger turnos_espia_qa after insert on public.turnos
  for each row when (new.profesional_id::text like 'b4000000-%') execute function pg_temp.espiar();

create temp table antes as
select count(*) as otros from public.turnos where profesional_id::text not like 'b4000000-%';

call interno.generar_horizonte_todos(
  '2027-01-01 03:15-03',
  array['b4000000-0000-4000-8000-000000000001', 'b4000000-0000-4000-8000-000000000002',
        'b4000000-0000-4000-8000-000000000003']::uuid[]
);

select is(
  (select count(*) from public.turnos where profesional_id = 'b4000000-0000-4000-8000-000000000001'),
  10::bigint, 'el primer profesional queda generado hasta el horizonte (10 martes hasta el 14/03/2027)'
);
select is(
  (select count(*) from public.turnos where profesional_id = 'b4000000-0000-4000-8000-000000000003'),
  10::bigint, 'el profesional que sigue al que falló también se genera'
);
select is(
  (select count(*) from public.alertas where profesional_id is null
     and detalle = 'Consultorio b4000000-0000-4000-8000-000000000002, código 22023.'),
  1::bigint, 'el que falló deja una alerta de plataforma con su código, sin datos de pacientes'
);
select is(
  (select count(distinct profesional_id) from espia), 2::bigint,
  'el espía vio los inserts de los dos profesionales que anduvieron'
);
select is(
  (select max(locks) from espia), 1::bigint,
  'cada consultorio corre con un solo lock advisory: el del anterior ya se liberó con su commit'
);
select is_empty(
  $$ select 1 from pg_catalog.pg_locks l
     where l.locktype = 'advisory' and l.pid = pg_catalog.pg_backend_pid() $$,
  'al terminar no queda ningún lock advisory de la sesión'
);
select is(
  (select count(*) from public.turnos where profesional_id::text not like 'b4000000-%'),
  (select otros from antes), 'con p_profesionales, no toca a ningún otro consultorio'
);
select set_eq(
  $$ select jobname || ' ' || schedule || ' ' || command from cron.job
     where jobname in ('generar-horizonte-agenda', 'limpiar-historial-cron') $$,
  array['generar-horizonte-agenda 15 6 * * * call interno.generar_horizonte_todos()',
        'limpiar-historial-cron 45 6 * * 0 delete from cron.job_run_details where end_time < pg_catalog.now() - interval ''30 days'''],
  'pg_cron llama al procedimiento con call todos los días y limpia su historial cada semana'
);

drop trigger turnos_espia_qa on public.turnos;
delete from public.alertas where profesional_id is null and detalle like 'Consultorio b4000000-%';
delete from public.profesionales where email like 'job.%@qa.test';

select * from finish();
