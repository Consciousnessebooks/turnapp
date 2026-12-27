// Freno de migraciones destructivas (ESPECIFICACION §5.4, CLAUDE.md regla 8).
// Uso: node scripts/ci/freno-migraciones.ts <migración.sql>... (lo llama freno-migraciones.sh, que
// arma la lista). Sale con 1 si alguna migración tiene una sentencia destructiva sin aprobación,
// con 2 ante un error de uso o de lectura, y con 0 si todo está bien.
//
// Se revisa el SQL que corre al aplicar la migración: los comentarios no cuentan y los cuerpos entre
// $$...$$ o $tag$...$tag$ tampoco (cuerpos de función o comandos de pg_cron, que no corren en la
// migración), salvo los bloques `do`, que sí corren y se revisan enteros. Las cadenas entre comillas
// simples se revisan (un `execute 'drop table x'` dentro de un `do` frena). Cualquier cuerpo entre
// dólares de una sentencia que empieza con `do` (con `language plpgsql`, `language 'plpgsql'` o lo
// que sea antes) se revisa entero.
// Límites conocidos (los ve la revisión, N-30):
// - una función destructiva creada y llamada en la misma migración no se detecta;
// - el comando de un job de pg_cron (`cron.schedule(..., $$delete from ...$$)`) no se revisa: no
//   corre al migrar, pero corre solo después, en cada ejecución del job.
// Ante SQL raro (por ejemplo `as$$` pegado, que PostgreSQL lee como identificador) el cuerpo queda
// visible y frena: falla cerrado.
import { readFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

export interface Sentencia {
  /** Línea (desde 1) donde empieza la sentencia en el archivo. */
  readonly linea: number;
  /** Texto que se ejecuta: sin comentarios y con los cuerpos de función reemplazados por `$$`. */
  readonly texto: string;
}

export interface Hallazgo {
  readonly linea: number;
  readonly regla: string;
}

export interface Resultado {
  readonly archivo: string;
  readonly hallazgos: readonly Hallazgo[];
  /** Cita de la primera línea (`APROBADO-POR-MARTIN: AAAA-MM-DD PR #n`), si la hay. */
  readonly aprobacion: string | null;
  /** Por qué la aprobación no vale (formato, fecha o cita ausente en DECISIONES.md). */
  readonly problemaAprobacion: string | null;
  readonly bloquea: boolean;
}

// Las del §5.4, otras que borran datos de una vez (cascade, extensiones, secuencias, roles, merge) y
// las que abren datos sacando la seguridad por filas (políticas y RLS).
const REGLAS: readonly { readonly nombre: string; readonly patron: RegExp }[] = [
  { nombre: 'drop table', patron: /\bdrop\s+table\b/i },
  { nombre: 'drop column', patron: /\bdrop\s+column\b/i },
  { nombre: 'drop schema', patron: /\bdrop\s+schema\b/i },
  { nombre: 'truncate', patron: /\btruncate\b/i },
  { nombre: 'delete from', patron: /\bdelete\s+from\b/i },
  { nombre: 'alter table ... drop', patron: /\balter\s+table\b[^;]*?\bdrop\b/i },
  { nombre: 'drop materialized view', patron: /\bdrop\s+materialized\s+view\b/i },
  { nombre: 'drop extension', patron: /\bdrop\s+extension\b/i },
  { nombre: 'drop sequence', patron: /\bdrop\s+sequence\b/i },
  { nombre: 'drop owned', patron: /\bdrop\s+owned\b/i },
  { nombre: 'drop database', patron: /\bdrop\s+database\b/i },
  { nombre: 'drop ... cascade', patron: /\bdrop\b[^;]*?\bcascade\b/i },
  { nombre: 'merge ... then delete', patron: /\bmerge\s+into\b[^;]*?\bthen\s+delete\b/i },
  { nombre: 'drop policy', patron: /\bdrop\s+policy\b/i },
  { nombre: 'disable row level security', patron: /\bdisable\s+row\s+level\s+security\b/i },
  { nombre: 'no force row level security', patron: /\bno\s+force\s+row\s+level\s+security\b/i },
];

// Sentencias que no pueden borrar datos aunque nombren `delete` o `truncate` (privilegios, eventos
// de trigger, comentarios).
const NO_DESTRUCTIVAS =
  /^(grant|revoke|alter\s+default\s+privileges|create\s+(or\s+replace\s+)?(constraint\s+)?trigger|comment\s+on)\b/i;

const APROBACION = /^-- APROBADO-POR-MARTIN: (\d{4}-\d{2}-\d{2}) PR #(\d+)\s*$/;

const esLetraDeIdentificador = (c: string | undefined): boolean =>
  c !== undefined && /[A-Za-z0-9_$]/.test(c);

/** Tag de dollar quoting que empieza en `i` (`$$` o `$tag$`), o null. */
function tagDolar(sql: string, i: number): string | null {
  if (sql[i] !== '$' || esLetraDeIdentificador(sql[i - 1])) return null;
  const m = /^\$([A-Za-z_][A-Za-z0-9_]*)?\$/.exec(sql.slice(i, i + 66));
  return m ? m[0] : null;
}

/** Fin (exclusivo) del comentario de bloque que empieza en `i`; PostgreSQL los anida. */
function finComentarioBloque(sql: string, i: number): number {
  let nivel = 0;
  let j = i;
  while (j < sql.length) {
    if (sql.startsWith('/*', j)) {
      nivel++;
      j += 2;
    } else if (sql.startsWith('*/', j)) {
      nivel--;
      j += 2;
      if (nivel === 0) return j;
    } else {
      j++;
    }
  }
  return sql.length;
}

/** `E'...'`: cadena con escapes de barra invertida (`E'\\''` no cierra en la segunda comilla). */
function esCadenaConEscapes(sql: string, i: number): boolean {
  return sql[i] === "'" && /[eE]/.test(sql[i - 1] ?? '') && !esLetraDeIdentificador(sql[i - 2]);
}

/** Fin (exclusivo) de la cadena entre comillas `comilla` que empieza en `i`. */
function finCadena(sql: string, i: number, comilla: string, conEscapes: boolean): number {
  let j = i + 1;
  while (j < sql.length) {
    const c = sql[j];
    if (conEscapes && c === '\\') {
      j += 2;
    } else if (c === comilla) {
      if (sql[j + 1] === comilla) j += 2;
      else return j + 1;
    } else {
      j++;
    }
  }
  return sql.length;
}

/**
 * Quita comentarios y, si `abrirDolares` es false, reemplaza los cuerpos entre dólares por `$$`.
 * Con `abrirDolares` (contenido de un bloque `do`) deja todo el código visible.
 */
function textoEjecutable(sql: string, abrirDolares: boolean): string {
  let salida = '';
  let i = 0;
  while (i < sql.length) {
    const c = sql[i] ?? '';
    if (sql.startsWith('--', i)) {
      const fin = sql.indexOf('\n', i);
      i = fin === -1 ? sql.length : fin;
      salida += ' ';
    } else if (sql.startsWith('/*', i)) {
      const fin = finComentarioBloque(sql, i);
      salida += sql.slice(i, fin).replace(/[^\n]/g, ' ');
      i = fin;
    } else if (c === "'" || c === '"') {
      const fin = finCadena(sql, i, c, esCadenaConEscapes(sql, i));
      salida += sql.slice(i, fin);
      i = fin;
    } else if (c === '$' && tagDolar(sql, i) !== null) {
      const tag = tagDolar(sql, i) ?? '$$';
      const inicioCuerpo = i + tag.length;
      const cierre = sql.indexOf(tag, inicioCuerpo);
      const fin = cierre === -1 ? sql.length : cierre + tag.length;
      const cuerpo = sql.slice(inicioCuerpo, cierre === -1 ? sql.length : cierre);
      const esDo = abrirDolares || /(^|;)\s*do\b[^;]*$/i.test(salida);
      salida += esDo
        ? ` ${textoEjecutable(cuerpo, true)} `
        : `$$${sql.slice(i, fin).replace(/[^\n]/g, '')}$$`;
      i = fin;
    } else {
      salida += c;
      i++;
    }
  }
  return salida;
}

/** Divide el texto ejecutable en sentencias de nivel superior (por `;` fuera de comillas). */
export function sentencias(sql: string): Sentencia[] {
  const texto = textoEjecutable(sql, false);
  const resultado: Sentencia[] = [];
  let inicio = 0;
  let linea = 1;
  let lineaInicio = 1;
  let i = 0;
  const cerrar = (fin: number) => {
    const trozo = texto.slice(inicio, fin);
    const saltosAntes = /^\s*/.exec(trozo)?.[0].split('\n').length ?? 1;
    if (trozo.trim() !== '') {
      resultado.push({ linea: lineaInicio + saltosAntes - 1, texto: trozo.trim() });
    }
  };
  while (i < texto.length) {
    const c = texto[i];
    if (c === "'" || c === '"') {
      const fin = finCadena(texto, i, c, esCadenaConEscapes(texto, i));
      linea += (texto.slice(i, fin).match(/\n/g) ?? []).length;
      i = fin;
      continue;
    }
    if (c === '\n') linea++;
    if (c === ';') {
      cerrar(i);
      inicio = i + 1;
      lineaInicio = linea;
    }
    i++;
  }
  cerrar(texto.length);
  return resultado;
}

export function buscarDestructivas(sql: string): Hallazgo[] {
  const hallazgos: Hallazgo[] = [];
  for (const s of sentencias(sql)) {
    if (NO_DESTRUCTIVAS.test(s.texto)) continue;
    for (const regla of REGLAS) {
      if (regla.patron.test(s.texto)) hallazgos.push({ linea: s.linea, regla: regla.nombre });
    }
  }
  return hallazgos;
}

function fechaValida(fecha: string): boolean {
  const d = new Date(`${fecha}T00:00:00Z`);
  return !Number.isNaN(d.getTime()) && d.toISOString().slice(0, 10) === fecha;
}

export function revisarMigracion(archivo: string, sql: string, decisiones: string): Resultado {
  const hallazgos = buscarDestructivas(sql);
  const primera = sql.split('\n', 1)[0]?.replace(/\r$/, '') ?? '';
  const m = APROBACION.exec(primera);
  let aprobacion: string | null = null;
  let problema: string | null = null;
  if (m) {
    const [, fecha = '', pr = ''] = m;
    aprobacion = `APROBADO-POR-MARTIN: ${fecha} PR #${pr}`;
    if (!fechaValida(fecha)) {
      problema = `la fecha ${fecha} no existe`;
    } else {
      const cita = new RegExp(`APROBADO-POR-MARTIN: ${fecha} PR #${pr}(?![0-9])`);
      if (!cita.test(decisiones)) problema = `docs/DECISIONES.md no cita "${aprobacion}"`;
    }
  } else if (/APROBADO-POR-MARTIN/.test(sql)) {
    problema =
      'la línea de aprobación tiene que ser la primera y decir exactamente "-- APROBADO-POR-MARTIN: AAAA-MM-DD PR #n"';
  }
  const bloquea = hallazgos.length > 0 && (aprobacion === null || problema !== null);
  return { archivo, hallazgos, aprobacion, problemaAprobacion: problema, bloquea };
}

function main(archivos: readonly string[]): number {
  if (archivos.length === 0) {
    console.log('OK: no hay migraciones nuevas para revisar');
    return 0;
  }
  let decisiones: string;
  let leidos: { archivo: string; sql: string }[];
  try {
    decisiones = readFileSync('docs/DECISIONES.md', 'utf8');
    leidos = archivos.map((archivo) => ({ archivo, sql: readFileSync(archivo, 'utf8') }));
  } catch (error) {
    console.error(`ERROR: no se pudo leer un archivo (${String(error)})`);
    return 2;
  }
  let bloqueadas = 0;
  for (const { archivo, sql } of leidos) {
    const r = revisarMigracion(archivo, sql, decisiones);
    if (r.hallazgos.length === 0) {
      console.log(`ok: ${archivo}`);
      continue;
    }
    if (!r.bloquea) {
      console.log(`ok (aprobada, ${r.aprobacion ?? ''}): ${archivo}`);
    } else {
      bloqueadas++;
      if (r.problemaAprobacion) console.log(`FRENO: ${archivo}: ${r.problemaAprobacion}`);
    }
    for (const h of r.hallazgos) {
      console.log(`${r.bloquea ? 'FRENO' : 'aviso'}: ${archivo}:${String(h.linea)} — ${h.regla}`);
    }
  }
  if (bloqueadas > 0) {
    console.log(
      `\n${String(bloqueadas)} migración(es) destructiva(s) sin aprobación. La primera línea tiene que ser ` +
        '"-- APROBADO-POR-MARTIN: AAAA-MM-DD PR #n" y docs/DECISIONES.md tiene que citar ese mismo texto ' +
        '(CLAUDE.md regla 8).',
    );
    return 1;
  }
  console.log(
    `OK: ${String(leidos.length)} migración(es) revisada(s) sin sentencias destructivas pendientes`,
  );
  return 0;
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) {
  process.exitCode = main(process.argv.slice(2));
}
