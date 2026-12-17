import { test, expect, type Page } from '@playwright/test';
import { leerViolacionesCsp, registrarViolacionesCsp } from './csp';

// PWA de la Fase 1b-2 (ESPECIFICACION §7.2) contra `vite preview`. Cada test de Playwright usa
// un contexto nuevo: el service worker registrado acá no afecta a los otros specs.

const SUPABASE = 'https://hszobstcatbyzijbdnpv.supabase.co';

function vigilarConsola(page: Page): string[] {
  const problemas: string[] = [];
  page.on('pageerror', (err) => problemas.push(`pageerror: ${err.message}`));
  page.on('console', (msg) => {
    const tipo = msg.type();
    if (tipo === 'error' || tipo === 'warning') problemas.push(`console.${tipo}: ${msg.text()}`);
  });
  return problemas;
}

/** Carga la landing, espera al service worker y recarga para que controle la página. */
async function cargarControlada(page: Page): Promise<void> {
  await page.goto('/');
  await expect(page.getByRole('heading', { level: 1 })).toContainText('Tu agenda clínica');
  await page.evaluate(async () => {
    await navigator.serviceWorker.ready;
  });
  await page.reload();
  await expect(page.getByRole('heading', { level: 1 })).toContainText('Tu agenda clínica');
  await expect
    .poll(() => page.evaluate(() => navigator.serviceWorker.controller !== null))
    .toBe(true);
}

async function urlsEnCaches(page: Page): Promise<string[]> {
  return page.evaluate(async () => {
    const urls: string[] = [];
    for (const nombre of await caches.keys()) {
      urls.push(`cache:${nombre}`);
      const cache = await caches.open(nombre);
      for (const pedido of await cache.keys()) urls.push(pedido.url);
    }
    return urls;
  });
}

test('hay un solo manifest, el de vite-plugin-pwa, con su content-type', async ({
  page,
  request,
}) => {
  await page.goto('/');
  const links = page.locator('link[rel="manifest"]');
  await expect(links).toHaveCount(1);
  expect(await links.getAttribute('href')).toBe('/manifest.webmanifest');

  const respuesta = await request.get('/manifest.webmanifest');
  expect(respuesta.status()).toBe(200);
  expect(respuesta.headers()['content-type']).toMatch(/^application\/manifest\+json/);
  const manifest = (await respuesta.json()) as Record<string, unknown>;
  expect(manifest).toMatchObject({ id: '/', scope: '/', start_url: '/inicio?fuente=pwa' });

  // El manifest viejo no se publica: /manifest.json no debe ser un JSON de manifest.
  const viejo = await request.get('/manifest.json');
  expect(viejo.headers()['content-type'] ?? '').not.toMatch(/json/);
});

test('/sw.js se sirve como JavaScript con no-cache', async ({ request }) => {
  const respuesta = await request.get('/sw.js');
  expect(respuesta.status()).toBe(200);
  expect(respuesta.headers()['content-type']).toMatch(/^(text|application)\/javascript/);
  expect(respuesta.headers()['cache-control']).toBe('no-cache');
});

test('después de recargar, la página queda controlada por el service worker', async ({ page }) => {
  const problemas = vigilarConsola(page);
  await registrarViolacionesCsp(page);
  await cargarControlada(page);
  const sw = await page.evaluate(() => navigator.serviceWorker.controller?.scriptURL ?? '');
  expect(new URL(sw).pathname).toBe('/sw.js');
  expect(problemas).toEqual([]);
  expect(await leerViolacionesCsp(page)).toEqual([]);
});

test('el service worker no intercepta Supabase ni lo guarda en caché', async ({
  page,
  context,
}) => {
  const vistos: { url: string; delSw: boolean }[] = [];
  // A nivel contexto: ve tanto los pedidos de la página como los que haría el service worker.
  await context.route('**/*.supabase.co/**', async (ruta) => {
    vistos.push({ url: ruta.request().url(), delSw: ruta.request().serviceWorker() !== null });
    await ruta.abort();
  });
  await cargarControlada(page);

  const resultado = await page.evaluate(async (url) => {
    try {
      await fetch(url);
      return 'respondió';
    } catch {
      return 'falló';
    }
  }, `${SUPABASE}/rest/v1/x`);

  // Abortado en la red: si el service worker lo hubiera respondido (caché u offline), no fallaría.
  expect(resultado).toBe('falló');
  expect(vistos.map((v) => v.url)).toContain(`${SUPABASE}/rest/v1/x`);
  expect(
    vistos.filter((v) => v.delSw),
    'pedidos a Supabase hechos por el SW',
  ).toEqual([]);

  const urls = await urlsEnCaches(page);
  expect(urls.length).toBeGreaterThan(0);
  const nombresDeCache = urls.filter((u) => u.startsWith('cache:'));
  const pedidos = urls.filter((u) => !u.startsWith('cache:')).map((u) => new URL(u));
  // Ninguna caché propia para Supabase (una caché de runtime para la API se llamaría así).
  expect(nombresDeCache.filter((n) => n.toLowerCase().includes('supabase'))).toEqual([]);
  // Ninguna respuesta de un origen de Supabase (*.supabase.co / *.supabase.in) en caché...
  expect(
    pedidos.filter((u) => /(^|\.)supabase\.(co|in)$/i.test(u.hostname)).map((u) => u.href),
  ).toEqual([]);
  // ...y, más fuerte, nada de otro origen: el SW solo guarda archivos de la propia app.
  const origen = new URL(page.url()).origin;
  expect(pedidos.filter((u) => u.origin !== origen).map((u) => u.href)).toEqual([]);
  // Control: el chunk propio del cliente (/assets/supabase-*.js) sí se precachea, y es de la app.
  expect(pedidos.some((u) => /^\/assets\/supabase-[\w-]+\.js$/.test(u.pathname))).toBe(true);
});

test('sin conexión, una ruta de la app abre el shell', async ({ page, context }) => {
  await registrarViolacionesCsp(page);
  await cargarControlada(page);
  await context.setOffline(true);
  // Sin sesión, el shell resuelve la ruta privada con el router: termina en /ingresar.
  await page.goto('/panel/hoy');
  await expect(page).toHaveURL('/ingresar');
  await expect(page.getByRole('heading', { level: 1, name: 'Ingresar' })).toBeVisible();
  // Y una ruta pública que no se visitó también sale del shell en caché.
  await page.goto('/inicio?fuente=pwa');
  await expect(page.getByRole('heading', { level: 1, name: '¿Sos paciente?' })).toBeVisible();
  expect(await leerViolacionesCsp(page)).toEqual([]);
});

test('sin conexión y sin shell en caché, muestra la página "Sin conexión"', async ({
  page,
  context,
}) => {
  await registrarViolacionesCsp(page);
  await cargarControlada(page);
  const borradas = await page.evaluate(async () => {
    let total = 0;
    for (const nombre of await caches.keys()) {
      const cache = await caches.open(nombre);
      for (const pedido of await cache.keys()) {
        if (new URL(pedido.url).pathname === '/index.html') {
          await cache.delete(pedido);
          total++;
        }
      }
    }
    return total;
  });
  expect(borradas).toBe(1);

  await context.setOffline(true);
  await page.goto('/panel/hoy');
  await expect(page.getByRole('heading', { level: 1, name: 'Sin conexión' })).toBeVisible();
  const reintentar = page.getByRole('link', { name: 'Volver a intentar' });
  await expect(reintentar).toBeVisible();
  expect(await reintentar.getAttribute('href')).toBe('/');
  // El CSS de la página offline también sale del precache.
  const fondo = await page.evaluate(() => getComputedStyle(document.body).backgroundColor);
  expect(fondo).toBe('rgb(248, 250, 252)');
  expect(await leerViolacionesCsp(page)).toEqual([]);
});

test('es instalable según Chromium (CDP)', async ({ page, browserName }) => {
  // CDP solo existe en Chromium. Si se suma WebKit (v1.1), este test tiene que quedar fuera de
  // ese proyecto en playwright.config.ts (testIgnore), no saltearse.
  expect(browserName, 'Page.getInstallabilityErrors es una API de Chromium').toBe('chromium');
  await cargarControlada(page);
  const cdp = await page.context().newCDPSession(page);
  const { installabilityErrors } = (await cdp.send('Page.getInstallabilityErrors')) as {
    installabilityErrors: unknown[];
  };
  expect(installabilityErrors).toEqual([]);
  const manifest = (await cdp.send('Page.getAppManifest')) as {
    url: string;
    errors: unknown[];
  };
  expect(manifest.errors).toEqual([]);
  expect(new URL(manifest.url).pathname).toBe('/manifest.webmanifest');
});

test('/offline.html se ve sin errores de consola ni violaciones de CSP', async ({ page }) => {
  const problemas = vigilarConsola(page);
  await registrarViolacionesCsp(page);
  await page.goto('/offline.html');
  await expect(page.getByRole('heading', { level: 1, name: 'Sin conexión' })).toBeVisible();
  const boton = page.getByRole('link', { name: 'Volver a intentar' });
  const caja = await boton.boundingBox();
  expect(caja?.height ?? 0).toBeGreaterThanOrEqual(48);
  // Sin scroll horizontal en 360 px.
  const desborde = await page.evaluate(
    () => document.documentElement.scrollWidth > document.documentElement.clientWidth,
  );
  expect(desborde).toBe(false);
  expect(problemas).toEqual([]);
  expect(await leerViolacionesCsp(page)).toEqual([]);
});
