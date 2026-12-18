import { AlertTriangle } from 'lucide-react';
import { Btn, Modal } from '../../components/ui';
import { textoTurno, type TurnoPortal } from './turnosPortal';
import styles from './ConfirmarCancelacion.module.css';

export interface ConfirmarCancelacionProps {
  turno: TurnoPortal;
  /** Mientras se guarda, los toques se ignoran y no se puede cerrar. */
  guardando: boolean;
  /** Error del último intento; "Sí, cancelar" sirve para reintentar. */
  error: string | null;
  letraGrande: boolean;
  onConfirmar: () => void;
  onCerrar: () => void;
}

/** Confirmación antes de cancelar (§4.6, regla 2 del portal). */
export function ConfirmarCancelacion({
  turno,
  guardando,
  error,
  letraGrande,
  onConfirmar,
  onCerrar,
}: ConfirmarCancelacionProps) {
  // Mientras se guarda no se deshabilita nada (un botón deshabilitado necesitaría explicación):
  // los toques se ignoran y el botón dice "Cancelando...".
  const cerrar = () => {
    if (!guardando) onCerrar();
  };
  const confirmar = () => {
    if (!guardando) onConfirmar();
  };
  return (
    <Modal
      title="¿Cancelar este turno?"
      centered
      icon={<AlertTriangle size={36} className={styles.icono} />}
      onClose={cerrar}
      className={[styles.panel, letraGrande ? styles.grande : ''].join(' ')}
    >
      <p className={styles.texto}>
        Vas a cancelar tu turno del {textoTurno(turno)}. Tu profesional va a ver que lo cancelaste.
      </p>
      {error ? (
        <p className={styles.error} role="alert">
          {error}
        </p>
      ) : null}
      <div className={styles.botones}>
        <Btn variant="ghost" portal full onClick={cerrar}>
          No, volver
        </Btn>
        <Btn variant="danger" portal full onClick={confirmar} aria-busy={guardando}>
          {guardando ? 'Cancelando...' : 'Sí, cancelar'}
        </Btn>
      </div>
    </Modal>
  );
}
