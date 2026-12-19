-- Rollback de la Fase 2b-2b (migraciones 20261219100800 a 20261219101000). Solo con el "sí" de Martín (ESPECIFICACION §5.4).
-- Saca el cambio de plan, resolver conflicto, borrar bloqueo y el texto por defecto del bloqueo; devuelve
-- interno.crear_bloqueo a su versión de la 2b-2 (20261219100600). No borra series, turnos, avisos ni eventos ya creados.
-- Va antes del rollback de la 2b-2 (supabase/rollback/20261219100300_operaciones_agenda.sql).
-- Probado en CI: scripts/ci/replica-produccion.sh.
begin;

drop function if exists public.resolver_conflicto(uuid, text, date, time);
drop function if exists public.borrar_bloqueo(uuid);
drop function if exists public.proponer_cambio_plan(uuid, jsonb, date, uuid);
drop function if exists public.aplicar_cambio_plan(uuid, jsonb, date, uuid);
drop function if exists interno.resolver_conflicto(uuid, uuid, text, date, time, timestamptz);
drop function if exists interno.borrar_bloqueo(uuid, uuid, timestamptz);
drop function if exists interno.aplicar_cambio_plan(uuid, uuid, jsonb, date, uuid, timestamptz);
drop function if exists interno.proponer_cambio_plan(uuid, uuid, jsonb, date, uuid, timestamptz);
drop function if exists interno.plan_con_paridad(jsonb, uuid, uuid, date);
drop function if exists interno.contexto_cambio_plan(uuid, uuid, date, uuid, text, timestamptz);
drop function if exists interno.series_de_plan(jsonb, date);

-- interno.crear_bloqueo tal como la dejó la 2b-2, con el texto por defecto adentro.
create or replace function interno.crear_bloqueo(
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

drop function if exists interno.texto_bloqueo_por_defecto(text, date, date, timestamptz, timestamptz, text);

do $$
begin
  if pg_catalog.to_regclass('supabase_migrations.schema_migrations') is not null then
    delete from supabase_migrations.schema_migrations
    where version between '20261219100800' and '20261219101000';
  end if;
end
$$;

commit;
