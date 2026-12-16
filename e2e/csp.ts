import type { Page } from '@playwright/test';

// Acumula en window cada evento `securitypolicyviolation` desde antes de que cargue la app.
// Un e2e que termina con violaciones de CSP es un fallo (ESPECIFICACION §8, CLAUDE.md).

declare global {
  interface Window {
    __violacionesCsp?: string[];
  }
}

export async function registrarViolacionesCsp(page: Page): Promise<void> {
  await page.addInitScript(() => {
    window.__violacionesCsp = [];
    document.addEventListener('securitypolicyviolation', (evento) => {
      window.__violacionesCsp?.push(
        `${evento.effectiveDirective} bloqueó ${evento.blockedURI || '(en línea)'} en ${evento.sourceFile}:${String(evento.lineNumber)}`,
      );
    });
  });
}

export async function leerViolacionesCsp(page: Page): Promise<string[]> {
  return page.evaluate(() => window.__violacionesCsp ?? ['registro de CSP no instalado']);
}
