import { describe, expect, it } from 'vitest';
import { OPCIONES_PLAN, SIN_PLAN, planDe } from './planes';

// Frecuencia vieja → "Sesiones por mes" con las equivalencias de DECISIONES D-03.

describe('planDe', () => {
  it.each([
    ['semanal', '4 por mes', 'var(--plan-4)'],
    ['tres_por_mes', '3 por mes', 'var(--plan-3)'],
    ['quincenal', '2 por mes', 'var(--plan-2)'],
    ['mensual', '1 por mes', 'var(--plan-1)'],
    ['bimestral', 'Cada 8 semanas', 'var(--plan-sin)'],
    ['trimestral', 'Cada 12 semanas', 'var(--plan-sin)'],
  ] as const)('%s → %s', (frecuencia, etiqueta, color) => {
    expect(planDe(frecuencia)).toEqual({ etiqueta, color });
  });

  it.each([
    null,
    '',
    'Semanal',
    'SEMANAL',
    ' semanal',
    'diaria',
    'toString',
    '__proto__',
    'constructor',
  ])('frecuencia %j → "Sin plan"', (frecuencia) => {
    expect(planDe(frecuencia)).toEqual(SIN_PLAN);
    expect(planDe(frecuencia).etiqueta).toBe('Sin plan');
  });

  it('"Sin plan" usa el token neutro', () => {
    expect(SIN_PLAN).toEqual({ etiqueta: 'Sin plan', color: 'var(--plan-sin)' });
  });
});

describe('OPCIONES_PLAN (filtro "Sesiones por mes")', () => {
  it('los 6 planes en orden, con su etiqueta', () => {
    expect(OPCIONES_PLAN).toEqual([
      { valor: 'semanal', etiqueta: '4 por mes' },
      { valor: 'tres_por_mes', etiqueta: '3 por mes' },
      { valor: 'quincenal', etiqueta: '2 por mes' },
      { valor: 'mensual', etiqueta: '1 por mes' },
      { valor: 'bimestral', etiqueta: 'Cada 8 semanas' },
      { valor: 'trimestral', etiqueta: 'Cada 12 semanas' },
    ]);
  });

  it('nunca usa la palabra "frecuencia" ni "Sin plan" como opción', () => {
    for (const o of OPCIONES_PLAN) {
      expect(o.etiqueta.toLowerCase()).not.toContain('frecuencia');
      expect(o.etiqueta).not.toBe('Sin plan');
    }
  });
});
