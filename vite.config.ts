import { readFileSync } from 'node:fs';
import react from '@vitejs/plugin-react';
import { defineConfig } from 'vite';
import { VitePWA } from 'vite-plugin-pwa';
import { cabecerasGlobales, leerCabeceras } from './scripts/cabeceras.ts';
import { MANIFEST } from './scripts/manifest.ts';

// `vite preview` sirve los mismos headers de seguridad que producción (public/_headers), así
// los e2e fallan ante una violación de CSP. En `vite dev` no se aplican: Vite inyecta scripts.
const cabeceras = cabecerasGlobales(
  leerCabeceras(readFileSync(new URL('./public/_headers', import.meta.url), 'utf8')),
);

export default defineConfig({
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
        // Shell: el HTML, la página offline y los JS/CSS/fuentes del build. Con el router de la
        // 1b-3 se separa por ruta y acá quedan solo el entry y los chunks de /p e /inicio.
        globPatterns: [
          'index.html',
          'offline.html',
          'offline.css',
          'favicon.svg',
          'assets/*.{js,css,woff2}',
        ],
        // El plugin agrega siempre manifest.webmanifest (no pasa por manifestTransforms): lo saca
        // el propio service worker con `sinManifest` (src/sw/rutas.ts).
      },
      devOptions: { enabled: false },
    }),
  ],
  preview: { headers: cabeceras },
});
