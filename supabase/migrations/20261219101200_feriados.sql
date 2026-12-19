-- Fase 2b-3 · Feriados con pregunta (ESPECIFICACION §3.8, §7.5, §7.6). Usa feriados, respuestas_feriado y la
-- configuración feriados_modo ('preguntar' por defecto | 'no_atiendo' = "No atiendo nunca") y feriados_no_laborables
-- (false por defecto) de profesionales, que ya existen desde la 2a. Las fechas reales se cargan en otra migración.
-- Nunca se cancela en silencio: un feriado solo cancela turnos por "No atiendo" o por el modo automático, y siempre
-- con el bloqueo de día completo de crear_bloqueo (aviso a cada paciente y regla de cobertura).

-- Expandir (N-24): solo una fecha verificada en la fuente oficial puede cancelar turnos sin preguntar (modo
-- automático). Por defecto false: una fecha calculada (Carnaval, Semana Santa, trasladables) se pregunta.
alter table public.feriados add column verificado boolean not null default false;

-- El feriado cuenta para ese profesional: los no_laborables solo si los activó. null = no es feriado para él.
create function interno.feriado_de(p_profesional_id uuid, p_fecha date)
returns text
language sql
stable
set search_path = ''
as $$
  select f.nombre from public.feriados f join public.profesionales p on p.id = p_profesional_id
  where f.fecha = p_fecha and (f.tipo <> 'no_laborable' or p.feriados_no_laborables)
$$;
revoke execute on function interno.feriado_de(uuid, date) from public, anon, authenticated;

-- Turnos confirmados del profesional en un día local.
create function interno.turnos_del_dia(p_profesional_id uuid, p_fecha date, p_zona text)
returns integer
language sql
stable
set search_path = ''
as $$
  select pg_catalog.count(*)::integer from public.turnos t
  where t.profesional_id = p_profesional_id and t.estado = 'confirmado'
    and t.inicio >= (select i.inicio from interno.instante_local(p_fecha, '00:00', p_zona) i)
    and t.inicio < (select i.inicio from interno.instante_local(p_fecha + 1, '00:00', p_zona) i)
$$;
revoke execute on function interno.turnos_del_dia(uuid, date, text) from public, anon, authenticated;

-- "No atiendo": bloqueo de día completo con el mensaje de §3.8 (crear_bloqueo toma el lock, cancela, avisa a cada
-- paciente y aplica la cobertura) y la respuesta guardada con su bloqueo.
create function interno.bloquear_feriado(p_profesional_id uuid, p_fecha date, p_referencia timestamptz)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_bloqueo jsonb;
  v_zona text;
begin
  select p.zona_horaria into v_zona from public.profesionales p where p.id = p_profesional_id;
  -- Sin mensaje propio: el texto del sistema no pasa por validar_mensaje_bloqueo (un consultorio llamado
  -- "Consultorio" lo rechazaría). El bloqueo guarda el mensaje de §3.8 y los avisos se reescriben abajo (§4.8).
  v_bloqueo := interno.crear_bloqueo(p_profesional_id, 'dia', p_fecha, null, null, null, null, p_referencia);
  update public.bloqueos b set mensaje = 'Ese día es feriado y no hay consultorio. Retomamos el {proxima}.'
  where b.id = (v_bloqueo ->> 'bloqueo_id')::uuid;
  insert into public.respuestas_feriado (profesional_id, fecha, respuesta, bloqueo_id, respondida)
  values (p_profesional_id, p_fecha, 'no_atiendo', (v_bloqueo ->> 'bloqueo_id')::uuid, p_referencia)
  on conflict (profesional_id, fecha) do update
    set respuesta = 'no_atiendo', bloqueo_id = excluded.bloqueo_id, respondida = excluded.respondida;
  -- El aviso al paciente usa el texto de §4.8 "Feriado sin consultorio" (el mensaje del bloqueo sigue siendo el de
  -- §3.8): "Cambió tu turno" / "El {día} no hay turno (feriado). Retomamos el {próxima}." (sin próxima, sin
  -- "Retomamos"). Los avisos recién encolados por crear_bloqueo todavía no salieron (misma transacción).
  update public.notificaciones n
  set titulo = case when n.titulo like 'Turno de %' then n.titulo else 'Cambió tu turno' end,
      cuerpo = 'El ' || interno.texto_fecha(p_fecha) || ' no hay turno (feriado).'
               || coalesce(' Retomamos el ' || interno.texto_fecha_hora(x.proxima, v_zona) || '.', '')
  from (
    select n2.id, interno.proxima_sesion(p_profesional_id, n2.paciente_id,
             (select i.inicio from interno.instante_local(p_fecha + 1, '00:00', v_zona) i), v_zona) as proxima
    from public.notificaciones n2
    where n2.dedupe_key like 'bloqueo:' || (v_bloqueo ->> 'bloqueo_id') || ':%'
  ) x
  where n.id = x.id;
  return v_bloqueo;
end
$$;
revoke execute on function interno.bloquear_feriado(uuid, date, timestamptz) from public, anon, authenticated;

-- Respuesta del profesional (§3.8): 'atiendo' no cambia nada; 'no_atiendo' bloquea el día. Un "No atiendo" ya aplicado
-- no se deshace por acá (los pacientes ya fueron avisados; se borra el bloqueo si hace falta): P0001
-- feriado_ya_respondido. Errores: 22023 respuesta_invalida, 22023 no_es_feriado, 22023 fecha_pasada.
create function interno.responder_feriado(
  p_profesional_id uuid, p_fecha date, p_respuesta text, p_referencia timestamptz
)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_zona text := interno.abrir_operacion(p_profesional_id);
  v_actual record;
  v_bloqueo jsonb;
begin
  if p_respuesta is null or p_respuesta not in ('atiendo', 'no_atiendo') then
    raise exception using errcode = '22023', message = 'respuesta_invalida';
  end if;
  if p_fecha is null or interno.feriado_de(p_profesional_id, p_fecha) is null then
    raise exception using errcode = '22023', message = 'no_es_feriado';
  end if;
  if p_fecha < (p_referencia at time zone v_zona)::date then
    raise exception using errcode = '22023', message = 'fecha_pasada';
  end if;
  select r.respuesta, r.bloqueo_id into v_actual from public.respuestas_feriado r
  where r.profesional_id = p_profesional_id and r.fecha = p_fecha
  for update;
  if found and v_actual.respuesta = 'no_atiendo' then
    if p_respuesta = 'no_atiendo' then
      return pg_catalog.jsonb_build_object('fecha', p_fecha, 'respuesta', 'no_atiendo', 'bloqueo_id', v_actual.bloqueo_id,
                                           'afectados', '[]'::jsonb);
    end if;
    raise exception using errcode = 'P0001', message = 'feriado_ya_respondido';
  end if;

  if p_respuesta = 'atiendo' then
    insert into public.respuestas_feriado (profesional_id, fecha, respuesta, respondida)
    values (p_profesional_id, p_fecha, 'atiendo', p_referencia)
    on conflict (profesional_id, fecha) do update set respuesta = 'atiendo', respondida = excluded.respondida;
    return pg_catalog.jsonb_build_object('fecha', p_fecha, 'respuesta', 'atiendo', 'bloqueo_id', null,
                                         'afectados', '[]'::jsonb);
  end if;
  v_bloqueo := interno.bloquear_feriado(p_profesional_id, p_fecha, p_referencia);
  return pg_catalog.jsonb_build_object('fecha', p_fecha, 'respuesta', 'no_atiendo',
                                       'bloqueo_id', v_bloqueo -> 'bloqueo_id', 'afectados', v_bloqueo -> 'afectados');
end
$$;
revoke execute on function interno.responder_feriado(uuid, date, text, timestamptz) from public, anon, authenticated;

-- Job de un profesional (§3.8, §7.5), con el lock. Para cada feriado que le cuenta entre hoy y 14 días:
--   modo 'no_atiendo' (automático) y fecha verificada: si todavía no respondió, bloquea y avisa (aunque hoy no tenga turnos: el bloqueo
--     evita los que se agenden después);
--   modo 'preguntar': si la respuesta sigue pendiente y ese día tiene turnos confirmados, pregunta 14, 7 y 1 día antes
--     (pregunta n = 1, 2, 3; si una corrida se saltea, manda solo la que corresponde hoy). La pregunta es una alerta y
--     un aviso al profesional (dedupe feriado:{profesional}:{fecha}:{n}). Los turnos creados después entran en la
--     misma pregunta porque se cuentan en cada corrida. Sin respuesta, los turnos quedan como están.
-- Devuelve cuántas preguntas mandó y cuántos feriados bloqueó.
create function interno.feriados_profesional(p_profesional_id uuid, p_referencia timestamptz)
returns table (preguntas integer, bloqueados integer)
language plpgsql
set search_path = ''
as $$
declare
  v_zona text := interno.abrir_operacion(p_profesional_id);
  v_hoy date := (p_referencia at time zone v_zona)::date;
  v_modo text;
  f record;
  v_n smallint;
  v_turnos integer;
  v_cuerpo text;
begin
  preguntas := 0;
  bloqueados := 0;
  select p.feriados_modo into v_modo from public.profesionales p where p.id = p_profesional_id;
  for f in
    select x.fecha, x.nombre, x.verificado, r.respuesta, coalesce(r.preguntas_enviadas, 0) as enviadas
    from public.feriados x
    join public.profesionales p on p.id = p_profesional_id
    left join public.respuestas_feriado r on r.profesional_id = p_profesional_id and r.fecha = x.fecha
    where x.fecha between v_hoy and v_hoy + 14 and (x.tipo <> 'no_laborable' or p.feriados_no_laborables)
    order by x.fecha
  loop
    continue when f.respuesta in ('atiendo', 'no_atiendo');
    -- Automático solo sobre fechas verificadas; una no verificada se pregunta como en "Preguntarme".
    if v_modo = 'no_atiendo' and f.verificado then
      perform interno.bloquear_feriado(p_profesional_id, f.fecha, p_referencia);
      bloqueados := bloqueados + 1;
      continue;
    end if;
    continue when f.fecha = v_hoy;
    v_n := case when f.fecha - v_hoy <= 1 then 3 when f.fecha - v_hoy <= 7 then 2 else 1 end;
    continue when f.enviadas >= v_n;
    v_turnos := interno.turnos_del_dia(p_profesional_id, f.fecha, v_zona);
    continue when v_turnos = 0;

    v_cuerpo := 'El ' || interno.texto_fecha(f.fecha) || ' es feriado (' || f.nombre || '). Tenés ' || v_turnos
                || case when v_turnos = 1 then ' turno' else ' turnos' end || '. ¿Atendés?';
    if pg_catalog.length(v_cuerpo) > 120 then
      v_cuerpo := 'El ' || interno.texto_fecha(f.fecha) || ' es feriado. Tenés ' || v_turnos
                  || case when v_turnos = 1 then ' turno' else ' turnos' end || '. ¿Atendés?';
    end if;
    insert into public.alertas (profesional_id, tipo, titulo, detalle)
    values (p_profesional_id, 'feriado', 'El ' || interno.texto_fecha(f.fecha) || ' es feriado. ¿Atendés?', v_cuerpo);
    insert into public.notificaciones (
      profesional_id, destinatario, tipo, dedupe_key, titulo, cuerpo, prioridad, expira_en
    ) values (
      p_profesional_id, 'profesional', 'feriado', 'feriado:' || p_profesional_id || ':' || f.fecha || ':' || v_n,
      'Feriado: ¿atendés?', v_cuerpo, 3,
      (select i.inicio from interno.instante_local(f.fecha, '00:00', v_zona) i)
    )
    on conflict (dedupe_key) do nothing;
    insert into public.respuestas_feriado (profesional_id, fecha, preguntas_enviadas)
    values (p_profesional_id, f.fecha, v_n)
    on conflict (profesional_id, fecha) do update set preguntas_enviadas = excluded.preguntas_enviadas;
    preguntas := preguntas + 1;
  end loop;
  return next;
end
$$;
revoke execute on function interno.feriados_profesional(uuid, timestamptz) from public, anon, authenticated;

-- Día 1 de cada mes (hora de Buenos Aires, la de la plataforma): alerta al Super Admin si falta el año en curso o,
-- desde el 1 de noviembre, el siguiente ("Revisá los feriados de 2028"). Una sola alerta sin leer por año.
create function interno.revisar_feriados_cargados(p_referencia timestamptz)
returns integer
language plpgsql
set search_path = ''
as $$
declare
  v_hoy date := (p_referencia at time zone 'America/Argentina/Buenos_Aires')::date;
  v_anio integer;
  v_n integer := 0;
begin
  if extract(day from v_hoy) <> 1 then
    return 0;
  end if;
  for v_anio in
    select a from pg_catalog.generate_series(extract(year from v_hoy)::integer,
                                             extract(year from v_hoy)::integer
                                               + case when extract(month from v_hoy) >= 11 then 1 else 0 end) a
  loop
    if not exists (select 1 from public.feriados f where extract(year from f.fecha) = v_anio)
       and not exists (select 1 from public.alertas a
                       where a.profesional_id is null and a.titulo = 'Revisá los feriados de ' || v_anio
                         and a.leida is null) then
      insert into public.alertas (profesional_id, tipo, titulo, detalle)
      values (null, 'plataforma', 'Revisá los feriados de ' || v_anio,
              'La tabla de feriados no tiene fechas de ' || v_anio || '. Cargalas por migración desde la fuente oficial.');
      v_n := v_n + 1;
    -- Año cargado desde enero pero con menos de los 4 trasladables de la ley 27.399 (17/6, 17/8, 12/10 y 20/11):
    -- falta alguno (N-24: el 20/11/2027 no se cargó). Un año cargado a medias (desde diciembre) no se revisa así.
    elsif exists (select 1 from public.feriados f where f.fecha between pg_catalog.make_date(v_anio, 1, 1)
                                                                    and pg_catalog.make_date(v_anio, 1, 31))
       and (select pg_catalog.count(*) from public.feriados f
            where extract(year from f.fecha) = v_anio and f.tipo = 'trasladable') < 4
       and not exists (select 1 from public.alertas a
                       where a.profesional_id is null and a.titulo = 'Revisá los feriados de ' || v_anio
                         and a.leida is null) then
      insert into public.alertas (profesional_id, tipo, titulo, detalle)
      values (null, 'plataforma', 'Revisá los feriados de ' || v_anio,
              'Faltan feriados trasladables de ' || v_anio || '. Cargalos por migración desde la fuente oficial.');
      v_n := v_n + 1;
    end if;
  end loop;
  return v_n;
end
$$;
revoke execute on function interno.revisar_feriados_cargados(timestamptz) from public, anon, authenticated;

-- Un profesional con su propio bloque de excepción (como generar_horizonte_uno). Devuelve el SQLSTATE si falló.
create function interno.feriados_uno(p_profesional_id uuid, p_referencia timestamptz)
returns text
language plpgsql
set search_path = ''
as $$
begin
  perform interno.feriados_profesional(p_profesional_id, p_referencia);
  return null;
exception when others then
  insert into public.alertas (profesional_id, tipo, titulo, detalle)
  values (
    null, 'plataforma', 'Fallaron los feriados de un consultorio',
    pg_catalog.format('Código %s.', sqlstate)
  );
  return sqlstate;
end
$$;
revoke execute on function interno.feriados_uno(uuid, timestamptz) from public, anon, authenticated;

-- Job diario: revisión de la tabla y después un profesional activo por transacción (commit en cada uno).
create procedure interno.feriados_todos(
  p_referencia timestamptz default null,
  p_profesionales uuid[] default null
)
language plpgsql
as $$
declare
  v_ids uuid[];
  v_id uuid;
begin
  perform pg_catalog.set_config('search_path', '', true);
  perform interno.revisar_feriados_cargados(coalesce(p_referencia, pg_catalog.now()));
  select coalesce(pg_catalog.array_agg(p.id order by p.id), '{}') into v_ids
  from public.profesionales p
  where p.activo and (p_profesionales is null or p.id = any (p_profesionales));
  commit;

  foreach v_id in array v_ids loop
    perform pg_catalog.set_config('search_path', '', true);
    perform interno.feriados_uno(v_id, coalesce(p_referencia, pg_catalog.now()));
    commit;
  end loop;
end
$$;
revoke execute on procedure interno.feriados_todos(timestamptz, uuid[]) from public, anon, authenticated;

-- Todos los días a las 12:00 UTC (09:00 en Buenos Aires).
select cron.schedule('feriados-diario', '0 12 * * *', $$call interno.feriados_todos()$$);

-- ---------- RPC de public ----------

create function public.responder_feriado(p_fecha date, p_respuesta text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_profesional uuid := interno.profesional_de_sesion('agenda');
begin
  return interno.responder_feriado(v_profesional, p_fecha, p_respuesta, pg_catalog.now());
end
$$;

revoke execute on function public.responder_feriado(date, text) from public, anon;
grant execute on function public.responder_feriado(date, text) to authenticated;
