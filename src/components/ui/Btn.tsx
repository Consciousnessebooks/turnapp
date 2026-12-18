import { useId, type ButtonHTMLAttributes, type ReactNode } from 'react';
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
  /**
   * Por qué el botón está deshabilitado ("Faltan menos de 24 horas…"). Con `disabled` se muestra
   * debajo del botón (los dos en una columna, también dentro de una fila flex) y se asocia con
   * `aria-describedby`. En el portal un botón deshabilitado no debe mostrarse sin explicación
   * (§4.10): en desarrollo y en Vitest se avisa con un error en la consola.
   */
  motivo?: string;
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
  motivo,
  ...rest
}: BtnProps) {
  const idMotivo = useId();
  const conMotivo = Boolean(rest.disabled && motivo);
  if (import.meta.env.DEV && portal && rest.disabled && !motivo) {
    console.error('Btn: en el portal, un botón deshabilitado necesita `motivo`.');
  }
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

  const describedBy =
    [rest['aria-describedby'], conMotivo ? idMotivo : ''].filter(Boolean).join(' ') || undefined;

  const boton = (
    <button type={type} className={clases} {...rest} aria-describedby={describedBy}>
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

  if (!conMotivo) return boton;
  return (
    <span className={[styles.conMotivo, full ? styles.conMotivoFull : ''].join(' ')}>
      {boton}
      <span id={idMotivo} className={[styles.motivo, portal ? styles.motivoPortal : ''].join(' ')}>
        {motivo}
      </span>
    </span>
  );
}
