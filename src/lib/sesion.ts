// Utilidades de sesión sin importar @supabase/supabase-js (solo tipos): así la landing, /inicio y
// /p no cargan el cliente completo en el bundle inicial (§8.1, code-splitting por ruta).
import type { SupabaseClient } from '@supabase/supabase-js';

/** Mensaje para la persona cuando no se puede ingresar (sin detalles técnicos). */
export const MSG_SIN_CONEXION =
  'El ingreso no está disponible en este momento. Probá de nuevo más tarde.';

/** Cierra la sesión en el servidor y, si falla (red o 5xx), igual la borra de este dispositivo. */
export async function cerrarSesion(cliente: SupabaseClient | null): Promise<void> {
  if (!cliente) return;
  try {
    const { error } = await cliente.auth.signOut();
    if (error) await cliente.auth.signOut({ scope: 'local' });
  } catch {
    await cliente.auth.signOut({ scope: 'local' }).catch(() => undefined);
  }
}
