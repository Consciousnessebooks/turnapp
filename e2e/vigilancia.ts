import { test as base, expect, type Route } from '@playwright/test';
import { leerViolacionesCsp, registrarViolacionesCsp } from './csp';

// `test` con vigilancia automática: cada test falla si hubo errores o warnings de consola,
// errores de página o violaciones de CSP (ESPECIFICACION §8, CLAUDE.md). Además, ningún pedido
// llega a un Supabase real: el build de e2e no tiene variables, y si alguna vez las tuviera, el
// pedido se aborta y queda anotado como problema.
//
// Con la opción `supabaseFalso` (solo e2e/panel.spec.ts, contra el build con variables), los
// pedidos a una ruta conocida se responden con su fixture JSON y TODO el resto se aborta y cuenta
// como problema: ningún pedido sale a la red real.

/** Respuestas por ruta exacta (`/rest/v1/pacientes`, …) para el Supabase falso. */
export type SupabaseFalso = Readonly<Record<string, unknown>>;

const CORS = {
  'access-control-allow-origin': '*',
  'access-control-allow-headers': '*',
  'access-control-allow-methods': 'GET, POST, PATCH, DELETE, OPTIONS',
};

async function responderFalso(ruta: Route, falso: SupabaseFalso): Promise<boolean> {
  const pedido = ruta.request();
  const { pathname } = new URL(pedido.url());
  if (!Object.hasOwn(falso, pathname)) return false;
  if (pedido.method() === 'OPTIONS') {
    await ruta.fulfill({ status: 204, headers: CORS });
    return true;
  }
  if (pedido.method() !== 'GET') return false; // el panel de la 1b-3b solo lee
  await ruta.fulfill({
    status: 200,
    headers: CORS,
    contentType: 'application/json',
    body: JSON.stringify(falso[pathname]),
  });
  return true;
}

const SW_BLOQUEADO = 'Service Worker registration blocked by Playwright';

export const test = base.extend<{ vigilancia: string[]; supabaseFalso: SupabaseFalso | null }>({
  supabaseFalso: [null, { option: true }],
  vigilancia: [
    async ({ page, supabaseFalso, serviceWorkers }, usar) => {
      const problemas: string[] = [];
      await registrarViolacionesCsp(page);
      await page.route(/supabase\.(co|in)/, async (ruta) => {
        if (supabaseFalso && (await responderFalso(ruta, supabaseFalso))) return;
        problemas.push(`pedido a Supabase: ${ruta.request().method()} ${ruta.request().url()}`);
        await ruta.abort();
      });
      page.on('pageerror', (err) => problemas.push(`pageerror: ${err.message}`));
      page.on('console', (msg) => {
        const tipo = msg.type();
        // Con `serviceWorkers: 'block'` Playwright mismo avisa que bloqueó el registro: es el
        // efecto pedido por el test, no un problema de la app. Cualquier otro warning cuenta.
        if (serviceWorkers === 'block' && msg.text() === SW_BLOQUEADO) return;
        if (tipo === 'error' || tipo === 'warning') {
          problemas.push(`console.${tipo}: ${msg.text()}`);
        }
      });
      await usar(problemas);
      expect(problemas, 'errores o warnings en la consola').toEqual([]);
      // Tests que solo usan `request` no navegan: la página queda en about:blank, sin la app.
      if (!page.isClosed() && page.url() !== 'about:blank') {
        expect(await leerViolacionesCsp(page), 'violaciones de CSP').toEqual([]);
      }
    },
    { auto: true },
  ],
});

export { expect };
