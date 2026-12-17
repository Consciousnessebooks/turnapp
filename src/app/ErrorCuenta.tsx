import { Link } from 'react-router';
import { PaginaMensaje, claseAccion } from '../components/ui/PaginaMensaje';
import { RUTAS } from './rutas';

/** Hay sesión pero no se pudo leer el rol (red o permisos). No se cierra la sesión. */
export function ErrorCuenta() {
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
