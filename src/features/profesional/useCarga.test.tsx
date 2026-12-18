// @vitest-environment jsdom
import { afterEach, describe, expect, it, vi } from 'vitest';
import { act, cleanup, renderHook, waitFor } from '@testing-library/react';
import { diferida } from '../../test/clienteSupabaseFalso';
import { ErrorDatosPanel } from '../../services/panel';
import { useCarga } from './useCarga';

afterEach(cleanup);

const GENERICO = 'No pudimos cargar tus datos. Revisá la conexión y volvé a intentar.';

describe('useCarga', () => {
  it('cargando → ok con los datos', async () => {
    const d = diferida<string>();
    const { result } = renderHook(() => useCarga('a', () => d.promesa));
    expect(result.current.estado).toBe('cargando');
    await act(async () => {
      d.resolver('datos');
      await d.promesa;
    });
    expect(result.current).toMatchObject({ estado: 'ok', datos: 'datos' });
  });

  it('clave null: no llama a cargar y queda en cargando', async () => {
    const cargar = vi.fn(() => Promise.resolve(1));
    const { result } = renderHook(() => useCarga(null, cargar));
    await act(async () => {
      await Promise.resolve();
    });
    expect(cargar).not.toHaveBeenCalled();
    expect(result.current.estado).toBe('cargando');
  });

  it('descarta la respuesta vieja cuando cambia la clave (llega después de la nueva)', async () => {
    const vieja = diferida<string>();
    const nueva = diferida<string>();
    const promesas: Record<string, Promise<string>> = { a: vieja.promesa, b: nueva.promesa };
    const { result, rerender } = renderHook(
      ({ clave }) => useCarga(clave, () => promesas[clave] ?? Promise.reject(new Error('?'))),
      {
        initialProps: { clave: 'a' },
      },
    );
    rerender({ clave: 'b' });
    expect(result.current.estado).toBe('cargando');
    await act(async () => {
      nueva.resolver('de b');
      await nueva.promesa;
    });
    expect(result.current).toMatchObject({ estado: 'ok', datos: 'de b' });
    await act(async () => {
      vieja.resolver('de a');
      await vieja.promesa;
    });
    expect(result.current).toMatchObject({ estado: 'ok', datos: 'de b' });
  });

  it('descarta la respuesta vieja aunque llegue antes que la nueva', async () => {
    const vieja = diferida<string>();
    const nueva = diferida<string>();
    const promesas: Record<string, Promise<string>> = { a: vieja.promesa, b: nueva.promesa };
    const { result, rerender } = renderHook(
      ({ clave }) => useCarga(clave, () => promesas[clave] ?? Promise.reject(new Error('?'))),
      {
        initialProps: { clave: 'a' },
      },
    );
    rerender({ clave: 'b' });
    await act(async () => {
      vieja.resolver('de a');
      await vieja.promesa;
    });
    expect(result.current.estado).toBe('cargando');
    await act(async () => {
      nueva.resolver('de b');
      await nueva.promesa;
    });
    expect(result.current).toMatchObject({ estado: 'ok', datos: 'de b' });
  });

  it('un error viejo tampoco pisa los datos de la clave nueva', async () => {
    let rechazarVieja: (e: unknown) => void = () => undefined;
    const promesaVieja = new Promise<string>((_, r) => {
      rechazarVieja = r;
    });
    const { result, rerender } = renderHook(
      ({ clave }) =>
        useCarga(clave, () => (clave === 'a' ? promesaVieja : Promise.resolve('de b'))),
      { initialProps: { clave: 'a' } },
    );
    rerender({ clave: 'b' });
    await waitFor(() => {
      expect(result.current).toMatchObject({ estado: 'ok', datos: 'de b' });
    });
    await act(async () => {
      rechazarVieja(new ErrorDatosPanel());
      await promesaVieja.catch(() => undefined);
    });
    expect(result.current).toMatchObject({ estado: 'ok', datos: 'de b' });
  });

  it('usa la función de carga más reciente (no la de la primera render)', async () => {
    const { result, rerender } = renderHook(
      ({ valor, clave }) => useCarga(clave, () => Promise.resolve(valor)),
      {
        initialProps: { valor: 1, clave: 'a' },
      },
    );
    await waitFor(() => {
      expect(result.current).toMatchObject({ estado: 'ok', datos: 1 });
    });
    rerender({ valor: 2, clave: 'b' });
    await waitFor(() => {
      expect(result.current).toMatchObject({ estado: 'ok', datos: 2 });
    });
  });

  it('ErrorDatosPanel → su mensaje fijo', async () => {
    const { result } = renderHook(() => useCarga('a', () => Promise.reject(new ErrorDatosPanel())));
    await waitFor(() => {
      expect(result.current.estado).toBe('error');
    });
    expect(result.current).toMatchObject({ estado: 'error', mensaje: GENERICO });
  });

  it.each([
    ['Error con detalle técnico', new Error('JWT expired at 2026-12-17 user=abc@x.com')],
    ['TypeError de red', new TypeError('Failed to fetch https://hszobstcatbyzijbdnpv.supabase.co')],
    [
      'Error que solo copia el name de ErrorDatosPanel',
      Object.assign(new Error('permission denied for table pacientes'), {
        name: 'ErrorDatosPanel',
      }),
    ],
    ['un string', 'permission denied for table pacientes'],
    ['un objeto de PostgREST', { message: 'relation does not exist', code: '42P01' }],
    ['undefined', undefined],
  ])('cualquier otro error (%s) → mensaje genérico, sin el detalle', async (_caso, error) => {
    const { result } = renderHook(() => useCarga('a', () => Promise.reject(error as Error)));
    await waitFor(() => {
      expect(result.current.estado).toBe('error');
    });
    expect(result.current).toMatchObject({ estado: 'error', mensaje: GENERICO });
  });

  it('reintentar vuelve a cargando, vuelve a llamar y muestra el resultado nuevo', async () => {
    const respuestas = [Promise.reject(new ErrorDatosPanel()), Promise.resolve('segunda')];
    respuestas[0]?.catch(() => undefined);
    const cargar = vi.fn(() => respuestas.shift() ?? Promise.resolve('de más'));
    const { result } = renderHook(() => useCarga('a', cargar));
    await waitFor(() => {
      expect(result.current.estado).toBe('error');
    });
    act(() => {
      result.current.reintentar();
    });
    expect(result.current.estado).toBe('cargando');
    await waitFor(() => {
      expect(result.current).toMatchObject({ estado: 'ok', datos: 'segunda' });
    });
    expect(cargar).toHaveBeenCalledTimes(2);
  });

  it('reintentar es estable entre renders', async () => {
    const { result, rerender } = renderHook(() => useCarga('a', () => Promise.resolve(1)));
    const primero = result.current.reintentar;
    rerender();
    await waitFor(() => {
      expect(result.current.estado).toBe('ok');
    });
    expect(result.current.reintentar).toBe(primero);
  });

  it('desmontado antes de que llegue la respuesta: no actualiza ni avisa en consola', async () => {
    const error = vi.spyOn(console, 'error');
    const d = diferida<string>();
    const { unmount } = renderHook(() => useCarga('a', () => d.promesa));
    unmount();
    await act(async () => {
      d.resolver('tarde');
      await d.promesa;
    });
    expect(error).not.toHaveBeenCalled();
  });
});
