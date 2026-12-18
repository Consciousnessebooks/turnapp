import type { Rol } from '../services/roles';

/** Rutas de §7.1. `id`, `scope` y `start_url` del manifest dependen de estas: no se cambian. */
export const RUTAS = {
  landing: '/',
  inicio: '/inicio',
  ingresar: '/ingresar',
  authCallback: '/auth/callback',
  nuevaClave: '/auth/nueva-clave',
  panel: '/panel',
  panelHoy: '/panel/hoy',
  admin: '/admin',
  portal: '/p',
  terminos: '/legal/terminos',
  privacidad: '/legal/privacidad',
} as const;

/** Tabs del panel profesional (§4.5). */
export const TABS_PANEL = ['hoy', 'agenda', 'pacientes', 'alertas', 'configuracion'] as const;
export type TabPanel = (typeof TABS_PANEL)[number];

export function esTabPanel(valor: string | undefined): valor is TabPanel {
  return (TABS_PANEL as readonly string[]).includes(valor ?? '');
}

/** Tabs del Super Admin (§4.7). La primera es la de entrada a `/admin`. */
export const TABS_ADMIN = ['profesionales', 'dashboard', 'plataforma'] as const;
export type TabAdmin = (typeof TABS_ADMIN)[number];

export function esTabAdmin(valor: string | undefined): valor is TabAdmin {
  return (TABS_ADMIN as readonly string[]).includes(valor ?? '');
}

export const ADMIN_INICIO = `${RUTAS.admin}/${TABS_ADMIN[0]}`;

export function rutaDeRol(rol: Exclude<Rol, { tipo: 'sin-acceso' }>): string {
  return rol.tipo === 'admin' ? RUTAS.admin : RUTAS.panelHoy;
}
