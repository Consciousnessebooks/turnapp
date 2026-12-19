-- Fase 2a · Acceso del paciente, avisos, alertas y registro de administración
-- (ESPECIFICACION §6.2, §6.3, §6.5, §6.7, §7.4). Las funciones portal_*, vinculacion_* y la cola son de 2c/6.

-- Accesos del paciente (§6.2): solo el SHA-256 del token (32 bytes), nunca el token.
create table public.paciente_accesos (
  id uuid primary key default gen_random_uuid(),
  paciente_id uuid not null,
  profesional_id uuid not null,
  token_hash bytea not null check (octet_length(token_hash) = 32),
  origen text not null check (origen in ('link', 'dispositivo', 'ics')),
  creado timestamptz not null default pg_catalog.now(),
  revocado timestamptz,
  ultimo_uso timestamptz,
  constraint paciente_accesos_token_hash_key unique (token_hash),
  constraint paciente_accesos_tenant_key unique (id, paciente_id, profesional_id),
  constraint paciente_accesos_paciente_fkey foreign key (paciente_id, profesional_id)
    references public.pacientes (id, profesional_id) on delete cascade
);
create index paciente_accesos_profesional_idx on public.paciente_accesos (profesional_id, paciente_id);
create index paciente_accesos_paciente_idx on public.paciente_accesos (paciente_id, profesional_id);

alter table public.turnos_eventos
  add constraint turnos_eventos_acceso_fkey foreign key (acceso_id)
    references public.paciente_accesos (id) on delete set null;
create index turnos_eventos_acceso_idx on public.turnos_eventos (acceso_id) where acceso_id is not null;

-- Vinculación inversa (§6.2): hash del secreto de la app y del código; paciente y profesional al aprobar.
create table public.vinculaciones_pendientes (
  id uuid primary key default gen_random_uuid(),
  secreto_hash bytea not null check (octet_length(secreto_hash) = 32),
  codigo_hash bytea not null check (octet_length(codigo_hash) = 32),
  creada timestamptz not null default pg_catalog.now(),
  expira timestamptz not null,
  paciente_id uuid,
  profesional_id uuid,
  aprobada timestamptz,
  canjeada timestamptz,
  constraint vinculaciones_pendientes_secreto_key unique (secreto_hash),
  constraint vinculaciones_pendientes_codigo_key unique (codigo_hash),
  constraint vinculaciones_pendientes_expira check (expira > creada),
  constraint vinculaciones_pendientes_aprobacion check (
    (paciente_id is null) = (profesional_id is null) and (paciente_id is null) = (aprobada is null)
  ),
  constraint vinculaciones_pendientes_paciente_fkey foreign key (paciente_id, profesional_id)
    references public.pacientes (id, profesional_id) on delete cascade
);
create index vinculaciones_pendientes_paciente_idx on public.vinculaciones_pendientes (paciente_id, profesional_id)
  where paciente_id is not null;
create index vinculaciones_pendientes_profesional_idx on public.vinculaciones_pendientes (profesional_id)
  where profesional_id is not null;

-- Intentos de aprobación (§6.2): límite global y por IP; la IP solo como HMAC, se borra a las 24 h.
create table public.intentos_vinculacion (
  id bigint generated always as identity primary key,
  ip_hmac bytea check (ip_hmac is null or octet_length(ip_hmac) = 32),
  exito boolean not null,
  creado timestamptz not null default pg_catalog.now()
);
create index intentos_vinculacion_creado_idx on public.intentos_vinculacion (creado);
create index intentos_vinculacion_ip_idx on public.intentos_vinculacion (ip_hmac, creado) where ip_hmac is not null;

-- Suscripciones a avisos (§7.4). Decisión 2a: profesional_id siempre presente (FK de tenant de §6.3);
-- el dueño es el paciente si paciente_id no es null, si no el profesional. Una del paciente cuelga de su acceso.
create table public.suscripciones_push (
  id uuid primary key default gen_random_uuid(),
  endpoint text not null check (endpoint ~ '^https://' and length(endpoint) <= 1000),
  p256dh text not null check (p256dh ~ '^[A-Za-z0-9_-]{86,88}=*$'),
  auth text not null check (auth ~ '^[A-Za-z0-9_-]{21,24}=*$'),
  profesional_id uuid not null references public.profesionales (id) on delete cascade,
  paciente_id uuid,
  acceso_id uuid,
  plataforma text check (plataforma is null or length(plataforma) <= 40),
  creada timestamptz not null default pg_catalog.now(),
  ultimo_visto timestamptz,
  ultimo_ok timestamptz,
  fallos_consecutivos smallint not null default 0 check (fallos_consecutivos >= 0),
  activa boolean not null default true,
  constraint suscripciones_push_endpoint_key unique (endpoint),
  constraint suscripciones_push_dueno check ((paciente_id is null) = (acceso_id is null)),
  constraint suscripciones_push_paciente_fkey foreign key (paciente_id, profesional_id)
    references public.pacientes (id, profesional_id) on delete cascade,
  -- Revocar o borrar un acceso borra sus suscripciones (§7.4).
  constraint suscripciones_push_acceso_fkey foreign key (acceso_id, paciente_id, profesional_id)
    references public.paciente_accesos (id, paciente_id, profesional_id) on delete cascade
);
create index suscripciones_push_profesional_idx on public.suscripciones_push (profesional_id, paciente_id);
create index suscripciones_push_paciente_idx on public.suscripciones_push (paciente_id, profesional_id)
  where paciente_id is not null;
create index suscripciones_push_acceso_idx on public.suscripciones_push (acceso_id, paciente_id, profesional_id)
  where acceso_id is not null;

-- Cola de avisos (§7.4). Título ≤ 40 y cuerpo ≤ 120 caracteres (§4.8).
create table public.notificaciones (
  id uuid primary key default gen_random_uuid(),
  profesional_id uuid not null references public.profesionales (id) on delete cascade,
  paciente_id uuid,
  turno_id uuid,
  destinatario text not null check (destinatario in ('paciente', 'profesional')),
  tipo text not null check (tipo in (
    'resumen_mensual', 'dia_anterior', 'presesion', 'cancelacion_paciente', 'cancelacion_profesional',
    'bloqueo', 'cambio', 'feriado', 'prueba'
  )),
  dedupe_key text not null check (length(dedupe_key) between 1 and 200),
  titulo text not null check (length(titulo) between 1 and 40),
  cuerpo text not null check (length(cuerpo) between 1 and 120),
  url text check (url is null or (url ~ '^/' and length(url) <= 200)),
  prioridad smallint not null default 5 check (prioridad between 0 and 9),
  estado text not null default 'pendiente' check (estado in (
    'pendiente', 'enviando', 'reintentar', 'entregada', 'fallida', 'sin_destino', 'descartada'
  )),
  intentos smallint not null default 0 check (intentos >= 0),
  proximo_intento timestamptz not null default pg_catalog.now(),
  reclamada_en timestamptz,
  expira_en timestamptz not null,
  creada_en timestamptz not null default pg_catalog.now(),
  terminada_en timestamptz,
  constraint notificaciones_dedupe_key_key unique (dedupe_key),
  -- Un aviso al profesional puede nombrar a un paciente (cancelación); uno al paciente siempre lo tiene.
  constraint notificaciones_destinatario check (destinatario <> 'paciente' or paciente_id is not null),
  constraint notificaciones_paciente_fkey foreign key (paciente_id, profesional_id)
    references public.pacientes (id, profesional_id) on delete cascade,
  constraint notificaciones_turno_fkey foreign key (turno_id, profesional_id)
    references public.turnos (id, profesional_id) on delete cascade
);
create index notificaciones_cola_idx on public.notificaciones (prioridad, creada_en)
  where estado in ('pendiente', 'reintentar');
create index notificaciones_profesional_idx on public.notificaciones (profesional_id, creada_en);
create index notificaciones_paciente_idx on public.notificaciones (paciente_id, profesional_id) where paciente_id is not null;
create index notificaciones_turno_idx on public.notificaciones (turno_id, profesional_id) where turno_id is not null;

-- Registro de entrega sin contenido (§7.4). Una fila por (notificación, suscripción).
create table public.push_log (
  id bigint generated always as identity primary key,
  notificacion_id uuid not null references public.notificaciones (id) on delete cascade,
  suscripcion_id uuid references public.suscripciones_push (id) on delete set null,
  intento smallint not null check (intento >= 1),
  http_status smallint,
  motivo text check (motivo is null or length(motivo) <= 100),
  servicio text check (servicio is null or length(servicio) <= 40),
  latencia_ms integer check (latencia_ms is null or latencia_ms >= 0),
  creado timestamptz not null default pg_catalog.now(),
  constraint push_log_unico unique (notificacion_id, suscripcion_id)
);
create index push_log_suscripcion_idx on public.push_log (suscripcion_id) where suscripcion_id is not null;
create index push_log_creado_idx on public.push_log (creado);

-- Alertas in-app (§4.5). profesional_id null = alerta de plataforma para el Super Admin, sin datos de pacientes.
create table public.alertas (
  id uuid primary key default gen_random_uuid(),
  profesional_id uuid references public.profesionales (id) on delete cascade,
  paciente_id uuid,
  turno_id uuid,
  tipo text not null check (tipo in (
    'cancelacion', 'fallo_entrega', 'feriado', 'dispositivo', 'conflicto', 'telefono', 'plataforma'
  )),
  titulo text not null check (length(titulo) between 1 and 120),
  detalle text check (detalle is null or length(detalle) <= 500),
  leida timestamptz,
  creada timestamptz not null default pg_catalog.now(),
  constraint alertas_plataforma check (profesional_id is not null or (paciente_id is null and turno_id is null)),
  constraint alertas_paciente_fkey foreign key (paciente_id, profesional_id)
    references public.pacientes (id, profesional_id) on delete cascade,
  constraint alertas_turno_fkey foreign key (turno_id, profesional_id)
    references public.turnos (id, profesional_id) on delete cascade
);
create index alertas_profesional_idx on public.alertas (profesional_id, creada);
create index alertas_paciente_idx on public.alertas (paciente_id, profesional_id) where paciente_id is not null;
create index alertas_turno_idx on public.alertas (turno_id, profesional_id) where turno_id is not null;

-- Registro de administración de solo inserción (§6.3, §6.7), sin datos de pacientes.
create table public.admin_log (
  id bigint generated always as identity primary key,
  admin_user_id uuid references auth.users (id) on delete set null,
  accion text not null check (length(accion) between 1 and 60),
  entidad text not null check (length(entidad) between 1 and 40),
  entidad_id uuid,
  detalle jsonb not null default '{}'::jsonb
    check (jsonb_typeof(detalle) = 'object' and length(detalle::text) <= 2000),
  creado timestamptz not null default pg_catalog.now()
);
create index admin_log_creado_idx on public.admin_log (creado);
create index admin_log_admin_idx on public.admin_log (admin_user_id) where admin_user_id is not null;
