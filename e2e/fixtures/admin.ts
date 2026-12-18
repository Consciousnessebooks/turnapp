// Supabase falso para e2e/admin.spec.ts (regla 10: solo fixtures). El usuario de la sesión
// ficticia de ./panel es Super Admin: `super_admin` devuelve su fila. El admin no pide nada más.
import type { SupabaseFalso } from '../vigilancia';
import { USUARIO } from './panel';

export const SUPABASE_ADMIN: SupabaseFalso = {
  '/rest/v1/super_admin': [{ user_id: USUARIO }],
};
