// Fechas del panel en la zona del consultorio (ESPECIFICACION §3.6). Una fecha de calendario se
// maneja como texto 'AAAA-MM-DD' para que el huso del dispositivo no corra el día.

export const ZONA = 'America/Argentina/Buenos_Aires';

const PARTES_ISO = new Intl.DateTimeFormat('en-CA', {
  timeZone: ZONA,
  year: 'numeric',
  month: '2-digit',
  day: '2-digit',
});

const HORA = new Intl.DateTimeFormat('en-GB', { timeZone: ZONA, hour: '2-digit', hour12: false });

/** Día de calendario en Argentina de un instante ('AAAA-MM-DD'). */
export function fechaEnZona(instante: Date = new Date()): string {
  return PARTES_ISO.format(instante);
}

/** Hora (0–23) en Argentina de un instante. */
export function horaEnZona(instante: Date = new Date()): number {
  return Number(HORA.format(instante)) % 24;
}

export type Saludo = 'Buen día' | 'Buenas tardes' | 'Buenas noches';

/** Saludo por hora (§4.5): 5–12 "Buen día", 12–20 "Buenas tardes", el resto "Buenas noches". */
export function saludoPorHora(hora: number): Saludo {
  if (hora >= 5 && hora < 12) return 'Buen día';
  if (hora >= 12 && hora < 20) return 'Buenas tardes';
  return 'Buenas noches';
}

function aUTC(fecha: string): Date {
  const [anio, mes, dia] = fecha.split('-').map(Number);
  return new Date(Date.UTC(anio ?? 1970, (mes ?? 1) - 1, dia ?? 1, 12));
}

function deUTC(fecha: Date): string {
  return fecha.toISOString().slice(0, 10);
}

export function sumarDias(fecha: string, dias: number): string {
  const d = aUTC(fecha);
  d.setUTCDate(d.getUTCDate() + dias);
  return deUTC(d);
}

/** 0 = domingo … 6 = sábado. */
export function diaDeSemana(fecha: string): number {
  return aUTC(fecha).getUTCDay();
}

/** Lunes de la semana de `fecha`. */
export function inicioDeSemana(fecha: string): string {
  const dia = diaDeSemana(fecha);
  return sumarDias(fecha, dia === 0 ? -6 : 1 - dia);
}

export function rangoDelMes(fecha: string): { desde: string; hasta: string } {
  const d = aUTC(fecha);
  const desde = new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth(), 1, 12));
  const hasta = new Date(Date.UTC(d.getUTCFullYear(), d.getUTCMonth() + 1, 0, 12));
  return { desde: deUTC(desde), hasta: deUTC(hasta) };
}

const LARGA = new Intl.DateTimeFormat('es-AR', {
  timeZone: 'UTC',
  weekday: 'long',
  day: 'numeric',
  month: 'long',
});
const MES_ANIO = new Intl.DateTimeFormat('es-AR', {
  timeZone: 'UTC',
  month: 'long',
  year: 'numeric',
});
const DIA_CORTO = new Intl.DateTimeFormat('es-AR', { timeZone: 'UTC', weekday: 'short' });

/** "martes 2 de diciembre" (sin abreviar). */
export function fechaLarga(fecha: string): string {
  return LARGA.format(aUTC(fecha)).replace(',', '');
}

/** "diciembre de 2026". */
export function mesYAnio(fecha: string): string {
  return MES_ANIO.format(aUTC(fecha));
}

/** "lun", "mar"… para la tira de días del panel (el texto accesible usa la fecha larga). */
export function diaCorto(fecha: string): string {
  return DIA_CORTO.format(aUTC(fecha)).replace('.', '');
}

/** Número del día del mes. */
export function numeroDeDia(fecha: string): number {
  return aUTC(fecha).getUTCDate();
}

const NOMBRES_DIA = ['domingo', 'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado'];

/** Nombre del día de la semana (0 = domingo). Fuera de rango, texto vacío. */
export function nombreDeDia(dia: number): string {
  return NOMBRES_DIA[dia] ?? '';
}

const DIA_MES = new Intl.DateTimeFormat('es-AR', {
  timeZone: 'UTC',
  day: 'numeric',
  month: 'long',
});
const DIA_MES_ANIO = new Intl.DateTimeFormat('es-AR', {
  timeZone: 'UTC',
  day: 'numeric',
  month: 'long',
  year: 'numeric',
});

/**
 * Semana que empieza en `lunes`, sin abreviar: "14 al 20 de diciembre",
 * "28 de diciembre de 2026 al 3 de enero de 2027" si cambia el año.
 */
export function textoDeSemana(lunes: string): string {
  const desde = aUTC(lunes);
  const hasta = aUTC(sumarDias(lunes, 6));
  if (desde.getUTCFullYear() !== hasta.getUTCFullYear()) {
    return `${DIA_MES_ANIO.format(desde)} al ${DIA_MES_ANIO.format(hasta)}`;
  }
  if (desde.getUTCMonth() !== hasta.getUTCMonth()) {
    return `${DIA_MES.format(desde)} al ${DIA_MES.format(hasta)}`;
  }
  return `${String(desde.getUTCDate())} al ${DIA_MES.format(hasta)}`;
}

const PARTES_INSTANTE = new Intl.DateTimeFormat('en-US', {
  timeZone: ZONA,
  hourCycle: 'h23',
  year: 'numeric',
  month: '2-digit',
  day: '2-digit',
  hour: '2-digit',
  minute: '2-digit',
  second: '2-digit',
});

/** Diferencia (ms) entre la hora de pared en Argentina y UTC para un instante. */
function desfaseEnZona(instante: Date): number {
  const p = new Map(PARTES_INSTANTE.formatToParts(instante).map((x) => [x.type, Number(x.value)]));
  const comoUTC = Date.UTC(
    p.get('year') ?? 1970,
    (p.get('month') ?? 1) - 1,
    p.get('day') ?? 1,
    (p.get('hour') ?? 0) % 24,
    p.get('minute') ?? 0,
    p.get('second') ?? 0,
  );
  return comoUTC - (instante.getTime() - instante.getMilliseconds());
}

/** Instante real de una fecha ('AAAA-MM-DD') y hora ('HH:MM' o 'HH:MM:SS') de Argentina. */
export function instanteEnZona(fecha: string, hora: string): Date {
  const [anio, mes, dia] = fecha.split('-').map(Number);
  const [hh, mm] = hora.split(':').map(Number);
  const pared = Date.UTC(anio ?? 1970, (mes ?? 1) - 1, dia ?? 1, hh ?? 0, mm ?? 0);
  return new Date(pared - desfaseEnZona(new Date(pared)));
}

const HORA_MINUTO = new Intl.DateTimeFormat('en-GB', {
  timeZone: ZONA,
  hourCycle: 'h23',
  hour: '2-digit',
  minute: '2-digit',
});

/** Hora de pared en Argentina de un instante ('HH:MM'). */
export function horaMinutoEnZona(instante: Date): string {
  return HORA_MINUTO.format(instante);
}

/** "10:00" a partir de "10:00:00" o "10:00". */
export function horaCorta(hora: string): string {
  return hora.slice(0, 5);
}
