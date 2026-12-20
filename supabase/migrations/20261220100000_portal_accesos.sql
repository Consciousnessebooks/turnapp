-- Fase 2c-1 · Accesos del paciente sin contraseña (ESPECIFICACION §6.2, §6.8, §8; N-26).
-- Mismo patrón que la 2b: núcleo en interno (sin EXECUTE para los roles de la API) y RPC security definer en public.
-- Tokens: 32 bytes de extensions.gen_random_bytes en base64url (43 caracteres); en la base solo su SHA-256.
-- Un único error para todo token que no sirve (inexistente, revocado, vencido, de otro origen, paciente o profesional
-- inactivo): 28000 acceso_invalido. Así nadie distingue un token revocado de uno inventado.

-- ---------- Configuración de plataforma (ping) ----------

-- Una sola fila. version_minima la lee ping() (§7.2): el portal y el panel se fuerzan a actualizar por debajo de ella.
-- Se cambia con una migración (update de datos), nunca desde la API.
create table interno.plataforma (
  id boolean primary key default true check (id),
  version_minima text not null default '0.0.0' check (version_minima ~ '^[0-9]{1,4}\.[0-9]{1,4}\.[0-9]{1,4}$'),
  actualizado timestamptz not null default pg_catalog.now()
);
alter table interno.plataforma enable row level security;
insert into interno.plataforma (id) values (true);

-- ---------- Límite de escrituras del portal (§6.8) ----------

-- Ventana fija de una hora por token (su hash, nunca el token): 20 escrituras por acceso por hora; y por paciente
-- (todos sus accesos juntos): 40 por hora, para que 5 dispositivos y un link no multipliquen el límite. Las filas viejas
-- las borra el job diario. Mismo riesgo aceptado que interno.cuotas_llamadas (N-21): una escritura que falla deshace
-- también su conteo.
create table interno.limites_portal (
  token_hash bytea primary key check (octet_length(token_hash) = 32),
  ventana timestamptz not null,
  escrituras integer not null check (escrituras >= 0)
);
alter table interno.limites_portal enable row level security;
create index limites_portal_ventana_idx on interno.limites_portal (ventana);

create table interno.limites_portal_paciente (
  paciente_id uuid primary key references public.pacientes (id) on delete cascade,
  ventana timestamptz not null,
  escrituras integer not null check (escrituras >= 0)
);
alter table interno.limites_portal_paciente enable row level security;
create index limites_portal_paciente_ventana_idx on interno.limites_portal_paciente (ventana);

create function interno.controlar_limite_portal(p_token_hash bytea, p_paciente_id uuid)
returns void
language plpgsql
set search_path = ''
as $$
declare
  v_escrituras integer;
begin
  insert into interno.limites_portal as l (token_hash, ventana, escrituras)
  values (p_token_hash, pg_catalog.now(), 1)
  on conflict (token_hash) do update
    set ventana = case when l.ventana <= pg_catalog.now() - interval '1 hour' then pg_catalog.now() else l.ventana end,
        escrituras = case when l.ventana <= pg_catalog.now() - interval '1 hour' then 1 else l.escrituras + 1 end
  returning l.escrituras into v_escrituras;
  if v_escrituras > 20 then
    raise exception using errcode = 'P0001', message = 'limite_llamadas',
      detail = 'Hiciste muchos cambios seguidos. Probá de nuevo en un rato.';
  end if;

  insert into interno.limites_portal_paciente as l (paciente_id, ventana, escrituras)
  values (p_paciente_id, pg_catalog.now(), 1)
  on conflict (paciente_id) do update
    set ventana = case when l.ventana <= pg_catalog.now() - interval '1 hour' then pg_catalog.now() else l.ventana end,
        escrituras = case when l.ventana <= pg_catalog.now() - interval '1 hour' then 1 else l.escrituras + 1 end
  returning l.escrituras into v_escrituras;
  if v_escrituras > 40 then
    raise exception using errcode = 'P0001', message = 'limite_llamadas',
      detail = 'Hiciste muchos cambios seguidos. Probá de nuevo en un rato.';
  end if;
end
$$;
revoke execute on function interno.controlar_limite_portal(bytea, uuid) from public, anon, authenticated;

-- ---------- Tokens ----------

create function interno.hash_token(p_token text)
returns bytea
language sql
immutable
set search_path = ''
as $$
  select extensions.digest(p_token, 'sha256')
$$;
revoke execute on function interno.hash_token(text) from public, anon, authenticated;

-- Crea un acceso y devuelve el token (la única vez que existe fuera del cliente).
create function interno.crear_acceso(p_profesional_id uuid, p_paciente_id uuid, p_origen text)
returns text
language plpgsql
set search_path = ''
as $$
declare
  v_token text := pg_catalog.rtrim(
    pg_catalog.translate(pg_catalog.encode(extensions.gen_random_bytes(32), 'base64'), '+/', '-_'), '=');
begin
  insert into public.paciente_accesos (paciente_id, profesional_id, token_hash, origen)
  values (p_paciente_id, p_profesional_id, interno.hash_token(v_token), p_origen);
  return v_token;
end
$$;
revoke execute on function interno.crear_acceso(uuid, uuid, text) from public, anon, authenticated;

-- Revoca accesos y borra sus suscripciones en la misma transacción (§6.2, §7.4). p_acceso_id null = todos los del
-- paciente (link, dispositivos e ics). Devuelve cuántos revocó.
create function interno.revocar_accesos(
  p_profesional_id uuid,
  p_paciente_id uuid,
  p_acceso_id uuid,
  p_referencia timestamptz
)
returns integer
language plpgsql
set search_path = ''
as $$
declare
  v_revocados integer;
begin
  update public.paciente_accesos a set revocado = p_referencia
  where a.paciente_id = p_paciente_id and a.profesional_id = p_profesional_id and a.revocado is null
    and (p_acceso_id is null or a.id = p_acceso_id);
  get diagnostics v_revocados = row_count;
  delete from public.suscripciones_push s
  where s.paciente_id = p_paciente_id and s.profesional_id = p_profesional_id
    and (p_acceso_id is null or s.acceso_id = p_acceso_id);
  return v_revocados;
end
$$;
revoke execute on function interno.revocar_accesos(uuid, uuid, uuid, timestamptz) from public, anon, authenticated;

-- Validación común de las portal_* (§6.2). Formato del token, hash, no revocado, origen distinto de 'ics' (el link
-- solo dentro de sus 30 días; el dispositivo, usado en los últimos 180), paciente y profesional activos. Bloquea la
-- fila del acceso y actualiza ultimo_uso. Cualquier falla: 28000.
-- Escritura (p_escritura): antes toma el lock del consultorio (orden de toda operación de agenda: lock → acceso →
-- paciente → turnos) y, si p_contar, cuenta los límites de §6.8. portal_salir escribe sin contar. La lectura no toma el
-- lock del consultorio: solo bloquea la fila de su acceso y no espera ningún otro lock después, así que no cierra ciclos.
create function interno.acceso_portal(
  p_token text,
  p_escritura boolean,
  p_referencia timestamptz,
  p_contar boolean default true,
  out o_acceso uuid,
  out o_paciente uuid,
  out o_profesional uuid,
  out o_origen text,
  out o_hash bytea
)
language plpgsql
set search_path = ''
as $$
begin
  if p_token is null or p_token !~ '^[A-Za-z0-9_-]{43}$' then
    raise exception using errcode = '28000', message = 'acceso_invalido';
  end if;
  o_hash := interno.hash_token(p_token);
  if p_escritura then
    select a.profesional_id into o_profesional from public.paciente_accesos a
    where a.token_hash = o_hash and a.revocado is null;
    if not found then
      raise exception using errcode = '28000', message = 'acceso_invalido';
    end if;
    perform interno.bloquear_profesional(o_profesional);
  end if;

  select a.id, a.paciente_id, a.profesional_id, a.origen
    into o_acceso, o_paciente, o_profesional, o_origen
  from public.paciente_accesos a
  join public.pacientes pa on pa.id = a.paciente_id and pa.profesional_id = a.profesional_id
  join public.profesionales pr on pr.id = a.profesional_id
  where a.token_hash = o_hash
    and a.revocado is null
    and a.origen in ('link', 'dispositivo')
    and (a.origen <> 'link' or a.creado > p_referencia - interval '30 days')
    and (a.origen <> 'dispositivo' or coalesce(a.ultimo_uso, a.creado) > p_referencia - interval '180 days')
    and pa.activo and pr.activo
  for update of a;
  if not found then
    raise exception using errcode = '28000', message = 'acceso_invalido';
  end if;

  if p_escritura and p_contar then
    perform interno.controlar_limite_portal(o_hash, o_paciente);
  end if;
  update public.paciente_accesos a set ultimo_uso = p_referencia where a.id = o_acceso;
end
$$;
revoke execute on function interno.acceso_portal(text, boolean, timestamptz, boolean) from public, anon, authenticated;

-- ---------- Link, canje y reenvío ----------

-- Reenviar acceso (§6.2): revoca todos los accesos del paciente y sus suscripciones, y crea un link nuevo.
-- Paciente de baja: P0001 paciente_inactivo (el portal no lo dejaría entrar). Devuelve el token una sola vez y, si el
-- teléfono se cambió desde el portal en los últimos 7 días, esa fecha para la advertencia de la UI.
create function interno.reenviar_acceso(p_profesional_id uuid, p_paciente_id uuid, p_referencia timestamptz)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_activo boolean;
  v_cambiado timestamptz;
  v_revocados integer;
begin
  perform interno.abrir_operacion(p_profesional_id);
  select pa.activo, pa.telefono_cambiado into v_activo, v_cambiado from public.pacientes pa
  where pa.id = p_paciente_id and pa.profesional_id = p_profesional_id
  for update;
  if not found then
    raise exception using errcode = '42501', message = 'sin_permiso';
  end if;
  if not v_activo then
    raise exception using errcode = 'P0001', message = 'paciente_inactivo';
  end if;
  v_revocados := interno.revocar_accesos(p_profesional_id, p_paciente_id, null, p_referencia);
  return pg_catalog.jsonb_build_object(
    'token', interno.crear_acceso(p_profesional_id, p_paciente_id, 'link'),
    'accesos_revocados', v_revocados,
    'telefono_cambiado', case when v_cambiado > p_referencia - interval '7 days' then v_cambiado end
  );
end
$$;
revoke execute on function interno.reenviar_acceso(uuid, uuid, timestamptz) from public, anon, authenticated;

-- Canje del link por un token de dispositivo (§6.2). Solo tokens de origen 'link' dentro de sus 30 días. Cuenta como
-- escritura (§6.8). Bloquea la fila del paciente para serializar canjes simultáneos y deja como máximo 5 dispositivos
-- activos: al sexto revoca los de ultimo_uso (o creación) más viejo, con sus suscripciones.
-- Cada link canjea como máximo 10 veces en su vida; el undécimo, 28000 (mismo error único). Sin columna nueva: cuenta
-- los accesos de dispositivo del paciente creados desde la creación del link, revocados o no (el reenvío crea un link
-- más nuevo, así que cuenta solo los de este link; la vinculación inversa de la 2c-2 también sumará). Los revocados se
-- borran a los 30 días, cuando el link ya venció. Cada canje deja la alerta in-app "Se vinculó un dispositivo nuevo a
-- {Apellido}" (tipo 'dispositivo', sin aviso push).
create function interno.canjear_link(p_token text, p_referencia timestamptz)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_acceso record;
  v_token text;
  v_viejo uuid;
  v_apellido text;
begin
  select * into v_acceso from interno.acceso_portal(p_token, true, p_referencia);
  if v_acceso.o_origen <> 'link' then
    raise exception using errcode = '28000', message = 'acceso_invalido';
  end if;
  select pa.apellido into v_apellido from public.pacientes pa
  where pa.id = v_acceso.o_paciente and pa.profesional_id = v_acceso.o_profesional
  for update;
  if (select pg_catalog.count(*) from public.paciente_accesos a
      where a.paciente_id = v_acceso.o_paciente and a.profesional_id = v_acceso.o_profesional
        and a.origen = 'dispositivo'
        and a.creado >= (select l.creado from public.paciente_accesos l where l.id = v_acceso.o_acceso)) >= 10 then
    raise exception using errcode = '28000', message = 'acceso_invalido';
  end if;

  v_token := interno.crear_acceso(v_acceso.o_profesional, v_acceso.o_paciente, 'dispositivo');
  for v_viejo in
    select a.id from public.paciente_accesos a
    where a.paciente_id = v_acceso.o_paciente and a.profesional_id = v_acceso.o_profesional
      and a.origen = 'dispositivo' and a.revocado is null
    order by coalesce(a.ultimo_uso, a.creado) desc, a.creado desc
    offset 5
  loop
    perform interno.revocar_accesos(v_acceso.o_profesional, v_acceso.o_paciente, v_viejo, p_referencia);
  end loop;
  insert into public.alertas (profesional_id, paciente_id, tipo, titulo)
  values (v_acceso.o_profesional, v_acceso.o_paciente, 'dispositivo',
          pg_catalog.left('Se vinculó un dispositivo nuevo a ' || v_apellido, 120));
  return pg_catalog.jsonb_build_object('token', v_token);
end
$$;
revoke execute on function interno.canjear_link(text, timestamptz) from public, anon, authenticated;

-- Limpieza diaria (§6.2, §6.5): revoca dispositivos sin uso hace 180 días y links de más de 30 (con sus
-- suscripciones), borra accesos revocados hace más de 30 días y ventanas de límite vencidas.
create function interno.limpiar_accesos(p_referencia timestamptz default pg_catalog.now())
returns void
language plpgsql
set search_path = ''
as $$
begin
  with vencidos as (
    update public.paciente_accesos a set revocado = p_referencia
    where a.revocado is null
      and ((a.origen = 'dispositivo' and coalesce(a.ultimo_uso, a.creado) <= p_referencia - interval '180 days')
           or (a.origen = 'link' and a.creado <= p_referencia - interval '30 days'))
    returning a.id
  )
  delete from public.suscripciones_push s using vencidos v where s.acceso_id = v.id;

  delete from public.paciente_accesos a where a.revocado <= p_referencia - interval '30 days';
  delete from interno.limites_portal l where l.ventana <= p_referencia - interval '1 hour';
  delete from interno.limites_portal_paciente l where l.ventana <= p_referencia - interval '1 hour';
end
$$;
revoke execute on function interno.limpiar_accesos(timestamptz) from public, anon, authenticated;

create index paciente_accesos_vigentes_idx on public.paciente_accesos (origen, (coalesce(ultimo_uso, creado)))
  where revocado is null;
create index paciente_accesos_revocado_idx on public.paciente_accesos (revocado) where revocado is not null;

-- Todos los días a las 07:00 UTC (04:00 en Buenos Aires): no depende de la zona de cada profesional.
select cron.schedule('limpiar-accesos-portal', '0 7 * * *', $$select interno.limpiar_accesos()$$);

-- ---------- RPC de public ----------

-- Alta (2b-2) + link de acceso (§6.2): mismo contrato, con 'token' agregado (se muestra una sola vez).
create or replace function public.alta_paciente(
  p_paciente jsonb,
  p_series jsonb default '[]'::jsonb,
  p_primera date default null,
  p_primera_hora time default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_profesional uuid := interno.profesional_de_sesion('agenda');
  v_resultado jsonb;
begin
  v_resultado := interno.alta_paciente(v_profesional, p_paciente, p_series, p_primera, p_primera_hora, pg_catalog.now());
  return v_resultado || pg_catalog.jsonb_build_object(
    'token', interno.crear_acceso(v_profesional, (v_resultado ->> 'paciente_id')::uuid, 'link')
  );
end
$$;

create function public.reenviar_acceso(p_paciente_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_profesional uuid := interno.profesional_de_sesion('agenda');
begin
  return interno.reenviar_acceso(v_profesional, p_paciente_id, pg_catalog.now());
end
$$;
revoke execute on function public.reenviar_acceso(uuid) from public, anon;
grant execute on function public.reenviar_acceso(uuid) to authenticated;

create function public.portal_canjear_link(p_token text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  return interno.canjear_link(p_token, pg_catalog.now());
end
$$;
revoke execute on function public.portal_canjear_link(text) from public;
grant execute on function public.portal_canjear_link(text) to anon, authenticated;
