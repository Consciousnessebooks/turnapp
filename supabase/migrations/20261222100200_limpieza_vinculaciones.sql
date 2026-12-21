-- Fase 2c-3 · Retención de vinculaciones, intentos y tokens ics (ESPECIFICACION §6.2, §6.5; N-28).
-- Misma función y mismo job diario (limpiar-accesos-portal, 07:00 UTC) de la 2c-1, con tres agregados:
--   - revoca los ics sin uso hace 180 días (como un dispositivo);
--   - borra las vinculaciones vencidas o canjeadas hace más de 30 días;
--   - borra los intentos de vinculación de más de 24 horas (la IP, solo como HMAC, no se guarda más que eso).
create or replace function interno.limpiar_accesos(p_referencia timestamptz default pg_catalog.now())
returns void
language plpgsql
set search_path = ''
as $$
begin
  with vencidos as (
    update public.paciente_accesos a set revocado = p_referencia
    where a.revocado is null
      and ((a.origen in ('dispositivo', 'ics') and coalesce(a.ultimo_uso, a.creado) <= p_referencia - interval '180 days')
           or (a.origen = 'link' and a.creado <= p_referencia - interval '30 days'))
    returning a.id
  )
  delete from public.suscripciones_push s using vencidos v where s.acceso_id = v.id;

  delete from public.paciente_accesos a where a.revocado <= p_referencia - interval '30 days';
  delete from interno.limites_portal l where l.ventana <= p_referencia - interval '1 hour';
  delete from interno.limites_portal_paciente l where l.ventana <= p_referencia - interval '1 hour';

  delete from public.vinculaciones_pendientes v
  where v.expira <= p_referencia - interval '30 days' or v.canjeada <= p_referencia - interval '30 days';
  delete from public.intentos_vinculacion i where i.creado <= p_referencia - interval '24 hours';
end
$$;
revoke execute on function interno.limpiar_accesos(timestamptz) from public, anon, authenticated;
