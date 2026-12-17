import { createContext, useContext } from 'react';
import type { SupabaseClient } from '@supabase/supabase-js';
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
  /**
   * Cliente de Supabase para los servicios de las pantallas con rol. `null` mientras carga o si
   * faltan las variables; opcional para que los dobles de los tests no tengan que darlo.
   */
  cliente?: SupabaseClient | null;
}

export const SesionContexto = createContext<Sesion | null>(null);

export function useSesion(): Sesion {
  const sesion = useContext(SesionContexto);
  if (!sesion) throw new Error('useSesion se usa dentro de <SesionProvider>.');
  return sesion;
}
