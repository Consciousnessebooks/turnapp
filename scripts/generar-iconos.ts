// Genera los íconos de la PWA a partir del logo del prototipo (cuadrado con gradiente y el ícono
// Calendar de lucide en blanco) rasterizando SVG con el Chromium de Playwright.
// Uso: `npm run iconos` (o `node scripts/generar-iconos.ts`). Los PNG se versionan en public/icons/.
// Requisitos de ESPECIFICACION §7.2: 192/512 `any`; 192/512 `maskable` en archivos distintos con
// el dibujo dentro de la zona segura (círculo de radio 40 %); apple-touch-icon 180 sin
// transparencia con fondo #0891b2; badge 96 monocromo (para los avisos de la Fase 6).
import { mkdirSync, writeFileSync } from 'node:fs';
import { chromium } from '@playwright/test';

const COLOR_INICIO = '#0891b2';
const COLOR_FIN = '#0e7490';

// Trazos del ícono Calendar de lucide-react 0.383.0 (grilla de 24, ISC).
const CALENDARIO = [
  '<path d="M8 2v4"/>',
  '<path d="M16 2v4"/>',
  '<rect width="18" height="18" x="3" y="4" rx="2"/>',
  '<path d="M3 10h18"/>',
].join('');

interface Diseno {
  archivo: string;
  tam: number;
  /** Radio de las esquinas del fondo, en fracción del lado (0 = sangrado completo). */
  redondeo: number;
  /** Lado del glifo (grilla de 24) en fracción del lado del ícono. */
  glifo: number;
  fondo: 'gradiente' | 'transparente';
  grosor: number;
}

const DISENOS: Diseno[] = [
  { archivo: 'icono-192.png', tam: 192, redondeo: 0.22, glifo: 0.5, fondo: 'gradiente', grosor: 2 },
  { archivo: 'icono-512.png', tam: 512, redondeo: 0.22, glifo: 0.5, fondo: 'gradiente', grosor: 2 },
  // Zona segura: el glifo (≈ 20×22 de 24 con el trazo) mide 0,4 × 22/24 ≈ 0,37 del lado; su
  // semidiagonal (≈ 0,25 del lado) queda bien dentro del radio seguro de 0,40.
  {
    archivo: 'icono-maskable-192.png',
    tam: 192,
    redondeo: 0,
    glifo: 0.4,
    fondo: 'gradiente',
    grosor: 2,
  },
  {
    archivo: 'icono-maskable-512.png',
    tam: 512,
    redondeo: 0,
    glifo: 0.4,
    fondo: 'gradiente',
    grosor: 2,
  },
  // iOS redondea solo y pinta de negro lo transparente: fondo lleno, sin esquinas.
  {
    archivo: 'apple-touch-icon-180.png',
    tam: 180,
    redondeo: 0,
    glifo: 0.5,
    fondo: 'gradiente',
    grosor: 2,
  },
  // Badge: solo la silueta blanca sobre transparente (Android usa el canal alfa).
  {
    archivo: 'badge-96.png',
    tam: 96,
    redondeo: 0,
    glifo: 0.85,
    fondo: 'transparente',
    grosor: 2.5,
  },
];

function svg(d: Diseno): string {
  const lado = d.tam;
  const escala = (lado * d.glifo) / 24;
  const desplazamiento = (lado - 24 * escala) / 2;
  const cuadrado = `width="${String(lado)}" height="${String(lado)}"`;
  // Fondo lleno #0891b2 debajo del gradiente solo si no hay esquinas redondeadas (así el ícono
  // de Apple no tiene un solo píxel transparente); con esquinas, quedan transparentes.
  const base = d.redondeo === 0 ? `<rect ${cuadrado} fill="${COLOR_INICIO}"/>` : '';
  const fondo =
    d.fondo === 'gradiente'
      ? `${base}<rect ${cuadrado} rx="${String(lado * d.redondeo)}" fill="url(#g)"/>`
      : '';
  return [
    `<svg xmlns="http://www.w3.org/2000/svg" width="${String(lado)}" height="${String(lado)}" viewBox="0 0 ${String(lado)} ${String(lado)}">`,
    `<defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1">`,
    `<stop offset="0" stop-color="${COLOR_INICIO}"/><stop offset="1" stop-color="${COLOR_FIN}"/>`,
    `</linearGradient></defs>`,
    fondo,
    `<g transform="translate(${String(desplazamiento)} ${String(desplazamiento)}) scale(${String(escala)})"`,
    ` fill="none" stroke="#ffffff" stroke-width="${String(d.grosor)}" stroke-linecap="round" stroke-linejoin="round">`,
    CALENDARIO,
    `</g></svg>`,
  ].join('');
}

/** Logo vectorial (favicon y fuente de referencia): mismo dibujo que el ícono `any`. */
function logoSvg(): string {
  const base = DISENOS[0];
  if (!base) throw new Error('falta el diseño base');
  return `${svg({ ...base, tam: 100 })}\n`;
}

async function main(): Promise<void> {
  const carpeta = new URL('../public/icons/', import.meta.url);
  mkdirSync(carpeta, { recursive: true });
  writeFileSync(new URL('logo.svg', carpeta), logoSvg());
  writeFileSync(new URL('../public/favicon.svg', import.meta.url), logoSvg());

  const navegador = await chromium.launch();
  try {
    for (const d of DISENOS) {
      const pagina = await navegador.newPage({
        viewport: { width: d.tam, height: d.tam },
        deviceScaleFactor: 1,
      });
      await pagina.setContent(
        `<!doctype html><html><body style="margin:0;background:transparent">${svg(d)}</body></html>`,
      );
      const png = await pagina.locator('svg').screenshot({
        type: 'png',
        omitBackground: d.fondo === 'transparente' || d.redondeo > 0,
      });
      writeFileSync(new URL(d.archivo, carpeta), png);
      await pagina.close();
      console.log(`public/icons/${d.archivo} (${String(d.tam)}x${String(d.tam)})`);
    }
  } finally {
    await navegador.close();
  }
}

await main();
