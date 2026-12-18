// Lógica pura del portal del paciente (ESPECIFICACION §4.6): qué se puede hacer con cada turno y
// los textos que dependen de la anticipación mínima. Sin React, para poder probarla sola.
import { fechaLarga, horaCorta, instanteEnZona, rangoDelMes } from '../../lib/fechas';

export interface TurnoPortal {
  id: string;
  /** Día en Argentina, 'AAAA-MM-DD'. */
  fecha: string;
  /** 'HH:MM' o 'HH:MM:SS'. */
  hora: string;
  /** Honorario de ese turno; si falta, se usa el precio por sesión. */
  honorario?: number;
  estado: 'confirmado' | 'cancelado';
}

/** `cancelable`: botón "Cancelar". `tarde`: falta menos que la anticipación. */
export type SituacionTurno = 'cancelable' | 'tarde' | 'pasado' | 'cancelado';

export function situacionDeTurno(
  turno: TurnoPortal,
  anticipacionHoras: number,
  ahora: Date,
): SituacionTurno {
  if (turno.estado === 'cancelado') return 'cancelado';
  const faltanMs = instanteEnZona(turno.fecha, turno.hora).getTime() - ahora.getTime();
  if (faltanMs <= 0) return 'pasado';
  return faltanMs < anticipacionHoras * 3_600_000 ? 'tarde' : 'cancelable';
}

/** Turnos del mes de `mes` ('AAAA-MM-DD' de cualquier día del mes), por fecha y hora. */
export function turnosDelMes(turnos: readonly TurnoPortal[], mes: string): TurnoPortal[] {
  const { desde, hasta } = rangoDelMes(mes);
  return turnos
    .filter((t) => t.fecha >= desde && t.fecha <= hasta)
    .sort((a, b) => (a.fecha + a.hora).localeCompare(b.fecha + b.hora));
}

/** "24 horas", "1 hora". */
export function textoHoras(horas: number): string {
  return horas === 1 ? '1 hora' : `${String(horas)} horas`;
}

/** "martes 2 de diciembre a las 10:00" (sin abreviar, §4.8). */
export function textoTurno(turno: TurnoPortal): string {
  return `${fechaLarga(turno.fecha)} a las ${horaCorta(turno.hora)}`;
}

/** Mensaje prearmado para WhatsApp: solo día y hora, nada clínico (regla 12). */
export function mensajeWhatsApp(turno: TurnoPortal): string {
  return `Hola, te escribo por mi turno del ${textoTurno(turno)}.`;
}
