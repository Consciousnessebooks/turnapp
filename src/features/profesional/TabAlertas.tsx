import { Bell, Settings } from 'lucide-react';
import { EstadoVacio } from './EstadoVacio';
import styles from './Panel.module.css';

/** Pestaña Alertas (§4.5). Sin datos de ejemplo: las alertas reales llegan con la Fase 4. */
export function TabAlertas() {
  return (
    <>
      <div className={styles.encabezado}>
        <h1 className={styles.titulo}>Alertas</h1>
      </div>
      <EstadoVacio icono={Bell} titulo="No tenés alertas">
        Acá vas a ver cancelaciones, avisos que no llegaron y cambios de tus pacientes.
      </EstadoVacio>
    </>
  );
}

/** Configuración (§4.5): llega con la Fase 4; mientras tanto, un estado vacío claro. */
export function SeccionConfiguracion() {
  return (
    <>
      <div className={styles.encabezado}>
        <h1 className={styles.titulo}>Configuración</h1>
      </div>
      <EstadoVacio icono={Settings} titulo="Todavía no hay opciones para configurar">
        Pronto vas a poder cargar tu horario de atención, la duración de las sesiones y los avisos a
        tus pacientes.
      </EstadoVacio>
    </>
  );
}
