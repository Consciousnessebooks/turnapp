-- Fase 2b-1 · Job diario del horizonte rodante (ESPECIFICACION §3.6, §7.5).
-- Recorre los profesionales activos, cada uno en su propio bloque de excepción: si uno falla, los demás siguen
-- y queda una alerta de plataforma (sin datos de pacientes, solo el código de error).
-- pg_cron corre en UTC; la fecha local y el horizonte se calculan en SQL con la zona de cada profesional.

create function interno.generar_horizonte_todos(p_referencia timestamptz default pg_catalog.now())
returns table (profesional uuid, creados integer, conflictos integer, codigo_error text)
language plpgsql
set search_path = ''
as $$
declare
  v_id uuid;
begin
  for v_id in
    select p.id from public.profesionales p where p.activo order by p.id
  loop
    profesional := v_id;
    codigo_error := null;
    begin
      select g.creados, g.conflictos into creados, conflictos
      from interno.generar_turnos_profesional(v_id, null, p_referencia) g;
    exception when others then
      creados := 0;
      conflictos := 0;
      codigo_error := sqlstate;
      insert into public.alertas (profesional_id, tipo, titulo, detalle)
      values (
        null, 'plataforma', 'Falló la generación de agenda de un consultorio',
        pg_catalog.format('Consultorio %s, código %s.', v_id, sqlstate)
      );
    end;
    return next;
  end loop;
end
$$;
revoke execute on function interno.generar_horizonte_todos(timestamptz) from public, anon, authenticated;

-- Todos los días a las 06:15 UTC (03:15 en Buenos Aires), como el dueño de la función (postgres).
create extension if not exists pg_cron;
select cron.schedule('generar-horizonte-agenda', '15 6 * * *', $$select interno.generar_horizonte_todos()$$);
