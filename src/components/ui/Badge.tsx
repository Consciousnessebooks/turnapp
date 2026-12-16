import type { CSSProperties, HTMLAttributes } from 'react';
import styles from './Badge.module.css';

export interface BadgeProps extends HTMLAttributes<HTMLSpanElement> {
  /** Color de la marca (fondo al ~9 % y borde al ~19 %). Acepta hex o `var(--token)`. */
  color: string;
  /**
   * Color del texto. Por defecto, `color`. Pasá el token `-text` cuando el color brillante no
   * llega a 4,5:1 en texto chico (por ejemplo `var(--primary-text)` para `var(--primary)`).
   */
  textColor?: string;
}

type BadgeVars = CSSProperties & { '--badge-color': string; '--badge-text': string };

/** Etiqueta chica con el color del plan o del estado (ESPECIFICACION §4.1). */
export function Badge({ color, textColor, className, style, children, ...rest }: BadgeProps) {
  const vars: BadgeVars = { '--badge-color': color, '--badge-text': textColor ?? color, ...style };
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
