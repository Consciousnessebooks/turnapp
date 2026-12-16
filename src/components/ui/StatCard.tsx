import type { ButtonHTMLAttributes, CSSProperties, ReactNode } from 'react';
import type { LucideIcon } from 'lucide-react';
import styles from './StatCard.module.css';

export interface StatCardProps extends Omit<
  ButtonHTMLAttributes<HTMLButtonElement>,
  'color' | 'value'
> {
  /** Ícono de lucide-react (componente, no elemento). */
  icon: LucideIcon;
  /** Texto chico arriba (12px). */
  label: string;
  /** Valor grande (22px/800). */
  value: ReactNode;
  /** Color del borde izquierdo, del ícono y del valor. Acepta hex o `var(--token)`. */
  color: string;
  /** Si al tocarla se abre un modal (drilldown): agrega `aria-haspopup="dialog"`. */
  abreDialogo?: boolean;
}

type StatVars = CSSProperties & { '--stat-color': string };

/** Tarjeta de estadística tocable con drilldown (ESPECIFICACION §4.2 y §4.5). */
export function StatCard({
  icon: Icono,
  label,
  value,
  color,
  abreDialogo = false,
  type = 'button',
  className,
  style,
  ...rest
}: StatCardProps) {
  const vars: StatVars = { '--stat-color': color, ...style };
  return (
    <button
      type={type}
      className={[styles.card, className ?? ''].filter(Boolean).join(' ')}
      style={vars}
      aria-haspopup={abreDialogo ? 'dialog' : undefined}
      {...rest}
    >
      <span className={styles.cabecera}>
        <Icono size={18} aria-hidden="true" className={styles.icono} />
        <span className={styles.label}>{label}</span>
      </span>
      {/* Separador para lectores de pantalla: el nombre accesible queda "Turnos hoy: 3". */}
      <span className={styles.oculto}>: </span>
      <span className={styles.valor}>{value}</span>
    </button>
  );
}
