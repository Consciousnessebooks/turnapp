import type { BrowserContext, Page, Request } from '@playwright/test';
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

async function abrir(page: Page, ruta: string, reloj: 'fijo' | 'instalado' = 'fijo') {
  if (reloj === 'fijo') await page.clock.setFixedTime(AHORA);
  else await page.clock.install({ time: AHORA });
  await page.addInitScript(
    ([clave, sesion]) => {
      localStorage.setItem(clave, sesion);
    },
    [CLAVE_SESION, sesionFalsa()] as const,
  );
  await page.goto(ruta);
}

const ERROR_SIN_RED = 'console.error: Failed to load resource: net::ERR_INTERNET_DISCONNECTED';

/**
 * Corta la red del contexto. Playwright atiende `page.route` antes que la emulación offline, así
 * que el Supabase falso respondería igual: mientras dure el corte, los pedidos a Supabase se
 * abortan como sin internet. Chromium anota cada pedido abortado en la consola
 * (`ERROR_SIN_RED`); esos, y solo esos, los descuenta `volverLaRed` de la vigilancia, después de
 * comprobar que son exactamente tantos como los pedidos que cortó el test. Cualquier otro error o
 * warning sigue haciendo fallar el test.
 */
async function cortarRed(page: Page, context: BrowserContext, vigilancia: string[]) {
  let sinRed = true;
  let cortados = 0;
  await page.route(/supabase\.(co|in)/, async (ruta) => {
    if (!sinRed) {
      await ruta.fallback();
      return;
    }
    cortados += 1;
    await ruta.abort('internetdisconnected');
  });
  await context.setOffline(true);
  return {
    cortados: () => cortados,
    volverLaRed: async () => {
      sinRed = false;
      await context.setOffline(false);
      await expect.poll(() => vigilancia.filter((p) => p === ERROR_SIN_RED).length).toBe(cortados);
      expect(cortados, 'el test tiene que haber cortado algún pedido').toBeGreaterThan(0);
      for (let i = vigilancia.length - 1; i >= 0; i--) {
        if (vigilancia[i] === ERROR_SIN_RED) vigilancia.splice(i, 1);
      }
    },
  };
}

/**
 * postgrest-js reintenta los GET que fallan por red 3 veces (1 s, 2 s y 4 s) antes de devolver el
 * error. Con el reloj instalado, se adelanta de a 1 s hasta que aparece la alerta.
 */
async function esperarAlertaAdelantandoReloj(page: Page, texto: string) {
  await expect(async () => {
    await page.clock.runFor(1000);
    await expect(page.getByRole('alert')).toContainText(texto, { timeout: 100 });
  }).toPass({ timeout: 15_000 });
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
    page.getByRole('button', {
      name: 'mar 15, martes 15 de diciembre, hoy, con turnos',
      exact: true,
    }),
  ).toHaveAttribute('aria-pressed', 'true');
  await expect(page.getByText('14 al 20 de diciembre', { exact: true })).toBeVisible();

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
  await expect(page.getByText('21 al 27 de diciembre', { exact: true })).toBeVisible();
  await expect(page.getByRole('status').filter({ hasText: 'Semana del' })).toHaveText(
    'Semana del 21 al 27 de diciembre',
  );

  const anterior = page.waitForRequest(
    (r) => r.url().includes('/rest/v1/turnos') && r.url().includes('fecha=gte.2026-12-07'),
  );
  await page.getByRole('button', { name: 'Semana anterior' }).click();
  await page.getByRole('button', { name: 'Semana anterior' }).click();
  await anterior;
  await page
    .getByRole('button', { name: 'mar 8, martes 8 de diciembre, con turnos', exact: true })
    .click();
  await expect(page.getByRole('heading', { level: 2 })).toHaveText(
    'martes 8 de diciembre · 1 turno',
  );
  await expect(page.getByRole('status').filter({ hasText: 'diciembre' })).toHaveText(
    'martes 8 de diciembre',
  );
  expect(pedidos.every((p) => p.method() === 'GET' || p.method() === 'OPTIONS')).toBe(true);
});

test('sin conexión: la semana nueva muestra "Estás sin conexión" y carga sola al volver la red', async ({
  page,
  context,
  vigilancia,
}) => {
  const pedidos = registrarPedidos(page);
  await abrir(page, '/panel/agenda', 'instalado');
  await expect(page.getByRole('heading', { level: 2 })).toHaveText(
    'martes 15 de diciembre · 2 turnos',
  );
  const corte = await cortarRed(page, context, vigilancia);
  expect(await page.evaluate(() => navigator.onLine)).toBe(false);
  await page.getByRole('button', { name: 'Semana siguiente' }).click();
  await esperarAlertaAdelantandoReloj(page, 'Estás sin conexión');
  // El pedido original y los 3 reintentos de postgrest-js.
  expect(corte.cortados()).toBe(4);
  const alerta = page.getByRole('alert');
  await expect(alerta).toContainText('Cuando vuelvas a tener internet, cargamos tus datos solos.');
  await expect(alerta.getByRole('button', { name: 'Volver a intentar' })).toBeVisible();
  await expect(page.getByRole('heading', { level: 1, name: 'Agenda' })).toBeVisible();
  await expect(page.getByRole('heading', { level: 2 })).toHaveText('lunes 21 de diciembre');
  await expect(page.getByRole('main')).not.toContainText(/fetch|TypeError|ERR_/);
  await sinDesborde(page);

  const recuperacion = page.waitForResponse(
    (r) => r.url().includes('/rest/v1/turnos') && r.url().includes('fecha=gte.2026-12-21'),
  );
  await corte.volverLaRed();
  // Sin tocar "Volver a intentar": el evento online dispara el pedido.
  expect((await recuperacion).status()).toBe(200);
  await expect(page.getByRole('alert')).toHaveCount(0);
  await expect(page.getByRole('heading', { level: 2 })).toHaveText(
    'lunes 21 de diciembre · 0 turnos',
  );
  await expect(page.getByText('Sin turnos este día')).toBeVisible();
  expect(pedidos.every((p) => p.method() === 'GET' || p.method() === 'OPTIONS')).toBe(true);
});

test.describe('objetivos táctiles en 360 px', () => {
  test.use({ viewport: { width: 360, height: 800 } });

  /** Controles visibles de menos de 44 × 44 px (WCAG 2.5.8 con el mínimo del proyecto). */
  /**
   * Mide los controles visibles con el umbral dado y devuelve cuántos midió y los que quedan por
   * debajo (WCAG 2.5.8 con el mínimo de 44 px del proyecto).
   */
  async function medirObjetivos(page: Page, minimo = 44) {
    return page.evaluate((min) => {
      const visibles = [
        ...document.querySelectorAll(
          'a[href], button, input, select, textarea, summary, [role="tab"], [role="button"], [tabindex]:not([tabindex="-1"])',
        ),
      ].filter((el) => {
        const caja = el.getBoundingClientRect();
        return caja.width > 0 && caja.height > 0 && getComputedStyle(el).visibility !== 'hidden';
      });
      const chicos = visibles
        .filter((el) => {
          const caja = el.getBoundingClientRect();
          return caja.width < min - 0.01 || caja.height < min - 0.01;
        })
        .map((el) => {
          const caja = el.getBoundingClientRect();
          const nombre =
            el.getAttribute('aria-label') ?? (el.textContent || '').trim().slice(0, 30);
          return `${el.tagName.toLowerCase()} "${nombre}" ${caja.width.toFixed(1)}×${caja.height.toFixed(1)}`;
        });
      return { medidos: visibles.length, chicos };
    }, minimo);
  }

  async function chicos(page: Page) {
    const { medidos, chicos: lista } = await medirObjetivos(page);
    // Cabecera (Configuración, Salir), 4 pestañas, 2 flechas y 7 días como mínimo.
    expect(medidos, 'controles medidos').toBeGreaterThanOrEqual(15);
    return lista;
  }

  test('Agenda: ningún objetivo táctil mide menos de 44 px', async ({ page }) => {
    await abrir(page, '/panel/agenda');
    await expect(page.getByRole('heading', { level: 2 })).toHaveText(
      'martes 15 de diciembre · 2 turnos',
    );
    expect(await page.evaluate(() => window.innerWidth)).toBe(360);
    // Que la medición vea los controles de la Agenda (no una página vacía).
    const tira = page.getByRole('group', { name: 'Días de la semana' }).getByRole('button');
    await expect(tira).toHaveCount(7);
    expect(await chicos(page)).toEqual([]);
    // Control de la medición: con un umbral imposible, todo queda por debajo.
    const control = await medirObjetivos(page, 10_000);
    expect(control.chicos).toHaveLength(control.medidos);

    // También con otra semana y otro día elegidos.
    await page.getByRole('button', { name: 'Semana siguiente' }).click();
    await expect(page.getByText('Sin turnos este día')).toBeVisible();
    expect(await chicos(page)).toEqual([]);
  });

  test('Agenda con error: "Volver a intentar" tampoco mide menos de 44 px', async ({
    page,
    context,
    vigilancia,
  }) => {
    await abrir(page, '/panel/agenda', 'instalado');
    await expect(page.getByRole('heading', { level: 2 })).toHaveText(
      'martes 15 de diciembre · 2 turnos',
    );
    const corte = await cortarRed(page, context, vigilancia);
    await page.getByRole('button', { name: 'Semana siguiente' }).click();
    await esperarAlertaAdelantandoReloj(page, 'Estás sin conexión');
    expect(await chicos(page)).toEqual([]);
    const recuperacion = page.waitForResponse((r) => r.url().includes('fecha=gte.2026-12-21'));
    await corte.volverLaRed();
    await recuperacion;
    await expect(page.getByText('Sin turnos este día')).toBeVisible();
  });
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
