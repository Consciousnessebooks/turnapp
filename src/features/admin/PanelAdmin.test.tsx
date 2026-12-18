// @vitest-environment jsdom
import { afterEach, describe, expect, it, vi } from 'vitest';
import { act, cleanup, render, screen, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { Navigate, RouterProvider, createMemoryRouter, useParams } from 'react-router';
import { ADMIN_INICIO, TABS_ADMIN, esTabAdmin, type TabAdmin } from '../../app/rutas';
import { PanelAdmin } from './PanelAdmin';
import { SeccionAdmin } from './SeccionAdmin';

// Panel del Super Admin (§4.7, N-17): pestañas por ruta y estados vacíos, sin datos de ejemplo.

afterEach(cleanup);

const ESPERADO: Record<TabAdmin, { titulo: string; vacio: string; texto: string }> = {
  profesionales: {
    titulo: 'Profesionales',
    vacio: 'Todavía no hay profesionales para mostrar',
    texto:
      'Pronto vas a poder crear profesionales desde acá, mandarles la invitación y ver si ya entraron.',
  },
  dashboard: {
    titulo: 'Dashboard',
    vacio: 'Todavía no hay números para mostrar',
    texto:
      'Acá vas a ver cuántos profesionales, pacientes y avisos hay en total, sin datos de ningún paciente.',
  },
  plataforma: {
    titulo: 'Plataforma',
    vacio: 'Todavía no hay chequeos para mostrar',
    texto:
      'Acá vas a ver si la base responde, la cola de avisos y el consumo de los servicios gratuitos.',
  },
};

/**
 * Restos del prototipo que no pueden aparecer (regla 10): nombres de personas, especialidades,
 * planes comerciales, montos, emails, teléfonos y palabras de demo.
 */
const PROHIBIDO =
  /demo|ejemplo|ficticio|prueba|lorem|psicolog|psiquiatr|terapeuta|lic\.|dr\.|dra\.|starter|\bpro\b|premium|plan |\$|@|\+54|\d{3,}|garc[ií]a|l[oó]pez|p[eé]rez|mart[ií]n|laura|\bana\b|carlos|mar[ií]a/i;

function AdminEnRuta({ onSalir }: { onSalir: () => Promise<void> }) {
  const { tab } = useParams();
  if (!esTabAdmin(tab)) return <Navigate to={ADMIN_INICIO} replace />;
  return <PanelAdmin tab={tab} onSalir={onSalir} />;
}

function montar(ruta: string) {
  const onSalir = vi.fn(() => Promise.resolve());
  const router = createMemoryRouter(
    [
      { path: '/admin', element: <Navigate to={ADMIN_INICIO} replace /> },
      { path: '/admin/:tab', element: <AdminEnRuta onSalir={onSalir} /> },
    ],
    { initialEntries: [ruta] },
  );
  render(<RouterProvider router={router} />);
  return { router, onSalir };
}

describe('SeccionAdmin', () => {
  it.each(TABS_ADMIN)('%s: un solo h1 con el nombre de la pestaña y su estado vacío', (tab) => {
    const { container } = render(<SeccionAdmin tab={tab} />);
    const h1s = container.querySelectorAll('h1');
    expect(h1s).toHaveLength(1);
    expect(h1s[0]?.textContent).toBe(ESPERADO[tab].titulo);
    // El título del estado vacío es un h2 debajo del h1 de la pestaña (jerarquía sin saltos).
    const h2 = screen.getByRole('heading', { level: 2, name: ESPERADO[tab].vacio });
    expect(container.querySelectorAll('h2')).toHaveLength(1);
    expect(h1s[0]?.compareDocumentPosition(h2)).toBe(Node.DOCUMENT_POSITION_FOLLOWING);
    expect(screen.getByText(ESPERADO[tab].texto)).toBeTruthy();
    // El ícono es decorativo.
    for (const svg of container.querySelectorAll('svg')) {
      expect(svg.getAttribute('aria-hidden')).toBe('true');
    }
  });

  it.each(TABS_ADMIN)('%s: sin datos de ejemplo, botones, links, tablas ni números', (tab) => {
    const { container } = render(<SeccionAdmin tab={tab} />);
    expect(container.textContent).not.toMatch(PROHIBIDO);
    expect(container.querySelectorAll('button, a, input, table, [disabled]')).toHaveLength(0);
  });

  it('el control de datos prohibidos detecta lo que el prototipo mostraba', () => {
    for (const resto of [
      'Lic. Laura Martínez',
      'Psicología',
      'Plan Starter',
      'Ver demo',
      '$ 12.500',
      'laura@mail.com',
      '128 pacientes',
    ]) {
      expect(resto).toMatch(PROHIBIDO);
    }
  });
});

describe('PanelAdmin', () => {
  it('cabecera "TURNAPP · Super Admin", "Salir" y 3 pestañas en <nav aria-label="Panel">', () => {
    montar('/admin/profesionales');
    expect(screen.getByText('TURNAPP')).toBeTruthy();
    expect(screen.getByText('Super Admin')).toBeTruthy();
    const nav = screen.getByRole('navigation', { name: 'Panel' });
    const lista = within(nav).getByRole('tablist', { name: 'Secciones del Super Admin' });
    expect(
      within(lista)
        .getAllByRole('tab')
        .map((t) => t.textContent),
    ).toEqual(['Profesionales', 'Dashboard', 'Plataforma']);
    expect(screen.getByRole('main')).toBeTruthy();
    // Cada pestaña lleva un solo ícono, decorativo: el nombre es el texto.
    for (const pestania of within(lista).getAllByRole('tab')) {
      const svgs = pestania.querySelectorAll('svg');
      expect(svgs).toHaveLength(1);
      expect(svgs[0]?.getAttribute('aria-hidden')).toBe('true');
    }
  });

  it('el texto de toda la página no tiene datos de ejemplo', () => {
    for (const tab of TABS_ADMIN) {
      montar(`/admin/${tab}`);
      expect(document.body.textContent).not.toMatch(PROHIBIDO);
      cleanup();
    }
  });

  it('/admin lleva a /admin/profesionales y una pestaña desconocida también', async () => {
    for (const ruta of ['/admin', '/admin/no-existe', '/admin/Dashboard', '/admin/__proto__']) {
      const { router } = montar(ruta);
      expect(await screen.findByRole('heading', { level: 1, name: 'Profesionales' })).toBeTruthy();
      expect(router.state.location.pathname).toBe('/admin/profesionales');
      cleanup();
    }
  });

  it.each(TABS_ADMIN)('/admin/%s: pestaña seleccionada, h1 y tabpanel asociado', (tab) => {
    montar(`/admin/${tab}`);
    const pestania = screen.getByRole('tab', { name: ESPERADO[tab].titulo });
    expect(pestania.getAttribute('aria-selected')).toBe('true');
    expect(pestania.getAttribute('tabindex')).toBe('0');
    for (const otra of screen.getAllByRole('tab').filter((t) => t !== pestania)) {
      expect(otra.getAttribute('aria-selected')).toBe('false');
      expect(otra.getAttribute('tabindex')).toBe('-1');
    }
    const panel = screen.getByRole('tabpanel');
    expect(panel.getAttribute('aria-labelledby')).toBe(pestania.id);
    expect(pestania.getAttribute('aria-controls')).toBe(panel.id);
    expect(
      within(panel).getByRole('heading', { level: 1, name: ESPERADO[tab].titulo }),
    ).toBeTruthy();
    expect(screen.getAllByRole('heading', { level: 1 })).toHaveLength(1);
  });

  it('tocar una pestaña navega a /admin/<tab>', async () => {
    const usuario = userEvent.setup();
    const { router } = montar('/admin/profesionales');
    await usuario.click(screen.getByRole('tab', { name: 'Dashboard' }));
    expect(router.state.location.pathname).toBe('/admin/dashboard');
    expect(await screen.findByRole('heading', { level: 1, name: 'Dashboard' })).toBeTruthy();
    await usuario.click(screen.getByRole('tab', { name: 'Plataforma' }));
    expect(router.state.location.pathname).toBe('/admin/plataforma');
    expect(await screen.findByRole('heading', { level: 1, name: 'Plataforma' })).toBeTruthy();
    await usuario.click(screen.getByRole('tab', { name: 'Profesionales' }));
    expect(router.state.location.pathname).toBe('/admin/profesionales');
  });

  it('las flechas recorren las pestañas en círculo y la URL las sigue; Home y End', async () => {
    const usuario = userEvent.setup();
    const { router } = montar('/admin/profesionales');
    act(() => {
      screen.getByRole('tab', { name: 'Profesionales' }).focus();
    });
    await usuario.keyboard('{ArrowRight}');
    expect(router.state.location.pathname).toBe('/admin/dashboard');
    expect(document.activeElement).toBe(screen.getByRole('tab', { name: 'Dashboard' }));
    await usuario.keyboard('{ArrowRight}');
    expect(router.state.location.pathname).toBe('/admin/plataforma');
    await usuario.keyboard('{ArrowRight}');
    expect(router.state.location.pathname).toBe('/admin/profesionales');
    await usuario.keyboard('{ArrowLeft}');
    expect(router.state.location.pathname).toBe('/admin/plataforma');
    expect(document.activeElement).toBe(screen.getByRole('tab', { name: 'Plataforma' }));
    await usuario.keyboard('{Home}');
    expect(router.state.location.pathname).toBe('/admin/profesionales');
    await usuario.keyboard('{End}');
    expect(router.state.location.pathname).toBe('/admin/plataforma');
  });

  it('"Salir" llama a onSalir una vez y no navega por su cuenta', async () => {
    const usuario = userEvent.setup();
    const { router, onSalir } = montar('/admin/dashboard');
    await usuario.click(screen.getByRole('button', { name: 'Salir' }));
    expect(onSalir).toHaveBeenCalledTimes(1);
    expect(router.state.location.pathname).toBe('/admin/dashboard');
  });

  it('no escribe nada en la consola', () => {
    const error = vi.spyOn(console, 'error');
    const aviso = vi.spyOn(console, 'warn');
    for (const tab of TABS_ADMIN) {
      montar(`/admin/${tab}`);
      cleanup();
    }
    expect(error).not.toHaveBeenCalled();
    expect(aviso).not.toHaveBeenCalled();
  });
});

describe('PanelAdmin: ruta base (`base`)', () => {
  function AdminConBase() {
    const { tab } = useParams();
    if (!esTabAdmin(tab)) return <Navigate to="/vitrina/admin/profesionales" replace />;
    return <PanelAdmin tab={tab} base="/vitrina/admin" onSalir={() => Promise.resolve()} />;
  }

  it('con `base` las pestañas navegan bajo /vitrina/admin', async () => {
    const usuario = userEvent.setup();
    const router = createMemoryRouter(
      [
        { path: '/vitrina/admin/:tab', element: <AdminConBase /> },
        { path: '*', element: <p>fuera de la base</p> },
      ],
      { initialEntries: ['/vitrina/admin/profesionales'] },
    );
    render(<RouterProvider router={router} />);
    for (const [nombre, tab] of [
      ['Dashboard', 'dashboard'],
      ['Plataforma', 'plataforma'],
      ['Profesionales', 'profesionales'],
    ] as const) {
      await usuario.click(screen.getByRole('tab', { name: nombre }));
      expect(router.state.location.pathname).toBe(`/vitrina/admin/${tab}`);
      expect(await screen.findByRole('heading', { level: 1, name: nombre })).toBeTruthy();
    }
    expect(screen.queryByText('fuera de la base')).toBeNull();
  });

  it('sin `base` sigue navegando bajo /admin', async () => {
    const { router } = montar('/admin/profesionales');
    await userEvent.click(screen.getByRole('tab', { name: 'Plataforma' }));
    expect(router.state.location.pathname).toBe('/admin/plataforma');
  });
});
