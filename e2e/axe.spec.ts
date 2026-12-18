import { test, expect } from './vigilancia';
import { sinViolacionesGraves } from './axe';

// axe sin serious/critical (ESPECIFICACION §8.2) en las pantallas públicas, contra el build sin
// variables de Supabase, en 360 y 1280 px. El panel, sus diálogos y el admin se revisan en sus
// propios specs (panel, modal y admin) con sesión inyectada.

const PANTALLAS = [
  { ruta: '/', titulo: /Tu agenda clínica/ },
  { ruta: '/ingresar', titulo: 'Ingresar' },
  { ruta: '/inicio', titulo: '¿Sos paciente?' },
  { ruta: '/p', titulo: 'Este link ya no funciona' },
  { ruta: '/legal/terminos', titulo: 'Términos y condiciones' },
  { ruta: '/legal/privacidad', titulo: 'Política de privacidad' },
  { ruta: '/no-existe', titulo: 'Esta página no existe' },
  { ruta: '/offline.html', titulo: 'Sin conexión' },
] as const;

for (const { ruta, titulo } of PANTALLAS) {
  test(`${ruta}: axe sin violaciones serious ni critical`, async ({ page }) => {
    await page.goto(ruta);
    await expect(page.getByRole('heading', { level: 1, name: titulo })).toBeVisible();
    await sinViolacionesGraves(page, ruta);
  });
}

test('/ingresar con el error de validación visible: axe sin serious ni critical', async ({
  page,
}) => {
  await page.goto('/ingresar');
  await page.getByRole('button', { name: 'Ingresar' }).click();
  await expect(page.getByText('Escribí tu email.')).toBeVisible();
  await sinViolacionesGraves(page, '/ingresar con error');
});
