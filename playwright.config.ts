import { defineConfig, devices } from '@playwright/test';
import { PUERTO_PANEL, URL_PANEL } from './e2e/servidores.ts';

// Humo de la Fase 1a: build de producción servido con `vite preview`, sin
// variables de Supabase (la app no crea cliente y el login muestra un error
// controlado). Ver docs/DIAGNOSTICO.md §2.
const PUERTO = 4173;
const BASE_URL = `http://localhost:${PUERTO}`;

// Panel del profesional (e2e/panel.spec.ts): otro build, en otra carpeta y otro puerto, CON la URL
// del proyecto y una clave publishable ficticia, para que exista el cliente de Supabase y la
// sesión inyectada abra el panel. Todo pedido a Supabase lo responde o aborta el fixture
// `supabaseFalso` de e2e/vigilancia.ts: nada sale a la red real. El build principal sigue sin
// variables. La carpeta queda dentro de node_modules (ignorada por git, ESLint y Prettier).
const DIST_PANEL = 'node_modules/.cache/e2e-panel';

export default defineConfig({
  testDir: './e2e',
  fullyParallel: true,
  forbidOnly: true,
  retries: 0,
  reporter: [['list']],
  use: {
    baseURL: BASE_URL,
    trace: 'off',
    locale: 'es-AR',
    timezoneId: 'America/Argentina/Buenos_Aires',
  },
  projects: [
    {
      name: 'chromium-360',
      use: { ...devices['Desktop Chrome'], viewport: { width: 360, height: 800 } },
    },
    {
      name: 'chromium-1280',
      use: { ...devices['Desktop Chrome'], viewport: { width: 1280, height: 800 } },
    },
  ],
  webServer: [
    {
      command: `npm run build && npx vite preview --port ${PUERTO} --strictPort`,
      url: BASE_URL,
      reuseExistingServer: false,
      timeout: 120_000,
      // El build de prueba nunca hereda credenciales de Supabase del entorno.
      env: {
        VITE_SUPABASE_URL: '',
        VITE_SUPABASE_ANON_KEY: '',
        // Sin contacto comercial: "Quiero usar TURNAPP" no aparece (el caso con número va en unit).
        VITE_CONTACTO_WHATSAPP: '',
      },
    },
    {
      command: `npx vite build --outDir ${DIST_PANEL} --emptyOutDir && npx vite preview --outDir ${DIST_PANEL} --port ${PUERTO_PANEL} --strictPort --bypass-lock`,
      url: URL_PANEL,
      reuseExistingServer: false,
      timeout: 120_000,
      env: {
        // La URL real del proyecto (la única que permite connect-src de la CSP), pero ningún pedido
        // llega: e2e/vigilancia.ts los intercepta. La clave es ficticia y no es secreta.
        VITE_SUPABASE_URL: 'https://hszobstcatbyzijbdnpv.supabase.co',
        VITE_SUPABASE_ANON_KEY: 'sb_publishable_e2e_ficticia_sin_acceso',
        VITE_CONTACTO_WHATSAPP: '',
      },
    },
  ],
});
