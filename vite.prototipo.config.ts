import { fileURLToPath } from 'node:url';
import react from '@vitejs/plugin-react';
import { defineConfig } from 'vite';

// Servidor solo de desarrollo para el prototipo de referencia (ESPECIFICACION §4.11).
// No define build: el prototipo nunca llega a dist/.
export default defineConfig({
  root: fileURLToPath(new URL('./docs/prototipo', import.meta.url)),
  plugins: [react()],
  server: {
    port: 5180,
    strictPort: true,
    fs: { allow: [fileURLToPath(new URL('.', import.meta.url))] },
  },
});
