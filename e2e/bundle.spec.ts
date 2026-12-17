import { test, expect } from '@playwright/test';

// Code-splitting del cliente de Supabase (§8.1): el chunk de entrada no trae supabase-js; va en un
// chunk aparte (`/assets/supabase-*.js`) que se carga con import dinámico desde SesionProvider.
// Se lee el build real que sirve `vite preview` (playwright.config.ts lo genera antes).

// Nombres internos de la librería que sobreviven a la minificación (verificados en el chunk
// aparte). `signInWithPassword` no sirve como marca de la entrada: SesionProvider lo llama como
// `cliente.auth.signInWithPassword(...)`, así que el nombre aparece legítimamente en la entrada.
const MARCAS_SUPABASE_JS = ['GoTrueClient', 'RealtimeClient', 'X-Client-Info'];

async function scriptDeEntrada(request: import('@playwright/test').APIRequestContext) {
  const html = await (await request.get('/')).text();
  const src = /<script type="module"[^>]*src="(\/assets\/index-[\w-]+\.js)"/.exec(html)?.[1];
  expect(src, 'script de entrada /assets/index-*.js en el HTML').toBeTruthy();
  const respuesta = await request.get(src ?? '');
  expect(respuesta.status()).toBe(200);
  return { html, src: src ?? '', codigo: await respuesta.text() };
}

test('el chunk de entrada no contiene supabase-js', async ({ request }) => {
  const { codigo } = await scriptDeEntrada(request);
  expect(codigo.length).toBeGreaterThan(1000);
  for (const marca of MARCAS_SUPABASE_JS) {
    expect(codigo.includes(marca), `"${marca}" en el chunk de entrada`).toBe(false);
  }
});

test('supabase-js está en un chunk aparte, que el HTML no precarga', async ({ request }) => {
  const { html, codigo } = await scriptDeEntrada(request);
  // La entrada referencia el chunk aparte (import dinámico).
  const chunk = /supabase-[\w-]+\.js/.exec(codigo)?.[0];
  expect(chunk, 'referencia a supabase-*.js en la entrada').toBeTruthy();
  const respuesta = await request.get(`/assets/${chunk ?? ''}`);
  expect(respuesta.status()).toBe(200);
  expect(respuesta.headers()['content-type']).toMatch(/^(text|application)\/javascript/);
  const contenido = await respuesta.text();
  // Control: las mismas marcas están en el chunk aparte (si no, el test de la entrada no probaría
  // nada), y también la implementación de signInWithPassword.
  for (const marca of [...MARCAS_SUPABASE_JS, 'signInWithPassword']) {
    expect(contenido.includes(marca), `"${marca}" en ${chunk ?? ''}`).toBe(true);
  }
  // Ni script ni modulepreload del chunk en el HTML: no entra en la carga inicial.
  expect(html).not.toMatch(/supabase-[\w-]+\.js/);
});
