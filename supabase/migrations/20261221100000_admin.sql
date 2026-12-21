-- Fase 2c-2 · Funciones del Super Admin (ESPECIFICACION §4.7, §6.1, §6.7, §7.4; N-28).
-- Todas: security definer, primera línea interno.admin_de_sesion() (fila en super_admin y JWT con aal2; si no, 42501
-- sin_permiso). Devuelven solo números agregados; de un profesional, a lo sumo sus propios datos de cuenta (nombre,
-- apellido, email) para la tab Profesionales. Nunca nombres, teléfonos, emails ni ids de pacientes (§6.7).
-- Las métricas de turnos excluyen los 'conflicto_descartado' (predicado de N-23).

create function interno.admin_de_sesion()
returns uuid
language plpgsql
stable
set search_path = ''
as $$
begin
  if not coalesce((select interno.es_super_admin()), false) then
    raise exception using errcode = '42501', message = 'sin_permiso';
  end if;
  return (select auth.uid());
end
$$;
revoke execute on function interno.admin_de_sesion() from public, anon, authenticated;

-- Estado de la tab Profesionales: sin cuenta vinculada = Invitado; con cuenta: Activo o Suspendido.
create function interno.estado_profesional(p_user_id uuid, p_activo boolean)
returns text
language sql
immutable
set search_path = ''
as $$
  select case when p_user_id is null then 'invitado' when p_activo then 'activo' else 'suspendido' end
$$;
revoke execute on function interno.estado_profesional(uuid, boolean) from public, anon, authenticated;

-- ---------- Lecturas ----------

-- Profesionales (§4.7): datos de la cuenta del profesional, estado, fecha y cuántos pacientes activos tiene.
create function public.admin_profesionales()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  perform interno.admin_de_sesion();
  return coalesce((
    select pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
             'id', p.id, 'nombre', p.nombre, 'apellido', p.apellido, 'email', p.email,
             'estado', interno.estado_profesional(p.user_id, p.activo), 'plan', p.plan, 'limite', p.limite,
             'creado', p.creado,
             'pacientes_activos', (select pg_catalog.count(*) from public.pacientes pa
                                   where pa.profesional_id = p.id and pa.activo)
           ) order by p.creado desc)
    from public.profesionales p
  ), '[]'::jsonb);
end
$$;

-- "Ver resumen" de un profesional (§4.7): solo números de soporte. Accesos de los pacientes activos:
--   sin_acceso    → ningún acceso vigente (nunca se dio de alta con link, o se revocó todo);
--   link_sin_abrir → solo un link vigente, nunca canjeado;
--   abiertos      → al menos un dispositivo vigente.
-- Envíos de 7 días por estado final y por código HTTP del push_log (agregado, sin contenido). Último ingreso:
-- auth.users.last_sign_in_at de su cuenta. 22023 profesional_inexistente.
create function public.admin_resumen_profesional(p_profesional_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_desde timestamptz := pg_catalog.now() - interval '7 days';
  v_user uuid;
begin
  perform interno.admin_de_sesion();
  select p.user_id into v_user from public.profesionales p where p.id = p_profesional_id;
  if not found then
    raise exception using errcode = '22023', message = 'profesional_inexistente';
  end if;

  return pg_catalog.jsonb_build_object(
    'pacientes_activos', (select pg_catalog.count(*) from public.pacientes pa
                          where pa.profesional_id = p_profesional_id and pa.activo),
    'accesos', (
      select pg_catalog.jsonb_build_object(
               'sin_acceso', pg_catalog.count(*) filter (where not x.link and not x.dispositivo),
               'link_sin_abrir', pg_catalog.count(*) filter (where x.link and not x.dispositivo),
               'abiertos', pg_catalog.count(*) filter (where x.dispositivo))
      from (
        select exists (select 1 from public.paciente_accesos a
                       where a.paciente_id = pa.id and a.profesional_id = pa.profesional_id
                         and a.revocado is null and a.origen = 'link') as link,
               exists (select 1 from public.paciente_accesos a
                       where a.paciente_id = pa.id and a.profesional_id = pa.profesional_id
                         and a.revocado is null and a.origen = 'dispositivo') as dispositivo
        from public.pacientes pa
        where pa.profesional_id = p_profesional_id and pa.activo
      ) x
    ),
    'pacientes_con_avisos', (select pg_catalog.count(distinct s.paciente_id) from public.suscripciones_push s
                             where s.profesional_id = p_profesional_id and s.paciente_id is not null and s.activa),
    'dispositivos_profesional', (select pg_catalog.count(*) from public.suscripciones_push s
                                 where s.profesional_id = p_profesional_id and s.paciente_id is null and s.activa),
    'envios_7_dias', (
      select coalesce(pg_catalog.jsonb_object_agg(e.estado, e.n), '{}'::jsonb)
      from (select n.estado, pg_catalog.count(*) as n from public.notificaciones n
            where n.profesional_id = p_profesional_id and n.creada_en >= v_desde
            group by n.estado) e
    ),
    'codigos_7_dias', (
      select coalesce(pg_catalog.jsonb_object_agg(c.codigo, c.n), '{}'::jsonb)
      from (select coalesce(l.http_status::text, 'red') as codigo, pg_catalog.count(*) as n
            from public.push_log l join public.notificaciones n on n.id = l.notificacion_id
            where n.profesional_id = p_profesional_id and l.creado >= v_desde
            group by 1) c
    ),
    'ultimo_ingreso', (select u.last_sign_in_at from auth.users u where u.id = v_user)
  );
end
$$;

-- Dashboard (§4.7, v1.1): totales de la plataforma.
create function public.admin_dashboard()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_ahora timestamptz := pg_catalog.now();
begin
  perform interno.admin_de_sesion();
  return pg_catalog.jsonb_build_object(
    'profesionales', (
      select pg_catalog.jsonb_build_object(
               'invitados', pg_catalog.count(*) filter (where p.user_id is null),
               'activos', pg_catalog.count(*) filter (where p.user_id is not null and p.activo),
               'suspendidos', pg_catalog.count(*) filter (where p.user_id is not null and not p.activo))
      from public.profesionales p
    ),
    'pacientes_activos', (select pg_catalog.count(*) from public.pacientes pa where pa.activo),
    'pacientes_con_avisos', (select pg_catalog.count(distinct s.paciente_id) from public.suscripciones_push s
                             where s.paciente_id is not null and s.activa),
    'suscripciones_activas', (select pg_catalog.count(*) from public.suscripciones_push s where s.activa),
    -- Solo 'confirmado': los descartados (N-23) son 'cancelado_profesional', así que el predicado no hace falta.
    'turnos_proximos_7_dias', (select pg_catalog.count(*) from public.turnos t
                               where t.estado = 'confirmado' and t.inicio >= v_ahora
                                 and t.inicio < v_ahora + interval '7 days'),
    'cancelaciones_30_dias', (
      select coalesce(pg_catalog.jsonb_object_agg(c.estado, c.n), '{}'::jsonb)
      from (select t.estado, pg_catalog.count(*) as n from public.turnos t
            where t.estado like 'cancelado\_%' and t.actualizado >= v_ahora - interval '30 days'
              and not exists (select 1 from public.turnos_eventos e
                              where e.turno_id = t.id and e.profesional_id = t.profesional_id
                                and e.evento = 'conflicto_descartado')
            group by t.estado) c
    ),
    'avisos_7_dias', (
      select coalesce(pg_catalog.jsonb_object_agg(e.estado, e.n), '{}'::jsonb)
      from (select n.estado, pg_catalog.count(*) as n from public.notificaciones n
            where n.creada_en >= v_ahora - interval '7 days' group by n.estado) e
    )
  );
end
$$;

-- Plataforma (§4.7, §5): cola, última corrida de cada job de pg_cron (estado y fin, en UTC), feriados cargados y
-- version_minima. El "último ping" no se registra en la base (ping es de solo lectura): lo muestra el workflow (2d).
create function public.admin_plataforma()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_ahora timestamptz := pg_catalog.now();
begin
  perform interno.admin_de_sesion();
  return pg_catalog.jsonb_build_object(
    'cola', (
      select pg_catalog.jsonb_build_object(
               'pendientes', pg_catalog.count(*) filter (where n.estado in ('pendiente', 'reintentar')),
               'enviando', pg_catalog.count(*) filter (where n.estado = 'enviando'),
               'pendiente_mas_vieja', pg_catalog.min(n.creada_en) filter (where n.estado in ('pendiente', 'reintentar')),
               'ultima_terminada', pg_catalog.max(n.terminada_en))
      from public.notificaciones n
    ),
    'jobs', (
      select coalesce(pg_catalog.jsonb_object_agg(j.jobname, pg_catalog.jsonb_build_object(
               'estado', d.status, 'fin', d.end_time)), '{}'::jsonb)
      from cron.job j
      left join lateral (
        select r.status, r.end_time from cron.job_run_details r
        where r.jobid = j.jobid order by r.start_time desc nulls last limit 1
      ) d on true
    ),
    'feriados', (
      select pg_catalog.jsonb_build_object(
               'cargados', pg_catalog.count(*),
               'ultimo', pg_catalog.max(f.fecha),
               'futuros', pg_catalog.count(*) filter (where f.fecha >= (v_ahora at time zone 'UTC')::date))
      from public.feriados f
    ),
    'version_minima', (select p.version_minima from interno.plataforma p where p.id)
  );
end
$$;

-- ---------- Suspender y reactivar ----------

-- Suspender (§4.7, §7.4): activo = false (el panel y el portal dejan de responder: profesional_actual_id y
-- acceso_portal exigen activo), desactiva todas las suscripciones del consultorio (del profesional y de sus pacientes)
-- y descarta los avisos pendientes; ninguna función encola avisos de un profesional inactivo (abrir_operacion y los
-- jobs exigen activo). Cerrar las sesiones de Auth lo hace la Edge Function de la Fase 3. Idempotente.
-- 22023 profesional_inexistente.
create function public.admin_suspender_profesional(p_profesional_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_admin uuid := interno.admin_de_sesion();
  v_activo boolean;
  v_suscripciones integer;
  v_avisos integer;
begin
  perform interno.bloquear_profesional(p_profesional_id);
  select p.activo into v_activo from public.profesionales p where p.id = p_profesional_id for update;
  if not found then
    raise exception using errcode = '22023', message = 'profesional_inexistente';
  end if;
  update public.profesionales p set activo = false where p.id = p_profesional_id and p.activo;
  update public.suscripciones_push s set activa = false where s.profesional_id = p_profesional_id and s.activa;
  get diagnostics v_suscripciones = row_count;
  update public.notificaciones n set estado = 'descartada', terminada_en = pg_catalog.now()
  where n.profesional_id = p_profesional_id and n.estado in ('pendiente', 'reintentar');
  get diagnostics v_avisos = row_count;

  insert into public.admin_log (admin_user_id, accion, entidad, entidad_id, detalle)
  values (v_admin, 'suspender_profesional', 'profesional', p_profesional_id, pg_catalog.jsonb_build_object(
    'ya_estaba_inactivo', not v_activo, 'suscripciones_desactivadas', v_suscripciones,
    'avisos_descartados', v_avisos));
  return pg_catalog.jsonb_build_object('estado', 'suspendido', 'suscripciones_desactivadas', v_suscripciones,
                                       'avisos_descartados', v_avisos);
end
$$;

-- Reactivar: activo = true. Un invitado (sin cuenta) no se reactiva: lo activa aceptar la invitación
-- (P0001 profesional_invitado). Las suscripciones quedan inactivas hasta que cada dispositivo vuelva a guardarla
-- (portal_guardar_suscripcion la reactiva). 22023 profesional_inexistente. Idempotente.
create function public.admin_reactivar_profesional(p_profesional_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_admin uuid := interno.admin_de_sesion();
  v_user uuid;
  v_activo boolean;
begin
  perform interno.bloquear_profesional(p_profesional_id);
  select p.user_id, p.activo into v_user, v_activo from public.profesionales p where p.id = p_profesional_id for update;
  if not found then
    raise exception using errcode = '22023', message = 'profesional_inexistente';
  end if;
  if v_user is null then
    raise exception using errcode = 'P0001', message = 'profesional_invitado';
  end if;
  update public.profesionales p set activo = true where p.id = p_profesional_id and not p.activo;
  insert into public.admin_log (admin_user_id, accion, entidad, entidad_id, detalle)
  values (v_admin, 'reactivar_profesional', 'profesional', p_profesional_id,
          pg_catalog.jsonb_build_object('ya_estaba_activo', v_activo));
  return pg_catalog.jsonb_build_object('estado', 'activo');
end
$$;

revoke execute on function public.admin_profesionales() from public, anon;
revoke execute on function public.admin_resumen_profesional(uuid) from public, anon;
revoke execute on function public.admin_dashboard() from public, anon;
revoke execute on function public.admin_plataforma() from public, anon;
revoke execute on function public.admin_suspender_profesional(uuid) from public, anon;
revoke execute on function public.admin_reactivar_profesional(uuid) from public, anon;
grant execute on function public.admin_profesionales() to authenticated;
grant execute on function public.admin_resumen_profesional(uuid) to authenticated;
grant execute on function public.admin_dashboard() to authenticated;
grant execute on function public.admin_plataforma() to authenticated;
grant execute on function public.admin_suspender_profesional(uuid) to authenticated;
grant execute on function public.admin_reactivar_profesional(uuid) to authenticated;
