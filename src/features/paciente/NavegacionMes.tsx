import { ChevronLeft, ChevronRight } from 'lucide-react';
import { mesYAnio } from '../../lib/fechas';
import styles from './NavegacionMes.module.css';

export interface NavegacionMesProps {
  /** Primer día del mes que se muestra ('AAAA-MM-01'). */
  mes: string;
  onAnterior: () => void;
  onSiguiente: () => void;
}

/** Navegación de meses del portal: "Mes anterior", "diciembre de 2026", "Mes siguiente". */
export function NavegacionMes({ mes, onAnterior, onSiguiente }: NavegacionMesProps) {
  return (
    <div className={styles.nav}>
      <button
        type="button"
        className={styles.flecha}
        onClick={onAnterior}
        aria-label="Mes anterior"
      >
        <ChevronLeft size={22} aria-hidden="true" />
      </button>
      <h2 className={styles.titulo} aria-live="polite">
        {mesYAnio(mes)}
      </h2>
      <button
        type="button"
        className={styles.flecha}
        onClick={onSiguiente}
        aria-label="Mes siguiente"
      >
        <ChevronRight size={22} aria-hidden="true" />
      </button>
    </div>
  );
}
