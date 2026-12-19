-- Fase 2a · Tablas del consultorio (ESPECIFICACION §6.1, §6.3, §2.3, §3.12, §4.5, §6.5).
-- Todas nacen sin privilegios para anon ni authenticated (migración 20261218100100); RLS y grants en 20261218100800.
-- Celulares en E.164 (CLAUDE.md, convenciones). Montos en ARS con 2 decimales.

-- Rol Super Admin: solo por fila en esta tabla (§6.1). Sin datos personales: el email vive en auth.users.
create table public.super_admin (
  user_id uuid primary key references auth.users (id) on delete cascade,
  creado timestamptz not null default pg_catalog.now()
);

create table public.profesionales (
  id uuid primary key default gen_random_uuid(),
  -- Se completa cuando el profesional acepta la invitación (§6.1); solo por admin_* o la Edge Function.
  user_id uuid unique references auth.users (id) on delete set null,
  nombre text not null check (length(btrim(nombre)) between 1 and 80),
  apellido text not null check (length(btrim(apellido)) between 1 and 80),
  -- Sin valor por defecto (regla 12 de CLAUDE.md).
  especialidad text check (especialidad is null or length(especialidad) <= 80),
  email text not null check (email = lower(btrim(email)) and email like '%_@_%' and length(email) <= 254),
  telefono text check (telefono is null or telefono ~ '^\+[1-9][0-9]{7,14}$'),
  -- "Cómo te ven tus pacientes" (§4.5).
  nombre_consultorio text check (nombre_consultorio is null or length(nombre_consultorio) <= 80),
  direccion text check (direccion is null or length(direccion) <= 200),
  duracion_min smallint not null default 50 check (duracion_min between 10 and 240),
  honorario numeric(12, 2) not null default 0 check (honorario >= 0),
  -- Regla 4 (§2.2): 12/24/48/72 h.
  anticipacion_cancelacion_horas smallint not null default 24
    check (anticipacion_cancelacion_horas in (12, 24, 48, 72)),
  -- Avisos a pacientes (§4.5): día anterior a las 19:00 sí/no; antes de la sesión no(0)/15/30/60/120 min.
  aviso_dia_anterior boolean not null default true,
  minutos_pre_sesion smallint not null default 60 check (minutos_pre_sesion in (0, 15, 30, 60, 120)),
  mostrar_nombre_en_avisos boolean not null default false,
  -- Feriados (§3.8).
  feriados_modo text not null default 'preguntar' check (feriados_modo in ('preguntar', 'no_atiendo')),
  feriados_no_laborables boolean not null default false,
  onboarding_completado boolean not null default false,
  -- Protegidas: solo admin_* o la Edge Function (§6.3). La validez de la zona la controla admin_*.
  zona_horaria text not null default 'America/Argentina/Buenos_Aires' check (length(zona_horaria) between 1 and 64),
  plan text not null default 'fundador' check (plan in ('fundador', 'starter', 'pro', 'clinica')),
  -- null = sin límite (Fundador y Clínica, §2.3).
  limite integer check (limite is null or limite > 0),
  -- Nace inactivo: la invitación lo activa (lo más seguro si una fila queda a medias).
  activo boolean not null default false,
  creado timestamptz not null default pg_catalog.now(),
  actualizado timestamptz not null default pg_catalog.now(),
  constraint profesionales_email_key unique (email)
);

-- Varios rangos por día (§3.12). dia_semana ISO: 1 = lunes … 7 = domingo.
create table public.horarios_atencion (
  id uuid primary key default gen_random_uuid(),
  profesional_id uuid not null references public.profesionales (id) on delete cascade,
  dia_semana smallint not null check (dia_semana between 1 and 7),
  desde time not null,
  hasta time not null,
  constraint horarios_atencion_rango check (desde < hasta),
  constraint horarios_atencion_unico unique (profesional_id, dia_semana, desde)
);

create table public.pacientes (
  id uuid primary key default gen_random_uuid(),
  profesional_id uuid not null references public.profesionales (id) on delete cascade,
  apellido text not null check (length(btrim(apellido)) between 1 and 80),
  nombre text not null check (length(btrim(nombre)) between 1 and 80),
  telefono text check (telefono is null or telefono ~ '^\+[1-9][0-9]{7,14}$'),
  -- Cambio de teléfono desde el portal (§6.2): solo portal_editar_telefono.
  telefono_anterior text check (telefono_anterior is null or telefono_anterior ~ '^\+[1-9][0-9]{7,14}$'),
  telefono_cambiado timestamptz,
  email text check (email is null or (email = lower(btrim(email)) and email like '%_@_%' and length(email) <= 254)),
  nombre_tutor text check (nombre_tutor is null or length(nombre_tutor) <= 120),
  telefono_tutor text check (telefono_tutor is null or telefono_tutor ~ '^\+[1-9][0-9]{7,14}$'),
  honorario numeric(12, 2) not null default 0 check (honorario >= 0),
  -- null = la del profesional (§3.6 "Duración").
  duracion_min smallint check (duracion_min is null or duracion_min between 10 and 240),
  modalidad text check (modalidad is null or modalidad in ('presencial', 'virtual')),
  link_videollamada text check (link_videollamada is null or (link_videollamada ~ '^https://' and length(link_videollamada) <= 500)),
  activo boolean not null default true,
  creado timestamptz not null default pg_catalog.now(),
  actualizado timestamptz not null default pg_catalog.now(),
  -- Integridad de tenant (§6.3): toda tabla hija referencia (paciente_id, profesional_id).
  constraint pacientes_id_profesional_key unique (id, profesional_id)
);
create index pacientes_profesional_apellido_idx on public.pacientes (profesional_id, apellido, nombre);

-- Notas administrativas (§6.5): solo el profesional dueño; nunca en portal_*, admin_*, exportaciones ni avisos.
create table public.paciente_notas (
  id uuid primary key default gen_random_uuid(),
  profesional_id uuid not null,
  paciente_id uuid not null,
  texto text not null check (length(btrim(texto)) between 1 and 500),
  creado timestamptz not null default pg_catalog.now(),
  actualizado timestamptz not null default pg_catalog.now(),
  constraint paciente_notas_paciente_fkey foreign key (paciente_id, profesional_id)
    references public.pacientes (id, profesional_id) on delete cascade
);
create index paciente_notas_profesional_paciente_idx on public.paciente_notas (profesional_id, paciente_id);
create index paciente_notas_paciente_idx on public.paciente_notas (paciente_id, profesional_id);

-- Aceptación de Términos y Privacidad del profesional (§4.5) y aviso de privacidad del paciente (§4.6).
create table public.aceptaciones_legales (
  id uuid primary key default gen_random_uuid(),
  profesional_id uuid not null references public.profesionales (id) on delete cascade,
  -- null = la aceptación es del profesional.
  paciente_id uuid,
  documento text not null check (documento in ('terminos', 'privacidad', 'aviso_paciente')),
  version text not null check (length(version) between 1 and 20),
  aceptado timestamptz not null default pg_catalog.now(),
  constraint aceptaciones_legales_documento check ((documento = 'aviso_paciente') = (paciente_id is not null)),
  constraint aceptaciones_legales_unica unique nulls not distinct (profesional_id, paciente_id, documento, version),
  constraint aceptaciones_legales_paciente_fkey foreign key (paciente_id, profesional_id)
    references public.pacientes (id, profesional_id) on delete cascade
);
create index aceptaciones_legales_paciente_idx on public.aceptaciones_legales (paciente_id, profesional_id);
