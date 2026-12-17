import { createContext, useContext } from 'react';
import type { Rol } from '../../services/roles';

export type EstadoSesion =
  /** Todavía no se sabe si hay sesión o se está resolviendo el rol. */
  | { estado: 'cargando' }
  | { estado: 'sin-sesion' }
  | { estado: 'con-rol'; rol: Exclude<Rol, { tipo: 'sin-acceso' }> }
  /** Hay sesión pero no se pudo leer el rol (red o permisos). No se cierra la sesión. */
  | { estado: 'error' };

export type ResultadoIngreso = { ok: true } | { ok: false; mensaje: string };

export interface Sesion {
  sesion: EstadoSesion;
  /** Mensaje para mostrar una vez (por ejemplo, "Tu usuario todavía no tiene acceso"). */
  aviso: string | null;
  limpiarAviso: () => void;
  ingresar: (email: string, clave: string) => Promise<ResultadoIngreso>;
  salir: () => Promise<void>;
}

export const SesionContexto = createContext<Sesion | null>(null);

export function useSesion(): Sesion {
  const sesion = useContext(SesionContexto);
  if (!sesion) throw new Error('useSesion se usa dentro de <SesionProvider>.');
  return sesion;
}
