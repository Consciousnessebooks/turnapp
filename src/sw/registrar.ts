// Registro del service worker y estado de actualización (ESPECIFICACION §7.2).
// Sin script inline: vite-plugin-pwa con `injectRegister: false` y este módulo, que importa
// `virtual:pwa-register`. La UI (banner "Hay una versión nueva" con "Actualizar") llega en la
// Fase 1b-3 y se suscribe con `suscribirActualizacion` + `leerEstadoActualizacion` (compatibles con
// `useSyncExternalStore`) y llama a `actualizar()`.
import { registerSW } from 'virtual:pwa-register';

export interface EstadoActualizacion {
  /** Hay una versión nueva instalada y esperando: mostrar "Hay una versión nueva". */
  hayVersionNueva: boolean;
  /** El shell quedó en caché: la app abre sin conexión desde la próxima visita. */
  listaSinConexion: boolean;
  /** El registro falló: la app anda igual, pero sin modo sin conexión ni actualizaciones. */
  errorRegistro: boolean;
}

/** Cada cuánto se busca una versión nueva con la app abierta. */
export const INTERVALO_BUSQUEDA_MS = 60 * 60 * 1000;

let estado: EstadoActualizacion = {
  hayVersionNueva: false,
  listaSinConexion: false,
  errorRegistro: false,
};
const oyentes = new Set<() => void>();
let activarVersionNueva: (() => Promise<void>) | undefined;
let registrado = false;

function cambiar(parcial: Partial<EstadoActualizacion>): void {
  estado = { ...estado, ...parcial };
  for (const oyente of oyentes) oyente();
}

export function leerEstadoActualizacion(): EstadoActualizacion {
  return estado;
}

export function suscribirActualizacion(oyente: () => void): () => void {
  oyentes.add(oyente);
  return () => {
    oyentes.delete(oyente);
  };
}

/**
 * Activa la versión nueva: manda SKIP_WAITING al service worker en espera y, cuando toma el
 * control, la página se recarga sola (workbox-window, evento `controlling`).
 */
export async function actualizar(): Promise<void> {
  await activarVersionNueva?.();
}

function buscarVersionNueva(registro: ServiceWorkerRegistration): void {
  // Sin conexión o con una instalación en curso no hay nada que buscar.
  if (!navigator.onLine || registro.installing) return;
  registro.update().catch(() => {
    // Falla de red al buscar: se reintenta en el próximo intervalo o al volver a la app.
  });
}

function programarBusquedas(registro: ServiceWorkerRegistration): void {
  window.setInterval(() => {
    buscarVersionNueva(registro);
  }, INTERVALO_BUSQUEDA_MS);
  document.addEventListener('visibilitychange', () => {
    if (document.visibilityState === 'visible') buscarVersionNueva(registro);
  });
}

/** Registra el service worker una sola vez. En desarrollo no hace nada (no hay sw.js). */
export function registrarServiceWorker(): void {
  if (registrado || !import.meta.env.PROD || !('serviceWorker' in navigator)) return;
  registrado = true;
  activarVersionNueva = registerSW({
    immediate: true,
    onNeedRefresh() {
      cambiar({ hayVersionNueva: true });
    },
    onOfflineReady() {
      cambiar({ listaSinConexion: true });
    },
    onRegisteredSW(_url, registro) {
      if (registro) programarBusquedas(registro);
    },
    onRegisterError() {
      // Sin service worker la app funciona igual, solo que sin modo sin conexión. Se expone solo
      // el hecho (sin el detalle del error ni consola) para que la UI pueda mostrarlo.
      cambiar({ errorRegistro: true });
    },
  });
}
