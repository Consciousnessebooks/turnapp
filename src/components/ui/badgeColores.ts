/**
 * Color de texto de un Badge a partir de su color de marca (ESPECIFICACION §4.1).
 *
 * El color brillante va en el fondo (al ~9 %) y el borde (al ~19 %); el texto (12px) usa el token
 * `-text` que pasa AA sobre ese fondo. Acepta `var(--token)` o el hex del token (en minúsculas o
 * mayúsculas). Un color que no está en la tabla se usa tal cual: quien lo pase es responsable de
 * que llegue a 4,5:1 o de mandar `textColor`.
 */
const TEXTO_POR_TOKEN: Readonly<Record<string, string>> = {
  '--primary': '--primary-text',
  '--success': '--success-text',
  // Sobre el fondo del badge, --warning-text (#b45309) y --danger-text (#dc2626) no llegan a AA.
  '--warning': '--warning-text-on-bg',
  '--danger': '--danger-text-on-bg',
  '--accent': '--plan-2-text',
  '--plan-4': '--plan-4-text',
  '--plan-3': '--plan-3-text',
  '--plan-2': '--plan-2-text',
  '--plan-1': '--plan-1-text',
  '--plan-mas': '--plan-mas-text',
  '--plan-sin': '--plan-sin-text',
};

/** Hex de tokens.css → token `-text`. Se mantiene a mano junto con tokens.css. */
const TEXTO_POR_HEX: Readonly<Record<string, string>> = {
  '#0891b2': '--plan-4-text',
  '#059669': '--plan-3-text',
  '#7c3aed': '--plan-2-text',
  '#d97706': '--plan-1-text',
  '#475569': '--plan-mas-text',
  '#64748b': '--plan-sin-text',
  '#dc2626': '--danger-text-on-bg',
};

export function textoDeBadge(color: string): string {
  const limpio = color.trim().toLowerCase();
  const token = /^var\(\s*(--[\w-]+)\s*\)$/.exec(limpio)?.[1];
  const texto = token ? TEXTO_POR_TOKEN[token] : TEXTO_POR_HEX[limpio];
  return texto ? `var(${texto})` : color;
}
