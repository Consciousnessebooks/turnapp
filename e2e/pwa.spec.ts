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

/**
 * Nombres de los chunks diferidos del panel, del admin y de lo que comparten solo ellos (`ui-*`,
 * pestañas y modal), leídos de la entrada real (`assets/<nombre>` en el mapa de dependencias).
 */
async function chunksDiferidos(page: Page): Promise<string[]> {
  return page.evaluate(async () => {
    const src = document.querySelector<HTMLScriptElement>('script[type="module"][src]')?.src ?? '';
    const codigo = await (await fetch(src)).text();
    const nombres = (
      codigo.match(/assets\/(PanelProfesional|PanelAdmin|ui)-[\w-]+\.(js|css)/g) ?? []
    ).map((n) => n.replace('assets/', ''));
    return [...new Set(nombres)].sort();
  });
}

test('el precache tiene solo el shell: ni el panel, ni el admin, ni lo que comparten (N-15, N-17)', async ({
  page,
}) => {
  await cargarControlada(page);
  const diferidos = await chunksDiferidos(page);
  // Control: la entrada referencia los chunks del panel, del admin y el compartido (js y css).
  for (const patron of [
    /^PanelProfesional-[\w-]+\.js$/,
    /^PanelProfesional-[\w-]+\.css$/,
    /^PanelAdmin-[\w-]+\.js$/,
    /^PanelAdmin-[\w-]+\.css$/,
    /^ui-[\w-]+\.js$/,
    /^ui-[\w-]+\.css$/,
  ]) {
    expect(
      diferidos.some((n) => patron.test(n)),
      `${patron.source} referenciado por la entrada`,
    ).toBe(true);
  }

  const precache = await page.evaluate(async () => {
    const rutas: string[] = [];
    for (const nombre of await caches.keys()) {
      if (!nombre.startsWith('workbox-precache')) continue;
      const cache = await caches.open(nombre);
      for (const pedido of await cache.keys()) rutas.push(new URL(pedido.url).pathname);
    }
    return rutas.sort();
  });
  expect(
    precache.filter((r) => /\/assets\/(PanelProfesional|PanelAdmin|ui|Vitrina)-/.test(r)),
  ).toEqual([]);
  // Ninguno de los diferidos que referencia la entrada, por nombre exacto.
  expect(precache.filter((r) => diferidos.includes(r.replace('/assets/', '')))).toEqual([]);
  // Lo que sí necesitan /, /inicio y /p sin conexión.
  for (const patron of [
    /^\/index\.html$/,
    /^\/offline\.html$/,
    /^\/offline\.css$/,
    /^\/assets\/index-[\w-]+\.js$/,
    /^\/assets\/index-[\w-]+\.css$/,
    /^\/assets\/supabase-[\w-]+\.js$/,
    /^\/assets\/workbox-window[\w.-]*\.js$/,
  ]) {
    expect(
      precache.some((r) => patron.test(r)),
      `${patron.source} en el precache`,
    ).toBe(true);
  }
  expect(precache).not.toContain('/manifest.webmanifest');
});

test('un chunk del panel pedido con red queda en caché y sirve sin conexión', async ({
  page,
  context,
}) => {
  await cargarControlada(page);
  const chunk = (await chunksDiferidos(page)).find((n) => n.startsWith('PanelProfesional-'));
  expect(chunk).toBeTruthy();
  const url = `/assets/${chunk ?? ''}`;
  const pedir = (ruta: string) =>
    page.evaluate(async (r) => {
      try {
        const respuesta = await fetch(r);
        return respuesta.ok ? (await respuesta.text()).length : -respuesta.status;
      } catch {
        return -1;
      }
    }, ruta);

  // Sin pedirlo antes, sin red no está (no viene en el precache).
  await context.setOffline(true);
  expect(await pedir(url)).toBeLessThan(0);
  // Con red se baja y el SW lo guarda (CacheFirst de /assets/ con hash)...
  await context.setOffline(false);
  const largo = await pedir(url);
  expect(largo).toBeGreaterThan(0);
  // ...y sin red sale de la caché de runtime, no del precache.
  await context.setOffline(true);
  expect(await pedir(url)).toBe(largo);
  const enRuntime = await page.evaluate(
    async (r) => (await (await caches.open('turnapp-assets-v1')).match(r)) !== undefined,
    url,
  );
  expect(enRuntime).toBe(true);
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

test('sin conexión y sin la caché de runtime, /, /inicio y /p salen solo del precache', async ({
  page,
  context,
}) => {
  await registrarViolacionesCsp(page);
  await cargarControlada(page);
  // Lo que se guardó al navegar (CacheFirst de /assets/) se borra: solo queda el precache.
  // (Puede no existir todavía: lo que se pide al cargar ya sale del precache.)
  await page.evaluate(() => caches.delete('turnapp-assets-v1'));
  expect(await page.evaluate(() => caches.has('turnapp-assets-v1'))).toBe(false);

  const fallidos: string[] = [];
  const deAssets: string[] = [];
  page.on('requestfailed', (pedido) => {
    fallidos.push(`${pedido.url()} (${pedido.failure()?.errorText ?? ''})`);
  });
  page.on('request', (pedido) => {
    const { pathname } = new URL(pedido.url());
    if (pathname.startsWith('/assets/')) deAssets.push(pathname);
  });
  const problemas = vigilarConsola(page);
  await context.setOffline(true);

  await page.goto('/');
  await expect(page.getByRole('heading', { level: 1 })).toContainText('Tu agenda clínica');
  await page.goto('/inicio?fuente=pwa');
  await expect(page.getByRole('heading', { level: 1, name: '¿Sos paciente?' })).toBeVisible();
  await page.goto('/p');
  await expect(
    page.getByRole('heading', { level: 1, name: 'Este link ya no funciona' }),
  ).toBeVisible();

  // Control: las pantallas sí pidieron archivos de /assets/ (los respondió el precache).
  expect(deAssets.length).toBeGreaterThan(0);
  expect(fallidos, 'pedidos fallidos sin conexión').toEqual([]);
  expect(problemas, 'errores o warnings en la consola').toEqual([]);
  expect(await leerViolacionesCsp(page)).toEqual([]);
  // Ningún chunk del panel, del admin ni ui-* hizo falta.
  expect(deAssets.filter((r) => /\/(PanelProfesional|PanelAdmin|ui)-/.test(r))).toEqual([]);
});
