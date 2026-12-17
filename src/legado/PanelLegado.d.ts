// Tipos del monolito en JavaScript mientras se extrae (Fase 1b-3b y 1b-3c, N-15).
import type { JSX } from 'react';

export interface PanelLegadoProps {
  vista: 'professional' | 'admin';
  profesionalId?: string;
  onSalir: () => Promise<void>;
}

export default function PanelLegado(props: PanelLegadoProps): JSX.Element;
