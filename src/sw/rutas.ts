// Decisiones puras del service worker: qué pedidos maneja y cuáles deja pasar a la red sin
// tocarlos. Sin dependencias de navegador ni de Workbox, para poder testearlas en Node.
// Regla explícita (ESPECIFICACION §7.2): el service worker NUNCA intercepta Supabase.

/** Hosts que el service worker deja pasar siempre, sin interceptar ni cachear. */
const SUFIJOS_PROHIBIDOS = ['supabase.co', 'supabase.in'] as const;

/** Archivos que se piden por su nombre y nunca deben responderse con el shell de la SPA. */
const RUTAS_DE_ARCHIVO = [
  '/sw.js',
  '/manifest.webmanifest',
  '/manifest.json',
  '/offline.html',
  '/offline.css',
];

/** Página que se muestra si una navegación no se puede resolver ni con el shell ni con la red. */
export const PAGINA_OFFLINE = '/offline.html';

/** Shell de la SPA (precacheado): responde las navegaciones de la app. */
export const SHELL = '/index.html';

/** Caché de los assets con hash que no están en el precache (por ejemplo, chunks diferidos). */
export const CACHE_ASSETS = 'turnapp-assets-v1';

export function esSupabase(url: URL): boolean {
  const host = url.hostname.toLowerCase();
  return SUFIJOS_PROHIBIDOS.some((sufijo) => host === sufijo || host.endsWith(`.${sufijo}`));
}

/** Solo se maneja lo del propio origen, por http(s), y nunca Supabase. */
export function debeManejar(url: URL, origen: string): boolean {
  if (esSupabase(url)) return false;
  if (url.protocol !== 'https:' && url.protocol !== 'http:') return false;
  return url.origin === origen;
}

/** Assets con hash de Vite (`/assets/nombre-HASH.ext`): inmutables, se cachean al usarse. */
export function esAssetConHash(url: URL, origen: string): boolean {
  return debeManejar(url, origen) && url.pathname.startsWith('/assets/');
}

/**
 * Navegaciones que responde el shell. Quedan afuera los archivos pedidos por nombre (sw.js,
 * manifest, assets, íconos, cualquier ruta con extensión): esos van a la red y dan 404 si faltan.
 */
export function esNavegacionDeLaApp(url: URL, origen: string): boolean {
  if (!debeManejar(url, origen)) return false;
  const ruta = url.pathname;
  if (RUTAS_DE_ARCHIVO.includes(ruta)) return false;
  if (ruta.startsWith('/assets/') || ruta.startsWith('/icons/')) return false;
  const ultimo = ruta.slice(ruta.lastIndexOf('/') + 1);
  return !ultimo.includes('.');
}

/**
 * Saca el manifest de la lista de precache: vite-plugin-pwa lo agrega siempre, pero tiene que
 * pedirse a la red con su `no-cache` (§7.1) para que el navegador vea los cambios.
 */
export function sinManifest<T extends string | { url: string }>(entradas: T[]): T[] {
  return entradas.filter((entrada) => {
    const url = typeof entrada === 'string' ? entrada : entrada.url;
    return url.replace(/^\//, '') !== 'manifest.webmanifest';
  });
}

/** Mensaje que manda la página para activar la versión nueva (workbox-window lo usa igual). */
export function esPedidoDeActivar(dato: unknown): boolean {
  return (
    typeof dato === 'object' && dato !== null && 'type' in dato && dato.type === 'SKIP_WAITING'
  );
}
