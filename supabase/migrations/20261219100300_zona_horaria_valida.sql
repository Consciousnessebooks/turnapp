-- Fase 2b-2 · Zona horaria del profesional válida (ESPECIFICACION §3.6; N-21 "Diferido a la 2b-2").
-- Hasta la 2b-1 solo se controlaba el largo: un consultorio con una zona inexistente no generaba turnos (el job seguía
-- con los demás). Ahora se rechaza al guardar, contra pg_timezone_names (nombres completos de la base de zonas).
-- Trigger y no CHECK: un CHECK no puede consultar una vista. Las filas existentes no se revalidan (entorno nuevo, sin
-- datos reales, N-19); si alguna quedara mal, el job sigue protegido por su bloque de excepción por profesional.
create function interno.validar_zona_horaria()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if not exists (select 1 from pg_catalog.pg_timezone_names z where z.name = new.zona_horaria) then
    raise exception using errcode = '22023', message = 'zona_horaria_invalida';
  end if;
  return new;
end
$$;
revoke execute on function interno.validar_zona_horaria() from public, anon, authenticated;

create trigger profesionales_zona_horaria before insert or update of zona_horaria on public.profesionales
  for each row execute function interno.validar_zona_horaria();
