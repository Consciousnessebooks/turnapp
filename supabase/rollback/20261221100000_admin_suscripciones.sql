-- Rollback de la Fase 2c-2 (migraciones 20261221100000 y 20261221100100). Solo con el "sí" de Martín (ESPECIFICACION §5.4).
-- Saca las admin_*, portal_guardar_suscripcion, portal_confirmar_recepcion, sus auxiliares y la lista de hosts push.
-- No borra suscripciones, avisos ni filas de admin_log. Deja la columna notificaciones.recibida_en (aditiva y nula:
-- borrarla perdería datos; la migración la vuelve a crear con "if not exists").
-- Va antes del rollback de la 2c-1 (supabase/rollback/20261220100000_portal.sql).
-- Probado en CI: scripts/ci/replica-produccion.sh.
begin;

drop function if exists public.portal_confirmar_recepcion(text, uuid);
drop function if exists public.portal_guardar_suscripcion(text, text, text, text, text);
drop function if exists interno.confirmar_recepcion(text, uuid, timestamptz);
drop function if exists interno.guardar_suscripcion(text, text, text, text, text, timestamptz);
drop function if exists interno.servicio_push(text);
drop function if exists interno.decodificar_base64url(text);
drop table if exists interno.hosts_push;

drop function if exists public.admin_reactivar_profesional(uuid);
drop function if exists public.admin_suspender_profesional(uuid);
drop function if exists public.admin_plataforma();
drop function if exists public.admin_dashboard();
drop function if exists public.admin_resumen_profesional(uuid);
drop function if exists public.admin_profesionales();
drop function if exists interno.estado_profesional(uuid, boolean);
drop function if exists interno.admin_de_sesion();

do $$
begin
  if pg_catalog.to_regclass('supabase_migrations.schema_migrations') is not null then
    delete from supabase_migrations.schema_migrations
    where version between '20261221100000' and '20261221100100';
  end if;
end
$$;

commit;
