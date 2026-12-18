import type { Page } from '@playwright/test';
import { test, expect } from './vigilancia';

// Humo desde la 1b-3a: la landing de §4.3 (sin demo ni accesos de admin) lleva a /ingresar, y el
// ingreso sin variables de Supabase termina en un error controlado, sin errores de consola ni
// violaciones de CSP (vigilancia automática de ./vigilancia). Corre en 360 y 1280 px.

const MSG_SIN_CONEXION = 'El ingreso no está disponible en este momento. Probá de nuevo más tarde.';

async function abrirLanding(page: Page) {
  await page.goto('/');
  await expect(page.getByRole('heading', { level: 1 })).toContainText('Tu agenda clínica');
}

async function sinScrollHorizontal(page: Page) {
  const desborde = await page.evaluate(
    () => document.documentElement.scrollWidth > document.documentElement.clientWidth,
  );
  expect(desborde, 'scroll horizontal').toBe(false);
}

test('la landing no tiene "Ver demo", "Admin" ni "Super Admin"', async ({ page }) => {
  await abrirLanding(page);
  await expect(page).toHaveTitle('TURNAPP — Tu agenda clínica en piloto automático');
  for (const nombre of [/demo/i, /admin/i]) {
    await expect(page.getByRole('button', { name: nombre })).toHaveCount(0);
    await expect(page.getByRole('link', { name: nombre })).toHaveCount(0);
  }
  await expect(page.locator('body')).not.toContainText(/demo|admin/i);
  // Sin VITE_CONTACTO_WHATSAPP (playwright.config.ts) el botón comercial no aparece.
  await expect(page.getByRole('link', { name: 'Quiero usar TURNAPP' })).toHaveCount(0);
  await expect(
    page.getByRole('list', { name: 'Qué hace TURNAPP' }).getByRole('listitem'),
  ).toHaveCount(6);
  await sinScrollHorizontal(page);
});

for (const [zona, indice] of [
  ['encabezado', 0],
  ['centro', 1],
] as const) {
  test(`"Ingresar" (${zona}) lleva a /ingresar`, async ({ page }) => {
    await abrirLanding(page);
    const links = page.getByRole('link', { name: 'Ingresar', exact: true });
    await expect(links).toHaveCount(2);
    await links.nth(indice).click();
    await expect(page).toHaveURL('/ingresar');
    await expect(page.getByRole('heading', { level: 1, name: 'Ingresar' })).toBeVisible();
    await expect(page).toHaveTitle('Ingresar · TURNAPP');
  });
}

for (const [nombre, ruta, titulo] of [
  ['Términos', '/legal/terminos', 'Términos y condiciones'],
  ['Privacidad', '/legal/privacidad', 'Política de privacidad'],
] as const) {
  test(`el pie lleva a ${nombre}`, async ({ page }) => {
    await abrirLanding(page);
    await page.getByRole('contentinfo').getByRole('link', { name: nombre }).click();
    await expect(page).toHaveURL(ruta);
    await expect(page.getByRole('heading', { level: 1, name: titulo })).toBeVisible();
    await expect(page).toHaveTitle(`${titulo} · TURNAPP`);
    await page.getByRole('link', { name: 'Volver al inicio' }).click();
    await expect(page).toHaveURL('/');
  });
}

test('/ingresar sin valores precargados; el envío da el error controlado en role="alert"', async ({
  page,
}) => {
  await page.goto('/ingresar');
  const email = page.getByLabel('Email');
  const clave = page.getByLabel('Contraseña');
  await expect(email).toHaveValue('');
  await expect(clave).toHaveValue('');
  // La región está en el árbol de accesibilidad desde el inicio, vacía (se anuncia al cambiar).
  await expect(page.getByRole('alert')).toHaveCount(1);
  await expect(page.getByRole('alert')).toBeEmpty();

  await email.fill('prueba@example.com');
  await clave.fill('clave-de-prueba');
  const boton = page.getByRole('button', { name: 'Ingresar', exact: true });
  await boton.click();

  await expect(page.getByRole('alert')).toHaveText(MSG_SIN_CONEXION);
  await expect(boton).toBeEnabled();
  await expect(boton).toHaveText('Ingresar');
  await expect(page).toHaveURL('/ingresar');
  await expect(email).toHaveValue('prueba@example.com');
  await sinScrollHorizontal(page);
});

test('/ingresar: Enter en la contraseña también envía', async ({ page }) => {
  await page.goto('/ingresar');
  await page.getByLabel('Email').fill('prueba@example.com');
  await page.getByLabel('Contraseña').fill('clave-de-prueba');
  // Mientras SesionProvider carga el cliente (chunk supabase-*), el botón dice "Un momento..." y
  // el envío se ignora a propósito. El clic de los otros tests espera solo a que el botón se
  // habilite; Enter no espera nada, así que se espera acá (falla de CI en db016f0).
  await expect(page.getByRole('button', { name: 'Ingresar', exact: true })).toBeEnabled();
  await page.getByLabel('Contraseña').press('Enter');
  await expect(page.getByRole('alert')).toHaveText(MSG_SIN_CONEXION);
});

test('/ingresar: con el cliente todavía cargando, Enter no envía; al terminar, sí', async ({
  page,
}) => {
  // Se retiene el chunk de supabase-js hasta que el test lo suelta: "cargando" sin depender de
  // tiempos.
  let soltar: () => void = () => undefined;
  const retenido = new Promise<void>((r) => {
    soltar = r;
  });
  let pedido = false;
  await page.route(/\/assets\/supabase-[\w-]+\.js$/, async (ruta) => {
    pedido = true;
    await retenido;
    await ruta.continue();
  });
  await page.goto('/ingresar');
  await expect.poll(() => pedido).toBe(true);
  const boton = page.getByRole('button', { name: 'Un momento...', exact: true });
  await expect(boton).toBeDisabled();
  await page.getByLabel('Email').fill('prueba@example.com');
  await page.getByLabel('Contraseña').fill('clave-de-prueba');
  await page.getByLabel('Contraseña').press('Enter');
  // No hubo envío: ni error, ni "Verificando...", y sigue esperando al cliente.
  await expect(page.getByRole('alert')).toBeEmpty();
  await expect(boton).toBeDisabled();

  soltar();
  const ingresar = page.getByRole('button', { name: 'Ingresar', exact: true });
  await expect(ingresar).toBeEnabled();
  await expect(page.getByRole('alert')).toBeEmpty();
  await page.getByLabel('Contraseña').press('Enter');
  await expect(page.getByRole('alert')).toHaveText(MSG_SIN_CONEXION);
  await expect(page.getByLabel('Email')).toHaveValue('prueba@example.com');
});

test('/ingresar: validación propia en español, foco en el campo y sin envío', async ({ page }) => {
  await page.goto('/ingresar');
  const email = page.getByLabel('Email');
  const clave = page.getByLabel('Contraseña');
  const boton = page.getByRole('button', { name: 'Ingresar', exact: true });
  // noValidate: el navegador no muestra sus globos (podrían salir en otro idioma).
  expect(await page.locator('form').evaluate((f) => (f as HTMLFormElement).noValidate)).toBe(true);

  await boton.click();
  await expect(page.getByRole('alert')).toHaveText('Escribí tu email.');
  await expect(email).toBeFocused();
  await expect(email).toHaveAttribute('aria-invalid', 'true');
  await expect(email).toHaveAttribute('aria-describedby', 'ingresar-error');
  await expect(clave).toHaveAttribute('aria-invalid', 'false');
  await expect(page).toHaveURL('/ingresar');

  await email.fill('prueba@example.com');
  await boton.click();
  await expect(page.getByRole('alert')).toHaveText('Escribí tu contraseña.');
  await expect(clave).toBeFocused();
  await expect(clave).toHaveAttribute('aria-invalid', 'true');
  await expect(email).toHaveAttribute('aria-invalid', 'false');

  // Completo: pasa la validación y llega al error controlado (sin variables de Supabase).
  await clave.fill('clave-de-prueba');
  await boton.click();
  await expect(page.getByRole('alert')).toHaveText(MSG_SIN_CONEXION);
  await expect(boton).toBeEnabled();
});

test('"Volver" desde /ingresar regresa a la landing', async ({ page }) => {
  await abrirLanding(page);
  await page.getByRole('link', { name: 'Ingresar', exact: true }).first().click();
  await expect(page.getByLabel('Email')).toBeVisible();
  await page.getByRole('link', { name: 'Volver', exact: true }).click();
  await expect(page).toHaveURL('/');
  await expect(page.getByRole('heading', { level: 1 })).toContainText('Tu agenda clínica');
  await expect(page.getByLabel('Email')).toHaveCount(0);
});

test('"Olvidé mi contraseña" lleva a /auth/nueva-clave y vuelve a /ingresar', async ({ page }) => {
  await page.goto('/ingresar');
  await page.getByRole('link', { name: 'Olvidé mi contraseña' }).click();
  await expect(page).toHaveURL('/auth/nueva-clave');
  await expect(
    page.getByRole('heading', { level: 1, name: 'Recuperar tu contraseña' }),
  ).toBeVisible();
  await page.getByRole('link', { name: 'Volver a ingresar' }).click();
  await expect(page).toHaveURL('/ingresar');
});

test('los objetivos táctiles de la landing y el login miden al menos 44 px de alto', async ({
  page,
}) => {
  await abrirLanding(page);
  for (const link of await page.getByRole('link').all()) {
    const caja = await link.boundingBox();
    expect(caja?.height ?? 0, await link.innerText()).toBeGreaterThanOrEqual(44);
  }
  await page.goto('/ingresar');
  for (const objetivo of [
    page.getByRole('link', { name: 'Volver', exact: true }),
    page.getByLabel('Email'),
    page.getByLabel('Contraseña'),
    page.getByRole('button', { name: 'Ingresar', exact: true }),
    page.getByRole('link', { name: 'Olvidé mi contraseña' }),
  ]) {
    const caja = await objetivo.boundingBox();
    expect(caja?.height ?? 0).toBeGreaterThanOrEqual(44);
  }
});
