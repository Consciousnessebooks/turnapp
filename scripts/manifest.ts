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
  // UI de instalación enriquecida de Chrome (web.dev "richer install UI"): PNG o JPEG, lados entre
  // 320 y 3840 px, el mayor ≤ 2,3 veces el menor y la misma proporción dentro de cada
  // `form_factor`. Capturas de la vitrina (datos ficticios), sin el banner de vista previa.
  // Fuera del precache: solo las pide el navegador al ofrecer la instalación.
  screenshots: [
    {
      src: '/capturas/portal.png',
      sizes: '720x1280',
      type: 'image/png',
      form_factor: 'narrow',
      label: 'Tus turnos del mes, en el celular',
    },
    {
      src: '/capturas/hoy.png',
      sizes: '720x1280',
      type: 'image/png',
      form_factor: 'narrow',
      label: 'Resumen del día para el profesional',
    },
    {
      src: '/capturas/agenda.png',
      sizes: '1280x720',
      type: 'image/png',
      form_factor: 'wide',
      label: 'Agenda semanal en la computadora',
    },
  ],
};
