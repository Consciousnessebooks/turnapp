// @vitest-environment jsdom
import { Suspense, lazy, type ComponentType } from 'react';
import { afterEach, beforeEach, describe, expect, it, vi, type MockInstance } from 'vitest';
import { cleanup, render, screen, waitFor } from '@testing-library/react';
import { Outlet, RouterProvider, createMemoryRouter } from 'react-router';
import { ErrorRuta, esErrorDeCarga, limpiarRecargaPorChunk } from './ErrorRuta';

const CLAVE = 'turnapp:recarga-por-chunk';
const ERROR_CHROME = 'Failed to fetch dynamically imported module: /assets/PanelLegado-x.js';

const ubicacionReal = window.location;
let recargar: ReturnType<typeof vi.fn>;
let avisos: MockInstance<typeof console.warn>;

beforeEach(() => {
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
    expect(texto).not.toMatch(/Failed to fetch|TypeError|PanelLegado|assets|stack/i);
    await waitFor(() => {
      expect(document.title).toBe('TURNAPP');
    });
  });

  it('error de carga de un chunk: recarga una vez y lo anota en sessionStorage', async () => {
    montarConPantalla(chunkQueFalla());
    await esperarPantallaDeError();
    await waitFor(() => {
      expect(recargar).toHaveBeenCalledTimes(1);
    });
    expect(sessionStorage.getItem(CLAVE)).toBe('1');
    expect(avisos).not.toHaveBeenCalled();
  });

  it('si ya recargó en esta sesión, no vuelve a recargar', async () => {
    sessionStorage.setItem(CLAVE, '1');
    montarConPantalla(chunkQueFalla());
    await esperarPantallaDeError();
    await new Promise((r) => setTimeout(r, 0));
    expect(recargar).not.toHaveBeenCalled();
  });

  it('dos fallas en la misma vida de la página: una sola recarga', async () => {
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

describe('limpiarRecargaPorChunk', () => {
  it('borra la marca y habilita otra recarga automática', async () => {
    sessionStorage.setItem(CLAVE, '1');
    limpiarRecargaPorChunk();
    expect(sessionStorage.getItem(CLAVE)).toBeNull();
    montarConPantalla(chunkQueFalla());
    await esperarPantallaDeError();
    await waitFor(() => {
      expect(recargar).toHaveBeenCalledTimes(1);
    });
  });

  it('sin almacenamiento no lanza', () => {
    vi.spyOn(Storage.prototype, 'removeItem').mockImplementation(() => {
      throw new DOMException('bloqueado', 'SecurityError');
    });
    expect(() => {
      limpiarRecargaPorChunk();
    }).not.toThrow();
  });
});
