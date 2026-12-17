import type { ButtonHTMLAttributes, ReactNode } from 'react';
import styles from './Btn.module.css';

export type BtnVariant = 'primary' | 'danger' | 'ghost' | 'accent';

export interface BtnProps extends ButtonHTMLAttributes<HTMLButtonElement> {
  /** Estilo visual. Por defecto `primary`. */
  variant?: BtnVariant;
  /** Ocupa todo el ancho disponible. */
  full?: boolean;
  /** Versión compacta (8×12 px). El objetivo táctil sigue siendo ≥ 44 px. */
  small?: boolean;
  /**
   * Tamaño del portal del paciente: texto 16px y objetivo ≥ 48px (§4.6, §4.10). Gana sobre
   * `small`.
   */
  portal?: boolean;
  /** Ícono opcional antes del texto (decorativo: se oculta a lectores de pantalla). */
  icon?: ReactNode;
  /** Ícono opcional después del texto. */
  iconEnd?: ReactNode;
}

/** Botón base de TURNAPP (ESPECIFICACION §4.1 y §4.2). Respeta `style`, `className` y `aria-*`. */
export function Btn({
  variant = 'primary',
  full = false,
  small = false,
  portal = false,
  icon,
  iconEnd,
  type = 'button',
  className,
  children,
  ...rest
}: BtnProps) {
  const clases = [
    styles.btn,
    styles[variant],
    full ? styles.full : '',
    small ? styles.small : '',
    portal ? styles.portal : '',
    className ?? '',
  ]
    .filter(Boolean)
    .join(' ');

  return (
    <button type={type} className={clases} {...rest}>
      {icon ? (
        <span className={styles.icon} aria-hidden="true">
          {icon}
        </span>
      ) : null}
      {children}
      {iconEnd ? (
        <span className={styles.icon} aria-hidden="true">
          {iconEnd}
        </span>
      ) : null}
    </button>
  );
}
