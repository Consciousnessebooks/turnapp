import type { Page } from '@playwright/test';
import { test, expect } from './vigilancia';

// Rutas de §7.1 contra `vite preview` sin variables de Supabase (no hay sesión posible): el
// SPA rewrite sirve todas, las privadas mandan a /ingresar y las pantallas que puede ver otra
// persona tienen título neutro. Vigilancia de consola y CSP automática (./vigilancia).

const RUTAS_DE_LA_APP = [
  '/',
  '/inicio',
  '/inicio?fuente=pwa',
  '/ingresar',
  '/auth/callback',
  '/auth/nueva-clave',
  '/panel',
  '/panel/hoy',
  '/panel/agenda',
  '/panel/no-existe',
  '/admin',
  '/admin/profesionales',
  '/p',
  '/legal/terminos',
  '/legal/privacidad',
  '/no-existe',
  '/una/ruta/profunda',
];

async function sinScrollHorizontal(page: Page) {
  const desborde = await page.evaluate(
    () => document.documentElement.scrollWidth > document.documentElement.clientWidth,
  );
  expect(desborde, 'scroll horizontal').toBe(false);
}

/** Texto ≥ 16 px y objetivos ≥ 48 px: pantallas que abre un paciente (§4.10). */
async function medidasDePortal(page: Page) {
  const tamanos = await page
    .locator('main p')
    .evaluateAll((ps) => ps.map((p) => parseFloat(getComputedStyle(p).fontSize)));
  expect(tamanos.length).toBeGreaterThan(0);
  for (const tamano of tamanos) expect(tamano).toBeGreaterThanOrEqual(16);
  for (const link of await page.getByRole('main').getByRole('link').all()) {
    const caja = await link.boundingBox();
    expect(caja?.height ?? 0, await link.innerText()).toBeGreaterThanOrEqual(48);
  }
}

test('el SPA rewrite sirve cada ruta de la app con 200, HTML y la CSP', async ({ request }) => {
  for (const ruta of RUTAS_DE_LA_APP) {
    const respuesta = await request.get(ruta);
    expect(respuesta.status(), ruta).toBe(200);
    expect(respuesta.headers()['content-type'], ruta).toMatch(/^text\/html/);
    expect(respuesta.headers()['content-security-policy'], ruta).toContain("script-src 'self'");
    expect(await respuesta.text(), ruta).toContain('<div id="root"></div>');
  }
});

test('/inicio sin sesión: "¿Sos paciente?" y "Soy profesional: ingresar", título neutro', async ({
  page,
}) => {
  await page.goto('/inicio?fuente=pwa');
  await expect(page.getByRole('heading', { level: 1, name: '¿Sos paciente?' })).toBeVisible();
  await expect(page.getByText('Abrí el link que te mandó tu profesional.')).toBeVisible();
  await expect(page).toHaveTitle('TURNAPP');
  // Nunca muestra la landing.
  await expect(page.getByText(/piloto automático/)).toHaveCount(0);
  await medidasDePortal(page);
  await sinScrollHorizontal(page);
  await page.getByRole('link', { name: 'Soy profesional: ingresar' }).click();
  await expect(page).toHaveURL('/ingresar');
  await expect(page.getByRole('heading', { level: 1, name: 'Ingresar' })).toBeVisible();
});

for (const ruta of [
  '/panel',
  '/panel/hoy',
  '/panel/agenda',
  '/panel/no-existe',
  '/admin',
  '/admin/profesionales',
]) {
  test(`${ruta} sin sesión redirige a /ingresar`, async ({ page }) => {
    await page.goto(ruta);
    await expect(page).toHaveURL('/ingresar');
    await expect(page.getByRole('heading', { level: 1, name: 'Ingresar' })).toBeVisible();
    await expect(page).toHaveTitle('Ingresar · TURNAPP');
  });
}

for (const ruta of ['/panel/hoy', '/admin/profesionales']) {
  test(`${ruta} sin sesión no baja el código del panel ni del admin`, async ({ page }) => {
    const pedidos: string[] = [];
    page.on('request', (pedido) => {
      const tipo = pedido.resourceType();
      if (tipo === 'script' || tipo === 'stylesheet') pedidos.push(new URL(pedido.url()).pathname);
    });
    await page.goto('/');
    await expect(page.getByRole('heading', { level: 1 })).toContainText('Tu agenda clínica');
    const deLaLanding = new Set(pedidos);
    await page.goto(ruta);
    await expect(page).toHaveURL('/ingresar');
    await expect(page.getByRole('heading', { level: 1, name: 'Ingresar' })).toBeVisible();
    // El panel, el admin y lo que comparten solo ellos (ui-*) son chunks aparte: sin rol no se piden.
    expect(pedidos.filter((s) => /\/assets\/(PanelProfesional|PanelAdmin|ui)-/i.test(s))).toEqual(
      [],
    );
    expect(new Set(pedidos)).toEqual(deLaLanding);
  });
}

for (const ruta of ['/p', '/p?t=un-token-cualquiera']) {
  test(`${ruta} muestra "Este link ya no funciona" con título neutro`, async ({ page }) => {
    await page.goto(ruta);
    await expect(
      page.getByRole('heading', { level: 1, name: 'Este link ya no funciona' }),
    ).toBeVisible();
    await expect(page.getByText('Pedile uno nuevo a tu profesional.')).toBeVisible();
    await expect(page).toHaveTitle('TURNAPP');
    // Sin accesos a otras partes: el paciente no ve el login ni la landing.
    await expect(page.getByRole('link')).toHaveCount(0);
    await medidasDePortal(page);
    await sinScrollHorizontal(page);
  });
}

test('/auth/callback sin datos: "Este link ya no funciona" y lleva a /ingresar', async ({
  page,
}) => {
  await page.goto('/auth/callback');
  await expect(
    page.getByRole('heading', { level: 1, name: 'Este link ya no funciona' }),
  ).toBeVisible();
  await expect(page).toHaveTitle('TURNAPP');
  await page.getByRole('link', { name: 'Ingresar' }).click();
  await expect(page).toHaveURL('/ingresar');
});

for (const [ruta, titulo] of [
  ['/legal/terminos', 'Términos y condiciones'],
  ['/legal/privacidad', 'Política de privacidad'],
] as const) {
  test(`${ruta} abre directo`, async ({ page }) => {
    await page.goto(ruta);
    await expect(page.getByRole('heading', { level: 1, name: titulo })).toBeVisible();
    await expect(page).toHaveTitle(`${titulo} · TURNAPP`);
    await sinScrollHorizontal(page);
  });
}

for (const ruta of ['/no-existe', '/una/ruta/profunda', '/p/abc']) {
  test(`${ruta}: "Esta página no existe" con título neutro y salida a /inicio`, async ({
    page,
  }) => {
    await page.goto(ruta);
    await expect(
      page.getByRole('heading', { level: 1, name: 'Esta página no existe' }),
    ).toBeVisible();
    await expect(page).toHaveTitle('TURNAPP');
    await sinScrollHorizontal(page);
    await page.getByRole('link', { name: 'Ir a TURNAPP' }).click();
    await expect(page).toHaveURL('/inicio');
    await expect(page.getByRole('heading', { level: 1, name: '¿Sos paciente?' })).toBeVisible();
  });
}

test('el banner de versión nueva no aparece sin actualización', async ({ page }) => {
  await page.goto('/inicio');
  await expect(page.getByRole('heading', { level: 1, name: '¿Sos paciente?' })).toBeVisible();
  await expect(page.getByText('Hay una versión nueva')).toHaveCount(0);
  await expect(page.getByRole('button', { name: 'Actualizar' })).toHaveCount(0);
});
