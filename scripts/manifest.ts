// Manifest único de la PWA (ESPECIFICACION §7.2). Lo publica vite-plugin-pwa como
// /manifest.webmanifest y lo enlaza en index.html.
// `id`, `scope` y `start_url` NO se cambian nunca: cambiarlos rompe instalaciones existentes.
import type { ManifestOptions } from 'vite-plugin-pwa';

const ICONO = (archivo: string, tam: number, proposito: 'any' | 'maskable') => ({
  src: `/icons/${archivo}`,
  sizes: `${String(tam)}x${String(tam)}`,
  type: 'image/png',
  purpose: proposito,
});

export const MANIFEST: Partial<ManifestOptions> = {
  id: '/',
  name: 'TURNAPP',
  short_name: 'TURNAPP',
  // Neutra a propósito: se ve en el teléfono del paciente (§7.7, sin datos clínicos).
  description: 'Tus turnos y avisos, en un solo lugar.',
  lang: 'es-AR',
  dir: 'ltr',
  start_url: '/inicio?fuente=pwa',
  scope: '/',
  display: 'standalone',
  theme_color: '#0891b2',
  background_color: '#f8fafc',
  categories: ['medical', 'productivity'],
  icons: [
    ICONO('icono-192.png', 192, 'any'),
    ICONO('icono-512.png', 512, 'any'),
    ICONO('icono-maskable-192.png', 192, 'maskable'),
    ICONO('icono-maskable-512.png', 512, 'maskable'),
  ],
  shortcuts: [
    {
      name: 'Hoy',
      short_name: 'Hoy',
      url: '/panel/hoy',
      icons: [ICONO('icono-192.png', 192, 'any')],
    },
    {
      name: 'Agenda',
      short_name: 'Agenda',
      url: '/panel/agenda',
      icons: [ICONO('icono-192.png', 192, 'any')],
    },
  ],
  // `screenshots` (2 narrow 1080x1920 y 1 wide 1920x1080 con datos ficticios) llegan en la
  // Fase 1b-3, con la vitrina. No se inventan capturas.
};
