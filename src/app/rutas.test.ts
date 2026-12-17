import { describe, expect, it } from 'vitest';
import { MANIFEST } from '../../scripts/manifest';
import { RUTAS, TABS_PANEL, esTabPanel, rutaDeRol } from './rutas';

describe('esTabPanel', () => {
  it.each(TABS_PANEL)('"%s" es una tab del panel', (tab) => {
    expect(esTabPanel(tab)).toBe(true);
  });

  it('las tabs son las cinco de §4.5', () => {
    expect([...TABS_PANEL]).toEqual(['hoy', 'agenda', 'pacientes', 'alertas', 'configuracion']);
  });

  it.each([
    undefined,
    '',
    'Hoy',
    'HOY',
    ' hoy',
    'hoy/',
    'configuración',
    'admin',
    'inicio',
    'toString',
    '__proto__',
    'constructor',
    'length',
    '0',
  ])('%j no es una tab', (valor) => {
    expect(esTabPanel(valor)).toBe(false);
  });
});

describe('rutaDeRol', () => {
  it('admin → /admin', () => {
    expect(rutaDeRol({ tipo: 'admin' })).toBe('/admin');
  });

  it('profesional → /panel/hoy', () => {
    expect(rutaDeRol({ tipo: 'profesional', profesionalId: 'p1' })).toBe('/panel/hoy');
  });
});

describe('RUTAS', () => {
  it('son las de §7.1', () => {
    expect(RUTAS).toEqual({
      landing: '/',
      inicio: '/inicio',
      ingresar: '/ingresar',
      authCallback: '/auth/callback',
      nuevaClave: '/auth/nueva-clave',
      panel: '/panel',
      panelHoy: '/panel/hoy',
      admin: '/admin',
      portal: '/p',
      terminos: '/legal/terminos',
      privacidad: '/legal/privacidad',
    });
  });

  it('el start_url del manifest apunta a /inicio', () => {
    expect(new URL(MANIFEST.start_url ?? '', 'https://x.test').pathname).toBe(RUTAS.inicio);
  });
});
