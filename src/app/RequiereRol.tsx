import type { ReactNode } from 'react';
import { Navigate } from 'react-router';
import { PaginaMensaje } from '../components/ui/PaginaMensaje';
import type { Rol } from '../services/roles';
import { ErrorCuenta } from './ErrorCuenta';
import { RUTAS, rutaDeRol } from './rutas';
import { useSesion } from './sesion/contexto';

type RolConAcceso = Exclude<Rol, { tipo: 'sin-acceso' }>;

interface RequiereRolProps<T extends RolConAcceso['tipo']> {
  tipo: T;
  children: (rol: Extract<RolConAcceso, { tipo: T }>) => ReactNode;
}

/**
 * Guarda de ruta. La autorización real es RLS en la base (CLAUDE.md); esto solo evita mostrar
 * pantallas a quien no corresponde.
 */
export function RequiereRol<T extends RolConAcceso['tipo']>({
  tipo,
  children,
}: RequiereRolProps<T>) {
  const { sesion } = useSesion();

  if (sesion.estado === 'sin-sesion') return <Navigate to={RUTAS.ingresar} replace />;
  if (sesion.estado === 'cargando') {
    return (
      <PaginaMensaje titulo="Abriendo TURNAPP">
        <p role="status">Un momento...</p>
      </PaginaMensaje>
    );
  }
  if (sesion.estado === 'error') return <ErrorCuenta />;
  if (sesion.rol.tipo !== tipo) return <Navigate to={rutaDeRol(sesion.rol)} replace />;
  return <>{children(sesion.rol as Extract<RolConAcceso, { tipo: T }>)}</>;
}
