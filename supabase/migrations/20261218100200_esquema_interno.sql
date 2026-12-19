-- Fase 2a · Esquema interno (ESPECIFICACION §6.3): auxiliares de RLS, triggers y generadores.
-- No está en [api].schemas de supabase/config.toml, así que la Data API no lo expone.
-- authenticated necesita USAGE para evaluar las políticas que llaman a interno.*; EXECUTE se concede función por función.
create schema if not exists interno;
revoke all on schema interno from public, anon;
grant usage on schema interno to authenticated, service_role;
alter default privileges for role postgres in schema interno revoke all on tables from public, anon, authenticated;
alter default privileges for role postgres in schema interno revoke all on sequences from public, anon, authenticated;
