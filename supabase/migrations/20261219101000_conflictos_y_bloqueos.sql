-- Fase 2b-2b · Resolver un conflicto a mano y borrar un bloqueo (ESPECIFICACION §3.5, §3.6, §3.9; N-21, N-22).
-- Mismo patrón que la 2b-2: núcleo en interno con la fecha de referencia y RPC security definer en public.

-- Resolver un conflicto abierto de una serie (§3.6: ninguna sesión se pierde en silencio; la decide el profesional):
--   'descartar' → deja un turno 'cancelado_profesional' en el horario del patrón para esa ocurrencia, así el generador
--                 no la vuelve a intentar (N-21: resuelto sin turno se reintenta). Sin aviso: esa sesión nunca se le
--                 confirmó al paciente. Ese turno no es una cancelación real: lo marca su evento
--                 'conflicto_descartado' (turnos_eventos es solo inserción). El portal y las métricas lo excluyen con
--                   not exists (select 1 from public.turnos_eventos e
--                               where e.turno_id = t.id and e.profesional_id = t.profesional_id
--                                 and e.evento = 'conflicto_descartado')
--   'mover'     → agenda la ocurrencia en p_fecha/p_hora (choques, bloqueos y fecha pasada como en mover_turno), con
--                 movido_desde = el horario del patrón, aviso "Tu turno cambió de día" y regla de cobertura.
-- Las dos marcan el conflicto resuelto. Un conflicto ya resuelto: P0001 conflicto_resuelto.
create function interno.resolver_conflicto(
  p_profesional_id uuid,
  p_conflicto_id uuid,
  p_accion text,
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
  v_c record;
  v_original timestamptz;
  v_inicio timestamptz;
  v_fin timestamptz;
  v_ajustado boolean;
  v_turno uuid;
  v_cobertura text;
begin
  select c.id, c.paciente_id, c.recurrencia_id, c.fecha_ocurrencia, c.resuelto, r.hora_local, pa.activo, pa.honorario,
         coalesce(r.duracion_min, pa.duracion_min, pr.duracion_min) as duracion
    into v_c
  from public.conflictos_agenda c
  join public.recurrencias r on r.id = c.recurrencia_id
  join public.pacientes pa on pa.id = c.paciente_id and pa.profesional_id = c.profesional_id
  join public.profesionales pr on pr.id = c.profesional_id
  where c.id = p_conflicto_id and c.profesional_id = p_profesional_id
  for update of c;
  if not found then
    raise exception using errcode = '42501', message = 'sin_permiso';
  end if;
  if v_c.resuelto is not null then
    raise exception using errcode = 'P0001', message = 'conflicto_resuelto';
  end if;
  if p_accion is null or p_accion not in ('descartar', 'mover') then
    raise exception using errcode = '22023', message = 'accion_invalida';
  end if;
  if exists (select 1 from public.turnos t
             where t.recurrencia_id = v_c.recurrencia_id and t.fecha_ocurrencia = v_c.fecha_ocurrencia) then
    raise exception using errcode = 'P0001', message = 'ocurrencia_con_turno';
  end if;
  select i.inicio into v_original from interno.instante_local(v_c.fecha_ocurrencia, v_c.hora_local, v_zona) i;

  if p_accion = 'descartar' then
    insert into public.turnos (
      profesional_id, paciente_id, recurrencia_id, fecha_ocurrencia, origen, inicio, fin, estado, honorario
    ) values (
      p_profesional_id, v_c.paciente_id, v_c.recurrencia_id, v_c.fecha_ocurrencia, 'serie', v_original,
      v_original + pg_catalog.make_interval(mins => v_c.duracion), 'cancelado_profesional', v_c.honorario
    )
    returning id into v_turno;
    perform interno.evento_turno(v_turno, p_profesional_id, 'conflicto_descartado', null);
  else
    if not v_c.activo then
      raise exception using errcode = 'P0001', message = 'paciente_inactivo';
    end if;
    if p_fecha is null or p_hora is null then
      raise exception using errcode = '22023', message = 'datos_invalidos';
    end if;
    select i.inicio, i.ajustado_dst into v_inicio, v_ajustado from interno.instante_local(p_fecha, p_hora, v_zona) i;
    v_fin := v_inicio + pg_catalog.make_interval(mins => v_c.duracion);
    perform interno.validar_horario(p_profesional_id, v_inicio, v_fin, v_zona, null, p_referencia);
    insert into public.turnos (
      profesional_id, paciente_id, recurrencia_id, fecha_ocurrencia, origen, inicio, fin, honorario, movido_desde,
      ajustado_dst
    ) values (
      p_profesional_id, v_c.paciente_id, v_c.recurrencia_id, v_c.fecha_ocurrencia, 'serie', v_inicio, v_fin,
      v_c.honorario, v_original, v_ajustado
    )
    returning id into v_turno;
    perform interno.evento_turno(v_turno, p_profesional_id, 'conflicto_movido', null);
    perform interno.encolar_aviso(
      p_profesional_id, v_c.paciente_id, v_turno, 'cambio',
      'cambio:' || v_c.paciente_id || ':' || pg_catalog.gen_random_uuid(),
      case when (v_inicio at time zone v_zona)::date = v_c.fecha_ocurrencia
           then 'Tu turno cambió de horario' else 'Tu turno cambió de día' end,
      'Tu turno del ' || interno.texto_fecha_hora(v_original, v_zona) || ' pasa al '
        || interno.texto_fecha_hora(v_inicio, v_zona) || '.',
      -- Vence cuando empieza el turno nuevo (un conflicto de fecha pasada movido al futuro no nace vencido).
      v_inicio
    );
    v_cobertura := interno.aplicar_cobertura(
      p_profesional_id, v_c.paciente_id, v_turno,
      'El turno del ' || interno.texto_fecha_hora(v_original, v_zona) || ' pasó al '
        || interno.texto_fecha_hora(v_inicio, v_zona) || '.'
    );
  end if;

  update public.conflictos_agenda c set resuelto = p_referencia where c.id = p_conflicto_id;
  return pg_catalog.jsonb_build_object('turno_id', v_turno, 'accion', p_accion, 'cobertura', v_cobertura);
end
$$;
revoke execute on function interno.resolver_conflicto(uuid, uuid, text, date, time, timestamptz)
  from public, anon, authenticated;

-- Borrar un bloqueo que todavía no empezó (§3.9). Los turnos que ese bloqueo canceló quedan cancelados (N-23): el
-- paciente ya recibió el aviso de cancelación y revivirlos sin avisarle rompería la regla de cobertura (§7.6); si el
-- profesional quiere recuperar uno, lo agenda como extra o lo mueve. El generador corre enseguida y crea las ocurrencias
-- que caían en el bloqueo y todavía no tienen turno (las que estaban más allá del horizonte, o cuyo conflicto se
-- resolvió al bloquear). Esos turnos nuevos nunca aparecen en silencio: por cada paciente con turnos nuevos confirmados
-- dentro de [inicio, fin) del bloqueo, UN aviso "Cambió tu turno" con la primera fecha nueva (sin datos clínicos) y la
-- regla de cobertura; cada turno nuevo lleva el evento 'bloqueo_borrado' (quién y cuándo, en turnos_eventos).
-- Devuelve {bloqueo_id, turnos_cancelados (los que ESTE bloqueo canceló y siguen cancelados), creados, conflictos,
-- pacientes_avisados}.
create function interno.borrar_bloqueo(p_profesional_id uuid, p_bloqueo_id uuid, p_referencia timestamptz)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_zona text := interno.abrir_operacion(p_profesional_id);
  v_inicio timestamptz;
  v_fin timestamptz;
  v_previos uuid[];
  v_cancelados integer;
  v_avisados integer := 0;
  v_generados record;
  v_turno uuid;
  p record;
begin
  select b.inicio, b.fin into v_inicio, v_fin from public.bloqueos b
  where b.id = p_bloqueo_id and b.profesional_id = p_profesional_id
  for update;
  if not found then
    raise exception using errcode = '42501', message = 'sin_permiso';
  end if;
  if v_inicio <= p_referencia then
    raise exception using errcode = '22023', message = 'bloqueo_empezado';
  end if;

  select pg_catalog.count(*) into v_cancelados
  from public.turnos t
  where t.profesional_id = p_profesional_id and t.estado = 'cancelado_bloqueo'
    and t.inicio < v_fin and t.fin > v_inicio
    and exists (select 1 from public.turnos_eventos e
                where e.turno_id = t.id and e.profesional_id = t.profesional_id and e.evento = 'cancelado_bloqueo'
                  and e.despues ->> 'bloqueo_id' = p_bloqueo_id::text);
  select coalesce(pg_catalog.array_agg(t.id), '{}'::uuid[]) into v_previos
  from public.turnos t
  where t.profesional_id = p_profesional_id and t.inicio < v_fin and t.fin > v_inicio;

  delete from public.bloqueos b where b.id = p_bloqueo_id;
  select g.creados, g.conflictos into v_generados
  from interno.generar_turnos_profesional(p_profesional_id, null, p_referencia) g;

  for p in
    select t.paciente_id, pg_catalog.min(t.inicio) as inicio,
           (pg_catalog.array_agg(t.id order by t.inicio))[1] as primer_turno,
           pg_catalog.array_agg(t.id order by t.inicio) as turnos
    from public.turnos t
    where t.profesional_id = p_profesional_id and t.estado = 'confirmado'
      and t.inicio < v_fin and t.fin > v_inicio and not (t.id = any (v_previos))
    group by t.paciente_id
    order by 2
  loop
    foreach v_turno in array p.turnos loop
      perform interno.evento_turno(v_turno, p_profesional_id, 'bloqueo_borrado', null);
    end loop;
    perform interno.encolar_aviso(
      p_profesional_id, p.paciente_id, p.primer_turno, 'cambio',
      'cambio:' || p.paciente_id || ':' || pg_catalog.gen_random_uuid(),
      'Cambió tu turno',
      'Tenés turno el ' || interno.texto_fecha_hora(p.inicio, v_zona) || '. Tocá para ver tus fechas.',
      p.inicio
    );
    perform interno.aplicar_cobertura(
      p_profesional_id, p.paciente_id, p.primer_turno,
      'Borraste un bloqueo: vuelve a tener turno el ' || interno.texto_fecha_hora(p.inicio, v_zona) || '.'
    );
    v_avisados := v_avisados + 1;
  end loop;

  return pg_catalog.jsonb_build_object(
    'bloqueo_id', p_bloqueo_id, 'turnos_cancelados', v_cancelados,
    'creados', v_generados.creados, 'conflictos', v_generados.conflictos, 'pacientes_avisados', v_avisados
  );
end
$$;
revoke execute on function interno.borrar_bloqueo(uuid, uuid, timestamptz) from public, anon, authenticated;

-- ---------- RPC de public ----------

create function public.resolver_conflicto(
  p_conflicto_id uuid,
  p_accion text,
  p_fecha date default null,
  p_hora time default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_profesional uuid := interno.profesional_de_sesion('agenda');
begin
  return interno.resolver_conflicto(v_profesional, p_conflicto_id, p_accion, p_fecha, p_hora, pg_catalog.now());
end
$$;

create function public.borrar_bloqueo(p_bloqueo_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_profesional uuid := interno.profesional_de_sesion('agenda');
begin
  return interno.borrar_bloqueo(v_profesional, p_bloqueo_id, pg_catalog.now());
end
$$;

revoke execute on function public.resolver_conflicto(uuid, text, date, time) from public, anon;
revoke execute on function public.borrar_bloqueo(uuid) from public, anon;
grant execute on function public.resolver_conflicto(uuid, text, date, time) to authenticated;
grant execute on function public.borrar_bloqueo(uuid) to authenticated;
