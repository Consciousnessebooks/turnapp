import { useEffect, useId, useRef, type ReactNode, type RefObject } from 'react';
import { createPortal } from 'react-dom';
import { X } from 'lucide-react';
import { useFocoAtrapado } from './useFocoAtrapado';
import styles from './Modal.module.css';

export interface ModalProps {
  /** Título visible del diálogo (se asocia con `aria-labelledby`). */
  title: ReactNode;
  /** Se llama con Escape, el botón "Cerrar" o un toque en el fondo. */
  onClose: () => void;
  children?: ReactNode;
  /** Ícono o ilustración opcional arriba del título (decorativo). */
  icon?: ReactNode;
  /** Texto de apoyo debajo del título (se asocia con `aria-describedby`). */
  description?: ReactNode;
  /** Centra ícono, título y descripción (como las confirmaciones del prototipo). */
  centered?: boolean;
  /** Elemento que recibe el foco al abrir. Por defecto, el primero enfocable. */
  initialFocusRef?: RefObject<HTMLElement | null>;
  /** Si es `false`, tocar el fondo no cierra (por ejemplo, con un formulario a medio llenar). */
  closeOnOverlay?: boolean;
  /** Clase extra para el panel. */
  className?: string;
}

/**
 * Cantidad de modales abiertos. Con modales apilados, el scroll del body se bloquea al abrir el
 * primero y se restaura recién al cerrar el último (en cualquier orden).
 */
let modalesAbiertos = 0;
let overflowPrevio = '';

function bloquearScrollDelBody(): () => void {
  if (modalesAbiertos === 0) {
    overflowPrevio = document.body.style.overflow;
    document.body.style.overflow = 'hidden';
  }
  modalesAbiertos += 1;
  return () => {
    modalesAbiertos -= 1;
    if (modalesAbiertos === 0) document.body.style.overflow = overflowPrevio;
  };
}

/**
 * Diálogo modal accesible (ESPECIFICACION §4.1, §4.10): `role="dialog"`, `aria-modal`, foco
 * atrapado, Escape cierra, devuelve el foco y se monta por portal en `document.body`.
 */
export function Modal({
  title,
  onClose,
  children,
  icon,
  description,
  centered = false,
  initialFocusRef,
  closeOnOverlay = true,
  className,
}: ModalProps) {
  const panelRef = useRef<HTMLDivElement>(null);
  const tituloId = useId();
  const descripcionId = useId();
  useFocoAtrapado(panelRef, onClose, initialFocusRef);

  useEffect(bloquearScrollDelBody, []);

  return createPortal(
    <div
      className={styles.overlay}
      onMouseDown={(e) => {
        if (closeOnOverlay && e.target === e.currentTarget) onClose();
      }}
    >
      <div
        ref={panelRef}
        role="dialog"
        aria-modal="true"
        aria-labelledby={tituloId}
        aria-describedby={description ? descripcionId : undefined}
        tabIndex={-1}
        className={[styles.panel, centered ? styles.centrado : '', className ?? '']
          .filter(Boolean)
          .join(' ')}
      >
        <button type="button" className={styles.cerrar} onClick={onClose} aria-label="Cerrar">
          <X size={18} aria-hidden="true" />
        </button>
        {icon ? (
          <div className={styles.icono} aria-hidden="true">
            {icon}
          </div>
        ) : null}
        <h2 id={tituloId} className={styles.titulo}>
          {title}
        </h2>
        {description ? (
          <p id={descripcionId} className={styles.descripcion}>
            {description}
          </p>
        ) : null}
        {children}
      </div>
    </div>,
    document.body,
  );
}
