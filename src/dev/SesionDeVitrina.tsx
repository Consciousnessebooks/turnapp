import { useMemo, type ReactNode } from 'react';
import { useNavigate } from 'react-router';
import { SesionContexto, type Sesion } from '../app/sesion/contexto';
import { clienteVitrina } from './clienteVitrina';
import { PROFESIONAL_VITRINA } from './datosVitrina';

/** Sesión simulada de profesional con el cliente ficticio. "Salir" vuelve al índice. */
export function SesionDeVitrina({ children }: { children: ReactNode }) {
  const navegar = useNavigate();
  const valor = useMemo<Sesion>(
    () => ({
      sesion: {
        estado: 'con-rol',
        rol: { tipo: 'profesional', profesionalId: PROFESIONAL_VITRINA },
      },
      aviso: null,
      limpiarAviso: () => undefined,
      ingresar: () => Promise.resolve({ ok: false, mensaje: 'En la vista previa no se ingresa.' }),
      salir: async () => {
        await navegar('/vitrina');
      },
      cliente: clienteVitrina(),
    }),
    [navegar],
  );
  return <SesionContexto.Provider value={valor}>{children}</SesionContexto.Provider>;
}
