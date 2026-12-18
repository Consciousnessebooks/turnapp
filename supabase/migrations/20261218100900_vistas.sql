-- Fase 2a · Vistas con security_invoker (ESPECIFICACION §6.3). v_admin_dashboard se reemplaza por admin_* (Fase 2c).
-- Turnos de hoy en la zona del profesional; la RLS de turnos y profesionales aplica al que consulta.
create view public.v_turnos_hoy
with (security_invoker = true)
as
select
  t.id,
  t.paciente_id,
  t.recurrencia_id,
  t.origen,
  t.inicio,
  t.fin,
  t.estado,
  t.honorario
from public.turnos t
join public.profesionales p on p.id = t.profesional_id
where (t.inicio at time zone p.zona_horaria)::date = (pg_catalog.now() at time zone p.zona_horaria)::date;

grant select on public.v_turnos_hoy to authenticated;
