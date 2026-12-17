// @vitest-environment jsdom
// SesionProvider SIN la prop `cliente`: carga `src/lib/supabase.ts` con import dinámico (§8.1).
// El módulo se reemplaza con vi.doMock; cada test elige qué devuelve la carga (cliente, null, falla
// o pendiente) y vuelve a importar el provider para que la fábrica corra de nuevo.
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { act, cleanup, render, screen, waitFor } from '@testing-library/react';
import type { SupabaseClient } from '@supabase/supabase-js';
import { crearClienteFalso, diferida, type Diferida } from '../../test/clienteSupabaseFalso';

interface Control {
  modo: 'cliente' | 'null' | 'falla' | 'pendiente';
  cliente: SupabaseClient | null;
  cargas: number;
  bloqueo: Diferida<undefined> | undefined;
}

const control: Control = { modo: 'cliente', cliente: null, cargas: 0, bloqueo: undefined };

const MSG_SIN_CONEXION = 'El ingreso no está disponible en este momento. Probá de nuevo más tarde.';

/** Importa provider y contexto juntos (mismo módulo de contexto) después de resetModules. */
async function cargarProvider() {
  // vi.doMock (la variante no elevada de vi.mock) registra la fábrica de nuevo en cada test:
  // con vi.mock, la primera carga del módulo simulado queda en caché aunque se use resetModules.
  vi.doMock('../../lib/supabase', async () => {
    control.cargas += 1;
    if (control.modo === 'falla') {
      throw new TypeError('Failed to fetch dynamically imported module');
    }
    if (control.modo === 'pendiente') await control.bloqueo?.promesa;
    return { supabase: control.modo === 'null' ? null : control.cliente };
  });
  const [{ SesionProvider }, { useSesion }] = await Promise.all([
    import('./SesionProvider'),
    import('./contexto'),
  ]);
  const capturado: { ingresar?: (e: string, c: string) => Promise<unknown> } = {};
  function Espia() {
    const valor = useSesion();
    capturado.ingresar = valor.ingresar;
    return <output data-testid="estado">{valor.sesion.estado}</output>;
  }
  function montar(props: { cliente?: SupabaseClient | null } = {}) {
    return render(
      <SesionProvider {...props}>
        <Espia />
      </SesionProvider>,
    );
  }
  return { montar, capturado };
}

function estado(): string {
  return screen.getByTestId('estado').textContent;
}

beforeEach(() => {
  vi.resetModules();
  vi.doUnmock('../../lib/supabase');
  control.modo = 'cliente';
  control.cliente = null;
  control.cargas = 0;
  control.bloqueo = undefined;
  vi.spyOn(console, 'warn').mockImplementation(() => undefined);
});

afterEach(() => {
  cleanup();
});

describe('SesionProvider sin la prop cliente (carga dinámica de lib/supabase)', () => {
  it('arranca en "cargando" mientras el módulo no llegó', async () => {
    control.modo = 'pendiente';
    control.bloqueo = diferida<undefined>();
    const { montar } = await cargarProvider();
    montar();
    expect(estado()).toBe('cargando');
    await waitFor(() => {
      expect(control.cargas).toBe(1);
    });
    expect(estado()).toBe('cargando');
    await act(async () => {
      control.bloqueo?.resolver(undefined);
      await control.bloqueo?.promesa;
    });
  });

  it('si el módulo devuelve supabase null (sin variables) termina en "sin-sesion"', async () => {
    control.modo = 'null';
    const { montar, capturado } = await cargarProvider();
    montar();
    expect(estado()).toBe('cargando');
    await waitFor(() => {
      expect(estado()).toBe('sin-sesion');
    });
    await expect(capturado.ingresar?.('a@b.com', 'x')).resolves.toEqual({
      ok: false,
      mensaje: MSG_SIN_CONEXION,
    });
  });

  it('si el import falla (sin conexión) termina en "sin-sesion" y el ingreso da el error controlado', async () => {
    control.modo = 'falla';
    const { montar, capturado } = await cargarProvider();
    montar();
    await waitFor(() => {
      expect(estado()).toBe('sin-sesion');
    });
    expect(control.cargas).toBe(1);
    await expect(capturado.ingresar?.('a@b.com', 'x')).resolves.toEqual({
      ok: false,
      mensaje: MSG_SIN_CONEXION,
    });
  });

  it('con cliente: se suscribe una vez y resuelve el rol', async () => {
    const falso = crearClienteFalso();
    falso.responder('super_admin', { data: { user_id: 'u1' }, error: null });
    control.cliente = falso.cliente;
    const { montar } = await cargarProvider();
    montar();
    await waitFor(() => {
      expect(falso.auth.onAuthStateChange).toHaveBeenCalledTimes(1);
    });
    expect(estado()).toBe('cargando');
    act(() => {
      falso.emitir('INITIAL_SESSION', 'u1');
    });
    await waitFor(() => {
      expect(estado()).toBe('con-rol');
    });
  });

  it('si se desmonta antes de que llegue el módulo, no se suscribe', async () => {
    const falso = crearClienteFalso();
    control.cliente = falso.cliente;
    control.modo = 'pendiente';
    control.bloqueo = diferida<undefined>();
    const { montar } = await cargarProvider();
    const { unmount } = montar();
    await waitFor(() => {
      expect(control.cargas).toBe(1);
    });
    unmount();
    await act(async () => {
      control.bloqueo?.resolver(undefined);
      await control.bloqueo?.promesa;
      await new Promise((r) => setTimeout(r, 0));
    });
    expect(falso.auth.onAuthStateChange).not.toHaveBeenCalled();
  });

  it.each([
    ['un cliente', true],
    ['null', false],
  ])('con la prop cliente (%s) no carga lib/supabase', async (_caso, conCliente) => {
    const falso = crearClienteFalso();
    const { montar } = await cargarProvider();
    montar({ cliente: conCliente ? falso.cliente : null });
    expect(estado()).toBe(conCliente ? 'cargando' : 'sin-sesion');
    await act(async () => {
      await new Promise((r) => setTimeout(r, 0));
    });
    expect(control.cargas).toBe(0);
  });
});
