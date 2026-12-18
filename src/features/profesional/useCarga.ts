import { useCallback, useEffect, useRef, useState } from 'react';
import { ErrorDatosPanel } from '../../services/panel';

export type Carga<T> =
  | { estado: 'cargando' }
  | { estado: 'ok'; datos: T }
  | { estado: 'error'; mensaje: string; sinConexion: boolean };

interface Resultado<T> {
  clave: string;
  intento: number;
  carga: Carga<T>;
}

const MENSAJE_GENERICO = 'No pudimos cargar tus datos. Revisá la conexión y volvé a intentar.';
export const MENSAJE_SIN_CONEXION = 'Estás sin conexión';

const estaSinConexion = () => typeof navigator !== 'undefined' && !navigator.onLine;

/**
 * Corre `cargar` cada vez que cambia `clave` (o al reintentar) y descarta respuestas viejas. Con
 * `clave` null no carga (por ejemplo, sin cliente) y queda en "cargando".
 */
export function useCarga<T>(
  clave: string | null,
  cargar: () => Promise<T>,
): Carga<T> & { reintentar: () => void } {
  const cargarRef = useRef(cargar);
  // Se actualiza antes del efecto de carga (los efectos corren en orden de declaración).
  useEffect(() => {
    cargarRef.current = cargar;
  });
  const [intento, setIntento] = useState(0);
  const [resultado, setResultado] = useState<Resultado<T> | null>(null);

  useEffect(() => {
    if (clave === null) return undefined;
    let vigente = true;
    cargarRef.current().then(
      (datos) => {
        if (vigente) setResultado({ clave, intento, carga: { estado: 'ok', datos } });
      },
      (error: unknown) => {
        if (!vigente) return;
        // Sin conexión, el mensaje lo dice; si no, solo se muestra el mensaje de errores pensados
        // para la UI (sin detalle técnico).
        const sinConexion = estaSinConexion();
        const mensaje = sinConexion
          ? MENSAJE_SIN_CONEXION
          : error instanceof ErrorDatosPanel
            ? error.message
            : MENSAJE_GENERICO;
        setResultado({ clave, intento, carga: { estado: 'error', mensaje, sinConexion } });
      },
    );
    return () => {
      vigente = false;
    };
  }, [clave, intento]);

  const reintentar = useCallback(() => {
    setIntento((n) => n + 1);
  }, []);

  const vigente = resultado && resultado.clave === clave && resultado.intento === intento;
  const carga: Carga<T> = vigente ? resultado.carga : { estado: 'cargando' };
  const fallo = carga.estado === 'error';

  // Al volver la conexión, si la última carga falló, se reintenta sola.
  useEffect(() => {
    if (!fallo) return undefined;
    window.addEventListener('online', reintentar);
    return () => {
      window.removeEventListener('online', reintentar);
    };
  }, [fallo, reintentar]);

  return { ...carga, reintentar };
}
