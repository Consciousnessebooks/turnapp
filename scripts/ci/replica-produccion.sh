#!/usr/bin/env bash
# Prueba de compatibilidad con producción (ESPECIFICACION §5.4, CLAUDE.md regla 8) sobre el stack local de Supabase:
#   réplica de producción (supabase/fixtures/esquema-produccion.sql) con datos de prueba
#   → todas las migraciones → rollback (supabase/rollback/20261219100800_cambio_plan.sql, después
#   supabase/rollback/20261219100300_operaciones_agenda.sql, después
#   supabase/rollback/20261219100000_motor_agenda.sql y después supabase/rollback/20261218100300_legado.sql)
#   → todas las migraciones.
# En cada etapa controla que los datos viejos sigan intactos y que el esquema nuevo quede completo.
# Al final deja la base como la deja `supabase db reset` (migraciones + seed).
#
# Uso: bash scripts/ci/replica-produccion.sh   (con `npx supabase start` ya corriendo)
# No imprime claves: de `supabase status` solo se lee DB_URL, que no se muestra.
set -euo pipefail
export SUPABASE_TELEMETRY_DISABLED=1

raiz=$(git rev-parse --show-toplevel)
cd "$raiz"

DB_URL=$(npx supabase status -o env 2>/dev/null | sed -n 's/^DB_URL="\{0,1\}\([^"]*\)"\{0,1\}$/\1/p')
if [ -z "$DB_URL" ]; then
  echo "ERROR: no se pudo leer DB_URL del stack local (¿corrió npx supabase start?)"
  exit 1
fi

q() { psql "$DB_URL" -X -q -v ON_ERROR_STOP=1 "$@"; }
# Devuelve un solo valor, sin formato.
v() { q -At -c "$1"; }
etapa() { echo "== $1"; }
esperar() {
  # esperar "<descripción>" "<valor obtenido>" "<valor esperado>"
  if [ "$2" != "$3" ]; then
    echo "FALLA: $1 (obtenido: $2, esperado: $3)"
    exit 1
  fi
  echo "ok: $1"
}

# Datos viejos de prueba: profesional, paciente (usa la secuencia de numero) y la fila de Super Admin.
DATOS_VIEJOS="
select (select count(*) from %s.profesionales where email = 'replica@ejemplo.test')
    || '/' || (select count(*) from %s.pacientes where apellido = 'Réplica' and numero > 0)
    || '/' || (select count(*) from %s.super_admin where email = 'admin@ejemplo.test')"

controlar_esquema_nuevo() {
  esperar "public tiene las 21 tablas nuevas" \
    "$(v "select count(*) from pg_tables where schemaname = 'public'")" "21"
  esperar "legado tiene las 11 tablas viejas" \
    "$(v "select count(*) from pg_tables where schemaname = 'legado'")" "11"
  esperar "la secuencia vieja de pacientes.numero no queda en public" \
    "$(v "select (to_regclass('public.pacientes_numero_seq') is null)::text")" "true"
  esperar "datos viejos intactos en legado" "$(v "$(printf "$DATOS_VIEJOS" legado legado legado)")" "1/1/1"
  esperar "la secuencia vieja sigue andando desde legado" \
    "$(v "select (nextval('legado.pacientes_numero_seq') > 0)::text")" "true"
  esperar "Super Admin copiado a la tabla nueva" \
    "$(v "select count(*) from public.super_admin where user_id = '00000000-0000-4000-a000-000000000001'")" "1"
  esperar "motor de agenda instalado (Fase 2b-1)" \
    "$(v "select (to_regprocedure('public.generar_turnos(uuid, date)') is not null
                 and to_regprocedure('interno.generar_horizonte_todos(timestamptz, uuid[])') is not null)::text")" "true"
  esperar "operaciones de agenda instaladas (Fase 2b-2)" \
    "$(v "select (to_regprocedure('public.alta_paciente(jsonb, jsonb, date, time)') is not null
                 and to_regprocedure('public.crear_bloqueo(text, date, date, time, time, text)') is not null
                 and to_regclass('interno.cuotas_llamadas') is not null
                 and not has_column_privilege('authenticated', 'public.pacientes', 'activo', 'UPDATE'))::text")" "true"
  esperar "cambio de plan, conflictos y borrar bloqueo instalados (Fase 2b-2b)" \
    "$(v "select (to_regprocedure('public.aplicar_cambio_plan(uuid, jsonb, date, uuid)') is not null
                 and to_regprocedure('public.resolver_conflicto(uuid, text, date, time)') is not null
                 and to_regprocedure('public.borrar_bloqueo(uuid)') is not null
                 and to_regprocedure('interno.plan_con_paridad(jsonb, uuid, uuid, date)') is not null)::text")" "true"
  esperar "feriados, resumen del mes y horario de atención instalados (Fase 2b-3)" \
    "$(v "select (to_regprocedure('public.responder_feriado(date, text)') is not null
                 and to_regprocedure('public.resumen_mes(uuid, date)') is not null
                 and to_regprocedure('public.guardar_horario_atencion(jsonb)') is not null
                 and to_regprocedure('interno.feriados_todos(timestamptz, uuid[])') is not null)::text")" "true"
  esperar "portal del paciente, vista previa y ping instalados (Fase 2c-1)" \
    "$(v "select (to_regprocedure('public.portal_ver(text)') is not null
                 and to_regprocedure('public.portal_canjear_link(text)') is not null
                 and to_regprocedure('public.reenviar_acceso(uuid)') is not null
                 and to_regprocedure('public.ping()') is not null
                 and to_regclass('interno.limites_portal') is not null)::text")" "true"
  esperar "admin_* y suscripciones del portal instaladas (Fase 2c-2)" \
    "$(v "select (to_regprocedure('public.admin_dashboard()') is not null
                 and to_regprocedure('public.admin_suspender_profesional(uuid)') is not null
                 and to_regprocedure('public.portal_guardar_suscripcion(text, text, text, text, text)') is not null
                 and to_regclass('interno.hosts_push') is not null)::text")" "true"
  esperar "vinculación inversa y token ics instalados (Fase 2c-3)" \
    "$(v "select (to_regprocedure('public.portal_vinculacion_iniciar(text)') is not null
                 and to_regprocedure('public.portal_aprobar_vinculacion(text, text, inet)') is not null
                 and to_regprocedure('public.portal_ics(text)') is not null
                 and to_regclass('interno.vinculacion_config') is not null)::text")" "true"
  esperar "jobs del horizonte, de limpieza, de feriados y de accesos programados una sola vez" \
    "$(v "select count(*) from cron.job where jobname in ('generar-horizonte-agenda', 'limpiar-historial-cron',
                                                        'feriados-diario', 'limpiar-accesos-portal')")" "4"
}

# Rollback completo, del más nuevo al más viejo: 2c-3, 2c-2, 2c-1, 2b-3, 2b-2b, 2b-2 y 2b-1 (sacan funciones del esquema interno), después la 2a.
rollback_completo() {
  q -f supabase/rollback/20261222100000_vinculacion_ics.sql
  q -f supabase/rollback/20261221100000_admin_suscripciones.sql
  q -f supabase/rollback/20261220100000_portal.sql
  q -f supabase/rollback/20261219101100_feriados_resumen_horario.sql
  q -f supabase/rollback/20261219100800_cambio_plan.sql
  q -f supabase/rollback/20261219100300_operaciones_agenda.sql
  q -f supabase/rollback/20261219100000_motor_agenda.sql
  q -f supabase/rollback/20261218100300_legado.sql
}

etapa "1. Base limpia con migraciones y seed"
npx supabase db reset > /dev/null

etapa "2. Volver al estado de producción antes de la Fase 2a"
rollback_completo
q <<'SQL'
drop extension if exists btree_gist;
drop extension if exists pg_cron;
-- Producción no tiene privilegios por defecto propios: EXECUTE de funciones para PUBLIC, como de fábrica.
alter default privileges for role postgres grant execute on functions to public;
delete from supabase_migrations.schema_migrations where version like '20261218%' or version like '20261219%' or version like '20261220%' or version like '20261221%' or version like '20261222%';
SQL
esperar "public vacío antes del fixture" "$(v "select count(*) from pg_tables where schemaname = 'public'")" "0"
esperar "sin migraciones de la Fase 2a ni de la 2b en el historial" \
  "$(v "select count(*) from supabase_migrations.schema_migrations where version like '20261218%' or version like '20261219%' or version like '20261220%' or version like '20261221%' or version like '20261222%'")" "0"

etapa "3. Réplica de producción con datos de prueba"
q -f supabase/fixtures/esquema-produccion.sql
q <<'SQL'
insert into public.super_admin (user_id, nombre, email)
  values ('00000000-0000-4000-a000-000000000001', 'Admin de prueba', 'admin@ejemplo.test');
insert into public.profesionales (id, nombre, apellido, email)
  values ('0000000f-0000-4000-a000-000000000001', 'Prueba', 'Réplica', 'replica@ejemplo.test');
insert into public.pacientes (profesional_id, nombre, apellido, frecuencia, dia_semana, hora_turno)
  values ('0000000f-0000-4000-a000-000000000001', 'Prueba', 'Réplica', 'semanal', 2, '10:00');
SQL
esperar "datos viejos cargados en public" "$(v "$(printf "$DATOS_VIEJOS" public public public)")" "1/1/1"

etapa "4. Migraciones sobre la réplica"
npx supabase migration up
controlar_esquema_nuevo

etapa "5. Rollback"
rollback_completo
esperar "jobs de la 2b-1 desprogramados" \
  "$(v "select count(*) from cron.job where jobname in ('generar-horizonte-agenda', 'limpiar-historial-cron', 'feriados-diario',
                                                      'limpiar-accesos-portal')")" "0"
esperar "public vuelve a tener las 11 tablas viejas" \
  "$(v "select count(*) from pg_tables where schemaname = 'public'")" "11"
esperar "el esquema legado ya no existe" "$(v "select count(*) from pg_namespace where nspname = 'legado'")" "0"
esperar "datos viejos intactos en public" "$(v "$(printf "$DATOS_VIEJOS" public public public)")" "1/1/1"
esperar "la secuencia vieja vuelve a public" "$(v "select (to_regclass('public.pacientes_numero_seq') is not null)::text")" "true"
esperar "funciones viejas de vuelta en public" \
  "$(v "select count(*) from pg_proc p join pg_namespace n on n.oid = p.pronamespace where n.nspname = 'public'")" "5"

etapa "6. Migraciones otra vez después del rollback"
npx supabase migration up
controlar_esquema_nuevo

etapa "7. Lint del esquema nuevo sobre la réplica (legado queda fuera: congelado, sin acceso, se borra en la contracción)"
npx supabase db lint --schema public,interno --level warning --fail-on warning

etapa "8. Base limpia otra vez"
npx supabase db reset > /dev/null

echo "REPLICA OK: réplica → migraciones → rollback → migraciones"
