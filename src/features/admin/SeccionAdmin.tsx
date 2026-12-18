import { Activity, BarChart3, UserPlus, type LucideIcon } from 'lucide-react';
import type { TabAdmin } from '../../app/rutas';
import styles from './PanelAdmin.module.css';

interface Contenido {
  titulo: string;
  icono: LucideIcon;
  vacio: string;
  texto: string;
}

/**
 * Textos de cada pestaña del Super Admin (§4.7). Hasta la Fase 3 (alta de profesionales) y la
 * v1.1 (Dashboard y Plataforma) no hay datos que mostrar: estado vacío, nunca datos de ejemplo
 * (regla 10) ni botones deshabilitados sin explicación.
 */
const CONTENIDO: Record<TabAdmin, Contenido> = {
  profesionales: {
    titulo: 'Profesionales',
    icono: UserPlus,
    vacio: 'Todavía no hay profesionales para mostrar',
    texto:
      'Pronto vas a poder crear profesionales desde acá, mandarles la invitación y ver si ya entraron.',
  },
  dashboard: {
    titulo: 'Dashboard',
    icono: BarChart3,
    vacio: 'Todavía no hay números para mostrar',
    texto:
      'Acá vas a ver cuántos profesionales, pacientes y avisos hay en total, sin datos de ningún paciente.',
  },
  plataforma: {
    titulo: 'Plataforma',
    icono: Activity,
    vacio: 'Todavía no hay chequeos para mostrar',
    texto:
      'Acá vas a ver si la base responde, la cola de avisos y el consumo de los servicios gratuitos.',
  },
};

/** Contenido de una pestaña del Super Admin: título (h1) y estado vacío. */
export function SeccionAdmin({ tab }: { tab: TabAdmin }) {
  const { titulo, icono: Icono, vacio, texto } = CONTENIDO[tab];
  return (
    <>
      <h1 className={styles.titulo}>{titulo}</h1>
      <div className={styles.vacio}>
        <Icono size={32} aria-hidden="true" className={styles.vacioIcono} />
        <h2 className={styles.vacioTitulo}>{vacio}</h2>
        <p className={styles.vacioTexto}>{texto}</p>
      </div>
    </>
  );
}
