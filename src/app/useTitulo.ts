import { useEffect } from 'react';

/** Título neutro por defecto: se ve en pestañas, historial y el selector de apps del celular. */
export const TITULO_NEUTRO = 'TURNAPP';

/**
 * Pone el título de la pestaña. En pantallas que puede ver otra persona (portal, /inicio) se usa
 * `TITULO_NEUTRO`: nada clínico ni nombres (CLAUDE.md, regla 12).
 */
export function useTitulo(titulo: string = TITULO_NEUTRO): void {
  useEffect(() => {
    document.title = titulo;
  }, [titulo]);
}
