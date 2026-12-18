import { describe, expect, it } from 'vitest';
import {
  mensajeWhatsApp,
  situacionDeTurno,
  textoHoras,
  textoTurno,
  turnosDelMes,
  type TurnoPortal,
} from './turnosPortal';

// Lógica pura del portal (§4.6). Reloj fijo: los instantes se dan en UTC (Argentina = UTC-3).

const turno = (parcial: Partial<TurnoPortal> = {}): TurnoPortal => ({
  id: 't1',
  fecha: '2026-12-16',
  hora: '10:00',
  estado: 'confirmado',
  ...parcial,
});

// Turno del miércoles 16/12/2026 a las 10:00 de Argentina = 13:00 UTC.
const INICIO = Date.parse('2026-12-16T13:00:00.000Z');
const HORA = 3_600_000;
const en = (ms: number) => new Date(ms);

describe('situacionDeTurno', () => {
  it('con más de la anticipación por delante es cancelable', () => {
    expect(situacionDeTurno(turno(), 24, en(INICIO - 48 * HORA))).toBe('cancelable');
  });

  it('exactamente la anticipación: todavía se puede cancelar', () => {
    expect(situacionDeTurno(turno(), 24, en(INICIO - 24 * HORA))).toBe('cancelable');
  });

  it('un milisegundo después del límite ya es tarde', () => {
    expect(situacionDeTurno(turno(), 24, en(INICIO - 24 * HORA + 1))).toBe('tarde');
  });

  it('faltando 1 ms es tarde; a la hora exacta y después, pasado', () => {
    expect(situacionDeTurno(turno(), 24, en(INICIO - 1))).toBe('tarde');
    expect(situacionDeTurno(turno(), 24, en(INICIO))).toBe('pasado');
    expect(situacionDeTurno(turno(), 24, en(INICIO + HORA))).toBe('pasado');
    expect(situacionDeTurno(turno({ fecha: '2026-11-02' }), 24, en(INICIO))).toBe('pasado');
  });

  it('cancelado gana siempre, futuro o pasado', () => {
    const cancelado = turno({ estado: 'cancelado' });
    expect(situacionDeTurno(cancelado, 24, en(INICIO - 72 * HORA))).toBe('cancelado');
    expect(situacionDeTurno(cancelado, 24, en(INICIO - HORA))).toBe('cancelado');
    expect(situacionDeTurno(cancelado, 24, en(INICIO + HORA))).toBe('cancelado');
  });

  it('el límite usa la hora de Argentina, no la del dispositivo ni UTC', () => {
    // 15/12 10:00 ART = 13:00 UTC: a 24 h justas de un turno del 16/12 a las 10:00.
    expect(situacionDeTurno(turno(), 24, new Date('2026-12-15T10:00:00-03:00'))).toBe('cancelable');
    expect(situacionDeTurno(turno(), 24, new Date('2026-12-15T10:00:01-03:00'))).toBe('tarde');
  });

  it('turno a medianoche: el límite cae el día anterior a la misma hora', () => {
    const medianoche = turno({ fecha: '2026-12-16', hora: '00:00:00' });
    expect(situacionDeTurno(medianoche, 24, new Date('2026-12-15T00:00:00-03:00'))).toBe(
      'cancelable',
    );
    expect(situacionDeTurno(medianoche, 24, new Date('2026-12-15T23:59:59-03:00'))).toBe('tarde');
    expect(situacionDeTurno(medianoche, 24, new Date('2026-12-16T00:00:00-03:00'))).toBe('pasado');
  });

  it('otras anticipaciones: 1 hora y 0 horas', () => {
    expect(situacionDeTurno(turno(), 1, en(INICIO - HORA))).toBe('cancelable');
    expect(situacionDeTurno(turno(), 1, en(INICIO - HORA + 1))).toBe('tarde');
    expect(situacionDeTurno(turno(), 0, en(INICIO - 1))).toBe('cancelable');
    expect(situacionDeTurno(turno(), 0, en(INICIO))).toBe('pasado');
  });
});

describe('turnosDelMes', () => {
  const lista: TurnoPortal[] = [
    turno({ id: 'ene', fecha: '2027-01-01', hora: '00:00' }),
    turno({ id: 'tarde', fecha: '2026-12-16', hora: '18:00' }),
    turno({ id: 'nov', fecha: '2026-11-30', hora: '23:59' }),
    turno({ id: 'ultimo', fecha: '2026-12-31', hora: '23:00:00' }),
    turno({ id: 'temprano', fecha: '2026-12-16', hora: '09:00:00' }),
    turno({ id: 'primero', fecha: '2026-12-01', hora: '00:00', estado: 'cancelado' }),
  ];

  it('filtra el mes (bordes 1 y 31 incluidos), incluye cancelados y ordena por fecha y hora', () => {
    expect(turnosDelMes(lista, '2026-12-01').map((t) => t.id)).toEqual([
      'primero',
      'temprano',
      'tarde',
      'ultimo',
    ]);
  });

  it('acepta cualquier día del mes', () => {
    expect(turnosDelMes(lista, '2026-12-17').map((t) => t.id)).toEqual(
      turnosDelMes(lista, '2026-12-01').map((t) => t.id),
    );
    expect(turnosDelMes(lista, '2027-01-31').map((t) => t.id)).toEqual(['ene']);
    expect(turnosDelMes(lista, '2026-11-15').map((t) => t.id)).toEqual(['nov']);
  });

  it('mes sin turnos devuelve vacío y no modifica la lista original', () => {
    const copia = lista.map((t) => t.id);
    expect(turnosDelMes(lista, '2028-02-29')).toEqual([]);
    turnosDelMes(lista, '2026-12-01');
    expect(lista.map((t) => t.id)).toEqual(copia);
  });
});

describe('textos', () => {
  it('textoHoras: singular solo para 1', () => {
    expect(textoHoras(1)).toBe('1 hora');
    expect(textoHoras(24)).toBe('24 horas');
    expect(textoHoras(48)).toBe('48 horas');
    expect(textoHoras(0)).toBe('0 horas');
  });

  it('textoTurno: día sin abreviar y hora corta', () => {
    expect(textoTurno(turno({ fecha: '2026-12-01', hora: '10:00:00' }))).toBe(
      'martes 1 de diciembre a las 10:00',
    );
    expect(textoTurno(turno({ fecha: '2027-01-03', hora: '00:00' }))).toBe(
      'domingo 3 de enero a las 00:00',
    );
  });

  it('mensajeWhatsApp: solo día y hora, nada clínico ni montos', () => {
    const t = turno({ fecha: '2026-12-16', hora: '09:30:00', honorario: 8500 });
    expect(mensajeWhatsApp(t)).toBe(
      'Hola, te escribo por mi turno del miércoles 16 de diciembre a las 09:30.',
    );
    expect(mensajeWhatsApp(t)).not.toMatch(/8\.?500|\$|sesi[oó]n|terapia|psic/i);
  });
});
