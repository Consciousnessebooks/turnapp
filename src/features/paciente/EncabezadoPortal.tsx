import { CalendarDays, Pencil, Type } from 'lucide-react';
import styles from './EncabezadoPortal.module.css';

export interface EncabezadoPortalProps {
  nombre: string;
  telefono: string;
  consultorio?: string | undefined;
  direccion?: string | undefined;
  stats: readonly { valor: string; etiqueta: string }[];
  letraGrande: boolean;
  onLetraGrande: () => void;
  onEditarTelefono: () => void;
}

/**
 * Header del portal (§4.6): gradiente cyan, consultorio, nombre, teléfono con "Editar", control
 * "Letra más grande" y tres mini-stats. Es `superficie-color`: el anillo de foco pasa a blanco.
 */
export function EncabezadoPortal({
  nombre,
  telefono,
  consultorio,
  direccion,
  stats,
  letraGrande,
  onLetraGrande,
  onEditarTelefono,
}: EncabezadoPortalProps) {
  return (
    <header className={`${styles.header} superficie-color`}>
      <div className={styles.interior}>
        <div className={styles.fila}>
          <p className={styles.marca}>
            <CalendarDays size={18} aria-hidden="true" />
            TURNAPP
          </p>
          <button
            type="button"
            className={styles.boton}
            aria-pressed={letraGrande}
            onClick={onLetraGrande}
          >
            <Type size={18} aria-hidden="true" />
            Letra más grande
          </button>
        </div>
        {consultorio ? <p className={styles.consultorio}>{consultorio}</p> : null}
        {direccion ? <p className={styles.direccion}>{direccion}</p> : null}
        <h1 className={styles.nombre}>{nombre}</h1>
        <div className={styles.telefono}>
          <span>{telefono}</span>
          <button
            type="button"
            className={styles.boton}
            onClick={onEditarTelefono}
            aria-label="Editar mi teléfono"
          >
            <Pencil size={16} aria-hidden="true" />
            Editar
          </button>
        </div>
        <ul className={styles.stats}>
          {stats.map((s) => (
            <li key={s.etiqueta} className={styles.stat}>
              <span className={styles.statValor}>{s.valor}</span>
              <span className={styles.statEtiqueta}>{s.etiqueta}</span>
            </li>
          ))}
        </ul>
      </div>
    </header>
  );
}
