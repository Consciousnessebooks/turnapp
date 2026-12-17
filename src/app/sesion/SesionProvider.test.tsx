// @vitest-environment jsdom
import { afterEach, beforeEach, describe, expect, it, vi, type MockInstance } from 'vitest';
import { useEffect, type ReactNode } from 'react';
import { RouterProvider, createMemoryRouter } from 'react-router';
import { RequiereRol } from '../RequiereRol';
import { act, cleanup, render, screen, waitFor } from '@testing-library/react';
import { MSG_SIN_CONEXION } from '../../lib/supabase';
import {
  crearClienteFalso,
  diferida,
  type ClienteFalso,
  type RespuestaConsulta,
} from '../../test/clienteSupabaseFalso';
import { MSG_CREDENCIALES, MSG_SIN_ACCESO, SesionProvider } from './SesionProvider';
import { useSesion, type Sesion } from './contexto';

const USER_A = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const USER_B = 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb';

// El último valor del contexto, para llamar a `ingresar` y `salir` desde el test.
// `historial` guarda cada estado que llegó a la pantalla (para probar que nunca hubo un con-rol).
const capturado: { actual: Sesion | undefined; historial: string[] } = {
  actual: undefined,
  historial: [],
};
let avisos: MockInstance<typeof console.warn>;

function Espia() {
  const valor = useSesion();
  useEffect(() => {
    capturado.actual = valor;
    capturado.historial.push(valor.sesion.estado);
  });
  return (
    <>
      <output data-testid="estado">{JSON.stringify(valor.sesion)}</output>
      <output data-testid="aviso">{valor.aviso ?? ''}</output>
    </>
  );
}

function montar(falso: ClienteFalso | null) {
  return render(
    <SesionProvider cliente={falso ? falso.cliente : null}>
      <Espia />
    </SesionProvider>,
  );
}

function estado(): unknown {
  return JSON.parse(screen.getByTestId('estado').textContent);
}

function sesion(): Sesion {
  if (!capturado.actual) throw new Error('El provider no se montó');
  return capturado.actual;
}

beforeEach(() => {
  capturado.actual = undefined;
  capturado.historial = [];
  // El provider avisa en consola con el código del error; se espía para que no ensucie la salida
  // y para comprobar que no filtra datos.
  avisos = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
});

afterEach(() => {
  cleanup();
});

describe('SesionProvider: estados', () => {
  it('sin cliente (sin variables): sin-sesion de entrada y sin suscripción', () => {
    montar(null);
    expect(estado()).toEqual({ estado: 'sin-sesion' });
  });

  it('con cliente: cargando hasta el primer evento, y se suscribe una vez', () => {
    const falso = crearClienteFalso();
    montar(falso);
    expect(estado()).toEqual({ estado: 'cargando' });
    expect(falso.auth.onAuthStateChange).toHaveBeenCalledTimes(1);
  });

  it('INITIAL_SESSION sin sesión → sin-sesion, sin consultar roles', () => {
    const falso = crearClienteFalso();
    montar(falso);
    act(() => {
      falso.emitir('INITIAL_SESSION', null);
    });
    expect(estado()).toEqual({ estado: 'sin-sesion' });
    expect(falso.consultas).toEqual([]);
  });

  it('sesión de un admin → cargando y después con-rol admin', async () => {
    const falso = crearClienteFalso();
    falso.responder('super_admin', { data: { user_id: USER_A }, error: null });
    montar(falso);
    act(() => {
      falso.emitir('INITIAL_SESSION', USER_A);
    });
    expect(estado()).toEqual({ estado: 'cargando' });
    await waitFor(() => {
      expect(estado()).toEqual({ estado: 'con-rol', rol: { tipo: 'admin' } });
    });
  });

  it('sesión de un profesional → con-rol profesional con su id', async () => {
    const falso = crearClienteFalso();
    falso.responder('profesionales', { data: { id: 'prof-a' }, error: null });
    montar(falso);
    act(() => {
      falso.emitir('SIGNED_IN', USER_A);
    });
    await waitFor(() => {
      expect(estado()).toEqual({
        estado: 'con-rol',
        rol: { tipo: 'profesional', profesionalId: 'prof-a' },
      });
    });
    expect(falso.consultas.every((c) => c.filtros[0]?.[1] === USER_A)).toBe(true);
  });

  it('sin-acceso: deja el aviso y cierra la sesión', async () => {
    const falso = crearClienteFalso();
    montar(falso);
    act(() => {
      falso.emitir('SIGNED_IN', USER_A);
    });
    await waitFor(() => {
      expect(falso.auth.signOut).toHaveBeenCalledTimes(1);
    });
    expect(screen.getByTestId('aviso').textContent).toBe(MSG_SIN_ACCESO);
    expect(estado()).toEqual({ estado: 'sin-sesion' });
  });

  it('sin-acceso termina en sin-sesion aunque el cliente no emita SIGNED_OUT', async () => {
    const falso = crearClienteFalso();
    // Cierre "silencioso": responde bien pero no dispara el evento.
    falso.auth.signOut.mockResolvedValue({ error: null });
    montar(falso);
    act(() => {
      falso.emitir('SIGNED_IN', USER_A);
    });
    await waitFor(() => {
      expect(estado()).toEqual({ estado: 'sin-sesion' });
    });
    expect(falso.auth.signOut).toHaveBeenCalledTimes(1);
    expect(screen.getByTestId('aviso').textContent).toBe(MSG_SIN_ACCESO);
    expect(capturado.historial).not.toContain('con-rol');
  });

  it('sin-acceso con falla total del cierre (servidor y local) igual sale de cargando', async () => {
    const falso = crearClienteFalso();
    falso.auth.signOut.mockRejectedValue(new TypeError('Failed to fetch'));
    montar(falso);
    act(() => {
      falso.emitir('SIGNED_IN', USER_A);
    });
    await waitFor(() => {
      expect(estado()).toEqual({ estado: 'sin-sesion' });
    });
    expect(screen.getByTestId('aviso').textContent).toBe(MSG_SIN_ACCESO);
  });

  it('error al leer el rol → error, sin cerrar la sesión y sin datos en consola', async () => {
    const falso = crearClienteFalso();
    falso.responder('super_admin', {
      data: null,
      error: { code: 'PGRST301', message: `JWT expired for ${USER_A}` },
    });
    montar(falso);
    act(() => {
      falso.emitir('SIGNED_IN', USER_A);
    });
    await waitFor(() => {
      expect(estado()).toEqual({ estado: 'error' });
    });
    expect(falso.auth.signOut).not.toHaveBeenCalled();
    expect(screen.getByTestId('aviso').textContent).toBe('');
    expect(avisos).toHaveBeenCalledWith('No se pudo verificar el rol:', 'PGRST301');
    expect(JSON.stringify(avisos.mock.calls)).not.toContain(USER_A);
  });

  it('error de red (lanza) → error, sin cerrar la sesión', async () => {
    const falso = crearClienteFalso();
    const sinRed = Promise.reject(new TypeError('Failed to fetch'));
    // Marcada como manejada: la consume el provider recién en el próximo tick.
    sinRed.catch(() => undefined);
    falso.responder('super_admin', sinRed);
    montar(falso);
    act(() => {
      falso.emitir('SIGNED_IN', USER_A);
    });
    await waitFor(() => {
      expect(estado()).toEqual({ estado: 'error' });
    });
    expect(falso.auth.signOut).not.toHaveBeenCalled();
  });

  it('al desmontar se desuscribe', () => {
    const falso = crearClienteFalso();
    const { unmount } = montar(falso);
    expect(falso.cantidadOyentes()).toBe(1);
    unmount();
    expect(falso.desuscribir).toHaveBeenCalledTimes(1);
    expect(falso.cantidadOyentes()).toBe(0);
  });

  it('useSesion fuera del provider lanza un error claro', () => {
    vi.spyOn(console, 'error').mockImplementation(() => undefined);
    // jsdom reporta el error de render también como evento `error` de window: se silencia acá.
    const silenciar = (evento: ErrorEvent) => {
      evento.preventDefault();
    };
    window.addEventListener('error', silenciar);
    try {
      expect(() => render(<Espia />)).toThrow('useSesion se usa dentro de <SesionProvider>.');
    } finally {
      window.removeEventListener('error', silenciar);
    }
  });
});

/** Monta con un admin ya resuelto para USER_A. */
async function conAdminResuelto() {
  const falso = crearClienteFalso();
  falso.responder('super_admin', { data: { user_id: USER_A }, error: null });
  montar(falso);
  act(() => {
    falso.emitir('INITIAL_SESSION', USER_A);
  });
  await waitFor(() => {
    expect(estado()).toEqual({ estado: 'con-rol', rol: { tipo: 'admin' } });
  });
  return falso;
}

/** Deja correr el setTimeout(0) del provider y las promesas pendientes. */
async function dejarCorrer() {
  await act(async () => {
    await new Promise((r) => setTimeout(r, 0));
    await new Promise((r) => setTimeout(r, 0));
  });
}

describe('SesionProvider: eventos del mismo usuario con el rol resuelto', () => {
  it.each(['TOKEN_REFRESHED', 'SIGNED_IN', 'USER_UPDATED', 'INITIAL_SESSION'] as const)(
    '%s del mismo usuario no pasa por "cargando" ni vuelve a consultar el rol',
    async (evento) => {
      const falso = await conAdminResuelto();
      const consultas = falso.consultas.length;
      const desde = capturado.historial.length;
      act(() => {
        falso.emitir(evento, USER_A);
      });
      await dejarCorrer();
      expect(capturado.historial.slice(desde)).not.toContain('cargando');
      expect(falso.consultas).toHaveLength(consultas);
      expect(estado()).toEqual({ estado: 'con-rol', rol: { tipo: 'admin' } });
    },
  );

  it('varios eventos seguidos del mismo usuario tampoco', async () => {
    const falso = await conAdminResuelto();
    const consultas = falso.consultas.length;
    const desde = capturado.historial.length;
    act(() => {
      falso.emitir('TOKEN_REFRESHED', USER_A);
      falso.emitir('SIGNED_IN', USER_A);
      falso.emitir('USER_UPDATED', USER_A);
      falso.emitir('TOKEN_REFRESHED', USER_A);
    });
    await dejarCorrer();
    expect(capturado.historial.slice(desde)).not.toContain('cargando');
    expect(falso.consultas).toHaveLength(consultas);
  });

  it('un usuario distinto sí vuelve a resolver el rol', async () => {
    const falso = await conAdminResuelto();
    falso.responder('profesionales', { data: { id: 'prof-b' }, error: null });
    const consultas = falso.consultas.length;
    const desde = capturado.historial.length;
    act(() => {
      falso.emitir('SIGNED_IN', USER_B);
    });
    expect(estado()).toEqual({ estado: 'cargando' });
    await waitFor(() => {
      expect(estado()).toEqual({
        estado: 'con-rol',
        rol: { tipo: 'profesional', profesionalId: 'prof-b' },
      });
    });
    expect(capturado.historial.slice(desde)).toContain('cargando');
    expect(falso.consultas.length).toBe(consultas + 2);
    expect(falso.consultas.slice(consultas).every((c) => c.filtros[0]?.[1] === USER_B)).toBe(true);
  });

  it('después de SIGNED_OUT, el mismo usuario vuelve a resolver el rol', async () => {
    const falso = await conAdminResuelto();
    falso.responder('super_admin', { data: { user_id: USER_A }, error: null });
    const consultas = falso.consultas.length;
    act(() => {
      falso.emitir('SIGNED_OUT', null);
    });
    expect(estado()).toEqual({ estado: 'sin-sesion' });
    act(() => {
      falso.emitir('SIGNED_IN', USER_A);
    });
    expect(estado()).toEqual({ estado: 'cargando' });
    await waitFor(() => {
      expect(estado()).toEqual({ estado: 'con-rol', rol: { tipo: 'admin' } });
    });
    expect(falso.consultas.length).toBe(consultas + 1);
  });

  it('después de salir, el mismo usuario vuelve a resolver el rol', async () => {
    const falso = await conAdminResuelto();
    // El cliente no emite SIGNED_OUT: el reinicio lo tiene que hacer `salir`.
    falso.auth.signOut.mockResolvedValue({ error: null });
    falso.responder('super_admin', { data: { user_id: USER_A }, error: null });
    const consultas = falso.consultas.length;
    await act(() => sesion().salir());
    expect(estado()).toEqual({ estado: 'sin-sesion' });
    act(() => {
      falso.emitir('SIGNED_IN', USER_A);
    });
    await waitFor(() => {
      expect(estado()).toEqual({ estado: 'con-rol', rol: { tipo: 'admin' } });
    });
    expect(falso.consultas.length).toBe(consultas + 1);
  });

  it('después de un error de rol, el siguiente evento del mismo usuario reintenta', async () => {
    const falso = crearClienteFalso();
    falso.responder('super_admin', { data: null, error: { status: 503 } });
    falso.responder('super_admin', { data: { user_id: USER_A }, error: null });
    montar(falso);
    act(() => {
      falso.emitir('INITIAL_SESSION', USER_A);
    });
    await waitFor(() => {
      expect(estado()).toEqual({ estado: 'error' });
    });
    act(() => {
      falso.emitir('TOKEN_REFRESHED', USER_A);
    });
    await waitFor(() => {
      expect(estado()).toEqual({ estado: 'con-rol', rol: { tipo: 'admin' } });
    });
    expect(falso.consultas.map((c) => c.tabla)).toEqual(['super_admin', 'super_admin']);
  });

  it('después de sin-acceso, un nuevo ingreso del mismo usuario reintenta', async () => {
    const falso = crearClienteFalso();
    montar(falso);
    act(() => {
      falso.emitir('SIGNED_IN', USER_A);
    });
    await waitFor(() => {
      expect(falso.auth.signOut).toHaveBeenCalledTimes(1);
    });
    falso.responder('super_admin', { data: { user_id: USER_A }, error: null });
    act(() => {
      falso.emitir('SIGNED_IN', USER_A);
    });
    await waitFor(() => {
      expect(estado()).toEqual({ estado: 'con-rol', rol: { tipo: 'admin' } });
    });
  });
});

describe('SesionProvider + RequiereRol: el panel no se desmonta', () => {
  it('TOKEN_REFRESHED, SIGNED_IN y USER_UPDATED no desmontan el hijo de RequiereRol', async () => {
    const montajes = vi.fn();
    const desmontajes = vi.fn();
    function PanelFalso({ id }: { id: string }): ReactNode {
      useEffect(() => {
        montajes();
        return desmontajes;
      }, []);
      return <p>{`panel ${id}`}</p>;
    }
    const falso = crearClienteFalso();
    falso.responder('profesionales', { data: { id: 'prof-a' }, error: null });
    const router = createMemoryRouter(
      [
        {
          path: '/panel/hoy',
          element: (
            <RequiereRol tipo="profesional">
              {(rol) => <PanelFalso id={rol.profesionalId} />}
            </RequiereRol>
          ),
        },
        { path: '*', element: <p>otra ruta</p> },
      ],
      { initialEntries: ['/panel/hoy'] },
    );
    render(
      <SesionProvider cliente={falso.cliente}>
        <RouterProvider router={router} />
      </SesionProvider>,
    );
    act(() => {
      falso.emitir('INITIAL_SESSION', 'user-a');
    });
    await waitFor(() => {
      expect(screen.getByText('panel prof-a')).toBeTruthy();
    });
    expect(montajes).toHaveBeenCalledTimes(1);
    for (const evento of ['TOKEN_REFRESHED', 'SIGNED_IN', 'USER_UPDATED'] as const) {
      act(() => {
        falso.emitir(evento, 'user-a');
      });
      await dejarCorrer();
    }
    expect(screen.getByText('panel prof-a')).toBeTruthy();
    expect(montajes).toHaveBeenCalledTimes(1);
    expect(desmontajes).not.toHaveBeenCalled();
    expect(router.state.location.pathname).toBe('/panel/hoy');
  });
});

describe('SesionProvider: respuestas fuera de orden', () => {
  it('el rol de una sesión vieja no pisa el de la nueva', async () => {
    const falso = crearClienteFalso();
    const vieja = diferida<RespuestaConsulta>();
    falso.responder('super_admin', vieja.promesa); // USER_A: tarda
    falso.responder('super_admin', { data: null, error: null }); // USER_B
    falso.responder('profesionales', { data: { id: 'prof-b' }, error: null }); // USER_B
    montar(falso);
    act(() => {
      falso.emitir('SIGNED_IN', USER_A);
    });
    // Espera a que la consulta de A salga antes de cambiar de usuario.
    await waitFor(() => {
      expect(falso.consultas).toHaveLength(1);
    });
    act(() => {
      falso.emitir('SIGNED_IN', USER_B);
    });
    await waitFor(() => {
      expect(estado()).toEqual({
        estado: 'con-rol',
        rol: { tipo: 'profesional', profesionalId: 'prof-b' },
      });
    });
    await act(async () => {
      vieja.resolver({ data: { user_id: USER_A }, error: null });
      await vieja.promesa;
    });
    expect(estado()).toEqual({
      estado: 'con-rol',
      rol: { tipo: 'profesional', profesionalId: 'prof-b' },
    });
  });

  it('si cierra sesión antes de que llegue el rol, queda sin-sesion', async () => {
    const falso = crearClienteFalso();
    const lenta = diferida<RespuestaConsulta>();
    falso.responder('super_admin', lenta.promesa);
    montar(falso);
    act(() => {
      falso.emitir('SIGNED_IN', USER_A);
    });
    await waitFor(() => {
      expect(falso.consultas).toHaveLength(1);
    });
    act(() => {
      falso.emitir('SIGNED_OUT', null);
    });
    await act(async () => {
      lenta.resolver({ data: { user_id: USER_A }, error: null });
      await lenta.promesa;
    });
    expect(estado()).toEqual({ estado: 'sin-sesion' });
  });

  it('un error viejo no pisa el rol nuevo', async () => {
    const falso = crearClienteFalso();
    const vieja = diferida<RespuestaConsulta>();
    falso.responder('super_admin', vieja.promesa);
    falso.responder('super_admin', { data: { user_id: USER_B }, error: null });
    montar(falso);
    act(() => {
      falso.emitir('SIGNED_IN', USER_A);
    });
    await waitFor(() => {
      expect(falso.consultas).toHaveLength(1);
    });
    act(() => {
      falso.emitir('SIGNED_IN', USER_B);
    });
    await waitFor(() => {
      expect(estado()).toEqual({ estado: 'con-rol', rol: { tipo: 'admin' } });
    });
    await act(async () => {
      vieja.resolver({ data: null, error: { status: 503 } });
      await vieja.promesa;
    });
    expect(estado()).toEqual({ estado: 'con-rol', rol: { tipo: 'admin' } });
  });
});

describe('SesionProvider: ingresar', () => {
  it('sin cliente → MSG_SIN_CONEXION, sin consola', async () => {
    montar(null);
    await expect(sesion().ingresar('a@b.com', 'clave')).resolves.toEqual({
      ok: false,
      mensaje: MSG_SIN_CONEXION,
    });
    expect(avisos).not.toHaveBeenCalled();
  });

  it('credenciales correctas → ok y manda email y contraseña tal cual', async () => {
    const falso = crearClienteFalso();
    montar(falso);
    await expect(sesion().ingresar('a@b.com', 'clave secreta')).resolves.toEqual({ ok: true });
    expect(falso.auth.signInWithPassword).toHaveBeenCalledWith({
      email: 'a@b.com',
      password: 'clave secreta',
    });
  });

  it('400 → "Email o contraseña incorrectos."', async () => {
    const falso = crearClienteFalso();
    falso.auth.signInWithPassword.mockResolvedValue({
      error: { status: 400, code: 'invalid_credentials' },
    });
    montar(falso);
    await expect(sesion().ingresar('a@b.com', 'mala')).resolves.toEqual({
      ok: false,
      mensaje: MSG_CREDENCIALES,
    });
    expect(MSG_CREDENCIALES).toBe('Email o contraseña incorrectos.');
  });

  it.each([
    ['429', { status: 429, code: 'over_request_rate_limit' }],
    ['500', { status: 500 }],
    ['sin status', { message: 'x' }],
  ])('%s → MSG_SIN_CONEXION', async (_caso, error) => {
    const falso = crearClienteFalso();
    falso.auth.signInWithPassword.mockResolvedValue({ error });
    montar(falso);
    await expect(sesion().ingresar('a@b.com', 'x')).resolves.toEqual({
      ok: false,
      mensaje: MSG_SIN_CONEXION,
    });
  });

  it('sin red (lanza) → MSG_SIN_CONEXION', async () => {
    const falso = crearClienteFalso();
    falso.auth.signInWithPassword.mockRejectedValue(new TypeError('Failed to fetch'));
    montar(falso);
    await expect(sesion().ingresar('a@b.com', 'x')).resolves.toEqual({
      ok: false,
      mensaje: MSG_SIN_CONEXION,
    });
  });

  it('el aviso de consola no incluye el email ni la contraseña', async () => {
    const falso = crearClienteFalso();
    falso.auth.signInWithPassword.mockResolvedValue({
      error: { status: 400, code: 'invalid_credentials', message: 'paciente@ejemplo.com' },
    });
    montar(falso);
    await sesion().ingresar('paciente@ejemplo.com', 'MiClave123');
    expect(avisos).toHaveBeenCalledWith('Ingreso fallido:', 'invalid_credentials');
    const texto = JSON.stringify(avisos.mock.calls);
    expect(texto).not.toContain('paciente@ejemplo.com');
    expect(texto).not.toContain('MiClave123');
  });
});

describe('SesionProvider: salir', () => {
  it('cierra la sesión y queda sin-sesion', async () => {
    const falso = crearClienteFalso();
    falso.responder('super_admin', { data: { user_id: USER_A }, error: null });
    montar(falso);
    act(() => {
      falso.emitir('SIGNED_IN', USER_A);
    });
    await waitFor(() => {
      expect(estado()).toEqual({ estado: 'con-rol', rol: { tipo: 'admin' } });
    });
    await act(() => sesion().salir());
    expect(falso.auth.signOut).toHaveBeenCalled();
    expect(estado()).toEqual({ estado: 'sin-sesion' });
  });

  it('si el servidor falla, borra la sesión local y queda sin-sesion', async () => {
    const falso = crearClienteFalso();
    falso.auth.signOut.mockImplementation((opciones) => {
      if (opciones?.scope === 'local') {
        falso.emitir('SIGNED_OUT', null);
        return Promise.resolve({ error: null });
      }
      return Promise.resolve({ error: { status: 500 } });
    });
    montar(falso);
    act(() => {
      falso.emitir('INITIAL_SESSION', USER_A);
    });
    await act(() => sesion().salir());
    expect(falso.auth.signOut).toHaveBeenLastCalledWith({ scope: 'local' });
    expect(estado()).toEqual({ estado: 'sin-sesion' });
  });

  it('un rol que llega después de salir no reabre la sesión', async () => {
    const falso = crearClienteFalso();
    const lenta = diferida<RespuestaConsulta>();
    falso.responder('super_admin', lenta.promesa);
    // Este cliente no emite SIGNED_OUT: prueba la invalidación propia de `salir`.
    falso.auth.signOut.mockResolvedValue({ error: null });
    montar(falso);
    act(() => {
      falso.emitir('SIGNED_IN', USER_A);
    });
    await waitFor(() => {
      expect(falso.consultas).toHaveLength(1);
    });
    await act(() => sesion().salir());
    await act(async () => {
      lenta.resolver({ data: { user_id: USER_A }, error: null });
      await lenta.promesa;
    });
    expect(estado()).toEqual({ estado: 'sin-sesion' });
  });

  it('un rol que llega mientras se cierra la sesión nunca pasa a con-rol', async () => {
    const falso = crearClienteFalso();
    const rolLento = diferida<RespuestaConsulta>();
    const cierreLento = diferida<{ error: unknown }>();
    falso.responder('super_admin', rolLento.promesa);
    // El servidor tarda en cerrar y no emite SIGNED_OUT: el rol llega en el medio.
    falso.auth.signOut.mockReturnValue(cierreLento.promesa);
    montar(falso);
    act(() => {
      falso.emitir('SIGNED_IN', USER_A);
    });
    await waitFor(() => {
      expect(falso.consultas).toHaveLength(1);
    });
    let salida: Promise<void> = Promise.resolve();
    act(() => {
      salida = sesion().salir();
    });
    await act(async () => {
      rolLento.resolver({ data: { user_id: USER_A }, error: null });
      await rolLento.promesa;
    });
    // Con el cierre todavía pendiente, el rol que llegó no abrió el panel.
    expect(estado()).not.toEqual(expect.objectContaining({ estado: 'con-rol' }));
    await act(async () => {
      cierreLento.resolver({ error: null });
      await salida;
    });
    expect(estado()).toEqual({ estado: 'sin-sesion' });
    expect(capturado.historial).not.toContain('con-rol');
  });

  it('sin cliente, salir no falla', async () => {
    montar(null);
    await act(() => sesion().salir());
    expect(estado()).toEqual({ estado: 'sin-sesion' });
  });
});
