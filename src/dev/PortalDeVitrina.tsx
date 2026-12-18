import { useState } from 'react';
import { Toast } from '../components/ui';
import { PortalPaciente } from '../features/paciente/PortalPaciente';
import { portalVitrina } from './datosVitrina';

/** Portal del paciente con datos ficticios: cancelar solo cambia el estado local. */
export function PortalDeVitrina() {
  const [datos, setDatos] = useState(portalVitrina);
  const [aviso, setAviso] = useState<string | null>(null);
  return (
    <>
      <PortalPaciente
        {...datos}
        onCancelar={(id) =>
          new Promise<void>((resolver) => {
            setTimeout(() => {
              setDatos((d) => ({
                ...d,
                turnos: d.turnos.map((t) => (t.id === id ? { ...t, estado: 'cancelado' } : t)),
              }));
              resolver();
            }, 400);
          })
        }
        onEditarTelefono={() => {
          setAviso('En la vista previa el teléfono no se cambia: llega con el portal real.');
        }}
      />
      <Toast msg={aviso} type="info" portal />
    </>
  );
}
