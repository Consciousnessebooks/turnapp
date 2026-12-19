-- Rollback de la Fase 2b-2 (migraciones 20261219100300 a 20261219100700). Solo con el "sí" de Martín (ESPECIFICACION §5.4).
-- Saca las operaciones de agenda, sus auxiliares, la cuota de llamadas y la validación de zona horaria; devuelve
-- public.generar_turnos a su versión de la 2b-1 y el UPDATE de pacientes.activo y honorario a authenticated.
-- No borra pacientes, turnos, bloqueos, eventos, avisos ni alertas ya creados.
-- Va antes del rollback de la 2b-1 (supabase/rollback/20261219100000_motor_agenda.sql).
-- Probado en CI: scripts/ci/replica-produccion.sh.
begin;

grant update (activo, honorario) on public.pacientes to authenticated;

drop function if exists public.alta_paciente(jsonb, jsonb, date, time);
drop function if exists public.dar_de_baja_paciente(uuid);
drop function if exists public.reactivar_paciente(uuid);
drop function if exists public.vista_previa_bloqueo(text, date, date, time, time);
drop function if exists public.crear_bloqueo(text, date, date, time, time, text);
drop function if exists public.agregar_extra(uuid, date, time, smallint, numeric);
drop function if exists public.mover_turno(uuid, date, time);
drop function if exists public.cancelar_turno(uuid);
drop function if exists public.marcar_asistencia(uuid, text);
drop function if exists public.cambiar_honorario(uuid, numeric, date, boolean);

drop function if exists interno.alta_paciente(uuid, jsonb, jsonb, date, time, timestamptz);
drop function if exists interno.baja_paciente(uuid, uuid, timestamptz);
drop function if exists interno.reactivar_paciente(uuid, uuid);
drop function if exists interno.vista_previa_bloqueo(uuid, text, date, date, time, time, timestamptz);
drop function if exists interno.crear_bloqueo(uuid, text, date, date, time, time, text, timestamptz);
drop function if exists interno.rango_bloqueo(text, text, date, date, time, time);
drop function if exists interno.proxima_sesion(uuid, uuid, timestamptz, text);
drop function if exists interno.validar_mensaje_bloqueo(uuid, text);
drop function if exists interno.texto_rango_fechas(date, date);
drop function if exists interno.agregar_extra(uuid, uuid, date, time, smallint, numeric, timestamptz);
drop function if exists interno.mover_turno(uuid, uuid, date, time, timestamptz);
drop function if exists interno.cancelar_turno(uuid, uuid, timestamptz);
drop function if exists interno.marcar_asistencia(uuid, uuid, text, timestamptz);
drop function if exists interno.cambiar_honorario(uuid, uuid, numeric, date, boolean, timestamptz);
drop function if exists interno.evento_turno(uuid, uuid, text, jsonb);
drop function if exists interno.foto_turno(uuid);
drop function if exists interno.validar_horario(uuid, timestamptz, timestamptz, text, uuid, timestamptz);
drop function if exists interno.proximo_hueco(uuid, timestamptz, integer, text, uuid);
drop function if exists interno.aplicar_cobertura(uuid, uuid, uuid, text);
drop function if exists interno.estado_cobertura(uuid, uuid);
drop function if exists interno.encolar_aviso(uuid, uuid, uuid, text, text, text, text, timestamptz);
drop function if exists interno.texto_monto(numeric);
drop function if exists interno.texto_fecha_hora(timestamptz, text);
drop function if exists interno.texto_fecha(date);
drop function if exists interno.abrir_operacion(uuid);
drop function if exists interno.profesional_de_sesion(text);
drop function if exists interno.controlar_cuota(uuid, text);
drop table if exists interno.cuotas_llamadas;

drop trigger if exists profesionales_zona_horaria on public.profesionales;
drop function if exists interno.validar_zona_horaria();

-- public.generar_turnos tal como la dejó la 2b-1 (20261219100100_agenda_generador.sql), sin la cuota.
do $$
begin
  if pg_catalog.to_regprocedure('public.generar_turnos(uuid, date)') is not null then
    execute $f$
      create or replace function public.generar_turnos(p_profesional_id uuid, p_hasta date default null)
      returns table (creados integer, conflictos integer)
      language plpgsql
      security definer
      set search_path = ''
      as $b$
      begin
        if p_profesional_id is null or p_profesional_id is distinct from (select interno.profesional_actual_id()) then
          raise exception using errcode = '42501', message = 'sin_permiso';
        end if;
        return query
          select g.creados, g.conflictos
          from interno.generar_turnos_profesional(p_profesional_id, p_hasta, pg_catalog.now()) g;
      end
      $b$
    $f$;
  end if;
end
$$;

do $$
begin
  if pg_catalog.to_regclass('supabase_migrations.schema_migrations') is not null then
    delete from supabase_migrations.schema_migrations
    where version between '20261219100300' and '20261219100700';
  end if;
end
$$;

commit;
