-- Fase 2c-2 · Suscripciones a avisos del paciente y confirmación de recepción (ESPECIFICACION §7.4, §6.8; N-28).
-- Validación del token en interno.acceso_portal (2c-1, N-27).

-- Confirmación de recepción (§7.4): la UI dice "Recibido" solo con esto. Columna nueva, nula (expandir).
alter table public.notificaciones add column if not exists recibida_en timestamptz;

-- Hosts de servicios push permitidos (anti-SSRF, §7.4). El host del endpoint tiene que ser uno de estos o un
-- subdominio. Fuentes `[VERIFICAR]` NO VERIFICADO (lista de §7.4, la más conservadora): FCM (Chrome, Edge en Android,
-- Samsung), Mozilla autopush (Firefox), Apple Web Push (Safari e iOS 16.4+), WNS (Edge en Windows).
-- Se cambia solo por migración; enviar-push vuelve a validar con la misma lista.
create table interno.hosts_push (
  sufijo text primary key check (sufijo ~ '^[a-z0-9-]+(\.[a-z0-9-]+)+$'),
  servicio text not null check (length(servicio) between 1 and 40)
);
alter table interno.hosts_push enable row level security;
insert into interno.hosts_push (sufijo, servicio) values
  ('fcm.googleapis.com', 'fcm'),
  ('push.services.mozilla.com', 'mozilla'),
  ('push.apple.com', 'apple'),
  ('notify.windows.com', 'wns');

-- base64url sin relleno → bytes; null si no decodifica.
create function interno.decodificar_base64url(p_texto text)
returns bytea
language plpgsql
immutable
set search_path = ''
as $$
begin
  if p_texto is null or p_texto !~ '^[A-Za-z0-9_-]+={0,2}$' then
    return null;
  end if;
  return pg_catalog.decode(
    pg_catalog.rpad(pg_catalog.translate(pg_catalog.rtrim(p_texto, '='), '-_', '+/'),
                    ((pg_catalog.length(pg_catalog.rtrim(p_texto, '=')) + 3) / 4) * 4, '='),
    'base64');
exception when others then
  return null;
end
$$;
revoke execute on function interno.decodificar_base64url(text) from public, anon, authenticated;

-- Endpoint válido (§7.4): https, sin credenciales, sin puerto, host permitido, sin fragmento, ≤ 1000 caracteres.
-- Devuelve el servicio o null.
create function interno.servicio_push(p_endpoint text)
returns text
language sql
stable
set search_path = ''
as $$
  select h.servicio
  from (select pg_catalog.lower(pg_catalog.substring(p_endpoint, '^https://([A-Za-z0-9.-]+)/')) as host) x
  join interno.hosts_push h on x.host = h.sufijo or x.host like '%.' || h.sufijo
  where p_endpoint is not null and pg_catalog.length(p_endpoint) <= 1000
    and p_endpoint ~ '^https://[A-Za-z0-9.-]+/[^#\s]*$'
    -- Etiquetas DNS válidas antes del sufijo: rechaza '.fcm…', 'a..fcm…', '-.push.apple.com'.
    and x.host ~ '^([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}$'
  limit 1
$$;
revoke execute on function interno.servicio_push(text) from public, anon, authenticated;

-- Guardar la suscripción del dispositivo (§7.4). Escritura del portal: límites de N-27 (20 por token y 40 por paciente
-- por hora) y además 10 por token por hora (§6.8), contadas en interno.limites_portal con la clave
-- sha256(hash del token || 'suscripcion') para reusar su tabla y su limpieza.
--   22023 endpoint_invalido → no es https, tiene credenciales o puerto, o el host no está permitido;
--   22023 claves_invalidas  → p256dh no es base64url de 65 bytes (punto sin comprimir, 0x04) o auth no es de 16;
--   P0001 limite_llamadas.
-- Endpoint nuevo: fila del acceso. Ya existente del mismo acceso: actualiza claves y la reactiva. De otro acceso o
-- paciente del mismo consultorio: pasa a este acceso y queda en admin_log sin datos (§7.4). Del profesional o de otro
-- consultorio: 22023 endpoint_en_uso, sin tocar la fila (el portal muestra "En este celular los avisos ya los recibe
-- otra cuenta"; quien manda el endpoint ya sabe que es suyo, no aprende nada nuevo).
-- Máximo 5 activas por paciente: borra las de uso más viejo.
create function interno.guardar_suscripcion(
  p_token text,
  p_endpoint text,
  p_p256dh text,
  p_auth text,
  p_plataforma text,
  p_referencia timestamptz
)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_acceso record;
  v_clave bytea;
  v_escrituras integer;
  v_p256dh bytea := interno.decodificar_base64url(p_p256dh);
  v_auth bytea := interno.decodificar_base64url(p_auth);
  v_existente public.suscripciones_push%rowtype;
  v_id uuid;
begin
  select * into v_acceso from interno.acceso_portal(p_token, true, p_referencia);

  v_clave := extensions.digest(v_acceso.o_hash || pg_catalog.convert_to('suscripcion', 'UTF8'), 'sha256');
  insert into interno.limites_portal as l (token_hash, ventana, escrituras)
  values (v_clave, pg_catalog.now(), 1)
  on conflict (token_hash) do update
    set ventana = case when l.ventana <= pg_catalog.now() - interval '1 hour' then pg_catalog.now() else l.ventana end,
        escrituras = case when l.ventana <= pg_catalog.now() - interval '1 hour' then 1 else l.escrituras + 1 end
  returning l.escrituras into v_escrituras;
  if v_escrituras > 10 then
    raise exception using errcode = 'P0001', message = 'limite_llamadas',
      detail = 'Hiciste muchos cambios seguidos. Probá de nuevo en un rato.';
  end if;

  if interno.servicio_push(p_endpoint) is null then
    raise exception using errcode = '22023', message = 'endpoint_invalido';
  end if;
  if v_p256dh is null or pg_catalog.length(v_p256dh) <> 65 or pg_catalog.get_byte(v_p256dh, 0) <> 4
     or v_auth is null or pg_catalog.length(v_auth) <> 16 then
    raise exception using errcode = '22023', message = 'claves_invalidas';
  end if;

  select s.* into v_existente from public.suscripciones_push s where s.endpoint = p_endpoint for update;
  if found then
    -- Solo se reasigna dentro del mismo consultorio y entre pacientes; nunca la del profesional ni la de otro
    -- consultorio (no se toca la fila).
    if v_existente.acceso_id is distinct from v_acceso.o_acceso
       and (v_existente.profesional_id <> v_acceso.o_profesional or v_existente.paciente_id is null) then
      raise exception using errcode = '22023', message = 'endpoint_en_uso';
    end if;
    update public.suscripciones_push s
    set p256dh = p_p256dh, auth = p_auth, plataforma = pg_catalog.left(p_plataforma, 40),
        profesional_id = v_acceso.o_profesional, paciente_id = v_acceso.o_paciente, acceso_id = v_acceso.o_acceso,
        activa = true, fallos_consecutivos = 0, ultimo_visto = p_referencia
    where s.id = v_existente.id
    returning s.id into v_id;
    if v_existente.acceso_id is distinct from v_acceso.o_acceso then
      insert into public.admin_log (admin_user_id, accion, entidad, entidad_id, detalle)
      values (null, 'suscripcion_reasignada', 'suscripcion', v_id, pg_catalog.jsonb_build_object(
        'mismo_profesional', true, 'era_del_profesional', false));
    end if;
  else
    insert into public.suscripciones_push (endpoint, p256dh, auth, profesional_id, paciente_id, acceso_id, plataforma,
                                           ultimo_visto)
    values (p_endpoint, p_p256dh, p_auth, v_acceso.o_profesional, v_acceso.o_paciente, v_acceso.o_acceso,
            pg_catalog.left(p_plataforma, 40), p_referencia)
    returning id into v_id;
  end if;

  delete from public.suscripciones_push s
  where s.id in (
    select x.id from public.suscripciones_push x
    where x.paciente_id = v_acceso.o_paciente and x.profesional_id = v_acceso.o_profesional and x.activa
    order by coalesce(x.ultimo_visto, x.creada) desc, x.creada desc
    offset 5
  );
  return pg_catalog.jsonb_build_object('activa', true);
end
$$;
revoke execute on function interno.guardar_suscripcion(text, text, text, text, text, timestamptz)
  from public, anon, authenticated;

-- Confirmación de recepción (§7.4): el service worker la llama después de showNotification. Marca ultimo_visto en las
-- suscripciones de ese acceso y recibida_en en el aviso si es de este paciente. Siempre responde lo mismo (sin oráculo:
-- un id ajeno o inexistente no se distingue). Es una lectura para los locks (no toca la agenda) y no cuenta para el
-- límite: llega una por aviso y no debe perderse.
create function interno.confirmar_recepcion(p_token text, p_notificacion_id uuid, p_referencia timestamptz)
returns void
language plpgsql
set search_path = ''
as $$
declare
  v_acceso record;
begin
  select * into v_acceso from interno.acceso_portal(p_token, false, p_referencia);
  update public.suscripciones_push s set ultimo_visto = p_referencia
  where s.acceso_id = v_acceso.o_acceso and s.paciente_id = v_acceso.o_paciente
    and s.profesional_id = v_acceso.o_profesional;
  update public.notificaciones n set recibida_en = coalesce(n.recibida_en, p_referencia)
  where n.id = p_notificacion_id and n.paciente_id = v_acceso.o_paciente
    and n.profesional_id = v_acceso.o_profesional and n.destinatario = 'paciente';
end
$$;
revoke execute on function interno.confirmar_recepcion(text, uuid, timestamptz) from public, anon, authenticated;

create function public.portal_guardar_suscripcion(
  p_token text,
  p_endpoint text,
  p_p256dh text,
  p_auth text,
  p_plataforma text default null
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  return interno.guardar_suscripcion(p_token, p_endpoint, p_p256dh, p_auth, p_plataforma, pg_catalog.now());
end
$$;

create function public.portal_confirmar_recepcion(p_token text, p_notificacion_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform interno.confirmar_recepcion(p_token, p_notificacion_id, pg_catalog.now());
end
$$;

revoke execute on function public.portal_guardar_suscripcion(text, text, text, text, text) from public;
revoke execute on function public.portal_confirmar_recepcion(text, uuid) from public;
grant execute on function public.portal_guardar_suscripcion(text, text, text, text, text) to anon, authenticated;
grant execute on function public.portal_confirmar_recepcion(text, uuid) to anon, authenticated;
