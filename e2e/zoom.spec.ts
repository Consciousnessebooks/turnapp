import { test, expect } from './vigilancia';

// Zoom al 200 % en un teléfono de 360 px (WCAG 1.4.10 Reflow): equivale a un viewport de 180 px
// de ancho CSS con densidad 2. Ninguna pantalla pública puede pedir scroll horizontal.
test.use({ viewport: { width: 180, height: 400 }, deviceScaleFactor: 2 });

const PANTALLAS = [
  { ruta: '/', titulo: /Tu agenda clínica/ },
  { ruta: '/ingresar', titulo: 'Ingresar' },
  { ruta: '/inicio', titulo: '¿Sos paciente?' },
  { ruta: '/p', titulo: 'Este link ya no funciona' },
  { ruta: '/legal/terminos', titulo: 'Términos y condiciones' },
  { ruta: '/no-existe', titulo: 'Esta página no existe' },
] as const;

for (const { ruta, titulo } of PANTALLAS) {
  test(`${ruta} al 200 % en 360 px: sin scroll horizontal ni contenido fuera de pantalla`, async ({
    page,
  }) => {
    await page.goto(ruta);
    await expect(page.getByRole('heading', { level: 1, name: titulo })).toBeVisible();
    const medidas = await page.evaluate(() => ({
      ancho: window.innerWidth,
      dpr: window.devicePixelRatio,
      scrollWidth: document.documentElement.scrollWidth,
      clientWidth: document.documentElement.clientWidth,
      bodyScrollWidth: document.body.scrollWidth,
    }));
    expect(medidas.ancho).toBe(180);
    expect(medidas.dpr).toBe(2);
    expect(medidas.scrollWidth, 'scroll horizontal del documento').toBeLessThanOrEqual(
      medidas.clientWidth,
    );
    expect(medidas.bodyScrollWidth, 'scroll horizontal del body').toBeLessThanOrEqual(
      medidas.clientWidth,
    );
    // Ningún texto, link, botón o campo visible se sale por los costados.
    const afuera = await page.evaluate(() => {
      const limite = document.documentElement.clientWidth;
      return [...document.querySelectorAll('h1, h2, p, a, button, input, label, li')]
        .filter((el) => {
          const caja = el.getBoundingClientRect();
          return (
            caja.width > 0 && caja.height > 0 && (caja.left < -0.5 || caja.right > limite + 0.5)
          );
        })
        .map((el) => `${el.tagName.toLowerCase()}: ${(el.textContent || '').trim().slice(0, 40)}`);
    });
    expect(afuera).toEqual([]);
  });
}
