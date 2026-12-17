// Cliente único de Supabase (ESPECIFICACION §7.1, Fase 1b-3). En el frontend solo van la URL del
// proyecto y la clave publishable/anon (CLAUDE.md, regla 6).
import { createClient, type SupabaseClient } from '@supabase/supabase-js';
import { claveEsSecreta } from './claves';

/** Por qué no hay cliente. `null` = hay cliente. */
export type MotivoSinCliente = 'faltan-variables' | 'clave-secreta';

export interface ConfiguracionSupabase {
  url: string | undefined;
  clave: string | undefined;
}

export interface ResultadoCliente {
  cliente: SupabaseClient | null;
  motivo: MotivoSinCliente | null;
}

/** Mensaje para la persona cuando no se puede ingresar (sin detalles técnicos). */
export const MSG_SIN_CONEXION =
  'El ingreso no está disponible en este momento. Probá de nuevo más tarde.';

/**
 * Explica a quien desarrolla qué falta, sin mostrar ningún valor. Se usa en la consola de
 * desarrollo y en los tests; la persona solo ve `MSG_SIN_CONEXION`.
 */
export function explicarMotivo(motivo: MotivoSinCliente): string {
  if (motivo === 'clave-secreta') {
    return 'VITE_SUPABASE_ANON_KEY tiene una clave secreta: no se crea el cliente. Usá la clave publishable/anon.';
  }
  return 'Faltan VITE_SUPABASE_URL o VITE_SUPABASE_ANON_KEY (ver .env.example): el ingreso queda deshabilitado.';
}

export function crearCliente({ url, clave }: ConfiguracionSupabase): ResultadoCliente {
  if (!url?.trim() || !clave?.trim()) return { cliente: null, motivo: 'faltan-variables' };
  if (claveEsSecreta(clave)) return { cliente: null, motivo: 'clave-secreta' };
  return { cliente: createClient(url, clave), motivo: null };
}

const resultado = crearCliente({
  url: import.meta.env.VITE_SUPABASE_URL as string | undefined,
  clave: import.meta.env.VITE_SUPABASE_ANON_KEY as string | undefined,
});

if (resultado.motivo && import.meta.env.DEV) {
  console.warn(explicarMotivo(resultado.motivo));
}

/** `null` en previews y builds sin variables: la app abre y el ingreso muestra un error claro. */
export const supabase: SupabaseClient | null = resultado.cliente;
export const motivoSinCliente: MotivoSinCliente | null = resultado.motivo;

/** Cierra la sesión en el servidor y, si falla (red o 5xx), igual la borra de este dispositivo. */
export async function cerrarSesion(cliente: SupabaseClient | null = supabase): Promise<void> {
  if (!cliente) return;
  try {
    const { error } = await cliente.auth.signOut();
    if (error) await cliente.auth.signOut({ scope: 'local' });
  } catch {
    await cliente.auth.signOut({ scope: 'local' }).catch(() => undefined);
  }
}
