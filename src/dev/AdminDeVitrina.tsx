import { Navigate, useNavigate, useParams } from 'react-router';
import { PanelAdmin } from '../features/admin/PanelAdmin';
import { esTabAdmin } from '../app/rutas';

/** Panel del Super Admin en la vitrina (hoy solo tiene estados vacíos). */
export function AdminDeVitrina() {
  const { tab } = useParams();
  const navegar = useNavigate();
  if (!esTabAdmin(tab)) return <Navigate to="/vitrina/admin/profesionales" replace />;
  return (
    <PanelAdmin
      tab={tab}
      base="/vitrina/admin"
      onSalir={async () => {
        await navegar('/vitrina');
      }}
    />
  );
}
