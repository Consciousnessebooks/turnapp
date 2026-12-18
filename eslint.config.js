import js from '@eslint/js';
import globals from 'globals';
import reactHooks from 'eslint-plugin-react-hooks';
import { defineConfig } from 'eslint/config';
import tseslint from 'typescript-eslint';

export default defineConfig(
  {
    ignores: [
      'dist',
      'node_modules',
      'docs',
      'supabase',
      '.verificacion',
      'test-results',
      'playwright-report',
    ],
  },
  {
    files: ['**/*.{js,jsx,ts,tsx}'],
    // Monolito del prototipo: errores conocidos de react-hooks v7 y props sin usar. Sale de este
    // ignore pieza por pieza a medida que se extrae (docs/DECISIONES.md N-13, N-15). Mientras
    // tanto lo cubre solo el bloque de `no-undef` de más abajo.
    ignores: ['src/legado/**/*.jsx'],
    extends: [js.configs.recommended],
    languageOptions: {
      ecmaVersion: 2022,
      sourceType: 'module',
      globals: { ...globals.browser },
      parserOptions: { ecmaFeatures: { jsx: true } },
    },
    plugins: { 'react-hooks': reactHooks },
    rules: {
      ...reactHooks.configs.recommended.rules,
    },
  },
  {
    files: ['**/*.{ts,tsx}'],
    extends: [tseslint.configs.strictTypeChecked],
    languageOptions: {
      parserOptions: {
        project: ['./tsconfig.json', './tsconfig.node.json', './tsconfig.sw.json'],
        tsconfigRootDir: import.meta.dirname,
      },
    },
    rules: {
      '@typescript-eslint/no-explicit-any': 'error',
      '@typescript-eslint/restrict-template-expressions': ['error', { allowNumber: true }],
    },
  },
  {
    // Red de seguridad del legado: un identificador sin importar (por ejemplo un ícono de
    // lucide-react perdido al recortar el import) rompe el admin en tiempo de ejecución.
    files: ['src/legado/**/*.jsx'],
    languageOptions: {
      ecmaVersion: 2022,
      sourceType: 'module',
      globals: { ...globals.browser },
      parserOptions: { ecmaFeatures: { jsx: true } },
    },
    rules: { 'no-undef': 'error' },
  },
  {
    files: ['src/sw/sw.ts'],
    languageOptions: { globals: { ...globals.serviceworker } },
  },
  {
    files: ['*.config.{js,ts}', 'scripts/**', 'e2e/**'],
    languageOptions: { globals: { ...globals.node } },
  },
);
