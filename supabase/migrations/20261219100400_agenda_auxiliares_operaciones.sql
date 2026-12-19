-- Fase 2b-2 · Auxiliares de las operaciones de agenda (ESPECIFICACION §3.5, §3.9, §4.8, §6.8, §7.4, §7.6).
-- Todo en interno (no expuesto) y sin EXECUTE para ningún rol de la API: lo usan, como dueño, las funciones de la 2b-2.

-- Límite de llamadas por consultorio (N-21, propuesta mínima; §6.8 hace lo mismo para las portal_*). Ventana fija por
-- grupo: 'generar' (public.generar_turnos), 'agenda' (alta, baja, extra, mover, cancelar, bloqueos, asistencia,
-- honorario) y 'lectura' (vista previa de bloqueos). Solo lo tocan funciones del dueño; RLS activa y sin políticas.
-- Riesgo aceptado: una llamada que falla deshace también su conteo (misma transacción), así que los rechazos no suman.
-- Lo cubre el límite en el borde de la Fase 6.
create table interno.cuotas_llamadas (
  profesional_id uuid not null references public.profesionales (id) on delete cascade,
  grupo text not null check (grupo in ('generar', 'agenda', 'lectura')),
  ventana timestamptz not null,
  llamadas integer not null check (llamadas >= 0),
  constraint cuotas_llamadas_pkey primary key (profesional_id, grupo)
);
alter table interno.cuotas_llamadas enable row level security;

-- 'generar': 30 por hora (la agenda ya se genera sola en cada alta y en el job). 'agenda': 600 por hora (alcanza para
-- "Pegar lista" de 60 pacientes y una tarde entera de cambios). 'lectura': 1200 por hora (la vista previa se pide cada
-- vez que cambian las fechas del bloqueo: 20 por minuto sostenidos). Al pasarse: P0001 limite_llamadas.
create function interno.controlar_cuota(p_profesional_id uuid, p_grupo text)
returns void
language plpgsql
set search_path = ''
as $$
declare
  v_max integer := case p_grupo when 'generar' then 30 when 'lectura' then 1200 else 600 end;
  v_llamadas integer;
begin
  insert into interno.cuotas_llamadas as c (profesional_id, grupo, ventana, llamadas)
  values (p_profesional_id, p_grupo, pg_catalog.now(), 1)
  on conflict (profesional_id, grupo) do update
    set ventana = case when c.ventana <= pg_catalog.now() - interval '1 hour' then pg_catalog.now() else c.ventana end,
        llamadas = case when c.ventana <= pg_catalog.now() - interval '1 hour' then 1 else c.llamadas + 1 end
  returning c.llamadas into v_llamadas;
  if v_llamadas > v_max then
    raise exception using errcode = 'P0001', message = 'limite_llamadas',
      detail = 'Hiciste muchos cambios seguidos. Probá de nuevo en un rato.';
  end if;
end
$$;
revoke execute on function interno.controlar_cuota(uuid, text) from public, anon, authenticated;

-- Profesional de la sesión para las RPC de public: activo (profesional_actual_id lo exige) o 42501; además cuenta la
-- llamada en su grupo. Lo llaman las RPC security definer en su primera línea.
create function interno.profesional_de_sesion(p_grupo text)
returns uuid
language plpgsql
set search_path = ''
as $$
declare
  v_id uuid := (select interno.profesional_actual_id());
begin
  if v_id is null then
    raise exception using errcode = '42501', message = 'sin_permiso';
  end if;
  if p_grupo is not null then
    perform interno.controlar_cuota(v_id, p_grupo);
  end if;
  return v_id;
end
$$;
revoke execute on function interno.profesional_de_sesion(text) from public, anon, authenticated;

-- Apertura común de toda operación que crea, mueve o cancela turnos o bloqueos (§3.6): primero el lock del consultorio,
-- después que exista y esté activo (si no, 42501). Devuelve su zona horaria.
create function interno.abrir_operacion(p_profesional_id uuid)
returns text
language plpgsql
set search_path = ''
as $$
declare
  v_zona text;
begin
  perform interno.bloquear_profesional(p_profesional_id);
  select p.zona_horaria into v_zona from public.profesionales p where p.id = p_profesional_id and p.activo;
  if not found then
    raise exception using errcode = '42501', message = 'sin_permiso';
  end if;
  return v_zona;
end
$$;
revoke execute on function interno.abrir_operacion(uuid) from public, anon, authenticated;

-- Textos de avisos (§4.8): días y meses completos, hora 10:00, sin depender de lc_time.
create function interno.texto_fecha(p_fecha date)
returns text
language sql
immutable
set search_path = ''
as $$
  select (array['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'])
           [extract(isodow from p_fecha)::integer]
    || ' ' || extract(day from p_fecha)::integer::text || ' de '
    || (array['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto', 'septiembre', 'octubre',
              'noviembre', 'diciembre'])[extract(month from p_fecha)::integer]
$$;
revoke execute on function interno.texto_fecha(date) from public, anon, authenticated;

create function interno.texto_fecha_hora(p_instante timestamptz, p_zona text)
returns text
language sql
stable
set search_path = ''
as $$
  select interno.texto_fecha((p_instante at time zone p_zona)::date)
    || ' a las ' || pg_catalog.to_char(p_instante at time zone p_zona, 'HH24:MI')
$$;
revoke execute on function interno.texto_fecha_hora(timestamptz, text) from public, anon, authenticated;

-- "$ 9.500": sin decimales, con punto de miles (como Intl es-AR).
create function interno.texto_monto(p_monto numeric)
returns text
language sql
immutable
set search_path = ''
as $$
  select '$ ' || pg_catalog.translate(pg_catalog.to_char(pg_catalog.round(p_monto), 'FM999,999,999,990'), ',', '.')
$$;
revoke execute on function interno.texto_monto(numeric) from public, anon, authenticated;

-- Encola un aviso al paciente (§7.4, §4.8; CLAUDE.md regla 12). Los textos los arma cada operación sin nombre del
-- profesional, consultorio, especialidad ni datos clínicos. Con tutor, el título dice de quién es el turno. Un cuerpo
-- de más de 120 caracteres se reemplaza por la versión corta. Prioridad 1: son cambios urgentes.
create function interno.encolar_aviso(
  p_profesional_id uuid,
  p_paciente_id uuid,
  p_turno_id uuid,
  p_tipo text,
  p_dedupe_key text,
  p_titulo text,
  p_cuerpo text,
  p_expira_en timestamptz
)
returns void
language plpgsql
set search_path = ''
as $$
declare
  v_titulo text := p_titulo;
begin
  select pg_catalog.left('Turno de ' || pa.nombre, 40) into v_titulo
  from public.pacientes pa
  where pa.id = p_paciente_id and pa.profesional_id = p_profesional_id and pa.nombre_tutor is not null;
  insert into public.notificaciones (
    profesional_id, paciente_id, turno_id, destinatario, tipo, dedupe_key, titulo, cuerpo, prioridad, expira_en
  ) values (
    p_profesional_id, p_paciente_id, p_turno_id, 'paciente', p_tipo, p_dedupe_key, coalesce(v_titulo, p_titulo),
    case when pg_catalog.length(p_cuerpo) <= 120 then p_cuerpo
         else 'Hay cambios en tus turnos. Tocá para ver las fechas.' end,
    1, p_expira_en
  )
  on conflict (dedupe_key) do nothing;
end
$$;
revoke execute on function interno.encolar_aviso(uuid, uuid, uuid, text, text, text, text, timestamptz)
  from public, anon, authenticated;

-- Regla de cobertura (§7.6): estado del canal de un paciente afectado por un cambio del profesional.
--   'sin_avisos'          → ninguna suscripción activa;
--   'ultimo_aviso_fallo'  → el último aviso terminado quedó fallida o sin_destino;
--   'avisos_activos'      → el resto.
-- Si no es 'avisos_activos', deja una alerta pendiente "Avisale por WhatsApp": el modal de la Fase 4 la marca leída
-- con "Avisado por WhatsApp" y la deja pendiente con "Lo aviso yo después". Ningún cambio queda sin canal confirmado.
create function interno.aplicar_cobertura(p_profesional_id uuid, p_paciente_id uuid, p_turno_id uuid, p_detalle text)
returns text
language plpgsql
set search_path = ''
as $$
declare
  v_estado text := interno.estado_cobertura(p_profesional_id, p_paciente_id);
begin
  if v_estado <> 'avisos_activos' then
    insert into public.alertas (profesional_id, paciente_id, turno_id, tipo, titulo, detalle)
    values (
      p_profesional_id, p_paciente_id, p_turno_id, 'fallo_entrega',
      case v_estado when 'sin_avisos' then 'Avisale por WhatsApp: tu paciente no tiene avisos activos'
                    else 'Avisale por WhatsApp: el último aviso a tu paciente falló' end,
      pg_catalog.left(p_detalle, 500)
    );
  end if;
  return v_estado;
end
$$;

create function interno.estado_cobertura(p_profesional_id uuid, p_paciente_id uuid)
returns text
language sql
stable
set search_path = ''
as $$
  select case
    when not exists (
      select 1 from public.suscripciones_push s
      where s.paciente_id = p_paciente_id and s.profesional_id = p_profesional_id and s.activa
    ) then 'sin_avisos'
    when (
      select n.estado from public.notificaciones n
      where n.paciente_id = p_paciente_id and n.profesional_id = p_profesional_id
        and n.estado in ('entregada', 'fallida', 'sin_destino')
      order by n.terminada_en desc nulls last, n.creada_en desc
      limit 1
    ) in ('fallida', 'sin_destino') then 'ultimo_aviso_fallo'
    else 'avisos_activos'
  end
$$;
revoke execute on function interno.estado_cobertura(uuid, uuid) from public, anon, authenticated;
revoke execute on function interno.aplicar_cobertura(uuid, uuid, uuid, text) from public, anon, authenticated;

-- Próximo hueco libre (§3.5) desde p_desde, el mismo día local, para p_segundos: salta turnos activos y bloqueos.
-- El horario de atención para sugerir huecos llega con la 2b-3 (§3.12). null = no hay hueco ese día.
create function interno.proximo_hueco(
  p_profesional_id uuid,
  p_desde timestamptz,
  p_segundos integer,
  p_zona text,
  p_excluir uuid
)
returns timestamptz
language plpgsql
stable
set search_path = ''
as $$
declare
  v_inicio timestamptz := p_desde;
  v_fin timestamptz;
  v_salto timestamptz;
  v_limite timestamptz := (
    select i.inicio from interno.instante_local((p_desde at time zone p_zona)::date + 1, '00:00', p_zona) i
  );
begin
  for v_paso in 1 .. 200 loop
    v_fin := v_inicio + pg_catalog.make_interval(secs => p_segundos);
    exit when v_fin > v_limite;
    select pg_catalog.max(x.fin) into v_salto
    from (
      select t.fin from public.turnos t
      where t.profesional_id = p_profesional_id and t.estado in ('confirmado', 'realizado', 'ausente')
        and t.inicio < v_fin and t.fin > v_inicio and t.id is distinct from p_excluir
      union all
      select b.fin from public.bloqueos b
      where b.profesional_id = p_profesional_id and b.inicio < v_fin and b.fin > v_inicio
    ) x;
    if v_salto is null then
      return v_inicio;
    end if;
    v_inicio := v_salto;
  end loop;
  return null;
end
$$;
revoke execute on function interno.proximo_hueco(uuid, timestamptz, integer, text, uuid) from public, anon, authenticated;

-- Detección de choques antes de guardar (§3.5), con el mismo predicado que turnos_sin_solape:
--   22023 fecha_pasada  → el inicio ya pasó a la hora de referencia;
--   P0001 en_bloqueo    → cae dentro de un bloqueo (invariante de §8.3: nada activo dentro de un bloqueo);
--   23P01 choque_horario → se superpone con un turno activo; DETAIL = próximo hueco libre del día (ISO 8601 en UTC)
--                          o 'sin_hueco'.
create function interno.validar_horario(
  p_profesional_id uuid,
  p_inicio timestamptz,
  p_fin timestamptz,
  p_zona text,
  p_excluir uuid,
  p_referencia timestamptz
)
returns void
language plpgsql
stable
set search_path = ''
as $$
declare
  v_libre timestamptz;
begin
  if p_inicio < p_referencia then
    raise exception using errcode = '22023', message = 'fecha_pasada';
  end if;
  if exists (
    select 1 from public.bloqueos b
    where b.profesional_id = p_profesional_id and b.inicio < p_fin and b.fin > p_inicio
  ) then
    raise exception using errcode = 'P0001', message = 'en_bloqueo';
  end if;
  if exists (
    select 1 from public.turnos t
    where t.profesional_id = p_profesional_id and t.estado in ('confirmado', 'realizado', 'ausente')
      and t.inicio < p_fin and t.fin > p_inicio and t.id is distinct from p_excluir
  ) then
    v_libre := interno.proximo_hueco(
      p_profesional_id, p_inicio, extract(epoch from p_fin - p_inicio)::integer, p_zona, p_excluir
    );
    raise exception using errcode = '23P01', message = 'choque_horario',
      detail = coalesce(pg_catalog.to_char(v_libre at time zone 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'), 'sin_hueco');
  end if;
end
$$;
revoke execute on function interno.validar_horario(uuid, timestamptz, timestamptz, text, uuid, timestamptz)
  from public, anon, authenticated;

-- Historial (§3.14): actor 'profesional' (todas las operaciones de la 2b-2 las inicia el profesional).
-- antes/despues con estado, inicio, fin y honorario; nada clínico.
create function interno.foto_turno(p_turno_id uuid)
returns jsonb
language sql
stable
set search_path = ''
as $$
  select pg_catalog.jsonb_build_object('estado', t.estado, 'inicio', t.inicio, 'fin', t.fin, 'honorario', t.honorario)
  from public.turnos t where t.id = p_turno_id
$$;
revoke execute on function interno.foto_turno(uuid) from public, anon, authenticated;

create function interno.evento_turno(p_turno_id uuid, p_profesional_id uuid, p_evento text, p_antes jsonb)
returns void
language sql
set search_path = ''
as $$
  insert into public.turnos_eventos (turno_id, profesional_id, actor, evento, antes, despues)
  values (p_turno_id, p_profesional_id, 'profesional', p_evento, p_antes, interno.foto_turno(p_turno_id))
$$;
revoke execute on function interno.evento_turno(uuid, uuid, text, jsonb) from public, anon, authenticated;
