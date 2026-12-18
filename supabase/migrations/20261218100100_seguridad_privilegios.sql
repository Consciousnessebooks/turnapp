-- Fase 2a · Primera migración de seguridad (ESPECIFICACION §6.3 "Grants"; CLAUDE.md, convenciones SQL).
-- anon no tiene privilegios sobre tablas ni secuencias de public. authenticated tampoco por defecto:
-- cada tabla concede explícitamente solo lo que la app usa (migración de RLS y grants).
-- Las funciones nuevas nacen sin EXECUTE para PUBLIC, anon ni authenticated; cada una concede lo mínimo.
-- Las migraciones corren como postgres: los privilegios por defecto se ajustan "for role postgres".

-- Objetos existentes (en producción: las tablas, vistas y funciones viejas; en un entorno limpio, nada).
revoke all on all tables in schema public from anon, authenticated;
revoke all on all sequences in schema public from anon, authenticated;
revoke execute on all functions in schema public from public, anon, authenticated;

-- Objetos futuros creados por postgres en public (el stack de Supabase concede todo a anon y authenticated).
alter default privileges for role postgres in schema public revoke all on tables from anon, authenticated;
alter default privileges for role postgres in schema public revoke all on sequences from anon, authenticated;
alter default privileges for role postgres in schema public revoke execute on functions from anon, authenticated;
-- El EXECUTE a PUBLIC es un privilegio por defecto global: un revoke por esquema no lo quita
-- (documentación de ALTER DEFAULT PRIVILEGES). Se revoca global para las funciones que cree postgres.
alter default privileges for role postgres revoke execute on functions from public;
