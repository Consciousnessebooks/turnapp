import { Home, LogOut, Settings, Users } from 'lucide-react';
import { useNavigate } from 'react-router';
import { Logo } from '../../components/ui/Logo';
import { TabPanel, Tabs, type TabItem } from '../../components/ui';
import { RUTAS, type TabAdmin } from '../../app/rutas';
import { SeccionAdmin } from './SeccionAdmin';
import styles from './PanelAdmin.module.css';

const PESTANIAS: readonly TabItem<TabAdmin>[] = [
  { id: 'profesionales', label: 'Profesionales', icon: Users },
  { id: 'dashboard', label: 'Dashboard', icon: Home },
  { id: 'plataforma', label: 'Plataforma', icon: Settings },
];

const ID_TABS = 'admin';

interface Props {
  tab: TabAdmin;
  onSalir: () => Promise<void>;
  /** Ruta base de las pestañas; la vitrina pasa `/vitrina/admin` para no salir de ella. */
  base?: string;
}

/** Panel del Super Admin (§4.7): fondo violeta oscuro, pestañas por ruta, solo números agregados. */
export function PanelAdmin({ tab, onSalir, base = RUTAS.admin }: Props) {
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
              void navegar(`${base}/${id}`);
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
