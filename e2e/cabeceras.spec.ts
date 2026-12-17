import { readFileSync } from 'node:fs';
import { test, expect } from '@playwright/test';
import { cabecerasGlobales, leerCabeceras } from '../scripts/cabeceras';
import { leerViolacionesCsp, registrarViolacionesCsp } from './csp';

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
