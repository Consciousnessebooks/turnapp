import styles from './Toast.module.css';

export type ToastType = 'success' | 'info' | 'error';

export interface ToastProps {
  /** Mensaje a anunciar. Con `null` o vacío no se ve nada, pero la región viva queda montada. */
  msg: string | null | undefined;
  /** Tipo de mensaje. Por defecto `success`. */
  type?: ToastType;
}

/**
 * Mensaje breve abajo a la derecha (ESPECIFICACION §4.2). La región `role="status"` está siempre
 * montada para que los lectores de pantalla anuncien el texto cuando cambia.
 */
export function Toast({ msg, type = 'success' }: ToastProps) {
  return (
    <div role="status" aria-live="polite" aria-atomic="true" className={styles.region}>
      {msg ? (
        <div className={[styles.toast, styles[type]].join(' ')} data-tipo={type}>
          {msg}
        </div>
      ) : null}
    </div>
  );
}
