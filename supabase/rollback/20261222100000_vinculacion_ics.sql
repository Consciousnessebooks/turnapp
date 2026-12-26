-- Rollback de la Fase 2c-3 (migraciones 20261222100000, 20261222100100 y 20261222100200). Solo con el "sí" de Martín
-- (ESPECIFICACION §5.4). Saca la vinculación inversa (vinculacion_*, portal_aprobar_vinculacion, aprobar_vinculacion),
-- el token ics (portal_token_ics, portal_ics), sus auxiliares y el pepper; devuelve interno.limpiar_accesos a su
-- versión de la 2c-1. No borra vinculaciones, intentos ni accesos ya creados (los tokens ics quedan sin uso: ninguna
-- portal_* los acepta y "Reenviar acceso" los revoca).
-- Va antes del rollback de la 2c-2 (supabase/rollback/20261221100000_admin_suscripciones.sql).
-- Probado en CI: scripts/ci/replica-produccion.sh.
begin;

drop function if exists public.portal_ics(text);
drop function if exists public.portal_token_ics(text);
drop function if exists interno.emitir_ics(text, timestamptz);
drop function if exists interno.datos_ics(uuid, uuid, timestamptz);
drop function if exists interno.acceso_ics(text, timestamptz);

drop function if exists public.aprobar_vinculacion(uuid, text);
drop function if exists public.portal_aprobar_vinculacion(text, text, inet);
drop function if exists public.portal_vinculacion_canjear(text);
drop function if exists public.portal_vinculacion_iniciar(text);
drop function if exists interno.canjear_vinculacion(text, timestamptz);
drop function if exists interno.ip_de_llamada(inet);
drop function if exists interno.aprobar_vinculacion(uuid, uuid, text, bytea, timestamptz, boolean);
drop function if exists interno.iniciar_vinculacion(text, timestamptz);
drop function if exists interno.crear_dispositivo(uuid, uuid, timestamptz);
drop function if exists interno.generar_codigo_vinculacion();
drop function if exists interno.hash_codigo(text);
drop function if exists interno.normalizar_codigo_vinculacion(text);
drop function if exists interno.rol_de_llamada();
drop index if exists public.vinculaciones_pendientes_expira_idx;
drop index if exists public.vinculaciones_pendientes_canjeada_idx;
drop index if exists public.intentos_vinculacion_fallidos_idx;
drop table if exists interno.vinculacion_config;

-- interno.limpiar_accesos tal como la dejó la 2c-1 (20261220100000).
create or replace function interno.limpiar_accesos(p_referencia timestamptz default pg_catalog.now())
returns void
language plpgsql
set search_path = ''
as $$
begin
  with vencidos as (
    update public.paciente_accesos a set revocado = p_referencia
    where a.revocado is null
      and ((a.origen = 'dispositivo' and coalesce(a.ultimo_uso, a.creado) <= p_referencia - interval '180 days')
           or (a.origen = 'link' and a.creado <= p_referencia - interval '30 days'))
    returning a.id
  )
  delete from public.suscripciones_push s using vencidos v where s.acceso_id = v.id;

  delete from public.paciente_accesos a where a.revocado <= p_referencia - interval '30 days';
  delete from interno.limites_portal l where l.ventana <= p_referencia - interval '1 hour';
  delete from interno.limites_portal_paciente l where l.ventana <= p_referencia - interval '1 hour';
end
$$;
revoke execute on function interno.limpiar_accesos(timestamptz) from public, anon, authenticated;

do $$
begin
  if pg_catalog.to_regclass('supabase_migrations.schema_migrations') is not null then
    delete from supabase_migrations.schema_migrations
    where version between '20261222100000' and '20261222100200';
  end if;
end
$$;

commit;
