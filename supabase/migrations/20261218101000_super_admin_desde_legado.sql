-- Fase 2a · Conserva el acceso de Super Admin de Martín (DECISIONES N-11: los usuarios de Auth se conservan).
-- Copia a public.super_admin las filas de legado.super_admin cuyo usuario existe en auth.users.
-- En un entorno limpio legado.super_admin no existe y no hace nada. No copia profesionales ni pacientes (son de prueba).
do $$
begin
  if pg_catalog.to_regclass('legado.super_admin') is not null then
    insert into public.super_admin (user_id)
    select s.user_id
    from legado.super_admin s
    join auth.users u on u.id = s.user_id
    on conflict (user_id) do nothing;
  end if;
end
$$;
