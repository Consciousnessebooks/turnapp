-- Test de catálogo de seguridad (ESPECIFICACION §6.3, §8; CLAUDE.md "Prohibido" y convenciones SQL).
-- Corre primero: si falla, ninguna otra prueba de la base vale. No depende de seed.sql ni crea datos.
-- Esquemas propios: public (expuesto por la Data API), interno (auxiliares) y legado (expandir de N-11).
begin;
create extension if not exists pgtap with schema extensions;

select plan(36);

-- 1. RLS habilitada en toda tabla de public, interno y legado.
select is_empty(
  $$ select n.nspname || '.' || c.relname
     from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid = c.relnamespace
     where n.nspname in ('public', 'interno', 'legado') and c.relkind in ('r', 'p') and not c.relrowsecurity $$,
  'toda tabla de public, interno y legado tiene RLS habilitada'
);

-- 2. Ninguna política permisiva sin condición (using/with check true) ni que autorice con user_metadata.
select is_empty(
  $$ select schemaname || '.' || tablename || ':' || policyname
     from pg_catalog.pg_policies
     where schemaname in ('public', 'interno', 'legado')
       and (pg_catalog.btrim(coalesce(qual, '')) in ('true', '(true)')
            or pg_catalog.btrim(coalesce(with_check, '')) in ('true', '(true)')) $$,
  'ninguna política usa using (true) ni with check (true)'
);
select is_empty(
  $$ select schemaname || '.' || tablename || ':' || policyname
     from pg_catalog.pg_policies
     where schemaname in ('public', 'interno')
       and (coalesce(qual, '') ~* 'user_metadata|raw_user_meta' or coalesce(with_check, '') ~* 'user_metadata|raw_user_meta') $$,
  'ninguna política autoriza con user_metadata'
);
select is_empty(
  $$ select n.nspname || '.' || p.proname
     from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname in ('public', 'interno') and p.prosrc ~* 'user_metadata|raw_user_meta' $$,
  'ninguna función de public o interno lee user_metadata'
);
select is_empty(
  $$ select schemaname || '.' || tablename || ':' || policyname
     from pg_catalog.pg_policies
     where schemaname in ('public', 'interno') and roles && array['anon', 'public']::name[] $$,
  'ninguna política alcanza a anon ni a PUBLIC'
);

-- 3. Vistas con security_invoker; sin vistas materializadas en esquemas propios.
select is_empty(
  $$ select n.nspname || '.' || c.relname
     from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid = c.relnamespace
     where n.nspname in ('public', 'interno') and c.relkind = 'v'
       and not coalesce(c.reloptions @> array['security_invoker=true'], false)
       and not coalesce(c.reloptions @> array['security_invoker=on'], false) $$,
  'toda vista de public e interno tiene security_invoker'
);
select is_empty(
  $$ select n.nspname || '.' || c.relname
     from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid = c.relnamespace
     where n.nspname in ('public', 'interno') and c.relkind = 'm' $$,
  'no hay vistas materializadas en public ni interno (no admiten RLS)'
);

-- 4. Toda función security definer propia con search_path vacío.
select is_empty(
  $$ select n.nspname || '.' || p.proname
     from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname in ('public', 'interno') and p.prosecdef
       and not coalesce('search_path=""' = any(p.proconfig), false) $$,
  'toda función security definer de public e interno fija search_path = '''''
);
select is_empty(
  $$ select n.nspname || '.' || p.proname
     from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname in ('public', 'interno')
       and not exists (select 1 from pg_catalog.pg_depend d where d.objid = p.oid and d.deptype = 'e')
       and p.prokind <> 'p'
       and not coalesce(exists (select 1 from unnest(p.proconfig) s where s like 'search_path=%'), false) $$,
  'toda función propia (definer o invoker) fija search_path'
);
-- Procedimientos: un SET impide el commit, así que son una lista cerrada, invoker, y fijan el search_path vacío con
-- set_config local en cada transacción (interno.generar_horizonte_todos, Fase 2b-1).
select set_eq(
  $$ select n.nspname || '.' || p.proname
     from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname in ('public', 'interno', 'legado') and p.prokind = 'p' $$,
  array['interno.feriados_todos', 'interno.generar_horizonte_todos'],
  'los únicos procedimientos propios son los previstos'
);
select is_empty(
  $$ select n.nspname || '.' || p.proname
     from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname in ('public', 'interno') and p.prokind = 'p'
       and (p.prosecdef
            or (pg_catalog.length(p.prosrc) - pg_catalog.length(pg_catalog.replace(p.prosrc,
                  'pg_catalog.set_config(''search_path'', '''', true)', '')))
               / pg_catalog.length('pg_catalog.set_config(''search_path'', '''', true)')
               < (pg_catalog.length(p.prosrc) - pg_catalog.length(pg_catalog.replace(p.prosrc, 'commit;', '')))
                 / pg_catalog.length('commit;')) $$,
  'cada procedimiento es invoker y fija search_path vacío al menos tantas veces como hace commit'
);

-- 5. anon sin privilegios en tablas, vistas, columnas ni secuencias de los esquemas propios.
select is_empty(
  $$ select n.nspname || '.' || c.relname
     from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid = c.relnamespace
     where n.nspname in ('public', 'interno', 'legado') and c.relkind in ('r', 'p', 'v', 'm', 'f')
       and (pg_catalog.has_table_privilege('anon', c.oid, 'SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER')
            or pg_catalog.has_any_column_privilege('anon', c.oid, 'SELECT, INSERT, UPDATE, REFERENCES')) $$,
  'anon no tiene ningún privilegio de tabla ni de columna'
);
select is_empty(
  $$ select n.nspname || '.' || c.relname
     from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid = c.relnamespace
     where n.nspname in ('public', 'interno', 'legado') and c.relkind = 'S'
       and (pg_catalog.has_sequence_privilege('anon', c.oid, 'USAGE, SELECT, UPDATE')
            or pg_catalog.has_sequence_privilege('authenticated', c.oid, 'USAGE, SELECT, UPDATE')) $$,
  'anon y authenticated no usan secuencias'
);
select is_empty(
  $$ select n.nspname || '.' || c.relname
     from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid = c.relnamespace
     where n.nspname in ('public', 'interno', 'legado') and c.relkind in ('r', 'p', 'v', 'm', 'f')
       and exists (select 1 from pg_catalog.aclexplode(c.relacl) a where a.grantee = 0) $$,
  'PUBLIC no tiene privilegios en tablas ni vistas'
);

-- 6. EXECUTE revocado a PUBLIC y anon salvo portal_*, vinculacion_* y ping (§6.3).
select is_empty(
  $$ select n.nspname || '.' || p.proname
     from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname in ('public', 'interno', 'legado')
       and not exists (select 1 from pg_catalog.pg_depend d where d.objid = p.oid and d.deptype = 'e')
       and not (n.nspname = 'public' and (p.proname like 'portal\_%' or p.proname like 'vinculacion\_%' or p.proname = 'ping'))
       and (p.proacl is null
            or exists (select 1 from pg_catalog.aclexplode(p.proacl) a where a.grantee = 0 and a.privilege_type = 'EXECUTE')) $$,
  'ninguna función propia (salvo portal_*, vinculacion_* y ping) es ejecutable por PUBLIC'
);
select is_empty(
  $$ select n.nspname || '.' || p.proname
     from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname in ('public', 'interno', 'legado')
       and not exists (select 1 from pg_catalog.pg_depend d where d.objid = p.oid and d.deptype = 'e')
       and not (n.nspname = 'public' and (p.proname like 'portal\_%' or p.proname like 'vinculacion\_%' or p.proname = 'ping'))
       and pg_catalog.has_function_privilege('anon', p.oid, 'EXECUTE') $$,
  'ninguna función propia (salvo portal_*, vinculacion_* y ping) es ejecutable por anon'
);
select set_eq(
  $$ select p.proname::text
     from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'interno' and pg_catalog.has_function_privilege('authenticated', p.oid, 'EXECUTE') $$,
  array['profesional_actual_id', 'es_super_admin'],
  'authenticated solo ejecuta los auxiliares de RLS de interno (no los de triggers)'
);
-- RPC de public: authenticated ejecuta solo las previstas (lista cerrada; una función nueva hace fallar esto).
select set_eq(
  $$ select p.proname::text
     from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and not exists (select 1 from pg_catalog.pg_depend d where d.objid = p.oid and d.deptype = 'e')
       and pg_catalog.has_function_privilege('authenticated', p.oid, 'EXECUTE') $$,
  array['generar_turnos', 'alta_paciente', 'dar_de_baja_paciente', 'reactivar_paciente', 'agregar_extra', 'mover_turno',
        'cancelar_turno', 'marcar_asistencia', 'cambiar_honorario', 'vista_previa_bloqueo', 'crear_bloqueo',
        'proponer_cambio_plan', 'aplicar_cambio_plan', 'resolver_conflicto', 'borrar_bloqueo',
        'guardar_horario_atencion', 'sugerir_huecos', 'responder_feriado', 'resumen_mes',
        -- 2c-1: el portal (también lo llama una sesión iniciada), la vista previa, reenviar acceso y ping.
        'portal_ver', 'portal_canjear_link', 'portal_cancelar', 'portal_editar_telefono', 'portal_registrar_privacidad',
        'portal_salir', 'profesional_vista_portal', 'reenviar_acceso', 'ping',
        -- 2c-2: Super Admin (con aal2 adentro) y suscripciones del portal.
        'admin_profesionales', 'admin_resumen_profesional', 'admin_dashboard', 'admin_plataforma',
        'admin_suspender_profesional', 'admin_reactivar_profesional', 'portal_guardar_suscripcion',
        'portal_confirmar_recepcion',
        -- 2c-3: vinculación inversa y token ics.
        'vinculacion_iniciar', 'vinculacion_canjear', 'portal_aprobar_vinculacion', 'aprobar_vinculacion',
        'portal_token_ics', 'portal_ics'],
  'authenticated ejecuta solo las RPC previstas de public'
);
-- El motor de agenda (2b-1), los núcleos de las operaciones y sus auxiliares (2b-2) solo los ejecuta el dueño: ningún
-- rol de la API ejecuta nada de interno salvo los dos auxiliares de RLS.
select is_empty(
  $$ select p.proname::text || ':' || r.rolname
     from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     cross join pg_catalog.pg_roles r
     where n.nspname = 'interno'
       and p.proname not in ('profesional_actual_id', 'es_super_admin')
       and r.rolname in ('anon', 'authenticated', 'service_role', 'authenticator')
       and pg_catalog.has_function_privilege(r.oid, p.oid, 'EXECUTE') $$,
  'las funciones de interno (salvo los auxiliares de RLS) no son ejecutables por ningún rol de la API'
);
-- Las RPC de public que escriben la agenda son security definer y no son ejecutables por PUBLIC ni anon (arriba).
select is_empty(
  $$ select p.proname::text
     from pg_catalog.pg_proc p join pg_catalog.pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and not exists (select 1 from pg_catalog.pg_depend d where d.objid = p.oid and d.deptype = 'e')
       and pg_catalog.has_function_privilege('authenticated', p.oid, 'EXECUTE')
       and not p.prosecdef $$,
  'toda RPC de public ejecutable por authenticated es security definer'
);
-- interno.cuotas_llamadas (límite de llamadas, 2b-2): ningún rol de la API la alcanza.
select is_empty(
  $$ select c.relname || ':' || r.rolname
     from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid = c.relnamespace
     cross join pg_catalog.pg_roles r
     where n.nspname = 'interno' and c.relkind in ('r', 'p', 'v', 'S')
       and r.rolname in ('anon', 'authenticated', 'service_role', 'authenticator')
       and (pg_catalog.has_table_privilege(r.oid, c.oid, 'SELECT, INSERT, UPDATE, DELETE, TRUNCATE, REFERENCES, TRIGGER')
            or pg_catalog.has_any_column_privilege(r.oid, c.oid, 'SELECT, INSERT, UPDATE, REFERENCES')) $$,
  'las tablas de interno no tienen privilegios para ningún rol de la API'
);
-- pacientes.activo y pacientes.honorario no son editables directo (baja, reactivación y cambio de honorario por
-- función, 2b-2).
select ok(
  not pg_catalog.has_column_privilege('authenticated', 'public.pacientes', 'activo', 'UPDATE')
  and not pg_catalog.has_column_privilege('authenticated', 'public.pacientes', 'honorario', 'UPDATE'),
  'authenticated no actualiza pacientes.activo ni pacientes.honorario directo'
);

-- 7. admin_log y turnos_eventos de solo inserción.
select is_empty(
  $$ select t.relname || ':' || r.rolname
     from pg_catalog.pg_class t
     cross join pg_catalog.pg_roles r
     where t.oid in ('public.admin_log'::regclass, 'public.turnos_eventos'::regclass)
       and r.rolname in ('anon', 'authenticated', 'service_role', 'authenticator')
       and (pg_catalog.has_table_privilege(r.oid, t.oid, 'UPDATE, DELETE, TRUNCATE')
            or pg_catalog.has_any_column_privilege(r.oid, t.oid, 'UPDATE')) $$,
  'admin_log y turnos_eventos: ningún rol de la API puede modificar, borrar ni vaciar'
);
select set_eq(
  $$ select tg.tgname::text from pg_catalog.pg_trigger tg
     where tg.tgrelid in ('public.admin_log'::regclass, 'public.turnos_eventos'::regclass) and not tg.tgisinternal $$,
  array['admin_log_solo_insercion', 'admin_log_sin_truncate', 'turnos_eventos_solo_insercion', 'turnos_eventos_sin_truncate'],
  'admin_log y turnos_eventos tienen las guardas de update y truncate'
);
insert into public.admin_log (accion, entidad) values ('prueba_catalogo', 'test');
select throws_ok(
  $$ update public.admin_log set accion = 'cambiada' where accion = 'prueba_catalogo' $$,
  '42501', 'solo_insercion',
  'ni el dueño de la tabla puede modificar admin_log'
);
select throws_ok(
  $$ truncate public.admin_log $$,
  '42501', 'solo_insercion',
  'ni el dueño de la tabla puede vaciar admin_log'
);

-- 8. legado ni interno expuestos: sin USAGE ni privilegios para los roles de la API.
select is_empty(
  $$ select r.rolname || ' usa ' || s.esquema
     from pg_catalog.pg_roles r
     cross join (values ('legado'), ('interno')) as s (esquema)
     where r.rolname in ('anon', 'authenticated', 'service_role', 'authenticator')
       and pg_catalog.has_schema_privilege(r.oid, s.esquema, 'USAGE')
       and not (s.esquema = 'interno' and r.rolname in ('authenticated', 'service_role')) $$,
  'legado sin USAGE para ningún rol de la API; interno sin USAGE para anon'
);
select is_empty(
  $$ select c.relname || ':' || r.rolname
     from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid = c.relnamespace
     cross join pg_catalog.pg_roles r
     where n.nspname = 'legado' and c.relkind in ('r', 'p', 'v', 'm', 'S')
       and r.rolname in ('anon', 'authenticated', 'service_role')
       and exists (select 1 from pg_catalog.aclexplode(c.relacl) a where a.grantee in (0, r.oid)) $$,
  'legado sin grants a PUBLIC, anon, authenticated ni service_role'
);
select is_empty(
  $$ select r.rolname
     from pg_catalog.pg_roles r
     where r.rolname in ('anon', 'authenticated', 'service_role')
       and pg_catalog.has_schema_privilege(r.oid, 'interno', 'CREATE') $$,
  'ningún rol de la API puede crear objetos en interno'
);

-- 8b. pg_cron (Fase 2b-1): los roles de la API no usan el esquema cron ni tienen grants propios sobre sus tablas.
-- pg_cron concede de fábrica a PUBLIC SELECT en cron.job y SELECT, DELETE en cron.job_run_details (lo concede
-- supabase_admin y postgres no lo puede revocar): sin USAGE del esquema no se alcanzan, y además tienen RLS por usuario.
select is_empty(
  $$ select r.rolname from pg_catalog.pg_roles r
     where r.rolname in ('anon', 'authenticated', 'authenticator', 'service_role')
       and pg_catalog.has_schema_privilege(r.oid, 'cron', 'USAGE, CREATE') $$,
  'anon, authenticated, authenticator y service_role sin USAGE ni CREATE en el esquema cron'
);
select is_empty(
  $$ select c.relname || ':' || r.rolname
     from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid = c.relnamespace
     cross join pg_catalog.pg_roles r
     where n.nspname = 'cron' and c.relkind in ('r', 'p', 'v', 'S')
       and r.rolname in ('anon', 'authenticated', 'authenticator', 'service_role')
       and (exists (select 1 from pg_catalog.aclexplode(c.relacl) a where a.grantee = r.oid)
            or (c.relkind <> 'S' and (pg_catalog.has_table_privilege(r.oid, c.oid, 'INSERT, UPDATE, TRUNCATE, REFERENCES, TRIGGER')
                                      or not c.relrowsecurity))) $$,
  'tablas de cron: ningún grant propio a los roles de la API, nada más que lo de fábrica a PUBLIC, y RLS activa'
);

-- 9. Ninguna tabla nueva queda sin ser revisada: authenticated escribe solo donde la matriz lo espera.
select set_eq(
  $$ select c.relname::text
     from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public' and c.relkind in ('r', 'p')
       and (pg_catalog.has_table_privilege('authenticated', c.oid, 'INSERT, UPDATE, DELETE, TRUNCATE')
            or pg_catalog.has_any_column_privilege('authenticated', c.oid, 'INSERT, UPDATE')) $$,
  array['profesionales', 'horarios_atencion', 'pacientes', 'paciente_notas', 'aceptaciones_legales',
        'suscripciones_push', 'alertas'],
  'authenticated solo escribe en las tablas previstas (agenda, accesos, cola y registros por funciones)'
);

-- 9b. Lectura: authenticated lee solo las tablas previstas (la RLS filtra por tenant; estas no tienen ningún SELECT:
-- vinculaciones_pendientes, intentos_vinculacion, push_log, admin_log). Una tabla nueva con grant de lectura hace fallar esto.
select set_eq(
  $$ select c.relname::text
     from pg_catalog.pg_class c join pg_catalog.pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public' and c.relkind in ('r', 'p')
       and (pg_catalog.has_table_privilege('authenticated', c.oid, 'SELECT')
            or pg_catalog.has_any_column_privilege('authenticated', c.oid, 'SELECT')) $$,
  array['super_admin', 'profesionales', 'horarios_atencion', 'pacientes', 'paciente_notas', 'aceptaciones_legales',
        'recurrencias', 'turnos', 'turnos_eventos', 'bloqueos', 'feriados', 'respuestas_feriado', 'conflictos_agenda',
        'paciente_accesos', 'suscripciones_push', 'notificaciones', 'alertas'],
  'authenticated lee solo las tablas previstas de public'
);
-- Columnas legibles de las tablas con secretos: ni token_hash ni endpoint/p256dh/auth.
select set_eq(
  $$ select a.attname::text from pg_catalog.pg_attribute a
     where a.attrelid = 'public.paciente_accesos'::regclass and a.attnum > 0 and not a.attisdropped
       and pg_catalog.has_column_privilege('authenticated', a.attrelid, a.attnum, 'SELECT') $$,
  array['id', 'paciente_id', 'profesional_id', 'origen', 'creado', 'revocado', 'ultimo_uso'],
  'paciente_accesos: authenticated lee solo las columnas de estado (nunca token_hash)'
);
select set_eq(
  $$ select a.attname::text from pg_catalog.pg_attribute a
     where a.attrelid = 'public.suscripciones_push'::regclass and a.attnum > 0 and not a.attisdropped
       and pg_catalog.has_column_privilege('authenticated', a.attrelid, a.attnum, 'SELECT') $$,
  array['id', 'profesional_id', 'paciente_id', 'acceso_id', 'plataforma', 'creada', 'ultimo_visto', 'ultimo_ok',
        'fallos_consecutivos', 'activa'],
  'suscripciones_push: authenticated lee solo el estado (nunca endpoint, p256dh ni auth)'
);

-- 10. Realtime: ninguna tabla publicada fuera de la lista blanca de DECISIONES.md (hoy vacía; la única candidata
-- futura es public.alertas con RLS). También falla si la publicación toma todas las tablas.
select is_empty(
  $$ select p.pubname || ':' || pt.schemaname || '.' || pt.tablename
     from pg_catalog.pg_publication p
     join pg_catalog.pg_publication_tables pt on pt.pubname = p.pubname
     where p.pubname = 'supabase_realtime'
   union all
   select p.pubname || ': FOR ALL TABLES'
     from pg_catalog.pg_publication p
     where p.pubname = 'supabase_realtime' and p.puballtables $$,
  'supabase_realtime no publica tablas fuera de la lista blanca (vacía)'
);

select * from finish();
rollback;
