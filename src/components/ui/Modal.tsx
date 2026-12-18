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
 * Cuántos modales abiertos dejaron inerte a cada hijo de `body`. Cada modal vuelve inerte todo lo
 * que no es su propio fondo (la app y, si hay modales apilados, el de abajo); el atributo se
 * quita cuando el último modal que lo pidió se cierra, en cualquier orden.
 */
const pedidosDeInerte = new Map<Element, number>();

/**
 * Fondo de otro modal montado DESPUÉS que `propio` (queda arriba). Si dos modales se montan en el
 * mismo commit, los dos fondos ya están en el DOM cuando corren los efectos: sin esta excepción,
 * el de abajo volvería inerte al de arriba y ninguno sería usable.
 */
function esModalDeArriba(el: Element, propio: HTMLElement | null): boolean {
  return (
    propio !== null &&
    el.hasAttribute('data-modal-fondo') &&
    (propio.compareDocumentPosition(el) & Node.DOCUMENT_POSITION_FOLLOWING) !== 0
  );
}

function volverInerteElResto(propio: HTMLElement | null): () => void {
  const afectados = Array.from(document.body.children).filter(
    (el) =>
      el !== propio &&
      !esModalDeArriba(el, propio) &&
      // Regiones de anuncio (toasts, avisos) montadas por portal fuera de #root: siguen vivas
      // para el lector de pantalla mientras hay un diálogo abierto.
      !el.hasAttribute('data-sin-inerte') &&
      // Ya inerte por otra razón (no por un Modal): no se toca, así al cerrar no se lo quita.
      !(el.hasAttribute('inert') && !pedidosDeInerte.has(el)),
  );
  for (const el of afectados) {
    pedidosDeInerte.set(el, (pedidosDeInerte.get(el) ?? 0) + 1);
    el.setAttribute('inert', '');
  }
  return () => {
    for (const el of afectados) {
      const quedan = (pedidosDeInerte.get(el) ?? 1) - 1;
      if (quedan > 0) {
        pedidosDeInerte.set(el, quedan);
      } else {
        pedidosDeInerte.delete(el);
        el.removeAttribute('inert');
      }
    }
  };
}

/**
 * Diálogo modal accesible (ESPECIFICACION §4.1, §4.10): `role="dialog"`, `aria-modal`, foco
 * atrapado, Escape cierra, devuelve el foco y se monta por portal en `document.body`. Mientras
 * está abierto, el resto de la página queda `inert` (ni foco ni lector de pantalla).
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
  const fondoRef = useRef<HTMLDivElement>(null);
  const tituloId = useId();
  const descripcionId = useId();
  // Antes que el foco atrapado: al abrir, el foco previo se lee en el mismo ciclo (todavía no se
  // movió); al cerrar, el resto deja de ser inerte antes de devolverle el foco al que abrió.
  useEffect(() => volverInerteElResto(fondoRef.current), []);
  useFocoAtrapado(panelRef, onClose, initialFocusRef);

  useEffect(bloquearScrollDelBody, []);

  return createPortal(
    <div
      ref={fondoRef}
      data-modal-fondo=""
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
