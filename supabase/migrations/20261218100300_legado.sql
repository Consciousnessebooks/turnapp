-- Fase 2a · Reconstruir, paso "expandir" (DECISIONES N-04 y N-11; ESPECIFICACION §5.4; DIAGNOSTICO §9).
-- Mueve las vistas, funciones y tablas viejas de public al esquema legado para que el esquema nuevo use los
-- mismos nombres. No borra nada: datos, políticas, índices y la secuencia de pacientes.numero viajan con su tabla.
-- El drop de legado va en el PR de contracción, con la línea de aprobación de Martín y su cita en DECISIONES.md.
-- En un entorno limpio no hay nada que mover (cada paso comprueba que el objeto exista).
-- Rollback: supabase/rollback/20261218100300_legado.sql.
create schema if not exists legado;
revoke all on schema legado from public, anon, authenticated;

do $$
declare
  v_nombre text;
begin
  foreach v_nombre in array array['v_turnos_hoy', 'v_admin_dashboard'] loop
    if pg_catalog.to_regclass('public.' || v_nombre) is not null then
      execute pg_catalog.format('alter view public.%I set schema legado', v_nombre);
    end if;
  end loop;

  foreach v_nombre in array array[
    'generar_turnos_profesional(uuid, integer, integer)',
    'generar_turnos_paciente(uuid, integer, integer)',
    'resumen_mensual(uuid, integer, integer)',
    'cancelar_turno_paciente(uuid, text, text)',
    'fn_updated_at()'
  ] loop
    if pg_catalog.to_regprocedure('public.' || v_nombre) is not null then
      execute 'alter function public.' || v_nombre || ' set schema legado';
    end if;
  end loop;

  foreach v_nombre in array array[
    'push_log', 'turnos', 'bloqueos', 'lista_espera', 'codigos_referido', 'pagos', 'admin_log',
    'pacientes', 'configuracion_push', 'super_admin', 'profesionales'
  ] loop
    if pg_catalog.to_regclass('public.' || v_nombre) is not null then
      execute pg_catalog.format('alter table public.%I set schema legado', v_nombre);
    end if;
  end loop;

  -- Si la secuencia de pacientes.numero es OWNED BY, ya viajó con su tabla. Si no (la introspección no lo
  -- captura y el fixture la crea suelta), se mueve aparte; el default guarda su OID y sigue andando.
  if pg_catalog.to_regclass('public.pacientes_numero_seq') is not null then
    alter sequence public.pacientes_numero_seq set schema legado;
  end if;
end
$$;

-- Nada de legado es accesible desde la API ni desde los roles de la app.
revoke all on all tables in schema legado from public, anon, authenticated;
revoke all on all sequences in schema legado from public, anon, authenticated;
revoke execute on all functions in schema legado from public, anon, authenticated;
