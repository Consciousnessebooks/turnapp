-- Portal del paciente (Fase 2c-1; ESPECIFICACION §4.6, §6.2, §6.8, §7.2; N-26, N-27).
-- Alta con link (solo el hash en la base), canje link → dispositivo con tope de 5, matriz de rechazo 28000
-- acceso_invalido para cada portal_*, aislamiento entre pacientes y consultorios, forma exacta de portal_ver,
-- cancelación (anticipación con su borde, evento, alerta y aviso sin nombre), teléfono, privacidad, salir, límite de
-- escrituras, reenviar acceso, vista previa del profesional, ping, limpieza diaria y grants de anon.
-- Datos propios del test (no usa seed.sql). Reloj: now() queda fijo dentro de la transacción; los vencimientos se
-- simulan corriendo las fechas de los accesos hacia atrás y la limpieza con su referencia explícita.
begin;
create extension if not exists pgtap with schema extensions;

select plan(203);

-- ---------- Datos ----------
insert into auth.users (id, email, aud, role) values
  ('a9000000-0000-4000-8000-00000000000a', 'portal.a@qa.test', 'authenticated', 'authenticated'),
  ('a9000000-0000-4000-8000-00000000000b', 'portal.b@qa.test', 'authenticated', 'authenticated'),
  ('a9000000-0000-4000-8000-00000000000c', 'portal.s@qa.test', 'authenticated', 'authenticated');
insert into public.profesionales (id, user_id, nombre, apellido, especialidad, email, telefono, nombre_consultorio,
                                  direccion, activo, honorario, duracion_min, anticipacion_cancelacion_horas) values
  ('b9000000-0000-4000-8000-00000000000a', 'a9000000-0000-4000-8000-00000000000a', 'Martina', 'Profesionalqa',
   'Psicoanalisisqa', 'portal.a@qa.test', '+5491100000001', 'Consultorio Norte', 'Calle Falsa 123', true, 9000, 50, 24),
  ('b9000000-0000-4000-8000-00000000000b', 'a9000000-0000-4000-8000-00000000000b', 'Op', 'B', null,
   'portal.b@qa.test', null, null, null, true, 9000, 50, 24),
  ('b9000000-0000-4000-8000-00000000000c', 'a9000000-0000-4000-8000-00000000000c', 'Op', 'S', null,
   'portal.s@qa.test', null, null, null, false, 9000, 50, 24);
insert into public.pacientes (id, profesional_id, apellido, nombre, telefono, telefono_tutor, nombre_tutor, modalidad,
                              link_videollamada, activo, telefono_cambiado) values
  -- P1 presencial con link cargado (no se tiene que ver) y tutor.
  ('c9000000-0000-4000-8000-000000000001', 'b9000000-0000-4000-8000-00000000000a', 'Pereyra', 'Ana', '+5491122223333',
   '+5491177776666', 'Tutor Uno', 'presencial', 'https://meet.example/p1', true, null),
  ('c9000000-0000-4000-8000-000000000002', 'b9000000-0000-4000-8000-00000000000a', 'Otro', 'Paciente', null, null, null, null, null, true, null),
  ('c9000000-0000-4000-8000-000000000003', 'b9000000-0000-4000-8000-00000000000a', 'Virtual', 'Vera', null, null, null,
   'virtual', 'https://meet.example/pv', true, null),
  ('c9000000-0000-4000-8000-000000000004', 'b9000000-0000-4000-8000-00000000000a', 'Debaja', 'Ines', null, null, null, null, null, false, null),
  ('c9000000-0000-4000-8000-000000000005', 'b9000000-0000-4000-8000-00000000000a', 'Cinco', 'Dispositivos', null, null, null, null, null, true, null),
  ('c9000000-0000-4000-8000-000000000006', 'b9000000-0000-4000-8000-00000000000a', 'Reenvio', 'Seis', null, null, null, null, null, true, null),
  ('c9000000-0000-4000-8000-000000000007', 'b9000000-0000-4000-8000-00000000000a', 'Reciente', 'Siete', '+5491100000007', null, null, null, null, true,
   pg_catalog.now() - interval '3 days'),
  ('c9000000-0000-4000-8000-000000000008', 'b9000000-0000-4000-8000-00000000000a', 'Viejo', 'Ocho', '+5491100000008', null, null, null, null, true,
   pg_catalog.now() - interval '8 days'),
  ('c9000000-0000-4000-8000-000000000009', 'b9000000-0000-4000-8000-00000000000a', 'Limpieza', 'Nueve', null, null, null, null, null, true, null),
  ('c9000000-0000-4000-8000-000000000010', 'b9000000-0000-4000-8000-00000000000a', 'Tope', 'Diez', null, null, null, null, null, true, null),
  ('c9000000-0000-4000-8000-000000000011', 'b9000000-0000-4000-8000-00000000000a', 'Limite', 'Once', null, null, null, null, null, true, null),
  ('c9000000-0000-4000-8000-0000000000b1', 'b9000000-0000-4000-8000-00000000000b', 'Beta', 'Uno', null, null, null, null, null, true, null),
  ('c9000000-0000-4000-8000-0000000000c1', 'b9000000-0000-4000-8000-00000000000c', 'Susp', 'Uno', null, null, null, null, null, true, null);
insert into public.paciente_notas (profesional_id, paciente_id, texto) values
  ('b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000001', 'Notaclinicaqa secreta');

-- Tokens creados con el núcleo real (32 bytes base64url). qa_tok guarda el token del lado del "cliente".
create temporary table qa_tok (k text primary key, tok text not null);
grant select on qa_tok to anon, authenticated;
insert into qa_tok
select v.k, interno.crear_acceso(v.prof::uuid, v.pac::uuid, v.origen)
from (values
  ('p1_disp', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000001', 'dispositivo'),
  ('p1_link', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000001', 'link'),
  ('lim', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000001', 'dispositivo'),
  ('salir', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000001', 'dispositivo'),
  ('pv_disp', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000003', 'dispositivo'),
  ('revocado', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000002', 'dispositivo'),
  ('vencido180', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000002', 'dispositivo'),
  ('link_vencido', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000002', 'link'),
  ('ics', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000002', 'ics'),
  ('pac_inactivo', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000004', 'dispositivo'),
  ('prof_inactivo', 'b9000000-0000-4000-8000-00000000000c', 'c9000000-0000-4000-8000-0000000000c1', 'dispositivo'),
  ('pb_disp', 'b9000000-0000-4000-8000-00000000000b', 'c9000000-0000-4000-8000-0000000000b1', 'dispositivo'),
  ('p5_link', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000005', 'link'),
  ('p5_d1', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000005', 'dispositivo'),
  ('p5_d2', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000005', 'dispositivo'),
  ('p5_d3', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000005', 'dispositivo'),
  ('p5_d4', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000005', 'dispositivo'),
  ('p5_d5', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000005', 'dispositivo'),
  ('p6_link', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000006', 'link'),
  ('p6_d1', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000006', 'dispositivo'),
  ('p6_d2', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000006', 'dispositivo'),
  ('p6_ics', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000006', 'ics'),
  ('p9_d200', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000009', 'dispositivo'),
  ('p9_d100', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000009', 'dispositivo'),
  ('p9_l31', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000009', 'link'),
  ('p9_l10', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000009', 'link'),
  ('p9_r240', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000009', 'dispositivo'),
  ('p9_r10', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000009', 'dispositivo'),
  ('p10_link', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000010', 'link'),
  ('p11_link', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000011', 'link'),
  ('p11_t1', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000011', 'dispositivo'),
  ('p11_t2', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000011', 'dispositivo'),
  ('p11_t3', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000011', 'dispositivo')
) as v (k, prof, pac, origen);
create temporary view qa_acc as
select q.k, a.* from qa_tok q join public.paciente_accesos a on a.token_hash = extensions.digest(q.tok, 'sha256');

-- Estados simulados (reloj hacia atrás).
update public.paciente_accesos set revocado = pg_catalog.now() - interval '1 minute' where id = (select id from qa_acc where k = 'revocado');
update public.paciente_accesos set creado = pg_catalog.now() - interval '200 days', ultimo_uso = pg_catalog.now() - interval '181 days'
where id = (select id from qa_acc where k = 'vencido180');
update public.paciente_accesos set creado = pg_catalog.now() - interval '31 days' where id = (select id from qa_acc where k = 'link_vencido');
-- P5: cinco dispositivos con último uso escalonado (d5 el más viejo).
update public.paciente_accesos a set creado = pg_catalog.now() - interval '30 days',
  ultimo_uso = pg_catalog.now() - (substr(q.k, 5)::integer || ' days')::interval
from qa_tok q where q.k like 'p5_d%' and a.token_hash = extensions.digest(q.tok, 'sha256');
-- P9 (limpieza).
update public.paciente_accesos set creado = pg_catalog.now() - interval '300 days', ultimo_uso = pg_catalog.now() - interval '200 days' where id = (select id from qa_acc where k = 'p9_d200');
update public.paciente_accesos set creado = pg_catalog.now() - interval '300 days', ultimo_uso = pg_catalog.now() - interval '100 days' where id = (select id from qa_acc where k = 'p9_d100');
update public.paciente_accesos set creado = pg_catalog.now() - interval '31 days' where id = (select id from qa_acc where k = 'p9_l31');
update public.paciente_accesos set creado = pg_catalog.now() - interval '10 days' where id = (select id from qa_acc where k = 'p9_l10');
update public.paciente_accesos set creado = pg_catalog.now() - interval '300 days', revocado = pg_catalog.now() - interval '240 days' where id = (select id from qa_acc where k = 'p9_r240');
update public.paciente_accesos set revocado = pg_catalog.now() - interval '10 days' where id = (select id from qa_acc where k = 'p9_r10');

-- Suscripciones atadas a accesos.
insert into public.suscripciones_push (endpoint, p256dh, auth, profesional_id, paciente_id, acceso_id)
select 'https://push.example/' || q.k, repeat('A', 87), repeat('B', 22), a.profesional_id, a.paciente_id, a.id
from qa_tok q join public.paciente_accesos a on a.token_hash = extensions.digest(q.tok, 'sha256')
where q.k in ('p5_d1', 'p5_d5', 'salir', 'p6_d1', 'p6_link', 'p9_d200', 'p9_d100');

-- Turnos (relativos a now()).
insert into public.turnos (id, profesional_id, paciente_id, origen, inicio, fin, honorario, estado)
select v.id::uuid, v.prof::uuid, v.pac::uuid, 'extra', pg_catalog.now() + v.desde, pg_catalog.now() + v.desde + case when v.id like '%0004' then interval '1 minute' else interval '50 minutes' end, 9000, v.estado
from (values
  ('e9000000-0000-4000-8000-000000000001', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000001', interval '-70 days', 'realizado'),   -- viejo: fuera
  ('e9000000-0000-4000-8000-000000000002', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000001', interval '-20 days', 'realizado'),   -- pasado
  ('e9000000-0000-4000-8000-000000000003', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000001', interval '10 hours', 'confirmado'),  -- cerca
  ('e9000000-0000-4000-8000-000000000004', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000001', interval '23 hours 59 minutes', 'confirmado'), -- borde - 1 min (dura 1 minuto: no se solapa con el borde)
  ('e9000000-0000-4000-8000-000000000005', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000001', interval '24 hours', 'confirmado'),  -- borde exacto
  ('e9000000-0000-4000-8000-000000000006', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000001', interval '48 hours', 'confirmado'),
  ('e9000000-0000-4000-8000-000000000007', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000001', interval '72 hours', 'cancelado_profesional'), -- descartado
  ('e9000000-0000-4000-8000-000000000008', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000001', interval '96 hours', 'cancelado_bloqueo'),
  ('e9000000-0000-4000-8000-000000000009', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000001', interval '120 hours', 'confirmado'),
  ('e9000000-0000-4000-8000-0000000000a2', 'b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000002', interval '50 hours', 'confirmado'),
  ('e9000000-0000-4000-8000-0000000000b1', 'b9000000-0000-4000-8000-00000000000b', 'c9000000-0000-4000-8000-0000000000b1', interval '52 hours', 'confirmado')
) as v (id, prof, pac, desde, estado);
insert into public.turnos_eventos (turno_id, profesional_id, actor, evento)
values ('e9000000-0000-4000-8000-000000000007', 'b9000000-0000-4000-8000-00000000000a', 'profesional', 'conflicto_descartado');

create temporary table qa_r (k text primary key, v jsonb);
grant select, insert on qa_r to anon, authenticated;
create temporary table qa_err (k text primary key, estado text, mensaje text, detalle text);

-- ---------- 0. Locks: leer no espera el lock del consultorio; escribir sí (y salir también) ----------
-- Otra sesión real (dblink) toma el advisory lock de A, como una operación de agenda en curso. Va primero: la
-- transacción del test todavía no tomó ese lock. lock_timeout corto: una espera se ve como 55P03.
create extension if not exists dblink with schema extensions;
create temporary table qa_conexion as
select pg_catalog.format('host=%s port=%s dbname=%s user=postgres password=postgres',
  pg_catalog.host(pg_catalog.inet_server_addr()), pg_catalog.current_setting('port'), pg_catalog.current_database()) as dsn;
select extensions.dblink_connect('qa_lock', (select dsn from qa_conexion));
select extensions.dblink_exec('qa_lock', 'begin');
select is(
  (select r from extensions.dblink('qa_lock',
     'select pg_catalog.pg_try_advisory_xact_lock(pg_catalog.hashtextextended(''b9000000-0000-4000-8000-00000000000a'', 0))') as x (r boolean)),
  true, 'otra sesión tiene el lock del consultorio de A');
set local lock_timeout = '300ms';
set local role anon;
select lives_ok($$ select public.portal_ver((select tok from qa_tok where k = 'pv_disp')) $$, 'portal_ver no espera el lock del consultorio');
select throws_ok($$ select public.portal_cancelar((select tok from qa_tok where k = 'revocado'), 'e9000000-0000-4000-8000-000000000006') $$,
  '28000', 'acceso_invalido', 'un token revocado da 28000 sin llegar a esperar el lock (se filtra antes)');
select throws_ok($$ select public.portal_salir((select tok from qa_tok where k = 'pv_disp')) $$, '55P03', null,
  'portal_salir es escritura: espera el lock del consultorio');
select throws_ok($$ select public.portal_registrar_privacidad((select tok from qa_tok where k = 'pv_disp'), '2026-1') $$, '55P03', null,
  'una escritura que cuenta también espera el lock');
reset role;
set local role authenticated;
set local request.jwt.claims to '{"sub":"a9000000-0000-4000-8000-00000000000a","role":"authenticated","aal":"aal1"}';
select lives_ok($$ select public.profesional_vista_portal('c9000000-0000-4000-8000-000000000003') $$,
  'profesional_vista_portal no espera el lock del consultorio');
reset role;
select extensions.dblink_exec('qa_lock', 'rollback');
select extensions.dblink_disconnect('qa_lock');
set local lock_timeout = 0;

-- ---------- 1. Alta: devuelve el token una vez y la base guarda solo su hash ----------
set local role authenticated;
set local request.jwt.claims to '{"sub":"a9000000-0000-4000-8000-00000000000a","role":"authenticated","aal":"aal1"}';
insert into qa_r select 'alta', public.alta_paciente('{"apellido":"Altatoken","nombre":"Nuevo"}');
reset role;
select ok((select v ->> 'token' ~ '^[A-Za-z0-9_-]{43}$' from qa_r where k = 'alta'), 'el alta devuelve un token base64url de 43 caracteres');
select is(
  (select pg_catalog.count(*) from public.paciente_accesos a, qa_r r
   where r.k = 'alta' and a.paciente_id = (r.v ->> 'paciente_id')::uuid),
  1::bigint, 'el alta crea un único acceso');
select is(
  (select a.origen || ' ' || (a.token_hash = extensions.digest(r.v ->> 'token', 'sha256'))::text || ' ' || (a.revocado is null)::text
   from public.paciente_accesos a, qa_r r where r.k = 'alta' and a.paciente_id = (r.v ->> 'paciente_id')::uuid),
  'link true true', 'el acceso del alta es un link vigente con el SHA-256 del token');
select set_eq(
  $$ select column_name::text from information_schema.columns where table_schema = 'public' and table_name = 'paciente_accesos'
       and data_type in ('text', 'character varying', 'jsonb', 'json') $$,
  array['origen'], 'paciente_accesos no tiene columnas donde guardar el token en claro');
select is(
  (select public.portal_ver((select v ->> 'token' from qa_r where k = 'alta')) -> 'paciente' ->> 'apellido'),
  'Altatoken', 'el token del alta abre el portal de ese paciente');

-- ---------- 2. Canje link → dispositivo y tope de 5 ----------
set local role anon;
insert into qa_r select 'canje', public.portal_canjear_link((select tok from qa_tok where k = 'p5_link'));
reset role;
select is((select pg_catalog.array_agg(x order by x) from qa_r, pg_catalog.jsonb_object_keys(v) x where qa_r.k = 'canje'),
  array['token'], 'el canje devuelve solo el token nuevo');
select ok((select v ->> 'token' ~ '^[A-Za-z0-9_-]{43}$' and v ->> 'token' <> (select tok from qa_tok where k = 'p5_link') from qa_r where k = 'canje'),
  'el token de dispositivo es distinto del link y bien formado');
select is(
  (select a.origen from public.paciente_accesos a, qa_r r where r.k = 'canje' and a.token_hash = extensions.digest(r.v ->> 'token', 'sha256')),
  'dispositivo', 'el canje guarda un acceso de origen dispositivo con el hash del token nuevo');
select is(
  (select pg_catalog.count(*) from public.paciente_accesos where paciente_id = 'c9000000-0000-4000-8000-000000000005'
     and origen = 'dispositivo' and revocado is null),
  5::bigint, 'con el sexto dispositivo quedan 5 activos');
select is((select revocado from qa_acc where k = 'p5_d5'), pg_catalog.now(), 'se revoca el dispositivo de uso más viejo');
select is(
  (select pg_catalog.array_agg(k order by k) from qa_acc where k like 'p5_d%' and revocado is null),
  array['p5_d1', 'p5_d2', 'p5_d3', 'p5_d4'], 'los otros cuatro dispositivos siguen vigentes');
select is(
  (select pg_catalog.array_agg(endpoint order by endpoint) from public.suscripciones_push where paciente_id = 'c9000000-0000-4000-8000-000000000005'),
  array['https://push.example/p5_d1'], 'se borra la suscripción del dispositivo revocado y no la de los demás');
select is((select revocado from qa_acc where k = 'p5_link'), null, 'el link sigue vigente después del canje');
select is(
  (select pg_catalog.array_agg(tipo || ' | ' || titulo || ' | ' || coalesce(detalle, 'sin detalle') || ' | ' || coalesce(turno_id::text, 'sin turno'))
   from public.alertas where paciente_id = 'c9000000-0000-4000-8000-000000000005'),
  array['dispositivo | Se vinculó un dispositivo nuevo a Cinco | sin detalle | sin turno'], 'el canje deja una alerta in-app de dispositivo');
select is((select pg_catalog.count(*) from public.notificaciones where paciente_id = 'c9000000-0000-4000-8000-000000000005'), 0::bigint,
  'el canje no genera avisos (push)');
-- Tope de 10 canjes por link.
set local role anon;
select lives_ok($$ select public.portal_canjear_link((select tok from qa_tok where k = 'p10_link')) from pg_catalog.generate_series(1, 10) $$,
  'un link se canjea 10 veces');
select throws_ok($$ select public.portal_canjear_link((select tok from qa_tok where k = 'p10_link')) $$, '28000', 'acceso_invalido',
  'el canje 11 del mismo link da 28000');
reset role;
select is(
  (select pg_catalog.count(*) filter (where origen = 'dispositivo') || ' ' || pg_catalog.count(*) filter (where origen = 'dispositivo' and revocado is null)
   from public.paciente_accesos where paciente_id = 'c9000000-0000-4000-8000-000000000010'),
  '10 5', '10 dispositivos creados, 5 vigentes');
select is((select pg_catalog.count(*) from public.alertas where paciente_id = 'c9000000-0000-4000-8000-000000000010' and tipo = 'dispositivo'),
  10::bigint, 'una alerta por canje, ninguna por el rechazado');
-- Reenviar crea un link más nuevo: el tope arranca de cero (los canjes viejos ocurrieron antes de su creación).
update public.paciente_accesos set creado = creado - interval '1 minute' where paciente_id = 'c9000000-0000-4000-8000-000000000010';
set local role authenticated;
set local request.jwt.claims to '{"sub":"a9000000-0000-4000-8000-00000000000a","role":"authenticated","aal":"aal1"}';
insert into qa_r select 'reenvio10', public.reenviar_acceso('c9000000-0000-4000-8000-000000000010');
reset role;
set local role anon;
select lives_ok($$ select public.portal_canjear_link((select v ->> 'token' from qa_r where k = 'reenvio10')) $$,
  'después de reenviar, el link nuevo vuelve a canjear');
select throws_ok($$ select public.portal_canjear_link((select tok from qa_tok where k = 'p10_link')) $$, '28000', 'acceso_invalido',
  'el link viejo sigue rechazado');
reset role;
select is(
  (select public.portal_ver((select v ->> 'token' from qa_r where k = 'canje')) -> 'paciente' ->> 'apellido'),
  'Cinco', 'el token de dispositivo abre el portal');
set local role anon;
select throws_ok($$ select public.portal_canjear_link((select tok from qa_tok where k = 'p1_disp')) $$,
  '28000', 'acceso_invalido', 'el canje con un token de dispositivo se rechaza');
select throws_ok($$ select public.portal_canjear_link((select v ->> 'token' from qa_r where k = 'canje')) $$,
  '28000', 'acceso_invalido', 'el token recién canjeado tampoco se puede volver a canjear');
select throws_ok($$ select public.portal_canjear_link((select tok from qa_tok where k = 'link_vencido')) $$,
  '28000', 'acceso_invalido', 'el canje de un link de más de 30 días se rechaza');
reset role;
-- Borde del link: 29 días y 23 horas sirve.
update public.paciente_accesos set creado = pg_catalog.now() - interval '29 days 23 hours' where id = (select id from qa_acc where k = 'p1_link');
select lives_ok($$ select public.portal_ver((select tok from qa_tok where k = 'p1_link')) $$, 'un link de 29 días y 23 horas todavía abre el portal');

-- ---------- 3. Matriz de rechazo: un único 28000 acceso_invalido por función y caso ----------
set local role anon;
select throws_ok(
  pg_catalog.format(f.sql, c.tok), '28000', 'acceso_invalido', f.nombre || ' rechaza el token ' || c.caso)
from (values
  ('portal_ver', 'select public.portal_ver(%L)'),
  ('portal_canjear_link', 'select public.portal_canjear_link(%L)'),
  ('portal_cancelar', 'select public.portal_cancelar(%L, ''e9000000-0000-4000-8000-000000000006'')'),
  ('portal_editar_telefono', 'select public.portal_editar_telefono(%L, ''+5491199998888'')'),
  ('portal_registrar_privacidad', 'select public.portal_registrar_privacidad(%L, ''2026-1'')'),
  ('portal_salir', 'select public.portal_salir(%L)')
) as f (nombre, sql)
cross join (
  select 'nulo' as caso, null::text as tok, 0 as o
  union all select 'mal formado', 'abc', 1
  union all select 'con un carácter inválido', pg_catalog.repeat('A', 42) || '.', 2
  union all select 'inexistente', pg_catalog.repeat('A', 43), 3
  union all select 'revocado', (select tok from qa_tok where k = 'revocado'), 4
  union all select 'de dispositivo sin uso hace 181 días', (select tok from qa_tok where k = 'vencido180'), 5
  union all select 'link de 31 días', (select tok from qa_tok where k = 'link_vencido'), 6
  union all select 'de origen ics', (select tok from qa_tok where k = 'ics'), 7
  union all select 'de paciente dado de baja', (select tok from qa_tok where k = 'pac_inactivo'), 8
  union all select 'de profesional inactivo', (select tok from qa_tok where k = 'prof_inactivo'), 9
) c
order by f.nombre, c.o;
reset role;
select is(
  (select pg_catalog.count(*) from qa_acc where k in ('revocado', 'vencido180', 'link_vencido', 'ics', 'pac_inactivo', 'prof_inactivo')
     and ultimo_uso is distinct from case when k = 'vencido180' then pg_catalog.now() - interval '181 days' end),
  0::bigint, 'un token rechazado no toca ultimo_uso');
select is((select pg_catalog.count(*) from interno.limites_portal l join qa_acc a on a.token_hash = l.token_hash
           where a.k in ('revocado', 'vencido180', 'link_vencido', 'ics', 'pac_inactivo', 'prof_inactivo')),
  0::bigint, 'un token rechazado no abre ventana de límite');
select is((select estado from public.turnos where id = 'e9000000-0000-4000-8000-000000000006'), 'confirmado',
  'ningún token rechazado canceló el turno');

-- ---------- 4. Aislamiento ----------
set local role anon;
select throws_ok($$ select public.portal_cancelar((select tok from qa_tok where k = 'p1_disp'), 'e9000000-0000-4000-8000-0000000000a2') $$,
  '42501', 'sin_permiso', 'un paciente no cancela el turno de otro paciente del mismo profesional');
select throws_ok($$ select public.portal_cancelar((select tok from qa_tok where k = 'p1_disp'), 'e9000000-0000-4000-8000-0000000000b1') $$,
  '42501', 'sin_permiso', 'un paciente no cancela el turno de otro profesional');
select throws_ok($$ select public.portal_cancelar((select tok from qa_tok where k = 'pb_disp'), 'e9000000-0000-4000-8000-000000000006') $$,
  '42501', 'sin_permiso', 'el paciente de B no cancela un turno de A');
select throws_ok($$ select public.portal_cancelar((select tok from qa_tok where k = 'p1_disp'), 'e9000000-0000-4000-8000-0000000000ff') $$,
  '42501', 'sin_permiso', 'un turno inexistente da el mismo sin_permiso');
insert into qa_r select 'ver_p1', public.portal_ver((select tok from qa_tok where k = 'p1_disp'));
insert into qa_r select 'ver_pb', public.portal_ver((select tok from qa_tok where k = 'pb_disp'));
reset role;
select is(
  (select pg_catalog.array_agg((t ->> 'id') || ' ' || (t ->> 'cancelable') order by o)
   from qa_r, pg_catalog.jsonb_array_elements(v -> 'turnos') with ordinality as x (t, o) where k = 'ver_p1'),
  array['e9000000-0000-4000-8000-000000000002 false', 'e9000000-0000-4000-8000-000000000003 false',
        'e9000000-0000-4000-8000-000000000004 false', 'e9000000-0000-4000-8000-000000000005 true',
        'e9000000-0000-4000-8000-000000000006 true', 'e9000000-0000-4000-8000-000000000008 false',
        'e9000000-0000-4000-8000-000000000009 true'],
  'portal_ver: solo los turnos propios desde el mes anterior, ordenados, sin el descartado, con cancelable y su borde exacto');
select is(
  (select pg_catalog.array_agg(t ->> 'id') from qa_r, pg_catalog.jsonb_array_elements(v -> 'turnos') t where k = 'ver_pb'),
  array['e9000000-0000-4000-8000-0000000000b1'], 'el paciente de B ve solo su turno');
select is(
  (select pg_catalog.count(*) from public.turnos where id in ('e9000000-0000-4000-8000-0000000000a2', 'e9000000-0000-4000-8000-0000000000b1')
     and estado = 'confirmado'),
  2::bigint, 'los turnos ajenos siguen confirmados');

-- ---------- 5. Forma exacta de portal_ver ----------
select is((select pg_catalog.array_agg(x order by x) from qa_r, pg_catalog.jsonb_object_keys(v) x where k = 'ver_p1'),
  array['ahora', 'consultorio', 'paciente', 'turnos'], 'portal_ver: claves de primer nivel exactas');
select is((select v -> 'paciente' from qa_r where k = 'ver_p1'),
  '{"nombre":"Ana","apellido":"Pereyra","telefono":"+5491122223333","nombre_tutor":"Tutor Uno","modalidad":"presencial","link_videollamada":null,"privacidad_versiones":[]}'::jsonb,
  'portal_ver: datos del paciente exactos, sin el link de videollamada si es presencial');
select is((select v -> 'consultorio' from qa_r where k = 'ver_p1'),
  '{"nombre_consultorio":"Consultorio Norte","direccion":"Calle Falsa 123","telefono":"+5491100000001","anticipacion_cancelacion_horas":24,"zona_horaria":"America/Argentina/Buenos_Aires"}'::jsonb,
  'portal_ver: consultorio exacto con dirección (presencial)');
select is((select (v ->> 'ahora')::timestamptz from qa_r where k = 'ver_p1'), pg_catalog.now(), 'portal_ver: ahora es la hora del servidor');
select is(
  (select pg_catalog.array_agg(x order by x) from qa_r, pg_catalog.jsonb_array_elements(v -> 'turnos') t, pg_catalog.jsonb_object_keys(t) x
   where k = 'ver_p1' and t ->> 'id' = 'e9000000-0000-4000-8000-000000000006'),
  array['cancelable', 'estado', 'fin', 'honorario', 'id', 'inicio'], 'portal_ver: claves exactas de cada turno');
select ok(
  (select v::text !~* '(Martina|Profesionalqa|Psicoanalisisqa|Notaclinicaqa|especialidad|notas|portal\.a@qa)' from qa_r where k = 'ver_p1'),
  'portal_ver no expone notas, especialidad, nombre ni email del profesional');
select is((select ultimo_uso from qa_acc where k = 'p1_disp'), pg_catalog.now(), 'leer actualiza ultimo_uso');
select is((select pg_catalog.count(*) from interno.limites_portal l join qa_acc a on a.token_hash = l.token_hash where a.k = 'p1_disp'),
  0::bigint, 'leer no cuenta como escritura');
select is(
  (select pg_catalog.jsonb_build_object('l', v -> 'paciente' -> 'link_videollamada', 'd', v -> 'consultorio' -> 'direccion')
   from (select public.portal_ver((select tok from qa_tok where k = 'pv_disp')) v) s),
  '{"l":"https://meet.example/pv","d":null}'::jsonb, 'virtual: link de videollamada y sin dirección');

-- ---------- 6. Cancelar ----------
set local role anon;
select is(public.portal_cancelar((select tok from qa_tok where k = 'p1_disp'), 'e9000000-0000-4000-8000-000000000009'),
  '{"turno_id":"e9000000-0000-4000-8000-000000000009","estado":"cancelado_paciente"}'::jsonb, 'portal_cancelar devuelve el turno y su estado');
select lives_ok($$ select public.portal_cancelar((select tok from qa_tok where k = 'p1_disp'), 'e9000000-0000-4000-8000-000000000005') $$,
  'cancelar justo en el borde de la anticipación (24 h exactas) se permite');
select throws_ok($$ select public.portal_cancelar((select tok from qa_tok where k = 'p1_disp'), 'e9000000-0000-4000-8000-000000000009') $$,
  'P0001', 'turno_no_confirmado', 'un turno ya cancelado no se cancela de nuevo');
select throws_ok($$ select public.portal_cancelar((select tok from qa_tok where k = 'p1_disp'), 'e9000000-0000-4000-8000-000000000002') $$,
  'P0001', 'turno_no_confirmado', 'un turno pasado no se cancela');
select throws_ok($$ select public.portal_cancelar((select tok from qa_tok where k = 'p1_disp'), 'e9000000-0000-4000-8000-000000000008') $$,
  'P0001', 'turno_no_confirmado', 'un turno cancelado por bloqueo no se cancela');
select throws_ok($$ select public.portal_cancelar((select tok from qa_tok where k = 'p1_disp'), 'e9000000-0000-4000-8000-000000000004') $$,
  'P0001', 'fuera_de_plazo', 'un minuto dentro de la anticipación: fuera_de_plazo');
reset role;
do $$
declare v_e text; v_m text; v_d text;
begin
  perform public.portal_cancelar((select tok from qa_tok where k = 'p1_disp'), 'e9000000-0000-4000-8000-000000000003');
exception when others then
  get stacked diagnostics v_e = returned_sqlstate, v_m = message_text, v_d = pg_exception_detail;
  insert into qa_err values ('cerca', v_e, v_m, v_d);
end
$$;
select is((select estado || ' ' || mensaje || ' ' || detalle from qa_err where k = 'cerca'), 'P0001 fuera_de_plazo 24',
  'fuera_de_plazo trae las horas de anticipación en DETAIL');
select is(
  (select pg_catalog.array_agg(id::text || ' ' || estado order by id) from public.turnos
   where paciente_id = 'c9000000-0000-4000-8000-000000000001' and id in ('e9000000-0000-4000-8000-000000000003',
     'e9000000-0000-4000-8000-000000000004', 'e9000000-0000-4000-8000-000000000005', 'e9000000-0000-4000-8000-000000000009')),
  array['e9000000-0000-4000-8000-000000000003 confirmado', 'e9000000-0000-4000-8000-000000000004 confirmado',
        'e9000000-0000-4000-8000-000000000005 cancelado_paciente', 'e9000000-0000-4000-8000-000000000009 cancelado_paciente'],
  'solo se cancelaron los dos turnos permitidos');
select is(
  (select pg_catalog.array_agg(e.actor || ' ' || e.evento || ' ' || (e.acceso_id = (select id from qa_acc where k = 'p1_disp'))::text
     || ' ' || (e.antes ->> 'estado') || ' ' || (e.despues ->> 'estado'))
   from public.turnos_eventos e where e.turno_id = 'e9000000-0000-4000-8000-000000000009'),
  array['paciente cancelado_paciente true confirmado cancelado_paciente'], 'evento con actor paciente, el acceso y la foto antes/después');
select is(
  (select pg_catalog.array_agg(a.tipo || ' | ' || a.titulo) from public.alertas a where a.turno_id = 'e9000000-0000-4000-8000-000000000009'),
  array['cancelacion | Pereyra canceló su turno'], 'alerta in-app al profesional con el apellido');
select is(
  (select pg_catalog.array_agg(n.destinatario || ' ' || n.tipo || ' ' || n.dedupe_key || ' ' || (n.expira_en = t.inicio)::text)
   from public.notificaciones n join public.turnos t on t.id = n.turno_id where n.turno_id = 'e9000000-0000-4000-8000-000000000009'),
  array['profesional cancelacion_paciente cancelacion_paciente:e9000000-0000-4000-8000-000000000009 true'],
  'un aviso al profesional, deduplicado por turno y que vence al empezar el turno');
select ok(
  (select bool_and((n.titulo || ' ' || n.cuerpo) !~* '(Pereyra|Ana|Tutor)') from public.notificaciones n
   where n.turno_id in ('e9000000-0000-4000-8000-000000000009', 'e9000000-0000-4000-8000-000000000005')),
  'el aviso no lleva el nombre del paciente');

-- ---------- 7. Teléfono ----------
set local role anon;
select throws_ok($$ select public.portal_editar_telefono((select tok from qa_tok where k = 'p1_disp'), '1122223333') $$,
  '22023', 'telefono_invalido', 'un teléfono sin + es inválido');
select throws_ok($$ select public.portal_editar_telefono((select tok from qa_tok where k = 'p1_disp'), '+0123456789') $$,
  '22023', 'telefono_invalido', 'un teléfono con 0 después del + es inválido');
select throws_ok($$ select public.portal_editar_telefono((select tok from qa_tok where k = 'p1_disp'), null) $$,
  '22023', 'telefono_invalido', 'un teléfono nulo es inválido');
select throws_ok($$ select public.portal_editar_telefono((select tok from qa_tok where k = 'p1_disp'), '+54 9 11 2222 3333') $$,
  '22023', 'telefono_invalido', 'un teléfono con espacios es inválido (el cliente normaliza)');
select is(public.portal_editar_telefono((select tok from qa_tok where k = 'p1_disp'), '+5491122223333'),
  '{"telefono":"+5491122223333","cambiado":false}'::jsonb, 'el mismo número no cambia nada');
reset role;
select is(
  (select telefono_anterior is null and telefono_cambiado is null from public.pacientes where id = 'c9000000-0000-4000-8000-000000000001')
    and not exists (select 1 from public.alertas where paciente_id = 'c9000000-0000-4000-8000-000000000001' and tipo = 'telefono'),
  true, 'con el mismo número no hay anterior, fecha ni alerta');
set local role anon;
select is(public.portal_editar_telefono((select tok from qa_tok where k = 'p1_disp'), '+5491144445555'),
  '{"telefono":"+5491144445555","cambiado":true}'::jsonb, 'cambio de teléfono');
reset role;
select is(
  (select telefono || ' ' || telefono_anterior || ' ' || (telefono_cambiado = pg_catalog.now())::text || ' ' || telefono_tutor
   from public.pacientes where id = 'c9000000-0000-4000-8000-000000000001'),
  '+5491144445555 +5491122223333 true +5491177776666', 'guarda el anterior con fecha y no toca el teléfono del tutor');
select is(
  (select pg_catalog.array_agg(titulo) from public.alertas where paciente_id = 'c9000000-0000-4000-8000-000000000001' and tipo = 'telefono'),
  array['Pereyra cambió su teléfono de +5491122223333 a +5491144445555'], 'alerta al profesional con los dos números');

-- ---------- 8. Privacidad ----------
set local role anon;
select lives_ok($$ select public.portal_registrar_privacidad((select tok from qa_tok where k = 'p1_disp'), '2026-1') $$, 'registra la privacidad');
select lives_ok($$ select public.portal_registrar_privacidad((select tok from qa_tok where k = 'p1_disp'), '2026-1') $$, 'registrarla otra vez no falla');
select throws_ok($$ select public.portal_registrar_privacidad((select tok from qa_tok where k = 'p1_disp'), 'v 1') $$,
  '22023', 'version_invalida', 'una versión con espacios es inválida');
select throws_ok($$ select public.portal_registrar_privacidad((select tok from qa_tok where k = 'p1_disp'), null) $$,
  '22023', 'version_invalida', 'una versión nula es inválida');
select is(public.portal_ver((select tok from qa_tok where k = 'p1_disp')) -> 'paciente' -> 'privacidad_versiones',
  '["2026-1"]'::jsonb, 'portal_ver muestra la versión aceptada una sola vez');
reset role;
select is(
  (select pg_catalog.count(*) from public.aceptaciones_legales where paciente_id = 'c9000000-0000-4000-8000-000000000001' and documento = 'aviso_paciente'),
  1::bigint, 'privacidad idempotente: una sola fila');

-- ---------- 9. Límite de escrituras (20 por hora por token) ----------
set local role anon;
select lives_ok($$ select public.portal_registrar_privacidad((select tok from qa_tok where k = 'lim'), '2026-1') from pg_catalog.generate_series(1, 20) $$,
  '20 escrituras en la hora pasan');
select throws_ok($$ select public.portal_registrar_privacidad((select tok from qa_tok where k = 'lim'), '2026-1') $$,
  'P0001', 'limite_llamadas', 'la escritura 21 corta con limite_llamadas');
select throws_ok($$ select public.portal_editar_telefono((select tok from qa_tok where k = 'lim'), '+5491144445555') $$,
  'P0001', 'limite_llamadas', 'el límite alcanza a todas las escrituras (teléfono)');
select throws_ok($$ select public.portal_cancelar((select tok from qa_tok where k = 'lim'), 'e9000000-0000-4000-8000-000000000006') $$,
  'P0001', 'limite_llamadas', 'el límite alcanza a todas las escrituras (cancelar)');
select lives_ok($$ select public.portal_ver((select tok from qa_tok where k = 'lim')) $$, 'ver no cuenta: sigue funcionando al límite');
select lives_ok($$ select public.portal_registrar_privacidad((select tok from qa_tok where k = 'p1_disp'), '2026-1') $$,
  'el límite es por token: otro dispositivo del mismo paciente escribe');
reset role;
select is((select l.escrituras from interno.limites_portal l join qa_acc a on a.token_hash = l.token_hash where a.k = 'lim'),
  20, 'la ventana quedó en 20: los rechazos y las lecturas no suman');
update interno.limites_portal set ventana = pg_catalog.now() - interval '1 hour'
where token_hash = (select token_hash from qa_acc where k = 'lim');
set local role anon;
select lives_ok($$ select public.portal_registrar_privacidad((select tok from qa_tok where k = 'lim'), '2026-1') $$,
  'pasada la hora, la ventana se reinicia');
reset role;
select is((select l.escrituras || ' ' || (l.ventana = pg_catalog.now())::text from interno.limites_portal l join qa_acc a on a.token_hash = l.token_hash where a.k = 'lim'),
  '1 true', 'ventana nueva con una escritura');
update interno.limites_portal set escrituras = 20 where token_hash = (select token_hash from qa_acc where k = 'lim');
set local role anon;
select lives_ok($$ select public.portal_salir((select tok from qa_tok where k = 'lim')) $$, 'salir no cuenta: se puede salir al límite');
reset role;

select is((select pg_catalog.count(*) from interno.limites_portal l join qa_acc a on a.token_hash = l.token_hash
           where a.k = 'lim' and l.escrituras = 20), 1::bigint, 'salir no sumó escrituras al token');

-- ---------- 9b. Límite por paciente (40 por hora entre todos sus accesos; el canje cuenta) ----------
set local role anon;
select lives_ok($$ select public.portal_registrar_privacidad((select tok from qa_tok where k = 'p11_t1'), '2026-1') from pg_catalog.generate_series(1, 15) $$, 'token 1: 15 escrituras');
select lives_ok($$ select public.portal_registrar_privacidad((select tok from qa_tok where k = 'p11_t2'), '2026-1') from pg_catalog.generate_series(1, 15) $$, 'token 2: 15 escrituras');
select lives_ok($$ select public.portal_registrar_privacidad((select tok from qa_tok where k = 'p11_t3'), '2026-1') from pg_catalog.generate_series(1, 9) $$, 'token 3: 9 escrituras');
select lives_ok($$ select public.portal_canjear_link((select tok from qa_tok where k = 'p11_link')) $$, 'el canje es la escritura 40 del paciente');
select throws_ok($$ select public.portal_registrar_privacidad((select tok from qa_tok where k = 'p11_t3'), '2026-1') $$,
  'P0001', 'limite_llamadas', 'la escritura 41 del paciente corta aunque el token tenga 9');
select throws_ok($$ select public.portal_canjear_link((select tok from qa_tok where k = 'p11_link')) $$,
  'P0001', 'limite_llamadas', 'el canje también queda cortado por el límite del paciente');
select lives_ok($$ select public.portal_ver((select tok from qa_tok where k = 'p11_t3')) $$, 'leer sigue funcionando');
reset role;
select is((select escrituras from interno.limites_portal_paciente where paciente_id = 'c9000000-0000-4000-8000-000000000011'), 40,
  'la ventana del paciente quedó en 40');
select is(
  (select pg_catalog.array_agg(l.escrituras order by a.k) from interno.limites_portal l join qa_acc a on a.token_hash = l.token_hash where a.k like 'p11_%'),
  array[1, 15, 15, 9], 'cada token por debajo de 20 (link 1, t1 15, t2 15, t3 9)');

-- ---------- 10. Salir ----------
set local role anon;
select lives_ok($$ select public.portal_cancelar((select tok from qa_tok where k = 'salir'), 'e9000000-0000-4000-8000-000000000006') $$,
  'el dispositivo que va a salir cancela un turno (deja un evento con su acceso)');
select lives_ok($$ select public.portal_salir((select tok from qa_tok where k = 'salir')) $$, 'salir de este dispositivo');
select throws_ok($$ select public.portal_ver((select tok from qa_tok where k = 'salir')) $$, '28000', 'acceso_invalido', 'después de salir el token no sirve');
select throws_ok($$ select public.portal_salir((select tok from qa_tok where k = 'salir')) $$, '28000', 'acceso_invalido', 'salir dos veces da 28000');
select lives_ok($$ select public.portal_ver((select tok from qa_tok where k = 'p1_disp')) $$, 'los otros dispositivos del paciente siguen');
reset role;
select is((select revocado from qa_acc where k = 'salir'), pg_catalog.now(), 'salir revoca ese acceso');
select is((select pg_catalog.count(*) from public.suscripciones_push where endpoint = 'https://push.example/salir'), 0::bigint,
  'salir borra la suscripción de ese dispositivo');
select is((select pg_catalog.count(*) from interno.limites_portal l join qa_acc a on a.token_hash = l.token_hash where a.k = 'salir' and l.escrituras = 1),
  1::bigint, 'salir no cuenta: el token quedó con la única escritura de la cancelación');

-- ---------- 11. Reenviar acceso ----------
update public.paciente_accesos set ultimo_uso = pg_catalog.now() - interval '1 day' where paciente_id = 'c9000000-0000-4000-8000-000000000006';
set local role authenticated;
set local request.jwt.claims to '{"sub":"a9000000-0000-4000-8000-00000000000a","role":"authenticated","aal":"aal1"}';
insert into qa_r select 'reenvio', public.reenviar_acceso('c9000000-0000-4000-8000-000000000006');
insert into qa_r select 'reenvio7', public.reenviar_acceso('c9000000-0000-4000-8000-000000000007');
insert into qa_r select 'reenvio8', public.reenviar_acceso('c9000000-0000-4000-8000-000000000008');
select throws_ok($$ select public.reenviar_acceso('c9000000-0000-4000-8000-000000000004') $$, 'P0001', 'paciente_inactivo', 'no se reenvía a un paciente de baja');
select throws_ok($$ select public.reenviar_acceso('c9000000-0000-4000-8000-0000000000b1') $$, '42501', 'sin_permiso', 'A no reenvía el acceso de un paciente de B');
select throws_ok($$ select public.reenviar_acceso('c9000000-0000-4000-8000-0000000000ff') $$, '42501', 'sin_permiso', 'un paciente inexistente da sin_permiso');
reset role;
set local role anon;
select throws_ok($$ select public.reenviar_acceso('c9000000-0000-4000-8000-000000000006') $$, '42501', null, 'anon no reenvía accesos');
reset role;
select is((select v - 'token' from qa_r where k = 'reenvio'), '{"accesos_revocados":4,"telefono_cambiado":null}'::jsonb,
  'reenviar revoca los 4 accesos (link, dos dispositivos e ics) y sin cambio de teléfono reciente');
select is(
  (select pg_catalog.array_agg(a.origen) from public.paciente_accesos a where a.paciente_id = 'c9000000-0000-4000-8000-000000000006' and a.revocado is null),
  array['link'], 'queda un único acceso vigente: el link nuevo');
select is(
  (select a.token_hash = extensions.digest(r.v ->> 'token', 'sha256') from public.paciente_accesos a, qa_r r
   where r.k = 'reenvio' and a.paciente_id = 'c9000000-0000-4000-8000-000000000006' and a.revocado is null),
  true, 'el link nuevo es el token devuelto');
select is((select pg_catalog.count(*) from public.suscripciones_push where paciente_id = 'c9000000-0000-4000-8000-000000000006'), 0::bigint,
  'reenviar borra todas las suscripciones del paciente');
select throws_ok($$ select public.portal_ver((select tok from qa_tok where k = 'p6_d1')) $$, '28000', 'acceso_invalido', 'un dispositivo viejo ya no entra');
select throws_ok($$ select public.portal_canjear_link((select tok from qa_tok where k = 'p6_link')) $$, '28000', 'acceso_invalido', 'el link viejo ya no se canjea');
select lives_ok($$ select public.portal_canjear_link((select v ->> 'token' from qa_r where k = 'reenvio')) $$, 'el link nuevo se canjea');
select is((select (v ->> 'telefono_cambiado')::timestamptz from qa_r where k = 'reenvio7'), pg_catalog.now() - interval '3 days',
  'teléfono cambiado hace 3 días: lo informa para la advertencia');
select is((select v -> 'telefono_cambiado' from qa_r where k = 'reenvio8'), 'null'::jsonb, 'teléfono cambiado hace 8 días: no lo informa');

-- ---------- 12. Vista previa del profesional ----------
insert into qa_r select 'esperado_p1', interno.datos_portal('b9000000-0000-4000-8000-00000000000a', 'c9000000-0000-4000-8000-000000000001', pg_catalog.now());
create temporary table qa_foto as
select pg_catalog.md5(pg_catalog.string_agg(id::text || coalesce(ultimo_uso::text, '') || coalesce(revocado::text, ''), ',' order by id)) as h,
       pg_catalog.count(*) as n
from public.paciente_accesos;
set local role authenticated;
set local request.jwt.claims to '{"sub":"a9000000-0000-4000-8000-00000000000a","role":"authenticated","aal":"aal1"}';
select is(public.profesional_vista_portal('c9000000-0000-4000-8000-000000000001'), (select v from qa_r where k = 'esperado_p1'),
  'la vista previa muestra exactamente lo que ve el paciente');
select is(
  (select pg_catalog.jsonb_build_object('l', v -> 'paciente' -> 'link_videollamada', 'd', v -> 'consultorio' -> 'direccion')
   from (select public.profesional_vista_portal('c9000000-0000-4000-8000-000000000003') v) s),
  '{"l":"https://meet.example/pv","d":null}'::jsonb, 'vista previa de un paciente virtual: link y sin dirección');
select throws_ok($$ select public.profesional_vista_portal('c9000000-0000-4000-8000-0000000000b1') $$, '42501', 'sin_permiso', 'A no ve la vista previa de un paciente de B');
select throws_ok($$ select public.profesional_vista_portal('c9000000-0000-4000-8000-0000000000ff') $$, '42501', 'sin_permiso', 'un paciente inexistente da sin_permiso');
set local request.jwt.claims to '{"sub":"a9000000-0000-4000-8000-00000000000b","role":"authenticated","aal":"aal1"}';
select throws_ok($$ select public.profesional_vista_portal('c9000000-0000-4000-8000-000000000001') $$, '42501', 'sin_permiso', 'B no ve la vista previa de un paciente de A');
set local request.jwt.claims to '{"sub":"a9000000-0000-4000-8000-00000000000c","role":"authenticated","aal":"aal1"}';
select throws_ok($$ select public.profesional_vista_portal('c9000000-0000-4000-8000-0000000000c1') $$, '42501', null, 'un profesional suspendido no ve la vista previa');
reset role;
set local role anon;
select throws_ok($$ select public.profesional_vista_portal('c9000000-0000-4000-8000-000000000001') $$, '42501', null, 'anon no ve la vista previa');
reset role;
select is(
  (select pg_catalog.md5(pg_catalog.string_agg(id::text || coalesce(ultimo_uso::text, '') || coalesce(revocado::text, ''), ',' order by id)) from public.paciente_accesos),
  (select h from qa_foto), 'la vista previa no crea, usa ni revoca accesos');

-- ---------- 13. ping ----------
set local role anon;
select is(public.ping(), pg_catalog.jsonb_build_object('ok', true, 'version_minima', '0.0.0'), 'ping como anon: solo ok y version_minima');
reset role;
set local role authenticated;
set local request.jwt.claims to '{"sub":"a9000000-0000-4000-8000-00000000000a","role":"authenticated","aal":"aal1"}';
select is(public.ping() -> 'ok', 'true'::jsonb, 'ping con sesión iniciada');
reset role;

-- ---------- 14. Limpieza diaria ----------
insert into interno.limites_portal (token_hash, ventana, escrituras) values
  (extensions.digest('qa-ventana-vieja', 'sha256'), pg_catalog.now() - interval '2 hours', 5),
  (extensions.digest('qa-ventana-nueva', 'sha256'), pg_catalog.now() - interval '10 minutes', 5);
insert into interno.limites_portal_paciente (paciente_id, ventana, escrituras) values
  ('c9000000-0000-4000-8000-000000000002', pg_catalog.now() - interval '2 hours', 5),
  ('c9000000-0000-4000-8000-000000000003', pg_catalog.now() - interval '10 minutes', 5);
select interno.limpiar_accesos(pg_catalog.now());
select is(
  (select pg_catalog.array_agg(paciente_id::text order by paciente_id) from interno.limites_portal_paciente
   where paciente_id in ('c9000000-0000-4000-8000-000000000002', 'c9000000-0000-4000-8000-000000000003')),
  array['c9000000-0000-4000-8000-000000000003'], 'limpieza: borra solo las ventanas de paciente vencidas');
select is(
  (select pg_catalog.array_agg(k || ' ' || case when revocado is null then 'vigente' when revocado = pg_catalog.now() then 'revocado hoy' else 'revocado antes' end order by k)
   from qa_acc where k like 'p9_%'),
  array['p9_d100 vigente', 'p9_d200 revocado hoy', 'p9_l10 vigente', 'p9_l31 revocado hoy', 'p9_r10 revocado antes'],
  'limpieza: revoca el dispositivo de 200 días y el link de 31, borra el revocado hace 240 y deja el resto');
select is(
  (select pg_catalog.array_agg(endpoint order by endpoint) from public.suscripciones_push where paciente_id = 'c9000000-0000-4000-8000-000000000009'),
  array['https://push.example/p9_d100'], 'limpieza: borra la suscripción del dispositivo vencido');
select is(
  (select pg_catalog.array_agg(escrituras) from interno.limites_portal
   where token_hash in (extensions.digest('qa-ventana-vieja', 'sha256'), extensions.digest('qa-ventana-nueva', 'sha256'))),
  array[5], 'limpieza: borra solo las ventanas de límite vencidas');
select is((select revocado from qa_acc where k = 'vencido180'), pg_catalog.now(), 'limpieza: revoca el dispositivo de 181 días');
select interno.limpiar_accesos(pg_catalog.now() + interval '30 days');
select is(
  (select pg_catalog.array_agg(e.actor || ' ' || e.evento || ' ' || coalesce(e.acceso_id::text, 'null'))
   from public.turnos_eventos e where e.turno_id = 'e9000000-0000-4000-8000-000000000006'),
  array['paciente cancelado_paciente null'], 'el acceso revocado hace 30 días se borra y su evento queda con acceso_id null');
select is((select pg_catalog.count(*) from qa_acc where k = 'salir'), 0::bigint, 'el acceso del que salió ya no existe');
select is(
  (select pg_catalog.array_agg(k order by k) from qa_acc where k like 'p9_%'),
  array['p9_d100', 'p9_l10'], 'a los 30 días de revocados se borran (y el link de 10 días ya venció pero sigue hasta el próximo corte)');
select is((select revocado from qa_acc where k = 'p9_l10'), pg_catalog.now() + interval '30 days', 'el link de 10 días se revoca al pasar los 30');
select is(
  (select pg_catalog.count(*) from cron.job where jobname = 'limpiar-accesos-portal' and schedule = '0 7 * * *'
     and command = 'select interno.limpiar_accesos()'),
  1::bigint, 'job diario a las 07:00 UTC');

-- ---------- 15. Grants ----------
select set_eq(
  $$ select p.proname::text from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname in ('public', 'interno') and pg_catalog.has_function_privilege('anon', p.oid, 'EXECUTE') $$,
  array['portal_ver', 'portal_canjear_link', 'portal_cancelar', 'portal_editar_telefono', 'portal_registrar_privacidad', 'portal_salir', 'ping',
        -- 2c-2: suscripciones del portal.
        'portal_guardar_suscripcion', 'portal_confirmar_recepcion',
        -- 2c-3: vinculación inversa y token ics.
        'vinculacion_iniciar', 'vinculacion_canjear', 'portal_aprobar_vinculacion', 'portal_token_ics', 'portal_ics'],
  'anon ejecuta exactamente las portal_*, vinculacion_* y ping');
select is(
  (select pg_catalog.count(*) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'interno' and p.proname in ('hash_token', 'crear_acceso', 'revocar_accesos', 'acceso_portal', 'canjear_link',
     'reenviar_acceso', 'limpiar_accesos', 'datos_portal', 'cancelar_portal', 'editar_telefono_portal', 'controlar_limite_portal')
     and (pg_catalog.has_function_privilege('anon', p.oid, 'EXECUTE') or pg_catalog.has_function_privilege('authenticated', p.oid, 'EXECUTE'))),
  0::bigint, 'los núcleos del portal en interno no los ejecuta ningún rol de la API');
select is(
  (select pg_catalog.count(*) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname in ('portal_ver', 'portal_canjear_link', 'portal_cancelar', 'portal_editar_telefono',
     'portal_registrar_privacidad', 'portal_salir', 'ping', 'reenviar_acceso', 'profesional_vista_portal')
     and p.prosecdef and p.proconfig @> array['search_path=""']),
  9::bigint, 'las 9 RPC de la 2c-1 (por nombre) son security definer con search_path vacío');
select is(
  (select pg_catalog.count(*) from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'interno' and c.relname in ('plataforma', 'limites_portal') and c.relrowsecurity),
  2::bigint, 'interno.plataforma e interno.limites_portal con RLS');

select * from finish();
rollback;
