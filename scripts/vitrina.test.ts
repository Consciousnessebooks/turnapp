import { describe, expect, it } from 'vitest';
import { conVitrina } from './vitrina.ts';

// ¿El build incluye /vitrina/* (§4.11, N-18)? Producción nunca, aunque alguien deje
// TURNAPP_VITRINA=1 o construya en modo development; sin variables, tampoco.

describe('conVitrina', () => {
  it.each([
    [{ VERCEL_ENV: 'production' }, 'production'],
    [{ VERCEL_ENV: 'production', TURNAPP_VITRINA: '1' }, 'production'],
    [{ VERCEL_ENV: 'production' }, 'development'],
    [{ VERCEL_ENV: 'production', TURNAPP_VITRINA: '1' }, 'development'],
  ])('producción de Vercel nunca la incluye: %o en modo %s', (env, modo) => {
    expect(conVitrina(env, modo)).toBe(false);
  });

  it('preview de Vercel la incluye (build en modo production)', () => {
    expect(conVitrina({ VERCEL_ENV: 'preview' }, 'production')).toBe(true);
  });

  it('TURNAPP_VITRINA=1 la incluye (e2e locales)', () => {
    expect(conVitrina({ TURNAPP_VITRINA: '1' }, 'production')).toBe(true);
  });

  it('vite dev (modo development) la incluye', () => {
    expect(conVitrina({}, 'development')).toBe(true);
  });

  it.each([
    [{}, 'production'],
    [{ VERCEL_ENV: '' }, 'production'],
    [{ VERCEL_ENV: 'development' }, 'production'],
    [{ TURNAPP_VITRINA: '' }, 'production'],
    [{ TURNAPP_VITRINA: '0' }, 'production'],
    [{ TURNAPP_VITRINA: 'true' }, 'production'],
    [{ TURNAPP_VITRINA: undefined, VERCEL_ENV: undefined }, 'production'],
    [{}, 'test'],
    [{}, ''],
  ])('sin señal explícita queda afuera: %o en modo "%s"', (env, modo) => {
    expect(conVitrina(env, modo)).toBe(false);
  });
});
