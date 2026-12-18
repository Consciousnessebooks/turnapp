-- Rollback de la Fase 2a (migraciones 20261218100200 a 20261218101000). Solo con el "sí" de Martín (ESPECIFICACION §5.4).
-- Borra el esquema nuevo de public (sin datos reales: DECISIONES N-11) y devuelve los objetos viejos de legado a public.
-- Borra también el esquema interno (20261218100200), así que esa versión sale del historial y se vuelve a aplicar.
-- No revierte 20261218100000 (btree_gist) ni 20261218100100 (privilegios): dejar a anon sin privilegios no rompe
-- nada de lo viejo. Sí devuelve EXECUTE a PUBLIC en las funciones viejas, como estaban en producción (DECISIONES N-07).
-- Probado en CI: scripts/ci/replica-produccion.sh (réplica de producción → migraciones → este archivo → migraciones).
begin;

drop view if exists public.v_turnos_hoy;
drop table if exists
  public.push_log, public.notificaciones, public.suscripciones_push, public.alertas, public.admin_log,
  public.intentos_vinculacion, public.vinculaciones_pendientes, public.turnos_eventos, public.paciente_accesos,
  public.conflictos_agenda, public.respuestas_feriado, public.feriados, public.bloqueos, public.turnos,
  public.recurrencias, public.aceptaciones_legales, public.paciente_notas, public.pacientes,
  public.horarios_atencion, public.profesionales, public.super_admin;

drop function if exists interno.controlar_limite_pacientes();
drop function if exists interno.rechazar_modificacion();
drop function if exists interno.tocar_actualizado();
drop function if exists interno.es_super_admin();
drop function if exists interno.profesional_actual_id();
drop schema if exists interno;

do $$
declare
  v_nombre text;
begin
  foreach v_nombre in array array[
    'profesionales', 'super_admin', 'configuracion_push', 'pacientes', 'admin_log', 'pagos',
    'codigos_referido', 'lista_espera', 'bloqueos', 'turnos', 'push_log'
  ] loop
    if pg_catalog.to_regclass('legado.' || v_nombre) is not null then
      execute pg_catalog.format('alter table legado.%I set schema public', v_nombre);
    end if;
  end loop;

  -- Simétrico de la migración: si la secuencia no era OWNED BY, quedó sola en legado.
  if pg_catalog.to_regclass('legado.pacientes_numero_seq') is not null then
    alter sequence legado.pacientes_numero_seq set schema public;
  end if;

  foreach v_nombre in array array[
    'generar_turnos_profesional(uuid, integer, integer)',
    'generar_turnos_paciente(uuid, integer, integer)',
    'resumen_mensual(uuid, integer, integer)',
    'cancelar_turno_paciente(uuid, text, text)',
    'fn_updated_at()'
  ] loop
    if pg_catalog.to_regprocedure('legado.' || v_nombre) is not null then
      execute 'alter function legado.' || v_nombre || ' set schema public';
      execute 'grant execute on function public.' || v_nombre || ' to public';
    end if;
  end loop;

  foreach v_nombre in array array['v_admin_dashboard', 'v_turnos_hoy'] loop
    if pg_catalog.to_regclass('legado.' || v_nombre) is not null then
      execute pg_catalog.format('alter view legado.%I set schema public', v_nombre);
    end if;
  end loop;
end
$$;

-- Falla (y revierte todo) si quedó algo en legado.
drop schema if exists legado;

-- Historial de migraciones del CLI: quita las versiones revertidas para poder volver a aplicarlas.
do $$
begin
  if pg_catalog.to_regclass('supabase_migrations.schema_migrations') is not null then
    delete from supabase_migrations.schema_migrations
    where version between '20261218100200' and '20261218101000';
  end if;
end
$$;

commit;
