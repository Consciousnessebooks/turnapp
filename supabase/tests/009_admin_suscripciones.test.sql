-- Super Admin y suscripciones del portal (Fase 2c-2; ESPECIFICACION §4.7, §6.1, §6.7, §6.8, §7.4; N-28).
-- admin_*: anon, profesional y Super Admin con aal1 rechazados; con aal2 respuestas exactas, solo agregados (ningún
-- dato de pacientes en el texto de la respuesta), descartados fuera, suspender/reactivar con admin_log sin datos.
-- portal_guardar_suscripcion: hosts permitidos, rechazos anti-SSRF, claves, matriz 28000, reasignación, tope de 5 y
-- límite de 10 por hora. portal_confirmar_recepcion sin oráculo. Grants.
-- Datos propios del test; now() fijo dentro de la transacción.
begin;
create extension if not exists pgtap with schema extensions;

select plan(139);

-- ---------- Datos ----------
insert into auth.users (id, email, aud, role, last_sign_in_at) values
  ('a6000000-0000-4000-8000-0000000000ad', 'adm.qa@qa.test', 'authenticated', 'authenticated', null),
  ('a6000000-0000-4000-8000-00000000000a', 'adm.a@qa.test', 'authenticated', 'authenticated', '2026-11-30 12:00:00+00'),
  ('a6000000-0000-4000-8000-00000000000b', 'adm.b@qa.test', 'authenticated', 'authenticated', null);
insert into public.super_admin (user_id) values ('a6000000-0000-4000-8000-0000000000ad');
insert into public.profesionales (id, user_id, nombre, apellido, email, activo, plan, limite) values
  ('b6000000-0000-4000-8000-00000000000a', 'a6000000-0000-4000-8000-00000000000a', 'Profa', 'Admqa', 'adm.a@qa.test', true, 'starter', 30),
  ('b6000000-0000-4000-8000-00000000000b', 'a6000000-0000-4000-8000-00000000000b', 'Profb', 'Admqb', 'adm.b@qa.test', true, 'fundador', null),
  ('b6000000-0000-4000-8000-00000000000e', null, 'Invitada', 'Sincuenta', 'adm.inv@qa.test', false, 'fundador', null);
insert into public.pacientes (id, profesional_id, apellido, nombre, telefono, email, activo) values
  ('c6000000-0000-4000-8000-0000000000a1', 'b6000000-0000-4000-8000-00000000000a', 'Zamudioqa', 'Xiomaraqa', '+5491187654321', 'pac.qa@correo.test', true),
  ('c6000000-0000-4000-8000-0000000000a2', 'b6000000-0000-4000-8000-00000000000a', 'Quiroguaqa', 'Wilfredoqa', '+5491187654322', null, true),
  ('c6000000-0000-4000-8000-0000000000a3', 'b6000000-0000-4000-8000-00000000000a', 'Ugarteqa', 'Venancioqa', null, null, true),
  ('c6000000-0000-4000-8000-0000000000a4', 'b6000000-0000-4000-8000-00000000000a', 'Tolosaqa', 'Sinforosaqa', null, null, false),
  ('c6000000-0000-4000-8000-0000000000b1', 'b6000000-0000-4000-8000-00000000000b', 'Yrigoyenqa', 'Bu', null, null, true),
  ('c6000000-0000-4000-8000-0000000000b2', 'b6000000-0000-4000-8000-00000000000b', 'Bdos', 'Bd', null, null, true),
  ('c6000000-0000-4000-8000-0000000000b3', 'b6000000-0000-4000-8000-00000000000b', 'Btres', 'Bt', null, null, true),
  ('c6000000-0000-4000-8000-0000000000b4', 'b6000000-0000-4000-8000-00000000000b', 'Bcuatro', 'Bc', null, null, true),
  ('c6000000-0000-4000-8000-0000000000b5', 'b6000000-0000-4000-8000-00000000000b', 'Bcinco', 'Bci', null, null, true),
  ('c6000000-0000-4000-8000-0000000000b9', 'b6000000-0000-4000-8000-00000000000b', 'Bbaja', 'Bb', null, null, false),
  ('c6000000-0000-4000-8000-0000000000e1', 'b6000000-0000-4000-8000-00000000000e', 'Einv', 'Ei', null, null, true);
insert into public.paciente_notas (profesional_id, paciente_id, texto) values
  ('b6000000-0000-4000-8000-00000000000a', 'c6000000-0000-4000-8000-0000000000a1', 'Notasecretaqa');

create temporary table qa_tok (k text primary key, tok text not null);
grant select on qa_tok to anon, authenticated;
insert into qa_tok
select v.k, interno.crear_acceso(v.prof::uuid, v.pac::uuid, v.origen)
from (values
  ('a1_link', 'b6000000-0000-4000-8000-00000000000a', 'c6000000-0000-4000-8000-0000000000a1', 'link'),
  ('a2_disp', 'b6000000-0000-4000-8000-00000000000a', 'c6000000-0000-4000-8000-0000000000a2', 'dispositivo'),
  ('b1_t1', 'b6000000-0000-4000-8000-00000000000b', 'c6000000-0000-4000-8000-0000000000b1', 'dispositivo'),
  ('b1_t2', 'b6000000-0000-4000-8000-00000000000b', 'c6000000-0000-4000-8000-0000000000b1', 'dispositivo'),
  ('b1_t3', 'b6000000-0000-4000-8000-00000000000b', 'c6000000-0000-4000-8000-0000000000b1', 'dispositivo'),
  ('b2_u1', 'b6000000-0000-4000-8000-00000000000b', 'c6000000-0000-4000-8000-0000000000b2', 'dispositivo'),
  ('b3_v1', 'b6000000-0000-4000-8000-00000000000b', 'c6000000-0000-4000-8000-0000000000b3', 'dispositivo'),
  ('b4_w1', 'b6000000-0000-4000-8000-00000000000b', 'c6000000-0000-4000-8000-0000000000b4', 'dispositivo'),
  ('b4_w2', 'b6000000-0000-4000-8000-00000000000b', 'c6000000-0000-4000-8000-0000000000b4', 'dispositivo'),
  ('b5_h1', 'b6000000-0000-4000-8000-00000000000b', 'c6000000-0000-4000-8000-0000000000b5', 'dispositivo'),
  ('b5_h2', 'b6000000-0000-4000-8000-00000000000b', 'c6000000-0000-4000-8000-0000000000b5', 'dispositivo'),
  ('revocado', 'b6000000-0000-4000-8000-00000000000b', 'c6000000-0000-4000-8000-0000000000b5', 'dispositivo'),
  ('link_vencido', 'b6000000-0000-4000-8000-00000000000b', 'c6000000-0000-4000-8000-0000000000b5', 'link'),
  ('ics', 'b6000000-0000-4000-8000-00000000000b', 'c6000000-0000-4000-8000-0000000000b5', 'ics'),
  ('pac_inactivo', 'b6000000-0000-4000-8000-00000000000b', 'c6000000-0000-4000-8000-0000000000b9', 'dispositivo'),
  ('prof_inactivo', 'b6000000-0000-4000-8000-00000000000e', 'c6000000-0000-4000-8000-0000000000e1', 'dispositivo')
) as v (k, prof, pac, origen);
create temporary view qa_acc as
select q.k, a.* from qa_tok q join public.paciente_accesos a on a.token_hash = extensions.digest(q.tok, 'sha256');
update public.paciente_accesos set revocado = pg_catalog.now() where id = (select id from qa_acc where k = 'revocado');
update public.paciente_accesos set creado = pg_catalog.now() - interval '31 days' where id = (select id from qa_acc where k = 'link_vencido');

-- Claves válidas: p256dh = 65 bytes que empiezan con 0x04; auth = 16 bytes; base64url sin relleno.
create temporary table qa_k (k text primary key, v text);
grant select on qa_k to anon, authenticated;
insert into qa_k
select x.k, pg_catalog.rtrim(pg_catalog.translate(pg_catalog.replace(pg_catalog.encode(x.b, 'base64'), E'\n', ''), '+/', '-_'), '=')
from (values
  ('p256dh', '\x04'::bytea || pg_catalog.decode(pg_catalog.repeat('ab', 64), 'hex')),
  ('auth', pg_catalog.decode(pg_catalog.repeat('cd', 16), 'hex')),
  ('p256dh_64', '\x04'::bytea || pg_catalog.decode(pg_catalog.repeat('ab', 63), 'hex')),
  ('p256dh_05', '\x05'::bytea || pg_catalog.decode(pg_catalog.repeat('ab', 64), 'hex')),
  ('auth_15', pg_catalog.decode(pg_catalog.repeat('cd', 15), 'hex'))
) as x (k, b);

-- Suscripciones y avisos de A para el resumen.
insert into public.suscripciones_push (id, endpoint, p256dh, auth, profesional_id, paciente_id, acceso_id)
values
  ('d6000000-0000-4000-8000-0000000000a2', 'https://fcm.googleapis.com/fcm/send/qa-a2', (select v from qa_k where k = 'p256dh'), (select v from qa_k where k = 'auth'),
   'b6000000-0000-4000-8000-00000000000a', 'c6000000-0000-4000-8000-0000000000a2', (select id from qa_acc where k = 'a2_disp')),
  ('d6000000-0000-4000-8000-0000000000af', 'https://fcm.googleapis.com/fcm/send/qa-prof-a', (select v from qa_k where k = 'p256dh'), (select v from qa_k where k = 'auth'),
   'b6000000-0000-4000-8000-00000000000a', null, null),
  ('d6000000-0000-4000-8000-0000000000bf', 'https://fcm.googleapis.com/fcm/send/qa-prof-b', (select v from qa_k where k = 'p256dh'), (select v from qa_k where k = 'auth'),
   'b6000000-0000-4000-8000-00000000000b', null, null);
insert into public.notificaciones (id, profesional_id, paciente_id, destinatario, tipo, dedupe_key, titulo, cuerpo, estado, expira_en) values
  ('f6000000-0000-4000-8000-0000000000a1', 'b6000000-0000-4000-8000-00000000000a', 'c6000000-0000-4000-8000-0000000000a2', 'paciente', 'cambio', 'qa:a1', 'Zamudioqa titulo', 'Zamudioqa cuerpo', 'pendiente', pg_catalog.now() + interval '1 day'),
  ('f6000000-0000-4000-8000-0000000000a2', 'b6000000-0000-4000-8000-00000000000a', 'c6000000-0000-4000-8000-0000000000a2', 'paciente', 'cambio', 'qa:a2', 'T', 'C', 'reintentar', pg_catalog.now() + interval '1 day'),
  ('f6000000-0000-4000-8000-0000000000a3', 'b6000000-0000-4000-8000-00000000000a', 'c6000000-0000-4000-8000-0000000000a2', 'paciente', 'cambio', 'qa:a3', 'T', 'C', 'entregada', pg_catalog.now() + interval '1 day'),
  ('f6000000-0000-4000-8000-0000000000b1', 'b6000000-0000-4000-8000-00000000000b', 'c6000000-0000-4000-8000-0000000000b1', 'paciente', 'cambio', 'qa:b1', 'T', 'C', 'entregada', pg_catalog.now() + interval '1 day'),
  ('f6000000-0000-4000-8000-0000000000b2', 'b6000000-0000-4000-8000-00000000000b', 'c6000000-0000-4000-8000-0000000000b2', 'paciente', 'cambio', 'qa:b2', 'T', 'C', 'entregada', pg_catalog.now() + interval '1 day'),
  ('f6000000-0000-4000-8000-0000000000b3', 'b6000000-0000-4000-8000-00000000000b', 'c6000000-0000-4000-8000-0000000000b1', 'profesional', 'cambio', 'qa:b3', 'T', 'C', 'entregada', pg_catalog.now() + interval '1 day');
insert into public.push_log (notificacion_id, suscripcion_id, intento, http_status) values
  ('f6000000-0000-4000-8000-0000000000a3', 'd6000000-0000-4000-8000-0000000000a2', 1, 201),
  ('f6000000-0000-4000-8000-0000000000a3', 'd6000000-0000-4000-8000-0000000000af', 1, null);
insert into public.turnos (id, profesional_id, paciente_id, origen, inicio, fin, honorario, estado)
values ('e6000000-0000-4000-8000-0000000000a1', 'b6000000-0000-4000-8000-00000000000a', 'c6000000-0000-4000-8000-0000000000a1', 'extra',
        pg_catalog.now() + interval '2 days', pg_catalog.now() + interval '2 days 50 minutes', 9000, 'confirmado');

create temporary table qa_r (k text primary key, v jsonb);
grant select, insert on qa_r to anon, authenticated;

-- ---------- 1. Matriz de rechazo de admin_* ----------
create temporary table qa_admin (nombre text, sql text);
insert into qa_admin values
  ('admin_profesionales', 'select public.admin_profesionales()'),
  ('admin_resumen_profesional', 'select public.admin_resumen_profesional(''b6000000-0000-4000-8000-00000000000a'')'),
  ('admin_dashboard', 'select public.admin_dashboard()'),
  ('admin_plataforma', 'select public.admin_plataforma()'),
  ('admin_suspender_profesional', 'select public.admin_suspender_profesional(''b6000000-0000-4000-8000-00000000000b'')'),
  ('admin_reactivar_profesional', 'select public.admin_reactivar_profesional(''b6000000-0000-4000-8000-00000000000b'')');
grant select on qa_admin to anon, authenticated;
set local role anon;
select throws_ok(sql, '42501', null, nombre || ': anon no ejecuta') from qa_admin order by nombre;
reset role;
set local role authenticated;
set local request.jwt.claims to '{"sub":"a6000000-0000-4000-8000-00000000000a","role":"authenticated","aal":"aal2"}';
select throws_ok(sql, '42501', 'sin_permiso', nombre || ': un profesional (aun con aal2) no es Super Admin') from qa_admin order by nombre;
set local request.jwt.claims to '{"sub":"a6000000-0000-4000-8000-0000000000ad","role":"authenticated","aal":"aal1"}';
select throws_ok(sql, '42501', 'sin_permiso', nombre || ': Super Admin con aal1 rechazado') from qa_admin order by nombre;
reset role;
select is((select pg_catalog.count(*) from public.profesionales where id = 'b6000000-0000-4000-8000-00000000000b' and activo), 1::bigint,
  'ningún rechazo suspendió a B');
select is((select pg_catalog.count(*) from public.admin_log where entidad_id = 'b6000000-0000-4000-8000-00000000000b'), 0::bigint,
  'los rechazos no escriben admin_log');

-- ---------- 2. Lecturas con aal2 ----------
set local role authenticated;
set local request.jwt.claims to '{"sub":"a6000000-0000-4000-8000-0000000000ad","role":"authenticated","aal":"aal2"}';
insert into qa_r select 'profesionales', public.admin_profesionales();
insert into qa_r select 'resumen_a', public.admin_resumen_profesional('b6000000-0000-4000-8000-00000000000a');
insert into qa_r select 'resumen_e', public.admin_resumen_profesional('b6000000-0000-4000-8000-00000000000e');
insert into qa_r select 'dashboard', public.admin_dashboard();
insert into qa_r select 'plataforma', public.admin_plataforma();
select throws_ok($$ select public.admin_resumen_profesional('b6000000-0000-4000-8000-0000000000ff') $$, '22023', 'profesional_inexistente',
  'resumen de un profesional inexistente');
select throws_ok($$ select public.admin_suspender_profesional('b6000000-0000-4000-8000-0000000000ff') $$, '22023', 'profesional_inexistente',
  'suspender un profesional inexistente');
select throws_ok($$ select public.admin_reactivar_profesional('b6000000-0000-4000-8000-0000000000ff') $$, '22023', 'profesional_inexistente',
  'reactivar un profesional inexistente');
reset role;

select is(
  (select e from qa_r, pg_catalog.jsonb_array_elements(v) e where k = 'profesionales' and e ->> 'id' = 'b6000000-0000-4000-8000-00000000000a'),
  (select pg_catalog.jsonb_build_object('id', 'b6000000-0000-4000-8000-00000000000a', 'nombre', 'Profa', 'apellido', 'Admqa', 'email', 'adm.a@qa.test',
     'estado', 'activo', 'plan', 'starter', 'limite', 30, 'creado', p.creado, 'pacientes_activos', 3)
   from public.profesionales p where p.id = 'b6000000-0000-4000-8000-00000000000a'),
  'admin_profesionales: fila exacta de A (3 pacientes activos, sin la de baja)');
select is(
  (select pg_catalog.array_agg(e ->> 'estado' order by e ->> 'id') from qa_r, pg_catalog.jsonb_array_elements(v) e
   where k = 'profesionales' and e ->> 'id' like 'b6000000-%'),
  array['activo', 'activo', 'invitado'], 'estados: activo, activo e invitado (sin cuenta)');
select is((select v from qa_r where k = 'resumen_a'),
  '{"pacientes_activos":3,"accesos":{"sin_acceso":1,"link_sin_abrir":1,"abiertos":1},"pacientes_con_avisos":1,"dispositivos_profesional":1,
    "envios_7_dias":{"pendiente":1,"reintentar":1,"entregada":1},"codigos_7_dias":{"201":1,"red":1},"ultimo_ingreso":"2026-11-30T12:00:00+00:00"}'::jsonb,
  'admin_resumen_profesional de A: números exactos');
select is((select v from qa_r where k = 'resumen_e'),
  '{"pacientes_activos":1,"accesos":{"sin_acceso":0,"link_sin_abrir":0,"abiertos":1},"pacientes_con_avisos":0,"dispositivos_profesional":0,
    "envios_7_dias":{},"codigos_7_dias":{},"ultimo_ingreso":null}'::jsonb,
  'resumen de un invitado: sin envíos ni último ingreso');
select is((select pg_catalog.array_agg(x order by x) from qa_r, pg_catalog.jsonb_object_keys(v) x where k = 'dashboard'),
  array['avisos_7_dias', 'cancelaciones_30_dias', 'pacientes_activos', 'pacientes_con_avisos', 'profesionales', 'suscripciones_activas', 'turnos_proximos_7_dias'],
  'admin_dashboard: claves exactas');
select is((select v -> 'pacientes_activos' from qa_r where k = 'dashboard'), pg_catalog.to_jsonb((select pg_catalog.count(*) from public.pacientes where activo)),
  'admin_dashboard: pacientes activos de toda la plataforma');
select is((select v -> 'profesionales' from qa_r where k = 'dashboard'),
  (select pg_catalog.jsonb_build_object('invitados', pg_catalog.count(*) filter (where user_id is null),
     'activos', pg_catalog.count(*) filter (where user_id is not null and activo),
     'suspendidos', pg_catalog.count(*) filter (where user_id is not null and not activo)) from public.profesionales),
  'admin_dashboard: profesionales por estado');
select is((select pg_catalog.array_agg(x order by x) from qa_r, pg_catalog.jsonb_object_keys(v) x where k = 'plataforma'),
  array['cola', 'feriados', 'jobs', 'version_minima'], 'admin_plataforma: claves exactas');
select ok((select v -> 'jobs' ? 'limpiar-accesos-portal' and v ->> 'version_minima' = '0.0.0' from qa_r where k = 'plataforma'),
  'admin_plataforma: lista los jobs de pg_cron y version_minima');

-- Ningún dato de pacientes (de este test ni del seed) en el texto de las respuestas. Se ignoran valores que coinciden
-- con datos de un profesional (que la tab Profesionales sí muestra) y textos de menos de 4 caracteres.
create temporary table qa_prohibidos as
select distinct x.valor from (
  select pa.apellido as valor from public.pacientes pa
  union all select pa.nombre from public.pacientes pa
  union all select pa.telefono from public.pacientes pa
  union all select pa.email from public.pacientes pa
  union all select pa.id::text from public.pacientes pa
  union all select pa.telefono_tutor from public.pacientes pa
  union all select pa.nombre_tutor from public.pacientes pa
  union all select n.texto from public.paciente_notas n
) x
where x.valor is not null and pg_catalog.length(x.valor) >= 4
  and x.valor not in (select p.nombre from public.profesionales p union select p.apellido from public.profesionales p
                      union select p.email from public.profesionales p);
select is(
  (select pg_catalog.array_agg(r.k || ': ' || p.valor order by r.k, p.valor) from qa_r r join qa_prohibidos p on pg_catalog.strpos(r.v::text, p.valor) > 0
   where r.k in ('profesionales', 'resumen_a', 'resumen_e', 'dashboard', 'plataforma')),
  null, 'las 4 lecturas no contienen nombres, apellidos, teléfonos, emails, ids ni notas de pacientes');
select ok((select pg_catalog.count(*) > 50 from qa_prohibidos), 'el control de texto compara contra todos los pacientes (incluido el seed)');

-- Descartados fuera de cancelaciones_30_dias.
insert into public.turnos (id, profesional_id, paciente_id, origen, inicio, fin, honorario, estado) values
  ('e6000000-0000-4000-8000-0000000000a2', 'b6000000-0000-4000-8000-00000000000a', 'c6000000-0000-4000-8000-0000000000a1', 'extra',
   pg_catalog.now() + interval '3 days', pg_catalog.now() + interval '3 days 50 minutes', 9000, 'cancelado_profesional'),
  ('e6000000-0000-4000-8000-0000000000a3', 'b6000000-0000-4000-8000-00000000000a', 'c6000000-0000-4000-8000-0000000000a1', 'extra',
   pg_catalog.now() + interval '4 days', pg_catalog.now() + interval '4 days 50 minutes', 9000, 'cancelado_profesional');
insert into public.turnos_eventos (turno_id, profesional_id, actor, evento)
values ('e6000000-0000-4000-8000-0000000000a2', 'b6000000-0000-4000-8000-00000000000a', 'profesional', 'conflicto_descartado');
set local role authenticated;
set local request.jwt.claims to '{"sub":"a6000000-0000-4000-8000-0000000000ad","role":"authenticated","aal":"aal2"}';
insert into qa_r select 'dashboard2', public.admin_dashboard();
reset role;
select is(
  coalesce((select (v -> 'cancelaciones_30_dias' ->> 'cancelado_profesional')::integer from qa_r where k = 'dashboard2'), 0)
    - coalesce((select (v -> 'cancelaciones_30_dias' ->> 'cancelado_profesional')::integer from qa_r where k = 'dashboard'), 0),
  1, 'cancelaciones_30_dias suma el cancelado normal y no el descartado');
select is(
  (select (v ->> 'turnos_proximos_7_dias')::integer from qa_r where k = 'dashboard2') - (select (v ->> 'turnos_proximos_7_dias')::integer from qa_r where k = 'dashboard'),
  0, 'turnos_proximos_7_dias no cuenta cancelados');

-- ---------- 3. Suspender y reactivar ----------
set local role authenticated;
set local request.jwt.claims to '{"sub":"a6000000-0000-4000-8000-0000000000ad","role":"authenticated","aal":"aal2"}';
select is(public.admin_suspender_profesional('b6000000-0000-4000-8000-00000000000a'),
  '{"estado":"suspendido","suscripciones_desactivadas":2,"avisos_descartados":2}'::jsonb, 'suspender A: 2 suscripciones y 2 avisos pendientes');
select is(public.admin_suspender_profesional('b6000000-0000-4000-8000-00000000000a'),
  '{"estado":"suspendido","suscripciones_desactivadas":0,"avisos_descartados":0}'::jsonb, 'suspender otra vez es idempotente');
select throws_ok($$ select public.admin_reactivar_profesional('b6000000-0000-4000-8000-00000000000e') $$, 'P0001', 'profesional_invitado',
  'un invitado no se reactiva');
reset role;
select is((select activo from public.profesionales where id = 'b6000000-0000-4000-8000-00000000000a'), false, 'A queda inactivo');
select is((select pg_catalog.count(*) from public.suscripciones_push where profesional_id = 'b6000000-0000-4000-8000-00000000000a' and activa), 0::bigint,
  'todas las suscripciones del consultorio (profesional y pacientes) quedan inactivas');
select is(
  (select pg_catalog.array_agg(estado || ' ' || (terminada_en is not null)::text order by id) from public.notificaciones where profesional_id = 'b6000000-0000-4000-8000-00000000000a'),
  array['descartada true', 'descartada true', 'entregada false'], 'pendiente y reintentar se descartan; la entregada no se toca');
select is((select pg_catalog.count(*) from public.suscripciones_push where profesional_id = 'b6000000-0000-4000-8000-00000000000b' and activa), 1::bigint,
  'las suscripciones de B no se tocan');
select is(
  (select pg_catalog.array_agg(accion || ' ' || entidad || ' ' || (admin_user_id = 'a6000000-0000-4000-8000-0000000000ad')::text || ' ' || detalle::text order by id)
   from public.admin_log where entidad_id = 'b6000000-0000-4000-8000-00000000000a'),
  array['suspender_profesional profesional true {"avisos_descartados": 2, "ya_estaba_inactivo": false, "suscripciones_desactivadas": 2}',
        'suspender_profesional profesional true {"avisos_descartados": 0, "ya_estaba_inactivo": true, "suscripciones_desactivadas": 0}'],
  'admin_log de la suspensión solo con contadores');
select is(
  (select pg_catalog.count(*) from public.admin_log l join qa_prohibidos p on pg_catalog.strpos(l.detalle::text, p.valor) > 0), 0::bigint,
  'admin_log no tiene datos de pacientes');
set local role anon;
select throws_ok($$ select public.portal_ver((select tok from qa_tok where k = 'a2_disp')) $$, '28000', 'acceso_invalido',
  'con el profesional suspendido el portal de su paciente da 28000');
reset role;
set local role authenticated;
set local request.jwt.claims to '{"sub":"a6000000-0000-4000-8000-00000000000a","role":"authenticated","aal":"aal1"}';
select is((select pg_catalog.count(*) from public.pacientes), 0::bigint, 'el profesional suspendido no ve sus pacientes');
set local request.jwt.claims to '{"sub":"a6000000-0000-4000-8000-0000000000ad","role":"authenticated","aal":"aal2"}';
select is(public.admin_reactivar_profesional('b6000000-0000-4000-8000-00000000000a'), '{"estado":"activo"}'::jsonb, 'reactivar A');
select is(public.admin_reactivar_profesional('b6000000-0000-4000-8000-00000000000a'), '{"estado":"activo"}'::jsonb, 'reactivar otra vez es idempotente');
reset role;
select is((select activo from public.profesionales where id = 'b6000000-0000-4000-8000-00000000000a'), true, 'A vuelve a estar activo');
select is((select pg_catalog.count(*) from public.suscripciones_push where profesional_id = 'b6000000-0000-4000-8000-00000000000a' and activa), 0::bigint,
  'reactivar no reactiva suscripciones');
select is(
  (select pg_catalog.array_agg(detalle::text order by id) from public.admin_log where entidad_id = 'b6000000-0000-4000-8000-00000000000a' and accion = 'reactivar_profesional'),
  array['{"ya_estaba_activo": false}', '{"ya_estaba_activo": true}'], 'admin_log de la reactivación');
select lives_ok($$ select public.portal_ver((select tok from qa_tok where k = 'a2_disp')) $$, 'el portal vuelve a responder');
set local role anon;
select lives_ok($$ select public.portal_guardar_suscripcion((select tok from qa_tok where k = 'a2_disp'), 'https://fcm.googleapis.com/fcm/send/qa-a2',
  (select v from qa_k where k = 'p256dh'), (select v from qa_k where k = 'auth')) $$, 'el dispositivo vuelve a guardar su suscripción');
reset role;
select is((select activa from public.suscripciones_push where id = 'd6000000-0000-4000-8000-0000000000a2'), true, 'guardarla otra vez la reactiva');

-- ---------- 4. portal_guardar_suscripcion: hosts ----------
set local role anon;
select is(
  public.portal_guardar_suscripcion(q.tok, e.endpoint, (select v from qa_k where k = 'p256dh'), (select v from qa_k where k = 'auth'), 'qa'),
  '{"activa":true}'::jsonb, 'host permitido: ' || e.endpoint)
from qa_tok q, (values
  (1, 'https://fcm.googleapis.com/fcm/send/qa1'),
  (2, 'https://updates.push.services.mozilla.com/wpush/v2/qa2'),
  (3, 'https://web.push.apple.com/qa3'),
  (4, 'https://wns2-par02p.notify.windows.com/w/?token=qa4'),
  (5, 'https://FCM.GOOGLEAPIS.COM/fcm/send/qa5')
) as e (o, endpoint)
where q.k = 'b5_h1' order by e.o;
select throws_ok(
  pg_catalog.format('select public.portal_guardar_suscripcion((select tok from qa_tok where k = %L), %L, (select v from qa_k where k = ''p256dh''), (select v from qa_k where k = ''auth''))',
    'b5_h2', e.endpoint),
  '22023', 'endpoint_invalido', 'endpoint rechazado: ' || e.caso)
from (values
  (1, 'http', 'http://fcm.googleapis.com/fcm/send/x'),
  (2, 'host externo', 'https://evil.example.com/fcm/send/x'),
  (3, 'host parecido con sufijo', 'https://fcm.googleapis.com.evil.com/x'),
  (4, 'host que termina igual sin punto', 'https://evilfcm.googleapis.com/x'),
  (5, 'con usuario', 'https://usuario@fcm.googleapis.com/x'),
  (6, 'con puerto', 'https://fcm.googleapis.com:443/x'),
  (7, 'con fragmento', 'https://fcm.googleapis.com/x#y'),
  (8, 'de más de 1000 caracteres', 'https://fcm.googleapis.com/' || pg_catalog.repeat('a', 1000)),
  (9, 'nulo', null),
  (10, 'sin ruta', 'https://fcm.googleapis.com'),
  (11, 'con espacios', 'https://fcm.googleapis.com/a b'),
  (12, 'IP', 'https://127.0.0.1/x'),
  (13, 'con barra invertida', 'https://fcm.googleapis.com\@evil.com/x'),
  (14, 'host que empieza con punto', 'https://.fcm.googleapis.com/x'),
  (15, 'host con etiqueta vacía', 'https://a..fcm.googleapis.com/x'),
  (16, 'host con etiqueta de solo guion', 'https://-.push.apple.com/x')
) as e (o, caso, endpoint)
order by e.o;
select is(
  public.portal_guardar_suscripcion((select tok from qa_tok where k = 'b5_h2'), 'https://fcm.googleapis.com/' || pg_catalog.repeat('a', 973),
    (select v from qa_k where k = 'p256dh'), (select v from qa_k where k = 'auth')),
  '{"activa":true}'::jsonb, 'un endpoint de exactamente 1000 caracteres se acepta');
-- Claves.
select throws_ok(
  pg_catalog.format('select public.portal_guardar_suscripcion((select tok from qa_tok where k = ''b5_h2''), ''https://fcm.googleapis.com/fcm/send/qa-claves'', %L, %L)', c.p, c.a),
  '22023', 'claves_invalidas', 'claves rechazadas: ' || c.caso)
from (values
  (1, 'p256dh de 64 bytes', (select v from qa_k where k = 'p256dh_64'), (select v from qa_k where k = 'auth')),
  (2, 'p256dh sin 0x04', (select v from qa_k where k = 'p256dh_05'), (select v from qa_k where k = 'auth')),
  (3, 'p256dh no base64url', pg_catalog.repeat('!', 87), (select v from qa_k where k = 'auth')),
  (4, 'p256dh nulo', null, (select v from qa_k where k = 'auth')),
  (5, 'auth de 15 bytes', (select v from qa_k where k = 'p256dh'), (select v from qa_k where k = 'auth_15')),
  (6, 'auth nulo', (select v from qa_k where k = 'p256dh'), null),
  (7, 'auth no base64url', (select v from qa_k where k = 'p256dh'), '%%%%%%%%%%%%%%%%%%%%%%')
) as c (o, caso, p, a)
order by c.o;
reset role;
select is((select pg_catalog.count(*) from public.suscripciones_push where paciente_id = 'c6000000-0000-4000-8000-0000000000b5'), 5::bigint,
  'B5 tiene 5 suscripciones: el tope borró la más vieja al guardar la sexta y los rechazos no guardaron nada');

-- ---------- 5. Matriz 28000 de las portal_* nuevas ----------
set local role anon;
select throws_ok(pg_catalog.format(f.sql, c.tok), '28000', 'acceso_invalido', f.nombre || ' rechaza el token ' || c.caso)
from (values
  ('portal_guardar_suscripcion', 'select public.portal_guardar_suscripcion(%L, ''https://fcm.googleapis.com/fcm/send/qa-m'', (select v from qa_k where k = ''p256dh''), (select v from qa_k where k = ''auth''))'),
  ('portal_confirmar_recepcion', 'select public.portal_confirmar_recepcion(%L, ''f6000000-0000-4000-8000-0000000000b1'')')
) as f (nombre, sql)
cross join (
  select 'nulo' as caso, null::text as tok, 0 as o
  union all select 'mal formado', 'abc', 1
  union all select 'inexistente', pg_catalog.repeat('A', 43), 2
  union all select 'revocado', (select tok from qa_tok where k = 'revocado'), 3
  union all select 'link de 31 días', (select tok from qa_tok where k = 'link_vencido'), 4
  union all select 'de origen ics', (select tok from qa_tok where k = 'ics'), 5
  union all select 'de paciente dado de baja', (select tok from qa_tok where k = 'pac_inactivo'), 6
  union all select 'de profesional inactivo', (select tok from qa_tok where k = 'prof_inactivo'), 7
) c
order by f.nombre, c.o;
reset role;
select is((select pg_catalog.count(*) from public.suscripciones_push where endpoint = 'https://fcm.googleapis.com/fcm/send/qa-m'), 0::bigint,
  'ningún token rechazado guardó una suscripción');
select is((select recibida_en from public.notificaciones where id = 'f6000000-0000-4000-8000-0000000000b1'), null, 'ningún token rechazado confirmó');

-- ---------- 6. Reasignación del endpoint ----------
set local role anon;
select lives_ok($$ select public.portal_guardar_suscripcion((select tok from qa_tok where k = 'b1_t1'), 'https://fcm.googleapis.com/fcm/send/qa-e',
  (select v from qa_k where k = 'p256dh'), (select v from qa_k where k = 'auth')) $$, 'B1 guarda un endpoint');
select lives_ok($$ select public.portal_guardar_suscripcion((select tok from qa_tok where k = 'b1_t1'), 'https://fcm.googleapis.com/fcm/send/qa-e',
  (select v from qa_k where k = 'p256dh'), (select v from qa_k where k = 'auth')) $$, 'el mismo acceso lo guarda otra vez');
reset role;
select is((select pg_catalog.count(*) from public.admin_log where accion = 'suscripcion_reasignada'), 0::bigint,
  'guardar dos veces desde el mismo acceso no reasigna');
set local role anon;
select lives_ok($$ select public.portal_guardar_suscripcion((select tok from qa_tok where k = 'b2_u1'), 'https://fcm.googleapis.com/fcm/send/qa-e',
  (select v from qa_k where k = 'p256dh'), (select v from qa_k where k = 'auth')) $$, 'otro paciente guarda el mismo endpoint');
reset role;
create temporary table qa_foto_sus as
select s.endpoint, pg_catalog.md5(s::text) as h from public.suscripciones_push s
where s.endpoint in ('https://fcm.googleapis.com/fcm/send/qa-prof-b', 'https://fcm.googleapis.com/fcm/send/qa-a2',
                     'https://fcm.googleapis.com/fcm/send/qa-prof-a');
select is((select pg_catalog.count(*) from qa_foto_sus), 3::bigint, 'foto de las suscripciones ajenas (profesional de B, paciente y profesional de A)');
set local role anon;
select throws_ok($$ select public.portal_guardar_suscripcion((select tok from qa_tok where k = 'b2_u1'), 'https://fcm.googleapis.com/fcm/send/qa-prof-b',
  (select v from qa_k where k = 'p256dh'), (select v from qa_k where k = 'auth')) $$, '22023', 'endpoint_en_uso',
  'un paciente no se queda con el endpoint de su profesional');
select throws_ok($$ select public.portal_guardar_suscripcion((select tok from qa_tok where k = 'b2_u1'), 'https://fcm.googleapis.com/fcm/send/qa-a2',
  (select v from qa_k where k = 'p256dh'), (select v from qa_k where k = 'auth')) $$, '22023', 'endpoint_en_uso',
  'un paciente no se queda con el endpoint de un paciente de otro consultorio');
select throws_ok($$ select public.portal_guardar_suscripcion((select tok from qa_tok where k = 'b2_u1'), 'https://fcm.googleapis.com/fcm/send/qa-prof-a',
  (select v from qa_k where k = 'p256dh'), (select v from qa_k where k = 'auth')) $$, '22023', 'endpoint_en_uso',
  'un paciente no se queda con el endpoint del profesional de otro consultorio');
reset role;
select is(
  (select pg_catalog.count(*) from qa_foto_sus f join public.suscripciones_push s on s.endpoint = f.endpoint
   where pg_catalog.md5(s::text) = f.h),
  3::bigint, 'endpoint_en_uso no toca ninguna de esas filas');
select is(
  (select pg_catalog.array_agg(s.endpoint || ' ' || s.paciente_id || ' ' || (s.acceso_id = (select id from qa_acc where k = 'b2_u1'))::text)
   from public.suscripciones_push s where s.endpoint = 'https://fcm.googleapis.com/fcm/send/qa-e'),
  array['https://fcm.googleapis.com/fcm/send/qa-e c6000000-0000-4000-8000-0000000000b2 true'],
  'entre pacientes del mismo profesional el endpoint pasa al último que lo guarda (una sola fila)');
select is(
  (select pg_catalog.array_agg(l.entidad || ' ' || (l.admin_user_id is null)::text || ' ' || l.detalle::text order by l.id)
   from public.admin_log l where l.accion = 'suscripcion_reasignada'),
  array['suscripcion true {"mismo_profesional": true, "era_del_profesional": false}'],
  'una sola reasignación en admin_log, sin datos; los rechazos no escriben');
select is(
  (select pg_catalog.array_agg(l.entidad_id::text) from public.admin_log l where l.accion = 'suscripcion_reasignada'),
  (select pg_catalog.array_agg(s.id::text) from public.suscripciones_push s where s.endpoint = 'https://fcm.googleapis.com/fcm/send/qa-e'),
  'admin_log apunta a la suscripción, no al paciente');

-- ---------- 7. Tope de 5 activas por paciente ----------
insert into public.suscripciones_push (endpoint, p256dh, auth, profesional_id, paciente_id, acceso_id, ultimo_visto)
select 'https://fcm.googleapis.com/fcm/send/qa-v' || i, (select v from qa_k where k = 'p256dh'), (select v from qa_k where k = 'auth'),
       'b6000000-0000-4000-8000-00000000000b', 'c6000000-0000-4000-8000-0000000000b3', (select id from qa_acc where k = 'b3_v1'),
       pg_catalog.now() - (i || ' days')::interval
from pg_catalog.generate_series(1, 5) i;
set local role anon;
select lives_ok($$ select public.portal_guardar_suscripcion((select tok from qa_tok where k = 'b3_v1'), 'https://fcm.googleapis.com/fcm/send/qa-v0',
  (select v from qa_k where k = 'p256dh'), (select v from qa_k where k = 'auth')) $$, 'sexta suscripción del paciente');
reset role;
select is(
  (select pg_catalog.array_agg(substring(endpoint from 'qa-v[0-9]') order by endpoint) from public.suscripciones_push
   where paciente_id = 'c6000000-0000-4000-8000-0000000000b3' and activa),
  array['qa-v0', 'qa-v1', 'qa-v2', 'qa-v3', 'qa-v4'], 'quedan 5 activas: se borró la de uso más viejo');

-- ---------- 8. Límite de 10 por hora por token ----------
set local role anon;
select lives_ok($$ select public.portal_guardar_suscripcion((select tok from qa_tok where k = 'b4_w1'), 'https://fcm.googleapis.com/fcm/send/qa-w',
  (select v from qa_k where k = 'p256dh'), (select v from qa_k where k = 'auth')) from pg_catalog.generate_series(1, 10) $$, '10 guardados en la hora pasan');
select throws_ok($$ select public.portal_guardar_suscripcion((select tok from qa_tok where k = 'b4_w1'), 'https://fcm.googleapis.com/fcm/send/qa-w',
  (select v from qa_k where k = 'p256dh'), (select v from qa_k where k = 'auth')) $$, 'P0001', 'limite_llamadas', 'el guardado 11 corta con limite_llamadas');
select lives_ok($$ select public.portal_registrar_privacidad((select tok from qa_tok where k = 'b4_w1'), '2026-1') $$,
  'el límite de suscripciones no bloquea otras escrituras del token (va por 11 de 20)');
select lives_ok($$ select public.portal_guardar_suscripcion((select tok from qa_tok where k = 'b4_w2'), 'https://fcm.googleapis.com/fcm/send/qa-w2',
  (select v from qa_k where k = 'p256dh'), (select v from qa_k where k = 'auth')) $$, 'otro token del mismo paciente guarda');
reset role;
select is(
  (select l.escrituras from interno.limites_portal l, qa_acc a where a.k = 'b4_w1' and l.token_hash = a.token_hash), 11,
  'el guardado cuenta también en las 20 por token de N-27');
update interno.limites_portal l set escrituras = 20 from qa_acc a where a.k = 'b4_w2' and l.token_hash = a.token_hash;
set local role anon;
select throws_ok($$ select public.portal_guardar_suscripcion((select tok from qa_tok where k = 'b4_w2'), 'https://fcm.googleapis.com/fcm/send/qa-w2',
  (select v from qa_k where k = 'p256dh'), (select v from qa_k where k = 'auth')) $$, 'P0001', 'limite_llamadas',
  'con 20 escrituras del token (N-27) el guardado corta aunque lleve 1 de 10');
reset role;
update interno.limites_portal_paciente set escrituras = 40 where paciente_id = 'c6000000-0000-4000-8000-0000000000b3';
set local role anon;
select throws_ok($$ select public.portal_guardar_suscripcion((select tok from qa_tok where k = 'b3_v1'), 'https://fcm.googleapis.com/fcm/send/qa-v0',
  (select v from qa_k where k = 'p256dh'), (select v from qa_k where k = 'auth')) $$, 'P0001', 'limite_llamadas',
  'con 40 escrituras del paciente (N-27) el guardado corta');
reset role;

-- ---------- 9. portal_confirmar_recepcion ----------
update public.suscripciones_push set ultimo_visto = pg_catalog.now() - interval '5 days' where paciente_id = 'c6000000-0000-4000-8000-0000000000b1';
insert into public.suscripciones_push (endpoint, p256dh, auth, profesional_id, paciente_id, acceso_id, ultimo_visto)
values ('https://fcm.googleapis.com/fcm/send/qa-t2', (select v from qa_k where k = 'p256dh'), (select v from qa_k where k = 'auth'),
        'b6000000-0000-4000-8000-00000000000b', 'c6000000-0000-4000-8000-0000000000b1', (select id from qa_acc where k = 'b1_t2'), pg_catalog.now() - interval '5 days'),
       ('https://fcm.googleapis.com/fcm/send/qa-t3', (select v from qa_k where k = 'p256dh'), (select v from qa_k where k = 'auth'),
        'b6000000-0000-4000-8000-00000000000b', 'c6000000-0000-4000-8000-0000000000b1', (select id from qa_acc where k = 'b1_t3'), pg_catalog.now() - interval '5 days');
create temporary table qa_foto as
select pg_catalog.md5(pg_catalog.string_agg(id::text || coalesce(recibida_en::text, '-') || estado, ',' order by id)) as h
from public.notificaciones where id <> 'f6000000-0000-4000-8000-0000000000b1';
set local role anon;
select is(public.portal_confirmar_recepcion((select tok from qa_tok where k = 'b1_t2'), 'f6000000-0000-4000-8000-0000000000b1')::text, '',
  'confirmar un aviso propio no devuelve nada');
select is(public.portal_confirmar_recepcion((select tok from qa_tok where k = 'b1_t2'), 'f6000000-0000-4000-8000-0000000000b2')::text, '',
  'confirmar un aviso de otro paciente responde igual');
select is(public.portal_confirmar_recepcion((select tok from qa_tok where k = 'b1_t2'), 'f6000000-0000-4000-8000-0000000000a3')::text, '',
  'confirmar un aviso de otro consultorio responde igual');
select is(public.portal_confirmar_recepcion((select tok from qa_tok where k = 'b1_t2'), 'f6000000-0000-4000-8000-0000000000b3')::text, '',
  'confirmar un aviso del profesional sobre este paciente responde igual');
select is(public.portal_confirmar_recepcion((select tok from qa_tok where k = 'b1_t2'), 'f6000000-0000-4000-8000-0000000000ff')::text, '',
  'confirmar un id inexistente responde igual');
select is(public.portal_confirmar_recepcion((select tok from qa_tok where k = 'b1_t2'), null)::text, '', 'confirmar sin id responde igual');
reset role;
select is((select recibida_en from public.notificaciones where id = 'f6000000-0000-4000-8000-0000000000b1'), pg_catalog.now(),
  'marca recibida_en del aviso propio');
select is(
  (select pg_catalog.md5(pg_catalog.string_agg(id::text || coalesce(recibida_en::text, '-') || estado, ',' order by id))
   from public.notificaciones where id <> 'f6000000-0000-4000-8000-0000000000b1'),
  (select h from qa_foto), 'no toca ningún otro aviso (ajeno, de otro consultorio, del profesional)');
select is(
  (select pg_catalog.array_agg(substring(endpoint from 'qa-t[23]') || ' ' || (ultimo_visto = pg_catalog.now())::text order by endpoint)
   from public.suscripciones_push where endpoint in ('https://fcm.googleapis.com/fcm/send/qa-t2', 'https://fcm.googleapis.com/fcm/send/qa-t3')),
  array['qa-t2 true', 'qa-t3 false'], 'marca ultimo_visto solo en las suscripciones de ese acceso');
select is((select pg_catalog.count(*) from interno.limites_portal l, qa_acc a where a.k = 'b1_t2' and l.token_hash = a.token_hash), 0::bigint,
  'confirmar no cuenta como escritura');

-- ---------- 10. Catálogo y grants ----------
select set_eq(
  $$ select p.proname::text from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname in ('public', 'interno') and pg_catalog.has_function_privilege('anon', p.oid, 'EXECUTE') $$,
  array['portal_ver', 'portal_canjear_link', 'portal_cancelar', 'portal_editar_telefono', 'portal_registrar_privacidad', 'portal_salir',
        'portal_guardar_suscripcion', 'portal_confirmar_recepcion', 'ping',
        -- 2c-3: vinculación inversa y token ics.
        'vinculacion_iniciar', 'vinculacion_canjear', 'portal_aprobar_vinculacion', 'portal_token_ics', 'portal_ics'],
  'anon ejecuta exactamente las portal_*, vinculacion_* y ping');
select is(
  (select pg_catalog.count(*) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'interno' and p.proname in ('admin_de_sesion', 'estado_profesional', 'decodificar_base64url', 'servicio_push',
     'guardar_suscripcion', 'confirmar_recepcion')
     and (pg_catalog.has_function_privilege('anon', p.oid, 'EXECUTE') or pg_catalog.has_function_privilege('authenticated', p.oid, 'EXECUTE'))),
  0::bigint, 'los núcleos nuevos de interno no los ejecuta ningún rol de la API');
select is(
  (select pg_catalog.count(*) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname in ('admin_profesionales', 'admin_resumen_profesional', 'admin_dashboard', 'admin_plataforma',
     'admin_suspender_profesional', 'admin_reactivar_profesional', 'portal_guardar_suscripcion', 'portal_confirmar_recepcion')
     and p.prosecdef and p.proconfig @> array['search_path=""']),
  8::bigint, 'las 8 RPC de la 2c-2 son security definer con search_path vacío');
select is(
  (select pg_catalog.array_agg(sufijo order by sufijo) from interno.hosts_push),
  array['fcm.googleapis.com', 'notify.windows.com', 'push.apple.com', 'push.services.mozilla.com'], 'hosts de avisos permitidos exactos');
select ok((select relrowsecurity from pg_catalog.pg_class where oid = 'interno.hosts_push'::regclass), 'interno.hosts_push con RLS');

select * from finish();
rollback;
