import type { SupabaseClient } from '@supabase/supabase-js';
import { ConTitulo, type PestaniaConDatos } from './ConTitulo';
import { ErrorCarga } from './ErrorCarga';
import { TabAgenda } from './TabAgenda';
import { TabHoy } from './TabHoy';
import { TabPacientes } from './TabPacientes';
import { usePanelDatos } from './usePanelDatos';
import styles from './Panel.module.css';

export const MSG_SIN_CLIENTE =
  'No pudimos conectarnos con TURNAPP. Revisá la conexión y volvé a intentar.';

interface Props {
  tab: PestaniaConDatos;
  cliente: SupabaseClient | null;
  profesionalId: string;
}

/** Carga los datos del mes y muestra la pestaña; estados de carga y error compartidos. */
export function ContenidoTab({ tab, cliente, profesionalId }: Props) {
  const datos = usePanelDatos(cliente, profesionalId);

  if (!cliente) {
    return (
      <ConTitulo tab={tab}>
        <ErrorCarga
          mensaje={MSG_SIN_CLIENTE}
          onReintentar={() => {
            window.location.reload();
          }}
        />
      </ConTitulo>
    );
  }
  if (datos.estado === 'cargando') {
    return (
      <ConTitulo tab={tab}>
        <p className={styles.bajada} role="status">
          Cargando tus datos...
        </p>
      </ConTitulo>
    );
  }
  if (datos.estado === 'error') {
    return (
      <ConTitulo tab={tab}>
        <ErrorCarga
          mensaje={datos.mensaje}
          sinConexion={datos.sinConexion}
          onReintentar={datos.reintentar}
        />
      </ConTitulo>
    );
  }
  if (tab === 'agenda') {
    return (
      <TabAgenda
        cliente={cliente}
        profesionalId={profesionalId}
        hoy={datos.datos.hoy}
        pacientes={datos.datos.pacientes}
      />
    );
  }
  if (tab === 'pacientes') return <TabPacientes pacientes={datos.datos.pacientes} />;
  return <TabHoy datos={datos.datos} />;
}
