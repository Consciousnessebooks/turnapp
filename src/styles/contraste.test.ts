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
// Pantallas (landing, login) y piezas de la app (banner de versión nueva), desde la 1b-3.
const MODULOS_PANTALLAS = import.meta.glob<string>(
  ['../features/**/*.module.css', '../app/**/*.module.css'],
  { query: '?raw', import: 'default', eager: true },
);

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
  // Logo (ícono blanco sobre el gradiente cyan o violeta): ícono, >= 3:1 en los dos extremos
  ['blanco', '--primary', GRANDE],
  ['blanco', '--primary-2', GRANDE],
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

// Fondo de un Badge: `color-mix(in srgb, color 9%, transparent)` sobre la superficie.
const PLANES = ['4', '3', '2', '1', 'mas', 'sin'] as const;
const SUPERFICIES = ['--card', '--bg'] as const;

describe('badges: token -text sobre la superficie y sobre su fondo al 9 %', () => {
  const casos = PLANES.flatMap((plan) =>
    SUPERFICIES.flatMap((sup) => [
      [`--plan-${plan}-text`, sup, null],
      [`--plan-${plan}-text`, sup, `--plan-${plan}`],
    ]),
  ) as [string, string, string | null][];

  it.each(casos)('%s sobre %s (mezcla al 9 %% de %s) llega a 4,5:1', (texto, sup, mezcla) => {
    const fondo = mezcla ? sobre(color(mezcla), 0.09, color(sup)) : color(sup);
    expect(contraste(color(texto), fondo)).toBeGreaterThanOrEqual(TEXTO);
  });

  it.each(SUPERFICIES)('--warning-text-on-bg sobre %s y sobre el 9 %% de --warning', (sup) => {
    expect(contraste(color('--warning-text-on-bg'), color(sup))).toBeGreaterThanOrEqual(TEXTO);
    const fondo = sobre(color('--warning'), 0.09, color(sup));
    expect(contraste(color('--warning-text-on-bg'), fondo)).toBeGreaterThanOrEqual(TEXTO);
  });

  it.each(SUPERFICIES)('--danger-text-on-bg sobre el 9 %% de --danger encima de %s', (sup) => {
    const fondo = sobre(color('--danger'), 0.09, color(sup));
    expect(contraste(color('--danger-text-on-bg'), fondo)).toBeGreaterThanOrEqual(TEXTO);
  });

  it.each(SUPERFICIES)(
    '--primary-text, --success-text sobre el 9 %% de su color encima de %s',
    (sup) => {
      for (const [texto, base] of [
        ['--primary-text', '--primary'],
        ['--success-text', '--success'],
      ] as const) {
        const fondo = sobre(color(base), 0.09, color(sup));
        expect(contraste(color(texto), fondo), texto).toBeGreaterThanOrEqual(TEXTO);
      }
    },
  );

  it('--warning-text (#b45309) sobre el 9 % de --warning en --bg NO llega: por eso -on-bg', () => {
    const fondo = sobre(color('--warning'), 0.09, color('--bg'));
    expect(contraste(color('--warning-text'), fondo)).toBeLessThan(TEXTO);
  });
});

describe('anillo de foco (--focus-color y --focus-on-color, >= 3:1)', () => {
  it('los tokens existen con el valor esperado', () => {
    expect(TOKENS.get('--focus-color')).toBe('var(--primary-2)');
    expect(TOKENS.get('--focus-on-color')).toBe('#ffffff');
  });

  it.each([
    '--primary',
    '--primary-2',
    '--accent',
    '--toast-success',
    '--toast-info',
    '--toast-error',
  ])('--focus-on-color sobre %s', (fondo) => {
    expect(contraste(color('--focus-on-color'), color(fondo))).toBeGreaterThanOrEqual(GRANDE);
  });

  it.each(['--bg', '--card', '--primary-bg', '--admin-bg', '--dark-bg-1'])(
    '--focus-color sobre %s',
    (fondo) => {
      expect(contraste(color('--focus-color'), color(fondo))).toBeGreaterThanOrEqual(GRANDE);
    },
  );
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

// Landing, login y PaginaMensaje: fondo `linear-gradient(135deg, --dark-bg-1, --dark-bg-2)` con
// tarjetas y cajas translúcidas encima. Se mide sobre los dos extremos del gradiente, con la
// capa translúcida ya mezclada.
const FONDOS_OSCUROS = ['--dark-bg-1', '--dark-bg-2'] as const;
const BLANCO: Rgb = [255, 255, 255];

/** Capas translúcidas de los CSS Modules de pantallas (color y alfa tal cual están en el CSS). */
const CAPAS = {
  fondo: null, // directo sobre el gradiente
  tarjeta: [BLANCO, 0.04], // .tarjeta de Ingresar y PaginaMensaje, .ctaSecundario de Landing
  funcion: [BLANCO, 0.03], // .funcion de Landing
  insignia: [[8, 145, 178] as Rgb, 0.08], // .valor de Landing ("Pensado para profesionales...")
} as const satisfies Record<string, readonly [Rgb, number] | null>;

function fondoOscuro(capa: keyof typeof CAPAS, base: (typeof FONDOS_OSCUROS)[number]): Rgb {
  const encima = CAPAS[capa];
  return encima ? sobre(encima[0], encima[1], color(base)) : color(base);
}

type ParOscuro = [texto: string, capa: keyof typeof CAPAS, minimo: number, donde: string];

const PARES_OSCUROS: ParOscuro[] = [
  ['--on-dark-primary-text', 'insignia', TEXTO, 'Landing .valor (12px)'],
  // El mismo cyan claro sobre el resto de los fondos de la landing, por si se reusa.
  ['--on-dark-primary-text', 'fondo', TEXTO, 'Landing, fondo directo'],
  ['--on-dark-primary-text', 'funcion', TEXTO, 'Landing, tarjetas de funciones'],
  ['--on-dark-primary-text', 'tarjeta', TEXTO, 'Landing .ctaSecundario y tarjetas'],
  ['--on-dark-text-2', 'fondo', TEXTO, 'Landing .bajada, .pie a; Ingresar .volver, .subtitulo'],
  ['--on-dark-text-2', 'funcion', TEXTO, 'Landing .funcionTexto (12px)'],
  ['--on-dark-text-2', 'tarjeta', TEXTO, 'Ingresar .etiqueta, .olvide; PaginaMensaje .texto'],
  ['--on-dark-text', 'fondo', TEXTO, 'Landing y Ingresar, texto base'],
  ['--on-dark-text', 'tarjeta', TEXTO, 'PaginaMensaje, Landing .ctaSecundario'],
  ['--on-dark-text', 'funcion', TEXTO, 'Landing .funcionTitulo'],
  ['#fca5a5', 'tarjeta', TEXTO, 'Ingresar .error (13px, role="alert")'],
  ['--primary', 'funcion', GRANDE, 'Landing .icono (ícono)'],
  // Título con gradiente (`background-clip: text`, texto grande de 32px o más): cada parada.
  ['#0891b2', 'fondo', GRANDE, 'Landing .gradiente, parada 1 de --hero-gradient'],
  ['#06b6d4', 'fondo', GRANDE, 'Landing .gradiente, parada 2 de --hero-gradient'],
  ['#7c3aed', 'fondo', GRANDE, 'Landing .gradiente, parada 3 de --hero-gradient'],
];

describe('pantallas sobre fondo oscuro (landing, login, PaginaMensaje)', () => {
  it('--on-dark-primary-text existe con su valor y la insignia de la landing lo usa', () => {
    expect(TOKENS.get('--on-dark-primary-text')).toBe('#67e8f9');
    const landing = MODULOS_PANTALLAS['../features/landing/Landing.module.css'] ?? '';
    expect(landing).toMatch(/\.valor\s*\{[^}]*color\s*:\s*var\(--on-dark-primary-text\)\s*;/);
  });

  it('--hero-gradient tiene las tres paradas medidas', () => {
    expect(TOKENS.get('--hero-gradient')).toBe(
      'linear-gradient(135deg, #0891b2, #06b6d4, #7c3aed)',
    );
  });

  it('las capas translúcidas medidas son las que están en los CSS Modules', () => {
    const landing = Object.entries(MODULOS_PANTALLAS).find(([a]) =>
      a.endsWith('Landing.module.css'),
    );
    const ingresar = Object.entries(MODULOS_PANTALLAS).find(([a]) =>
      a.endsWith('Ingresar.module.css'),
    );
    expect(landing?.[1]).toContain('background: rgba(8, 145, 178, 0.08);');
    expect(landing?.[1]).toContain('background: rgba(255, 255, 255, 0.03);');
    expect(landing?.[1]).toContain('background: rgba(255, 255, 255, 0.04);');
    expect(ingresar?.[1]).toContain('background: rgba(255, 255, 255, 0.04);');
    expect(MODULOS_UI['../components/ui/PaginaMensaje.module.css']).toContain(
      'background: rgba(255, 255, 255, 0.04);',
    );
  });

  const casos = PARES_OSCUROS.flatMap(([texto, capa, minimo, donde]) =>
    FONDOS_OSCUROS.map((base) => [texto, capa, base, minimo, donde] as const),
  );

  it.each(casos)('%s sobre %s encima de %s llega a %s:1 (%s)', (texto, capa, base, minimo) => {
    expect(contraste(color(texto), fondoOscuro(capa, base))).toBeGreaterThanOrEqual(minimo);
  });
});

describe('banner "Hay una versión nueva" (BannerActualizacion.module.css)', () => {
  it('usa blanco sobre --toast-info (par medido arriba) y el fondo es el token', () => {
    const css = MODULOS_PANTALLAS['../app/BannerActualizacion.module.css'] ?? '';
    expect(css).toContain('background: var(--toast-info);');
    expect(css).toContain('color: #ffffff;');
    expect(contraste(BLANCO, color('--toast-info'))).toBeGreaterThanOrEqual(TEXTO);
  });

  it('el banner es .superficie-color: el anillo de foco pasa a --focus-on-color', () => {
    // El componente agrega la clase global; acá se mide el anillo blanco sobre el banner.
    expect(contraste(color('--focus-on-color'), color('--toast-info'))).toBeGreaterThanOrEqual(
      GRANDE,
    );
  });
});

/** Cuerpo de la primera regla `selector { ... }` de un CSS (sin comentarios). */
function regla(css: string, selector: string): string {
  const sinComentarios = css.replace(/\/\*[\s\S]*?\*\//g, '');
  const escapado = selector.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  const encontrada = new RegExp(`(?:^|\\n)${escapado}\\s*\\{([^}]*)\\}`).exec(sinComentarios);
  return encontrada?.[1] ?? '';
}

const CSS_INGRESAR = MODULOS_PANTALLAS['../features/auth/Ingresar.module.css'] ?? '';
const CSS_LANDING = MODULOS_PANTALLAS['../features/landing/Landing.module.css'] ?? '';
const CSS_BANNER = MODULOS_PANTALLAS['../app/BannerActualizacion.module.css'] ?? '';
const CSS_PAGINA_MENSAJE = MODULOS_UI['../components/ui/PaginaMensaje.module.css'] ?? '';

describe('anillo de foco en pantallas oscuras (blanco, >= 3:1)', () => {
  it.each([
    ['Ingresar.module.css', CSS_INGRESAR],
    ['Landing.module.css', CSS_LANDING],
    ['PaginaMensaje.module.css', CSS_PAGINA_MENSAJE],
  ])('%s redefine --focus-color a --focus-on-color en .pagina', (_archivo, css) => {
    expect(regla(css, '.pagina')).toMatch(/--focus-color\s*:\s*var\(--focus-on-color\)\s*;/);
  });

  // El anillo se dibuja con `outline-offset: 2px`: lo que queda al lado es la capa (tarjeta,
  // función, insignia) o el fondo directo.
  const casos = (Object.keys(CAPAS) as (keyof typeof CAPAS)[]).flatMap((capa) =>
    FONDOS_OSCUROS.map((base) => [capa, base] as const),
  );

  it.each(casos)('--focus-on-color sobre %s encima de %s', (capa, base) => {
    expect(contraste(color('--focus-on-color'), fondoOscuro(capa, base))).toBeGreaterThanOrEqual(
      GRANDE,
    );
  });

  it('el anillo cyan sobre la tarjeta en --dark-bg-2 NO llega: por eso va blanco', () => {
    expect(contraste(color('--primary-2'), fondoOscuro('tarjeta', '--dark-bg-2'))).toBeLessThan(
      GRANDE,
    );
  });
});

describe('borde de los campos del login (--dark-input-border, >= 3:1)', () => {
  it('el token existe y .campo lo usa', () => {
    expect(TOKENS.get('--dark-input-border')).toBe('#64748b');
    expect(regla(CSS_INGRESAR, '.campo')).toMatch(
      /border\s*:\s*1px solid var\(--dark-input-border\)\s*;/,
    );
  });

  it.each(FONDOS_OSCUROS)('sobre la tarjeta encima de %s', (base) => {
    expect(
      contraste(color('--dark-input-border'), fondoOscuro('tarjeta', base)),
    ).toBeGreaterThanOrEqual(GRANDE);
  });

  it('contra el fondo del propio campo (--dark-input)', () => {
    expect(contraste(color('--dark-input-border'), color('--dark-input'))).toBeGreaterThanOrEqual(
      GRANDE,
    );
  });

  it('al enfocar, el borde pasa a --primary (>= 3:1 sobre la tarjeta en los dos extremos)', () => {
    expect(regla(CSS_INGRESAR, '.campo:focus-visible')).toMatch(
      /border-color\s*:\s*var\(--primary\)\s*;/,
    );
    for (const base of FONDOS_OSCUROS) {
      expect(contraste(color('--primary'), fondoOscuro('tarjeta', base))).toBeGreaterThanOrEqual(
        GRANDE,
      );
    }
  });

  it('la región del error no se oculta con display: none (sigue en el árbol de accesibilidad)', () => {
    // La regla existe (si el selector no se encontrara, el `not.toMatch` pasaría solo).
    expect(regla(CSS_INGRESAR, '.error:empty')).toMatch(/\S/);
    expect(regla(CSS_INGRESAR, '.error:empty')).not.toMatch(/display\s*:\s*none/);
    expect(regla(CSS_INGRESAR, '.error')).not.toMatch(/display\s*:\s*none/);
  });
});

describe('botón "Actualizar" del banner', () => {
  it('borde blanco opaco, >= 3:1 sobre --toast-info', () => {
    expect(regla(CSS_BANNER, '.boton')).toMatch(/border\s*:\s*1px solid #ffffff\s*;/);
    expect(contraste(BLANCO, color('--toast-info'))).toBeGreaterThanOrEqual(GRANDE);
  });

  it('deshabilitado ("Actualizando...") no baja la opacidad: el texto queda en 4,5:1', () => {
    expect(regla(CSS_BANNER, '.boton:disabled')).toMatch(/cursor\s*:\s*wait/);
    expect(regla(CSS_BANNER, '.banner')).toMatch(/\S/);
    expect(regla(CSS_BANNER, '.boton:disabled')).not.toMatch(/opacity/);
    expect(regla(CSS_BANNER, '.boton')).not.toMatch(/opacity/);
    expect(regla(CSS_BANNER, '.banner')).not.toMatch(/opacity/);
  });
});

describe('CSS Modules de src/components/ui, src/features y src/app', () => {
  // Colores de texto que dependen de props (los elige quien usa el componente): no se pueden
  // medir acá. Badge recibe `textColor` (tokens -text) y StatCard usa el color brillante en
  // texto grande (cubierto arriba con los colores de estado).
  const DINAMICOS = new Set(['var(--badge-text)', 'var(--stat-color)']);
  const CUBIERTOS = new Set(
    PARES.map(([texto]) => (texto.startsWith('--') ? `var(${texto})` : texto)).flatMap((t) =>
      t === 'blanco' || t === '#ffffff' ? ['#ffffff', '#fff', 'blanco'] : [t],
    ),
  );

  // Colores de pantallas sobre fondo oscuro, medidos en PARES_OSCUROS.
  for (const [texto] of PARES_OSCUROS) {
    CUBIERTOS.add(texto.startsWith('--') ? `var(${texto})` : texto);
  }

  const modulos = [...Object.entries(MODULOS_UI), ...Object.entries(MODULOS_PANTALLAS)];

  it('hay CSS Modules para revisar', () => {
    // Badge, Btn, Logo, Modal, PaginaMensaje, PushPill, StatCard, Tabs, Toast.
    expect(Object.keys(MODULOS_UI).length).toBeGreaterThanOrEqual(9);
    expect(Object.keys(MODULOS_PANTALLAS).sort()).toEqual(
      expect.arrayContaining([
        '../app/BannerActualizacion.module.css',
        '../features/auth/Ingresar.module.css',
        '../features/landing/Landing.module.css',
      ]),
    );
  });

  it.each(modulos)('%s solo usa colores de texto con par medido', (archivo, contenido) => {
    expect(contenido, `${archivo} vacío`).toMatch(/color\s*:/);
    const css = contenido.replace(/\/\*[\s\S]*?\*\//g, '');
    const usados = [...css.matchAll(/(?:^|[\s;{])color\s*:\s*([^;]+);/g)].map((m) =>
      (m[1] ?? '').trim().toLowerCase(),
    );
    for (const valor of usados) {
      // `transparent` solo vale en texto con gradiente (`background-clip: text`), cuyas paradas
      // se miden en PARES_OSCUROS.
      const gradiente = valor === 'transparent' && /background-clip\s*:\s*text/.test(css);
      expect(
        CUBIERTOS.has(valor) || DINAMICOS.has(valor) || gradiente,
        `${archivo}: color ${valor}`,
      ).toBe(true);
    }
  });

  // Los anillos de foco que redefine un módulo también tienen que estar medidos (>= 3:1).
  const FOCOS_MEDIDOS = new Set(
    PARES.filter(([, , minimo]) => minimo === GRANDE).map(([t]) => `var(${t})`),
  );
  FOCOS_MEDIDOS.add('var(--focus-on-color)');
  FOCOS_MEDIDOS.add('var(--focus-color)');

  it.each(modulos)('%s solo redefine --focus-color con colores medidos', (archivo, contenido) => {
    const css = contenido.replace(/\/\*[\s\S]*?\*\//g, '');
    for (const [, valor = ''] of css.matchAll(/--focus-color\s*:\s*([^;]+);/g)) {
      expect(FOCOS_MEDIDOS.has(valor.trim()), `${archivo}: --focus-color ${valor}`).toBe(true);
    }
  });
});
