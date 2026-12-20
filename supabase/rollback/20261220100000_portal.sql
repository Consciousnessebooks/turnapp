-- Rollback de la Fase 2c-1 (migraciones 20261220100000 y 20261220100100). Solo con el "sí" de Martín (ESPECIFICACION §5.4).
-- Saca las funciones del portal, la vista previa, ping, reenviar acceso, el job de limpieza de accesos y las tablas
-- interno.plataforma e interno.limites_portal; devuelve public.alta_paciente a su versión de la 2b-2 (sin token).
-- No borra accesos, alertas, avisos, eventos ni aceptaciones ya creados.
-- Va antes del rollback de la 2b-3 (supabase/rollback/20261219101100_feriados_resumen_horario.sql).
-- Probado en CI: scripts/ci/replica-produccion.sh.
begin;

do $$
begin
  if exists (select 1 from pg_catalog.pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(j.jobid) from cron.job j where j.jobname = 'limpiar-accesos-portal';
  end if;
end
$$;

drop function if exists public.ping();
drop function if exists public.profesional_vista_portal(uuid);
drop function if exists public.portal_salir(text);
drop function if exists public.portal_registrar_privacidad(text, text);
drop function if exists public.portal_editar_telefono(text, text);
drop function if exists public.portal_cancelar(text, uuid);
drop function if exists public.portal_ver(text);
drop function if exists public.portal_canjear_link(text);
drop function if exists public.reenviar_acceso(uuid);
drop function if exists interno.editar_telefono_portal(text, text, timestamptz);
drop function if exists interno.cancelar_portal(text, uuid, timestamptz);
drop function if exists interno.datos_portal(uuid, uuid, timestamptz);
drop function if exists interno.limpiar_accesos(timestamptz);
drop function if exists interno.canjear_link(text, timestamptz);
drop function if exists interno.reenviar_acceso(uuid, uuid, timestamptz);
drop function if exists interno.acceso_portal(text, boolean, timestamptz, boolean);
drop function if exists interno.revocar_accesos(uuid, uuid, uuid, timestamptz);
drop function if exists interno.controlar_limite_portal(bytea, uuid);
drop index if exists public.paciente_accesos_vigentes_idx;
drop index if exists public.paciente_accesos_revocado_idx;
drop table if exists interno.limites_portal_paciente;
drop table if exists interno.limites_portal;
drop table if exists interno.plataforma;

-- public.alta_paciente tal como la dejó la 2b-2 (20261219100700), antes de quitar crear_acceso, que usa.
create or replace function public.alta_paciente(
  p_paciente jsonb,
  p_series jsonb default '[]'::jsonb,
  p_primera date default null,
  p_primera_hora time default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_profesional uuid := interno.profesional_de_sesion('agenda');
begin
  return interno.alta_paciente(v_profesional, p_paciente, p_series, p_primera, p_primera_hora, pg_catalog.now());
end
$$;
drop function if exists interno.crear_acceso(uuid, uuid, text);
drop function if exists interno.hash_token(text);

do $$
begin
  if pg_catalog.to_regclass('supabase_migrations.schema_migrations') is not null then
    delete from supabase_migrations.schema_migrations
    where version between '20261220100000' and '20261220100100';
  end if;
end
$$;

commit;
