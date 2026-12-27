import { spawnSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { afterEach, describe, expect, it } from 'vitest';

// Cada test arma su propio directorio con workflows ficticios y corre el script ahí.
const SCRIPT = fileURLToPath(new URL('./sin-secretos-supabase.sh', import.meta.url));
const RAIZ_REPO = fileURLToPath(new URL('../..', import.meta.url));

const temporales: string[] = [];

afterEach(() => {
  for (const dir of temporales.splice(0)) rmSync(dir, { recursive: true, force: true });
});

function directorio(archivos: Record<string, string>): string {
  const dir = mkdtempSync(join(tmpdir(), 'sin-secretos-'));
  temporales.push(dir);
  for (const [ruta, contenido] of Object.entries(archivos)) {
    const completa = join(dir, ruta);
    mkdirSync(dirname(completa), { recursive: true });
    writeFileSync(completa, contenido);
  }
  return dir;
}

function correr(cwd: string) {
  const resultado = spawnSync('bash', [SCRIPT], { cwd, encoding: 'utf8' });
  return { codigo: resultado.status, salida: resultado.stdout + resultado.stderr };
}

function workflow(linea: string): string {
  return `name: w\non: push\njobs:\n  j:\n    runs-on: ubuntu-latest\n    steps:\n      - run: echo hola\n        env:\n          X: ${linea}\n`;
}

describe('scripts/ci/sin-secretos-supabase.sh', () => {
  it.each([
    ['secrets.SUPABASE_X', workflow('${{ secrets.SUPABASE_X }}')],
    ['secrets.supabase_x', workflow('${{ secrets.supabase_x }}')],
    ["secrets['SUPABASE_X']", workflow("${{ secrets['SUPABASE_X'] }}")],
    ['secrets[ "SUPABASE_X"]', workflow('${{ secrets[ "SUPABASE_X"] }}')],
    ['toJSON(secrets)', workflow('${{ toJSON(secrets) }}')],
    [
      'secrets: inherit',
      'name: w\non: push\njobs:\n  j:\n    uses: ./.github/workflows/otro.yml\n    secrets: inherit\n',
    ],
  ])('falla con %s en un workflow', (_caso, contenido) => {
    const { codigo, salida } = correr(directorio({ '.github/workflows/w.yml': contenido }));
    expect(codigo, salida).toBe(1);
    expect(salida).toContain('.github/workflows/w.yml');
  });

  it('falla si el secreto está en una acción compuesta', () => {
    const accion =
      'name: a\nruns:\n  using: composite\n  steps:\n    - run: echo ${{ secrets.SUPABASE_SERVICE_ROLE }}\n      shell: bash\n';
    const { codigo, salida } = correr(directorio({ '.github/actions/a/action.yml': accion }));
    expect(codigo, salida).toBe(1);
    expect(salida).toContain('.github/actions/a/action.yml');
  });

  it('pasa con secretos que no son de Supabase', () => {
    const { codigo, salida } = correr(
      directorio({ '.github/workflows/w.yml': workflow('${{ secrets.OTRO }}') }),
    );
    expect(codigo, salida).toBe(0);
  });

  it('permite secrets.SUPABASE_* y el entorno produccion solo en deploy-produccion.yml', () => {
    const deploy =
      'name: d\non: push\njobs:\n  j:\n    runs-on: ubuntu-latest\n    environment: produccion\n    steps:\n      - run: echo hola\n        env:\n          X: ${{ secrets.SUPABASE_ACCESS_TOKEN }}\n';
    const { codigo, salida } = correr(
      directorio({ '.github/workflows/deploy-produccion.yml': deploy }),
    );
    expect(codigo, salida).toBe(0);
  });

  it.each([
    [
      'otro nombre de archivo',
      '.github/workflows/deploy-produccion.yaml',
      '${{ secrets.SUPABASE_X }}',
    ],
    ['otra carpeta', '.github/actions/deploy-produccion.yml', '${{ secrets.SUPABASE_X }}'],
    [
      'toJSON(secrets) en el permitido',
      '.github/workflows/deploy-produccion.yml',
      '${{ toJSON(secrets) }}',
    ],
  ])('falla con %s', (_caso, ruta, linea) => {
    const { codigo, salida } = correr(directorio({ [ruta]: workflow(linea) }));
    expect(codigo, salida).toBe(1);
    expect(salida).toContain(ruta);
  });

  it.each([
    ['environment: produccion', '    environment: produccion\n'],
    ["environment: 'produccion'", "    environment: 'produccion'\n"],
    ['environment con name', '    environment:\n      name: produccion\n'],
    ['environment en flow style', '    environment: { name: produccion, url: https://x.test }\n'],
    ['environment con comillas dobles', '    environment: "produccion"\n'],
  ])('falla si otro workflow usa el entorno (%s)', (_caso, entorno) => {
    const contenido = `name: w\non: push\njobs:\n  j:\n    runs-on: ubuntu-latest\n${entorno}    steps:\n      - run: echo hola\n`;
    const { codigo, salida } = correr(directorio({ '.github/workflows/w.yml': contenido }));
    expect(codigo, salida).toBe(1);
    expect(salida).toContain('.github/workflows/w.yml');
  });

  it.each([
    ['secrets[variable]', '${{ secrets[matrix.nombre] }}'],
    ['secrets[format(...)]', "${{ secrets[format('SUPA{0}', 'BASE_X')] }}"],
    ['secrets[env.X]', '${{ secrets[ env.X ] }}'],
  ])('falla con un índice no literal (%s), aun en deploy-produccion.yml', (_caso, linea) => {
    for (const ruta of ['.github/workflows/w.yml', '.github/workflows/deploy-produccion.yml']) {
      const { codigo, salida } = correr(directorio({ [ruta]: workflow(linea) }));
      expect(codigo, salida).toBe(1);
      expect(salida).toContain(ruta);
    }
  });

  it('falla con secrets: inherit dentro de deploy-produccion.yml', () => {
    const contenido =
      'name: d\non: push\njobs:\n  j:\n    uses: ./.github/workflows/otro.yml\n    secrets: inherit\n';
    const { codigo, salida } = correr(
      directorio({ '.github/workflows/deploy-produccion.yml': contenido }),
    );
    expect(codigo, salida).toBe(1);
    expect(salida).toContain('.github/workflows/deploy-produccion.yml');
  });

  it('pasa si no hay carpeta .github', () => {
    const { codigo, salida } = correr(directorio({ 'README.txt': 'nada' }));
    expect(codigo, salida).toBe(0);
    expect(salida).toContain('no hay workflows');
  });

  it('pasa sobre el repo real', () => {
    const { codigo, salida } = correr(RAIZ_REPO);
    expect(codigo, salida).toBe(0);
  });
});
