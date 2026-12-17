import { describe, expect, it } from 'vitest';
import { MENSAJE_QUIERO_USAR, linkWhatsApp, normalizarNumero } from './contacto';

describe('normalizarNumero', () => {
  it.each([
    ['+54 9 11 1234-5678', '5491112345678'],
    ['5491112345678', '5491112345678'],
    ['+5491112345678', '5491112345678'],
    ['  +54 9 11 1234 5678  ', '5491112345678'],
    ['+54 (11) 1234-5678', '541112345678'],
    ['54-9-351-555-1234', '5493515551234'],
    ['+54 9 (261) 555-1234', '5492615551234'],
    ['+1 (415) 555-2671', '14155552671'],
    ['+56 9 1234 5678', '56912345678'],
    ['12345678', '12345678'], // 8 dígitos: mínimo
    ['123456789012345', '123456789012345'], // 15 dígitos: máximo de E.164
  ])('%s → %s', (entrada, esperado) => {
    expect(normalizarNumero(entrada)).toBe(esperado);
  });

  it.each([
    ['undefined', undefined],
    ['null', null],
    ['vacío', ''],
    ['solo espacios', '   '],
    ['solo +', '+'],
    ['empieza con 0 (formato local)', '011 1234-5678'],
    ['00 internacional', '0054 9 11 1234 5678'],
    ['7 dígitos', '1234567'],
    ['16 dígitos', '1234567890123456'],
    ['letras', '54911abc5678'],
    ['dos +', '++5491112345678'],
    ['+ en el medio', '54+91112345678'],
    ['puntos', '54.9.11.1234.5678'],
    ['texto alrededor', 'tel: 5491112345678'],
    ['extensión', '5491112345678 int 2'],
    ['URL', 'https://wa.me/5491112345678'],
  ])('inválido: %s', (_caso, entrada) => {
    expect(normalizarNumero(entrada)).toBeNull();
  });
});

describe('linkWhatsApp', () => {
  it('arma el link de wa.me con el texto codificado', () => {
    const link = linkWhatsApp('+54 9 11 1234-5678', MENSAJE_QUIERO_USAR);
    expect(link).toBe(
      `https://wa.me/5491112345678?text=${encodeURIComponent(MENSAJE_QUIERO_USAR)}`,
    );
    const url = new URL(link ?? '');
    expect(url.origin).toBe('https://wa.me');
    expect(url.searchParams.get('text')).toBe(MENSAJE_QUIERO_USAR);
  });

  it('codifica caracteres que romperían la URL', () => {
    const link = linkWhatsApp('5491112345678', 'a&b=c #d ?e ñ');
    expect(new URL(link ?? '').searchParams.get('text')).toBe('a&b=c #d ?e ñ');
  });

  it.each([undefined, null, '', 'no es un número', '011 1234-5678'])(
    'sin número válido (%s) no hay link',
    (numero) => {
      expect(linkWhatsApp(numero, MENSAJE_QUIERO_USAR)).toBeNull();
    },
  );

  it('el mensaje prearmado no tiene emojis ni datos de pacientes', () => {
    expect(MENSAJE_QUIERO_USAR).not.toMatch(/\p{Extended_Pictographic}/u);
    expect(MENSAJE_QUIERO_USAR).toContain('TURNAPP');
  });
});
