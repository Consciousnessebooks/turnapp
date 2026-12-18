import { readFileSync } from 'node:fs';
import { describe, it, expect } from 'vitest';
import { cabecerasGlobales, leerCabeceras, type ReglaDeCabeceras } from './cabeceras';

const HEADERS = readFileSync(new URL('../public/_headers', import.meta.url), 'utf8');

interface BloqueVercel {
  source: string;
  headers: { key: string; value: string }[];
}
interface ConfigVercel {
  rewrites: { source: string; destination: string }[];
  headers: BloqueVercel[];
}
const VERCEL = JSON.parse(
  readFileSync(new URL('../vercel.json', import.meta.url), 'utf8'),
) as ConfigVercel;

describe('leerCabeceras', () => {
  it('ignora comentarios y líneas vacías', () => {
    const reglas = leerCabeceras(
      '# comentario\n\n/*\n  # comentario con sangría\n  X-Uno: 1\n\n# otro\n',
    );
    expect(reglas).toEqual([{ ruta: '/*', cabeceras: { 'X-Uno': '1' } }]);
  });

  it('lee reglas múltiples en orden, con CRLF', () => {
    const reglas = leerCabeceras(
      '/*\r\n  A: 1\r\n  B: 2\r\n/assets/*\r\n  C: 3\r\n/\r\n  D: 4\r\n',
    );
    expect(reglas).toEqual([
      { ruta: '/*', cabeceras: { A: '1', B: '2' } },
      { ruta: '/assets/*', cabeceras: { C: '3' } },
      { ruta: '/', cabeceras: { D: '4' } },
    ]);
  });

  it('corta solo en el primer ":" (valores con https: y wss:)', () => {
    const [regla] = leerCabeceras(
      "/*\n  Content-Security-Policy: connect-src 'self' https://a.example wss://a.example\n",
    );
    expect(regla?.cabeceras['Content-Security-Policy']).toBe(
      "connect-src 'self' https://a.example wss://a.example",
    );
  });

  it('una regla sin cabeceras queda vacía', () => {
    expect(leerCabeceras('/vacia\n/otra\n  A: 1\n')).toEqual([
      { ruta: '/vacia', cabeceras: {} },
      { ruta: '/otra', cabeceras: { A: '1' } },
    ]);
  });

  it('falla con número de línea si una cabecera no tiene regla', () => {
    expect(() => leerCabeceras('# encabezado\n  A: 1\n')).toThrow(/línea 2/);
  });

  it('falla con número de línea si una cabecera no tiene ":"', () => {
    expect(() => leerCabeceras('/*\n  A: 1\n  sin-dos-puntos\n')).toThrow(/línea 3/);
  });
});

describe('leerCabeceras: cabeceras repetidas', () => {
  it('falla con número de línea si una regla repite una cabecera', () => {
    expect(() => leerCabeceras('/*\n  A: 1\n  B: 2\n  A: 3\n')).toThrow(
      /línea 4: cabecera A repetida/,
    );
  });

  it('compara los nombres sin distinguir mayúsculas', () => {
    expect(() =>
      leerCabeceras('# x\n/*\n  X-Frame-Options: DENY\n  x-frame-options: SAMEORIGIN\n'),
    ).toThrow(/línea 4: cabecera x-frame-options repetida/);
  });

  it('la misma cabecera en reglas distintas no es repetida', () => {
    expect(leerCabeceras('/*\n  Cache-Control: a\n/assets/*\n  cache-control: b\n')).toEqual([
      { ruta: '/*', cabeceras: { 'Cache-Control': 'a' } },
      { ruta: '/assets/*', cabeceras: { 'cache-control': 'b' } },
    ]);
  });
});

describe('cabecerasGlobales', () => {
  it('devuelve las cabeceras de /*', () => {
    expect(cabecerasGlobales(leerCabeceras('/x\n  A: 1\n/*\n  B: 2\n'))).toEqual({ B: '2' });
  });

  it('devuelve {} si no hay regla /*', () => {
    expect(cabecerasGlobales(leerCabeceras('/x\n  A: 1\n'))).toEqual({});
  });
});

function sourceDeVercel(ruta: string): string {
  return ruta.endsWith('*') ? `${ruta.slice(0, -1)}(.*)` : ruta;
}

function comoObjeto(bloque: BloqueVercel): Record<string, string> {
  const salida: Record<string, string> = {};
  for (const { key, value } of bloque.headers) {
    const repetida = Object.keys(salida).some((n) => n.toLowerCase() === key.toLowerCase());
    expect(repetida, `cabecera repetida ${key} en ${bloque.source}`).toBe(false);
    salida[key] = value;
  }
  return salida;
}

describe('public/_headers y vercel.json', () => {
  const reglas: ReglaDeCabeceras[] = leerCabeceras(HEADERS);

  it('el archivo real se puede leer y tiene reglas', () => {
    expect(reglas.length).toBeGreaterThan(0);
  });

  it('cada regla de _headers tiene su bloque idéntico en vercel.json', () => {
    for (const regla of reglas) {
      const bloques = VERCEL.headers.filter((b) => b.source === sourceDeVercel(regla.ruta));
      expect(bloques, `bloque para ${regla.ruta}`).toHaveLength(1);
      const [bloque] = bloques;
      if (!bloque) continue;
      expect(comoObjeto(bloque), `cabeceras de ${regla.ruta}`).toEqual(regla.cabeceras);
    }
  });

  it('vercel.json no tiene bloques de más', () => {
    const esperadas = reglas.map((r) => sourceDeVercel(r.ruta)).sort();
    expect(VERCEL.headers.map((b) => b.source).sort()).toEqual(esperadas);
  });

  describe('contenido según §7.1', () => {
    const globales = cabecerasGlobales(reglas);
    const csp = globales['Content-Security-Policy'] ?? '';
    const directivas = new Map(
      csp
        .split(';')
        .map((d) => d.trim())
        .filter(Boolean)
        .map((d) => {
          const [nombre = '', ...fuentes] = d.split(/\s+/);
          return [nombre, fuentes] as const;
        }),
    );

    it('la CSP existe y no tiene unsafe-eval', () => {
      expect(csp).not.toBe('');
      expect(csp).not.toContain('unsafe-eval');
    });

    it("script-src es exactamente 'self'", () => {
      expect(directivas.get('script-src')).toEqual(["'self'"]);
    });

    it("style-src es exactamente 'self': sin 'unsafe-inline' (N-17)", () => {
      expect(directivas.get('style-src')).toEqual(["'self'"]);
      // Tampoco por las directivas más finas ni por default-src.
      expect(directivas.has('style-src-elem')).toBe(false);
      expect(directivas.has('style-src-attr')).toBe(false);
      expect(directivas.get('default-src')).toEqual(["'self'"]);
    });

    it("ninguna cabecera de _headers ni de vercel.json tiene 'unsafe-inline', 'unsafe-hashes' ni nonces", () => {
      const todas = [
        ...reglas.flatMap((r) => Object.values(r.cabeceras)),
        ...VERCEL.headers.flatMap((b) => b.headers.map((h) => h.value)),
      ];
      const csps = [
        ...reglas.map((r) => r.cabeceras['Content-Security-Policy']),
        ...VERCEL.headers.map(
          (b) => b.headers.find((h) => h.key === 'Content-Security-Policy')?.value,
        ),
      ].filter((v): v is string => v !== undefined);
      // Control: la CSP está en los dos archivos.
      expect(csps.length).toBeGreaterThanOrEqual(2);
      for (const valor of todas) {
        expect(valor).not.toMatch(/unsafe-inline|unsafe-hashes|'nonce-|'sha(256|384|512)-/i);
      }
    });

    it("frame-ancestors es 'none' y object-src 'none'", () => {
      expect(directivas.get('frame-ancestors')).toEqual(["'none'"]);
      expect(directivas.get('object-src')).toEqual(["'none'"]);
    });

    it('connect-src permite https y wss del proyecto de Supabase', () => {
      const connect = directivas.get('connect-src') ?? [];
      expect(connect).toContain('https://hszobstcatbyzijbdnpv.supabase.co');
      expect(connect).toContain('wss://hszobstcatbyzijbdnpv.supabase.co');
      expect(connect).not.toContain('*');
      expect(connect).not.toContain('https:');
    });

    it('trae HSTS, nosniff, Referrer-Policy y Permissions-Policy', () => {
      const hsts = globales['Strict-Transport-Security'] ?? '';
      // §7.1: al menos un año; hoy son dos (63072000).
      expect(Number(/max-age=(\d+)/.exec(hsts)?.[1])).toBeGreaterThanOrEqual(31536000);
      expect(hsts).toBe('max-age=63072000; includeSubDomains');
      expect(globales['X-Content-Type-Options']).toBe('nosniff');
      expect(globales['Referrer-Policy']).toBe('no-referrer');
      expect(globales['Permissions-Policy']).toBeTruthy();
    });

    it('/assets/* se cachea como immutable', () => {
      const assets = reglas.find((r) => r.ruta === '/assets/*');
      expect(assets?.cabeceras['Cache-Control']).toContain('immutable');
    });

    it.each(['/', '/index.html', '/sw.js', '/manifest.webmanifest'])(
      '%s va con no-cache',
      (ruta) => {
        const regla = reglas.find((r) => r.ruta === ruta);
        expect(regla?.cabeceras['Cache-Control']).toBe('no-cache');
      },
    );
  });
});

describe('rewrite SPA de vercel.json', () => {
  const rewrites = VERCEL.rewrites.filter((r) => r.destination === '/index.html');

  it('hay un único rewrite a /index.html', () => {
    expect(rewrites).toHaveLength(1);
  });

  const regex = new RegExp(`^${rewrites[0]?.source ?? '(?!)'}$`);

  it.each([
    '/assets/x.js',
    '/sw.js',
    '/manifest.webmanifest',
    '/manifest.json',
    '/icons/a.png',
    '/favicon.svg',
  ])('no reescribe %s', (ruta) => {
    expect(regex.test(ruta)).toBe(false);
  });

  it.each(['/', '/panel/hoy', '/ingresar', '/p/token-ficticio', '/assetsx'])(
    'reescribe %s al index',
    (ruta) => {
      expect(regex.test(ruta)).toBe(true);
    },
  );
});
