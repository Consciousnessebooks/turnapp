import { beforeEach, describe, expect, it, vi } from 'vitest';
import type { SupabaseClient } from '@supabase/supabase-js';

// Sin red: `createClient` se reemplaza por un doble que devuelve un objeto marcado.
const supabaseJs = vi.hoisted(() => ({
  createClient: vi.fn<(url: string, clave: string, opciones?: unknown) => object>((url, clave) => ({
    falso: true,
    url,
    clave,
  })),
}));
vi.mock('@supabase/supabase-js', () => ({ createClient: supabaseJs.createClient }));

import {
  MSG_SIN_CONEXION,
  OPCIONES_AUTH,
  cerrarSesion,
  crearCliente,
  explicarMotivo,
} from './supabase';

function base64url(texto: string): string {
  return btoa(texto).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

function jwt(payload: Record<string, unknown>): string {
  return [
    base64url(JSON.stringify({ alg: 'HS256', typ: 'JWT' })),
    base64url(JSON.stringify(payload)),
    'firma',
  ].join('.');
}

const URL_LOCAL = 'http://127.0.0.1:54321';
const SERVICE_ROLE = jwt({ iss: 'supabase-demo', role: 'service_role', exp: 1983812996 });
const ANON = jwt({ iss: 'supabase-demo', role: 'anon', exp: 1983812996 });

beforeEach(() => {
  supabaseJs.createClient.mockClear();
});

describe('crearCliente', () => {
  it.each([
    ['sin URL', undefined, 'sb_publishable_abc'],
    ['sin clave', URL_LOCAL, undefined],
    ['URL vacía', '', 'sb_publishable_abc'],
    ['clave vacía', URL_LOCAL, ''],
    ['URL con solo espacios', '   ', 'sb_publishable_abc'],
    ['clave con solo espacios', URL_LOCAL, ' \t '],
    ['las dos faltan', undefined, undefined],
  ])('%s: no crea cliente (faltan-variables)', (_caso, url, clave) => {
    expect(crearCliente({ url, clave })).toEqual({ cliente: null, motivo: 'faltan-variables' });
    expect(supabaseJs.createClient).not.toHaveBeenCalled();
  });

  it.each([
    ['sb_secret_', 'sb_secret_abcdefghijklmnop'],
    ['sb_secret_ con espacios alrededor', '  sb_secret_abcdefghijklmnop  '],
    ['JWT con role service_role', SERVICE_ROLE],
  ])('clave secreta (%s): no crea cliente', (_caso, clave) => {
    expect(crearCliente({ url: URL_LOCAL, clave })).toEqual({
      cliente: null,
      motivo: 'clave-secreta',
    });
    expect(supabaseJs.createClient).not.toHaveBeenCalled();
  });

  it.each([
    ['publishable', 'sb_publishable_abcdefghijklmnop'],
    ['JWT anon', ANON],
  ])('clave %s: crea el cliente con la URL y la clave', (_caso, clave) => {
    const resultado = crearCliente({ url: URL_LOCAL, clave });
    expect(resultado.motivo).toBeNull();
    expect(resultado.cliente).toEqual({ falso: true, url: URL_LOCAL, clave });
    expect(supabaseJs.createClient).toHaveBeenCalledTimes(1);
    expect(supabaseJs.createClient).toHaveBeenCalledWith(URL_LOCAL, clave, OPCIONES_AUTH);
  });

  it('OPCIONES_AUTH: PKCE y sin leer sesiones del link (CSRF de login)', () => {
    expect(OPCIONES_AUTH).toEqual({ auth: { flowType: 'pkce', detectSessionInUrl: false } });
    crearCliente({ url: URL_LOCAL, clave: 'sb_publishable_abc' });
    const opciones = supabaseJs.createClient.mock.calls[0]?.[2] as
      { auth?: { flowType?: string; detectSessionInUrl?: boolean } } | undefined;
    expect(opciones?.auth?.flowType).toBe('pkce');
    expect(opciones?.auth?.detectSessionInUrl).toBe(false);
  });
});

describe('explicarMotivo y MSG_SIN_CONEXION', () => {
  it('explica cada motivo nombrando la variable, sin valores', () => {
    expect(explicarMotivo('faltan-variables')).toContain('VITE_SUPABASE_URL');
    expect(explicarMotivo('clave-secreta')).toContain('VITE_SUPABASE_ANON_KEY');
    expect(explicarMotivo('clave-secreta')).not.toMatch(/sb_secret_\w|eyJ/);
  });

  it('el mensaje para la persona no tiene jerga técnica', () => {
    expect(MSG_SIN_CONEXION).toBe(
      'El ingreso no está disponible en este momento. Probá de nuevo más tarde.',
    );
    expect(MSG_SIN_CONEXION).not.toMatch(/supabase|variable|clave|error|VITE/i);
  });
});

describe('cerrarSesion', () => {
  function clienteCon(signOut: (opciones?: { scope?: string }) => Promise<{ error: unknown }>) {
    const espia = vi.fn(signOut);
    return { espia, cliente: { auth: { signOut: espia } } as unknown as SupabaseClient };
  }

  it('sin cliente no hace nada ni falla', async () => {
    await expect(cerrarSesion(null)).resolves.toBeUndefined();
  });

  it('cierra en el servidor una sola vez si responde bien', async () => {
    const { espia, cliente } = clienteCon(() => Promise.resolve({ error: null }));
    await cerrarSesion(cliente);
    expect(espia).toHaveBeenCalledTimes(1);
    expect(espia).toHaveBeenCalledWith();
  });

  it('si el servidor devuelve error, la borra de este dispositivo (scope local)', async () => {
    const { espia, cliente } = clienteCon((opciones) =>
      Promise.resolve({ error: opciones ? null : { status: 500 } }),
    );
    await cerrarSesion(cliente);
    expect(espia).toHaveBeenCalledTimes(2);
    expect(espia).toHaveBeenLastCalledWith({ scope: 'local' });
  });

  it('si el pedido lanza (sin red), la borra de este dispositivo', async () => {
    const { espia, cliente } = clienteCon((opciones) =>
      opciones
        ? Promise.resolve({ error: null })
        : Promise.reject(new TypeError('Failed to fetch')),
    );
    await cerrarSesion(cliente);
    expect(espia).toHaveBeenLastCalledWith({ scope: 'local' });
  });

  it('si también falla el cierre local, no rechaza', async () => {
    const { espia, cliente } = clienteCon(() => Promise.reject(new TypeError('Failed to fetch')));
    await expect(cerrarSesion(cliente)).resolves.toBeUndefined();
    expect(espia).toHaveBeenCalledTimes(2);
  });
});
