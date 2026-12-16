import type { CSSProperties, HTMLAttributes } from 'react';
import { textoDeBadge } from './badgeColores';
import styles from './Badge.module.css';

export interface BadgeProps extends HTMLAttributes<HTMLSpanElement> {
  /** Color de la marca (fondo al ~9 % y borde al ~19 %). Acepta hex o `var(--token)`. */
  color: string;
  /**
   * Color del texto. Por defecto se deriva de `color` con su token `-text` (`var(--primary)` →
   * `var(--primary-text)`, `var(--plan-1)` o `#d97706` → `var(--plan-1-text)`, etc.; tabla en
   * badgeColores.ts), que pasa 4,5:1 en 12px sobre el fondo del badge. Un color fuera de la
   * tabla se usa tal cual: pasá `textColor` si no llega a AA.
   */
  textColor?: string;
}

type BadgeVars = CSSProperties & { '--badge-color': string; '--badge-text': string };

/** Etiqueta chica con el color del plan o del estado (ESPECIFICACION §4.1). */
export function Badge({ color, textColor, className, style, children, ...rest }: BadgeProps) {
  const vars: BadgeVars = {
    '--badge-color': color,
    '--badge-text': textColor ?? textoDeBadge(color),
    ...style,
  };
  return (
    <span
      className={[styles.badge, className ?? ''].filter(Boolean).join(' ')}
      style={vars}
      {...rest}
    >
      {children}
    </span>
  );
}
