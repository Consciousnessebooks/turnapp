-- Fase 2b-2 · Operaciones sobre turnos (ESPECIFICACION §3.5, §3.10, §3.14, §7.6).
-- Cada operación tiene un núcleo en interno con la fecha de referencia como parámetro (reloj simulado del backtesting,
-- §8.3) y una RPC en public, security definer, que en su primera línea toma el profesional de la sesión (activo, o
-- 42501), cuenta la llamada (interno.controlar_cuota) y llama al núcleo con now().
-- Todo núcleo empieza con interno.abrir_operacion (lock del consultorio y profesional activo) y rechaza con 42501
-- cualquier turno o paciente que no sea de ese consultorio (sin distinguir "no existe" de "es de otro").

-- Sesión extra (§3.5): turno suelto (origen 'extra', sin serie). Hereda honorario y duración del paciente (editables).
-- Si el resumen del mes de la extra ya salió (§3.11), avisa "Cambió tu turno".
create function interno.agregar_extra(
  p_profesional_id uuid,
  p_paciente_id uuid,
  p_fecha date,
  p_hora time,
  p_duracion_min smallint,
  p_honorario numeric,
  p_referencia timestamptz
)
returns uuid
language plpgsql
set search_path = ''
as $$
declare
  v_zona text := interno.abrir_operacion(p_profesional_id);
  v_activo boolean;
  v_honorario numeric;
  v_duracion smallint;
  v_inicio timestamptz;
  v_fin timestamptz;
  v_ajustado boolean;
  v_id uuid;
begin
  select pa.activo, coalesce(p_honorario, pa.honorario), coalesce(p_duracion_min, pa.duracion_min, pr.duracion_min)
    into v_activo, v_honorario, v_duracion
  from public.pacientes pa join public.profesionales pr on pr.id = pa.profesional_id
  where pa.id = p_paciente_id and pa.profesional_id = p_profesional_id;
  if not found then
    raise exception using errcode = '42501', message = 'sin_permiso';
  end if;
  if not v_activo then
    raise exception using errcode = 'P0001', message = 'paciente_inactivo';
  end if;
  if p_fecha is null or p_hora is null or v_duracion not between 10 and 240 then
    raise exception using errcode = '22023', message = 'datos_invalidos';
  end if;

  select i.inicio, i.ajustado_dst into v_inicio, v_ajustado from interno.instante_local(p_fecha, p_hora, v_zona) i;
  v_fin := v_inicio + pg_catalog.make_interval(mins => v_duracion);
  perform interno.validar_horario(p_profesional_id, v_inicio, v_fin, v_zona, null, p_referencia);

  insert into public.turnos (profesional_id, paciente_id, origen, inicio, fin, honorario, ajustado_dst)
  values (p_profesional_id, p_paciente_id, 'extra', v_inicio, v_fin, v_honorario, v_ajustado)
  returning id into v_id;
  perform interno.evento_turno(v_id, p_profesional_id, 'extra_creada', null);

  if exists (
    select 1 from public.notificaciones n
    where n.dedupe_key = 'resumen_mensual:' || p_paciente_id || ':' || pg_catalog.to_char(p_fecha, 'YYYY-MM')
  ) then
    perform interno.encolar_aviso(
      p_profesional_id, p_paciente_id, v_id, 'cambio', 'cambio:' || p_paciente_id || ':' || pg_catalog.gen_random_uuid(),
      'Cambió tu turno', 'Tenés un turno nuevo el ' || interno.texto_fecha_hora(v_inicio, v_zona) || '.', v_inicio
    );
  end if;
  return v_id;
end
$$;
revoke execute on function interno.agregar_extra(uuid, uuid, date, time, smallint, numeric, timestamptz)
  from public, anon, authenticated;

-- Mover una sesión (§3.1, §3.5): mismo turno con otro inicio y fin (misma duración). Conserva recurrencia_id y
-- fecha_ocurrencia (el generador nunca la recrea) y guarda en movido_desde el horario original. Aviso al paciente.
create function interno.mover_turno(
  p_profesional_id uuid,
  p_turno_id uuid,
  p_fecha date,
  p_hora time,
  p_referencia timestamptz
)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_zona text := interno.abrir_operacion(p_profesional_id);
  v_turno public.turnos%rowtype;
  v_inicio timestamptz;
  v_fin timestamptz;
  v_ajustado boolean;
  v_antes jsonb;
  v_cobertura text;
begin
  select t.* into v_turno from public.turnos t
  where t.id = p_turno_id and t.profesional_id = p_profesional_id
  for update;
  if not found then
    raise exception using errcode = '42501', message = 'sin_permiso';
  end if;
  if v_turno.estado <> 'confirmado' then
    raise exception using errcode = 'P0001', message = 'turno_no_confirmado';
  end if;
  if v_turno.inicio < p_referencia then
    raise exception using errcode = '22023', message = 'turno_pasado';
  end if;
  if p_fecha is null or p_hora is null then
    raise exception using errcode = '22023', message = 'datos_invalidos';
  end if;

  select i.inicio, i.ajustado_dst into v_inicio, v_ajustado from interno.instante_local(p_fecha, p_hora, v_zona) i;
  if v_inicio = v_turno.inicio then
    raise exception using errcode = '22023', message = 'mismo_horario';
  end if;
  v_fin := v_inicio + pg_catalog.make_interval(secs => extract(epoch from v_turno.fin - v_turno.inicio));
  perform interno.validar_horario(p_profesional_id, v_inicio, v_fin, v_zona, p_turno_id, p_referencia);

  v_antes := interno.foto_turno(p_turno_id);
  update public.turnos t
  set inicio = v_inicio, fin = v_fin, ajustado_dst = v_ajustado, movido_desde = coalesce(t.movido_desde, t.inicio)
  where t.id = p_turno_id;
  perform interno.evento_turno(p_turno_id, p_profesional_id, 'movido', v_antes);

  perform interno.encolar_aviso(
    p_profesional_id, v_turno.paciente_id, p_turno_id, 'cambio',
    'cambio:' || v_turno.paciente_id || ':' || pg_catalog.gen_random_uuid(),
    case when (v_inicio at time zone v_zona)::date = (v_turno.inicio at time zone v_zona)::date
         then 'Tu turno cambió de horario' else 'Tu turno cambió de día' end,
    'Tu turno del ' || interno.texto_fecha_hora(v_turno.inicio, v_zona) || ' pasa al '
      || interno.texto_fecha_hora(v_inicio, v_zona) || '.',
    least(v_turno.inicio, v_inicio)
  );
  v_cobertura := interno.aplicar_cobertura(
    p_profesional_id, v_turno.paciente_id, p_turno_id,
    'El turno del ' || interno.texto_fecha_hora(v_turno.inicio, v_zona) || ' pasó al '
      || interno.texto_fecha_hora(v_inicio, v_zona) || '.'
  );
  return pg_catalog.jsonb_build_object(
    'turno_id', p_turno_id, 'inicio', v_inicio, 'fin', v_fin, 'paciente_id', v_turno.paciente_id,
    'cobertura', v_cobertura
  );
end
$$;
revoke execute on function interno.mover_turno(uuid, uuid, date, time, timestamptz) from public, anon, authenticated;

-- Cancelar desde el profesional (§3.5, §3.14, §7.6): 'cancelado_profesional', aviso al paciente y cobertura.
create function interno.cancelar_turno(p_profesional_id uuid, p_turno_id uuid, p_referencia timestamptz)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_zona text := interno.abrir_operacion(p_profesional_id);
  v_turno public.turnos%rowtype;
  v_antes jsonb;
  v_cobertura text;
begin
  select t.* into v_turno from public.turnos t
  where t.id = p_turno_id and t.profesional_id = p_profesional_id
  for update;
  if not found then
    raise exception using errcode = '42501', message = 'sin_permiso';
  end if;
  if v_turno.estado <> 'confirmado' then
    raise exception using errcode = 'P0001', message = 'turno_no_confirmado';
  end if;
  if v_turno.inicio < p_referencia then
    raise exception using errcode = '22023', message = 'turno_pasado';
  end if;

  v_antes := interno.foto_turno(p_turno_id);
  update public.turnos t set estado = 'cancelado_profesional' where t.id = p_turno_id;
  perform interno.evento_turno(p_turno_id, p_profesional_id, 'cancelado_profesional', v_antes);

  perform interno.encolar_aviso(
    p_profesional_id, v_turno.paciente_id, p_turno_id, 'cancelacion_profesional',
    'cancelacion_profesional:' || p_turno_id, 'Turno cancelado',
    'Se canceló tu turno del ' || interno.texto_fecha_hora(v_turno.inicio, v_zona)
      || '. Te van a escribir para reprogramar.',
    v_turno.inicio
  );
  v_cobertura := interno.aplicar_cobertura(
    p_profesional_id, v_turno.paciente_id, p_turno_id,
    'Cancelaste el turno del ' || interno.texto_fecha_hora(v_turno.inicio, v_zona) || '.'
  );
  return pg_catalog.jsonb_build_object('turno_id', p_turno_id, 'paciente_id', v_turno.paciente_id, 'cobertura', v_cobertura);
end
$$;
revoke execute on function interno.cancelar_turno(uuid, uuid, timestamptz) from public, anon, authenticated;

-- Realizado o ausente (§3.14): solo turnos que ya empezaron; se puede corregir entre los dos. Sin aviso.
create function interno.marcar_asistencia(
  p_profesional_id uuid,
  p_turno_id uuid,
  p_estado text,
  p_referencia timestamptz
)
returns void
language plpgsql
set search_path = ''
as $$
declare
  v_turno public.turnos%rowtype;
  v_antes jsonb;
begin
  perform interno.abrir_operacion(p_profesional_id);
  select t.* into v_turno from public.turnos t
  where t.id = p_turno_id and t.profesional_id = p_profesional_id
  for update;
  if not found then
    raise exception using errcode = '42501', message = 'sin_permiso';
  end if;
  if p_estado is null or p_estado not in ('realizado', 'ausente') then
    raise exception using errcode = '22023', message = 'estado_invalido';
  end if;
  if v_turno.estado not in ('confirmado', 'realizado', 'ausente') then
    raise exception using errcode = 'P0001', message = 'turno_cancelado';
  end if;
  if v_turno.inicio > p_referencia then
    raise exception using errcode = '22023', message = 'turno_futuro';
  end if;
  if v_turno.estado = p_estado then
    return;
  end if;

  v_antes := interno.foto_turno(p_turno_id);
  update public.turnos t set estado = p_estado where t.id = p_turno_id;
  perform interno.evento_turno(p_turno_id, p_profesional_id, 'asistencia', v_antes);
end
$$;
revoke execute on function interno.marcar_asistencia(uuid, uuid, text, timestamptz) from public, anon, authenticated;

-- Honorario "a partir del [fecha]" (§3.10): el del paciente (lo copian los turnos que se generen) y el de sus turnos
-- confirmados que todavía no empezaron con fecha local >= p_desde. Los pasados y los cancelados quedan iguales.
-- p_desde va de hoy (en la zona del profesional) al horizonte: antes de hoy reescribiría el valor del día; más allá
-- todavía no hay turnos y el del paciente ya sería el nuevo. Es la única forma de cambiar pacientes.honorario: authenticated
-- no tiene UPDATE directo de esa columna (20261219100700).
-- Con p_avisar, aviso inmediato "Cambió tu turno"; si no, se comunica en el próximo resumen del día 25.
create function interno.cambiar_honorario(
  p_profesional_id uuid,
  p_paciente_id uuid,
  p_honorario numeric,
  p_desde date,
  p_avisar boolean,
  p_referencia timestamptz
)
returns integer
language plpgsql
set search_path = ''
as $$
declare
  v_zona text := interno.abrir_operacion(p_profesional_id);
  v_cambiados integer;
begin
  perform 1 from public.pacientes pa
  where pa.id = p_paciente_id and pa.profesional_id = p_profesional_id
  for update;
  if not found then
    raise exception using errcode = '42501', message = 'sin_permiso';
  end if;
  if p_honorario is null or p_honorario < 0 or p_desde is null then
    raise exception using errcode = '22023', message = 'datos_invalidos';
  end if;
  if p_desde < (p_referencia at time zone v_zona)::date then
    raise exception using errcode = '22023', message = 'fecha_pasada';
  end if;
  if p_desde > interno.horizonte_agenda(v_zona, p_referencia) then
    raise exception using errcode = '22023', message = 'fecha_fuera_de_horizonte';
  end if;

  update public.pacientes pa set honorario = p_honorario where pa.id = p_paciente_id;

  with antes as (
    select t.id, interno.foto_turno(t.id) as foto
    from public.turnos t
    where t.paciente_id = p_paciente_id and t.profesional_id = p_profesional_id
      and t.estado = 'confirmado' and t.inicio >= p_referencia
      and (t.inicio at time zone v_zona)::date >= p_desde
      and t.honorario <> p_honorario
    for update
  ),
  cambiados as (
    update public.turnos t set honorario = p_honorario
    from antes a where t.id = a.id
    returning t.id, a.foto
  )
  insert into public.turnos_eventos (turno_id, profesional_id, actor, evento, antes, despues)
  select c.id, p_profesional_id, 'profesional', 'honorario', c.foto,
         c.foto || pg_catalog.jsonb_build_object('honorario', p_honorario)
  from cambiados c;
  get diagnostics v_cambiados = row_count;

  if coalesce(p_avisar, false) then
    perform interno.encolar_aviso(
      p_profesional_id, p_paciente_id, null, 'cambio',
      'cambio:' || p_paciente_id || ':' || pg_catalog.gen_random_uuid(), 'Cambió tu turno',
      'Desde el ' || interno.texto_fecha(p_desde) || ', el turno es de ' || interno.texto_monto(p_honorario) || '.',
      p_referencia + pg_catalog.make_interval(hours => 168)
    );
  end if;
  return v_cambiados;
end
$$;
revoke execute on function interno.cambiar_honorario(uuid, uuid, numeric, date, boolean, timestamptz)
  from public, anon, authenticated;

-- ---------- RPC de public (lista cerrada en el test de catálogo) ----------

create function public.agregar_extra(
  p_paciente_id uuid,
  p_fecha date,
  p_hora time,
  p_duracion_min smallint default null,
  p_honorario numeric default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_profesional uuid := interno.profesional_de_sesion('agenda');
begin
  return interno.agregar_extra(v_profesional, p_paciente_id, p_fecha, p_hora, p_duracion_min, p_honorario, pg_catalog.now());
end
$$;

create function public.mover_turno(p_turno_id uuid, p_fecha date, p_hora time)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_profesional uuid := interno.profesional_de_sesion('agenda');
begin
  return interno.mover_turno(v_profesional, p_turno_id, p_fecha, p_hora, pg_catalog.now());
end
$$;

create function public.cancelar_turno(p_turno_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_profesional uuid := interno.profesional_de_sesion('agenda');
begin
  return interno.cancelar_turno(v_profesional, p_turno_id, pg_catalog.now());
end
$$;

create function public.marcar_asistencia(p_turno_id uuid, p_estado text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_profesional uuid := interno.profesional_de_sesion('agenda');
begin
  perform interno.marcar_asistencia(v_profesional, p_turno_id, p_estado, pg_catalog.now());
end
$$;

create function public.cambiar_honorario(
  p_paciente_id uuid,
  p_honorario numeric,
  p_desde date,
  p_avisar boolean default false
)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_profesional uuid := interno.profesional_de_sesion('agenda');
begin
  return interno.cambiar_honorario(v_profesional, p_paciente_id, p_honorario, p_desde, p_avisar, pg_catalog.now());
end
$$;

-- Límite de llamadas también para la RPC del generador de la 2b-1 (N-21). Misma firma y mismo comportamiento.
create or replace function public.generar_turnos(p_profesional_id uuid, p_hasta date default null)
returns table (creados integer, conflictos integer)
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_profesional_id is null or p_profesional_id is distinct from (select interno.profesional_actual_id()) then
    raise exception using errcode = '42501', message = 'sin_permiso';
  end if;
  perform interno.controlar_cuota(p_profesional_id, 'generar');
  return query
    select g.creados, g.conflictos
    from interno.generar_turnos_profesional(p_profesional_id, p_hasta, pg_catalog.now()) g;
end
$$;

revoke execute on function public.agregar_extra(uuid, date, time, smallint, numeric) from public, anon;
revoke execute on function public.mover_turno(uuid, date, time) from public, anon;
revoke execute on function public.cancelar_turno(uuid) from public, anon;
revoke execute on function public.marcar_asistencia(uuid, text) from public, anon;
revoke execute on function public.cambiar_honorario(uuid, numeric, date, boolean) from public, anon;
grant execute on function public.agregar_extra(uuid, date, time, smallint, numeric) to authenticated;
grant execute on function public.mover_turno(uuid, date, time) to authenticated;
grant execute on function public.cancelar_turno(uuid) to authenticated;
grant execute on function public.marcar_asistencia(uuid, text) to authenticated;
grant execute on function public.cambiar_honorario(uuid, numeric, date, boolean) to authenticated;
