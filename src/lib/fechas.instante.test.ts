import { describe, expect, it } from 'vitest';
import { horaCorta, instanteEnZona } from './fechas';

// Instante real de un turno ('AAAA-MM-DD' + 'HH:MM[:SS]' de Argentina). La zona es fija
// (America/Argentina/Buenos_Aires); el desfase lo resuelve la base de husos de Intl, así que
// también vale para los años en que Argentina tuvo horario de verano (UTC-2).

describe('instanteEnZona', () => {
  it.each([
    ['2026-12-15', '10:00', '2026-12-15T13:00:00.000Z'],
    ['2026-12-15', '10:00:00', '2026-12-15T13:00:00.000Z'],
    // Medianoche y último minuto del día: el instante UTC cae en el mismo día o en el siguiente.
    ['2026-12-15', '00:00', '2026-12-15T03:00:00.000Z'],
    ['2026-12-15', '00:00:00', '2026-12-15T03:00:00.000Z'],
    ['2026-12-15', '20:59', '2026-12-15T23:59:00.000Z'],
    ['2026-12-15', '21:00', '2026-12-16T00:00:00.000Z'],
    ['2026-12-15', '23:59', '2026-12-16T02:59:00.000Z'],
    // Cruce de año y de mes, febrero bisiesto.
    ['2026-12-31', '23:00', '2027-01-01T02:00:00.000Z'],
    ['2027-01-01', '00:00', '2027-01-01T03:00:00.000Z'],
    ['2028-02-29', '22:30', '2028-03-01T01:30:00.000Z'],
    ['2027-02-28', '09:15', '2027-02-28T12:15:00.000Z'],
  ])('%s %s en Argentina es %s', (fecha, hora, iso) => {
    expect(instanteEnZona(fecha, hora).toISOString()).toBe(iso);
  });

  it('los segundos de la hora se ignoran (la base guarda HH:MM:00)', () => {
    expect(instanteEnZona('2026-12-15', '10:00:45').toISOString()).toBe('2026-12-15T13:00:00.000Z');
  });

  it('desfase distinto: en el verano 2008-2009 Argentina estuvo en UTC-2', () => {
    expect(instanteEnZona('2009-01-15', '10:00').toISOString()).toBe('2009-01-15T12:00:00.000Z');
    expect(instanteEnZona('2009-01-15', '00:00').toISOString()).toBe('2009-01-15T02:00:00.000Z');
    // Antes del cambio (18/10/2008) seguía en UTC-3.
    expect(instanteEnZona('2008-10-18', '10:00').toISOString()).toBe('2008-10-18T13:00:00.000Z');
  });

  it('no depende del huso del proceso: misma respuesta que el cálculo con desfase fijo', () => {
    // 30 días seguidos a distintas horas, contra UTC-3 explícito.
    for (let d = 1; d <= 30; d++) {
      const fecha = `2026-11-${String(d).padStart(2, '0')}`;
      for (const hora of ['00:00', '06:30', '12:00', '20:59', '21:00', '23:59']) {
        expect(instanteEnZona(fecha, hora).getTime(), `${fecha} ${hora}`).toBe(
          new Date(`${fecha}T${hora}:00-03:00`).getTime(),
        );
      }
    }
  });
});

describe('horaCorta', () => {
  it.each([
    ['10:00:00', '10:00'],
    ['10:00', '10:00'],
    ['09:05:30', '09:05'],
    ['00:00:00', '00:00'],
    ['23:59', '23:59'],
  ])('%s → %s', (hora, esperado) => {
    expect(horaCorta(hora)).toBe(esperado);
  });
});
