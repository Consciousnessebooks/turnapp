import { Bell, X } from 'lucide-react';
import styles from './PushPill.module.css';

export interface AvisoEnPrimerPlano {
  title: string;
  body: string;
}

export interface PushPillProps {
  /** Aviso recibido con la app abierta. Con `null` no se ve nada (la región viva queda montada). */
  push: AvisoEnPrimerPlano | null | undefined;
  /** Cierra el aviso. */
  onDismiss: () => void;
  /** Tamaño del portal del paciente: texto 16px y "Cerrar aviso" de 48px (§4.6, §4.10). */
  portal?: boolean;
}

/**
 * Aviso recibido en primer plano, arriba a la derecha (ESPECIFICACION §4.2). En la interfaz se
 * llama "aviso"; el nombre del componente se conserva del prototipo.
 */
export function PushPill({ push, onDismiss, portal = false }: PushPillProps) {
  return (
    <div role="status" aria-live="polite" aria-atomic="true" className={styles.region}>
      {push ? (
        <div className={[styles.pill, portal ? styles.portal : ''].filter(Boolean).join(' ')}>
          <div className={styles.campana} aria-hidden="true">
            <Bell size={18} />
          </div>
          <div className={styles.texto}>
            <p className={styles.marca}>TURNAPP</p>
            <p className={styles.titulo}>{push.title}</p>
            <p className={styles.cuerpo}>{push.body}</p>
          </div>
          <button
            type="button"
            className={styles.cerrar}
            onClick={onDismiss}
            aria-label="Cerrar aviso"
          >
            <X size={16} aria-hidden="true" />
          </button>
        </div>
      ) : null}
    </div>
  );
}
