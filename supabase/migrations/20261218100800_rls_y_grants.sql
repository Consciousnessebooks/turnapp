-- Fase 2a · RLS por operación y grants mínimos a authenticated (ESPECIFICACION §6.3; CLAUDE.md "Prohibido").
-- anon: nada. authenticated: solo lo que la app usa, con columnas protegidas fuera del grant de update.
-- Escrituras de la agenda, accesos, suscripciones de pacientes y cola: por funciones (Fases 2b, 2c y 6).
-- Políticas con (select interno.profesional_actual_id()) para que se evalúe una vez por consulta.

alter table public.super_admin enable row level security;
alter table public.profesionales enable row level security;
alter table public.horarios_atencion enable row level security;
alter table public.pacientes enable row level security;
alter table public.paciente_notas enable row level security;
alter table public.aceptaciones_legales enable row level security;
alter table public.recurrencias enable row level security;
alter table public.turnos enable row level security;
alter table public.turnos_eventos enable row level security;
alter table public.bloqueos enable row level security;
alter table public.feriados enable row level security;
alter table public.respuestas_feriado enable row level security;
alter table public.conflictos_agenda enable row level security;
alter table public.paciente_accesos enable row level security;
alter table public.vinculaciones_pendientes enable row level security;
alter table public.intentos_vinculacion enable row level security;
alter table public.suscripciones_push enable row level security;
alter table public.notificaciones enable row level security;
alter table public.push_log enable row level security;
alter table public.alertas enable row level security;
alter table public.admin_log enable row level security;

-- super_admin: cada uno ve solo su fila (enrutamiento del frontend). La autorización real exige aal2 (es_super_admin).
grant select on public.super_admin to authenticated;
create policy super_admin_select on public.super_admin for select to authenticated
  using (user_id = (select auth.uid()));

-- profesionales: su propia fila. plan, limite, activo, user_id, email y zona_horaria solo por admin_* (§6.3).
grant select on public.profesionales to authenticated;
grant update (
  nombre, apellido, especialidad, telefono, nombre_consultorio, direccion, duracion_min, honorario,
  anticipacion_cancelacion_horas, aviso_dia_anterior, minutos_pre_sesion, mostrar_nombre_en_avisos,
  feriados_modo, feriados_no_laborables, onboarding_completado
) on public.profesionales to authenticated;
create policy profesionales_select on public.profesionales for select to authenticated
  using (id = (select interno.profesional_actual_id()));
create policy profesionales_update on public.profesionales for update to authenticated
  using (id = (select interno.profesional_actual_id()))
  with check (id = (select interno.profesional_actual_id()));

-- horarios_atencion: CRUD del dueño.
grant select, delete on public.horarios_atencion to authenticated;
grant insert (profesional_id, dia_semana, desde, hasta) on public.horarios_atencion to authenticated;
grant update (dia_semana, desde, hasta) on public.horarios_atencion to authenticated;
create policy horarios_atencion_select on public.horarios_atencion for select to authenticated
  using (profesional_id = (select interno.profesional_actual_id()));
create policy horarios_atencion_insert on public.horarios_atencion for insert to authenticated
  with check (profesional_id = (select interno.profesional_actual_id()));
create policy horarios_atencion_update on public.horarios_atencion for update to authenticated
  using (profesional_id = (select interno.profesional_actual_id()))
  with check (profesional_id = (select interno.profesional_actual_id()));
create policy horarios_atencion_delete on public.horarios_atencion for delete to authenticated
  using (profesional_id = (select interno.profesional_actual_id()));

-- pacientes: alta y edición del dueño; profesional_id y el cambio de teléfono del portal no se editan.
-- La baja y la eliminación definitiva son funciones (§6.5).
grant select on public.pacientes to authenticated;
grant insert (
  profesional_id, apellido, nombre, telefono, email, nombre_tutor, telefono_tutor, honorario,
  duracion_min, modalidad, link_videollamada, activo
) on public.pacientes to authenticated;
grant update (
  apellido, nombre, telefono, email, nombre_tutor, telefono_tutor, honorario,
  duracion_min, modalidad, link_videollamada, activo
) on public.pacientes to authenticated;
create policy pacientes_select on public.pacientes for select to authenticated
  using (profesional_id = (select interno.profesional_actual_id()));
create policy pacientes_insert on public.pacientes for insert to authenticated
  with check (profesional_id = (select interno.profesional_actual_id()));
create policy pacientes_update on public.pacientes for update to authenticated
  using (profesional_id = (select interno.profesional_actual_id()))
  with check (profesional_id = (select interno.profesional_actual_id()));

-- paciente_notas: CRUD del dueño (la FK compuesta impide notas sobre pacientes de otro profesional).
grant select, delete on public.paciente_notas to authenticated;
grant insert (profesional_id, paciente_id, texto) on public.paciente_notas to authenticated;
grant update (texto) on public.paciente_notas to authenticated;
create policy paciente_notas_select on public.paciente_notas for select to authenticated
  using (profesional_id = (select interno.profesional_actual_id()));
create policy paciente_notas_insert on public.paciente_notas for insert to authenticated
  with check (profesional_id = (select interno.profesional_actual_id()));
create policy paciente_notas_update on public.paciente_notas for update to authenticated
  using (profesional_id = (select interno.profesional_actual_id()))
  with check (profesional_id = (select interno.profesional_actual_id()));
create policy paciente_notas_delete on public.paciente_notas for delete to authenticated
  using (profesional_id = (select interno.profesional_actual_id()));

-- aceptaciones_legales: el profesional registra las suyas (onboarding); las del paciente, portal_registrar_privacidad.
grant select on public.aceptaciones_legales to authenticated;
grant insert (profesional_id, documento, version) on public.aceptaciones_legales to authenticated;
create policy aceptaciones_legales_select on public.aceptaciones_legales for select to authenticated
  using (profesional_id = (select interno.profesional_actual_id()));
create policy aceptaciones_legales_insert on public.aceptaciones_legales for insert to authenticated
  with check (
    profesional_id = (select interno.profesional_actual_id())
    and paciente_id is null
    and documento in ('terminos', 'privacidad')
  );

-- Agenda: solo lectura para el dueño; crear, mover y cancelar van por funciones con lock (Fase 2b, §3.6).
grant select on public.recurrencias to authenticated;
create policy recurrencias_select on public.recurrencias for select to authenticated
  using (profesional_id = (select interno.profesional_actual_id()));

grant select on public.turnos to authenticated;
create policy turnos_select on public.turnos for select to authenticated
  using (profesional_id = (select interno.profesional_actual_id()));

grant select on public.turnos_eventos to authenticated;
create policy turnos_eventos_select on public.turnos_eventos for select to authenticated
  using (profesional_id = (select interno.profesional_actual_id()));

grant select on public.bloqueos to authenticated;
create policy bloqueos_select on public.bloqueos for select to authenticated
  using (profesional_id = (select interno.profesional_actual_id()));

grant select on public.respuestas_feriado to authenticated;
create policy respuestas_feriado_select on public.respuestas_feriado for select to authenticated
  using (profesional_id = (select interno.profesional_actual_id()));

grant select on public.conflictos_agenda to authenticated;
create policy conflictos_agenda_select on public.conflictos_agenda for select to authenticated
  using (profesional_id = (select interno.profesional_actual_id()));

-- feriados: datos de referencia públicos, visibles para profesionales activos y el Super Admin.
grant select on public.feriados to authenticated;
create policy feriados_select on public.feriados for select to authenticated
  using ((select interno.profesional_actual_id()) is not null or (select interno.es_super_admin()));

-- paciente_accesos: estado del acceso para la ficha; token_hash nunca sale de la base.
grant select (id, paciente_id, profesional_id, origen, creado, revocado, ultimo_uso)
  on public.paciente_accesos to authenticated;
create policy paciente_accesos_select on public.paciente_accesos for select to authenticated
  using (profesional_id = (select interno.profesional_actual_id()));

-- suscripciones_push: el profesional ve el estado (sin endpoint ni claves) y borra las de sus dispositivos ("Salir").
grant select (
  id, profesional_id, paciente_id, acceso_id, plataforma, creada, ultimo_visto, ultimo_ok, fallos_consecutivos, activa
) on public.suscripciones_push to authenticated;
grant delete on public.suscripciones_push to authenticated;
create policy suscripciones_push_select on public.suscripciones_push for select to authenticated
  using (profesional_id = (select interno.profesional_actual_id()));
create policy suscripciones_push_delete on public.suscripciones_push for delete to authenticated
  using (profesional_id = (select interno.profesional_actual_id()) and paciente_id is null);

-- notificaciones: estado de los avisos del consultorio; la cola la maneja la Edge Function (service_role).
grant select on public.notificaciones to authenticated;
create policy notificaciones_select on public.notificaciones for select to authenticated
  using (profesional_id = (select interno.profesional_actual_id()));

-- alertas: las del consultorio; las de plataforma (profesional_id null) solo el Super Admin con aal2.
grant select on public.alertas to authenticated;
grant update (leida) on public.alertas to authenticated;
create policy alertas_select on public.alertas for select to authenticated
  using (
    profesional_id = (select interno.profesional_actual_id())
    or (profesional_id is null and (select interno.es_super_admin()))
  );
create policy alertas_update on public.alertas for update to authenticated
  using (
    profesional_id = (select interno.profesional_actual_id())
    or (profesional_id is null and (select interno.es_super_admin()))
  )
  with check (
    profesional_id = (select interno.profesional_actual_id())
    or (profesional_id is null and (select interno.es_super_admin()))
  );

-- Sin acceso para authenticated: vinculaciones_pendientes, intentos_vinculacion, push_log, admin_log
-- (RLS habilitado y sin políticas; solo funciones security definer y service_role).

-- Solo inserción también para service_role (§6.3).
revoke update, delete, truncate on public.admin_log from service_role;
revoke update, delete, truncate on public.turnos_eventos from service_role;
