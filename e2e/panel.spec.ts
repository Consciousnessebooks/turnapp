import type { Page, Request } from '@playwright/test';
import { test, expect } from './vigilancia';
import { URL_PANEL } from './servidores';
import {
  AHORA,
  CLAVE_SESION,
  COLUMNAS,
  PROFESIONAL,
  SUPABASE_PANEL,
  sesionFalsa,
} from './fixtures/panel';

// Panel del profesional (1b-3b, N-16) contra el build CON variables de Supabase (puerto 4174) y
// una sesión inyectada en localStorage. Cada pedido a Supabase se responde con fixtures o se
// aborta y hace fallar el test (e2e/vigilancia.ts): ninguno sale a la red real. Sin service worker
// (un pedido hecho por el SW no pasaría por page.route). Corre en 360 y 1280 px; la vigilancia
// automática falla ante errores o warnings de consola y violaciones de CSP.

test.use({ baseURL: URL_PANEL, serviceWorkers: 'block', supabaseFalso: SUPABASE_PANEL });

const SECCIONES = [
  { tab: 'hoy', titulo: 'Buen día', texto: 'García, Ana' },
  { tab: 'agenda', titulo: 'Agenda', texto: 'martes 15 de diciembre · 2 turnos' },
  { tab: 'pacientes', titulo: 'Pacientes', texto: '3 pacientes' },
  { tab: 'alertas', titulo: 'Alertas', texto: 'No tenés alertas' },
  { tab: 'configuracion', titulo: 'Configuración', texto: 'Volver al panel' },
] as const;

/**
 * Nombre accesible de una StatCard. Chromium lo arma como "Turnos hoy : 2" (con espacio antes de
 * los dos puntos, porque el separador es otro elemento) y Intl separa "$" con espacio duro.
 */
function tarjeta(etiqueta: string, valor: string): RegExp {
  const escapar = (t: string) => t.replace(/[.*+?^${}()|[\]\\]/g, '\\$&').replace(/ /g, '\\s');
  return new RegExp(`^${escapar(etiqueta)}\\s?:\\s${escapar(valor)}$`);
}

/** Pedidos a Supabase que hizo la página (todos quedan respondidos por el fixture o abortados). */
function registrarPedidos(page: Page): Request[] {
  const pedidos: Request[] = [];
  page.on('request', (pedido) => {
    if (/supabase\.(co|in)/.test(pedido.url())) pedidos.push(pedido);
  });
  return pedidos;
}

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

async function sinDesborde(page: Page) {
  const medidas = await page.evaluate(() => {
    const limite = document.documentElement.clientWidth;
    const afuera = [
      ...document.querySelectorAll(
        'h1, h2, p, a, button, input, select, label, li, span, [role="tab"], [role="tablist"], header, nav',
      ),
    ]
      .filter((el) => {
        const caja = el.getBoundingClientRect();
        return caja.width > 0 && caja.height > 0 && (caja.left < -0.5 || caja.right > limite + 0.5);
      })
      .map(
        (el) =>
          `${el.tagName.toLowerCase()}${el.getAttribute('role') ? `[${el.getAttribute('role') ?? ''}]` : ''}: ${(el.textContent || '').trim().slice(0, 40)} (${String(Math.round(el.getBoundingClientRect().left))}–${String(Math.round(el.getBoundingClientRect().right))})`,
      );
    return {
      scrollWidth: document.documentElement.scrollWidth,
      bodyScrollWidth: document.body.scrollWidth,
      clientWidth: limite,
      afuera,
    };
  });
  expect(medidas.afuera, 'elementos fuera de pantalla').toEqual([]);
  expect(medidas.scrollWidth, 'scroll horizontal del documento').toBeLessThanOrEqual(
    medidas.clientWidth,
  );
  expect(medidas.bodyScrollWidth, 'scroll horizontal del body').toBeLessThanOrEqual(
    medidas.clientWidth,
  );
}

for (const { tab, titulo, texto } of SECCIONES) {
  test(`/panel/${tab}: abre con sesión y datos ficticios, sin desborde ni errores`, async ({
    page,
  }) => {
    await abrir(page, `/panel/${tab}`);
    await expect(page.getByRole('heading', { level: 1, name: titulo })).toBeVisible();
    await expect(page.getByRole('main')).toContainText(texto);
    await expect(page).toHaveTitle('Panel · TURNAPP');
    await sinDesborde(page);
  });
}

test('recorre las 5 secciones con las pestañas y la cabecera; la URL sigue a la pestaña', async ({
  page,
}) => {
  await abrir(page, '/panel/hoy');
  await expect(page.getByRole('heading', { level: 1, name: 'Buen día' })).toBeVisible();
  for (const { tab, titulo } of SECCIONES.slice(1, 4)) {
    await page.getByRole('tab', { name: titulo }).click();
    await expect(page).toHaveURL(`${URL_PANEL}/panel/${tab}`);
    await expect(page.getByRole('heading', { level: 1, name: titulo })).toBeVisible();
    await expect(page.getByRole('tab', { name: titulo })).toHaveAttribute('aria-selected', 'true');
  }
  await page.getByRole('link', { name: 'Configuración' }).click();
  await expect(page).toHaveURL(`${URL_PANEL}/panel/configuracion`);
  await expect(page.getByRole('tablist')).toHaveCount(0);
  await page.getByRole('link', { name: 'Volver al panel' }).click();
  await expect(page).toHaveURL(`${URL_PANEL}/panel/hoy`);
  await expect(page.getByRole('heading', { level: 1, name: 'Buen día' })).toBeVisible();
});

test('Hoy: tarjetas sin cancelados y drilldown en un diálogo que cierra con Escape', async ({
  page,
}) => {
  await abrir(page, '/panel/hoy');
  await expect(page.getByRole('button', { name: tarjeta('Turnos hoy', '2') })).toBeVisible();
  await expect(page.getByRole('button', { name: tarjeta('Pacientes activos', '2') })).toBeVisible();
  // 8.500 + 125.000 + 8.500 (el cancelado de 9.000 no suma).
  await expect(
    page.getByRole('button', { name: tarjeta('Total del mes', '$ 142.000') }),
  ).toBeVisible();
  await expect(page.getByRole('button', { name: tarjeta('Cancelados', '1') })).toBeVisible();
  await expect(page.getByRole('main').getByRole('listitem')).toHaveCount(2);

  const cancelados = page.getByRole('button', { name: tarjeta('Cancelados', '1') });
  await cancelados.click();
  const dialogo = page.getByRole('dialog', { name: 'Cancelados (1)' });
  await expect(dialogo).toBeVisible();
  await expect(dialogo).toContainText('Pérez, Carlos');
  await expect(dialogo).toContainText('martes 15 de diciembre, 09:00');
  await sinDesborde(page);
  await page.keyboard.press('Escape');
  await expect(dialogo).toHaveCount(0);
  await expect(cancelados).toBeFocused();
});

test('Agenda: semana siguiente y anterior piden el rango nuevo de la semana', async ({ page }) => {
  const pedidos = registrarPedidos(page);
  await abrir(page, '/panel/agenda');
  await expect(page.getByRole('heading', { level: 2 })).toHaveText(
    'martes 15 de diciembre · 2 turnos',
  );
  await expect(
    page.getByRole('button', { name: 'martes 15 de diciembre, hoy, con turnos' }),
  ).toHaveAttribute('aria-pressed', 'true');

  const siguiente = page.waitForRequest(
    (r) => r.url().includes('/rest/v1/turnos') && r.url().includes('fecha=gte.2026-12-21'),
  );
  await page.getByRole('button', { name: 'Semana siguiente' }).click();
  const url = new URL((await siguiente).url());
  expect(url.searchParams.getAll('fecha')).toEqual(['gte.2026-12-21', 'lte.2026-12-27']);
  // El fixture devuelve el mes completo: igual se muestra solo el día elegido.
  await expect(page.getByRole('heading', { level: 2 })).toHaveText(
    'lunes 21 de diciembre · 0 turnos',
  );
  await expect(page.getByText('Sin turnos este día')).toBeVisible();

  const anterior = page.waitForRequest(
    (r) => r.url().includes('/rest/v1/turnos') && r.url().includes('fecha=gte.2026-12-07'),
  );
  await page.getByRole('button', { name: 'Semana anterior' }).click();
  await page.getByRole('button', { name: 'Semana anterior' }).click();
  await anterior;
  await page.getByRole('button', { name: 'martes 8 de diciembre, con turnos' }).click();
  await expect(page.getByRole('heading', { level: 2 })).toHaveText(
    'martes 8 de diciembre · 1 turno',
  );
  expect(pedidos.every((p) => p.method() === 'GET' || p.method() === 'OPTIONS')).toBe(true);
});

test('Pacientes: busca sin acentos, filtra por "Sesiones por mes" y muestra Tutor y De baja', async ({
  page,
}) => {
  await abrir(page, '/panel/pacientes');
  await expect(page.getByRole('main').getByRole('status')).toHaveText('3 pacientes');
  await expect(page.getByText('Tutor', { exact: true })).toBeVisible();
  await expect(page.getByText('De baja', { exact: true })).toBeVisible();
  await page.getByRole('searchbox', { name: 'Buscar por apellido' }).fill('PEREZ');
  await expect(page.getByRole('main').getByRole('status')).toHaveText('1 paciente');
  await expect(page.getByRole('main').getByRole('listitem')).toContainText('Pérez, Carlos');
  await page.getByRole('searchbox', { name: 'Buscar por apellido' }).fill('');
  await page
    .getByRole('combobox', { name: 'Sesiones por mes' })
    .selectOption({ label: '2 por mes' });
  await expect(page.getByRole('main').getByRole('status')).toHaveText('1 paciente');
  await page.getByRole('combobox', { name: 'Sesiones por mes' }).selectOption({
    label: 'Cada 12 semanas',
  });
  await expect(page.getByText('Ningún paciente coincide con la búsqueda')).toBeVisible();
  await sinDesborde(page);
});

test('a Supabase solo van lecturas de las columnas permitidas, filtradas por el profesional', async ({
  page,
}) => {
  const pedidos = registrarPedidos(page);
  await abrir(page, '/panel/agenda');
  await expect(page.getByRole('heading', { level: 2 })).toHaveText(
    'martes 15 de diciembre · 2 turnos',
  );
  const datos = pedidos.filter((p) => p.method() === 'GET');
  const rutas = datos.map((p) => new URL(p.url()).pathname);
  expect(new Set(rutas)).toEqual(
    new Set([
      '/rest/v1/super_admin',
      '/rest/v1/profesionales',
      '/rest/v1/pacientes',
      '/rest/v1/turnos',
    ]),
  );
  for (const pedido of datos) {
    const url = new URL(pedido.url());
    expect(url.origin).toBe('https://hszobstcatbyzijbdnpv.supabase.co');
    const tabla = url.pathname.replace('/rest/v1/', '');
    if (tabla === 'pacientes' || tabla === 'turnos') {
      expect(url.searchParams.get('select'), tabla).toBe(COLUMNAS[tabla]);
      expect(url.searchParams.get('profesional_id'), tabla).toBe(`eq.${PROFESIONAL}`);
    }
    expect(url.search).not.toMatch(/nota|token|suscrip/i);
  }
  // Mes en curso y semana actual.
  const rangos = datos
    .filter((p) => p.url().includes('/rest/v1/turnos'))
    .map((p) => new URL(p.url()).searchParams.getAll('fecha'));
  expect(rangos).toEqual([
    ['gte.2026-12-01', 'lte.2026-12-31'],
    ['gte.2026-12-14', 'lte.2026-12-20'],
  ]);
});

test.describe('zoom al 200 % en 360 px', () => {
  // Como e2e/zoom.spec.ts: 180 px de ancho CSS con densidad 2 (WCAG 1.4.10 Reflow).
  test.use({ viewport: { width: 180, height: 400 }, deviceScaleFactor: 2 });

  for (const { tab, titulo } of SECCIONES) {
    test(`/panel/${tab} sin scroll horizontal ni contenido fuera de pantalla`, async ({ page }) => {
      await abrir(page, `/panel/${tab}`);
      await expect(page.getByRole('heading', { level: 1, name: titulo })).toBeVisible();
      expect(await page.evaluate(() => window.innerWidth)).toBe(180);
      await sinDesborde(page);
    });
  }

  test('diálogo de pacientes activos sin desborde', async ({ page }) => {
    await abrir(page, '/panel/hoy');
    await page.getByRole('button', { name: tarjeta('Pacientes activos', '2') }).click();
    await expect(page.getByRole('dialog')).toBeVisible();
    await sinDesborde(page);
  });
});
