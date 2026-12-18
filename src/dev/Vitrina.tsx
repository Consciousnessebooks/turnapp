import { Link, Navigate, Route, Routes } from 'react-router';
import { useTitulo } from '../app/useTitulo';
import { AdminDeVitrina } from './AdminDeVitrina';
import { IndiceVitrina } from './IndiceVitrina';
import { PanelDeVitrina } from './PanelDeVitrina';
import { PortalDeVitrina } from './PortalDeVitrina';
import styles from './Vitrina.module.css';

/**
 * Vitrina `/vitrina/*` (§4.11 y §5.6): las pantallas con datos ficticios y guardado simulado para
 * que Martín las valide en la preview. Solo existe en builds con `__VITRINA__` (scripts/vitrina.ts).
 */
export default function Vitrina() {
  useTitulo('Vista previa · TURNAPP');
  return (
    <>
      <aside className={styles.banner} aria-label="Vista previa">
        Vista previa con datos de ejemplo
        <Link to="/vitrina" className={styles.bannerLink}>
          Ver todas las pantallas
        </Link>
      </aside>
      <Routes>
        <Route index element={<IndiceVitrina />} />
        <Route path="panel/:tab" element={<PanelDeVitrina />} />
        <Route path="admin/:tab" element={<AdminDeVitrina />} />
        <Route path="portal" element={<PortalDeVitrina />} />
        <Route path="*" element={<Navigate to="/vitrina" replace />} />
      </Routes>
    </>
  );
}
