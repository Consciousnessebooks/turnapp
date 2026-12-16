// @vitest-environment jsdom
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import type { RegisterSWOptions } from 'vite-plugin-pwa/types';

// Sin red ni service worker real: `virtual:pwa-register` se reemplaza por un doble que guarda las
// opciones, y el test dispara los callbacks a mano.
const registro = vi.hoisted(() => ({
  opciones: undefined as RegisterSWOptions | undefined,
  llamadas: 0,
  actualizar: vi.fn(() => Promise.resolve()),
}));

vi.mock('virtual:pwa-register', () => ({
  registerSW: (opciones: RegisterSWOptions) => {
    registro.opciones = opciones;
    registro.llamadas += 1;
    return registro.actualizar;
  },
}));

async function cargar() {
  vi.resetModules();
  return import('./registrar');
}

beforeEach(() => {
  registro.opciones = undefined;
  registro.llamadas = 0;
  registro.actualizar.mockClear();
  vi.stubEnv('PROD', true);
  Object.defineProperty(navigator, 'serviceWorker', { value: {}, configurable: true });
});

afterEach(() => {
  vi.unstubAllEnvs();
  Reflect.deleteProperty(navigator, 'serviceWorker');
});

describe('registrarServiceWorker', () => {
  it('arranca sin error ni versión nueva', async () => {
    const { leerEstadoActualizacion } = await cargar();
    expect(leerEstadoActualizacion()).toEqual({
      hayVersionNueva: false,
      listaSinConexion: false,
      errorRegistro: false,
    });
  });

  it('registra una sola vez, inmediato', async () => {
    const { registrarServiceWorker } = await cargar();
    registrarServiceWorker();
    registrarServiceWorker();
    expect(registro.llamadas).toBe(1);
    expect(registro.opciones?.immediate).toBe(true);
  });

  it('en desarrollo no registra', async () => {
    vi.stubEnv('PROD', false);
    const { registrarServiceWorker } = await cargar();
    registrarServiceWorker();
    expect(registro.llamadas).toBe(0);
  });

  it('sin soporte de service worker no registra', async () => {
    Reflect.deleteProperty(navigator, 'serviceWorker');
    const { registrarServiceWorker } = await cargar();
    registrarServiceWorker();
    expect(registro.llamadas).toBe(0);
  });

  it('onRegisterError pone errorRegistro y avisa a los suscriptores', async () => {
    const { registrarServiceWorker, leerEstadoActualizacion, suscribirActualizacion } =
      await cargar();
    const oyente = vi.fn();
    const desuscribir = suscribirActualizacion(oyente);
    registrarServiceWorker();
    const consola = vi.spyOn(console, 'error');

    registro.opciones?.onRegisterError?.(new Error('detalle interno'));

    expect(leerEstadoActualizacion().errorRegistro).toBe(true);
    expect(leerEstadoActualizacion().hayVersionNueva).toBe(false);
    expect(oyente).toHaveBeenCalledTimes(1);
    // El detalle del error no va a la consola.
    expect(consola).not.toHaveBeenCalled();

    desuscribir();
    registro.opciones?.onNeedRefresh?.();
    expect(oyente).toHaveBeenCalledTimes(1);
  });

  it('el estado es inmutable entre cambios (apto para useSyncExternalStore)', async () => {
    const { registrarServiceWorker, leerEstadoActualizacion } = await cargar();
    registrarServiceWorker();
    const antes = leerEstadoActualizacion();
    expect(leerEstadoActualizacion()).toBe(antes);
    registro.opciones?.onOfflineReady?.();
    const despues = leerEstadoActualizacion();
    expect(despues).not.toBe(antes);
    expect(antes.listaSinConexion).toBe(false);
    expect(despues.listaSinConexion).toBe(true);
  });

  it('onNeedRefresh marca la versión nueva y actualizar() la activa', async () => {
    const { registrarServiceWorker, leerEstadoActualizacion, actualizar } = await cargar();
    registrarServiceWorker();
    registro.opciones?.onNeedRefresh?.();
    expect(leerEstadoActualizacion().hayVersionNueva).toBe(true);
    await actualizar();
    expect(registro.actualizar).toHaveBeenCalledTimes(1);
  });
});
