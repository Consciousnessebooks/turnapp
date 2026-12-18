-- Fase 2a · Auxiliares de RLS y triggers en el esquema interno (ESPECIFICACION §6.1, §6.3; CLAUDE.md convenciones SQL).
-- security definer con search_path vacío y todo calificado; EXECUTE solo a quien lo necesita.

-- Rol solo desde la base (§6.1): fila en profesionales con activo = true. Nunca user_metadata.
create function interno.profesional_actual_id()
returns uuid
language sql
stable
security definer
set search_path = ''
as $$
  select p.id
  from public.profesionales p
  where p.user_id = (select auth.uid())
    and p.activo = true
$$;

-- Super Admin (§6.1): fila en super_admin y sesión con aal2.
create function interno.es_super_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.super_admin s where s.user_id = (select auth.uid())
  )
  and coalesce((select auth.jwt()) ->> 'aal', '') = 'aal2'
$$;

revoke execute on function interno.profesional_actual_id() from public, anon;
revoke execute on function interno.es_super_admin() from public, anon;
grant execute on function interno.profesional_actual_id() to authenticated, service_role;
grant execute on function interno.es_super_admin() to authenticated, service_role;

-- Marca de actualización.
create function interno.tocar_actualizado()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.actualizado := pg_catalog.now();
  return new;
end
$$;
revoke execute on function interno.tocar_actualizado() from public, anon, authenticated;

create trigger profesionales_actualizado before update on public.profesionales
  for each row execute function interno.tocar_actualizado();
create trigger pacientes_actualizado before update on public.pacientes
  for each row execute function interno.tocar_actualizado();
create trigger paciente_notas_actualizado before update on public.paciente_notas
  for each row execute function interno.tocar_actualizado();
create trigger turnos_actualizado before update on public.turnos
  for each row execute function interno.tocar_actualizado();

-- Límite del plan (§2.3, §6.3): bloquea la fila del profesional, cuenta activos y rechaza con limite_plan.
-- security definer: el profesional no tiene privilegio para bloquear su fila ni ve filas ajenas al contar.
create function interno.controlar_limite_pacientes()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_limite integer;
  v_activos integer;
begin
  -- Con sesión de usuario, solo sobre pacientes propios: corre antes que el WITH CHECK de la RLS y no debe
  -- revelar el estado del límite de otro consultorio.
  if (select auth.uid()) is not null
     and new.profesional_id is distinct from (select interno.profesional_actual_id()) then
    raise exception using errcode = '42501', message = 'new row violates row-level security policy for table "pacientes"';
  end if;
  if not new.activo then
    return new;
  end if;
  if tg_op = 'UPDATE' and old.activo and old.profesional_id = new.profesional_id then
    return new;
  end if;

  select p.limite into v_limite
  from public.profesionales p
  where p.id = new.profesional_id
  for update;

  if v_limite is null then
    return new;
  end if;

  select pg_catalog.count(*) into v_activos
  from public.pacientes pa
  where pa.profesional_id = new.profesional_id
    and pa.activo
    and pa.id <> new.id;

  if v_activos >= v_limite then
    raise exception using
      errcode = 'P0001',
      message = 'limite_plan',
      detail = 'Llegaste al máximo de pacientes de tu plan';
  end if;
  return new;
end
$$;
revoke execute on function interno.controlar_limite_pacientes() from public, anon, authenticated;

create trigger pacientes_limite_plan before insert or update of activo on public.pacientes
  for each row execute function interno.controlar_limite_pacientes();

-- Solo inserción (§6.3, §3.14): ningún rol, ni el dueño, modifica filas ni vacía la tabla.
-- El borrado queda para la retención (§6.5) y la eliminación definitiva del paciente, que corren como dueño.
-- Única excepción: el UPDATE del `on delete set null` de la FK nombrada en el argumento del trigger,
-- que solo pone esa columna en null y no toca ninguna otra (borrar un acceso o un usuario de Auth).
create function interno.rechazar_modificacion()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if tg_level = 'ROW' and tg_op = 'UPDATE' and tg_nargs = 1
     and (pg_catalog.to_jsonb(old) ->> tg_argv[0]) is not null
     and (pg_catalog.to_jsonb(new) ->> tg_argv[0]) is null
     and (pg_catalog.to_jsonb(new) - tg_argv[0]) = (pg_catalog.to_jsonb(old) - tg_argv[0]) then
    return new;
  end if;
  raise exception using errcode = '42501', message = 'solo_insercion';
end
$$;
revoke execute on function interno.rechazar_modificacion() from public, anon, authenticated;

create trigger admin_log_solo_insercion before update on public.admin_log
  for each row execute function interno.rechazar_modificacion('admin_user_id');
create trigger admin_log_sin_truncate before truncate on public.admin_log
  for each statement execute function interno.rechazar_modificacion();
create trigger turnos_eventos_solo_insercion before update on public.turnos_eventos
  for each row execute function interno.rechazar_modificacion('acceso_id');
create trigger turnos_eventos_sin_truncate before truncate on public.turnos_eventos
  for each statement execute function interno.rechazar_modificacion();
