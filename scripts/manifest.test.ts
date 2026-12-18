import { existsSync, readFileSync, readdirSync } from 'node:fs';
import { inflateSync } from 'node:zlib';
import { describe, expect, it } from 'vitest';
import { MANIFEST } from './manifest.ts';

// Manifest único de §7.2. `id`, `scope` y `start_url` no se cambian nunca: si este test falla
// por esos campos, el cambio rompe instalaciones existentes.

const PUBLIC = new URL('../public/', import.meta.url);

interface Png {
  ancho: number;
  alto: number;
  tipoColor: number;
}

function leerPng(archivo: string): Png {
  const datos = readFileSync(new URL(archivo, PUBLIC));
  expect(datos.subarray(0, 8).toString('hex'), `${archivo}: firma PNG`).toBe('89504e470d0a1a0a');
  expect(datos.subarray(12, 16).toString('ascii'), `${archivo}: primer chunk`).toBe('IHDR');
  return {
    ancho: datos.readUInt32BE(16),
    alto: datos.readUInt32BE(20),
    tipoColor: datos[25] ?? -1,
  };
}

/** Píxeles RGBA de un PNG de 8 bits RGBA sin entrelazar (lo que genera scripts/generar-iconos.ts). */
function pixelesRgba(archivo: string): { ancho: number; alto: number; px: Uint8Array } {
  const datos = readFileSync(new URL(archivo, PUBLIC));
  const { ancho, alto, tipoColor } = leerPng(archivo);
  expect(datos[24], `${archivo}: profundidad`).toBe(8);
  expect(tipoColor, `${archivo}: RGBA`).toBe(6);
  expect(datos[28], `${archivo}: sin entrelazado`).toBe(0);
  const idat: Buffer[] = [];
  for (let pos = 8; pos < datos.length;) {
    const largo = datos.readUInt32BE(pos);
    const tipo = datos.subarray(pos + 4, pos + 8).toString('ascii');
    if (tipo === 'IDAT') idat.push(datos.subarray(pos + 8, pos + 8 + largo));
    pos += 12 + largo;
  }
  const crudo = inflateSync(Buffer.concat(idat));
  const bpp = 4;
  const fila = ancho * bpp;
  const px = new Uint8Array(fila * alto);
  for (let y = 0; y < alto; y++) {
    const filtro = crudo[y * (fila + 1)] ?? 0;
    for (let x = 0; x < fila; x++) {
      const valor = crudo[y * (fila + 1) + 1 + x] ?? 0;
      const a = x >= bpp ? (px[y * fila + x - bpp] ?? 0) : 0;
      const b = y > 0 ? (px[(y - 1) * fila + x] ?? 0) : 0;
      const c = x >= bpp && y > 0 ? (px[(y - 1) * fila + x - bpp] ?? 0) : 0;
      let pred = 0;
      if (filtro === 1) pred = a;
      else if (filtro === 2) pred = b;
      else if (filtro === 3) pred = Math.floor((a + b) / 2);
      else if (filtro === 4) {
        const p = a + b - c;
        const [pa, pb, pc] = [Math.abs(p - a), Math.abs(p - b), Math.abs(p - c)];
        pred = pa <= pb && pa <= pc ? a : pb <= pc ? b : c;
      }
      px[y * fila + x] = (valor + pred) & 0xff;
    }
  }
  return { ancho, alto, px };
}

describe('manifest (§7.2)', () => {
  it('tiene los valores exactos de la especificación', () => {
    expect(MANIFEST).toMatchObject({
      id: '/',
      name: 'TURNAPP',
      short_name: 'TURNAPP',
      lang: 'es-AR',
      dir: 'ltr',
      start_url: '/inicio?fuente=pwa',
      scope: '/',
      display: 'standalone',
      theme_color: '#0891b2',
      background_color: '#f8fafc',
      categories: ['medical', 'productivity'],
    });
  });

  it('la descripción está en español y no dice nada clínico ni del profesional', () => {
    const descripcion = MANIFEST.description ?? '';
    expect(descripcion.length).toBeGreaterThan(0);
    expect(descripcion).not.toMatch(/psic|terap|salud mental|clínic|paciente|diagn/i);
  });

  it('tiene 4 íconos: 192 y 512 any, 192 y 512 maskable, en archivos distintos', () => {
    const iconos = MANIFEST.icons ?? [];
    expect(iconos).toHaveLength(4);
    const combinaciones = iconos.map((i) => [i.sizes, i.purpose].join(' ')).sort();
    expect(combinaciones).toEqual([
      '192x192 any',
      '192x192 maskable',
      '512x512 any',
      '512x512 maskable',
    ]);
    const archivos = new Set(iconos.map((i) => i.src));
    expect(archivos.size).toBe(4);
    for (const icono of iconos) expect(icono.type).toBe('image/png');
  });

  it('cada ícono del manifest existe con las dimensiones declaradas', () => {
    for (const icono of MANIFEST.icons ?? []) {
      expect(icono.src.startsWith('/icons/'), icono.src).toBe(true);
      const png = leerPng(icono.src.slice(1));
      const [ancho, alto] = (icono.sizes ?? '').split('x').map(Number);
      expect(png.ancho, icono.src).toBe(ancho);
      expect(png.alto, icono.src).toBe(alto);
    }
  });

  it('screenshots válidas para la UI de instalación enriquecida (narrow y wide)', () => {
    const capturas = MANIFEST.screenshots ?? [];
    expect(capturas.map((c) => c.form_factor).sort()).toEqual(['narrow', 'narrow', 'wide']);
    const proporciones = new Map<string, number>();
    for (const c of capturas) {
      expect(c.src.startsWith('/capturas/'), c.src).toBe(true);
      expect(c.type).toBe('image/png');
      expect(c.label ?? '', c.src).not.toMatch(/psic|terap|salud mental|clínic|diagn/i);
      expect((c.label ?? '').length, c.src).toBeGreaterThan(0);
      const png = leerPng(c.src.slice(1));
      expect(`${String(png.ancho)}x${String(png.alto)}`, c.src).toBe(c.sizes);
      const [menor, mayor] = [png.ancho, png.alto].sort((a, b) => a - b) as [number, number];
      expect(menor, c.src).toBeGreaterThanOrEqual(320);
      expect(mayor, c.src).toBeLessThanOrEqual(3840);
      expect(mayor / menor, c.src).toBeLessThanOrEqual(2.3);
      const ff = c.form_factor ?? '';
      const previa = proporciones.get(ff);
      if (previa !== undefined) expect(png.ancho / png.alto, c.src).toBe(previa);
      else proporciones.set(ff, png.ancho / png.alto);
      if (ff === 'narrow') expect(png.alto, c.src).toBeGreaterThan(png.ancho);
      if (ff === 'wide') expect(png.ancho, c.src).toBeGreaterThan(png.alto);
      expect(readFileSync(new URL(c.src.slice(1), PUBLIC)).length, c.src).toBeLessThan(150 * 1024);
    }
  });

  it('shortcuts "Hoy" y "Agenda" con íconos existentes', () => {
    const atajos = MANIFEST.shortcuts ?? [];
    expect(atajos.map((a) => [a.name, a.url])).toEqual([
      ['Hoy', '/panel/hoy'],
      ['Agenda', '/panel/agenda'],
    ]);
    for (const atajo of atajos) {
      for (const icono of atajo.icons ?? []) {
        expect(existsSync(new URL(icono.src.slice(1), PUBLIC)), icono.src).toBe(true);
      }
    }
  });
});

describe('public/icons', () => {
  it.each(readdirSync(new URL('icons/', PUBLIC)).filter((f) => f.endsWith('.png')))(
    '%s es un PNG con el tamaño de su nombre',
    (archivo) => {
      const png = leerPng(`icons/${archivo}`);
      const tam = Number(/-(\d+)\.png$/.exec(archivo)?.[1]);
      expect(png.ancho).toBe(tam);
      expect(png.alto).toBe(tam);
    },
  );

  it('apple-touch-icon-180 es 180x180 sin canal alfa (color type 2, RGB)', () => {
    const png = leerPng('icons/apple-touch-icon-180.png');
    expect([png.ancho, png.alto]).toEqual([180, 180]);
    expect(png.tipoColor).toBe(2);
  });

  it('apple-touch-icon está enlazado en index.html', () => {
    const html = readFileSync(new URL('../index.html', import.meta.url), 'utf8');
    expect(html).toMatch(
      /<link rel="apple-touch-icon" sizes="180x180" href="\/icons\/apple-touch-icon-180\.png" \/>/,
    );
  });

  it('index.html no enlaza un manifest a mano (lo inyecta vite-plugin-pwa)', () => {
    const html = readFileSync(new URL('../index.html', import.meta.url), 'utf8');
    expect(html).not.toMatch(/rel="manifest"/);
  });

  it('badge-96 es 96x96 y monocromo: silueta blanca sobre transparente', () => {
    const { ancho, alto, px } = pixelesRgba('icons/badge-96.png');
    expect([ancho, alto]).toEqual([96, 96]);
    let transparentes = 0;
    let opacos = 0;
    for (let i = 0; i < px.length; i += 4) {
      const alfa = px[i + 3] ?? 0;
      if (alfa === 0) {
        transparentes++;
        continue;
      }
      if (alfa === 255) opacos++;
      // Todo lo visible es blanco (Android usa solo el canal alfa del badge).
      expect([px[i], px[i + 1], px[i + 2]], `píxel ${String(i / 4)}`).toEqual([255, 255, 255]);
    }
    expect(transparentes).toBeGreaterThan(0);
    expect(opacos).toBeGreaterThan(0);
  });

  it.each(['icono-maskable-192.png', 'icono-maskable-512.png'])(
    '%s no tiene transparencia (color type 2)',
    (archivo) => {
      expect(leerPng(`icons/${archivo}`).tipoColor).toBe(2);
    },
  );

  it('public/manifest.json ya no existe', () => {
    expect(existsSync(new URL('manifest.json', PUBLIC))).toBe(false);
  });
});
