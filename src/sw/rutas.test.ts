import { describe, expect, it } from 'vitest';
import {
  esAssetConHash,
  esNavegacionDeLaApp,
  esPedidoDeActivar,
  esSupabase,
  debeManejar,
  sinManifest,
  PAGINA_OFFLINE,
  SHELL,
} from './rutas';

// Regla explícita de §7.2: el service worker nunca intercepta Supabase.
const ORIGEN = 'https://turnapp-4typ.vercel.app';
const u = (texto: string) => new URL(texto);
const local = (ruta: string) => new URL(ruta, ORIGEN);

describe('esSupabase y debeManejar', () => {
  it.each([
    'https://x.supabase.co/rest/v1/pacientes',
    'https://hszobstcatbyzijbdnpv.supabase.co/auth/v1/token',
    'wss://hszobstcatbyzijbdnpv.supabase.co/realtime/v1/websocket',
    'https://hszobstcatbyzijbdnpv.supabase.co/realtime/v1/api',
    'https://x.supabase.in/rest/v1/x',
    'https://supabase.co/',
    'https://X.SUPABASE.CO/rest/v1/x',
  ])('%s es Supabase y no se maneja', (texto) => {
    expect(esSupabase(u(texto))).toBe(true);
    expect(debeManejar(u(texto), ORIGEN)).toBe(false);
  });

  it.each([
    'https://supabase.co.evil.com/x',
    'https://evilsupabase.co/x',
    'https://supabase.com/x',
    'https://example.com/',
    'https://fonts.googleapis.com/css',
  ])('%s no es Supabase pero tampoco se maneja (otro origen)', (texto) => {
    expect(esSupabase(u(texto))).toBe(false);
    expect(debeManejar(u(texto), ORIGEN)).toBe(false);
  });

  it('el mismo host con otro puerto o protocolo es otro origen', () => {
    expect(debeManejar(u('http://turnapp-4typ.vercel.app/'), ORIGEN)).toBe(false);
    expect(debeManejar(u('https://turnapp-4typ.vercel.app:8443/'), ORIGEN)).toBe(false);
  });

  it('protocolos que no son http(s) no se manejan', () => {
    expect(debeManejar(u('blob:https://turnapp-4typ.vercel.app/abc'), ORIGEN)).toBe(false);
    expect(debeManejar(u('data:text/plain,hola'), ORIGEN)).toBe(false);
  });

  it('el propio origen se maneja (también en http://localhost del preview)', () => {
    expect(debeManejar(local('/panel/hoy'), ORIGEN)).toBe(true);
    expect(debeManejar(u('http://localhost:4173/x'), 'http://localhost:4173')).toBe(true);
  });
});

describe('esNavegacionDeLaApp', () => {
  it.each(['/', '/panel/hoy', '/p', '/inicio?fuente=pwa', '/admin', '/panel/agenda#x'])(
    '%s se responde con el shell',
    (ruta) => {
      expect(esNavegacionDeLaApp(local(ruta), ORIGEN)).toBe(true);
    },
  );

  it.each([
    '/sw.js',
    '/manifest.webmanifest',
    '/manifest.json',
    '/offline.html',
    '/offline.css',
    '/assets/x.js',
    '/assets/index-abc123.css',
    '/icons/a.png',
    '/favicon.svg',
    '/robots.txt',
    '/index.html',
  ])('%s no se responde con el shell', (ruta) => {
    expect(esNavegacionDeLaApp(local(ruta), ORIGEN)).toBe(false);
  });

  it('nunca para Supabase ni otros orígenes', () => {
    expect(esNavegacionDeLaApp(u('https://x.supabase.co/'), ORIGEN)).toBe(false);
    expect(esNavegacionDeLaApp(u('https://example.com/panel/hoy'), ORIGEN)).toBe(false);
  });
});

describe('esAssetConHash', () => {
  it('solo /assets/ del propio origen', () => {
    expect(esAssetConHash(local('/assets/index-abc123.js'), ORIGEN)).toBe(true);
    expect(esAssetConHash(local('/assets/dm-sans-latin-wght-normal-x.woff2'), ORIGEN)).toBe(true);
    expect(esAssetConHash(local('/icons/icono-192.png'), ORIGEN)).toBe(false);
    expect(esAssetConHash(local('/panel/assets/x.js'), ORIGEN)).toBe(false);
    expect(esAssetConHash(u('https://example.com/assets/x.js'), ORIGEN)).toBe(false);
    expect(esAssetConHash(u('https://x.supabase.co/assets/x.js'), ORIGEN)).toBe(false);
  });

  it('los chunks diferidos del panel, del admin y el compartido ui-* se cachean al pedirse (fuera del precache, N-15, N-17)', () => {
    expect(esAssetConHash(local('/assets/PanelProfesional-df3jcsSI.js'), ORIGEN)).toBe(true);
    expect(esAssetConHash(local('/assets/PanelProfesional-CVk-G-7V.css'), ORIGEN)).toBe(true);
    expect(esAssetConHash(local('/assets/PanelAdmin-CasZHqep.js'), ORIGEN)).toBe(true);
    expect(esAssetConHash(local('/assets/PanelAdmin-BVO4da_-.css'), ORIGEN)).toBe(true);
    expect(esAssetConHash(local('/assets/ui-BG_UKhOg.js'), ORIGEN)).toBe(true);
    expect(esAssetConHash(local('/assets/ui-BT0H-i3I.css'), ORIGEN)).toBe(true);
  });
});

describe('sinManifest', () => {
  it('saca el manifest con y sin "/" inicial, en strings y en objetos', () => {
    const entradas = ['index.html', 'manifest.webmanifest', '/manifest.webmanifest', 'assets/a.js'];
    expect(sinManifest(entradas)).toEqual(['index.html', 'assets/a.js']);
    const objetos = [
      { url: 'index.html', revision: '1' },
      { url: 'manifest.webmanifest', revision: '2' },
      { url: '/manifest.webmanifest', revision: '3' },
      { url: 'offline.html', revision: '4' },
    ];
    expect(sinManifest(objetos)).toEqual([
      { url: 'index.html', revision: '1' },
      { url: 'offline.html', revision: '4' },
    ]);
  });

  it('no saca archivos con nombres parecidos', () => {
    expect(sinManifest(['assets/manifest.webmanifest.js', 'manifest.webmanifest.bak'])).toEqual([
      'assets/manifest.webmanifest.js',
      'manifest.webmanifest.bak',
    ]);
  });

  it('no muta la lista original', () => {
    const entradas = ['manifest.webmanifest', 'index.html'];
    sinManifest(entradas);
    expect(entradas).toHaveLength(2);
  });
});

describe('esPedidoDeActivar', () => {
  it('solo {type: "SKIP_WAITING"}', () => {
    expect(esPedidoDeActivar({ type: 'SKIP_WAITING' })).toBe(true);
    expect(esPedidoDeActivar({ type: 'SKIP_WAITING', extra: 1 })).toBe(true);
  });

  it.each([
    ['string', 'SKIP_WAITING'],
    ['null', null],
    ['undefined', undefined],
    ['otro tipo', { type: 'OTRO' }],
    ['minúsculas', { type: 'skip_waiting' }],
    ['sin type', { tipo: 'SKIP_WAITING' }],
    ['array', ['SKIP_WAITING']],
    ['número', 1],
  ])('rechaza %s', (_caso, dato) => {
    expect(esPedidoDeActivar(dato)).toBe(false);
  });
});

describe('constantes', () => {
  it('shell y página offline', () => {
    expect(SHELL).toBe('/index.html');
    expect(PAGINA_OFFLINE).toBe('/offline.html');
  });
});
