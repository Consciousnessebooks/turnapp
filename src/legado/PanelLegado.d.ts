// Tipos del admin del prototipo en JavaScript mientras se extrae (Fase 1b-3c, N-15).
import type { JSX } from 'react';

export interface PanelLegadoProps {
  onSalir: () => Promise<void>;
}

export default function PanelLegado(props: PanelLegadoProps): JSX.Element;
