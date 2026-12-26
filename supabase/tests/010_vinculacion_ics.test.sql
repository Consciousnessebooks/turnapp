-- Vinculación inversa y token ics (Fase 2c-3; ESPECIFICACION §6.2, §6.4, §6.5, §7.6; N-28).
-- Inicio (código ABCD-EFGH, solo hashes), canje pendiente, aprobación del paciente y del profesional, canje de un solo
-- uso con alerta, tope de 5 dispositivos y cupo de 10 canjes del link, errores sin oráculo, límites global y por IP,
-- token ics (emisión, rotación, feed mínimo, rechazos cruzados, reenviar acceso), limpieza y grants.
-- Al final, dos sesiones reales por dblink: dos canjes simultáneos del mismo secreto (exactamente uno recibe token) y
-- dos vinculaciones simultáneas del mismo paciente contra el tope de 5. Esos datos los confirma y borra una conexión
-- aparte (qa_datos) con ids de prefijo b9100000; contraseña por defecto del stack local (no es un secreto).
begin;
create extension if not exists pgtap with schema extensions;
create extension if not exists dblink with schema extensions;

select plan(137);

-- ---------- Datos ----------
insert into auth.users (id, email, aud, role) values
  ('a9100000-0000-4000-8000-00000000000a', 'vinc.a@qa.test', 'authenticated', 'authenticated'),
  ('a9100000-0000-4000-8000-00000000000b', 'vinc.b@qa.test', 'authenticated', 'authenticated');
insert into public.profesionales (id, user_id, nombre, apellido, especialidad, email, telefono, direccion, activo,
                                  honorario, duracion_min) values
  ('b9100000-0000-4000-8000-00000000000a', 'a9100000-0000-4000-8000-00000000000a', 'Martina', 'Vincprofqa', 'Especialqa',
   'vinc.a@qa.test', '+5491100000001', 'Calle Falsa 123', true, 9000, 50),
  ('b9100000-0000-4000-8000-00000000000b', 'a9100000-0000-4000-8000-00000000000b', 'Op', 'B', null,
   'vinc.b@qa.test', null, null, true, 9000, 50);
insert into public.pacientes (id, profesional_id, apellido, nombre, modalidad, activo) values
  ('c9100000-0000-4000-8000-000000000001', 'b9100000-0000-4000-8000-00000000000a', 'Pereyra', 'Ana', 'presencial', true),
  ('c9100000-0000-4000-8000-000000000002', 'b9100000-0000-4000-8000-00000000000a', 'Virtual', 'Vera', 'virtual', true),
  ('c9100000-0000-4000-8000-000000000003', 'b9100000-0000-4000-8000-00000000000a', 'Debaja', 'Ines', null, false),
  ('c9100000-0000-4000-8000-000000000004', 'b9100000-0000-4000-8000-00000000000a', 'Tope', 'Cuatro', null, true),
  ('c9100000-0000-4000-8000-000000000005', 'b9100000-0000-4000-8000-00000000000a', 'Limite', 'Cinco', null, true),
  ('c9100000-0000-4000-8000-0000000000b1', 'b9100000-0000-4000-8000-00000000000b', 'Beta', 'Uno', null, true);

create temporary table qa_tok (k text primary key, tok text not null);
insert into qa_tok
select v.k, interno.crear_acceso(v.prof::uuid, v.pac::uuid, v.origen)
from (values
  ('p1_disp', 'b9100000-0000-4000-8000-00000000000a', 'c9100000-0000-4000-8000-000000000001', 'dispositivo'),
  ('p1_ics_viejo', 'b9100000-0000-4000-8000-00000000000a', 'c9100000-0000-4000-8000-000000000001', 'ics'),
  ('p2_disp', 'b9100000-0000-4000-8000-00000000000a', 'c9100000-0000-4000-8000-000000000002', 'dispositivo'),
  ('p3_ics', 'b9100000-0000-4000-8000-00000000000a', 'c9100000-0000-4000-8000-000000000003', 'ics'),
  ('p4_link', 'b9100000-0000-4000-8000-00000000000a', 'c9100000-0000-4000-8000-000000000004', 'link'),
  ('p5_ip1', 'b9100000-0000-4000-8000-00000000000a', 'c9100000-0000-4000-8000-000000000005', 'dispositivo'),
  ('p5_ics180', 'b9100000-0000-4000-8000-00000000000a', 'c9100000-0000-4000-8000-000000000005', 'ics'),
  ('p2_lim', 'b9100000-0000-4000-8000-00000000000a', 'c9100000-0000-4000-8000-000000000002', 'dispositivo'),
  ('p4_ics', 'b9100000-0000-4000-8000-00000000000a', 'c9100000-0000-4000-8000-000000000004', 'ics'),
  ('b1_disp', 'b9100000-0000-4000-8000-00000000000b', 'c9100000-0000-4000-8000-0000000000b1', 'dispositivo')
) as v (k, prof, pac, origen);
-- P4: 9 dispositivos creados desde su link (todos activos; crear_acceso no aplica el tope).
insert into qa_tok
select 'p4_d' || i, interno.crear_acceso('b9100000-0000-4000-8000-00000000000a', 'c9100000-0000-4000-8000-000000000004', 'dispositivo')
from pg_catalog.generate_series(1, 9) i;
update public.paciente_accesos a set ultimo_uso = pg_catalog.now() - (substr(q.k, 5)::integer || ' days')::interval
from qa_tok q where q.k like 'p4_d%' and a.token_hash = extensions.digest(q.tok, 'sha256');
update public.paciente_accesos a set creado = pg_catalog.now() - interval '200 days', ultimo_uso = pg_catalog.now() - interval '181 days'
from qa_tok q where q.k = 'p5_ics180' and a.token_hash = extensions.digest(q.tok, 'sha256');
create temporary view qa_acc as
select q.k, a.* from qa_tok q join public.paciente_accesos a on a.token_hash = extensions.digest(q.tok, 'sha256');

-- Secretos de las apps (43 caracteres base64url) y respuestas recibidas.
create temporary table qa_sec (k text primary key, sec text not null);
insert into qa_sec values
  ('s1', pg_catalog.rpad('qasecretouno', 43, 'A')), ('s2', pg_catalog.rpad('qasecretodos', 43, 'B')),
  ('s3', pg_catalog.rpad('qasecretotres', 43, 'C')), ('s4', pg_catalog.rpad('qasecretocuatro', 43, 'D')),
  ('s5', pg_catalog.rpad('qasecretocinco', 43, 'E')), ('s6', pg_catalog.rpad('qasecretoseis', 43, 'F')),
  ('s7', pg_catalog.rpad('qasecretosiete', 43, 'G'));
create temporary table qa_res (k text primary key, r jsonb not null);
grant select on qa_tok, qa_sec, qa_acc to anon, authenticated, service_role;
grant select, insert on qa_res to anon, authenticated, service_role;

-- ---------- 1. Código ----------
select is(
  (select pg_catalog.count(*) from pg_catalog.generate_series(1, 500) i
   where interno.generar_codigo_vinculacion() !~ '^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{8}$'),
  0::bigint, '500 códigos: 8 caracteres del alfabeto sin I, L, O, 0 ni 1');
select is(
  (select pg_catalog.count(distinct ch) from (
     select pg_catalog.regexp_split_to_table(pg_catalog.string_agg(interno.generar_codigo_vinculacion(), ''), '') ch
     from pg_catalog.generate_series(1, 500)) x),
  31::bigint, 'aparecen los 31 caracteres del alfabeto');
select is(interno.normalizar_codigo_vinculacion(' abcd-efgh '), 'ABCDEFGH', 'normaliza minúsculas, guion y espacios');
select is(interno.normalizar_codigo_vinculacion('ABCD-EFG1'), null, 'un 1 no es del alfabeto');

-- ---------- 2. Inicio (anon) ----------
set local role anon;
insert into qa_res select k, public.portal_vinculacion_iniciar(sec) from qa_sec;
select throws_ok($$ select public.portal_vinculacion_iniciar((select sec from qa_sec where k = 's1')) $$,
  '28000', 'acceso_invalido', 'un secreto repetido: error único');
select throws_ok($$ select public.portal_vinculacion_iniciar('corto') $$, '28000', 'acceso_invalido', 'secreto mal formado');
select throws_ok($$ select public.portal_vinculacion_iniciar(null) $$, '28000', 'acceso_invalido', 'secreto nulo');
reset role;
select is((select pg_catalog.count(*) from qa_res where r ->> 'codigo' ~ '^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{4}-[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{4}$'),
  7::bigint, 'devuelve el código con formato ABCD-EFGH');
select is((select pg_catalog.count(*) from qa_res where (r ->> 'expira')::timestamptz = pg_catalog.now() + interval '10 minutes'),
  7::bigint, 'válido 10 minutos');
select is((select pg_catalog.array_agg(k order by k) from (select pg_catalog.jsonb_object_keys(r) k from qa_res where k = 's1') x),
  array['codigo', 'expira'], 'devuelve solo código y vencimiento');
select is(
  (select pg_catalog.count(*) from public.vinculaciones_pendientes v join qa_sec s on v.secreto_hash = extensions.digest(s.sec, 'sha256')
   join qa_res r on r.k = s.k and v.codigo_hash = interno.hash_codigo(pg_catalog.replace(r.r ->> 'codigo', '-', ''))
   where v.paciente_id is null and v.aprobada is null),
  7::bigint, 'guarda solo el SHA-256 del secreto y el HMAC del código, sin paciente');
select is(
  (select pg_catalog.count(*) from public.vinculaciones_pendientes v join qa_res r on r.k like 's_'
     and v.codigo_hash in (extensions.digest(pg_catalog.replace(r.r ->> 'codigo', '-', ''), 'sha256'),
                           extensions.digest(r.r ->> 'codigo', 'sha256'))),
  0::bigint, 'el hash del código no es un SHA-256 pelado (lleva el pepper)');
select is(interno.hash_codigo('ABCDEFGH'),
  extensions.hmac(pg_catalog.convert_to('ABCDEFGH', 'UTF8'), (select pepper from interno.vinculacion_config), 'sha256'),
  'hash_codigo es HMAC-SHA256 con el pepper de interno.vinculacion_config');

-- ---------- 2b. Tope de 500 vinculaciones vigentes sin canjear ----------
-- 7 vigentes + 492 de relleno = 499; las vencidas y las canjeadas no cuentan.
insert into public.vinculaciones_pendientes (secreto_hash, codigo_hash, creada, expira, canjeada)
select extensions.digest('qa-tope-' || i, 'sha256'), extensions.digest('qa-tope-c-' || i, 'sha256'),
       pg_catalog.now(), pg_catalog.now() + interval '10 minutes', null::timestamptz
from pg_catalog.generate_series(1, 492) i
union all
select extensions.digest('qa-tope-v-' || i, 'sha256'), extensions.digest('qa-tope-vc-' || i, 'sha256'),
       pg_catalog.now() - interval '20 minutes', pg_catalog.now() - interval '1 second', null
from pg_catalog.generate_series(1, 5) i
union all
select extensions.digest('qa-tope-k-' || i, 'sha256'), extensions.digest('qa-tope-kc-' || i, 'sha256'),
       pg_catalog.now(), pg_catalog.now() + interval '10 minutes', pg_catalog.now()
from pg_catalog.generate_series(1, 3) i;
set local role anon;
insert into qa_res select 'ini8', public.portal_vinculacion_iniciar(pg_catalog.rpad('qasecretoocho', 43, 'H'));
select throws_ok($$ select public.portal_vinculacion_iniciar(pg_catalog.rpad('qasecretonueve', 43, 'J')) $$,
  'P0001', 'limite_llamadas', 'con 500 vigentes sin canjear, iniciar se frena');
reset role;
select ok((select r ? 'codigo' from qa_res where k = 'ini8'),
  'con 499 vigentes (más vencidas y canjeadas, que no cuentan) todavía inicia');
delete from public.vinculaciones_pendientes where creada <= pg_catalog.now() and codigo_hash in (
  select extensions.digest(x, 'sha256') from pg_catalog.generate_series(1, 492) i,
    lateral (values ('qa-tope-c-' || i), ('qa-tope-vc-' || i), ('qa-tope-kc-' || i)) v(x));

-- ---------- 3. Canje pendiente ----------
set local role anon;
select is(public.portal_vinculacion_canjear((select sec from qa_sec where k = 's1')), '{"estado": "pendiente"}'::jsonb,
  'sin aprobar: pendiente');
select throws_ok($$ select public.portal_vinculacion_canjear(pg_catalog.repeat('Z', 43)) $$, '28000', 'acceso_invalido',
  'secreto desconocido: error único');
select throws_ok($$ select public.portal_vinculacion_canjear('x') $$, '28000', 'acceso_invalido', 'secreto mal formado al canjear');

-- ---------- 4. Aprobación del paciente ----------
select is(
  public.portal_aprobar_vinculacion((select tok from qa_tok where k = 'p1_disp'),
                                    ' ' || pg_catalog.lower((select r ->> 'codigo' from qa_res where k = 's1')) || ' '),
  '{"aprobada": true}'::jsonb, 'el paciente aprueba con su token (código en minúsculas y con espacios)');
select is(
  public.portal_aprobar_vinculacion((select tok from qa_tok where k = 'p1_disp'), (select r ->> 'codigo' from qa_res where k = 's1')),
  '{"aprobada": false}'::jsonb, 'el mismo código otra vez: falla sin error');
select is(public.portal_aprobar_vinculacion((select tok from qa_tok where k = 'p1_disp'), 'ABCD-EFGH'),
  '{"aprobada": false}'::jsonb, 'código inexistente: misma respuesta');
select is(public.portal_aprobar_vinculacion((select tok from qa_tok where k = 'p1_disp'), 'nada'),
  '{"aprobada": false}'::jsonb, 'código mal formado: misma respuesta');
select throws_ok(
  $$ select public.portal_aprobar_vinculacion((select tok from qa_tok where k = 'p1_ics_viejo'), (select r ->> 'codigo' from qa_res where k = 's2')) $$,
  '28000', 'acceso_invalido', 'un token ics no aprueba');
select throws_ok(
  $$ select public.portal_aprobar_vinculacion(pg_catalog.repeat('A', 43), (select r ->> 'codigo' from qa_res where k = 's2')) $$,
  '28000', 'acceso_invalido', 'un token inexistente no aprueba');
reset role;
select is(
  (select v.paciente_id::text || ' ' || v.profesional_id::text || ' ' || (v.aprobada = pg_catalog.now())::text
   from public.vinculaciones_pendientes v join qa_sec s on s.k = 's1' and v.secreto_hash = extensions.digest(s.sec, 'sha256')),
  'c9100000-0000-4000-8000-000000000001 b9100000-0000-4000-8000-00000000000a true', 'la vinculación queda aprobada para ese paciente');
select is(
  (select pg_catalog.array_agg(exito order by exito desc) from public.intentos_vinculacion where creado = pg_catalog.now()),
  array[true, false, false, false], 'registra un intento exitoso y tres fallidos (sin IP)');
select is((select pg_catalog.count(*) from public.intentos_vinculacion where creado = pg_catalog.now() and ip_hmac is not null),
  0::bigint, 'sin rol service_role no guarda IP');
select is((select escrituras from interno.limites_portal l join qa_acc a on a.token_hash = l.token_hash where a.k = 'p1_disp'),
  4, 'cada aprobación cuenta como escritura del token, también las fallidas');
-- Un código ya aprobado por un paciente no lo toma otro (de otro consultorio) antes del canje.
set local role anon;
select is(public.portal_aprobar_vinculacion((select tok from qa_tok where k = 'b1_disp'), (select r ->> 'codigo' from qa_res where k = 's1')),
  '{"aprobada": false}'::jsonb, 'un código ya aprobado no lo aprueba otro paciente');
reset role;
select is(
  (select v.paciente_id::text from public.vinculaciones_pendientes v join qa_sec s on s.k = 's1' and v.secreto_hash = extensions.digest(s.sec, 'sha256')),
  'c9100000-0000-4000-8000-000000000001', 'la vinculación sigue siendo del primer paciente');

-- ---------- 5. Canje ----------
set local role anon;
insert into qa_res select 'c1', public.portal_vinculacion_canjear((select sec from qa_sec where k = 's1'));
select throws_ok($$ select public.portal_vinculacion_canjear((select sec from qa_sec where k = 's1')) $$, '28000', 'acceso_invalido',
  'un segundo canje del mismo secreto: error único');
select is((select r ->> 'estado' from qa_res where k = 'c1'), 'vinculada', 'aprobada: entrega el token');
select ok((select r ->> 'token' ~ '^[A-Za-z0-9_-]{43}$' from qa_res where k = 'c1'), 'token de 32 bytes en base64url');
select is((public.portal_ver((select r ->> 'token' from qa_res where k = 'c1')) -> 'paciente' ->> 'apellido'), 'Pereyra',
  'el token nuevo abre el portal de ese paciente');
reset role;
select is(
  (select a.origen || ' ' || a.paciente_id from public.paciente_accesos a, qa_res r
   where r.k = 'c1' and a.token_hash = extensions.digest(r.r ->> 'token', 'sha256')),
  'dispositivo c9100000-0000-4000-8000-000000000001', 'el acceso es de dispositivo y del paciente que aprobó');
select is(
  (select v.canjeada from public.vinculaciones_pendientes v join qa_sec s on s.k = 's1' and v.secreto_hash = extensions.digest(s.sec, 'sha256')),
  pg_catalog.now(), 'la vinculación queda canjeada');
select is(
  (select pg_catalog.array_agg(titulo) from public.alertas where paciente_id = 'c9100000-0000-4000-8000-000000000001' and tipo = 'dispositivo'),
  array['Se vinculó un dispositivo nuevo a Pereyra'], 'alerta "Se vinculó un dispositivo nuevo a {Apellido}"');
select is((select pg_catalog.count(*) from public.notificaciones where paciente_id = 'c9100000-0000-4000-8000-000000000001'),
  0::bigint, 'la alerta no encola avisos');

-- ---------- 6. Vencida ----------
update public.vinculaciones_pendientes v set creada = pg_catalog.now() - interval '11 minutes', expira = pg_catalog.now() - interval '1 minute'
from qa_sec s where s.k = 's7' and v.secreto_hash = extensions.digest(s.sec, 'sha256');
set local role anon;
select is(
  public.portal_aprobar_vinculacion((select tok from qa_tok where k = 'p1_disp'), (select r ->> 'codigo' from qa_res where k = 's7')),
  '{"aprobada": false}'::jsonb, 'código vencido: falla sin oráculo');
select throws_ok($$ select public.portal_vinculacion_canjear((select sec from qa_sec where k = 's7')) $$, '28000', 'acceso_invalido',
  'secreto vencido: error único');

-- ---------- 7. Aprobación del profesional ----------
select throws_ok(
  $$ select public.aprobar_vinculacion('c9100000-0000-4000-8000-000000000002', (select r ->> 'codigo' from qa_res where k = 's2')) $$,
  '42501', null, 'anon no aprueba como profesional');
reset role;
set local role authenticated;
set local request.jwt.claims to '{"sub":"a9100000-0000-4000-8000-00000000000b","role":"authenticated","aal":"aal1"}';
select throws_ok(
  $$ select public.aprobar_vinculacion('c9100000-0000-4000-8000-000000000002', (select r ->> 'codigo' from qa_res where k = 's2')) $$,
  '42501', 'sin_permiso', 'otro profesional no aprueba para un paciente ajeno');
set local request.jwt.claims to '{"sub":"a9100000-0000-4000-8000-00000000000a","role":"authenticated","aal":"aal1"}';
select throws_ok(
  $$ select public.aprobar_vinculacion('c9100000-0000-4000-8000-000000000003', (select r ->> 'codigo' from qa_res where k = 's2')) $$,
  'P0001', 'paciente_inactivo', 'no aprueba para un paciente de baja');
select is(public.aprobar_vinculacion('c9100000-0000-4000-8000-000000000002', (select r ->> 'codigo' from qa_res where k = 's2')),
  '{"aprobada": true}'::jsonb, 'el profesional aprueba desde la ficha');
reset role;
set local role anon;
insert into qa_res select 'c2', public.portal_vinculacion_canjear((select sec from qa_sec where k = 's2'));
reset role;
select is(
  (select a.paciente_id::text from public.paciente_accesos a, qa_res r
   where r.k = 'c2' and a.token_hash = extensions.digest(r.r ->> 'token', 'sha256') and a.origen = 'dispositivo'),
  'c9100000-0000-4000-8000-000000000002', 'el canje entrega un dispositivo del paciente aprobado por el profesional');

-- ---------- 8. Paciente dado de baja entre aprobar y canjear ----------
set local role authenticated;
set local request.jwt.claims to '{"sub":"a9100000-0000-4000-8000-00000000000a","role":"authenticated","aal":"aal1"}';
select is(public.aprobar_vinculacion('c9100000-0000-4000-8000-000000000005', (select r ->> 'codigo' from qa_res where k = 's6')),
  '{"aprobada": true}'::jsonb, 'aprobada para P5');
reset role;
update public.pacientes set activo = false where id = 'c9100000-0000-4000-8000-000000000005';
set local role anon;
select throws_ok($$ select public.portal_vinculacion_canjear((select sec from qa_sec where k = 's6')) $$, '28000', 'acceso_invalido',
  'paciente dado de baja después de aprobar: no recibe token');
reset role;
update public.pacientes set activo = true where id = 'c9100000-0000-4000-8000-000000000005';

-- ---------- 8b. Profesional suspendido entre aprobar y canjear ----------
set local role authenticated;
set local request.jwt.claims to '{"sub":"a9100000-0000-4000-8000-00000000000a","role":"authenticated","aal":"aal1"}';
select is(public.aprobar_vinculacion('c9100000-0000-4000-8000-000000000002', (select r ->> 'codigo' from qa_res where k = 'ini8')),
  '{"aprobada": true}'::jsonb, 'aprobada para P2 antes de suspender');
reset role;
update public.profesionales set activo = false where id = 'b9100000-0000-4000-8000-00000000000a';
set local role anon;
select throws_ok($$ select public.portal_vinculacion_canjear(pg_catalog.rpad('qasecretoocho', 43, 'H')) $$, '28000', 'acceso_invalido',
  'profesional suspendido después de aprobar: no recibe token');
select throws_ok($$ select public.portal_aprobar_vinculacion((select tok from qa_tok where k = 'p2_disp'), 'ZZZZ-ZZZZ') $$,
  '28000', 'acceso_invalido', 'con el profesional suspendido, su paciente no aprueba');
reset role;
update public.profesionales set activo = true where id = 'b9100000-0000-4000-8000-00000000000a';

-- ---------- 9. Tope de 5 dispositivos y cupo de 10 canjes del link ----------
set local role anon;
select is(public.portal_aprobar_vinculacion((select tok from qa_tok where k = 'p4_link'), (select r ->> 'codigo' from qa_res where k = 's3')),
  '{"aprobada": true}'::jsonb, 'P4 aprueba con su link (9 dispositivos ya creados desde el link)');
insert into qa_res select 'c3', public.portal_vinculacion_canjear((select sec from qa_sec where k = 's3'));
reset role;
select is(
  (select pg_catalog.count(*) from public.paciente_accesos where paciente_id = 'c9100000-0000-4000-8000-000000000004'
     and origen = 'dispositivo' and revocado is null),
  5::bigint, 'quedan 5 dispositivos activos');
select is(
  (select pg_catalog.array_agg(k order by k) from qa_acc where k like 'p4_d%' and revocado is null),
  array['p4_d1', 'p4_d2', 'p4_d3', 'p4_d4'], 'se revocan los de uso más viejo y queda el nuevo');
set local role anon;
select throws_ok($$ select public.portal_canjear_link((select tok from qa_tok where k = 'p4_link')) $$, '28000', 'acceso_invalido',
  'el dispositivo vinculado cuenta para el cupo de 10 canjes del link: el link ya no canjea');
select is(public.portal_aprobar_vinculacion((select tok from qa_tok where k = 'p4_link'), (select r ->> 'codigo' from qa_res where k = 's4')),
  '{"aprobada": true}'::jsonb, 'la vinculación no se frena por el cupo del link');
select is((public.portal_vinculacion_canjear((select sec from qa_sec where k = 's4')) ->> 'estado'), 'vinculada',
  'y entrega el undécimo dispositivo');
reset role;

-- ---------- 10. Límite por IP (solo service_role) ----------
set local role anon;
select is(public.portal_aprobar_vinculacion((select tok from qa_tok where k = 'p5_ip1'), 'ZZZZ-ZZZZ', '203.0.113.7'),
  '{"aprobada": false}'::jsonb, 'anon puede mandar una IP, pero se ignora');
reset role;
select is((select pg_catalog.count(*) from public.intentos_vinculacion where ip_hmac is not null), 0::bigint, 'la IP de anon no se guarda');
set local role service_role;
set local request.jwt.claims to '{"role":"service_role"}';
select is(
  (select pg_catalog.count(*) from pg_catalog.generate_series(1, 9) i
   where public.portal_aprobar_vinculacion((select tok from qa_tok where k = 'p5_ip1'), 'ZZZZ-ZZZZ', '203.0.113.7') = '{"aprobada": false}'),
  9::bigint, 'service_role: 9 fallidas desde la misma IP');
select is(public.portal_aprobar_vinculacion((select tok from qa_tok where k = 'p5_ip1'), 'ZZZZ-ZZZZ', '203.0.113.7'),
  '{"aprobada": false}'::jsonb, 'la décima todavía se registra');
select throws_ok(
  $$ select public.portal_aprobar_vinculacion((select tok from qa_tok where k = 'p5_ip1'), (select r ->> 'codigo' from qa_res where k = 's5'), '203.0.113.7') $$,
  'P0001', 'limite_llamadas', 'con 10 fallidas en la hora, esa IP queda frenada aunque el código sea válido');
select is(
  public.portal_aprobar_vinculacion((select tok from qa_tok where k = 'p5_ip1'), (select r ->> 'codigo' from qa_res where k = 's5'), '198.51.100.9'),
  '{"aprobada": true}'::jsonb, 'otra IP sigue pudiendo');
reset role;
select is(
  (select pg_catalog.count(distinct ip_hmac) || ' ' || pg_catalog.count(*) from public.intentos_vinculacion where ip_hmac is not null),
  '2 11', 'guarda el HMAC de cada IP');
select is(
  (select pg_catalog.count(*) from public.intentos_vinculacion
   where ip_hmac in (extensions.digest('203.0.113.7', 'sha256'), extensions.digest('203.0.113.7/32', 'sha256'))),
  0::bigint, 'el HMAC no es el hash simple de la IP (lleva pepper)');
update public.intentos_vinculacion set creado = pg_catalog.now() - interval '61 minutes' where ip_hmac is not null and not exito;
set local role service_role;
set local request.jwt.claims to '{"role":"service_role"}';
select is(public.portal_aprobar_vinculacion((select tok from qa_tok where k = 'p5_ip1'), 'ZZZZ-ZZZZ', '203.0.113.7'),
  '{"aprobada": false}'::jsonb, 'las fallidas de hace más de una hora no cuentan para la IP');
reset role;

-- ---------- 11. Límite global ----------
insert into public.intentos_vinculacion (exito, creado)
select true, pg_catalog.now() - interval '1 minute' from pg_catalog.generate_series(1, 50);
set local role anon;
select is(public.portal_aprobar_vinculacion((select tok from qa_tok where k = 'p2_disp'), 'ZZZZ-ZZZZ'),
  '{"aprobada": false}'::jsonb, '50 exitosas en la hora no cierran: solo cuentan las fallidas');
reset role;
insert into public.intentos_vinculacion (exito, creado)
select false, pg_catalog.now() - interval '1 minute' from pg_catalog.generate_series(1, 50);
set local role anon;
select throws_ok(
  $$ select public.portal_aprobar_vinculacion((select tok from qa_tok where k = 'p2_disp'), 'ZZZZ-ZZZZ') $$,
  'P0001', 'limite_llamadas', '50 fallidas en la hora en toda la plataforma: cerrado');
reset role;
-- La vía del profesional (con sesión) no queda cerrada por el corte global ni cuenta intentos.
insert into qa_res select 'prof_cerrado', interno.iniciar_vinculacion(pg_catalog.rpad('qasecretoprof', 43, 'K'), pg_catalog.now());
create temporary table qa_n as select pg_catalog.count(*) as n from public.intentos_vinculacion;
set local role authenticated;
set local request.jwt.claims to '{"sub":"a9100000-0000-4000-8000-00000000000a","role":"authenticated","aal":"aal1"}';
select is(public.aprobar_vinculacion('c9100000-0000-4000-8000-000000000002', 'ZZZZ-ZZZZ'),
  '{"aprobada": false}'::jsonb, 'con el portal cerrado, el profesional sigue pudiendo intentar (fallida sin error)');
select is(public.aprobar_vinculacion('c9100000-0000-4000-8000-000000000002', (select r ->> 'codigo' from qa_res where k = 'prof_cerrado')),
  '{"aprobada": true}'::jsonb, 'y aprueba un código válido');
reset role;
select is((select pg_catalog.count(*) from public.intentos_vinculacion), (select n from qa_n),
  'las aprobaciones del profesional no registran intentos ni suman al corte global');
update public.intentos_vinculacion set creado = pg_catalog.now() - interval '16 minutes' where creado >= pg_catalog.now() - interval '1 hour';
set local role anon;
select is(public.portal_aprobar_vinculacion((select tok from qa_tok where k = 'p2_disp'), 'ZZZZ-ZZZZ'),
  '{"aprobada": false}'::jsonb, 'pasados 15 minutos desde la última fallida se reabre');
select throws_ok(
  $$ select public.portal_aprobar_vinculacion((select tok from qa_tok where k = 'p2_disp'), 'ZZZZ-ZZZZ') $$,
  'P0001', 'limite_llamadas', 'y una fallida más lo vuelve a cerrar 15 minutos');
reset role;
delete from public.intentos_vinculacion;

-- ---------- 11b. Límite de 20 escrituras por token ----------
insert into interno.limites_portal (token_hash, ventana, escrituras)
select token_hash, pg_catalog.now(), 20 from qa_acc where k = 'p2_lim';
set local role anon;
select throws_ok($$ select public.portal_aprobar_vinculacion((select tok from qa_tok where k = 'p2_lim'), 'ZZZZ-ZZZZ') $$,
  'P0001', 'limite_llamadas', 'con 20 escrituras en la hora, el token no aprueba');
select throws_ok($$ select public.portal_token_ics((select tok from qa_tok where k = 'p2_lim')) $$,
  'P0001', 'limite_llamadas', 'ni emite un ics');
reset role;
select is((select pg_catalog.count(*) from public.intentos_vinculacion), 0::bigint, 'el rechazo por límite no registra intento');

-- ---------- 12. Token ics ----------
insert into public.turnos (id, profesional_id, paciente_id, origen, inicio, fin, estado, honorario) values
  ('e9100000-0000-4000-8000-000000000001', 'b9100000-0000-4000-8000-00000000000a', 'c9100000-0000-4000-8000-000000000001', 'extra',
   pg_catalog.now() + interval '2 days', pg_catalog.now() + interval '2 days 50 minutes', 'confirmado', 9000),
  ('e9100000-0000-4000-8000-000000000002', 'b9100000-0000-4000-8000-00000000000a', 'c9100000-0000-4000-8000-000000000001', 'extra',
   pg_catalog.now() + interval '3 days', pg_catalog.now() + interval '3 days 50 minutes', 'cancelado_profesional', 9000),
  ('e9100000-0000-4000-8000-000000000003', 'b9100000-0000-4000-8000-00000000000a', 'c9100000-0000-4000-8000-000000000001', 'extra',
   pg_catalog.now() + interval '4 days', pg_catalog.now() + interval '4 days 50 minutes', 'cancelado_profesional', 9000),
  ('e9100000-0000-4000-8000-000000000004', 'b9100000-0000-4000-8000-00000000000a', 'c9100000-0000-4000-8000-000000000001', 'extra',
   pg_catalog.now() - interval '40 days', pg_catalog.now() - interval '40 days' + interval '50 minutes', 'realizado', 9000),
  ('e9100000-0000-4000-8000-000000000005', 'b9100000-0000-4000-8000-00000000000a', 'c9100000-0000-4000-8000-000000000001', 'extra',
   pg_catalog.now() - interval '5 days', pg_catalog.now() - interval '5 days' + interval '50 minutes', 'ausente', 9000),
  ('e9100000-0000-4000-8000-000000000006', 'b9100000-0000-4000-8000-00000000000a', 'c9100000-0000-4000-8000-000000000002', 'extra',
   pg_catalog.now() + interval '5 days', pg_catalog.now() + interval '5 days 50 minutes', 'confirmado', 9000);
insert into public.turnos_eventos (turno_id, profesional_id, actor, evento) values
  ('e9100000-0000-4000-8000-000000000002', 'b9100000-0000-4000-8000-00000000000a', 'profesional', 'creado'),
  ('e9100000-0000-4000-8000-000000000002', 'b9100000-0000-4000-8000-00000000000a', 'profesional', 'movido'),
  ('e9100000-0000-4000-8000-000000000002', 'b9100000-0000-4000-8000-00000000000a', 'profesional', 'cancelado_profesional'),
  ('e9100000-0000-4000-8000-000000000003', 'b9100000-0000-4000-8000-00000000000a', 'sistema', 'conflicto_descartado');

set local role anon;
insert into qa_res select 'ics1', public.portal_token_ics((select tok from qa_tok where k = 'p1_disp'));
insert into qa_res select 'ics2', public.portal_token_ics((select tok from qa_tok where k = 'p1_disp'));
insert into qa_res select 'ics_p2', public.portal_token_ics((select tok from qa_tok where k = 'p2_disp'));
select ok((select r ->> 'token' ~ '^[A-Za-z0-9_-]{43}$' from qa_res where k = 'ics1'), 'portal_token_ics devuelve un token de 32 bytes');
select throws_ok($$ select public.portal_ics((select r ->> 'token' from qa_res where k = 'ics1')) $$, '28000', 'acceso_invalido',
  'emitir otro rota: el ics anterior deja de servir');
select throws_ok($$ select public.portal_ics((select tok from qa_tok where k = 'p1_ics_viejo')) $$, '28000', 'acceso_invalido',
  'el ics creado antes también quedó revocado');
insert into qa_res select 'feed', public.portal_ics((select r ->> 'token' from qa_res where k = 'ics2'));
insert into qa_res select 'feed_p2', public.portal_ics((select r ->> 'token' from qa_res where k = 'ics_p2'));
reset role;
select is(
  (select pg_catalog.count(*) from public.paciente_accesos where paciente_id = 'c9100000-0000-4000-8000-000000000001'
     and origen = 'ics' and revocado is null),
  1::bigint, 'un solo ics vigente por paciente');
select is((select pg_catalog.array_agg(k order by k) from (select pg_catalog.jsonb_object_keys(r) k from qa_res where k = 'feed') x),
  array['direccion', 'eventos', 'zona_horaria'], 'el feed trae solo zona, dirección y eventos');
select is((select r ->> 'direccion' from qa_res where k = 'feed'), 'Calle Falsa 123', 'presencial: con dirección');
select is((select r -> 'direccion' from qa_res where k = 'feed_p2'), 'null'::jsonb, 'virtual: sin dirección');
select is(
  (select pg_catalog.array_agg(k order by k) from (
     select distinct pg_catalog.jsonb_object_keys(e) k from qa_res, pg_catalog.jsonb_array_elements(r -> 'eventos') e where qa_res.k = 'feed') x),
  array['estado', 'fin', 'inicio', 'sequence', 'uid'], 'cada evento: uid, inicio, fin, estado y sequence (sin honorario ni nombres)');
select is(
  (select pg_catalog.array_agg(e ->> 'uid' || ' ' || (e ->> 'estado') || ' ' || (e ->> 'sequence') order by e ->> 'inicio')
   from qa_res, pg_catalog.jsonb_array_elements(r -> 'eventos') e where qa_res.k = 'feed'),
  array['e9100000-0000-4000-8000-000000000005 confirmado 0', 'e9100000-0000-4000-8000-000000000001 confirmado 0',
        'e9100000-0000-4000-8000-000000000002 cancelado 3'],
  'eventos desde 31 días atrás, cancelados como cancelado, sin el descartado y sequence = cantidad de cambios');
select is((select (r -> 'eventos' -> 1 ->> 'inicio')::timestamptz from qa_res where k = 'feed'), pg_catalog.now() + interval '2 days',
  'inicio en timestamptz');
select ok(
  (select r::text !~* 'Vincprofqa|Martina|Especialqa|Pereyra|9000' from qa_res where k = 'feed'),
  'sin nombre ni especialidad del profesional, sin paciente ni honorario');
select is(
  (select pg_catalog.array_agg(e ->> 'uid') from qa_res, pg_catalog.jsonb_array_elements(r -> 'eventos') e where qa_res.k = 'feed_p2'),
  array['e9100000-0000-4000-8000-000000000006'], 'cada feed trae solo los turnos de su paciente');
select is(
  (select a.ultimo_uso from public.paciente_accesos a, qa_res r where r.k = 'ics2' and a.token_hash = extensions.digest(r.r ->> 'token', 'sha256')),
  pg_catalog.now(), 'portal_ics marca ultimo_uso');
update public.paciente_accesos a set ultimo_uso = pg_catalog.now() - interval '30 minutes'
from qa_res r where r.k = 'ics2' and a.token_hash = extensions.digest(r.r ->> 'token', 'sha256');
set local role anon;
select public.portal_ics((select r ->> 'token' from qa_res where k = 'ics2')) is not null;
reset role;
select is(
  (select a.ultimo_uso from public.paciente_accesos a, qa_res r where r.k = 'ics2' and a.token_hash = extensions.digest(r.r ->> 'token', 'sha256')),
  pg_catalog.now() - interval '30 minutes', 'usado hace 30 minutos: no reescribe ultimo_uso');
update public.paciente_accesos a set ultimo_uso = pg_catalog.now() - interval '61 minutes'
from qa_res r where r.k = 'ics2' and a.token_hash = extensions.digest(r.r ->> 'token', 'sha256');
set local role anon;
select public.portal_ics((select r ->> 'token' from qa_res where k = 'ics2')) is not null;
reset role;
select is(
  (select a.ultimo_uso from public.paciente_accesos a, qa_res r where r.k = 'ics2' and a.token_hash = extensions.digest(r.r ->> 'token', 'sha256')),
  pg_catalog.now(), 'usado hace más de una hora: lo actualiza');

-- El ics no sirve para las portal_* y los demás tokens no sirven para portal_ics.
set local role anon;
select throws_ok($$ select public.portal_ver((select r ->> 'token' from qa_res where k = 'ics2')) $$, '28000', 'acceso_invalido',
  'portal_ver rechaza el ics');
select throws_ok($$ select public.portal_token_ics((select r ->> 'token' from qa_res where k = 'ics2')) $$, '28000', 'acceso_invalido',
  'un ics no emite otro ics');
select throws_ok($$ select public.portal_canjear_link((select r ->> 'token' from qa_res where k = 'ics2')) $$, '28000', 'acceso_invalido',
  'un ics no canjea');
select throws_ok($$ select public.portal_cancelar((select r ->> 'token' from qa_res where k = 'ics2'), 'e9100000-0000-4000-8000-000000000001') $$,
  '28000', 'acceso_invalido', 'un ics no cancela');
select throws_ok($$ select public.portal_ics((select tok from qa_tok where k = 'p1_disp')) $$, '28000', 'acceso_invalido',
  'portal_ics rechaza un token de dispositivo');
select throws_ok($$ select public.portal_ics((select tok from qa_tok where k = 'p4_link')) $$, '28000', 'acceso_invalido',
  'portal_ics rechaza un link');
select throws_ok($$ select public.portal_ics('corto') $$, '28000', 'acceso_invalido', 'portal_ics rechaza un token mal formado');
select throws_ok($$ select public.portal_ics((select tok from qa_tok where k = 'p3_ics')) $$, '28000', 'acceso_invalido',
  'portal_ics rechaza el ics de un paciente de baja');
select throws_ok($$ select public.portal_ics((select tok from qa_tok where k = 'p5_ics180')) $$, '28000', 'acceso_invalido',
  'portal_ics rechaza un ics sin uso hace 181 días');
reset role;

-- Profesional suspendido: el feed deja de responder.
update public.profesionales set activo = false where id = 'b9100000-0000-4000-8000-00000000000a';
set local role anon;
select throws_ok($$ select public.portal_ics((select r ->> 'token' from qa_res where k = 'ics2')) $$, '28000', 'acceso_invalido',
  'portal_ics rechaza con el profesional inactivo');
reset role;
update public.profesionales set activo = true where id = 'b9100000-0000-4000-8000-00000000000a';

-- Máximo 400 eventos: 20 pasados (dentro de los 31 días) y 390 futuros. Se caen los 10 pasados más viejos, ningún futuro.
insert into public.turnos (profesional_id, paciente_id, origen, inicio, fin, estado, honorario)
select 'b9100000-0000-4000-8000-00000000000a', 'c9100000-0000-4000-8000-000000000004', 'extra',
       pg_catalog.now() + case when i < 20 then interval '-20 days' else interval '10 days' end + i * interval '1 hour',
       pg_catalog.now() + case when i < 20 then interval '-20 days' else interval '10 days' end + i * interval '1 hour'
         + interval '50 minutes', 'confirmado', 9000
from pg_catalog.generate_series(0, 409) i;
set local role anon;
insert into qa_res select 'feed_p4', public.portal_ics((select tok from qa_tok where k = 'p4_ics'));
reset role;
select is((select pg_catalog.jsonb_array_length(r -> 'eventos') from qa_res where k = 'feed_p4'), 400, '410 turnos: el feed trae 400');
select is(
  (select pg_catalog.count(*) from qa_res, pg_catalog.jsonb_array_elements(r -> 'eventos') e
   where qa_res.k = 'feed_p4' and (e ->> 'inicio')::timestamptz > pg_catalog.now()),
  390::bigint, 'están todos los futuros, también el más lejano');
select is((select (r -> 'eventos' -> 0 ->> 'inicio')::timestamptz from qa_res where k = 'feed_p4'),
  pg_catalog.now() - interval '20 days' + 10 * interval '1 hour', 'se caen los 10 pasados más viejos y sigue ordenado por inicio');

-- Reenviar acceso revoca el ics.
set local role authenticated;
set local request.jwt.claims to '{"sub":"a9100000-0000-4000-8000-00000000000a","role":"authenticated","aal":"aal1"}';
select lives_ok($$ select public.reenviar_acceso('c9100000-0000-4000-8000-000000000001') $$, 'reenviar acceso a P1');
reset role;
set local role anon;
select throws_ok($$ select public.portal_ics((select r ->> 'token' from qa_res where k = 'ics2')) $$, '28000', 'acceso_invalido',
  'después de reenviar acceso el ics ya no sirve');
reset role;

-- ---------- 13. Limpieza ----------
insert into public.vinculaciones_pendientes (secreto_hash, codigo_hash, creada, expira, canjeada, paciente_id, profesional_id, aprobada) values
  (extensions.digest('qa-l-vencida', 'sha256'), extensions.digest('qa-l-vencida-c', 'sha256'),
   pg_catalog.now() - interval '31 days', pg_catalog.now() - interval '31 days' + interval '10 minutes', null, null, null, null),
  (extensions.digest('qa-l-canjeada', 'sha256'), extensions.digest('qa-l-canjeada-c', 'sha256'),
   pg_catalog.now() - interval '40 days', pg_catalog.now() - interval '40 days' + interval '10 minutes', pg_catalog.now() - interval '40 days',
   'c9100000-0000-4000-8000-000000000002', 'b9100000-0000-4000-8000-00000000000a', pg_catalog.now() - interval '40 days'),
  (extensions.digest('qa-l-reciente', 'sha256'), extensions.digest('qa-l-reciente-c', 'sha256'),
   pg_catalog.now() - interval '2 days', pg_catalog.now() - interval '2 days' + interval '10 minutes', null, null, null, null);
insert into public.intentos_vinculacion (ip_hmac, exito, creado) values
  (extensions.digest('qa-ip-vieja', 'sha256'), false, pg_catalog.now() - interval '25 hours'),
  (extensions.digest('qa-ip-nueva', 'sha256'), false, pg_catalog.now() - interval '23 hours');
update public.paciente_accesos a set creado = pg_catalog.now() - interval '200 days', ultimo_uso = pg_catalog.now() - interval '181 days'
from qa_res r where r.k = 'ics_p2' and a.token_hash = extensions.digest(r.r ->> 'token', 'sha256');
select interno.limpiar_accesos(pg_catalog.now());
select is(
  (select pg_catalog.count(*) from public.vinculaciones_pendientes
   where secreto_hash in (extensions.digest('qa-l-vencida', 'sha256'), extensions.digest('qa-l-canjeada', 'sha256'))),
  0::bigint, 'limpieza: borra vinculaciones vencidas o canjeadas hace más de 30 días');
select is(
  (select pg_catalog.count(*) from public.vinculaciones_pendientes where secreto_hash = extensions.digest('qa-l-reciente', 'sha256')),
  1::bigint, 'limpieza: deja la vencida hace 2 días');
select is(
  (select pg_catalog.array_agg(ip_hmac = extensions.digest('qa-ip-nueva', 'sha256')) from public.intentos_vinculacion),
  array[true], 'limpieza: borra los intentos (y su HMAC de IP) de más de 24 horas');
select is(
  (select a.revocado from public.paciente_accesos a, qa_res r where r.k = 'ics_p2' and a.token_hash = extensions.digest(r.r ->> 'token', 'sha256')),
  pg_catalog.now(), 'limpieza: revoca el ics sin uso hace 181 días');

-- ---------- 14. Grants y catálogo ----------
select is(
  (select pg_catalog.count(*) from cron.job where jobname = 'limpiar-accesos-portal' and command like '%interno.limpiar_accesos()%')
  + (select pg_catalog.count(*) from pg_catalog.pg_proc where oid = 'interno.limpiar_accesos(timestamptz)'::regprocedure
       and prosrc like '%vinculaciones_pendientes%' and prosrc like '%intentos_vinculacion%'),
  2::bigint, 'el job diario agendado llama a la limpieza que incluye vinculaciones e intentos');
select is(
  (select pg_catalog.count(*) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'interno' and p.proname in ('rol_de_llamada', 'normalizar_codigo_vinculacion', 'generar_codigo_vinculacion',
     'crear_dispositivo', 'iniciar_vinculacion', 'aprobar_vinculacion', 'ip_de_llamada', 'canjear_vinculacion', 'acceso_ics',
     'datos_ics', 'emitir_ics', 'hash_codigo')
     and not pg_catalog.has_function_privilege('anon', p.oid, 'EXECUTE')
     and not pg_catalog.has_function_privilege('authenticated', p.oid, 'EXECUTE')
     and not pg_catalog.has_function_privilege('service_role', p.oid, 'EXECUTE')),
  12::bigint, 'los 12 núcleos nuevos de interno no los ejecuta ningún rol de la API');
select is(
  (select pg_catalog.count(*) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname in ('portal_vinculacion_iniciar', 'portal_vinculacion_canjear', 'portal_aprobar_vinculacion',
     'aprobar_vinculacion', 'portal_token_ics', 'portal_ics')
     and p.prosecdef and p.proconfig @> array['search_path=""']),
  6::bigint, 'las 6 RPC nuevas son security definer con search_path vacío');
select ok(pg_catalog.has_function_privilege('service_role', 'public.portal_ics(text)', 'EXECUTE')
          and pg_catalog.has_function_privilege('service_role', 'public.portal_token_ics(text)', 'EXECUTE')
          and pg_catalog.has_function_privilege('service_role', 'public.portal_vinculacion_iniciar(text)', 'EXECUTE')
          and pg_catalog.has_function_privilege('service_role', 'public.portal_vinculacion_canjear(text)', 'EXECUTE')
          and pg_catalog.has_function_privilege('service_role', 'public.portal_aprobar_vinculacion(text, text, inet)', 'EXECUTE'),
  'service_role ejecuta las portal_* de vinculación e ics (Edge Functions de la Fase 3)');
select is(
  (select pg_catalog.count(*) from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and (p.proname like 'vinculacion\_%' or p.proname in ('vinculacion_iniciar', 'vinculacion_canjear'))),
  0::bigint, 'no quedan funciones vinculacion_* fuera del prefijo portal_* (CLAUDE.md: anon solo portal_* y ping)');
select ok(not pg_catalog.has_function_privilege('anon', 'public.aprobar_vinculacion(uuid, text)', 'EXECUTE'),
  'anon no ejecuta aprobar_vinculacion');
select ok((select c.relrowsecurity from pg_catalog.pg_class c where c.oid = 'interno.vinculacion_config'::regclass),
  'interno.vinculacion_config con RLS');
select ok(not pg_catalog.has_table_privilege('service_role', 'interno.vinculacion_config', 'SELECT')
          and not pg_catalog.has_table_privilege('anon', 'interno.vinculacion_config', 'SELECT'),
  'el pepper no lo lee ningún rol de la API');

-- ---------- 15. Concurrencia (dblink) ----------
create temporary table qa_conexion as
select pg_catalog.format(
  'host=%s port=%s dbname=%s user=postgres password=postgres',
  pg_catalog.host(pg_catalog.inet_server_addr()), pg_catalog.current_setting('port'), pg_catalog.current_database()
) as dsn;
select isnt((select dsn from qa_conexion), null, 'la sesión de test llega por TCP (dblink necesita la IP del servidor)');
select extensions.dblink_connect(c, (select dsn from qa_conexion)) from (values ('qa_datos'), ('qa_1'), ('qa_2')) as v(c);

-- Profesional y paciente confirmados con 4 dispositivos y tres vinculaciones aprobadas (secretos conocidos).
select lives_ok($q$
  select extensions.dblink_exec('qa_datos', $d$
    delete from public.profesionales where id = 'b9100000-0000-4000-8000-0000000000cc';
    insert into public.profesionales (id, nombre, apellido, email, activo, honorario)
      values ('b9100000-0000-4000-8000-0000000000cc', 'QA', 'Vincconc', 'vinc.conc@qa.test', true, 8000);
    insert into public.pacientes (id, profesional_id, apellido, nombre, activo)
      values ('c9100000-0000-4000-8000-0000000000cc', 'b9100000-0000-4000-8000-0000000000cc', 'Concurrente', 'Uno', true);
    select interno.crear_acceso('b9100000-0000-4000-8000-0000000000cc', 'c9100000-0000-4000-8000-0000000000cc', 'dispositivo')
    from pg_catalog.generate_series(1, 4);
    insert into public.vinculaciones_pendientes (secreto_hash, codigo_hash, expira, paciente_id, profesional_id, aprobada)
    select extensions.digest(pg_catalog.rpad(s, 43, 'Q'), 'sha256'), interno.hash_codigo(s || '-codigo'),
           pg_catalog.now() + interval '10 minutes', 'c9100000-0000-4000-8000-0000000000cc',
           'b9100000-0000-4000-8000-0000000000cc', pg_catalog.now()
    from (values ('qaconcuno'), ('qaconcdos'), ('qaconctres')) v(s);
  $d$)
$q$, 'datos confirmados en una conexión aparte');
select extensions.dblink_exec(c, 'set role anon') from (values ('qa_1'), ('qa_2')) as v(c);
create temporary table qa_pid as
select p from extensions.dblink('qa_2', 'select pg_catalog.pg_backend_pid()') as t(p integer);
create function pg_temp.espera_bloqueo(p_pid integer) returns boolean
language plpgsql as $f$
begin
  for i in 1..200 loop
    if exists (select 1 from pg_catalog.pg_locks l where l.pid = p_pid and not l.granted) then
      return true;
    end if;
    perform pg_catalog.pg_sleep(0.05);
  end loop;
  return false;
end
$f$;

-- Caso 1: el mismo secreto canjeado a la vez desde dos sesiones.
select is(
  (select r from extensions.dblink('qa_1', $s$
     begin;
     select public.portal_vinculacion_canjear(pg_catalog.rpad('qaconcuno', 43, 'Q')) ->> 'estado'
   $s$) as t(r text)),
  'vinculada', 'sesión 1 canjea con la transacción abierta');
select is(extensions.dblink_send_query('qa_2', $s$
  select public.portal_vinculacion_canjear(pg_catalog.rpad('qaconcuno', 43, 'Q')) ->> 'estado' $s$), 1, 'sesión 2: mismo canje enviado');
select ok(pg_temp.espera_bloqueo((select p from qa_pid)), 'sesión 2 espera el lock del consultorio');
select is(extensions.dblink_exec('qa_1', 'commit'), 'COMMIT', 'sesión 1 confirma');
select throws_ok($$ select * from extensions.dblink_get_result('qa_2') as t(r text) $$, '28000', 'acceso_invalido',
  'sesión 2 recibe el error único: el canje es de un solo uso');
select count(*) from extensions.dblink_get_result('qa_2', false) as t(r text);
select is(
  (select n from extensions.dblink('qa_datos', $s$
     select pg_catalog.count(*) from public.paciente_accesos
     where paciente_id = 'c9100000-0000-4000-8000-0000000000cc' and origen = 'dispositivo' $s$) as t(n bigint)),
  5::bigint, 'se creó un solo dispositivo');

-- Caso 2: dos vinculaciones distintas del mismo paciente a la vez, con 5 dispositivos activos: quedan 5.
select is(
  (select r from extensions.dblink('qa_1', $s$
     begin;
     select public.portal_vinculacion_canjear(pg_catalog.rpad('qaconcdos', 43, 'Q')) ->> 'estado'
   $s$) as t(r text)),
  'vinculada', 'sesión 1 canjea la segunda vinculación sin confirmar');
select is(extensions.dblink_send_query('qa_2', $s$
  select public.portal_vinculacion_canjear(pg_catalog.rpad('qaconctres', 43, 'Q')) ->> 'estado' $s$), 1, 'sesión 2 canjea la tercera a la vez');
select ok(pg_temp.espera_bloqueo((select p from qa_pid)), 'sesión 2 espera');
select is(extensions.dblink_exec('qa_1', 'commit'), 'COMMIT', 'sesión 1 confirma');
select results_eq($$ select * from extensions.dblink_get_result('qa_2') as t(r text) $$, $$ values ('vinculada'::text) $$,
  'sesión 2 también vincula');
select count(*) from extensions.dblink_get_result('qa_2', false) as t(r text);
select is(
  (select n from extensions.dblink('qa_datos', $s$
     select pg_catalog.count(*) filter (where revocado is null) || '/' || pg_catalog.count(*) from public.paciente_accesos
     where paciente_id = 'c9100000-0000-4000-8000-0000000000cc' and origen = 'dispositivo' $s$) as t(n text)),
  '5/7', 'nunca más de 5 dispositivos activos: 7 creados, 2 revocados');

-- Caso 3: el mismo código aprobado a la vez por pacientes de dos consultorios: uno solo gana.
create temporary table qa_ctok as
select * from extensions.dblink('qa_datos', $d$
  delete from public.profesionales where id = 'b9100000-0000-4000-8000-0000000000cd';
  insert into public.profesionales (id, nombre, apellido, email, activo, honorario)
    values ('b9100000-0000-4000-8000-0000000000cd', 'QA', 'Vincconcdos', 'vinc.conc2@qa.test', true, 8000);
  insert into public.pacientes (id, profesional_id, apellido, nombre, activo)
    values ('c9100000-0000-4000-8000-0000000000cd', 'b9100000-0000-4000-8000-0000000000cd', 'Concurrente', 'Dos', true);
  insert into public.vinculaciones_pendientes (secreto_hash, codigo_hash, expira)
    values (extensions.digest(pg_catalog.rpad('qaconccuatro', 43, 'Q'), 'sha256'), interno.hash_codigo('QAZZCDEF'),
            pg_catalog.now() + interval '10 minutes');
  select 'cc', interno.crear_acceso('b9100000-0000-4000-8000-0000000000cc', 'c9100000-0000-4000-8000-0000000000cc', 'link'),
         pg_catalog.clock_timestamp()::text
  union all
  select 'cd', interno.crear_acceso('b9100000-0000-4000-8000-0000000000cd', 'c9100000-0000-4000-8000-0000000000cd', 'link'),
         pg_catalog.clock_timestamp()::text
$d$) as t(k text, tok text, desde text);
select is(
  (select r from extensions.dblink('qa_1', pg_catalog.format($s$
     begin;
     select public.portal_aprobar_vinculacion(%L, 'QAZZ-CDEF') ->> 'aprobada'
   $s$, (select tok from qa_ctok where k = 'cc'))) as t(r text)),
  'true', 'sesión 1 aprueba el código con la transacción abierta');
select is(extensions.dblink_send_query('qa_2', pg_catalog.format($s$
  select public.portal_aprobar_vinculacion(%L, 'QAZZ-CDEF') ->> 'aprobada' $s$, (select tok from qa_ctok where k = 'cd'))),
  1, 'sesión 2, de otro consultorio, aprueba el mismo código a la vez');
select ok(pg_temp.espera_bloqueo((select p from qa_pid)), 'sesión 2 espera el lock de la vinculación');
select is(extensions.dblink_exec('qa_1', 'commit'), 'COMMIT', 'sesión 1 confirma');
select results_eq($$ select * from extensions.dblink_get_result('qa_2') as t(r text) $$, $$ values ('false'::text) $$,
  'sesión 2 recibe aprobada false');
select count(*) from extensions.dblink_get_result('qa_2', false) as t(r text);
select is(
  (select n from extensions.dblink('qa_datos', $s$
     select pg_catalog.string_agg(paciente_id::text, ',') from public.vinculaciones_pendientes
     where codigo_hash = interno.hash_codigo('QAZZCDEF') $s$) as t(n text)),
  'c9100000-0000-4000-8000-0000000000cc', 'la vinculación queda para un solo paciente');

select extensions.dblink_exec('qa_datos', $d$
  delete from interno.limites_portal_paciente where paciente_id in ('c9100000-0000-4000-8000-0000000000cc', 'c9100000-0000-4000-8000-0000000000cd');
  delete from interno.limites_portal where token_hash in (
    select token_hash from public.paciente_accesos where profesional_id in ('b9100000-0000-4000-8000-0000000000cc', 'b9100000-0000-4000-8000-0000000000cd'));
  delete from public.profesionales where id in ('b9100000-0000-4000-8000-0000000000cc', 'b9100000-0000-4000-8000-0000000000cd');
  delete from public.vinculaciones_pendientes where secreto_hash in (
    select extensions.digest(pg_catalog.rpad(s, 43, 'Q'), 'sha256') from (values ('qaconcuno'), ('qaconcdos'), ('qaconctres'), ('qaconccuatro')) v(s));
  delete from public.alertas where profesional_id in ('b9100000-0000-4000-8000-0000000000cc', 'b9100000-0000-4000-8000-0000000000cd');
$d$);
select extensions.dblink_exec('qa_datos', pg_catalog.format(
  'delete from public.intentos_vinculacion where ip_hmac is null and creado >= %L::timestamptz',
  (select desde from qa_ctok where k = 'cc')));
select extensions.dblink_disconnect(c) from (values ('qa_1'), ('qa_2'), ('qa_datos')) as v(c);

select * from finish();
rollback;
