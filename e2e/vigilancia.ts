import { test as base, expect } from '@playwright/test';
import { leerViolacionesCsp, registrarViolacionesCsp } from './csp';

// `test` con vigilancia automática: cada test falla si hubo errores o warnings de consola,
// errores de página o violaciones de CSP (ESPECIFICACION §8, CLAUDE.md). Además, ningún pedido
// llega a un Supabase real: el build de e2e no tiene variables, y si alguna vez las tuviera, el
// pedido se aborta y queda anotado como problema.

export const test = base.extend<{ vigilancia: string[] }>({
  vigilancia: [
    async ({ page }, usar) => {
      const problemas: string[] = [];
      await registrarViolacionesCsp(page);
      await page.route(/supabase\.(co|in)/, async (ruta) => {
        problemas.push(`pedido a Supabase: ${ruta.request().url()}`);
        await ruta.abort();
      });
      page.on('pageerror', (err) => problemas.push(`pageerror: ${err.message}`));
      page.on('console', (msg) => {
        const tipo = msg.type();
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
