import { CalendarDays, LayoutList } from 'lucide-react';
import styles from './SelectorVista.module.css';

export type VistaPortal = 'lista' | 'calendario';

const OPCIONES = [
  { id: 'lista', texto: 'Lista', Icono: LayoutList },
  { id: 'calendario', texto: 'Calendario', Icono: CalendarDays },
] as const;

export interface SelectorVistaProps {
  vista: VistaPortal;
  onCambiar: (vista: VistaPortal) => void;
}

/** Toggle "Lista" / "Calendario" del portal (§4.6): dos botones con `aria-pressed`. */
export function SelectorVista({ vista, onCambiar }: SelectorVistaProps) {
  return (
    <div className={styles.grupo} role="group" aria-label="Cómo ver tus turnos">
      {OPCIONES.map(({ id, texto, Icono }) => (
        <button
          key={id}
          type="button"
          className={styles.opcion}
          aria-pressed={vista === id}
          onClick={() => {
            onCambiar(id);
          }}
        >
          <Icono size={18} aria-hidden="true" />
          {texto}
        </button>
      ))}
    </div>
  );
}
