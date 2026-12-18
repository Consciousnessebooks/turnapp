import { readFileSync } from 'node:fs';
import react from '@vitejs/plugin-react';
import { defineConfig } from 'vite';
import { VitePWA } from 'vite-plugin-pwa';
import { cabecerasGlobales, leerCabeceras } from './scripts/cabeceras.ts';
import { MANIFEST } from './scripts/manifest.ts';
import { conVitrina } from './scripts/vitrina.ts';

// `vite preview` sirve los mismos headers de seguridad que producción (public/_headers), así
// los e2e fallan ante una violación de CSP. En `vite dev` no se aplican: Vite inyecta scripts.
const cabeceras = cabecerasGlobales(
  leerCabeceras(readFileSync(new URL('./public/_headers', import.meta.url), 'utf8')),
);

export default defineConfig(({ mode }) => ({
  // Vitrina solo en previews (§4.11): con `false`, src/dev no entra a dist/.
  define: { __VITRINA__: JSON.stringify(conVitrina(process.env, mode)) },
  plugins: [
    react(),
    // Service worker propio (src/sw/sw.ts) y manifest único (ESPECIFICACION §7.2). El registro
    // lo hace src/sw/registrar.ts con `virtual:pwa-register`: nada de scripts inline (CSP).
    VitePWA({
      strategies: 'injectManifest',
      srcDir: 'src/sw',
      filename: 'sw.ts',
      injectRegister: false,
      registerType: 'prompt',
      manifestFilename: 'manifest.webmanifest',
      manifest: MANIFEST,
      // Los íconos los baja el sistema al instalar; no hacen falta en el precache.
      includeManifestIcons: false,
      injectManifest: {
        // Precache = shell + lo que necesitan /, /inicio y /p sin conexión (N-15): el HTML, la
        // página offline, la entrada, sus fuentes, workbox-window (lo importa el registro en cada
        // carga) y supabase-*.js (mientras /inicio dependa de SesionProvider).
        globPatterns: [
          'index.html',
          'offline.html',
          'offline.css',
          'favicon.svg',
          'assets/*.{js,css,woff2}',
        ],
        // Fuera del precache los chunks diferidos del panel y del admin: un paciente no tiene por
        // qué bajarlos. Si el profesional los usa, el SW los guarda al pedirlos (CacheFirst de
        // /assets/ con hash en src/sw/sw.ts), así el panel ya visitado abre sin conexión. Si nunca
        // se bajaron en esta versión, sin red ErrorRuta muestra "No pudimos abrir esta pantalla":
        // alcanza, porque el panel sin red tampoco tiene datos que mostrar.
        // `ui-*` es el chunk que Rollup arma con los componentes que comparten solo el panel y el
        // admin (pestañas, modal); ninguna pantalla del paciente lo usa.
        // e2e/pwa.spec.ts falla si alguno vuelve a entrar al precache.
        globIgnores: [
          'assets/PanelProfesional-*',
          'assets/PanelAdmin-*',
          'assets/ui-*',
          'assets/Vitrina-*',
        ],
        // El plugin agrega siempre manifest.webmanifest (no pasa por manifestTransforms): lo saca
        // el propio service worker con `sinManifest` (src/sw/rutas.ts).
      },
      devOptions: { enabled: false },
    }),
  ],
  preview: { headers: cabeceras },
}));
