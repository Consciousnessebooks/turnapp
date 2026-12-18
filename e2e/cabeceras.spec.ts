import { readFileSync } from 'node:fs';
import { test, expect } from '@playwright/test';
import { cabecerasGlobales, leerCabeceras } from '../scripts/cabeceras';
import { leerViolacionesCsp, registrarViolacionesCsp } from './csp';
import { URL_PANEL } from './servidores';

// `vite preview` sirve las cabeceras de la regla `/*` de public/_headers (vite.config.ts).
// Acá se comprueba que el navegador las recibe y que la app no viola la CSP real.

const GLOBALES = cabecerasGlobales(
  leerCabeceras(readFileSync(new URL('../public/_headers', import.meta.url), 'utf8')),
);
const CSP = GLOBALES['Content-Security-Policy'] ?? '';

test('la respuesta de / trae la CSP de public/_headers y los headers de seguridad', async ({
  request,
}) => {
  expect(CSP).not.toBe('');
  const respuesta = await request.get('/');
  expect(respuesta.status()).toBe(200);
  const headers = respuesta.headers();
  expect(headers['content-security-policy']).toBe(CSP);
  expect(headers['x-content-type-options']).toBe('nosniff');
  expect(headers['x-frame-options']).toBe(GLOBALES['X-Frame-Options']);
  expect(headers['content-type']).toMatch(/^text\/html/);
});

test('el JS de /assets/ se sirve con content-type de JavaScript', async ({ page, request }) => {
  await page.goto('/');
  const src = await page
    .locator('script[type="module"][src^="/assets/"]')
    .first()
    .getAttribute('src');
  expect(src, 'script de /assets/ en el index').toBeTruthy();
  const respuesta = await request.get(src ?? '');
  expect(respuesta.status()).toBe(200);
  expect(respuesta.headers()['content-type']).toMatch(/^(text|application)\/javascript/);
  expect(respuesta.headers()['x-content-type-options']).toBe('nosniff');
});

test('la landing y el login no disparan violaciones de CSP', async ({ page }) => {
  await registrarViolacionesCsp(page);
  await page.route('**/*.supabase.co/**', (ruta) => ruta.abort());
  await page.goto('/');
  await expect(page.getByRole('heading', { level: 1 })).toContainText('Tu agenda clínica');
  expect(await leerViolacionesCsp(page), 'violaciones en la landing').toEqual([]);

  await page.getByRole('link', { name: 'Ingresar', exact: true }).first().click();
  await expect(page).toHaveURL('/ingresar');
  await expect(page.getByLabel('Email')).toBeVisible();
  expect(await leerViolacionesCsp(page), 'violaciones en el login').toEqual([]);
});

test('el registro de violaciones detecta una violación real (control del propio test)', async ({
  page,
}) => {
  await registrarViolacionesCsp(page);
  await page.goto('/');
  await expect(page.getByRole('heading', { level: 1 })).toContainText('Tu agenda clínica');
  // Un script en línea viola `script-src 'self'`: si el registro no lo ve, los otros tests
  // pasarían aunque la CSP estuviera rota.
  await page.evaluate(() => {
    const script = document.createElement('script');
    script.textContent = 'window.__noDeberiaCorrer = true;';
    document.body.appendChild(script);
  });
  await expect.poll(async () => (await leerViolacionesCsp(page)).length).toBeGreaterThan(0);
  expect(
    await page.evaluate(() => 'noDeberiaCorrer' in window || '__noDeberiaCorrer' in window),
  ).toBe(false);
});

test("los dos previews sirven style-src 'self' sin 'unsafe-inline' (N-17)", async ({ request }) => {
  for (const base of ['', URL_PANEL]) {
    const respuesta = await request.get(`${base}/panel/hoy`);
    expect(respuesta.status()).toBe(200);
    const csp = respuesta.headers()['content-security-policy'] ?? '';
    expect(csp, `CSP de ${base || 'el preview principal'}`).toBe(CSP);
    expect(csp).toMatch(/(^|;)\s*style-src 'self'\s*(;|$)/);
    expect(csp).not.toMatch(/unsafe-inline|unsafe-hashes|'nonce-|'sha(256|384|512)-/i);
  }
});

test('la CSP bloquea estilos en línea y deja los de CSSOM (control de N-17)', async ({ page }) => {
  await registrarViolacionesCsp(page);
  await page.goto('/');
  await expect(page.getByRole('heading', { level: 1 })).toContainText('Tu agenda clínica');
  const resultado = await page.evaluate(() => {
    // CSSOM (lo que usa React con style={...}): la CSP no lo regula.
    const cssom = document.createElement('div');
    document.body.appendChild(cssom);
    cssom.style.setProperty('margin-left', '7px');
    const conCssom = getComputedStyle(cssom).marginLeft;
    // Un <style> y un atributo style puesto como texto: bloqueados por style-src 'self'.
    const hoja = document.createElement('style');
    hoja.textContent = '#prueba-csp { margin-left: 9px; }';
    document.head.appendChild(hoja);
    const bloque = document.createElement('div');
    bloque.id = 'prueba-csp';
    document.body.appendChild(bloque);
    const atributo = document.createElement('div');
    atributo.setAttribute('style', 'margin-left: 11px');
    document.body.appendChild(atributo);
    return {
      conCssom,
      conStyle: getComputedStyle(bloque).marginLeft,
      conAtributo: getComputedStyle(atributo).marginLeft,
    };
  });
  expect(resultado).toEqual({ conCssom: '7px', conStyle: '0px', conAtributo: '0px' });
  await expect
    .poll(async () => (await leerViolacionesCsp(page)).map((v) => v.split(' ')[0]).sort())
    .toEqual(['style-src-attr', 'style-src-elem']);
});
