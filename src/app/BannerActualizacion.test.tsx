// @vitest-environment jsdom
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { act, cleanup, fireEvent, render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import type { EstadoActualizacion } from '../sw/registrar';

// Store del service worker reemplazado por uno en memoria: el test decide cuándo hay versión
// nueva y espía `actualizar`.
const store = vi.hoisted(() => {
  let estado: EstadoActualizacion = {
    hayVersionNueva: false,
    listaSinConexion: false,
    errorRegistro: false,
  };
  const oyentes = new Set<() => void>();
  return {
    actualizar: vi.fn<() => Promise<void>>(() => Promise.resolve()),
    leer: () => estado,
    suscribir: (oyente: () => void) => {
      oyentes.add(oyente);
      return () => {
        oyentes.delete(oyente);
      };
    },
    cambiar(parcial: Partial<EstadoActualizacion>) {
      estado = { ...estado, ...parcial };
      for (const oyente of oyentes) oyente();
    },
    reiniciar() {
      estado = { hayVersionNueva: false, listaSinConexion: false, errorRegistro: false };
      oyentes.clear();
    },
    cantidadOyentes: () => oyentes.size,
  };
});

vi.mock('../sw/registrar', () => ({
  actualizar: store.actualizar,
  leerEstadoActualizacion: store.leer,
  suscribirActualizacion: store.suscribir,
}));

import { BannerActualizacion, ESPERA_RECARGA_MS } from './BannerActualizacion';

beforeEach(() => {
  store.reiniciar();
  store.actualizar.mockClear();
});

const ubicacionReal = window.location;

afterEach(() => {
  cleanup();
  vi.useRealTimers();
  Object.defineProperty(window, 'location', {
    value: ubicacionReal,
    configurable: true,
    writable: true,
  });
});

function simularRecarga() {
  const recargar = vi.fn();
  Object.defineProperty(window, 'location', {
    // Solo lo que usan estos componentes (sin red ni navegación real).
    value: {
      href: ubicacionReal.href,
      origin: ubicacionReal.origin,
      pathname: ubicacionReal.pathname,
      reload: recargar,
    },
    configurable: true,
    writable: true,
  });
  return recargar;
}

/** Deja resolver la promesa de `actualizar()` y su `.then/.catch`. */
async function vaciarPromesas() {
  await act(async () => {
    for (let i = 0; i < 5; i++) await Promise.resolve();
  });
}

describe('BannerActualizacion', () => {
  it('sin versión nueva: región role="status" montada y vacía, sin botón', () => {
    render(<BannerActualizacion />);
    expect(screen.getByRole('status').textContent).toBe('');
    expect(screen.queryByRole('button')).toBeNull();
  });

  it('"Sin conexión lista" o error de registro no muestran el banner', () => {
    render(<BannerActualizacion />);
    act(() => {
      store.cambiar({ listaSinConexion: true, errorRegistro: true });
    });
    expect(screen.getByRole('status').textContent).toBe('');
  });

  it('con hayVersionNueva aparece "Hay una versión nueva" con "Actualizar"', () => {
    render(<BannerActualizacion />);
    act(() => {
      store.cambiar({ hayVersionNueva: true });
    });
    expect(screen.getByRole('status').textContent).toContain('Hay una versión nueva');
    const boton = screen.getByRole<HTMLButtonElement>('button', { name: 'Actualizar' });
    expect(boton.type).toBe('button');
    expect(boton.disabled).toBe(false);
  });

  it('"Actualizar" llama a actualizar una vez y pasa a "Actualizando..." deshabilitado', async () => {
    const usuario = userEvent.setup();
    store.cambiar({ hayVersionNueva: true });
    render(<BannerActualizacion />);
    await usuario.click(screen.getByRole('button', { name: 'Actualizar' }));
    expect(store.actualizar).toHaveBeenCalledTimes(1);
    const boton = screen.getByRole<HTMLButtonElement>('button', { name: 'Actualizando...' });
    expect(boton.disabled).toBe(true);
    await usuario.click(boton);
    expect(store.actualizar).toHaveBeenCalledTimes(1);
  });

  it('si actualizar rechaza, el botón vuelve a "Actualizar" habilitado y no recarga', async () => {
    vi.useFakeTimers();
    const recargar = simularRecarga();
    store.actualizar.mockRejectedValueOnce(new Error('sin service worker en espera'));
    store.cambiar({ hayVersionNueva: true });
    render(<BannerActualizacion />);
    fireEvent.click(screen.getByRole('button', { name: 'Actualizar' }));
    expect(
      screen.getByRole<HTMLButtonElement>('button', { name: 'Actualizando...' }).disabled,
    ).toBe(true);
    await vaciarPromesas();
    const boton = screen.getByRole<HTMLButtonElement>('button', { name: 'Actualizar' });
    expect(boton.disabled).toBe(false);
    act(() => {
      vi.advanceTimersByTime(ESPERA_RECARGA_MS * 2);
    });
    expect(recargar).not.toHaveBeenCalled();
    // Se puede volver a intentar.
    fireEvent.click(boton);
    expect(store.actualizar).toHaveBeenCalledTimes(2);
  });

  it('si actualizar resuelve, recarga a los ESPERA_RECARGA_MS (respaldo de controlling)', async () => {
    vi.useFakeTimers();
    const recargar = simularRecarga();
    store.cambiar({ hayVersionNueva: true });
    render(<BannerActualizacion />);
    fireEvent.click(screen.getByRole('button', { name: 'Actualizar' }));
    await vaciarPromesas();
    expect(ESPERA_RECARGA_MS).toBe(5000);
    act(() => {
      vi.advanceTimersByTime(ESPERA_RECARGA_MS - 1);
    });
    expect(recargar).not.toHaveBeenCalled();
    expect(
      screen.getByRole<HTMLButtonElement>('button', { name: 'Actualizando...' }).disabled,
    ).toBe(true);
    act(() => {
      vi.advanceTimersByTime(1);
    });
    expect(recargar).toHaveBeenCalledTimes(1);
    act(() => {
      vi.advanceTimersByTime(ESPERA_RECARGA_MS * 3);
    });
    expect(recargar).toHaveBeenCalledTimes(1);
  });

  it('se desuscribe al desmontar', () => {
    const { unmount } = render(<BannerActualizacion />);
    expect(store.cantidadOyentes()).toBe(1);
    unmount();
    expect(store.cantidadOyentes()).toBe(0);
  });
});
