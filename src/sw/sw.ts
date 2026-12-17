/// <reference lib="webworker" />
// Service worker de TURNAPP (Fase 1b-2: sin avisos; los avisos llegan en la Fase 6).
// - Precache del shell: lo que inyecta vite-plugin-pwa en `self.__WB_MANIFEST` (globPatterns en
//   vite.config.ts).
// - Navegaciones de la app: shell precacheado; si no está, la red; sin red, la página offline.
// - Assets con hash fuera del precache (chunks del panel y del admin, N-15): CacheFirst al usarse
//   (caché que se vacía en cada versión). Un paciente no los baja.
// - NUNCA intercepta Supabase ni otros orígenes: no hay ruta que los acepte, así que el navegador
//   los resuelve como si no hubiera service worker (src/sw/rutas.ts).
// - Actualización: se activa solo cuando la página manda {type: 'SKIP_WAITING'}.
import { cleanupOutdatedCaches, matchPrecache, precacheAndRoute } from 'workbox-precaching';
import type { PrecacheEntry } from 'workbox-precaching';
import { registerRoute, setCatchHandler } from 'workbox-routing';
import { CacheFirst } from 'workbox-strategies';
import {
  CACHE_ASSETS,
  PAGINA_OFFLINE,
  SHELL,
  esAssetConHash,
  esNavegacionDeLaApp,
  esPedidoDeActivar,
  sinManifest,
} from './rutas.ts';

declare const self: ServiceWorkerGlobalScope & {
  __WB_MANIFEST: (string | PrecacheEntry)[];
};

const ORIGEN = self.location.origin;

cleanupOutdatedCaches();
precacheAndRoute(sinManifest(self.__WB_MANIFEST));

async function paginaOffline(): Promise<Response> {
  return (await matchPrecache(PAGINA_OFFLINE)) ?? Response.error();
}

// Navegaciones de la app. Las que no son de la app (otro origen, Supabase, /sw.js, el manifest,
// /assets/*, /icons/*, rutas con extensión) no tienen ruta: van a la red sin tocar.
registerRoute(
  ({ url, request }) => request.mode === 'navigate' && esNavegacionDeLaApp(url, ORIGEN),
  async ({ request }) => {
    const shell = await matchPrecache(SHELL);
    if (shell) return shell;
    try {
      return await fetch(request);
    } catch {
      return paginaOffline();
    }
  },
);

registerRoute(
  ({ url, request }) => request.method === 'GET' && esAssetConHash(url, ORIGEN),
  new CacheFirst({ cacheName: CACHE_ASSETS }),
);

setCatchHandler(async ({ request }) => {
  if (request.destination === 'document') return paginaOffline();
  return Response.error();
});

self.addEventListener('message', (evento) => {
  if (esPedidoDeActivar(evento.data)) void self.skipWaiting();
});

// Cada versión nueva arranca con la caché de assets vacía: los chunks viejos no se acumulan.
self.addEventListener('activate', (evento) => {
  evento.waitUntil(caches.delete(CACHE_ASSETS));
});
