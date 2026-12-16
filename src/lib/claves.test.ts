import { describe, it, expect } from 'vitest';
import { claveEsSecreta } from './claves';

// JWT ficticios armados acá: nunca claves reales. Firma inventada.
function base64url(texto: string): string {
  return btoa(texto).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function jwtFicticio(payload: string): string {
  return `${base64url('{"alg":"HS256","typ":"JWT"}')}.${base64url(payload)}.firma-ficticia`;
}

describe('claveEsSecreta', () => {
  it.each([undefined, null, ''])('devuelve false para %s', (valor) => {
    expect(claveEsSecreta(valor)).toBe(false);
  });

  it('la clave publishable no es secreta', () => {
    expect(claveEsSecreta('sb_publishable_ficticia1234567890')).toBe(false);
  });

  it('la clave sb_secret_ es secreta', () => {
    expect(claveEsSecreta('sb_secret_ficticia1234567890')).toBe(true);
  });

  it('un JWT con rol anon no es secreto', () => {
    expect(claveEsSecreta(jwtFicticio('{"iss":"supabase","role":"anon","iat":1700000000}'))).toBe(
      false,
    );
  });

  it('un JWT con rol service_role es secreto', () => {
    expect(
      claveEsSecreta(jwtFicticio('{"iss":"supabase","role":"service_role","iat":1700000000}')),
    ).toBe(true);
  });

  it('decodifica base64url con - y _ y sin padding', () => {
    // '???' codifica a 'Pz8_' y '~~~' a 'fn5-': fuerza los dos caracteres propios de base64url.
    const payload = '{"x":"???~~~","role":"service_role"}';
    const jwt = jwtFicticio(payload);
    const parte = jwt.split('.')[1] ?? '';
    expect(parte).toMatch(/-/);
    expect(parte).toMatch(/_/);
    expect(parte).not.toMatch(/=/);
    expect(claveEsSecreta(jwt)).toBe(true);

    const anon = jwtFicticio('{"x":"???~~~","role":"anon"}');
    expect(anon.split('.')[1]).toMatch(/[-_]/);
    expect(claveEsSecreta(anon)).toBe(false);
  });

  it('detecta service_role con espacios alrededor de los dos puntos', () => {
    expect(claveEsSecreta(jwtFicticio('{ "role" : "service_role" }'))).toBe(true);
  });

  it('una clave sin puntos no es secreta', () => {
    expect(claveEsSecreta('clave-sin-puntos-ficticia')).toBe(false);
  });

  it('un payload base64 inválido no es secreto ni rompe', () => {
    expect(claveEsSecreta('aaaa.%%%no-es-base64%%%.firma')).toBe(false);
    expect(claveEsSecreta('aaaa.a.firma')).toBe(false);
  });

  it('"sb_secret_" en el medio de la clave no la vuelve secreta', () => {
    expect(claveEsSecreta('sb_publishable_sb_secret_ficticia')).toBe(false);
  });

  it('ignora espacios y saltos de línea alrededor de la clave', () => {
    expect(claveEsSecreta(' sb_secret_x\n')).toBe(true);
    expect(claveEsSecreta('\tsb_secret_ficticia\r\n')).toBe(true);
    expect(claveEsSecreta(` ${jwtFicticio('{"role":"service_role"}')}`)).toBe(true);
    expect(claveEsSecreta(`\n${jwtFicticio('{"role":"anon"}')} `)).toBe(false);
    expect(claveEsSecreta('   ')).toBe(false);
    expect(claveEsSecreta('\n\t ')).toBe(false);
  });
});
