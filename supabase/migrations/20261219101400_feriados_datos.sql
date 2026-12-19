-- Fase 2b-3 · Feriados nacionales desde el 1/12/2026 hasta fin de 2027 (ESPECIFICACION §3.8; criterio en
-- docs/DECISIONES.md N-24). Fuentes oficiales leídas el 2026-12-19:
--   Ley 27.399 (arts. 1, 6 y 7): feriados inamovibles y trasladables, y Jueves Santo como día no laborable.
--   Resolución JGM 164/2025: días no laborables con fines turísticos de 2026 (acá solo el 7/12).
-- Fechas calculadas: Carnaval (lunes y martes, 8 y 9/2/2027) y Semana Santa (25 y 26/3/2027) desde la Pascua del
-- 28/3/2027; los trasladables por el art. 6 de la ley (17/6 jueves → lunes 21/6; 17/8 martes → lunes 16/8; 12/10
-- martes → lunes 11/10). NO se cargan: el traslado del 20/11/2027 (cae sábado; sin norma encontrada) ni los días
-- turísticos de 2027. Un feriado que falta nunca cancela nada; revisar_feriados_cargados alerta al Super Admin si un
-- año tiene menos de 4 trasladables. verificado (N-24): true solo para las fechas fijas de la ley y las de la Res. JGM
-- 164/2025; Carnaval, Semana Santa y los trasladables calculados van false (el modo automático los pregunta). Solo agrega filas: on conflict (fecha) do nothing.
insert into public.feriados (fecha, nombre, tipo, fuente_url, verificado) values
  ('2026-12-07', 'Día no laborable con fines turísticos', 'no_laborable',
   'https://www.argentina.gob.ar/normativa/nacional/resoluci%C3%B3n-164-2025-421799/texto', true),
  ('2026-12-08', 'Inmaculada Concepción de María', 'inamovible',
   'https://www.argentina.gob.ar/normativa/nacional/ley-27399-281835/texto', true),
  ('2026-12-25', 'Navidad', 'inamovible', 'https://www.argentina.gob.ar/normativa/nacional/ley-27399-281835/texto', true),
  ('2027-01-01', 'Año Nuevo', 'inamovible', 'https://www.argentina.gob.ar/normativa/nacional/ley-27399-281835/texto', true),
  ('2027-02-08', 'Carnaval', 'inamovible', 'https://www.argentina.gob.ar/normativa/nacional/ley-27399-281835/texto', false),
  ('2027-02-09', 'Carnaval', 'inamovible', 'https://www.argentina.gob.ar/normativa/nacional/ley-27399-281835/texto', false),
  ('2027-03-24', 'Día Nacional de la Memoria por la Verdad y la Justicia', 'inamovible',
   'https://www.argentina.gob.ar/normativa/nacional/ley-27399-281835/texto', true),
  ('2027-03-25', 'Jueves Santo', 'no_laborable', 'https://www.argentina.gob.ar/normativa/nacional/ley-27399-281835/texto', false),
  ('2027-03-26', 'Viernes Santo', 'inamovible', 'https://www.argentina.gob.ar/normativa/nacional/ley-27399-281835/texto', false),
  ('2027-04-02', 'Día del Veterano y de los Caídos en la Guerra de Malvinas', 'inamovible',
   'https://www.argentina.gob.ar/normativa/nacional/ley-27399-281835/texto', true),
  ('2027-05-01', 'Día del Trabajador', 'inamovible', 'https://www.argentina.gob.ar/normativa/nacional/ley-27399-281835/texto', true),
  ('2027-05-25', 'Día de la Revolución de Mayo', 'inamovible',
   'https://www.argentina.gob.ar/normativa/nacional/ley-27399-281835/texto', true),
  ('2027-06-20', 'Paso a la Inmortalidad del General Manuel Belgrano', 'inamovible',
   'https://www.argentina.gob.ar/normativa/nacional/ley-27399-281835/texto', true),
  ('2027-06-21', 'Paso a la Inmortalidad del General Martín Miguel de Güemes', 'trasladable',
   'https://www.argentina.gob.ar/normativa/nacional/ley-27399-281835/texto', false),
  ('2027-07-09', 'Día de la Independencia', 'inamovible',
   'https://www.argentina.gob.ar/normativa/nacional/ley-27399-281835/texto', true),
  ('2027-08-16', 'Paso a la Inmortalidad del General José de San Martín', 'trasladable',
   'https://www.argentina.gob.ar/normativa/nacional/ley-27399-281835/texto', false),
  ('2027-10-11', 'Día del Respeto a la Diversidad Cultural', 'trasladable',
   'https://www.argentina.gob.ar/normativa/nacional/ley-27399-281835/texto', false),
  ('2027-12-08', 'Inmaculada Concepción de María', 'inamovible',
   'https://www.argentina.gob.ar/normativa/nacional/ley-27399-281835/texto', true),
  ('2027-12-25', 'Navidad', 'inamovible', 'https://www.argentina.gob.ar/normativa/nacional/ley-27399-281835/texto', true)
on conflict (fecha) do nothing;
