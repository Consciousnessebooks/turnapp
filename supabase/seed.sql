-- Datos ficticios para el stack local y CI (ESPECIFICACION §5.2; CLAUDE.md regla 10). Nada real.
-- 1 Super Admin y 3 profesionales con usuario de Auth (contraseña local de prueba: TurnappLocal2027),
-- 60 pacientes y series de todas las opciones de sesiones por mes (§3.3, §3.4), con turnos de enero de 2027.
-- Los turnos se calculan como fechas locales y se convierten con (fecha + hora_local) at time zone zona (§3.6).
-- El generador real es de la Fase 2b; esto solo siembra datos coherentes para probar RLS y pantallas.

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
  confirmation_token, email_change, email_change_token_new, recovery_token
)
select
  '00000000-0000-0000-0000-000000000000', u.id, 'authenticated', 'authenticated', u.email,
  extensions.crypt('TurnappLocal2027', extensions.gen_salt('bf')), now(),
  '{"provider":"email","providers":["email"]}'::jsonb, '{}'::jsonb, now(), now(), '', '', '', ''
from (values
  ('00000000-0000-4000-a000-000000000001'::uuid, 'admin@ejemplo.test'),
  ('00000000-0000-4000-a000-0000000000a1'::uuid, 'ana.prueba@ejemplo.test'),
  ('00000000-0000-4000-a000-0000000000b1'::uuid, 'bruno.prueba@ejemplo.test'),
  ('00000000-0000-4000-a000-0000000000c1'::uuid, 'carla.prueba@ejemplo.test')
) as u (id, email);

insert into auth.identities (provider_id, user_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
select u.id::text, u.id, jsonb_build_object('sub', u.id::text, 'email', u.email, 'email_verified', true),
  'email', now(), now(), now()
from auth.users u
where u.email like '%@ejemplo.test';

insert into public.super_admin (user_id) values ('00000000-0000-4000-a000-000000000001');

-- A: Fundador sin límite (Buenos Aires). B: Starter con límite 15 (Córdoba). C: Pro en America/Santiago (horario de verano).
insert into public.profesionales (
  id, user_id, nombre, apellido, email, telefono, nombre_consultorio, duracion_min, honorario,
  zona_horaria, plan, limite, activo, onboarding_completado
) values
  ('00000000-0000-4000-b000-00000000000a', '00000000-0000-4000-a000-0000000000a1', 'Ana', 'Prueba',
   'ana.prueba@ejemplo.test', '+5491155550100', 'Consultorio de prueba A', 50, 9000,
   'America/Argentina/Buenos_Aires', 'fundador', null, true, true),
  ('00000000-0000-4000-b000-00000000000b', '00000000-0000-4000-a000-0000000000b1', 'Bruno', 'Prueba',
   'bruno.prueba@ejemplo.test', '+5493515550200', 'Consultorio de prueba B', 45, 8000,
   'America/Argentina/Cordoba', 'starter', 15, true, true),
  ('00000000-0000-4000-b000-00000000000c', '00000000-0000-4000-a000-0000000000c1', 'Carla', 'Prueba',
   'carla.prueba@ejemplo.test', '+56955550300', 'Consultorio de prueba C', 60, 25000,
   'America/Santiago', 'pro', 100, true, true);

insert into public.horarios_atencion (profesional_id, dia_semana, desde, hasta)
select p.id, d, '09:00', '19:00'
from public.profesionales p
cross join generate_series(1, 5) as d;

insert into public.aceptaciones_legales (profesional_id, documento, version)
select p.id, doc, '2026-12-borrador'
from public.profesionales p
cross join (values ('terminos'), ('privacidad')) as x (doc);

do $$
declare
  v_apellidos text[] := array[
    'Acosta', 'Benítez', 'Cabrera', 'Domínguez', 'Escobar', 'Figueroa', 'Giménez', 'Herrera', 'Ibáñez', 'Juárez',
    'Ledesma', 'Medina', 'Navarro', 'Ojeda', 'Paz', 'Quiroga', 'Ríos', 'Sosa', 'Toledo', 'Urquiza'
  ];
  v_nombres text[] := array[
    'Lucía', 'Mateo', 'Sofía', 'Tomás', 'Valentina', 'Joaquín', 'Martina', 'Benjamín', 'Camila', 'Santiago',
    'Julieta', 'Lautaro', 'Florencia', 'Facundo', 'Agustina', 'Nicolás', 'Milagros', 'Franco', 'Abril', 'Thiago'
  ];
  -- Variantes de serie (§3.3, §3.4): tipo, intervalo, ordinal, semanas.
  -- 0: 4/mes (N=1) · 1: 2/mes (N=2) · 2: 1/mes (2º) · 3: 3/mes {1,2,3} · 4: 1/mes último (-1)
  -- 5: 1ª y 3ª {1,3} · 6: máximo 4 {1,2,3,4} · 7: cada 4 semanas · 8: cada 8 semanas · 9: cada 12 semanas
  -- 10: 3/mes {2,3,4} · 11: "Más" (dos series) · 12: sin horario fijo
  v_prof record;
  v_i integer;
  v_pac uuid;
  v_var integer;
  v_dia smallint;
  v_hora time;
  v_ancla date;
  v_activo boolean;
begin
  for v_prof in
    select p.id, p.zona_horaria, p.duracion_min, p.honorario,
      case p.plan when 'fundador' then 25 when 'starter' then 20 else 15 end as cantidad,
      p.limite
    from public.profesionales p
    order by p.id
  loop
    for v_i in 0 .. v_prof.cantidad - 1 loop
      -- B (límite 15): los pacientes 15 a 19 se crean dados de baja.
      v_activo := v_prof.limite is null or v_i < v_prof.limite;
      insert into public.pacientes (profesional_id, apellido, nombre, telefono, honorario, activo, nombre_tutor, telefono_tutor)
      values (
        v_prof.id,
        v_apellidos[1 + (v_i % 20)],
        v_nombres[1 + ((v_i * 7) % 20)],
        '+54911' || lpad((55550000 + (v_prof.honorario::integer % 97) * 100 + v_i)::text, 8, '0'),
        v_prof.honorario + (v_i % 3) * 500,
        v_activo,
        case when v_i % 9 = 4 then 'Responsable de prueba' end,
        case when v_i % 9 = 4 then '+5491155559' || lpad(v_i::text, 3, '0') end
      )
      returning id into v_pac;

      v_var := v_i % 13;
      continue when v_var = 12;  -- sin horario fijo

      -- Un horario distinto por paciente dentro del profesional: no hay choques.
      v_dia := (1 + (v_i % 5))::smallint;
      v_hora := time '09:00' + make_interval(hours => v_i / 5);
      v_ancla := date '2027-01-04' + (v_dia - 1);

      insert into public.recurrencias (profesional_id, paciente_id, tipo, dia_semana, hora_local, ancla,
        intervalo_semanas, ordinal, semanas, vigente_desde)
      values (
        v_prof.id, v_pac,
        case when v_var in (0, 1, 7, 8, 9, 11) then 'cada_n_semanas'
             when v_var in (2, 4) then 'mensual_ordinal'
             else 'semanas_del_mes' end,
        v_dia, v_hora,
        -- mensual_ordinal: el ancla es la primera ocurrencia (2º o último día de la semana de enero).
        case when v_var = 2 then v_ancla + 7 when v_var = 4 then v_ancla + 21 else v_ancla end,
        case v_var when 0 then 1 when 1 then 2 when 7 then 4 when 8 then 8 when 9 then 12 when 11 then 1 end::smallint,
        case v_var when 2 then 2 when 4 then -1 end::smallint,
        case v_var when 3 then array[1, 2, 3] when 5 then array[1, 3] when 6 then array[1, 2, 3, 4]
                   when 10 then array[2, 3, 4] end::smallint[],
        v_ancla
      );

      if v_var = 11 then
        -- "Más": segunda serie semanal el mismo día a las 18:00 (franja que no usa nadie más).
        insert into public.recurrencias (profesional_id, paciente_id, tipo, dia_semana, hora_local, ancla,
          intervalo_semanas, vigente_desde)
        values (v_prof.id, v_pac, 'cada_n_semanas', v_dia, time '18:00', v_ancla, 1, v_ancla);
      end if;
    end loop;
  end loop;

  -- Turnos de enero de 2027 de cada serie, con la regla de §3.6.
  insert into public.turnos (profesional_id, paciente_id, recurrencia_id, fecha_ocurrencia, origen, inicio, fin, honorario)
  select r.profesional_id, r.paciente_id, r.id, d::date, 'serie',
    (d::date + r.hora_local) at time zone p.zona_horaria,
    (d::date + r.hora_local + make_interval(mins => coalesce(r.duracion_min, pa.duracion_min, p.duracion_min)))
      at time zone p.zona_horaria,
    pa.honorario
  from public.recurrencias r
  join public.pacientes pa on pa.id = r.paciente_id and pa.activo
  join public.profesionales p on p.id = r.profesional_id
  cross join generate_series(date '2027-01-01', date '2027-01-31', interval '1 day') as d
  where extract(isodow from d) = r.dia_semana
    and d::date >= greatest(r.vigente_desde, r.ancla)
    and (
      (r.tipo = 'cada_n_semanas' and ((d::date - r.ancla) / 7) % r.intervalo_semanas = 0)
      or (r.tipo = 'mensual_ordinal' and (
            ceil(extract(day from d) / 7.0) = r.ordinal
            or (r.ordinal = -1 and extract(month from d + interval '7 days') <> extract(month from d))))
      or (r.tipo = 'semanas_del_mes' and ceil(extract(day from d) / 7.0)::smallint = any (r.semanas))
    );

  -- Una sesión extra por profesional (sábado 10:00) y una cancelada por el paciente.
  insert into public.turnos (profesional_id, paciente_id, origen, inicio, fin, honorario)
  select p.id, pa.id, 'extra',
    (date '2027-01-09' + time '10:00') at time zone p.zona_horaria,
    (date '2027-01-09' + time '10:00' + make_interval(mins => p.duracion_min)) at time zone p.zona_horaria,
    pa.honorario
  from public.profesionales p
  join lateral (
    select x.id, x.honorario from public.pacientes x where x.profesional_id = p.id and x.activo order by x.apellido limit 1
  ) pa on true;

  update public.turnos t
  set estado = 'cancelado_paciente'
  where t.id in (
    select distinct on (t2.profesional_id) t2.id from public.turnos t2 where t2.origen = 'serie'
    order by t2.profesional_id, t2.inicio
  );

  -- Alertas de ejemplo.
  insert into public.alertas (profesional_id, tipo, titulo)
  select p.id, 'conflicto', 'Alerta de prueba' from public.profesionales p;
end
$$;
