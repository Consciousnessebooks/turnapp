import type { Page } from '@playwright/test';
import { test, expect } from './vigilancia';
import { URL_PANEL } from './servidores';
import { sinViolacionesGraves } from './axe';
import { AHORA, CLAVE_SESION, SUPABASE_PANEL, sesionFalsa } from './fixtures/panel';

// Modal en el navegador real (1b-3c-1, N-17): mientras está abierto, el resto de la página queda
// `inert` (Chromium sí lo aplica, jsdom no). Se usa el drilldown de "Pacientes activos" en
// /panel/hoy, con el Supabase falso del panel. Corre en 360 y 1280 px con la vigilancia de
// consola y CSP.

test.use({ baseURL: URL_PANEL, serviceWorkers: 'block', supabaseFalso: SUPABASE_PANEL });

/** Nombre accesible de la StatCard (Chromium pone un espacio antes de los dos puntos). */
const PACIENTES_ACTIVOS = /^Pacientes activos\s?:\s2$/;

async function abrirDialogo(page: Page) {
  await page.clock.setFixedTime(AHORA);
  await page.addInitScript(
    ([clave, sesion]) => {
      localStorage.setItem(clave, sesion);
    },
    [CLAVE_SESION, sesionFalsa()] as const,
  );
  await page.goto('/panel/hoy');
  const tarjeta = page.getByRole('button', { name: PACIENTES_ACTIVOS });
  await expect(tarjeta).toBeVisible();
  await expect(page.locator('#root')).not.toHaveAttribute('inert');
  await tarjeta.click();
  const dialogo = page.getByRole('dialog', { name: /Pacientes activos/ });
  await expect(dialogo).toBeVisible();
  return { tarjeta, dialogo };
}

/** ¿El elemento enfocado está dentro del diálogo? */
const focoEnElDialogo = (page: Page) =>
  page.evaluate(() => document.activeElement?.closest('[role="dialog"]') !== null);

test('con el diálogo abierto, #root queda inert y el diálogo no; al cerrar se quita', async ({
  page,
}) => {
  const { dialogo } = await abrirDialogo(page);
  await expect(page.locator('#root')).toHaveAttribute('inert', '');
  const estado = await page.evaluate(() =>
    Array.from(document.body.children).map((el) => ({
      tag: el.tagName.toLowerCase(),
      id: el.id,
      inert: el.hasAttribute('inert'),
      tieneDialogo: el.querySelector('[role="dialog"]') !== null,
      sinInerte: el.hasAttribute('data-sin-inerte'),
    })),
  );
  // Hay un solo fondo de diálogo y no está inert.
  const fondo = estado.filter((e) => e.tieneDialogo);
  expect(fondo).toHaveLength(1);
  expect(fondo[0]?.inert).toBe(false);
  // Todo hijo de body está inert salvo el fondo y las regiones marcadas con data-sin-inerte.
  expect(
    estado.filter((e) => !e.tieneDialogo && !e.sinInerte && e.tag !== 'script' && !e.inert),
  ).toEqual([]);
  expect(estado.filter((e) => e.sinInerte && e.inert)).toEqual([]);
  // El navegador lo respeta: lo de atrás no recibe clics ni foco.
  expect(
    await page.evaluate(() => {
      const pestania = document.querySelector<HTMLElement>('#root [role="tab"]');
      pestania?.focus();
      return document.activeElement === pestania;
    }),
  ).toBe(false);
  await sinViolacionesGraves(page, '/panel/hoy con el diálogo de pacientes activos');

  await dialogo.locator('button[aria-label="Cerrar"]').click();
  await expect(dialogo).toHaveCount(0);
  await expect(page.locator('#root')).not.toHaveAttribute('inert');
  expect(
    await page.evaluate(
      () => Array.from(document.body.children).filter((el) => el.hasAttribute('inert')).length,
    ),
  ).toBe(0);
});

test('Tab y Shift+Tab no salen del diálogo', async ({ page }) => {
  await abrirDialogo(page);
  expect(await focoEnElDialogo(page)).toBe(true);
  for (let i = 0; i < 12; i++) {
    await page.keyboard.press('Tab');
    expect(await focoEnElDialogo(page), `Tab número ${String(i + 1)}`).toBe(true);
  }
  for (let i = 0; i < 12; i++) {
    await page.keyboard.press('Shift+Tab');
    expect(await focoEnElDialogo(page), `Shift+Tab número ${String(i + 1)}`).toBe(true);
  }
});

// El diálogo tiene dos "Cerrar": la X de la esquina (aria-label) y el botón del pie (texto).
const FORMAS_DE_CERRAR = ['la X', 'el "Cerrar" del pie', 'Escape'] as const;

for (const forma of FORMAS_DE_CERRAR) {
  test(`al cerrar con ${forma}, el foco vuelve a la tarjeta que lo abrió`, async ({ page }) => {
    const { tarjeta, dialogo } = await abrirDialogo(page);
    const botones = dialogo.getByRole('button', { name: 'Cerrar' });
    await expect(botones).toHaveCount(2);
    if (forma === 'Escape') await page.keyboard.press('Escape');
    else if (forma === 'la X') await dialogo.locator('button[aria-label="Cerrar"]').click();
    else await botones.filter({ hasText: 'Cerrar' }).click();
    await expect(dialogo).toHaveCount(0);
    await expect(tarjeta).toBeFocused();
    await expect(page.locator('#root')).not.toHaveAttribute('inert');
    // Y la página vuelve a ser usable con el teclado.
    await page.keyboard.press('Enter');
    await expect(page.getByRole('dialog', { name: /Pacientes activos/ })).toBeVisible();
  });
}

test('los cuatro diálogos de Hoy pasan axe sin serious/critical', async ({ page }) => {
  await abrirDialogo(page);
  await page.keyboard.press('Escape');
  for (const nombre of [/^Turnos hoy/, /^Pacientes activos/, /^Total del mes/, /^Cancelados/]) {
    await page.getByRole('button', { name: nombre }).click();
    const dialogo = page.getByRole('dialog');
    await expect(dialogo).toBeVisible();
    await sinViolacionesGraves(page, `diálogo ${nombre.source}`);
    await page.keyboard.press('Escape');
    await expect(dialogo).toHaveCount(0);
  }
});
