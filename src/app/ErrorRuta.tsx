import { useEffect } from 'react';
import { Link, useRouteError } from 'react-router';
import { PaginaMensaje, claseAccion } from '../components/ui/PaginaMensaje';
import { RUTAS } from './rutas';
import { useTitulo } from './useTitulo';

const CLAVE_RECARGA = 'turnapp:recarga-por-chunk';

/** Falla la carga de un chunk (por ejemplo, uno viejo que ya no existe después de un deploy). */
export function esErrorDeCarga(error: unknown): boolean {
  const mensaje = error instanceof Error ? error.message : '';
  return /dynamically imported module|Importing a module script failed|error loading dynamically imported/i.test(
    mensaje,
  );
}

/** Ventana en la que no se recarga de nuevo: evita un bucle si el chunk falla siempre. */
export const VENTANA_RECARGA_MS = 30_000;

function recargarUnaVez(ahora: number = Date.now()): boolean {
  try {
    const anterior = Number(sessionStorage.getItem(CLAVE_RECARGA));
    // Una marca con hora futura (reloj del dispositivo corregido) cuenta como ausente.
    if (anterior && anterior <= ahora && ahora - anterior < VENTANA_RECARGA_MS) return false;
    sessionStorage.setItem(CLAVE_RECARGA, String(ahora));
  } catch {
    return false;
  }
  window.location.reload();
  return true;
}

/**
 * Pantalla de error de la ruta raíz: reemplaza la de React Router (en inglés y con el detalle
 * interno). Sin datos técnicos ni el mensaje del error.
 */
export function ErrorRuta() {
  useTitulo();
  const error = useRouteError();
  const deCarga = esErrorDeCarga(error);

  useEffect(() => {
    if (deCarga) recargarUnaVez();
    else console.warn('Error de pantalla:', error instanceof Error ? error.name : 'desconocido');
  }, [deCarga, error]);

  return (
    <PaginaMensaje
      titulo="No pudimos abrir esta pantalla"
      acciones={
        <Link to={RUTAS.inicio} reloadDocument className={claseAccion.principal}>
          Volver a intentar
        </Link>
      }
    >
      <p>Puede que haya una versión nueva o que no haya internet. Probá de nuevo.</p>
    </PaginaMensaje>
  );
}
