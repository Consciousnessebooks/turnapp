-- Fase 2b-1 · Job diario del horizonte rodante (ESPECIFICACION §3.6, §7.5).
-- Un profesional por transacción: el procedimiento hace commit después de cada uno, así el lock de cada consultorio se
-- libera enseguida y un error no se lleva a los demás. Si uno falla, queda una alerta de plataforma (sin datos de
-- pacientes, solo el código de error) y el job sigue con el próximo.
-- pg_cron corre en UTC; la fecha local y el horizonte se calculan en SQL con la zona de cada profesional.

-- Un profesional, con su propio bloque de excepción. Devuelve el SQLSTATE si falló (null si anduvo).
create function interno.generar_horizonte_uno(p_profesional_id uuid, p_referencia timestamptz)
returns text
language plpgsql
set search_path = ''
as $$
begin
  perform interno.generar_turnos_profesional(p_profesional_id, null, p_referencia);
  return null;
exception when others then
  insert into public.alertas (profesional_id, tipo, titulo, detalle)
  values (
    null, 'plataforma', 'Falló la generación de agenda de un consultorio',
    pg_catalog.format('Consultorio %s, código %s.', p_profesional_id, sqlstate)
  );
  return sqlstate;
end
$$;
revoke execute on function interno.generar_horizonte_uno(uuid, timestamptz) from public, anon, authenticated;

-- Todos los profesionales activos (o solo los de p_profesionales, para volver a correr algunos a mano).
-- p_referencia null = la hora de cada transacción.
-- Un procedimiento con SET no puede hacer commit (documentación de CREATE PROCEDURE), así que el search_path vacío se
-- fija con set_config local en cada transacción; todo lo demás está calificado igual. El test de catálogo lo controla.
create procedure interno.generar_horizonte_todos(
  p_referencia timestamptz default null,
  p_profesionales uuid[] default null
)
language plpgsql
as $$
declare
  v_ids uuid[];
  v_id uuid;
begin
  perform pg_catalog.set_config('search_path', '', true);
  select coalesce(pg_catalog.array_agg(p.id order by p.id), '{}') into v_ids
  from public.profesionales p
  where p.activo and (p_profesionales is null or p.id = any (p_profesionales));
  commit;

  foreach v_id in array v_ids loop
    perform pg_catalog.set_config('search_path', '', true);
    perform interno.generar_horizonte_uno(v_id, coalesce(p_referencia, pg_catalog.now()));
    commit;
  end loop;
end
$$;
revoke execute on procedure interno.generar_horizonte_todos(timestamptz, uuid[]) from public, anon, authenticated;

create extension if not exists pg_cron with schema pg_catalog;
-- Todos los días a las 06:15 UTC (03:15 en Buenos Aires), como el dueño del procedimiento (postgres).
select cron.schedule('generar-horizonte-agenda', '15 6 * * *', $$call interno.generar_horizonte_todos()$$);
-- Retención del historial de pg_cron: los domingos a las 06:45 UTC borra las corridas de más de 30 días.
select cron.schedule(
  'limpiar-historial-cron', '45 6 * * 0',
  $$delete from cron.job_run_details where end_time < pg_catalog.now() - interval '30 days'$$
);
