import { readFileSync } from 'node:fs';
import react from '@vitejs/plugin-react';
import { defineConfig } from 'vite';
import { cabecerasGlobales, leerCabeceras } from './scripts/cabeceras.ts';

// `vite preview` sirve los mismos headers de seguridad que producción (public/_headers), así
// los e2e fallan ante una violación de CSP. En `vite dev` no se aplican: Vite inyecta scripts.
const cabeceras = cabecerasGlobales(
  leerCabeceras(readFileSync(new URL('./public/_headers', import.meta.url), 'utf8')),
);

export default defineConfig({
  plugins: [react()],
  preview: { headers: cabeceras },
});
