import { describe, expect, it } from 'vitest';
import { MANIFEST } from '../../scripts/manifest';
import {
  ADMIN_INICIO,
  RUTAS,
  TABS_ADMIN,
  TABS_PANEL,
  esTabAdmin,
  esTabPanel,
  rutaDeRol,
} from './rutas';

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

describe('esTabAdmin', () => {
  it.each(TABS_ADMIN)('"%s" es una tab del Super Admin', (tab) => {
    expect(esTabAdmin(tab)).toBe(true);
  });

  it('las tabs son las tres de §4.7, con Profesionales primero', () => {
    expect([...TABS_ADMIN]).toEqual(['profesionales', 'dashboard', 'plataforma']);
  });

  it.each([
    undefined,
    '',
    'Profesionales',
    'DASHBOARD',
    ' plataforma',
    'plataforma/',
    'hoy',
    'admin',
    'configuracion',
    'toString',
    '__proto__',
    'constructor',
    'length',
    '0',
  ])('%j no es una tab del Super Admin', (valor) => {
    expect(esTabAdmin(valor)).toBe(false);
  });

  it('las tabs del panel y las del admin no se mezclan', () => {
    for (const tab of TABS_PANEL) expect(esTabAdmin(tab)).toBe(false);
    for (const tab of TABS_ADMIN) expect(esTabPanel(tab)).toBe(false);
  });

  it('ADMIN_INICIO es /admin/profesionales', () => {
    expect(ADMIN_INICIO).toBe('/admin/profesionales');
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
