import { expect, type Page } from '@playwright/test';

/**
 * Sin scroll horizontal y sin textos, links, botones, campos ni pestañas fuera de pantalla
 * (WCAG 1.4.10). Lo usan los e2e del panel y del admin, en 360 y 1280 px y al 200 % de zoom.
 */
export async function sinDesborde(page: Page) {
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
