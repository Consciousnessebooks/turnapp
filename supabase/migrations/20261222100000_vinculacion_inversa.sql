-- Fase 2c-3 · Vinculación inversa (ESPECIFICACION §6.2, §6.4; N-28). Respaldo para la app instalada sin token:
--   1. la app genera un secreto de 32 bytes y llama a portal_vinculacion_iniciar(secreto): la base guarda sha256(secreto) y
--      devuelve un código ABCD-EFGH (alfabeto sin I, L, O, 0 ni 1) válido 10 minutos (solo su HMAC con pepper);
--   2. el paciente lo aprueba en Safari con su token (portal_aprobar_vinculacion) o el profesional desde la ficha
--      (aprobar_vinculacion);
--   3. la app consulta portal_vinculacion_canjear(secreto) cada 3 s y, aprobada, recibe un token de dispositivo una sola vez.
-- Adivinar un código no da acceso a datos: solo vincula la app de otro a los datos de quien aprueba.
-- Límites de aprobaciones fallidas (§6.2): 50 por hora en toda la plataforma (al llegar se cierra 15 minutos) y 10 por
-- hora por IP. Una aprobación fallida responde {"aprobada": false} sin error, para que su intento quede registrado
-- (un error desharía el insert; riesgo de N-21).
-- IP: solo la recibe una llamada con rol service_role (la Edge Function de la Fase 3); para anon y authenticated el
-- parámetro se ignora. NO VERIFICADO qué header de IP es confiable detrás del gateway de Supabase.

-- ---------- Pepper del HMAC de IP ----------

-- Una fila, generada al migrar (no hace falta Vault ni un paso manual; un entorno limpio queda completo). Sin acceso
-- desde la API. Las filas con ip_hmac se borran a las 24 h.
create table interno.vinculacion_config (
  id boolean primary key default true check (id),
  pepper bytea not null default extensions.gen_random_bytes(32) check (octet_length(pepper) = 32)
);
alter table interno.vinculacion_config enable row level security;
insert into interno.vinculacion_config (id) values (true);

create index vinculaciones_pendientes_expira_idx on public.vinculaciones_pendientes (expira);
create index vinculaciones_pendientes_canjeada_idx on public.vinculaciones_pendientes (canjeada)
  where canjeada is not null;
create index intentos_vinculacion_fallidos_idx on public.intentos_vinculacion (creado) where not exito;

-- ---------- Auxiliares ----------

-- Rol del JWT de la llamada (PostgREST lo deja en request.jwt.claims). Dentro de una security definer current_user es
-- el dueño, por eso se lee el claim.
create function interno.rol_de_llamada()
returns text
language sql
stable
set search_path = ''
as $$
  select nullif(pg_catalog.current_setting('request.jwt.claims', true), '')::jsonb ->> 'role'
$$;
revoke execute on function interno.rol_de_llamada() from public, anon, authenticated;

-- Código normalizado (mayúsculas, sin guion ni espacios) o null si no tiene la forma.
create function interno.normalizar_codigo_vinculacion(p_codigo text)
returns text
language sql
immutable
set search_path = ''
as $$
  select case when x ~ '^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{8}$' then x end
  from (select pg_catalog.upper(pg_catalog.regexp_replace(coalesce(p_codigo, ''), '[\s-]', '', 'g')) as x) c
$$;
revoke execute on function interno.normalizar_codigo_vinculacion(text) from public, anon, authenticated;

-- Hash del código: HMAC-SHA256 con el pepper (31^8 códigos se recorren offline con un SHA-256 pelado).
create function interno.hash_codigo(p_codigo text)
returns bytea
language sql
stable
set search_path = ''
as $$
  select extensions.hmac(pg_catalog.convert_to(p_codigo, 'UTF8'), c.pepper, 'sha256') from interno.vinculacion_config c
$$;
revoke execute on function interno.hash_codigo(text) from public, anon, authenticated;

-- 8 caracteres uniformes del alfabeto de 31: descarta bytes >= 248 (31 × 8) para no sesgar.
create function interno.generar_codigo_vinculacion()
returns text
language plpgsql
volatile
set search_path = ''
as $$
declare
  v_alfabeto constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  v_codigo text := '';
  v_byte integer;
begin
  while pg_catalog.length(v_codigo) < 8 loop
    v_byte := pg_catalog.get_byte(extensions.gen_random_bytes(1), 0);
    if v_byte < 248 then
      v_codigo := v_codigo || pg_catalog.substr(v_alfabeto, v_byte % 31 + 1, 1);
    end if;
  end loop;
  return v_codigo;
end
$$;
revoke execute on function interno.generar_codigo_vinculacion() from public, anon, authenticated;

-- Crea un acceso de dispositivo con las reglas del canje del link (§6.2, N-27): máximo 5 activos (al sexto revoca los
-- de uso más viejo con sus suscripciones) y la alerta 'dispositivo'. Quien llama ya tomó el lock del consultorio;
-- acá se bloquea la fila del paciente para serializar con canjear_link.
create function interno.crear_dispositivo(p_profesional_id uuid, p_paciente_id uuid, p_referencia timestamptz)
returns text
language plpgsql
set search_path = ''
as $$
declare
  v_token text;
  v_viejo uuid;
  v_apellido text;
begin
  select pa.apellido into v_apellido from public.pacientes pa
  where pa.id = p_paciente_id and pa.profesional_id = p_profesional_id
  for update;
  v_token := interno.crear_acceso(p_profesional_id, p_paciente_id, 'dispositivo');
  for v_viejo in
    select a.id from public.paciente_accesos a
    where a.paciente_id = p_paciente_id and a.profesional_id = p_profesional_id
      and a.origen = 'dispositivo' and a.revocado is null
    order by coalesce(a.ultimo_uso, a.creado) desc, a.creado desc
    offset 5
  loop
    perform interno.revocar_accesos(p_profesional_id, p_paciente_id, v_viejo, p_referencia);
  end loop;
  insert into public.alertas (profesional_id, paciente_id, tipo, titulo)
  values (p_profesional_id, p_paciente_id, 'dispositivo',
          pg_catalog.left('Se vinculó un dispositivo nuevo a ' || v_apellido, 120));
  return v_token;
end
$$;
revoke execute on function interno.crear_dispositivo(uuid, uuid, timestamptz) from public, anon, authenticated;

-- ---------- Núcleos ----------

-- Inicio: secreto de 32 bytes en base64url (43 caracteres). Un secreto repetido o mal formado: 28000 acceso_invalido.
-- Tope de 500 vinculaciones vigentes sin canjear en toda la plataforma (P0001 limite_llamadas): frena el llenado de la
-- tabla por anon; el límite por IP lo pone la Edge Function (Fase 3).
create function interno.iniciar_vinculacion(p_secreto text, p_referencia timestamptz)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_codigo text;
  v_expira timestamptz := p_referencia + interval '10 minutes';
  v_intento integer := 0;
  v_restriccion text;
begin
  if p_secreto is null or p_secreto !~ '^[A-Za-z0-9_-]{43}$' then
    raise exception using errcode = '28000', message = 'acceso_invalido';
  end if;
  if (select pg_catalog.count(*) from public.vinculaciones_pendientes v
      where v.expira > p_referencia and v.canjeada is null) >= 500 then
    raise exception using errcode = 'P0001', message = 'limite_llamadas',
      detail = 'Hay muchas vinculaciones en curso. Probá de nuevo en unos minutos.';
  end if;
  loop
    v_intento := v_intento + 1;
    v_codigo := interno.generar_codigo_vinculacion();
    begin
      insert into public.vinculaciones_pendientes (secreto_hash, codigo_hash, creada, expira)
      values (interno.hash_token(p_secreto), interno.hash_codigo(v_codigo), p_referencia, v_expira);
      exit;
    exception when unique_violation then
      get stacked diagnostics v_restriccion = constraint_name;
      if v_restriccion = 'vinculaciones_pendientes_secreto_key' or v_intento >= 5 then
        raise exception using errcode = '28000', message = 'acceso_invalido';
      end if;
    end;
  end loop;
  return pg_catalog.jsonb_build_object(
    'codigo', pg_catalog.substr(v_codigo, 1, 4) || '-' || pg_catalog.substr(v_codigo, 5, 4),
    'expira', v_expira
  );
end
$$;
revoke execute on function interno.iniciar_vinculacion(text, timestamptz) from public, anon, authenticated;

-- Aprobación común (paciente o profesional). Quien llama ya validó al paciente y tomó el lock del consultorio.
-- Los límites y el registro de intentos aplican solo a la vía del portal (p_portal): la del profesional va con sesión,
-- la frena su cuota 'agenda' y ni cuenta ni queda cerrada por el corte global.
-- p_ip_hmac solo viene de una llamada service_role. Cerrado (50 fallidas en la última hora y la última hace menos de
-- 15 minutos) o IP con 10 fallidas en la hora: P0001 limite_llamadas, sin registrar nada. Si no, aprueba la
-- vinculación vigente sin aprobar con ese código; cualquier otra cosa (forma inválida, inexistente, vencida, ya
-- aprobada) es la misma falla, que se registra y responde {"aprobada": false}.
create function interno.aprobar_vinculacion(
  p_profesional_id uuid,
  p_paciente_id uuid,
  p_codigo text,
  p_ip_hmac bytea,
  p_referencia timestamptz,
  p_portal boolean
)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_codigo text := interno.normalizar_codigo_vinculacion(p_codigo);
  v_fallidas bigint;
  v_ultima timestamptz;
  v_id uuid;
begin
  if p_portal then
    select pg_catalog.count(*), pg_catalog.max(i.creado) into v_fallidas, v_ultima
    from public.intentos_vinculacion i
    where not i.exito and i.creado > p_referencia - interval '1 hour';
  end if;
  if p_portal and v_fallidas >= 50 and v_ultima > p_referencia - interval '15 minutes' then
    raise exception using errcode = 'P0001', message = 'limite_llamadas',
      detail = 'Hubo muchos intentos. Probá de nuevo en 15 minutos.';
  end if;
  if p_portal and p_ip_hmac is not null and (
       select pg_catalog.count(*) from public.intentos_vinculacion i
       where i.ip_hmac = p_ip_hmac and not i.exito and i.creado > p_referencia - interval '1 hour') >= 10 then
    raise exception using errcode = 'P0001', message = 'limite_llamadas',
      detail = 'Hubo muchos intentos. Probá de nuevo en un rato.';
  end if;

  if v_codigo is not null then
    select v.id into v_id from public.vinculaciones_pendientes v
    where v.codigo_hash = interno.hash_codigo(v_codigo)
      and v.aprobada is null and v.canjeada is null and v.expira > p_referencia
    for update;
  end if;
  if v_id is not null then
    update public.vinculaciones_pendientes v
    set paciente_id = p_paciente_id, profesional_id = p_profesional_id, aprobada = p_referencia
    where v.id = v_id;
  end if;
  if p_portal then
    insert into public.intentos_vinculacion (ip_hmac, exito, creado) values (p_ip_hmac, v_id is not null, p_referencia);
  end if;
  return pg_catalog.jsonb_build_object('aprobada', v_id is not null);
end
$$;
revoke execute on function interno.aprobar_vinculacion(uuid, uuid, text, bytea, timestamptz, boolean)
  from public, anon, authenticated;

-- HMAC de la IP con el pepper, solo para service_role; null en otro caso.
create function interno.ip_de_llamada(p_ip inet)
returns bytea
language sql
stable
set search_path = ''
as $$
  select extensions.hmac(pg_catalog.convert_to(pg_catalog.host(p_ip), 'UTF8'), c.pepper, 'sha256')
  from interno.vinculacion_config c
  where p_ip is not null and interno.rol_de_llamada() = 'service_role'
$$;
revoke execute on function interno.ip_de_llamada(inet) from public, anon, authenticated;

-- Canje: pendiente → {"estado": "pendiente"}; aprobada, vigente, paciente y profesional activos → token de dispositivo
-- una sola vez ({"estado": "vinculada", "token": ...}). Todo lo demás (secreto mal formado o desconocido, vencida, ya
-- canjeada, paciente o profesional inactivo): 28000 acceso_invalido. Orden de locks igual que el portal: consultorio →
-- vinculación → paciente. El dispositivo creado cuenta para el tope de 10 canjes del link vigente (N-27: se cuentan los
-- dispositivos creados desde el link), pero la vinculación no se frena por ese tope.
create function interno.canjear_vinculacion(p_secreto text, p_referencia timestamptz)
returns jsonb
language plpgsql
set search_path = ''
as $$
declare
  v_hash bytea;
  v_profesional uuid;
  v_vinc public.vinculaciones_pendientes%rowtype;
begin
  if p_secreto is null or p_secreto !~ '^[A-Za-z0-9_-]{43}$' then
    raise exception using errcode = '28000', message = 'acceso_invalido';
  end if;
  v_hash := interno.hash_token(p_secreto);
  select v.profesional_id into v_profesional from public.vinculaciones_pendientes v
  where v.secreto_hash = v_hash and v.canjeada is null and v.expira > p_referencia;
  if not found then
    raise exception using errcode = '28000', message = 'acceso_invalido';
  end if;
  if v_profesional is null then
    return pg_catalog.jsonb_build_object('estado', 'pendiente');
  end if;

  perform interno.bloquear_profesional(v_profesional);
  select v.* into v_vinc from public.vinculaciones_pendientes v
  join public.pacientes pa on pa.id = v.paciente_id and pa.profesional_id = v.profesional_id
  join public.profesionales pr on pr.id = v.profesional_id
  where v.secreto_hash = v_hash and v.canjeada is null and v.expira > p_referencia
    and v.profesional_id = v_profesional and pa.activo and pr.activo
  for update of v;
  if not found then
    raise exception using errcode = '28000', message = 'acceso_invalido';
  end if;
  update public.vinculaciones_pendientes v set canjeada = p_referencia where v.id = v_vinc.id;
  return pg_catalog.jsonb_build_object(
    'estado', 'vinculada',
    'token', interno.crear_dispositivo(v_vinc.profesional_id, v_vinc.paciente_id, p_referencia)
  );
end
$$;
revoke execute on function interno.canjear_vinculacion(text, timestamptz) from public, anon, authenticated;

-- ---------- RPC de public ----------

create function public.portal_vinculacion_iniciar(p_secreto text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  return interno.iniciar_vinculacion(p_secreto, pg_catalog.now());
end
$$;

create function public.portal_vinculacion_canjear(p_secreto text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
begin
  return interno.canjear_vinculacion(p_secreto, pg_catalog.now());
end
$$;

-- Paciente con su token (link o dispositivo; ics no). Cuenta como escritura del portal (§6.8).
create function public.portal_aprobar_vinculacion(p_token text, p_codigo text, p_ip inet default null)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_acceso record;
begin
  select * into v_acceso from interno.acceso_portal(p_token, true, pg_catalog.now());
  return interno.aprobar_vinculacion(v_acceso.o_profesional, v_acceso.o_paciente, p_codigo,
                                     interno.ip_de_llamada(p_ip), pg_catalog.now(), true);
end
$$;

-- Profesional desde la ficha ("Vincular un dispositivo"): paciente suyo (si no, 42501) y activo (P0001
-- paciente_inactivo).
create function public.aprobar_vinculacion(p_paciente_id uuid, p_codigo text)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_profesional uuid := interno.profesional_de_sesion('agenda');
  v_activo boolean;
begin
  perform interno.abrir_operacion(v_profesional);
  select pa.activo into v_activo from public.pacientes pa
  where pa.id = p_paciente_id and pa.profesional_id = v_profesional;
  if not found then
    raise exception using errcode = '42501', message = 'sin_permiso';
  end if;
  if not v_activo then
    raise exception using errcode = 'P0001', message = 'paciente_inactivo';
  end if;
  return interno.aprobar_vinculacion(v_profesional, p_paciente_id, p_codigo, null, pg_catalog.now(), false);
end
$$;

revoke execute on function public.portal_vinculacion_iniciar(text) from public;
revoke execute on function public.portal_vinculacion_canjear(text) from public;
revoke execute on function public.portal_aprobar_vinculacion(text, text, inet) from public;
revoke execute on function public.aprobar_vinculacion(uuid, text) from public, anon;
grant execute on function public.portal_vinculacion_iniciar(text) to anon, authenticated, service_role;
grant execute on function public.portal_vinculacion_canjear(text) to anon, authenticated, service_role;
grant execute on function public.portal_aprobar_vinculacion(text, text, inet) to anon, authenticated, service_role;
grant execute on function public.aprobar_vinculacion(uuid, text) to authenticated;
