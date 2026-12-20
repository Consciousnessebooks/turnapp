-- Permisos de la 2b-3: responder_feriado, resumen_mes, guardar_horario_atencion y sugerir_huecos (ESPECIFICACION §3.8,
-- §3.11, §3.12, §6.3, §6.8). anon no ejecuta ninguna; A no ve ni toca lo de B (42501); un suspendido tampoco; las
-- lecturas cuentan en 'lectura' y los cambios en 'agenda'. Datos propios (no usa seed.sql) con un feriado ficticio
-- un miércoles a 30-36 días; las RPC usan now(), así que las fechas son relativas a hoy.
begin;
create extension if not exists pgtap with schema extensions;

select plan(22);

insert into auth.users (id, email, aud, role) values
  ('ad000000-0000-4000-8000-00000000000a', 'fer.a@qa.test', 'authenticated', 'authenticated'),
  ('ad000000-0000-4000-8000-00000000000b', 'fer.b@qa.test', 'authenticated', 'authenticated'),
  ('ad000000-0000-4000-8000-00000000000c', 'fer.s@qa.test', 'authenticated', 'authenticated');
insert into public.profesionales (id, user_id, nombre, apellido, email, activo, honorario, duracion_min) values
  ('bd000000-0000-4000-8000-00000000000a', 'ad000000-0000-4000-8000-00000000000a', 'Fer', 'A', 'fer.a@qa.test', true, 9000, 50),
  ('bd000000-0000-4000-8000-00000000000b', 'ad000000-0000-4000-8000-00000000000b', 'Fer', 'B', 'fer.b@qa.test', true, 9000, 50),
  ('bd000000-0000-4000-8000-00000000000c', 'ad000000-0000-4000-8000-00000000000c', 'Fer', 'S', 'fer.s@qa.test', false, 9000, 50);

-- Feriado ficticio dentro de 30 días (los reales se cargan en otra migración; acá se borran para no depender de ellos).
delete from public.feriados;
-- Un miércoles entre 30 y 36 días desde hoy (día de la semana fijo, como en 006).
create temporary table qa_f as
select d + ((3 - extract(isodow from d)::integer + 7) % 7) as feriado
from (select (pg_catalog.now() at time zone 'America/Argentina/Buenos_Aires')::date + 30 as d) x;
grant select on qa_f to authenticated, anon;
insert into public.feriados (fecha, nombre, tipo) select feriado, 'Feriado de prueba', 'inamovible' from qa_f;
insert into public.pacientes (id, profesional_id, apellido, nombre) values
  ('cd000000-0000-4000-8000-00000000000a', 'bd000000-0000-4000-8000-00000000000a', 'Alfa', 'Uno'),
  ('cd000000-0000-4000-8000-00000000000b', 'bd000000-0000-4000-8000-00000000000b', 'Beta', 'Uno');
insert into public.horarios_atencion (profesional_id, dia_semana, desde, hasta)
values ('bd000000-0000-4000-8000-00000000000b', 1, '09:00', '13:00');

-- ---------- anon ----------
set local role anon;
select throws_ok($$ select public.responder_feriado((select feriado from qa_f), 'atiendo') $$, '42501', null, 'anon no responde feriados');
select throws_ok($$ select public.resumen_mes('cd000000-0000-4000-8000-00000000000b', '2027-01-01') $$, '42501', null, 'anon no pide resúmenes');
select throws_ok($$ select public.guardar_horario_atencion('[]') $$, '42501', null, 'anon no guarda horarios');
select throws_ok($$ select public.sugerir_huecos('2027-01-04', '10:00') $$, '42501', null, 'anon no pide huecos');
reset role;

-- ---------- A ----------
set local role authenticated;
set local request.jwt.claims to '{"sub":"ad000000-0000-4000-8000-00000000000a","role":"authenticated","aal":"aal1"}';
select throws_ok($$ select public.resumen_mes('cd000000-0000-4000-8000-00000000000b', '2027-01-01') $$, '42501', 'sin_permiso', 'A no ve el resumen de un paciente de B');
select is((public.resumen_mes('cd000000-0000-4000-8000-00000000000a', '2027-01-01') ->> 'cantidad'), '0', 'A ve el resumen de su paciente');
select is((public.responder_feriado((select feriado from qa_f), 'atiendo') ->> 'respuesta'), 'atiendo', 'A responde "Atiendo" a un feriado');
select throws_ok($$ select public.responder_feriado((select feriado from qa_f) + 1, 'atiendo') $$, '22023', 'no_es_feriado', 'un día común no se responde');
select throws_ok($$ select public.responder_feriado((select feriado from qa_f), 'tal vez') $$, '22023', 'respuesta_invalida', 'una respuesta desconocida se rechaza');
select throws_ok($$ update public.respuestas_feriado set respuesta = 'no_atiendo' $$, '42501', null, 'las respuestas solo cambian por la función');
select is(public.guardar_horario_atencion('[{"dia_semana":1,"desde":"09:00","hasta":"13:00"},{"dia_semana":1,"desde":"15:00","hasta":"19:00"}]'), 2, 'A guarda dos rangos el lunes');
select throws_ok($$ select public.guardar_horario_atencion('[{"dia_semana":1,"desde":"09:00","hasta":"13:00"},{"dia_semana":1,"desde":"12:00","hasta":"14:00"}]') $$, '22023', 'horario_invalido', 'rangos superpuestos se rechazan');
select is(public.guardar_horario_atencion('[{"dia_semana":5,"desde":"18:00","hasta":"24:00"}]'), 1, '"24:00" vale como hasta la medianoche');
select throws_ok($$ select public.guardar_horario_atencion('[{"dia_semana":8,"desde":"09:00","hasta":"13:00"}]') $$, '22023', 'horario_invalido', 'un día fuera de 1 a 7 se rechaza');
select is((public.sugerir_huecos('2030-01-07', '14:00') ->> 'fuera_de_horario'), 'true', 'un lunes a las 14:00 está fuera del horario de A (solo aviso)');
select throws_ok($$ select public.sugerir_huecos('2030-01-07', '14:00', 5) $$, '22023', 'datos_invalidos', 'una duración fuera de 10 a 240 se rechaza');
reset role;
select is(
  (select pg_catalog.count(*) from public.respuestas_feriado where profesional_id = 'bd000000-0000-4000-8000-00000000000b')
    || ' ' || (select pg_catalog.count(*) from public.horarios_atencion where profesional_id = 'bd000000-0000-4000-8000-00000000000b'),
  '0 1', 'nada de lo de A tocó a B'
);
select is(
  (select pg_catalog.string_agg(grupo || ':' || llamadas, ' ' order by grupo) from interno.cuotas_llamadas
   where profesional_id = 'bd000000-0000-4000-8000-00000000000a'),
  'agenda:3 lectura:2', 'responder y guardar cuentan en agenda; resumen y huecos en lectura (un rechazo revierte su conteo con la transacción)'
);

-- ---------- S (suspendido) ----------
set local role authenticated;
set local request.jwt.claims to '{"sub":"ad000000-0000-4000-8000-00000000000c","role":"authenticated","aal":"aal1"}';
select throws_ok($$ select public.responder_feriado((select feriado from qa_f), 'no_atiendo') $$, '42501', 'sin_permiso', 'un suspendido no responde feriados');
select throws_ok($$ select public.resumen_mes('cd000000-0000-4000-8000-00000000000a', '2027-01-01') $$, '42501', 'sin_permiso', 'un suspendido no pide resúmenes');
select throws_ok($$ select public.guardar_horario_atencion('[]') $$, '42501', 'sin_permiso', 'un suspendido no guarda horarios');
select throws_ok($$ select public.sugerir_huecos('2030-01-07', '14:00') $$, '42501', 'sin_permiso', 'un suspendido no pide huecos');
reset role;

select * from finish();
rollback;
