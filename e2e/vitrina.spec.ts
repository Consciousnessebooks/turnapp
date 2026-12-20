import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join } from 'node:path';
import type { Page } from '@playwright/test';
import { test, expect } from './vigilancia';
import { DIST_VITRINA, URL_VITRINA } from './servidores';
import { sinDesborde } from './desborde';
import { sinViolacionesGraves } from './axe';

// Vitrina /vitrina/* (§4.11, §5.6, N-18). Dos partes:
// 1. El build de producción (dist/, el que sirve el puerto 4173 y genera playwright.config.ts con
//    TURNAPP_VITRINA y VERCEL_ENV vacíos) no contiene la vitrina ni sus datos ficticios, y
//    /vitrina cae en "Esta página no existe".
// 2. El build con TURNAPP_VITRINA=1 (puerto 4175, otra carpeta) muestra índice, panel, portal y
//    admin con el banner, sin errores de consola ni CSP (vigilancia automática) y sin violaciones
//    serious/critical de axe, en 360 y 1280 px. Reloj fijo: martes 15/12/2026 10:00 de Argentina.

const AHORA = new Date('2026-12-15T13:00:00Z');
const BANNER = 'Vista previa con datos de ejemplo';

/** Marcas que solo existen en src/dev: si alguna aparece en dist/, la vitrina se coló. */
const MARCAS = [
  /vitrina/i,
  /Vista previa con datos de ejemplo/,
  /Pantallas de TURNAPP/,
  /Ficticia/,
];

function archivos(carpeta: string): string[] {
  return readdirSync(carpeta).flatMap((nombre) => {
    const ruta = join(carpeta, nombre);
    return statSync(ruta).isDirectory() ? archivos(ruta) : [ruta];
  });
}

function conMarcas(carpeta: string): string[] {
  return archivos(carpeta).flatMap((ruta) => {
    const contenido = readFileSync(ruta, 'latin1');
    return MARCAS.filter((m) => m.test(ruta) || m.test(contenido)).map((m) => `${ruta}: ${m}`);
  });
}

test.describe('build de producción', () => {
  test('dist/ no contiene la vitrina (§4.11)', async ({ request }) => {
    // Control: dist/ es exactamente el build que sirve el puerto de producción de los e2e.
    const html = await (await request.get('/')).text();
    expect(readFileSync('dist/index.html', 'utf8'), 'dist/ es el build servido').toBe(html);
    const todos = archivos('dist');
    expect(todos.some((r) => /assets[\\/]index-[\w-]+\.js$/.test(r))).toBe(true);
    expect(conMarcas('dist')).toEqual([]);
    // Control: las mismas marcas sí se encuentran en el build con vitrina.
    expect(conMarcas(DIST_VITRINA).length).toBeGreaterThan(0);
    // El chunk de la vitrina existe en ese build pero nunca entra al precache (globIgnores).
    expect(archivos(DIST_VITRINA).some((r) => /assets[\\/]Vitrina-[\w-]+\.js$/.test(r))).toBe(true);
    expect(readFileSync(`${DIST_VITRINA}/sw.js`, 'utf8')).not.toMatch(/assets\/Vitrina-/);
  });

  for (const ruta of ['/vitrina', '/vitrina/portal', '/vitrina/panel/hoy']) {
    test(`${ruta} en producción es "Esta página no existe" y no baja código de la vitrina`, async ({
      page,
    }) => {
      const pedidos: string[] = [];
      page.on('request', (p) => pedidos.push(new URL(p.url()).pathname));
      await page.goto(ruta);
      await expect(
        page.getByRole('heading', { level: 1, name: 'Esta página no existe' }),
      ).toBeVisible();
      await expect(page).toHaveURL(ruta);
      await expect(page.getByText(BANNER)).toHaveCount(0);
      expect(pedidos.filter((p) => p.startsWith('/assets/') && /vitrina/i.test(p))).toEqual([]);
    });
  }
});

test.describe('vitrina (build con TURNAPP_VITRINA=1)', () => {
  test.use({ baseURL: URL_VITRINA, serviceWorkers: 'block' });

  async function abrir(page: Page, ruta: string) {
    await page.clock.setFixedTime(AHORA);
    await page.goto(ruta);
    await expect(page.getByRole('complementary', { name: 'Vista previa' })).toContainText(BANNER);
  }

  test('índice: un link por pantalla, banner y título', async ({ page }) => {
    await abrir(page, '/vitrina');
    await expect(
      page.getByRole('heading', { level: 1, name: 'Pantallas de TURNAPP' }),
    ).toBeVisible();
    await expect(page).toHaveTitle('Vista previa · TURNAPP');
    const links = page.getByRole('main').getByRole('link');
    await expect(links).toHaveCount(7);
    await expect(links.first()).toHaveAttribute('href', '/vitrina/panel/hoy');
    await sinDesborde(page);
    await sinViolacionesGraves(page, 'índice de la vitrina');
    await page.getByRole('link', { name: 'Portal del paciente' }).click();
    await expect(page).toHaveURL('/vitrina/portal');
    await page.getByRole('link', { name: 'Ver todas las pantallas' }).click();
    await expect(page).toHaveURL('/vitrina');
  });

  test('ruta desconocida de la vitrina vuelve al índice', async ({ page }) => {
    await abrir(page, '/vitrina/no-existe');
    await expect(page).toHaveURL('/vitrina');
    await expect(
      page.getByRole('heading', { level: 1, name: 'Pantallas de TURNAPP' }),
    ).toBeVisible();
  });

  test('panel/hoy con datos ficticios y sin pedidos a Supabase', async ({ page }) => {
    await abrir(page, '/vitrina/panel/hoy');
    await expect(page.getByRole('heading', { level: 1, name: /Buen día/ })).toBeVisible();
    await expect(page.getByText('Acosta, Lucía').first()).toBeVisible();
    // El turno de Carrizo de hoy a las 17:00 es un conflicto descartado: no es un turno ni una
    // cancelación (N-23). Solo cuenta el cancelado real de Benítez.
    await expect(page.getByText('Carrizo, Martina')).toHaveCount(0);
    await expect(page.getByRole('button', { name: /^Cancelados\s?:\s1$/ })).toBeVisible();
    await sinDesborde(page);
    await sinViolacionesGraves(page, 'panel/hoy de la vitrina');
  });

  test('panel/pacientes: filtrar por "Viernes"', async ({ page }) => {
    // Los días de los pacientes de la vitrina salen de "hoy" (src/dev/datosVitrina.ts): con el
    // reloj en el viernes 18/12/2026, Acosta, Benítez y Echeverría atienden los viernes.
    await page.clock.setFixedTime(new Date('2026-12-18T13:00:00Z'));
    await page.goto('/vitrina/panel/pacientes');
    await expect(page.getByRole('complementary', { name: 'Vista previa' })).toContainText(BANNER);
    await expect(page.getByRole('heading', { level: 1, name: 'Pacientes' })).toBeVisible();
    await expect(page.getByRole('status').filter({ hasText: 'pacientes' })).toHaveText(
      '7 pacientes',
    );
    // Ferreyra (cada 3 semanas, sin equivalente) y Gutiérrez (sin serie).
    const todos = page.getByRole('main').getByRole('listitem');
    await expect(todos.filter({ hasText: 'Ferreyra' })).toContainText('sábado 13:00');
    await expect(todos.filter({ hasText: 'Ferreyra' })).toContainText('Sin plan');
    await expect(todos.filter({ hasText: 'Gutiérrez' })).toContainText('Sin día fijo');
    await expect(todos.filter({ hasText: 'Gutiérrez' })).toContainText('Sin plan');
    await expect(todos.filter({ hasText: 'Gutiérrez' })).not.toContainText(/\d{2}:\d{2}/);
    const dia = page.getByRole('combobox', { name: 'Día de la semana' });
    await dia.selectOption({ label: 'Viernes' });
    await expect(page.getByRole('status').filter({ hasText: 'pacientes' })).toHaveText(
      '3 pacientes',
    );
    const lista = page.getByRole('main').getByRole('listitem');
    await expect(lista).toHaveCount(3);
    for (const apellido of ['Acosta', 'Benítez', 'Echeverría']) {
      await expect(lista.filter({ hasText: apellido })).toContainText('viernes');
    }
    await sinDesborde(page);
    await sinViolacionesGraves(page, 'pacientes filtrados por día en la vitrina');
    await dia.selectOption({ label: 'Lunes' });
    await expect(page.getByText('Ningún paciente coincide con los filtros')).toBeVisible();
    await dia.selectOption({ label: 'Sábado' });
    // Domínguez (semanal) y Ferreyra (cada 3 semanas); Gutiérrez, sin día fijo, no entra.
    await expect(lista).toHaveCount(2);
    await expect(lista.filter({ hasText: 'Ferreyra' })).toHaveCount(1);
    await expect(lista.filter({ hasText: 'Domínguez' })).toHaveCount(1);
    await dia.selectOption({ label: 'Todos los días' });
    await expect(lista).toHaveCount(7);
  });

  test('panel: pestañas, "Configuración" y "Volver al panel" no salen de /vitrina/', async ({
    page,
  }) => {
    await abrir(page, '/vitrina/panel/hoy');
    await expect(page.getByRole('heading', { level: 1, name: /Buen día/ })).toBeVisible();
    for (const [nombre, tab, titulo] of [
      ['Agenda', 'agenda', 'Agenda'],
      ['Pacientes', 'pacientes', 'Pacientes'],
      ['Alertas', 'alertas', 'Alertas'],
      ['Hoy', 'hoy', /Buen día/],
    ] as const) {
      await page.getByRole('tab', { name: nombre }).click();
      await expect(page).toHaveURL(`/vitrina/panel/${tab}`);
      await expect(page.getByRole('heading', { level: 1, name: titulo })).toBeVisible();
      await expect(page.getByRole('complementary', { name: 'Vista previa' })).toBeVisible();
    }
    await page
      .getByRole('navigation', { name: 'Cuenta' })
      .getByRole('link', { name: 'Configuración' })
      .click();
    await expect(page).toHaveURL('/vitrina/panel/configuracion');
    await expect(page.getByRole('heading', { level: 1, name: 'Configuración' })).toBeVisible();
    await page.getByRole('link', { name: 'Volver al panel' }).click();
    await expect(page).toHaveURL('/vitrina/panel/hoy');
    await expect(page.getByRole('heading', { level: 1, name: /Buen día/ })).toBeVisible();
    await expect(page.getByRole('complementary', { name: 'Vista previa' })).toBeVisible();
  });

  test('admin: las pestañas no salen de /vitrina/', async ({ page }) => {
    await abrir(page, '/vitrina/admin/profesionales');
    for (const [nombre, tab] of [
      ['Dashboard', 'dashboard'],
      ['Plataforma', 'plataforma'],
      ['Profesionales', 'profesionales'],
    ] as const) {
      await page.getByRole('tab', { name: nombre }).click();
      await expect(page).toHaveURL(`/vitrina/admin/${tab}`);
      await expect(page.getByRole('heading', { level: 1, name: nombre })).toBeVisible();
      await expect(page.getByRole('complementary', { name: 'Vista previa' })).toBeVisible();
    }
  });

  test('admin: estados vacíos con el banner', async ({ page }) => {
    await abrir(page, '/vitrina/admin/profesionales');
    await expect(page.getByRole('heading', { level: 1, name: 'Profesionales' })).toBeVisible();
    await expect(page.getByText('Todavía no hay profesionales para mostrar')).toBeVisible();
    await sinDesborde(page);
    await sinViolacionesGraves(page, 'admin de la vitrina');
  });

  test('portal: cancelar un turno simulado y WhatsApp en el turno próximo', async ({ page }) => {
    await abrir(page, '/vitrina/portal');
    await expect(page.getByRole('heading', { level: 1, name: 'Lucía Acosta' })).toBeVisible();
    await expect(page.getByRole('heading', { level: 2, name: 'diciembre de 2026' })).toBeVisible();
    await sinDesborde(page);
    await sinViolacionesGraves(page, 'portal de la vitrina');

    // Turno de hoy 15:00 (faltan 5 h < 24 h): sin "Cancelar", con WhatsApp sin datos clínicos.
    const whatsapp = page.getByRole('link', { name: 'Escribirle por WhatsApp' });
    await expect(whatsapp).toHaveCount(1);
    const href = new URL((await whatsapp.getAttribute('href')) ?? '');
    expect(href.searchParams.get('text')).toBe(
      'Hola, te escribo por mi turno del martes 15 de diciembre a las 15:00.',
    );

    await page
      .getByRole('button', { name: 'Cancelar el turno del martes 22 de diciembre' })
      .click();
    const modal = page.getByRole('dialog', { name: '¿Cancelar este turno?' });
    await expect(modal).toContainText('martes 22 de diciembre a las 09:00');
    await sinViolacionesGraves(page, 'confirmación de cancelación');
    await modal.getByRole('button', { name: 'Sí, cancelar' }).click();
    await expect(modal).toHaveCount(0);
    // La vitrina tiene su propio Toast (aviso de "Editar"): hay dos regiones status.
    await expect(
      page.getByRole('status').filter({ hasText: 'Listo, cancelaste el turno' }),
    ).toHaveText('Listo, cancelaste el turno del martes 22 de diciembre.');
    await expect(
      page.getByRole('button', { name: 'Cancelar el turno del martes 22 de diciembre' }),
    ).toHaveCount(0);
    const tarjeta = page.getByRole('listitem').filter({ hasText: 'martes 22 de diciembre' });
    await expect(tarjeta).toContainText('Cancelado');

    await page.getByRole('button', { name: 'Calendario' }).click();
    await expect(page.getByRole('table')).toBeVisible();
    await sinDesborde(page);
    await sinViolacionesGraves(page, 'calendario del portal');
  });
});
