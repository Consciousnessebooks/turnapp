import { defineConfig } from 'vitest/config';

// `virtual:pwa-register` lo genera vite-plugin-pwa, que no corre en Vitest. Este módulo vacío deja
// resolver el import de src/sw/registrar.ts; cada test lo reemplaza con vi.mock. Si un test lo
// usa sin mock, falla en vez de registrar nada.
const pwaRegisterDePrueba = {
  name: 'pwa-register-de-prueba',
  resolveId(id: string) {
    return id === 'virtual:pwa-register' ? '\0virtual:pwa-register' : undefined;
  },
  load(id: string) {
    return id === '\0virtual:pwa-register'
      ? "export function registerSW() { throw new Error('virtual:pwa-register sin vi.mock'); }"
      : undefined;
  },
};

export default defineConfig({
  plugins: [pwaRegisterDePrueba],
  // En los unit la vitrina existe, así se prueba su ruta (el build de producción la saca).
  define: { __VITRINA__: 'true' },
  test: {
    include: ['src/**/*.test.ts', 'src/**/*.test.tsx', 'scripts/**/*.test.ts'],
    environment: 'node',
    restoreMocks: true,
    // Los tests de contraste leen tokens.css y los CSS Modules con `?raw` (sin node:fs, porque
    // src/ se revisa con el tsconfig del navegador). Sin esto Vitest devuelve los CSS vacíos.
    css: { include: [/\.css\?raw$/] },
  },
});
