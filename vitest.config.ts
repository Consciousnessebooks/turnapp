import { defineConfig } from 'vitest/config';

export default defineConfig({
  test: {
    include: ['src/**/*.test.ts', 'src/**/*.test.tsx', 'scripts/**/*.test.ts'],
    environment: 'node',
    restoreMocks: true,
    // Los tests de contraste leen tokens.css y los CSS Modules con `?raw` (sin node:fs, porque
    // src/ se revisa con el tsconfig del navegador). Sin esto Vitest devuelve los CSS vacíos.
    css: { include: [/\.css\?raw$/] },
  },
});
