import { describe, expect, it } from 'vitest';
import { formatearARS } from './moneda';

// Montos con Intl es-AR, ARS y sin decimales (CLAUDE.md). Intl separa "$" del número con un
// espacio duro (U+00A0): se compara normalizado y además se fija que no sea un espacio común.
const normal = (texto: string) => texto.replace(/\u00a0/g, ' ');

describe('formatearARS', () => {
  it.each([
    [8500, '$ 8.500'],
    [0, '$ 0'],
    [12000, '$ 12.000'],
    [1234567, '$ 1.234.567'],
    [8500.6, '$ 8.501'],
    [8500.4, '$ 8.500'],
    [0.4, '$ 0'],
    [-1500, '-$ 1.500'],
  ] as const)('%d → %s', (monto, esperado) => {
    expect(normal(formatearARS(monto))).toBe(esperado);
  });

  it('separa el signo del número con espacio duro (no se corta en dos líneas)', () => {
    expect(formatearARS(8500)).toBe('$\u00a08.500');
  });

  it('sin decimales ni coma decimal', () => {
    expect(formatearARS(99.99)).not.toContain(',');
  });
});
