import type { ReactNode } from 'react';
import { Link, Navigate } from 'react-router';
import { PaginaMensaje, claseAccion } from '../components/ui/PaginaMensaje';
import type { Rol } from '../services/roles';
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
  if (sesion.estado === 'error') {
    return (
      <PaginaMensaje
        titulo="No pudimos abrir tu cuenta"
        acciones={
          <Link to={RUTAS.inicio} reloadDocument className={claseAccion.principal}>
            Volver a intentar
          </Link>
        }
      >
        <p role="alert">Puede que no haya internet. Probá de nuevo en un rato.</p>
      </PaginaMensaje>
    );
  }
  if (sesion.rol.tipo !== tipo) return <Navigate to={rutaDeRol(sesion.rol)} replace />;
  return <>{children(sesion.rol as Extract<RolConAcceso, { tipo: T }>)}</>;
}
