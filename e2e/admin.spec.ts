import type { Page, Request } from '@playwright/test';
import { test, expect } from './vigilancia';
import { URL_PANEL } from './servidores';
import { sinDesborde } from './desborde';
import { sinViolacionesGraves } from './axe';
import { AHORA, CLAVE_SESION, USUARIO, sesionFalsa } from './fixtures/panel';
import { SUPABASE_ADMIN } from './fixtures/admin';

// Panel del Super Admin (1b-3c-1, N-17) contra el build CON variables de Supabase (puerto 4174)
// y una sesión inyectada cuyo usuario está en `super_admin`. Todo otro pedido a Supabase se
// aborta y hace fallar el test (e2e/vigilancia.ts), igual que errores o warnings de consola y
// violaciones de CSP. Corre en 360 y 1280 px.

test.use({ baseURL: URL_PANEL, serviceWorkers: 'block', supabaseFalso: SUPABASE_ADMIN });

const TITULO = 'Super Admin · TURNAPP';

const PESTANIAS = [
  {
    tab: 'profesionales',
    titulo: 'Profesionales',
    vacio: 'Todavía no hay profesionales para mostrar',
  },
  { tab: 'dashboard', titulo: 'Dashboard', vacio: 'Todavía no hay números para mostrar' },
  { tab: 'plataforma', titulo: 'Plataforma', vacio: 'Todavía no hay chequeos para mostrar' },
] as const;

async function abrir(page: Page, ruta: string) {
  await page.clock.setFixedTime(AHORA);
  await page.addInitScript(
    ([clave, sesion]) => {
      localStorage.setItem(clave, sesion);
    },
    [CLAVE_SESION, sesionFalsa()] as const,
  );
  await page.goto(ruta);
}

function registrarPedidos(page: Page): Request[] {
  const pedidos: Request[] = [];
  page.on('request', (pedido) => {
    if (/supabase\.(co|in)/.test(pedido.url())) pedidos.push(pedido);
  });
  return pedidos;
}

async function enPestania(page: Page, i: number) {
  const { tab, titulo, vacio } = PESTANIAS[i] ?? PESTANIAS[0];
  await expect(page).toHaveURL(`${URL_PANEL}/admin/${tab}`);
  await expect(page.getByRole('heading', { level: 1, name: titulo })).toBeVisible();
  await expect(page.getByRole('heading', { level: 1 })).toHaveCount(1);
  await expect(page.getByRole('tab', { name: titulo })).toHaveAttribute('aria-selected', 'true');
  await expect(page.getByRole('tabpanel')).toContainText(vacio);
  await expect(
    page.getByRole('tabpanel').getByRole('heading', { level: 2, name: vacio }),
  ).toBeVisible();
}

for (const [i, { tab, titulo }] of PESTANIAS.entries()) {
  test(`/admin/${tab}: estado vacío, título, sin desborde y sin violaciones graves de axe`, async ({
    page,
  }) => {
    await abrir(page, `/admin/${tab}`);
    await enPestania(page, i);
    await expect(page).toHaveTitle(TITULO);
    await expect(page.getByRole('banner')).toContainText('Super Admin');
    await expect(
      page.getByRole('navigation', { name: 'Panel' }).getByRole('tablist', {
        name: 'Secciones del Super Admin',
      }),
    ).toBeVisible();
    // Sin datos de ejemplo ni acciones deshabilitadas (regla 10, N-17).
    const main = page.getByRole('main');
    await expect(main.getByRole('button')).toHaveCount(0);
    await expect(main.getByRole('link')).toHaveCount(0);
    await expect(main.getByRole('table')).toHaveCount(0);
    await expect(page.locator('[disabled]')).toHaveCount(0);
    expect(await main.innerText()).not.toMatch(/demo|ejemplo|psicolog|starter|\$|@|\d{3,}/i);
    await sinDesborde(page);
    await sinViolacionesGraves(page, `/admin/${tab} (${titulo})`);
  });
}

for (const ruta of ['/admin', '/admin/no-existe', '/admin/Dashboard']) {
  test(`${ruta} lleva a /admin/profesionales`, async ({ page }) => {
    await abrir(page, ruta);
    await enPestania(page, 0);
    await expect(page).toHaveTitle(TITULO);
  });
}

test('las pestañas navegan por ruta con clic y la URL sigue a la pestaña', async ({ page }) => {
  await abrir(page, '/admin/profesionales');
  await enPestania(page, 0);
  await page.getByRole('tab', { name: 'Dashboard' }).click();
  await enPestania(page, 1);
  await page.getByRole('tab', { name: 'Plataforma' }).click();
  await enPestania(page, 2);
  await page.getByRole('tab', { name: 'Profesionales' }).click();
  await enPestania(page, 0);
  // Atrás del navegador vuelve a la pestaña anterior.
  await page.goBack();
  await enPestania(page, 2);
});

test('flechas, Home y End recorren las pestañas en círculo con el foco en la pestaña', async ({
  page,
}) => {
  await abrir(page, '/admin/profesionales');
  await enPestania(page, 0);
  await page.getByRole('tab', { name: 'Profesionales' }).focus();
  const pasos: [string, number][] = [
    ['ArrowRight', 1],
    ['ArrowRight', 2],
    ['ArrowRight', 0],
    ['ArrowLeft', 2],
    ['Home', 0],
    ['End', 2],
  ];
  for (const [tecla, i] of pasos) {
    await page.keyboard.press(tecla);
    await enPestania(page, i);
    await expect(page.getByRole('tab', { name: PESTANIAS[i]?.titulo })).toBeFocused();
  }
  // Tab sale de la lista de pestañas hacia el contenido (roving tabindex): no pasa por las otras.
  const enfocablesEnLista = await page.getByRole('tablist').locator('[tabindex="0"]').count();
  expect(enfocablesEnLista).toBe(1);
});

test('a Supabase solo va la lectura del rol en super_admin, filtrada por el usuario', async ({
  page,
}) => {
  const pedidos = registrarPedidos(page);
  await abrir(page, '/admin/profesionales');
  await enPestania(page, 0);
  for (const i of [1, 2]) {
    await page.getByRole('tab', { name: PESTANIAS[i]?.titulo }).click();
    await enPestania(page, i);
  }
  const lecturas = pedidos.filter((p) => p.method() !== 'OPTIONS');
  expect(lecturas.length).toBeGreaterThan(0);
  for (const pedido of lecturas) {
    const url = new URL(pedido.url());
    expect(pedido.method()).toBe('GET');
    expect(url.pathname).toBe('/rest/v1/super_admin');
    expect(url.searchParams.get('user_id')).toBe(`eq.${USUARIO}`);
  }
});

test.describe('con densidad 2 (pantallas de teléfono y notebook reales)', () => {
  test.use({ deviceScaleFactor: 2 });

  for (const [i, { tab }] of PESTANIAS.entries()) {
    test(`/admin/${tab} sin desborde; captura para revisión`, async ({ page }, info) => {
      await abrir(page, `/admin/${tab}`);
      await enPestania(page, i);
      expect(await page.evaluate(() => window.devicePixelRatio)).toBe(2);
      await sinDesborde(page);
      const ancho = page.viewportSize()?.width ?? 0;
      expect([360, 1280]).toContain(ancho);
      // docs/capturas/1b-3c/ se copia de acá.
      await page.screenshot({
        path: info.outputPath(`admin-${tab}-${String(ancho)}.png`),
        fullPage: true,
      });
    });
  }
});

test.describe('zoom al 200 % en 360 px', () => {
  // Como e2e/zoom.spec.ts: 180 px de ancho CSS con densidad 2 (WCAG 1.4.10 Reflow).
  test.use({ viewport: { width: 180, height: 400 }, deviceScaleFactor: 2 });

  for (const [i, { tab }] of PESTANIAS.entries()) {
    test(`/admin/${tab} sin scroll horizontal ni contenido fuera de pantalla`, async ({
      page,
    }, info) => {
      await abrir(page, `/admin/${tab}`);
      await enPestania(page, i);
      expect(await page.evaluate(() => [window.innerWidth, window.devicePixelRatio])).toEqual([
        180, 2,
      ]);
      await sinDesborde(page);
      await sinViolacionesGraves(page, `/admin/${tab} al 200 %`);
      // Captura para revisión humana (docs/capturas/1b-3c/ se copia de acá).
      await page.screenshot({
        path: info.outputPath(`admin-${tab}-zoom200-360.png`),
        fullPage: true,
      });
    });
  }
});
