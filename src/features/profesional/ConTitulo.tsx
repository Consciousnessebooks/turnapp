import type { ReactNode } from 'react';
import { horaEnZona, saludoPorHora } from '../../lib/fechas';
import styles from './Panel.module.css';

export type PestaniaConDatos = 'hoy' | 'agenda' | 'pacientes';

const tituloDe = (tab: PestaniaConDatos) =>
  tab === 'agenda' ? 'Agenda' : tab === 'pacientes' ? 'Pacientes' : saludoPorHora(horaEnZona());

/** Mientras carga o si falla, la pestaña conserva su título (el mismo h1 que con datos). */
export function ConTitulo({ tab, children }: { tab: PestaniaConDatos; children: ReactNode }) {
  return (
    <>
      <div className={styles.encabezado}>
        <h1 className={styles.titulo}>{tituloDe(tab)}</h1>
      </div>
      {children}
    </>
  );
}
