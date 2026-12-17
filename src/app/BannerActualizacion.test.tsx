// @vitest-environment jsdom
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { act, cleanup, render, screen } from '@testing-library/react';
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
    actualizar: vi.fn(() => Promise.resolve()),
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

import { BannerActualizacion } from './BannerActualizacion';

beforeEach(() => {
  store.reiniciar();
  store.actualizar.mockClear();
});

afterEach(() => {
  cleanup();
});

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

  it('se desuscribe al desmontar', () => {
    const { unmount } = render(<BannerActualizacion />);
    expect(store.cantidadOyentes()).toBe(1);
    unmount();
    expect(store.cantidadOyentes()).toBe(0);
  });
});
