import styles from './Toast.module.css';

export type ToastType = 'success' | 'info' | 'error';

export interface ToastProps {
  /** Mensaje a anunciar. Con `null` o vacío no se ve nada, pero las regiones vivas quedan montadas. */
  msg: string | null | undefined;
  /** Tipo de mensaje. Por defecto `success`. */
  type?: ToastType;
  /** Tamaño del portal del paciente: texto 16px (§4.6). */
  portal?: boolean;
}

/**
 * Mensaje breve abajo a la derecha (ESPECIFICACION §4.2).
 *
 * Hay dos regiones vivas siempre montadas (un lector de pantalla solo anuncia cambios dentro de
 * una región que ya existía): `role="status"` (amable, espera a que termine lo que se está
 * leyendo) para `success` e `info`, y `role="alert"` (interrumpe) para `error`, porque un error
 * cambia lo que la persona tiene que hacer. El mensaje se dibuja en la región de su tipo.
 */
export function Toast({ msg, type = 'success', portal = false }: ToastProps) {
  const esError = type === 'error';
  const toast = msg ? (
    <div
      className={[styles.toast, styles[type], portal ? styles.portal : ''].join(' ')}
      data-tipo={type}
    >
      {msg}
    </div>
  ) : null;
  return (
    <>
      <div role="status" aria-live="polite" aria-atomic="true" className={styles.region}>
        {esError ? null : toast}
      </div>
      <div role="alert" aria-atomic="true" className={styles.region}>
        {esError ? toast : null}
      </div>
    </>
  );
}
