import { Activity, BarChart3, LogOut, Users } from 'lucide-react';
import { useNavigate } from 'react-router';
import { Logo } from '../../components/ui/Logo';
import { TabPanel, Tabs, type TabItem } from '../../components/ui';
import { RUTAS, type TabAdmin } from '../../app/rutas';
import { SeccionAdmin } from './SeccionAdmin';
import styles from './PanelAdmin.module.css';

const PESTANIAS: readonly TabItem<TabAdmin>[] = [
  { id: 'profesionales', label: 'Profesionales', icon: Users },
  { id: 'dashboard', label: 'Dashboard', icon: BarChart3 },
  { id: 'plataforma', label: 'Plataforma', icon: Activity },
];

const ID_TABS = 'admin';

interface Props {
  tab: TabAdmin;
  onSalir: () => Promise<void>;
}

/** Panel del Super Admin (§4.7): fondo violeta oscuro, pestañas por ruta, solo números agregados. */
export function PanelAdmin({ tab, onSalir }: Props) {
  const navegar = useNavigate();

  return (
    <div className={styles.pagina}>
      <div className={styles.fijo}>
        <header className={styles.cabecera}>
          <span className={styles.marca}>
            <Logo admin />
            <span className={styles.nombreApp}>TURNAPP</span>
            <span className={styles.rol}>Super Admin</span>
          </span>
          <button
            type="button"
            className={styles.salir}
            onClick={() => {
              void onSalir();
            }}
          >
            <LogOut size={16} aria-hidden="true" /> Salir
          </button>
        </header>
        <nav aria-label="Panel">
          <Tabs
            items={PESTANIAS}
            value={tab}
            onChange={(id) => {
              void navegar(`${RUTAS.admin}/${id}`);
            }}
            ariaLabel="Secciones del Super Admin"
            idBase={ID_TABS}
            variant="admin"
          />
        </nav>
      </div>
      <main className={styles.contenido}>
        <TabPanel idBase={ID_TABS} tabId={tab} className={styles.tabPanel}>
          <SeccionAdmin tab={tab} />
        </TabPanel>
      </main>
    </div>
  );
}
