import { ArrowLeft, Bell, Calendar, Home, LogOut, Settings, Users } from 'lucide-react';
import { Link, useNavigate } from 'react-router';
import { Logo } from '../../components/ui/Logo';
import { TabPanel, Tabs, type TabItem } from '../../components/ui';
import { RUTAS, type TabPanel as ClaveTab } from '../../app/rutas';
import { useSesion } from '../../app/sesion/contexto';
import { SeccionConfiguracion, TabAlertas } from './TabAlertas';
import { ContenidoTab } from './ContenidoTab';
import styles from './Panel.module.css';

type Pestania = Exclude<ClaveTab, 'configuracion'>;

const PESTANIAS: readonly TabItem<Pestania>[] = [
  { id: 'hoy', label: 'Hoy', icon: Home },
  { id: 'agenda', label: 'Agenda', icon: Calendar },
  { id: 'pacientes', label: 'Pacientes', icon: Users },
  { id: 'alertas', label: 'Alertas', icon: Bell },
];

const ID_TABS = 'panel';

interface Props {
  profesionalId: string;
  tab: ClaveTab;
  onSalir: () => Promise<void>;
  /** Ruta base de las pestañas; la vitrina pasa `/vitrina/panel` para no salir de ella. */
  base?: string;
}

/** Panel del profesional (§4.5): cabecera fija, pestañas por ruta y contenido de ancho máx. 800px. */
export function PanelProfesional({ profesionalId, tab, onSalir, base = RUTAS.panel }: Props) {
  const { cliente } = useSesion();
  const navegar = useNavigate();

  return (
    <div className={styles.pagina}>
      <div className={styles.fijo}>
        <header className={styles.cabecera}>
          <span className={styles.marca}>
            <Logo />
            <span className={styles.nombreApp}>TURNAPP</span>
            <span className={styles.rol}>Profesional</span>
          </span>
          <nav className={styles.accionesCabecera} aria-label="Cuenta">
            <Link
              to={`${base}/configuracion`}
              className={styles.botonCabecera}
              aria-current={tab === 'configuracion' ? 'page' : undefined}
            >
              <Settings size={16} aria-hidden="true" />
              <span className={styles.textoBoton}>Configuración</span>
            </Link>
            <button
              type="button"
              className={styles.botonCabecera}
              onClick={() => {
                void onSalir();
              }}
            >
              <LogOut size={16} aria-hidden="true" /> Salir
            </button>
          </nav>
        </header>
        {tab === 'configuracion' ? null : (
          <nav aria-label="Panel">
            <Tabs
              items={PESTANIAS}
              value={tab}
              onChange={(id) => {
                void navegar(`${base}/${id}`);
              }}
              ariaLabel="Secciones del panel"
              idBase={ID_TABS}
            />
          </nav>
        )}
      </div>

      {tab === 'configuracion' ? (
        <main className={styles.contenido}>
          <Link to={`${base}/hoy`} className={styles.volver}>
            <ArrowLeft size={16} aria-hidden="true" /> Volver al panel
          </Link>
          <SeccionConfiguracion />
        </main>
      ) : (
        <main className={styles.contenido}>
          <TabPanel idBase={ID_TABS} tabId={tab} className={styles.tabPanel}>
            {tab === 'alertas' ? (
              <TabAlertas />
            ) : (
              <ContenidoTab tab={tab} cliente={cliente ?? null} profesionalId={profesionalId} />
            )}
          </TabPanel>
        </main>
      )}
    </div>
  );
}
