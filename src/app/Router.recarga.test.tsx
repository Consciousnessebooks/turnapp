// @vitest-environment jsdom
// Regresión del bucle de recargas (hallazgo ALTO de qa-testing, 1b-3a): con el `router` real, un
// chunk que falla siempre recarga una sola vez aunque la app se monte de nuevo (como después de
// cada recarga) con el mismo sessionStorage.
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { act, cleanup, render, screen, waitFor } from '@testing-library/react';
import { crearClienteFalso } from '../test/clienteSupabaseFalso';

// Sin service worker real.
vi.mock('virtual:pwa-register', () => ({ registerSW: () => () => Promise.resolve() }));

// Los `lazy` de la app son PanelProfesional y PanelAdmin (src/app/Router.tsx): todos se hacen
// rechazar como lo hace el navegador cuando el chunk da 404, y el test entra como profesional, así
// que falla el del panel. vi.mock con la fábrica de un módulo simulado envuelve el error con su
// propio mensaje, por eso se intercepta `lazy` y no el import del módulo.
vi.mock('react', async (importOriginal) => {
  const react = await importOriginal<typeof import('react')>();
  const lazy: typeof react.lazy = () =>
    react.lazy(() =>
      Promise.reject(
        new TypeError('Failed to fetch dynamically imported module: /assets/PanelProfesional-x.js'),
      ),
    );
  return { ...react, default: react, lazy };
});

const CLAVE = 'turnapp:recarga-por-chunk';
const ubicacionReal = window.location;
let recargar: ReturnType<typeof vi.fn>;

beforeEach(() => {
  vi.useFakeTimers({ toFake: ['Date'] });
  vi.setSystemTime(new Date('2026-12-17T12:00:00-03:00'));
  sessionStorage.clear();
  window.history.replaceState({}, '', '/panel/hoy');
  recargar = vi.fn();
  // createBrowserRouter lee la ruta de window.location al crearse; reload queda simulado.
  Object.defineProperty(window, 'location', {
    value: {
      href: ubicacionReal.href,
      origin: ubicacionReal.origin,
      protocol: ubicacionReal.protocol,
      host: ubicacionReal.host,
      hostname: ubicacionReal.hostname,
      port: ubicacionReal.port,
      pathname: '/panel/hoy',
      search: '',
      hash: '',
      reload: recargar,
    },
    configurable: true,
    writable: true,
  });
  vi.spyOn(console, 'warn').mockImplementation(() => undefined);
  vi.spyOn(console, 'error').mockImplementation(() => undefined);
});

afterEach(() => {
  cleanup();
  vi.useRealTimers();
  Object.defineProperty(window, 'location', {
    value: ubicacionReal,
    configurable: true,
    writable: true,
  });
  window.history.replaceState({}, '', '/');
  sessionStorage.clear();
});

/**
 * Una "carga de página": módulos nuevos (router y lazy nuevos) y un usuario con sesión. Como
 * profesional cae el chunk del panel; como Super Admin (en `/admin/profesionales`), el del admin.
 */
async function cargarApp(rol: 'profesional' | 'admin' = 'profesional') {
  vi.resetModules();
  const [{ router }, { SesionProvider }, { RouterProvider }] = await Promise.all([
    import('./Router'),
    import('./sesion/SesionProvider'),
    import('react-router'),
  ]);
  const falso = crearClienteFalso();
  if (rol === 'admin') falso.responder('super_admin', { data: { user_id: 'user-1' }, error: null });
  else falso.responder('profesionales', { data: { id: 'prof-1' }, error: null });
  const resultado = render(
    <SesionProvider cliente={falso.cliente}>
      <RouterProvider router={router} />
    </SesionProvider>,
  );
  act(() => {
    falso.emitir('INITIAL_SESSION', 'user-1');
  });
  await waitFor(() => {
    expect(
      screen.getByRole('heading', { level: 1, name: 'No pudimos abrir esta pantalla' }),
    ).toBeTruthy();
  });
  // Deja correr el efecto de ErrorRuta.
  await act(async () => {
    await new Promise((r) => setTimeout(r, 0));
  });
  return resultado;
}

describe('Router real con un chunk que falla siempre', () => {
  it('dos cargas seguidas con el mismo sessionStorage: una sola recarga', async () => {
    const primera = await cargarApp();
    expect(recargar).toHaveBeenCalledTimes(1);
    expect(sessionStorage.getItem(CLAVE)).toBe(String(Date.now()));
    primera.unmount();

    // La "recarga": la app se monta de cero un segundo después, con la marca todavía guardada.
    vi.setSystemTime(Date.now() + 1000);
    await cargarApp();
    expect(recargar).toHaveBeenCalledTimes(1);
    expect(document.body.textContent).not.toMatch(/Unexpected Application Error/i);
  });

  it('tres cargas dentro de la ventana: sigue en una sola recarga', async () => {
    for (let carga = 0; carga < 3; carga++) {
      const { unmount } = await cargarApp();
      unmount();
      vi.setSystemTime(Date.now() + 5000);
    }
    expect(recargar).toHaveBeenCalledTimes(1);
  });

  it('Super Admin en /admin/profesionales con el chunk del admin caído: una sola recarga', async () => {
    window.history.replaceState({}, '', '/admin/profesionales');
    window.location.pathname = '/admin/profesionales';
    const primera = await cargarApp('admin');
    expect(recargar).toHaveBeenCalledTimes(1);
    primera.unmount();
    vi.setSystemTime(Date.now() + 1000);
    await cargarApp('admin');
    expect(recargar).toHaveBeenCalledTimes(1);
    expect(document.body.textContent).not.toMatch(/Unexpected Application Error|PanelAdmin/i);
  });
});
