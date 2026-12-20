-- Permisos de las operaciones de agenda (Fase 2b-2; ESPECIFICACION §3.5, §3.9, §6.3, §6.8; N-21).
-- anon no ejecuta ninguna RPC; A no opera sobre pacientes ni turnos de B (42501); un profesional suspendido (en las 11
-- RPC) o un usuario sin consultorio tampoco; un bloqueo de A no toca la agenda de B; el límite de llamadas deja pasar la
-- última llamada de la hora y corta la siguiente con limite_llamadas; el trigger de zona horaria corre también en UPDATE.
-- Datos propios del test (no usa seed.sql). Las RPC usan now(): las fechas se arman relativas a hoy.
begin;
create extension if not exists pgtap with schema extensions;
-- Sin feriados (Fase 2b-3): las fechas son relativas a hoy y un feriado cargado no puede cambiar los conteos. Se borran
-- dentro de la transacción del test, que no se confirma.
delete from public.feriados;

select plan(55);

insert into auth.users (id, email, aud, role) values
  ('a8000000-0000-4000-8000-00000000000a', 'op.a@qa.test', 'authenticated', 'authenticated'),
  ('a8000000-0000-4000-8000-00000000000b', 'op.b@qa.test', 'authenticated', 'authenticated'),
  ('a8000000-0000-4000-8000-00000000000c', 'op.s@qa.test', 'authenticated', 'authenticated'),
  ('a8000000-0000-4000-8000-00000000000e', 'op.nadie@qa.test', 'authenticated', 'authenticated');
insert into public.profesionales (id, user_id, nombre, apellido, email, activo, honorario, duracion_min) values
  ('b8000000-0000-4000-8000-00000000000a', 'a8000000-0000-4000-8000-00000000000a', 'Op', 'A', 'op.a@qa.test', true, 9000, 50),
  ('b8000000-0000-4000-8000-00000000000b', 'a8000000-0000-4000-8000-00000000000b', 'Op', 'B', 'op.b@qa.test', true, 9000, 50),
  ('b8000000-0000-4000-8000-00000000000c', 'a8000000-0000-4000-8000-00000000000c', 'Op', 'S', 'op.s@qa.test', false, 9000, 50);
insert into public.pacientes (id, profesional_id, apellido, nombre) values
  ('c8000000-0000-4000-8000-0000000000a1', 'b8000000-0000-4000-8000-00000000000a', 'Alfa', 'Uno'),
  ('c8000000-0000-4000-8000-0000000000b1', 'b8000000-0000-4000-8000-00000000000b', 'Beta', 'Uno'),
  ('c8000000-0000-4000-8000-0000000000c1', 'b8000000-0000-4000-8000-00000000000c', 'Susp', 'Uno');

-- Fechas relativas a hoy en Buenos Aires: dentro de 10 días (futuro) y hace 10 días (pasado).
create temporary table qa_fechas as
select (pg_catalog.now() at time zone 'America/Argentina/Buenos_Aires')::date + 10 as futura,
       (pg_catalog.now() at time zone 'America/Argentina/Buenos_Aires')::date - 10 as pasada,
       interno.horizonte_agenda('America/Argentina/Buenos_Aires', pg_catalog.now()) as horizonte;
grant select on qa_fechas to authenticated, anon;
create temporary table qa_alta (r jsonb);
grant select, insert on qa_alta to authenticated;

-- Turnos de B, uno futuro y uno pasado, a las 10:00 (B y A van a tener algo a la misma hora).
insert into public.turnos (id, profesional_id, paciente_id, origen, inicio, fin, honorario)
select ('e8000000-0000-4000-8000-0000000000' || v.sufijo)::uuid, 'b8000000-0000-4000-8000-00000000000b',
       'c8000000-0000-4000-8000-0000000000b1', 'extra',
       (v.fecha + time '10:00') at time zone 'America/Argentina/Buenos_Aires',
       (v.fecha + time '10:50') at time zone 'America/Argentina/Buenos_Aires', 9000
from qa_fechas f cross join lateral (values ('b1', f.futura), ('b2', f.pasada)) as v (sufijo, fecha);
-- Turnos propios del suspendido (uno futuro y uno pasado): sus rechazos son por estar suspendido, no por ser ajenos.
insert into public.turnos (id, profesional_id, paciente_id, origen, inicio, fin, honorario)
select ('e8000000-0000-4000-8000-0000000000' || v.sufijo)::uuid, 'b8000000-0000-4000-8000-00000000000c',
       'c8000000-0000-4000-8000-0000000000c1', 'extra',
       (v.fecha + time '10:00') at time zone 'America/Argentina/Buenos_Aires',
       (v.fecha + time '10:50') at time zone 'America/Argentina/Buenos_Aires', 9000
from qa_fechas f cross join lateral (values ('c1', f.futura), ('c2', f.pasada)) as v (sufijo, fecha);

-- ---------- anon: ninguna RPC ----------
set local role anon;
select throws_ok($$ select public.alta_paciente('{"apellido":"X","nombre":"Y"}') $$, '42501', null, 'anon no da de alta');
select throws_ok($$ select public.dar_de_baja_paciente('c8000000-0000-4000-8000-0000000000b1') $$, '42501', null, 'anon no da de baja');
select throws_ok($$ select public.reactivar_paciente('c8000000-0000-4000-8000-0000000000b1') $$, '42501', null, 'anon no reactiva');
select throws_ok($$ select public.agregar_extra('c8000000-0000-4000-8000-0000000000b1', '2030-01-01', '10:00') $$, '42501', null, 'anon no agrega extras');
select throws_ok($$ select public.mover_turno('e8000000-0000-4000-8000-0000000000b1', '2030-01-01', '10:00') $$, '42501', null, 'anon no mueve');
select throws_ok($$ select public.cancelar_turno('e8000000-0000-4000-8000-0000000000b1') $$, '42501', null, 'anon no cancela');
select throws_ok($$ select public.marcar_asistencia('e8000000-0000-4000-8000-0000000000b2', 'realizado') $$, '42501', null, 'anon no marca asistencia');
select throws_ok($$ select public.cambiar_honorario('c8000000-0000-4000-8000-0000000000b1', 1, '2030-01-01') $$, '42501', null, 'anon no cambia honorarios');
select throws_ok($$ select * from public.vista_previa_bloqueo('dia', '2030-01-01') $$, '42501', null, 'anon no ve vistas previas');
select throws_ok($$ select public.crear_bloqueo('dia', '2030-01-01') $$, '42501', null, 'anon no bloquea');
select throws_ok($$ select * from public.generar_turnos('b8000000-0000-4000-8000-00000000000b') $$, '42501', null, 'anon no genera');
reset role;

-- ---------- A sobre datos de B: 42501 sin distinguir "no existe" de "es de otro" ----------
set local role authenticated;
set local request.jwt.claims to '{"sub":"a8000000-0000-4000-8000-00000000000a","role":"authenticated","aal":"aal1"}';
select throws_ok($$ select public.dar_de_baja_paciente('c8000000-0000-4000-8000-0000000000b1') $$, '42501', 'sin_permiso', 'A no da de baja a un paciente de B');
select throws_ok($$ select public.agregar_extra('c8000000-0000-4000-8000-0000000000b1', (select futura from qa_fechas), '12:00') $$,
  '42501', 'sin_permiso', 'A no agrega extras a un paciente de B');
select throws_ok($$ select public.mover_turno('e8000000-0000-4000-8000-0000000000b1', (select futura from qa_fechas), '12:00') $$,
  '42501', 'sin_permiso', 'A no mueve turnos de B');
select throws_ok($$ select public.cancelar_turno('e8000000-0000-4000-8000-0000000000b1') $$, '42501', 'sin_permiso', 'A no cancela turnos de B');
select throws_ok($$ select public.marcar_asistencia('e8000000-0000-4000-8000-0000000000b2', 'ausente') $$, '42501', 'sin_permiso', 'A no marca asistencia en turnos de B');
select throws_ok($$ select public.cambiar_honorario('c8000000-0000-4000-8000-0000000000b1', 1, (select futura from qa_fechas)) $$,
  '42501', 'sin_permiso', 'A no cambia el honorario de un paciente de B');
select throws_ok($$ select public.cancelar_turno('e8000000-0000-4000-8000-0000000000ff') $$, '42501', 'sin_permiso', 'un turno inexistente da el mismo 42501');
select throws_ok($$ select * from public.generar_turnos('b8000000-0000-4000-8000-00000000000b') $$, '42501', 'sin_permiso', 'A no genera la agenda de B');

-- A opera sobre lo suyo: alta con una serie semanal a las 10:00 y primera sesión dentro de 10 días. Sin feriados ni
-- bloqueos todavía: un turno por semana desde la primera sesión hasta el horizonte, ambos incluidos.
insert into qa_alta
select public.alta_paciente(
  '{"apellido":"Gamma","nombre":"Uno","honorario":8000}',
  pg_catalog.jsonb_build_array(pg_catalog.jsonb_build_object(
    'tipo', 'cada_n_semanas', 'intervalo_semanas', 1, 'hora_local', '10:00',
    'dia_semana', extract(isodow from (select futura from qa_fechas))::integer)),
  (select futura from qa_fechas));
select is(
  (select r - 'paciente_id' - 'primera_turno_id' - 'token' from qa_alta),
  pg_catalog.jsonb_build_object(
    'turnos', (select (horizonte - futura) / 7 + 1 from qa_fechas), 'conflictos', 0, 'primera_como_extra', false),
  'A da de alta un paciente con una serie: un turno por semana hasta el horizonte, sin conflictos'
);
select is(
  (select pg_catalog.count(*) || ' ' || pg_catalog.min(t.fecha_ocurrencia) || ' ' || pg_catalog.max(t.fecha_ocurrencia)
     || ' ' || pg_catalog.count(*) filter (where t.estado = 'confirmado' and t.origen = 'serie' and t.honorario = 8000)
   from public.turnos t where t.paciente_id = (select (r ->> 'paciente_id')::uuid from qa_alta)),
  (select ((horizonte - futura) / 7 + 1) || ' ' || futura || ' ' || (futura + ((horizonte - futura) / 7) * 7)
     || ' ' || ((horizonte - futura) / 7 + 1) from qa_fechas),
  'los turnos del alta existen de verdad: misma cantidad, de la primera sesión a la última semana del horizonte'
);
-- Un bloqueo del día de A no toca el turno de B a la misma hora.
select is(
  (select pg_catalog.jsonb_array_length(public.crear_bloqueo('dia', (select futura from qa_fechas)) -> 'afectados')),
  1, 'A bloquea su día: un paciente afectado (el suyo)'
);
select is(
  (select count(*) from public.turnos where profesional_id = 'b8000000-0000-4000-8000-00000000000b'),
  0::bigint, 'A no ve ningún turno de B (RLS)'
);
reset role;
select is(
  (select estado from public.turnos where id = 'e8000000-0000-4000-8000-0000000000b1'),
  'confirmado', 'el turno de B a la misma hora sigue confirmado: el bloqueo de A no cruza consultorios'
);
select is(
  (select count(*) from public.turnos_eventos where profesional_id = 'b8000000-0000-4000-8000-00000000000b')
    + (select count(*) from public.notificaciones where profesional_id = 'b8000000-0000-4000-8000-00000000000b')
    + (select count(*) from public.alertas where profesional_id = 'b8000000-0000-4000-8000-00000000000b'),
  0::bigint, 'B no tiene eventos, avisos ni alertas por los intentos de A'
);
select is(
  (select pg_catalog.array_agg(distinct actor) from public.turnos_eventos
   where profesional_id = 'b8000000-0000-4000-8000-00000000000a'),
  array['profesional'], 'los eventos de las operaciones de A tienen actor profesional'
);
select is(
  (select llamadas from interno.cuotas_llamadas
   where profesional_id = 'b8000000-0000-4000-8000-00000000000a' and grupo = 'agenda'),
  2, 'el alta y el bloqueo de A cuentan dos llamadas en agenda; los rechazos no suman'
);


-- ---------- Límite de llamadas: el borde exacto de cada grupo (la última permitida pasa, la siguiente no) ----------
update interno.cuotas_llamadas set llamadas = 599
where profesional_id = 'b8000000-0000-4000-8000-00000000000a' and grupo = 'agenda';
insert into interno.cuotas_llamadas (profesional_id, grupo, ventana, llamadas)
values ('b8000000-0000-4000-8000-00000000000a', 'generar', pg_catalog.now(), 29);
insert into interno.cuotas_llamadas (profesional_id, grupo, ventana, llamadas)
values ('b8000000-0000-4000-8000-00000000000a', 'lectura', pg_catalog.now(), 1199);
set local role authenticated;
set local request.jwt.claims to '{"sub":"a8000000-0000-4000-8000-00000000000a","role":"authenticated","aal":"aal1"}';
select lives_ok(
  $$ select public.agregar_extra('c8000000-0000-4000-8000-0000000000a1', (select futura from qa_fechas) + 1, '13:00') $$,
  'la llamada 600 de la hora en agenda pasa'
);
select lives_ok(
  $$ select * from public.generar_turnos('b8000000-0000-4000-8000-00000000000a') $$,
  'generar_turnos: la llamada 30 de la hora pasa'
);
select lives_ok(
  $$ select * from public.vista_previa_bloqueo('dia', (select futura from qa_fechas) + 2) $$,
  'vista previa: la lectura 1200 de la hora pasa'
);
select throws_ok(
  $$ select public.agregar_extra('c8000000-0000-4000-8000-0000000000a1', (select futura from qa_fechas) + 1, '12:00') $$,
  'P0001', 'limite_llamadas', 'la llamada 601 de la hora se rechaza'
);
select throws_ok(
  $$ select * from public.generar_turnos('b8000000-0000-4000-8000-00000000000a') $$,
  'P0001', 'limite_llamadas', 'generar_turnos: la llamada 31 de la hora se rechaza'
);
select throws_ok(
  $$ select * from public.vista_previa_bloqueo('dia', (select futura from qa_fechas)) $$,
  'P0001', 'limite_llamadas', 'vista previa: la lectura 1201 de la hora se rechaza (grupo propio)'
);
reset role;
select is(
  (select pg_catalog.string_agg(grupo || '=' || llamadas, ' ' order by grupo) from interno.cuotas_llamadas
   where profesional_id = 'b8000000-0000-4000-8000-00000000000a'),
  'agenda=600 generar=30 lectura=1200', 'cada grupo lleva su cuenta y los rechazos no la mueven'
);
update interno.cuotas_llamadas set ventana = pg_catalog.now() - interval '61 minutes'
where profesional_id = 'b8000000-0000-4000-8000-00000000000a';
set local role authenticated;
set local request.jwt.claims to '{"sub":"a8000000-0000-4000-8000-00000000000a","role":"authenticated","aal":"aal1"}';
select lives_ok(
  $$ select public.agregar_extra('c8000000-0000-4000-8000-0000000000a1', (select futura from qa_fechas) + 1, '12:00') $$,
  'pasada la hora, la ventana se reinicia'
);
select throws_ok($$ select llamadas from interno.cuotas_llamadas $$, '42501', null, 'A no lee la tabla de cuotas');
reset role;

-- ---------- Profesional suspendido y usuario sin consultorio ----------
set local role authenticated;
set local request.jwt.claims to '{"sub":"a8000000-0000-4000-8000-00000000000c","role":"authenticated","aal":"aal1"}';
-- Las 11 RPC públicas de operaciones, siempre sobre sus propios pacientes y turnos.
select throws_ok($$ select public.alta_paciente('{"apellido":"X","nombre":"Y"}') $$, '42501', 'sin_permiso', 'un suspendido no da de alta');
select throws_ok($$ select public.dar_de_baja_paciente('c8000000-0000-4000-8000-0000000000c1') $$, '42501', 'sin_permiso', 'un suspendido no da de baja a los suyos');
select throws_ok($$ select public.reactivar_paciente('c8000000-0000-4000-8000-0000000000c1') $$, '42501', 'sin_permiso', 'un suspendido no reactiva a los suyos');
select throws_ok($$ select public.agregar_extra('c8000000-0000-4000-8000-0000000000c1', (select futura from qa_fechas) + 1, '12:00') $$,
  '42501', 'sin_permiso', 'un suspendido no agrega extras a los suyos');
select throws_ok($$ select public.mover_turno('e8000000-0000-4000-8000-0000000000c1', (select futura from qa_fechas) + 1, '12:00') $$,
  '42501', 'sin_permiso', 'un suspendido no mueve sus turnos');
select throws_ok($$ select public.cancelar_turno('e8000000-0000-4000-8000-0000000000c1') $$, '42501', 'sin_permiso', 'un suspendido no cancela sus turnos');
select throws_ok($$ select public.marcar_asistencia('e8000000-0000-4000-8000-0000000000c2', 'realizado') $$,
  '42501', 'sin_permiso', 'un suspendido no marca asistencia en sus turnos');
select throws_ok($$ select public.cambiar_honorario('c8000000-0000-4000-8000-0000000000c1', 1, (select futura from qa_fechas)) $$,
  '42501', 'sin_permiso', 'un suspendido no cambia honorarios de los suyos');
select throws_ok($$ select * from public.vista_previa_bloqueo('dia', (select futura from qa_fechas)) $$, '42501', 'sin_permiso', 'un suspendido no ve vistas previas');
select throws_ok($$ select public.crear_bloqueo('dia', (select futura from qa_fechas)) $$, '42501', 'sin_permiso', 'un suspendido no bloquea');
select throws_ok($$ select * from public.generar_turnos('b8000000-0000-4000-8000-00000000000c') $$, '42501', 'sin_permiso', 'un suspendido no genera su agenda');
reset role;
select is(
  (select pg_catalog.string_agg(estado, ',' order by id) from public.turnos
   where profesional_id = 'b8000000-0000-4000-8000-00000000000c')
    || ' ' || (select activo from public.pacientes where id = 'c8000000-0000-4000-8000-0000000000c1')
    || ' ' || (select count(*) from public.pacientes where profesional_id = 'b8000000-0000-4000-8000-00000000000c')
    || ' ' || ((select count(*) from public.turnos_eventos where profesional_id = 'b8000000-0000-4000-8000-00000000000c')
       + (select count(*) from public.bloqueos where profesional_id = 'b8000000-0000-4000-8000-00000000000c')
       + (select count(*) from public.notificaciones where profesional_id = 'b8000000-0000-4000-8000-00000000000c')
       + (select count(*) from interno.cuotas_llamadas where profesional_id = 'b8000000-0000-4000-8000-00000000000c')),
  'confirmado,confirmado true 1 0', 'los intentos del suspendido no dejan turnos, pacientes, eventos, bloqueos, avisos ni cuotas'
);
set local role authenticated;
set local request.jwt.claims to '{"sub":"a8000000-0000-4000-8000-00000000000e","role":"authenticated","aal":"aal1"}';
select throws_ok($$ select public.alta_paciente('{"apellido":"X","nombre":"Y"}') $$, '42501', 'sin_permiso', 'un usuario sin consultorio no da de alta');
select throws_ok($$ select public.cancelar_turno('e8000000-0000-4000-8000-0000000000b1') $$, '42501', 'sin_permiso', 'un usuario sin consultorio no cancela');
reset role;

-- ---------- Zona horaria: el trigger también corre en UPDATE ----------
select throws_ok(
  $$ update public.profesionales set zona_horaria = 'Zona/Inexistente' where id = 'b8000000-0000-4000-8000-00000000000a' $$,
  '22023', 'zona_horaria_invalida', 'cambiar la zona horaria a una inexistente se rechaza'
);
select throws_ok(
  $$ update public.profesionales set zona_horaria = 'america/argentina/buenos_aires' where id = 'b8000000-0000-4000-8000-00000000000a' $$,
  '22023', 'zona_horaria_invalida', 'el nombre de la zona se compara exacto (sin distinguir mayúsculas no alcanza)'
);
select lives_ok(
  $$ update public.profesionales set zona_horaria = 'America/Santiago' where id = 'b8000000-0000-4000-8000-00000000000b' $$,
  'cambiar a una zona válida se acepta'
);
select is(
  (select pg_catalog.string_agg(zona_horaria, ',' order by id) from public.profesionales
   where id in ('b8000000-0000-4000-8000-00000000000a', 'b8000000-0000-4000-8000-00000000000b')),
  'America/Argentina/Buenos_Aires,America/Santiago', 'el rechazo no deja la zona cambiada'
);

-- El núcleo también rechaza un consultorio inactivo aunque lo llame el dueño (job o tests).
select throws_ok(
  $$ select interno.cancelar_turno('b8000000-0000-4000-8000-00000000000c', 'e8000000-0000-4000-8000-0000000000b1', pg_catalog.now()) $$,
  '42501', 'sin_permiso', 'el núcleo rechaza un consultorio suspendido'
);

select * from finish();
rollback;
