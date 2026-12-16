// Lee public/_headers (formato de Cloudflare) para usar las mismas reglas en `vite preview`
// y para verificar que vercel.json no se desvíe. Formato: una línea con la ruta sin sangría,
// seguida de líneas `Nombre: valor` con sangría; `#` empieza un comentario.

export interface ReglaDeCabeceras {
  ruta: string;
  cabeceras: Record<string, string>;
}

export function leerCabeceras(texto: string): ReglaDeCabeceras[] {
  const reglas: ReglaDeCabeceras[] = [];
  let actual: ReglaDeCabeceras | undefined;
  for (const [indice, linea] of texto.split(/\r?\n/).entries()) {
    if (linea.trim() === '' || linea.trimStart().startsWith('#')) continue;
    if (!/^\s/.test(linea)) {
      actual = { ruta: linea.trim(), cabeceras: {} };
      reglas.push(actual);
      continue;
    }
    const separador = linea.indexOf(':');
    if (!actual || separador === -1) {
      throw new Error(`public/_headers, línea ${String(indice + 1)}: formato inválido`);
    }
    const nombre = linea.slice(0, separador).trim();
    // Cloudflare uniría los dos valores con una coma: se exige un solo valor por cabecera.
    if (Object.keys(actual.cabeceras).some((n) => n.toLowerCase() === nombre.toLowerCase())) {
      throw new Error(`public/_headers, línea ${String(indice + 1)}: cabecera ${nombre} repetida`);
    }
    actual.cabeceras[nombre] = linea.slice(separador + 1).trim();
  }
  return reglas;
}

/** Cabeceras de la regla `/*`, las que aplican a todas las respuestas. */
export function cabecerasGlobales(reglas: ReglaDeCabeceras[]): Record<string, string> {
  return reglas.find((regla) => regla.ruta === '/*')?.cabeceras ?? {};
}
