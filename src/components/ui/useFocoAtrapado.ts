import { useEffect, useRef, type RefObject } from 'react';

const ENFOCABLES = [
  'a[href]',
  'area[href]',
  'button:not([disabled])',
  'input:not([disabled]):not([type="hidden"])',
  'select:not([disabled])',
  'textarea:not([disabled])',
  'iframe',
  'audio[controls]',
  'video[controls]',
  '[contenteditable]:not([contenteditable="false"])',
  '[tabindex]:not([tabindex="-1"])',
].join(',');

/**
 * ¿Se puede enfocar de verdad? Descarta lo que está dentro de `[hidden]`, `[inert]` o
 * `aria-hidden="true"`, y lo que no se ve (`display: none`, `visibility: hidden`, contenido de un
 * `<details>` cerrado). Si un enfocable oculto quedara como "último", Tab desde el último visible
 * sacaría el foco del diálogo.
 */
function esVisible(el: HTMLElement): boolean {
  if (el.closest('[hidden], [inert], [aria-hidden="true"]')) return false;
  // Los tipos de TypeScript la dan por existente; en jsdom y navegadores viejos no está.
  const conCheck: Partial<Pick<HTMLElement, 'checkVisibility'>> = el;
  if (typeof conCheck.checkVisibility === 'function') {
    return conCheck.checkVisibility({ visibilityProperty: true });
  }
  // Sin checkVisibility (navegadores viejos, jsdom): se revisa el estilo calculado.
  for (let nodo: HTMLElement | null = el; nodo; nodo = nodo.parentElement) {
    if (getComputedStyle(nodo).display === 'none') return false;
  }
  return getComputedStyle(el).visibility !== 'hidden';
}

/** Elementos enfocables visibles dentro de `contenedor`, en orden de documento. */
export function enfocables(contenedor: HTMLElement): HTMLElement[] {
  return Array.from(contenedor.querySelectorAll<HTMLElement>(ENFOCABLES)).filter(esVisible);
}

/**
 * Atrapa el foco dentro de `ref` mientras está montado: enfoca `inicial` (o el primer enfocable,
 * o el contenedor), cicla con Tab / Shift+Tab, llama a `onEscape` con Escape y, al desmontar,
 * devuelve el foco al elemento que lo tenía antes de abrir.
 */
export function useFocoAtrapado(
  ref: RefObject<HTMLElement | null>,
  onEscape: () => void,
  inicial?: RefObject<HTMLElement | null>,
): void {
  const onEscapeRef = useRef(onEscape);
  useEffect(() => {
    onEscapeRef.current = onEscape;
  }, [onEscape]);

  useEffect(() => {
    const contenedor = ref.current;
    if (!contenedor) return;
    const previo = document.activeElement instanceof HTMLElement ? document.activeElement : null;

    const destino = inicial?.current ?? enfocables(contenedor)[0] ?? contenedor;
    destino.focus();

    const alTeclear = (e: KeyboardEvent) => {
      // Con diálogos apilados, solo responde el que tiene el foco.
      const otro = document.activeElement?.closest('[aria-modal="true"]');
      if (otro && otro !== contenedor) return;
      if (e.key === 'Escape') {
        onEscapeRef.current();
        return;
      }
      if (e.key !== 'Tab') return;
      const lista = enfocables(contenedor);
      const primero = lista[0];
      const ultimo = lista[lista.length - 1];
      if (!primero || !ultimo) {
        e.preventDefault();
        contenedor.focus();
        return;
      }
      const activo = document.activeElement;
      if (e.shiftKey && (activo === primero || !contenedor.contains(activo))) {
        e.preventDefault();
        ultimo.focus();
      } else if (!e.shiftKey && (activo === ultimo || !contenedor.contains(activo))) {
        e.preventDefault();
        primero.focus();
      }
    };

    document.addEventListener('keydown', alTeclear);
    return () => {
      document.removeEventListener('keydown', alTeclear);
      if (previo && previo.isConnected) previo.focus();
    };
  }, [ref, inicial]);
}
