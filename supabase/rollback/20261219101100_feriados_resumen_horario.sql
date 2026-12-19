-- Rollback de la Fase 2b-3 (migraciones 20261219101100 a 20261219101400). Solo con el "sí" de Martín (ESPECIFICACION §5.4).
-- Saca el horario de atención (funciones y RPC), los feriados con pregunta (funciones, job y RPC), el resumen del mes y
-- el aviso de cambios después del resumen; devuelve interno.proximo_hueco a su versión de la 2b-2 (20261219100400).
-- No borra horarios, respuestas, bloqueos, avisos, alertas ni los feriados cargados por 20261219101400 (datos).
-- Va antes del rollback de la 2b-2b (supabase/rollback/20261219100800_cambio_plan.sql).
-- Probado en CI: scripts/ci/replica-produccion.sh.
begin;

do $$
begin
  if exists (select 1 from pg_catalog.pg_extension where extname = 'pg_cron') then
    perform cron.unschedule(j.jobid) from cron.job j where j.jobname = 'feriados-diario';
  end if;
end
$$;

drop trigger if exists turnos_cambio_resumen on public.turnos;
drop function if exists public.resumen_mes(uuid, date);
drop function if exists public.responder_feriado(date, text);
drop function if exists public.sugerir_huecos(date, time, integer, integer);
drop function if exists public.guardar_horario_atencion(jsonb);
drop function if exists interno.turnos_cambio_resumen();
drop function if exists interno.avisar_cambio_resumen(uuid, uuid, date);
drop function if exists interno.resumen_mes(uuid, uuid, date);
drop procedure if exists interno.feriados_todos(timestamptz, uuid[]);
drop function if exists interno.feriados_uno(uuid, timestamptz);
drop function if exists interno.revisar_feriados_cargados(timestamptz);
drop function if exists interno.feriados_profesional(uuid, timestamptz);
drop function if exists interno.responder_feriado(uuid, date, text, timestamptz);
drop function if exists interno.bloquear_feriado(uuid, date, timestamptz);
drop function if exists interno.turnos_del_dia(uuid, date, text);
drop function if exists interno.feriado_de(uuid, date);
drop function if exists interno.guardar_horario_atencion(uuid, jsonb);
drop function if exists interno.fuera_de_horario(uuid, timestamptz, timestamptz, text);
drop function if exists interno.proximos_huecos(uuid, timestamptz, integer, text, uuid, integer, integer);

-- interno.proximo_hueco tal como la dejó la 2b-2.
create or replace function interno.proximo_hueco(
  p_profesional_id uuid,
  p_desde timestamptz,
  p_segundos integer,
  p_zona text,
  p_excluir uuid
)
returns timestamptz
language plpgsql
stable
set search_path = ''
as $$
declare
  v_inicio timestamptz := p_desde;
  v_fin timestamptz;
  v_salto timestamptz;
  v_limite timestamptz := (
    select i.inicio from interno.instante_local((p_desde at time zone p_zona)::date + 1, '00:00', p_zona) i
  );
begin
  for v_paso in 1 .. 200 loop
    v_fin := v_inicio + pg_catalog.make_interval(secs => p_segundos);
    exit when v_fin > v_limite;
    select pg_catalog.max(x.fin) into v_salto
    from (
      select t.fin from public.turnos t
      where t.profesional_id = p_profesional_id and t.estado in ('confirmado', 'realizado', 'ausente')
        and t.inicio < v_fin and t.fin > v_inicio and t.id is distinct from p_excluir
      union all
      select b.fin from public.bloqueos b
      where b.profesional_id = p_profesional_id and b.inicio < v_fin and b.fin > v_inicio
    ) x;
    if v_salto is null then
      return v_inicio;
    end if;
    v_inicio := v_salto;
  end loop;
  return null;
end
$$;
alter table public.feriados drop column if exists verificado;
drop function if exists interno.hueco_en_rango(uuid, timestamptz, timestamptz, integer, uuid);
drop function if exists interno.rangos_atencion(uuid, date, text, boolean);

do $$
begin
  if pg_catalog.to_regclass('supabase_migrations.schema_migrations') is not null then
    delete from supabase_migrations.schema_migrations
    where version between '20261219101100' and '20261219101400';
  end if;
end
$$;

commit;
