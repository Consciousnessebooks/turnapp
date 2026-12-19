-- Fase 2b-2 · Bloqueos de día, franja y rango (ESPECIFICACION §3.9, §4.8, §7.6; regla 6).
-- Vista previa sin efectos y creación con el lock: cancela los turnos afectados como 'cancelado_bloqueo', encola un aviso
-- por paciente con el mensaje editable y aplica la regla de cobertura. El generador ya saltea lo que cae en un bloqueo
-- (2b-1) y un turno cancelado conserva su ocurrencia, así que nada se regenera adentro.

-- Instantes de un bloqueo en la zona del profesional:
--   'dia'    → de las 00:00 de p_desde a las 00:00 del día siguiente;
--   'franja' → p_desde de p_hora_desde a p_hora_hasta;
--   'rango'  → de las 00:00 de p_desde a las 00:00 del día siguiente a p_hasta (como mucho un año).
create function interno.rango_bloqueo(
  p_zona text,
  p_tipo text,
  p_desde date,
  p_hasta date,
  p_hora_desde time,
  p_hora_hasta time,
  out inicio timestamptz,
  out fin timestamptz
)
language plpgsql
stable
set search_path = ''
as $$
declare
  v_desde time := case p_tipo when 'franja' then p_hora_desde else '00:00' end;
  v_hasta_fecha date := case p_tipo when 'dia' then p_desde + 1 when 'rango' then p_hasta + 1 else p_desde end;
  v_hasta time := case p_tipo when 'franja' then p_hora_hasta else '00:00' end;
begin
  if p_desde is null or p_tipo is null or p_tipo not in ('dia', 'franja', 'rango')
     or (p_tipo = 'franja' and (p_hora_desde is null or p_hora_hasta is null or p_hora_hasta <= p_hora_desde))
     or (p_tipo = 'rango' and (p_hasta is null or p_hasta < p_desde or p_hasta - p_desde > 366)) then
    raise exception using errcode = '22023', message = 'bloqueo_invalido';
  end if;
  select i.inicio into inicio from interno.instante_local(p_desde, v_desde, p_zona) i;
  select i.inicio into fin from interno.instante_local(v_hasta_fecha, v_hasta, p_zona) i;
end
$$;
revoke execute on function interno.rango_bloqueo(text, text, date, date, time, time) from public, anon, authenticated;

-- Vista previa (§3.9): turnos confirmados que todavía no empezaron y se superponen con el bloqueo, con el estado del
-- canal de cada paciente (§7.6). Solo lectura: no toma el lock ni escribe nada.
create function interno.vista_previa_bloqueo(
  p_profesional_id uuid,
  p_tipo text,
  p_desde date,
  p_hasta date,
  p_hora_desde time,
  p_hora_hasta time,
  p_referencia timestamptz
)
returns table (turno_id uuid, paciente_id uuid, inicio timestamptz, fin timestamptz, cobertura text)
language plpgsql
stable
set search_path = ''
as $$
declare
  v_zona text;
  v_rango record;
begin
  select p.zona_horaria into v_zona from public.profesionales p where p.id = p_profesional_id and p.activo;
  if not found then
    raise exception using errcode = '42501', message = 'sin_permiso';
  end if;
  select r.inicio, r.fin into v_rango
  from interno.rango_bloqueo(v_zona, p_tipo, p_desde, p_hasta, p_hora_desde, p_hora_hasta) r;
  return query
    select t.id, t.paciente_id, t.inicio, t.fin, interno.estado_cobertura(p_profesional_id, t.paciente_id)
    from public.turnos t
    where t.profesional_id = p_profesional_id and t.estado = 'confirmado'
      and t.inicio >= p_referencia and t.inicio < v_rango.fin and t.fin > v_rango.inicio
    order by t.inicio;
end
$$;
revoke execute on function interno.vista_previa_bloqueo(uuid, text, date, date, time, time, timestamptz)
  from public, anon, authenticated;

-- Rango de fechas corto para el texto por defecto (§4.8): "El 2 de enero", "Del 2 al 15 de enero",
-- "Del 28 de diciembre al 8 de enero". Con él, el aviso por defecto entra siempre en 120 caracteres.
create function interno.texto_rango_fechas(p_desde date, p_hasta date)
returns text
language sql
immutable
set search_path = ''
as $$
  with m (meses) as (
    select array['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre',
                 'noviembre', 'diciembre']
  )
  select case
    when p_desde = p_hasta
      then 'El ' || extract(day from p_desde)::integer::text || ' de ' || m.meses[extract(month from p_desde)::integer]
    when pg_catalog.date_trunc('month', p_desde) = pg_catalog.date_trunc('month', p_hasta)
      then 'Del ' || extract(day from p_desde)::integer::text || ' al ' || extract(day from p_hasta)::integer::text
           || ' de ' || m.meses[extract(month from p_hasta)::integer]
    else 'Del ' || extract(day from p_desde)::integer::text || ' de ' || m.meses[extract(month from p_desde)::integer]
         || ' al ' || extract(day from p_hasta)::integer::text || ' de ' || m.meses[extract(month from p_hasta)::integer]
  end
  from m
$$;
revoke execute on function interno.texto_rango_fechas(date, date) from public, anon, authenticated;

-- "Mensaje para tus pacientes" (§3.9) sin lo que un aviso no puede llevar (§4.8, CLAUDE.md regla 12): palabras de la
-- especialidad o del tratamiento, títulos ("Lic.", "Dra.", "Dr.") y el nombre, apellido, consultorio o especialidad del
-- propio profesional (como palabras completas, sin distinguir mayúsculas). Rechaza con 22023 mensaje_no_permitido.
create function interno.validar_mensaje_bloqueo(p_profesional_id uuid, p_mensaje text)
returns void
language plpgsql
stable
set search_path = ''
as $$
declare
  v_dato text;
begin
  if p_mensaje is null then
    return;
  end if;
  if pg_catalog.length(pg_catalog.btrim(p_mensaje)) = 0
     or p_mensaje ~* ('(terapia|terapeuta|tratamiento|\mconsultas?\M|psic[oó]log|psiquiatr|sesi[oó]n|diagn[oó]stic'
                      || '|especialidad|\mlic\.|\mlicenciad[oa]s?\M|\mdra?\.|\mdoctora?\M)') then
    raise exception using errcode = '22023', message = 'mensaje_no_permitido';
  end if;
  for v_dato in
    select d from public.profesionales p
    cross join lateral (values (p.nombre), (p.apellido), (p.nombre_consultorio), (p.especialidad)) as x (d)
    where p.id = p_profesional_id and pg_catalog.length(pg_catalog.btrim(x.d)) >= 2
  loop
    if p_mensaje ~* ('\m' || pg_catalog.regexp_replace(pg_catalog.btrim(v_dato), '([^[:alnum:] ])', '\\\1', 'g')
                     || '\M') then
      raise exception using errcode = '22023', message = 'mensaje_no_permitido';
    end if;
  end loop;
end
$$;
revoke execute on function interno.validar_mensaje_bloqueo(uuid, text) from public, anon, authenticated;

-- Próxima sesión de un paciente desde p_desde ({proxima}): el primer turno confirmado o, si es antes, la primera
-- ocurrencia de sus series vigentes que todavía no tiene turno (más allá del horizonte, por ejemplo). Saltea las
-- ocurrencias con conflicto abierto, las que caen en un bloqueo y las que se superponen con un turno activo, como haría
-- el generador. Busca hasta 400 días. null = no hay.
create function interno.proxima_sesion(p_profesional_id uuid, p_paciente_id uuid, p_desde timestamptz, p_zona text)
returns timestamptz
language sql
stable
set search_path = ''
as $$
  select pg_catalog.min(x.inicio)
  from (
    select t.inicio from public.turnos t
    where t.paciente_id = p_paciente_id and t.profesional_id = p_profesional_id
      and t.estado = 'confirmado' and t.inicio >= p_desde
    union all
    select c.inicio
    from public.recurrencias s
    join public.pacientes pa on pa.id = s.paciente_id and pa.profesional_id = s.profesional_id
    join public.profesionales pr on pr.id = s.profesional_id
    cross join lateral interno.ocurrencias(
      s.tipo, s.dia_semana, s.ancla, s.intervalo_semanas, s.ordinal, s.semanas, s.vigente_desde, s.vigente_hasta,
      (p_desde at time zone p_zona)::date, (p_desde at time zone p_zona)::date + 400
    ) as o (fecha)
    cross join lateral interno.instante_local(o.fecha, s.hora_local, p_zona) as i
    cross join lateral (
      select i.inicio,
             i.inicio + pg_catalog.make_interval(mins => coalesce(s.duracion_min, pa.duracion_min, pr.duracion_min)) as fin
    ) as c
    where s.paciente_id = p_paciente_id and s.profesional_id = p_profesional_id and pa.activo
      and c.inicio >= p_desde
      and not exists (select 1 from public.turnos t where t.recurrencia_id = s.id and t.fecha_ocurrencia = o.fecha)
      and not exists (
        select 1 from public.conflictos_agenda k
        where k.recurrencia_id = s.id and k.fecha_ocurrencia = o.fecha and k.resuelto is null
      )
      and not exists (
        select 1 from public.bloqueos b
        where b.profesional_id = p_profesional_id and b.inicio < c.fin and b.fin > c.inicio
      )
      and not exists (
        select 1 from public.turnos t
        where t.profesional_id = p_profesional_id and t.estado in ('confirmado', 'realizado', 'ausente')
          and t.inicio < c.fin and t.fin > c.inicio
      )
  ) x
$$;
revoke execute on function interno.proxima_sesion(uuid, uuid, timestamptz, text) from public, anon, authenticated;

-- Crea el bloqueo. p_mensaje es el "Mensaje para tus pacientes" (editable): admite {turno} (el primer turno cancelado
-- del paciente), {proxima} (su próxima sesión después del bloqueo, interno.proxima_sesion), {desde} y {hasta}.
-- Sin mensaje, el texto de §4.8 con fechas cortas, que siempre entra en 120 caracteres.
-- Un mensaje propio que, con los reemplazos de algún paciente, pasa de 120 caracteres rechaza el bloqueo entero con
-- 22023 mensaje_largo (DETAIL con el largo): el profesional lo escribió y prometió algo a sus pacientes, así que no se
-- recorta ni se cambia en silencio; lo acorta y vuelve a guardar. Rechaza palabras prohibidas (validar_mensaje_bloqueo).
-- Marca resueltos los conflictos abiertos de ocurrencias que caen dentro del bloqueo (ya no hay que decidirlas).
-- Devuelve {bloqueo_id, conflictos_resueltos, afectados: [{paciente_id, turnos, cobertura}]}.
create function interno.crear_bloqueo(
  p_profesional_id uuid,
  p_tipo text,
  p_desde date,
  p_hasta date,
  p_hora_desde time,
  p_hora_hasta time,
  p_mensaje text,
  p_referencia timestamptz
)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_zona text := interno.abrir_operacion(p_profesional_id);
  v_inicio timestamptz;
  v_fin timestamptz;
  v_bloqueo uuid;
  v_hasta date := case p_tipo when 'rango' then p_hasta else p_desde end;
  v_afectados jsonb := '[]'::jsonb;
  v_cancelados uuid[] := '{}'::uuid[];
  v_proxima timestamptz;
  v_conflictos integer;
  v_cuerpo text;
  v_antes jsonb;
  t record;
  p record;
begin
  perform interno.validar_mensaje_bloqueo(p_profesional_id, p_mensaje);
  select r.inicio, r.fin into v_inicio, v_fin
  from interno.rango_bloqueo(v_zona, p_tipo, p_desde, p_hasta, p_hora_desde, p_hora_hasta) r;
  if v_fin <= p_referencia then
    raise exception using errcode = '22023', message = 'fecha_pasada';
  end if;

  insert into public.bloqueos (profesional_id, tipo, inicio, fin, mensaje)
  values (p_profesional_id, p_tipo, v_inicio, v_fin, p_mensaje)
  returning id into v_bloqueo;

  update public.conflictos_agenda k set resuelto = p_referencia
  where k.id in (
    select c.id
    from public.conflictos_agenda c
    join public.recurrencias r on r.id = c.recurrencia_id
    join public.pacientes pa on pa.id = r.paciente_id and pa.profesional_id = r.profesional_id
    join public.profesionales pr on pr.id = r.profesional_id
    cross join lateral interno.instante_local(c.fecha_ocurrencia, r.hora_local, v_zona) as i
    where c.profesional_id = p_profesional_id and c.resuelto is null
      and i.inicio < v_fin
      and i.inicio + pg_catalog.make_interval(mins => coalesce(r.duracion_min, pa.duracion_min, pr.duracion_min))
          > v_inicio
  );
  get diagnostics v_conflictos = row_count;

  for t in
    select x.id from public.turnos x
    where x.profesional_id = p_profesional_id and x.estado = 'confirmado'
      and x.inicio >= p_referencia and x.inicio < v_fin and x.fin > v_inicio
    order by x.inicio
    for update
  loop
    v_antes := interno.foto_turno(t.id);
    update public.turnos x set estado = 'cancelado_bloqueo' where x.id = t.id;
    perform interno.evento_turno(t.id, p_profesional_id, 'cancelado_bloqueo', v_antes);
    v_cancelados := v_cancelados || t.id;
  end loop;

  for p in
    select e.turno_id as primer_turno, e.paciente_id, e.inicio, e.turnos
    from (
      select x.id as turno_id, x.paciente_id, x.inicio,
             pg_catalog.count(*) over (partition by x.paciente_id) as turnos,
             pg_catalog.row_number() over (partition by x.paciente_id order by x.inicio) as orden
      from public.turnos x
      where x.id = any (v_cancelados)
    ) e
    where e.orden = 1
    order by e.inicio
  loop
    v_proxima := interno.proxima_sesion(p_profesional_id, p.paciente_id, v_fin, v_zona);

    v_cuerpo := coalesce(
      p_mensaje,
      case when p_tipo = 'rango'
        then interno.texto_rango_fechas(p_desde, v_hasta) || ' no hay turnos.'
        else 'Se canceló tu turno del {turno}.' end
      || case when v_proxima is not null then ' Retomamos el {proxima}.' else '' end
    );
    v_cuerpo := pg_catalog.replace(v_cuerpo, '{turno}', interno.texto_fecha_hora(p.inicio, v_zona));
    v_cuerpo := pg_catalog.replace(v_cuerpo, '{proxima}',
      coalesce(interno.texto_fecha_hora(v_proxima, v_zona), 'próximo turno que acordemos'));
    v_cuerpo := pg_catalog.replace(v_cuerpo, '{desde}', interno.texto_fecha(p_desde));
    v_cuerpo := pg_catalog.replace(v_cuerpo, '{hasta}', interno.texto_fecha(v_hasta));
    if p_mensaje is not null and pg_catalog.length(v_cuerpo) > 120 then
      raise exception using errcode = '22023', message = 'mensaje_largo',
        detail = pg_catalog.format('El mensaje queda en %s caracteres y el máximo es 120.', pg_catalog.length(v_cuerpo));
    end if;

    perform interno.encolar_aviso(
      p_profesional_id, p.paciente_id, p.primer_turno, 'bloqueo', 'bloqueo:' || v_bloqueo || ':' || p.paciente_id,
      case when p_tipo = 'rango' then 'No hay turnos esos días' else 'Turno cancelado' end,
      v_cuerpo, p.inicio
    );
    v_afectados := v_afectados || pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
      'paciente_id', p.paciente_id, 'turnos', p.turnos,
      'cobertura', interno.aplicar_cobertura(
        p_profesional_id, p.paciente_id, p.primer_turno,
        'Bloqueaste un horario con el turno del ' || interno.texto_fecha_hora(p.inicio, v_zona) || '.'
      )
    ));
  end loop;

  return pg_catalog.jsonb_build_object(
    'bloqueo_id', v_bloqueo, 'conflictos_resueltos', v_conflictos, 'afectados', v_afectados
  );
end
$$;
revoke execute on function interno.crear_bloqueo(uuid, text, date, date, time, time, text, timestamptz)
  from public, anon, authenticated;

-- ---------- RPC de public ----------

create function public.vista_previa_bloqueo(
  p_tipo text,
  p_desde date,
  p_hasta date default null,
  p_hora_desde time default null,
  p_hora_hasta time default null
)
returns table (turno_id uuid, paciente_id uuid, inicio timestamptz, fin timestamptz, cobertura text)
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_profesional uuid := interno.profesional_de_sesion('lectura');
begin
  return query
    select v.turno_id, v.paciente_id, v.inicio, v.fin, v.cobertura
    from interno.vista_previa_bloqueo(
      v_profesional, p_tipo, p_desde, p_hasta, p_hora_desde, p_hora_hasta, pg_catalog.now()
    ) v;
end
$$;

create function public.crear_bloqueo(
  p_tipo text,
  p_desde date,
  p_hasta date default null,
  p_hora_desde time default null,
  p_hora_hasta time default null,
  p_mensaje text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_profesional uuid := interno.profesional_de_sesion('agenda');
begin
  return interno.crear_bloqueo(
    v_profesional, p_tipo, p_desde, p_hasta, p_hora_desde, p_hora_hasta, p_mensaje, pg_catalog.now()
  );
end
$$;

revoke execute on function public.vista_previa_bloqueo(text, date, date, time, time) from public, anon;
revoke execute on function public.crear_bloqueo(text, date, date, time, time, text) from public, anon;
grant execute on function public.vista_previa_bloqueo(text, date, date, time, time) to authenticated;
grant execute on function public.crear_bloqueo(text, date, date, time, time, text) to authenticated;
