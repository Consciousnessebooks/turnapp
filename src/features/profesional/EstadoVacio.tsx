import type { ReactNode } from 'react';
import type { LucideIcon } from 'lucide-react';
import styles from './Panel.module.css';

export interface EstadoVacioProps {
  icono: LucideIcon;
  titulo: string;
  children?: ReactNode;
}

/** Tarjeta para listas vacías ("No tenés turnos hoy", "Sin turnos este día"…). */
export function EstadoVacio({ icono: Icono, titulo, children }: EstadoVacioProps) {
  return (
    <div className={styles.vacio}>
      <Icono size={32} aria-hidden="true" className={styles.vacioIcono} />
      <p className={styles.vacioTitulo}>{titulo}</p>
      {children ? <div className={styles.vacioTexto}>{children}</div> : null}
    </div>
  );
}
