import type { ReactNode } from 'react';
import { Logo } from './Logo';
import styles from './PaginaMensaje.module.css';

export interface PaginaMensajeProps {
  titulo: string;
  children?: ReactNode;
  /** Botones o links debajo del texto. */
  acciones?: ReactNode;
}

/** Clases para los links de `acciones`: principal y secundaria. */
export const claseAccion = {
  principal: styles.accion,
  secundaria: `${styles.accion ?? ''} ${styles.secundaria ?? ''}`,
};

/** Pantalla simple centrada sobre fondo oscuro: /inicio, páginas provisorias y "no existe". */
export function PaginaMensaje({ titulo, children, acciones }: PaginaMensajeProps) {
  return (
    <div className={styles.pagina}>
      <main className={styles.tarjeta}>
        <span className={styles.marca}>
          <Logo />
          <span className={styles.nombre}>TURNAPP</span>
        </span>
        <h1 className={styles.titulo}>{titulo}</h1>
        {children && <div className={styles.texto}>{children}</div>}
        {acciones && <div className={styles.acciones}>{acciones}</div>}
      </main>
    </div>
  );
}
