// Resolución del rol del usuario con sesión. Usa las mismas tablas que el monolito
// (`super_admin` y `profesionales`); en la Fase 2 se reemplaza por `mi_rol()` sin tocar la UI.
import type { SupabaseClient } from '@supabase/supabase-js';

export type Rol =
  | { tipo: 'admin' }
  | { tipo: 'profesional'; profesionalId: string }
  /** La cuenta existe pero no tiene acceso: se cierra la sesión. */
  | { tipo: 'sin-acceso' };

interface FilaId {
  id: string;
}

/**
 * Devuelve el rol o lanza si falla la consulta (red o permisos). Un error NO es "sin acceso":
 * quien llama no cierra la sesión por un error.
 */
export async function resolverRol(cliente: SupabaseClient, userId: string): Promise<Rol> {
  const admin = await cliente
    .from('super_admin')
    .select('user_id')
    .eq('user_id', userId)
    .maybeSingle();
  if (admin.error) throw admin.error;
  if (admin.data) return { tipo: 'admin' };

  const profesional = await cliente
    .from('profesionales')
    .select('id')
    .eq('user_id', userId)
    .maybeSingle<FilaId>();
  if (profesional.error) throw profesional.error;
  if (profesional.data) return { tipo: 'profesional', profesionalId: profesional.data.id };

  return { tipo: 'sin-acceso' };
}
