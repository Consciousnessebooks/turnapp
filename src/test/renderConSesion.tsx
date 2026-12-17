// Render de pantallas con un contexto de sesión fijo y un router en memoria (solo tests).
// Cada ruta de destino muestra un marcador "destino:<ruta>" para comprobar redirecciones.
import type { ReactNode } from 'react';
import { vi } from 'vitest';
import { render } from '@testing-library/react';
import { RouterProvider, createMemoryRouter, useLocation } from 'react-router';
import { SesionContexto, type EstadoSesion, type Sesion } from '../app/sesion/contexto';

function Destino() {
  const { pathname } = useLocation();
  return <p data-testid="destino">{`destino:${pathname}`}</p>;
}

export function sesionFalsa(estado: EstadoSesion, extra: Partial<Sesion> = {}): Sesion {
  return {
    sesion: estado,
    aviso: null,
    limpiarAviso: vi.fn(),
    ingresar: vi.fn(() => Promise.resolve({ ok: true as const })),
    salir: vi.fn(() => Promise.resolve()),
    ...extra,
  };
}

/**
 * Monta `elemento` en el patrón `ruta` y abre `entrada` (por defecto, la misma ruta). Cualquier
 * otra ruta muestra `destino:<ruta>`.
 */
export function renderEnRuta(
  elemento: ReactNode,
  ruta: string,
  valor: Sesion,
  entrada: string = ruta,
) {
  const router = createMemoryRouter(
    [
      { path: ruta, element: elemento },
      { path: '*', element: <Destino /> },
    ],
    { initialEntries: [entrada] },
  );
  const resultado = render(
    <SesionContexto.Provider value={valor}>
      <RouterProvider router={router} />
    </SesionContexto.Provider>,
  );
  return { ...resultado, router };
}
