// @vitest-environment jsdom
import { Suspense, lazy, type ComponentType } from 'react';
import { afterEach, beforeEach, describe, expect, it, vi, type MockInstance } from 'vitest';
import { cleanup, render, screen, waitFor } from '@testing-library/react';
import { Outlet, RouterProvider, createMemoryRouter } from 'react-router';
import { ErrorRuta, VENTANA_RECARGA_MS, esErrorDeCarga } from './ErrorRuta';

const CLAVE = 'turnapp:recarga-por-chunk';
const ERROR_CHROME = 'Failed to fetch dynamically imported module: /assets/PanelProfesional-x.js';

const ubicacionReal = window.location;
let recargar: ReturnType<typeof vi.fn>;
let avisos: MockInstance<typeof console.warn>;

beforeEach(() => {
  // Solo se simula Date: los timers reales siguen andando para React y waitFor.
  vi.useFakeTimers({ toFake: ['Date'] });
  sessionStorage.clear();
  recargar = vi.fn();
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
  avisos = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
  // React Router y React informan el error capturado por consola: se silencia.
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
  sessionStorage.clear();
  document.title = '';
});

/** Router en memoria como el real: raíz con errorElement y una pantalla perezosa que falla. */
function montarConPantalla(Pantalla: ComponentType) {
  const router = createMemoryRouter(
    [
      {
        element: <Outlet />,
        errorElement: <ErrorRuta />,
        children: [
          {
            path: '/panel/hoy',
            element: (
              <Suspense fallback={<p>cargando pantalla</p>}>
                <Pantalla />
              </Suspense>
            ),
          },
        ],
      },
    ],
    { initialEntries: ['/panel/hoy'] },
  );
  return render(<RouterProvider router={router} />);
}

function chunkQueFalla(mensaje = ERROR_CHROME) {
  return lazy<ComponentType>(() => Promise.reject(new TypeError(mensaje)));
}

async function esperarPantallaDeError() {
  await waitFor(() => {
    expect(
      screen.getByRole('heading', { level: 1, name: 'No pudimos abrir esta pantalla' }),
    ).toBeTruthy();
  });
}

describe('esErrorDeCarga', () => {
  it.each([
    ['Chrome', ERROR_CHROME],
    ['Firefox', 'error loading dynamically imported module: https://x/assets/a.js'],
    ['Safari', 'Importing a module script failed.'],
    ['mayúsculas', 'FAILED TO FETCH DYNAMICALLY IMPORTED MODULE'],
  ])('%s: es error de carga', (_navegador, mensaje) => {
    expect(esErrorDeCarga(new TypeError(mensaje))).toBe(true);
  });

  it.each([
    ['otro Error', new Error('Cannot read properties of undefined')],
    ['error de red de un fetch', new TypeError('Failed to fetch')],
    ['texto suelto con el mensaje', ERROR_CHROME],
    ['objeto con message', { message: ERROR_CHROME }],
    ['null', null],
    ['undefined', undefined],
  ])('%s: no es error de carga', (_caso, error) => {
    expect(esErrorDeCarga(error)).toBe(false);
  });
});

describe('ErrorRuta', () => {
  it('en español, sin el detalle del error ni la pantalla de React Router', async () => {
    montarConPantalla(chunkQueFalla());
    await esperarPantallaDeError();
    expect(
      screen.getByText('Puede que haya una versión nueva o que no haya internet. Probá de nuevo.'),
    ).toBeTruthy();
    const link = screen.getByRole('link', { name: 'Volver a intentar' });
    expect(link.getAttribute('href')).toBe('/inicio');
    const texto = document.body.textContent;
    expect(texto).not.toMatch(/Unexpected Application Error/i);
    expect(texto).not.toMatch(
      /Failed to fetch|TypeError|PanelProfesional|PanelAdmin|assets|stack/i,
    );
    await waitFor(() => {
      expect(document.title).toBe('TURNAPP');
    });
  });

  it('sin marca: recarga una vez y anota la hora en sessionStorage', async () => {
    vi.setSystemTime(new Date('2026-12-17T12:00:00-03:00'));
    montarConPantalla(chunkQueFalla());
    await esperarPantallaDeError();
    await waitFor(() => {
      expect(recargar).toHaveBeenCalledTimes(1);
    });
    expect(sessionStorage.getItem(CLAVE)).toBe(String(Date.now()));
    expect(avisos).not.toHaveBeenCalled();
  });

  it('dentro de la ventana (marca de hace menos de 30 s) no recarga', async () => {
    expect(VENTANA_RECARGA_MS).toBe(30_000);
    const ahora = new Date('2026-12-17T12:00:00-03:00').getTime();
    vi.setSystemTime(ahora);
    sessionStorage.setItem(CLAVE, String(ahora - (VENTANA_RECARGA_MS - 1)));
    montarConPantalla(chunkQueFalla());
    await esperarPantallaDeError();
    await new Promise((r) => setTimeout(r, 0));
    expect(recargar).not.toHaveBeenCalled();
    // La marca no se pisa: la ventana se cuenta desde la recarga anterior.
    expect(sessionStorage.getItem(CLAVE)).toBe(String(ahora - (VENTANA_RECARGA_MS - 1)));
  });

  it('marca de hace exactamente 30 s o más: vuelve a recargar y renueva la marca', async () => {
    const ahora = new Date('2026-12-17T12:00:00-03:00').getTime();
    vi.setSystemTime(ahora);
    sessionStorage.setItem(CLAVE, String(ahora - VENTANA_RECARGA_MS));
    montarConPantalla(chunkQueFalla());
    await esperarPantallaDeError();
    await waitFor(() => {
      expect(recargar).toHaveBeenCalledTimes(1);
    });
    expect(sessionStorage.getItem(CLAVE)).toBe(String(ahora));
  });

  it('con el reloj: recarga, no recarga a los 29 s y vuelve a recargar a los 30 s', async () => {
    const inicio = new Date('2026-12-17T12:00:00-03:00').getTime();
    vi.setSystemTime(inicio);
    const primera = montarConPantalla(chunkQueFalla());
    await esperarPantallaDeError();
    await waitFor(() => {
      expect(recargar).toHaveBeenCalledTimes(1);
    });
    primera.unmount();

    vi.setSystemTime(inicio + 29_000);
    const segunda = montarConPantalla(chunkQueFalla());
    await esperarPantallaDeError();
    await new Promise((r) => setTimeout(r, 0));
    expect(recargar).toHaveBeenCalledTimes(1);
    segunda.unmount();

    vi.setSystemTime(inicio + VENTANA_RECARGA_MS);
    montarConPantalla(chunkQueFalla());
    await esperarPantallaDeError();
    await waitFor(() => {
      expect(recargar).toHaveBeenCalledTimes(2);
    });
  });

  it.each([
    ['texto', 'abc'],
    ['vacía', ''],
    ['cero', '0'],
  ])('una marca no numérica o inválida (%s) cuenta como ausente: recarga', async (_c, marca) => {
    vi.setSystemTime(new Date('2026-12-17T12:00:00-03:00'));
    sessionStorage.setItem(CLAVE, marca);
    montarConPantalla(chunkQueFalla());
    await esperarPantallaDeError();
    await waitFor(() => {
      expect(recargar).toHaveBeenCalledTimes(1);
    });
    expect(sessionStorage.getItem(CLAVE)).toBe(String(Date.now()));
  });

  it('una marca con hora futura (reloj corregido) cuenta como ausente: recarga y la renueva', async () => {
    const ahora = new Date('2026-12-17T12:00:00-03:00').getTime();
    vi.setSystemTime(ahora);
    sessionStorage.setItem(CLAVE, String(ahora + 60_000));
    montarConPantalla(chunkQueFalla());
    await esperarPantallaDeError();
    await waitFor(() => {
      expect(recargar).toHaveBeenCalledTimes(1);
    });
    expect(sessionStorage.getItem(CLAVE)).toBe(String(ahora));
  });

  it('la marca vieja de versiones anteriores ("1") no bloquea la recarga', async () => {
    vi.setSystemTime(new Date('2026-12-17T12:00:00-03:00'));
    sessionStorage.setItem(CLAVE, '1');
    montarConPantalla(chunkQueFalla());
    await esperarPantallaDeError();
    await waitFor(() => {
      expect(recargar).toHaveBeenCalledTimes(1);
    });
  });

  it('dos fallas seguidas en la misma ventana: una sola recarga', async () => {
    vi.setSystemTime(new Date('2026-12-17T12:00:00-03:00'));
    const { unmount } = montarConPantalla(chunkQueFalla());
    await esperarPantallaDeError();
    unmount();
    montarConPantalla(chunkQueFalla());
    await esperarPantallaDeError();
    await new Promise((r) => setTimeout(r, 0));
    expect(recargar).toHaveBeenCalledTimes(1);
  });

  it('un error que no es de carga no recarga y avisa solo el nombre del error', async () => {
    function Rota(): never {
      throw new RangeError('dato privado: paciente@ejemplo.com');
    }
    montarConPantalla(Rota);
    await esperarPantallaDeError();
    expect(recargar).not.toHaveBeenCalled();
    expect(sessionStorage.getItem(CLAVE)).toBeNull();
    expect(avisos).toHaveBeenCalledWith('Error de pantalla:', 'RangeError');
    expect(JSON.stringify(avisos.mock.calls)).not.toContain('paciente@ejemplo.com');
    expect(document.body.textContent).not.toContain('paciente@ejemplo.com');
  });

  it('sin sessionStorage (modo privado estricto) no recarga y muestra la pantalla', async () => {
    vi.spyOn(Storage.prototype, 'getItem').mockImplementation(() => {
      throw new DOMException('bloqueado', 'SecurityError');
    });
    montarConPantalla(chunkQueFalla());
    await esperarPantallaDeError();
    await new Promise((r) => setTimeout(r, 0));
    expect(recargar).not.toHaveBeenCalled();
  });
});
