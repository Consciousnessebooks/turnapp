-- Fase 2b-1 · Generador de turnos de las series (ESPECIFICACION §3.6, §3.9, §3.10, §3.14).
-- Núcleo en interno (solo el dueño lo ejecuta: el job y las funciones de la 2b-2); RPC en public para el profesional
-- sobre su propio consultorio. Fecha de referencia como parámetro del núcleo (reloj simulado, §8.3).

-- Serialización por consultorio (§3.6): toda función que crea, mueve o cancela turnos o bloqueos empieza con esto.
-- Lock de transacción: se libera en el commit o el rollback. Con null no bloquearía nada, así que se rechaza.
create function interno.bloquear_profesional(p_profesional_id uuid)
returns void
language plpgsql
set search_path = ''
as $$
begin
  if p_profesional_id is null then
    raise exception using errcode = '22004', message = 'profesional_nulo';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_profesional_id::text, 0));
end
$$;
revoke execute on function interno.bloquear_profesional(uuid) from public, anon, authenticated;

-- Genera los turnos de todas las series vigentes de un profesional activo, desde la fecha local de p_referencia
-- hasta p_hasta (como mucho el horizonte rodante; null = el horizonte).
-- Reglas:
--   * serializa con interno.bloquear_profesional, como toda función que crea, mueve o cancela turnos o bloqueos;
--   * solo profesional activo y pacientes activos;
--   * idempotente: no crea una ocurrencia que ya tiene turno, en cualquier estado (movido, cancelado, realizado...);
--   * saltea ocurrencias que ya empezaron (inicio < p_referencia) o que se superponen con un bloqueo;
--   * duración serie → paciente → profesional; honorario del paciente copiado al turno;
--   * inserta fila por fila: si el horario se superpone con un turno activo (chequeo previo con exists o, ante una
--     carrera, la exclusión), la ocurrencia queda en conflictos_agenda con una alerta al profesional;
--   * una ocurrencia con conflicto abierto no se reintenta (ni alerta de nuevo, ni entra sola si el horario se
--     libera): la decide el profesional. Al resolverlo, la 2b-2 deja un turno para esa ocurrencia (movido o
--     cancelado); si queda resuelto sin turno, la próxima corrida lo vuelve a intentar.
-- Quién gana un horario disputado: lo que ya está en la agenda (turnos de corridas anteriores, extras, movidos)
-- siempre gana. Entre ocurrencias nuevas de la misma corrida se inserta por fecha, después por hora_local y recién
-- después por alta de la serie (creada, id): gana la de hora más temprana del día y, a igual hora, la serie más
-- antigua. La que pierde queda registrada como conflicto.
create function interno.generar_turnos_profesional(
  p_profesional_id uuid,
  p_hasta date,
  p_referencia timestamptz,
  out creados integer,
  out conflictos integer
)
language plpgsql
set search_path = ''
as $$
declare
  v_zona text;
  v_duracion smallint;
  v_desde date;
  v_hasta date;
  v_inicio timestamptz;
  v_fin timestamptz;
  v_ajustado boolean;
  v_conflicto uuid;
  v_choca boolean;
  r record;
begin
  perform interno.bloquear_profesional(p_profesional_id);
  creados := 0;
  conflictos := 0;

  select p.zona_horaria, p.duracion_min into v_zona, v_duracion
  from public.profesionales p
  where p.id = p_profesional_id and p.activo;
  if not found or p_referencia is null then
    return;
  end if;

  v_desde := (p_referencia at time zone v_zona)::date;
  v_hasta := interno.horizonte_agenda(v_zona, p_referencia);
  if p_hasta is not null and p_hasta < v_hasta then
    v_hasta := p_hasta;
  end if;
  if v_hasta < v_desde then
    return;
  end if;

  for r in
    select s.id as recurrencia_id, s.paciente_id, s.hora_local, o.fecha,
           coalesce(s.duracion_min, pa.duracion_min, v_duracion) as duracion_min, pa.honorario
    from public.recurrencias s
    join public.pacientes pa on pa.id = s.paciente_id and pa.profesional_id = s.profesional_id
    cross join lateral interno.ocurrencias(
      s.tipo, s.dia_semana, s.ancla, s.intervalo_semanas, s.ordinal, s.semanas,
      s.vigente_desde, s.vigente_hasta, v_desde, v_hasta
    ) as o (fecha)
    where s.profesional_id = p_profesional_id
      and pa.activo
      and not exists (
        select 1 from public.turnos t where t.recurrencia_id = s.id and t.fecha_ocurrencia = o.fecha
      )
      and not exists (
        select 1 from public.conflictos_agenda c
        where c.recurrencia_id = s.id and c.fecha_ocurrencia = o.fecha and c.resuelto is null
      )
    order by o.fecha, s.hora_local, s.creada, s.id
  loop
    select i.inicio, i.ajustado_dst into v_inicio, v_ajustado
    from interno.instante_local(r.fecha, r.hora_local, v_zona) i;
    -- Duración en minutos: un intervalo de minutos sobre timestamptz es tiempo absoluto (no cambia con el DST).
    v_fin := v_inicio + pg_catalog.make_interval(mins => r.duracion_min);

    continue when v_inicio < p_referencia;
    continue when exists (
      select 1 from public.bloqueos b
      where b.profesional_id = p_profesional_id and b.inicio < v_fin and b.fin > v_inicio
    );

    -- Chequeo previo (mismo predicado que turnos_sin_solape): un choque no llega a fallar el insert.
    v_choca := exists (
      select 1 from public.turnos t
      where t.profesional_id = p_profesional_id
        and t.estado in ('confirmado', 'realizado', 'ausente')
        and t.inicio < v_fin and t.fin > v_inicio
    );
    if not v_choca then
      begin
        insert into public.turnos (
          profesional_id, paciente_id, recurrencia_id, fecha_ocurrencia, origen, inicio, fin, honorario, ajustado_dst
        ) values (
          p_profesional_id, r.paciente_id, r.recurrencia_id, r.fecha, 'serie', v_inicio, v_fin, r.honorario, v_ajustado
        );
        creados := creados + 1;
      exception when exclusion_violation then
        -- Red ante carreras con escrituras que no tomaron el lock del profesional.
        v_choca := true;
      end;
    end if;

    if v_choca then
      v_conflicto := null;
      -- El on conflict es sobre el índice de conflictos abiertos (no sobre la exclusión de turnos): solo evita
      -- duplicar el registro si dos caminos llegan a la misma ocurrencia.
      insert into public.conflictos_agenda (profesional_id, paciente_id, recurrencia_id, fecha_ocurrencia, motivo)
      values (p_profesional_id, r.paciente_id, r.recurrencia_id, r.fecha, 'choque_horario')
      on conflict (recurrencia_id, fecha_ocurrencia) where recurrencia_id is not null and resuelto is null
      do nothing
      returning id into v_conflicto;
      if v_conflicto is not null then
        conflictos := conflictos + 1;
        -- Sin nombres ni datos clínicos: el detalle del paciente se ve en la app, con RLS.
        insert into public.alertas (profesional_id, paciente_id, tipo, titulo, detalle)
        values (
          p_profesional_id, r.paciente_id, 'conflicto', 'Una sesión no se pudo agendar',
          pg_catalog.format(
            'La sesión del %s a las %s choca con otro turno. Elegí otro horario para esa fecha.',
            pg_catalog.to_char(r.fecha, 'DD/MM/YYYY'), pg_catalog.to_char(r.hora_local, 'HH24:MI')
          )
        );
      end if;
    end if;
  end loop;
end
$$;
revoke execute on function interno.generar_turnos_profesional(uuid, date, timestamptz) from public, anon, authenticated;

-- RPC del profesional: genera su propia agenda hasta p_hasta (como mucho el horizonte; null = el horizonte).
-- Pertenencia en la primera línea: solo el profesional activo de la sesión y solo su consultorio (42501).
create function public.generar_turnos(p_profesional_id uuid, p_hasta date default null)
returns table (creados integer, conflictos integer)
language plpgsql
security definer
set search_path = ''
as $$
begin
  if p_profesional_id is null or p_profesional_id is distinct from (select interno.profesional_actual_id()) then
    raise exception using errcode = '42501', message = 'sin_permiso';
  end if;
  return query
    select g.creados, g.conflictos
    from interno.generar_turnos_profesional(p_profesional_id, p_hasta, pg_catalog.now()) g;
end
$$;
revoke execute on function public.generar_turnos(uuid, date) from public, anon;
grant execute on function public.generar_turnos(uuid, date) to authenticated;
