import { describe, expect, it } from 'vitest';
import {
  ZONA,
  diaCorto,
  diaDeSemana,
  fechaEnZona,
  fechaLarga,
  horaEnZona,
  inicioDeSemana,
  mesYAnio,
  nombreDeDia,
  numeroDeDia,
  rangoDelMes,
  saludoPorHora,
  sumarDias,
} from './fechas';

// Fechas del panel (§3.6): "hoy" y la hora salen de America/Argentina/Buenos_Aires (UTC-3, sin
// horario de verano) aunque el proceso corra en otro huso. Los instantes se dan en UTC explícito.

describe('fechaEnZona y horaEnZona (Argentina, UTC-3)', () => {
  it('la zona es la del consultorio', () => {
    expect(ZONA).toBe('America/Argentina/Buenos_Aires');
  });

  it.each([
    // [instante UTC, fecha en Argentina, hora en Argentina]
    ['2026-12-17T02:30:00Z', '2026-12-16', 23],
    ['2026-12-17T02:59:59Z', '2026-12-16', 23],
    ['2026-12-17T03:00:00Z', '2026-12-17', 0],
    ['2026-12-17T03:00:01Z', '2026-12-17', 0],
    ['2026-12-17T13:30:00Z', '2026-12-17', 10],
    ['2026-12-17T23:59:59Z', '2026-12-17', 20],
    // Cruce de año y de mes en la medianoche argentina.
    ['2027-01-01T02:00:00Z', '2026-12-31', 23],
    ['2027-01-01T03:00:00Z', '2027-01-01', 0],
    ['2028-03-01T02:30:00Z', '2028-02-29', 23],
    // Fecha de invierno: Argentina no tiene horario de verano, sigue en UTC-3.
    ['2026-07-01T02:30:00Z', '2026-06-30', 23],
  ] as const)('%s → %s a las %i h', (instante, fecha, hora) => {
    const d = new Date(instante);
    expect(fechaEnZona(d)).toBe(fecha);
    expect(horaEnZona(d)).toBe(hora);
  });

  it('la hora siempre queda entre 0 y 23 (nunca "24" a la medianoche)', () => {
    for (let h = 0; h < 24; h++) {
      const instante = new Date(Date.UTC(2026, 11, 17, h, 0, 0));
      const hora = horaEnZona(instante);
      expect(hora).toBeGreaterThanOrEqual(0);
      expect(hora).toBeLessThanOrEqual(23);
      expect(hora).toBe((h + 21) % 24);
    }
  });

  it('formato AAAA-MM-DD con ceros', () => {
    expect(fechaEnZona(new Date('2027-02-03T15:00:00Z'))).toBe('2027-02-03');
  });
});

describe('saludoPorHora (§4.5)', () => {
  it.each([
    [0, 'Buenas noches'],
    [4, 'Buenas noches'],
    [5, 'Buen día'],
    [11, 'Buen día'],
    [12, 'Buenas tardes'],
    [19, 'Buenas tardes'],
    [20, 'Buenas noches'],
    [23, 'Buenas noches'],
  ] as const)('%i h → %s', (hora, saludo) => {
    expect(saludoPorHora(hora)).toBe(saludo);
  });
});

describe('sumarDias', () => {
  it.each([
    ['2026-12-15', 0, '2026-12-15'],
    ['2026-12-15', 1, '2026-12-16'],
    ['2026-01-31', 1, '2026-02-01'],
    ['2026-12-31', 1, '2027-01-01'],
    ['2027-01-01', -1, '2026-12-31'],
    ['2027-03-01', -1, '2027-02-28'],
    ['2028-03-01', -1, '2028-02-29'],
    ['2028-02-28', 1, '2028-02-29'],
    ['2026-12-28', 7, '2027-01-04'],
    ['2027-01-04', -7, '2026-12-28'],
    ['2026-12-15', 365, '2027-12-15'],
    ['2028-01-01', 366, '2029-01-01'],
  ] as const)('%s %+i → %s', (fecha, dias, esperado) => {
    expect(sumarDias(fecha, dias)).toBe(esperado);
  });
});

describe('diaDeSemana e inicioDeSemana (lunes)', () => {
  it('0 = domingo … 6 = sábado', () => {
    expect(diaDeSemana('2026-12-13')).toBe(0);
    expect(diaDeSemana('2026-12-14')).toBe(1);
    expect(diaDeSemana('2026-12-15')).toBe(2);
    expect(diaDeSemana('2026-12-19')).toBe(6);
  });

  it.each([
    ['2026-12-14', '2026-12-14'], // lunes: el mismo día
    ['2026-12-15', '2026-12-14'],
    ['2026-12-19', '2026-12-14'], // sábado
    ['2026-12-20', '2026-12-14'], // domingo → lunes anterior, no el siguiente
    ['2027-01-01', '2026-12-28'], // cruce de año
    ['2027-01-03', '2026-12-28'], // domingo con cruce de año
    ['2028-03-01', '2028-02-28'], // bisiesto
    ['2027-03-01', '2027-03-01'],
  ] as const)('%s → %s', (fecha, lunes) => {
    expect(inicioDeSemana(fecha)).toBe(lunes);
    expect(diaDeSemana(inicioDeSemana(fecha))).toBe(1);
  });
});

describe('rangoDelMes', () => {
  it.each([
    ['2026-12-15', '2026-12-01', '2026-12-31'],
    ['2026-12-01', '2026-12-01', '2026-12-31'],
    ['2026-12-31', '2026-12-01', '2026-12-31'],
    ['2027-02-10', '2027-02-01', '2027-02-28'],
    ['2028-02-29', '2028-02-01', '2028-02-29'],
    ['2100-02-01', '2100-02-01', '2100-02-28'], // secular no bisiesto
    ['2000-02-15', '2000-02-01', '2000-02-29'],
    ['2027-04-30', '2027-04-01', '2027-04-30'],
    ['2027-01-01', '2027-01-01', '2027-01-31'],
  ] as const)('%s → %s a %s', (fecha, desde, hasta) => {
    expect(rangoDelMes(fecha)).toEqual({ desde, hasta });
  });
});

describe('textos de fecha (sin abreviar para pacientes)', () => {
  it('fechaLarga sin coma después del día de la semana', () => {
    expect(fechaLarga('2026-12-01')).toBe('martes 1 de diciembre');
    expect(fechaLarga('2026-12-20')).toBe('domingo 20 de diciembre');
    expect(fechaLarga('2027-01-01')).toBe('viernes 1 de enero');
    expect(fechaLarga('2028-02-29')).toBe('martes 29 de febrero');
    expect(fechaLarga('2026-12-16')).toBe('miércoles 16 de diciembre');
    expect(fechaLarga('2026-12-19')).not.toContain(',');
  });

  it('mesYAnio', () => {
    expect(mesYAnio('2026-12-15')).toBe('diciembre de 2026');
    expect(mesYAnio('2028-02-29')).toBe('febrero de 2028');
  });

  it('diaCorto: abreviatura sin punto para los 7 días', () => {
    const semana = Array.from({ length: 7 }, (_, i) => diaCorto(sumarDias('2026-12-14', i)));
    expect(semana).toEqual(['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom']);
    for (const d of semana) expect(d).not.toContain('.');
  });

  it('numeroDeDia', () => {
    expect(numeroDeDia('2026-12-01')).toBe(1);
    expect(numeroDeDia('2028-02-29')).toBe(29);
    expect(numeroDeDia('2026-12-31')).toBe(31);
  });

  it('nombreDeDia: 0 = domingo … 6 = sábado; fuera de rango, vacío', () => {
    expect(Array.from({ length: 7 }, (_, i) => nombreDeDia(i))).toEqual([
      'domingo',
      'lunes',
      'martes',
      'miércoles',
      'jueves',
      'viernes',
      'sábado',
    ]);
    for (const fuera of [-1, 7, 8, 1.5, Number.NaN, 100]) expect(nombreDeDia(fuera)).toBe('');
  });
});
