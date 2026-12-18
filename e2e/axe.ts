import AxeBuilder from '@axe-core/playwright';
import { expect, type Page } from '@playwright/test';

/**
 * axe-core sobre la página tal como está (todas las reglas, no solo un nivel de WCAG). Falla con
 * cualquier violación de impacto serious o critical (ESPECIFICACION §8.2); las moderate y minor
 * quedan fuera del umbral pero se listan en el mensaje para revisarlas. Antes espera que terminen
 * las animaciones finitas (la entrada del Modal es un fade + escala de 0,2 s): a mitad de camino
 * axe mide colores con opacidad parcial y reporta contrastes que la pantalla quieta no tiene.
 */
export async function sinViolacionesGraves(page: Page, donde: string): Promise<void> {
  await page.waitForFunction(() =>
    document
      .getAnimations()
      .every((a) => a.playState !== 'running' || a.effect?.getTiming().iterations === Infinity),
  );
  const { violations } = await new AxeBuilder({ page }).analyze();
  const graves = violations
    .filter((v) => v.impact === 'serious' || v.impact === 'critical')
    .map(
      (v) =>
        `${v.impact ?? ''} ${v.id}: ${v.help} → ${v.nodes.map((n) => n.target.join(' ')).join(', ')}`,
    );
  const otras = violations
    .filter((v) => v.impact !== 'serious' && v.impact !== 'critical')
    .map((v) => `${v.impact ?? ''} ${v.id}`);
  expect(graves, `axe en ${donde} (otras: ${otras.join(', ') || 'ninguna'})`).toEqual([]);
}
