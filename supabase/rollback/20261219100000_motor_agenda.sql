-- Rollback de la Fase 2b-1 (migraciones 20261219100000 a 20261219100200). Solo con el "sí" de Martín (ESPECIFICACION §5.4).
-- Todo lo de la 2b-1 es aditivo: saca el job, las funciones del motor y sus versiones del historial.
-- No borra turnos, conflictos ni alertas ya generados, ni la extensión pg_cron (como btree_gist en la 2a).
-- Va antes del rollback de la 2a (supabase/rollback/20261218100300_legado.sql), que borra el esquema interno.
-- Probado en CI: scripts/ci/replica-produccion.sh.
begin;

do $$
begin
  if exists (select 1 from pg_catalog.pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(j.jobid) from cron.job j where j.jobname in ('generar-horizonte-agenda', 'limpiar-historial-cron');
  end if;
end
$$;

drop procedure if exists interno.generar_horizonte_todos(timestamptz, uuid[]);
drop function if exists interno.generar_horizonte_uno(uuid, timestamptz);
drop function if exists public.generar_turnos(uuid, date);
drop function if exists interno.generar_turnos_profesional(uuid, date, timestamptz);
drop function if exists interno.bloquear_profesional(uuid);
drop function if exists interno.horizonte_agenda(text, timestamptz);
drop function if exists interno.instante_local(date, time, text);
drop function if exists interno.ocurrencias(text, smallint, date, smallint, smallint, smallint[], date, date, date, date);

do $$
begin
  if pg_catalog.to_regclass('supabase_migrations.schema_migrations') is not null then
    delete from supabase_migrations.schema_migrations
    where version between '20261219100000' and '20261219100200';
  end if;
end
$$;

commit;
