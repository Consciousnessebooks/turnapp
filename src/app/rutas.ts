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

export function rutaDeRol(rol: Exclude<Rol, { tipo: 'sin-acceso' }>): string {
  return rol.tipo === 'admin' ? RUTAS.admin : RUTAS.panelHoy;
}
