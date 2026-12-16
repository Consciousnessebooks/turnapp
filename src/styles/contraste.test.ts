import TOKENS_CSS from './tokens.css?raw';
import { describe, it, expect } from 'vitest';

// Contraste WCAG 2.x de cada par de colores usado (ESPECIFICACION §4.1 y §4.10).
// Texto normal >= 4,5:1; texto grande, íconos y anillos de foco >= 3:1 (WCAG 1.4.3 y 1.4.11).

// Sin node:fs: este archivo se revisa con el tsconfig del navegador. Vite lee los CSS en crudo.
const MODULOS_UI = import.meta.glob<string>('../components/ui/*.module.css', {
  query: '?raw',
  import: 'default',
  eager: true,
});

/** Tokens con valor hex (los gradientes y rgba se resuelven a mano abajo). */
function leerTokens(css: string): Map<string, string> {
  const tokens = new Map<string, string>();
  const sinComentarios = css.replace(/\/\*[\s\S]*?\*\//g, '');
  for (const [, nombre, valor] of sinComentarios.matchAll(/(--[\w-]+)\s*:\s*([^;]+);/g)) {
    if (nombre && valor) tokens.set(nombre, valor.trim());
  }
  return tokens;
}

const TOKENS = leerTokens(TOKENS_CSS);

type Rgb = [number, number, number];

function hexARgb(hex: string): Rgb {
  const limpio = hex.replace('#', '');
  const largo = limpio.length === 3 ? limpio.replace(/./g, '$&$&') : limpio;
  if (!/^[0-9a-f]{6}$/i.test(largo)) throw new Error(`color inválido: ${hex}`);
  return [0, 2, 4].map((i) => parseInt(largo.slice(i, i + 2), 16)) as Rgb;
}

function luminancia([r, g, b]: Rgb): number {
  const canal = (c: number) => {
    const s = c / 255;
    return s <= 0.04045 ? s / 12.92 : ((s + 0.055) / 1.055) ** 2.4;
  };
  return 0.2126 * canal(r) + 0.7152 * canal(g) + 0.0722 * canal(b);
}

function contraste(a: Rgb, b: Rgb): number {
  const [l1, l2] = [luminancia(a), luminancia(b)].sort((x, y) => y - x) as [number, number];
  return (l1 + 0.05) / (l2 + 0.05);
}

/** Mezcla un color con alfa sobre un fondo opaco. */
function sobre(color: Rgb, alfa: number, fondo: Rgb): Rgb {
  return color.map((c, i) => Math.round(c * alfa + (fondo[i] ?? 0) * (1 - alfa))) as Rgb;
}

/** Acepta `--token`, `#hex` o `blanco`. */
function color(ref: string): Rgb {
  if (ref === 'blanco') return [255, 255, 255];
  if (ref.startsWith('#')) return hexARgb(ref);
  const valor = TOKENS.get(ref);
  if (!valor) throw new Error(`token inexistente en tokens.css: ${ref}`);
  if (valor.startsWith('var(')) return color(valor.slice(4, -1).trim());
  return hexARgb(valor);
}

const TEXTO = 4.5;
const GRANDE = 3; // texto grande, íconos, bordes y anillos de foco

type Par = [texto: string, fondo: string, minimo: number];

const PARES: Par[] = [
  // Texto sobre fondos claros
  ...['--ink', '--text', '--text-2', '--text-3'].flatMap((t): Par[] => [
    [t, '--bg', TEXTO],
    [t, '--card', TEXTO],
  ]),
  ['--ink', '--divider', TEXTO], // botón cerrar del Modal en hover
  ['--primary-text', '--card', TEXTO],
  ['--primary-text', '--bg', TEXTO],
  ['--primary-text', '--primary-bg', TEXTO],
  ['--success-text', '--card', TEXTO],
  ['--success-text', '--success-bg', TEXTO],
  ['--warning-text', '--card', TEXTO],
  ['--warning-text', '--warning-bg', TEXTO],
  ['--danger-text', '--card', TEXTO],
  ['--danger-text-on-bg', '--danger-bg', TEXTO],
  // Fondos oscuros (landing, login, aviso en primer plano)
  ...['--on-dark-text', '--on-dark-text-2', '--muted'].flatMap((t): Par[] => [
    [t, '--dark-bg-1', TEXTO],
    [t, '--dark-bg-2', TEXTO],
    [t, '--dark-input', TEXTO],
  ]),
  // Super Admin
  ['--admin-tab-inactive', '--admin-bg', TEXTO],
  ['--admin-tab-inactive', '--admin-header', TEXTO],
  ['--on-dark-text', '--admin-header', TEXTO],
  // Texto blanco sobre color
  ['blanco', '--toast-success', TEXTO],
  ['blanco', '--toast-info', TEXTO],
  ['blanco', '--toast-error', TEXTO],
  ['blanco', '#0e7490', TEXTO], // --btn-primary, extremo inicial
  ['blanco', '#155e75', TEXTO], // --btn-primary, extremo final
  ['blanco', '--accent', TEXTO], // --btn-accent, extremo inicial
  ['blanco', '--accent-2', TEXTO], // --btn-accent, extremo final
  ['blanco', '--danger', TEXTO], // contador de alertas de Tabs (12px)
  // Valor de StatCard (22px/800: texto grande) con los colores brillantes
  ['--primary', '--card', GRANDE],
  ['--success', '--card', GRANDE],
  ['--warning', '--card', GRANDE],
  ['--danger', '--card', GRANDE],
  ['--accent', '--card', GRANDE],
  // Anillos de foco (WCAG 2.4.13 / 1.4.11)
  ['--primary-2', '--card', GRANDE],
  ['--primary-2', '--bg', GRANDE],
  ['--primary-2', '--dark-bg-1', GRANDE],
  ['--primary-2', '--dark-bg-2', GRANDE],
  ['--primary', '--dark-input', GRANDE], // cerrar del aviso en primer plano
  ['--admin-accent-2', '--admin-header', GRANDE], // pestañas admin
  // Página offline (public/offline.css, colores fijos tomados de los tokens)
  ['#334155', '#ffffff', TEXTO],
  ['#0f172a', '#ffffff', TEXTO],
  ['#ffffff', '#0e7490', TEXTO],
  ['#0f172a', '#ffffff', GRANDE], // foco del botón
];

describe('tokens.css', () => {
  it('se leyó el archivo (vitest.config.ts procesa los CSS con ?raw)', () => {
    expect(TOKENS_CSS).toContain(':root');
    expect(TOKENS.size).toBeGreaterThan(40);
  });

  it('existen todos los tokens de §4.1 con su valor', () => {
    const esperados: Record<string, string> = {
      '--bg': '#f8fafc',
      '--card': '#ffffff',
      '--ink': '#0f172a',
      '--text': '#334155',
      '--text-2': '#475569',
      '--text-3': '#64748b',
      '--muted': '#94a3b8',
      '--primary': '#0891b2',
      '--primary-2': '#0e7490',
      '--primary-bg': '#ecfeff',
      '--primary-text': '#0e7490',
      '--success-text': '#047857',
      '--warning-text': '#b45309',
      '--danger-text': '#dc2626',
      '--on-dark-text-2': '#94a3b8',
      '--admin-tab-inactive': '#a78bfa',
      '--toast-success': '#047857',
      '--toast-info': '#0e7490',
      '--toast-error': '#dc2626',
      '--btn-primary': 'linear-gradient(135deg, #0e7490, #155e75)',
    };
    for (const [nombre, valor] of Object.entries(esperados)) {
      expect(TOKENS.get(nombre), nombre).toBe(valor);
    }
  });
});

describe('contraste WCAG por par', () => {
  it('la fórmula da los valores de referencia', () => {
    expect(contraste([0, 0, 0], [255, 255, 255])).toBeCloseTo(21, 5);
    expect(contraste([255, 255, 255], [255, 255, 255])).toBeCloseTo(1, 5);
    // #767676 sobre blanco es el gris mínimo conocido que pasa AA (4,54:1).
    expect(contraste(hexARgb('#767676'), [255, 255, 255])).toBeCloseTo(4.54, 2);
  });

  it.each(PARES)('%s sobre %s llega a %s:1', (texto, fondo, minimo) => {
    expect(contraste(color(texto), color(fondo))).toBeGreaterThanOrEqual(minimo);
  });

  it('la campana del aviso (cyan sobre caja cyan al 15 % sobre --dark-input) llega a 3:1', () => {
    const caja = sobre([8, 145, 178], 0.15, color('--dark-input'));
    expect(contraste(color('--primary'), caja)).toBeGreaterThanOrEqual(GRANDE);
  });

  it('--on-primary-text-2 (blanco al 88 %) sobre los extremos del botón primario', () => {
    expect(TOKENS.get('--on-primary-text-2')).toBe('rgba(255, 255, 255, 0.88)');
    for (const fondo of ['#0e7490', '#155e75']) {
      const texto = sobre([255, 255, 255], 0.88, hexARgb(fondo));
      expect(contraste(texto, hexARgb(fondo))).toBeGreaterThanOrEqual(TEXTO);
    }
  });
});

describe('pares que NO llegan (documentan por qué existen los tokens -text)', () => {
  it('--muted sobre --bg no llega a 4,5:1: solo íconos y decoración', () => {
    expect(contraste(color('--muted'), color('--bg'))).toBeLessThan(TEXTO);
  });

  it('--danger sobre --danger-bg no llega a 4,5:1: por eso existe --danger-text-on-bg', () => {
    const valor = contraste(color('--danger'), color('--danger-bg'));
    expect(valor).toBeLessThan(TEXTO);
    expect(valor).toBeCloseTo(4.41, 1);
  });

  it('--primary sobre --card no llega a 4,5:1: el texto chico usa --primary-text', () => {
    expect(contraste(color('--primary'), color('--card'))).toBeLessThan(TEXTO);
  });
});

describe('CSS Modules de src/components/ui', () => {
  // Colores de texto que dependen de props (los elige quien usa el componente): no se pueden
  // medir acá. Badge recibe `textColor` (tokens -text) y StatCard usa el color brillante en
  // texto grande (cubierto arriba con los colores de estado).
  const DINAMICOS = new Set(['var(--badge-text)', 'var(--stat-color)']);
  const CUBIERTOS = new Set(
    PARES.map(([texto]) => (texto.startsWith('--') ? `var(${texto})` : texto)).flatMap((t) =>
      t === 'blanco' || t === '#ffffff' ? ['#ffffff', '#fff', 'blanco'] : [t],
    ),
  );

  const modulos = Object.entries(MODULOS_UI);

  it('hay CSS Modules para revisar', () => {
    // Los 7 componentes con estilos: Badge, Btn, Modal, PushPill, StatCard, Tabs, Toast.
    expect(modulos.length).toBeGreaterThanOrEqual(7);
  });

  it.each(modulos)('%s solo usa colores de texto con par medido', (archivo, contenido) => {
    expect(contenido, `${archivo} vacío`).toMatch(/color\s*:/);
    const css = contenido.replace(/\/\*[\s\S]*?\*\//g, '');
    const usados = [...css.matchAll(/(?:^|[\s;{])color\s*:\s*([^;]+);/g)].map((m) =>
      (m[1] ?? '').trim().toLowerCase(),
    );
    for (const valor of usados) {
      expect(CUBIERTOS.has(valor) || DINAMICOS.has(valor), `${archivo}: color ${valor}`).toBe(true);
    }
  });
});
