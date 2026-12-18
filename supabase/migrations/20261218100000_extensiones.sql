-- Fase 2a · Extensiones que necesita el esquema (ESPECIFICACION §3.6, DIAGNOSTICO §6).
-- btree_gist: restricción de exclusión por profesional sobre tstzrange en public.turnos.
-- Va antes de la migración de privilegios para que sus funciones conserven los permisos de fábrica.
-- pg_cron y pg_net se agregan con los jobs (Fase 2b/6), no acá.
create extension if not exists btree_gist with schema extensions;
