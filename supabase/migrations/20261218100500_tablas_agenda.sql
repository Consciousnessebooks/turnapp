-- Fase 2a · Tablas de la agenda (ESPECIFICACION §3.1, §3.6, §3.8, §3.9, §3.14).
-- La generación, mover, cancelar, bloqueos y feriados con preguntas son de la Fase 2b: acá solo estructura e integridad.

-- Series (§3.6). dia_semana ISO 1 = lunes … 7 = domingo; hora_local en la zona del profesional.
create table public.recurrencias (
  id uuid primary key default gen_random_uuid(),
  profesional_id uuid not null,
  paciente_id uuid not null,
  tipo text not null check (tipo in ('cada_n_semanas', 'mensual_ordinal', 'semanas_del_mes')),
  dia_semana smallint not null check (dia_semana between 1 and 7),
  hora_local time not null,
  duracion_min smallint check (duracion_min is null or duracion_min between 10 and 240),
  ancla date not null,
  intervalo_semanas smallint,
  ordinal smallint,
  semanas smallint[],
  vigente_desde date not null,
  vigente_hasta date,
  creada timestamptz not null default pg_catalog.now(),
  constraint recurrencias_ancla_dia check (extract(isodow from ancla) = dia_semana),
  -- aplicar_cambio_plan cierra con vigente_hasta = desde - 1, que puede quedar un día antes de vigente_desde (§3.7).
  constraint recurrencias_vigencia check (vigente_hasta is null or vigente_hasta >= vigente_desde - 1),
  constraint recurrencias_por_tipo check (
    (tipo = 'cada_n_semanas' and intervalo_semanas between 1 and 12 and ordinal is null and semanas is null)
    or (tipo = 'mensual_ordinal' and ordinal in (1, 2, 3, 4, -1) and intervalo_semanas is null and semanas is null)
    or (tipo = 'semanas_del_mes' and intervalo_semanas is null and ordinal is null
        and cardinality(semanas) between 1 and 4 and semanas <@ array[1, 2, 3, 4]::smallint[])
  ),
  constraint recurrencias_tenant_key unique (id, paciente_id, profesional_id),
  constraint recurrencias_paciente_fkey foreign key (paciente_id, profesional_id)
    references public.pacientes (id, profesional_id) on delete cascade
);
create index recurrencias_profesional_idx on public.recurrencias (profesional_id, paciente_id);
create index recurrencias_paciente_idx on public.recurrencias (paciente_id, profesional_id);

-- Turnos (§3.1, §3.6, §3.14). inicio/fin = (fecha + hora_local) at time zone zona_horaria del profesional.
create table public.turnos (
  id uuid primary key default gen_random_uuid(),
  profesional_id uuid not null,
  paciente_id uuid not null,
  recurrencia_id uuid,
  fecha_ocurrencia date,
  origen text not null check (origen in ('serie', 'extra')),
  inicio timestamptz not null,
  fin timestamptz not null,
  estado text not null default 'confirmado' check (estado in (
    'confirmado', 'cancelado_paciente', 'cancelado_profesional', 'cancelado_bloqueo',
    'cancelado_cambio_plan', 'realizado', 'ausente'
  )),
  -- Copiado al generarse (§3.10).
  honorario numeric(12, 2) not null check (honorario >= 0),
  movido_desde timestamptz,
  ajustado_dst boolean not null default false,
  creado timestamptz not null default pg_catalog.now(),
  actualizado timestamptz not null default pg_catalog.now(),
  constraint turnos_rango check (fin > inicio),
  constraint turnos_origen_serie check ((origen = 'serie') = (recurrencia_id is not null)),
  constraint turnos_ocurrencia check ((recurrencia_id is null) = (fecha_ocurrencia is null)),
  constraint turnos_tenant_key unique (id, profesional_id),
  -- Idempotencia del generador (§3.6). Un turno movido conserva su ocurrencia.
  constraint turnos_ocurrencia_unica unique (recurrencia_id, fecha_ocurrencia),
  constraint turnos_paciente_fkey foreign key (paciente_id, profesional_id)
    references public.pacientes (id, profesional_id) on delete cascade,
  -- Misma serie, mismo paciente, mismo profesional. Las series no se borran (se cierran con vigente_hasta);
  -- no action deja pasar la cascada desde pacientes y frena el borrado suelto de una serie con turnos.
  constraint turnos_recurrencia_fkey foreign key (recurrencia_id, paciente_id, profesional_id)
    references public.recurrencias (id, paciente_id, profesional_id) on delete no action,
  -- Sin choques entre turnos activos del mismo profesional (§3.6).
  constraint turnos_sin_solape exclude using gist (
    profesional_id with =,
    tstzrange(inicio, fin, '[)') with &&
  ) where (estado in ('confirmado', 'realizado', 'ausente'))
);
create index turnos_profesional_inicio_idx on public.turnos (profesional_id, inicio);
create index turnos_paciente_inicio_idx on public.turnos (paciente_id, profesional_id, inicio);
create index turnos_recurrencia_idx on public.turnos (recurrencia_id, paciente_id, profesional_id)
  where recurrencia_id is not null;

-- Historial de solo inserción (§3.14); lo escriben solo funciones.
create table public.turnos_eventos (
  id bigint generated always as identity primary key,
  turno_id uuid not null,
  profesional_id uuid not null,
  actor text not null check (actor in ('profesional', 'paciente', 'sistema')),
  acceso_id uuid,
  evento text not null check (length(evento) between 1 and 40),
  antes jsonb,
  despues jsonb,
  creado timestamptz not null default pg_catalog.now(),
  constraint turnos_eventos_turno_fkey foreign key (turno_id, profesional_id)
    references public.turnos (id, profesional_id) on delete cascade
);
create index turnos_eventos_turno_idx on public.turnos_eventos (turno_id, profesional_id);
create index turnos_eventos_profesional_idx on public.turnos_eventos (profesional_id, creado);

-- Bloqueos (§3.9): un día, una franja o varios días, en instantes con zona.
create table public.bloqueos (
  id uuid primary key default gen_random_uuid(),
  profesional_id uuid not null references public.profesionales (id) on delete cascade,
  tipo text not null check (tipo in ('dia', 'franja', 'rango')),
  inicio timestamptz not null,
  fin timestamptz not null,
  mensaje text check (mensaje is null or length(mensaje) <= 300),
  creado timestamptz not null default pg_catalog.now(),
  constraint bloqueos_rango check (fin > inicio),
  constraint bloqueos_tenant_key unique (id, profesional_id)
);
create index bloqueos_profesional_inicio_idx on public.bloqueos (profesional_id, inicio);

-- Feriados nacionales (§3.8). Datos de referencia sin datos personales; se cargan por migración en la Fase 2b.
create table public.feriados (
  fecha date primary key,
  nombre text not null check (length(nombre) between 1 and 120),
  tipo text not null check (tipo in ('inamovible', 'trasladable', 'puente', 'no_laborable')),
  fuente_url text check (fuente_url is null or (fuente_url ~ '^https://' and length(fuente_url) <= 500)),
  cargado timestamptz not null default pg_catalog.now()
);

create table public.respuestas_feriado (
  id uuid primary key default gen_random_uuid(),
  profesional_id uuid not null references public.profesionales (id) on delete cascade,
  fecha date not null references public.feriados (fecha) on delete cascade,
  respuesta text not null default 'pendiente' check (respuesta in ('pendiente', 'atiendo', 'no_atiendo')),
  -- Preguntas enviadas: 14, 7 y 1 día antes (§3.8).
  preguntas_enviadas smallint not null default 0 check (preguntas_enviadas between 0 and 3),
  bloqueo_id uuid,
  respondida timestamptz,
  creada timestamptz not null default pg_catalog.now(),
  constraint respuestas_feriado_unica unique (profesional_id, fecha),
  constraint respuestas_feriado_bloqueo_fkey foreign key (bloqueo_id, profesional_id)
    references public.bloqueos (id, profesional_id) on delete set null (bloqueo_id)
);
create index respuestas_feriado_bloqueo_idx on public.respuestas_feriado (bloqueo_id, profesional_id)
  where bloqueo_id is not null;

-- Ocurrencias que no se pudieron agendar (§3.6): nunca se pierde una sesión en silencio.
create table public.conflictos_agenda (
  id uuid primary key default gen_random_uuid(),
  profesional_id uuid not null,
  paciente_id uuid not null,
  recurrencia_id uuid,
  fecha_ocurrencia date not null,
  motivo text not null check (length(motivo) between 1 and 200),
  resuelto timestamptz,
  creado timestamptz not null default pg_catalog.now(),
  constraint conflictos_agenda_paciente_fkey foreign key (paciente_id, profesional_id)
    references public.pacientes (id, profesional_id) on delete cascade,
  constraint conflictos_agenda_recurrencia_fkey foreign key (recurrencia_id, paciente_id, profesional_id)
    references public.recurrencias (id, paciente_id, profesional_id) on delete cascade
);
create index conflictos_agenda_profesional_idx on public.conflictos_agenda (profesional_id, creado);
create index conflictos_agenda_paciente_idx on public.conflictos_agenda (paciente_id, profesional_id);
create index conflictos_agenda_recurrencia_idx on public.conflictos_agenda (recurrencia_id, paciente_id, profesional_id)
  where recurrencia_id is not null;
-- Idempotencia del generador (§3.6, invariante de §8.3): un solo conflicto abierto por ocurrencia de una serie.
-- El generador de la 2b inserta con on conflict sobre este índice; al resolverlo, una corrida nueva puede volver a registrarlo.
create unique index conflictos_agenda_ocurrencia_abierta_key
  on public.conflictos_agenda (recurrencia_id, fecha_ocurrencia)
  where recurrencia_id is not null and resuelto is null;
