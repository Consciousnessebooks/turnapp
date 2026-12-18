import { Navigate, useNavigate, useParams } from 'react-router';
import { PanelProfesional } from '../features/profesional/PanelProfesional';
import { esTabPanel } from '../app/rutas';
import { PROFESIONAL_VITRINA } from './datosVitrina';
import { SesionDeVitrina } from './SesionDeVitrina';

/** Panel del profesional con datos ficticios. */
export function PanelDeVitrina() {
  const { tab } = useParams();
  const navegar = useNavigate();
  if (!esTabPanel(tab)) return <Navigate to="/vitrina/panel/hoy" replace />;
  return (
    <SesionDeVitrina>
      <PanelProfesional
        profesionalId={PROFESIONAL_VITRINA}
        tab={tab}
        base="/vitrina/panel"
        onSalir={async () => {
          await navegar('/vitrina');
        }}
      />
    </SesionDeVitrina>
  );
}
