// @vitest-environment jsdom
import { afterEach, describe, expect, it, vi } from 'vitest';
import { act, cleanup, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { MENSAJE_SIN_CONEXION } from './useCarga';
import { clienteDelPanel, fijarAhora, montarPanel, PROF, TURNOS } from '../../test/fixturesPanel';
import { diferida, type Consulta, type RespuestaConsulta } from '../../test/clienteSupabaseFalso';

// Pestaña Agenda (§4.5) con el reloj fijo en el martes 15/12/2026: semana del lunes 14 al
// domingo 20, tira de días accesible y turnos del día sin cancelados.

afterEach(() => {
  cleanup();
  vi.useRealTimers();
  vi.restoreAllMocks();
});

const ERROR_DATOS = 'No pudimos cargar tus datos. Revisá la conexión y volvé a intentar.';

const rangosDeTurnos = (consultas: readonly Consulta[]) =>
  consultas.filter((c) => c.tabla === 'turnos').map((c) => c.rangos);

const semana = (desde: string, hasta: string) => [
  ['gte', 'fecha', desde],
  ['lte', 'fecha', hasta],
];

async function abrirAgenda(falso = clienteDelPanel()) {
  fijarAhora();
  const montado = montarPanel('agenda', falso.cliente);
  await screen.findByRole('heading', { level: 1, name: 'Agenda' });
  await screen.findByRole('heading', { level: 2, name: /· \d+ turnos?$/ });
  return { falso, ...montado };
}

const tira = () => screen.getByRole('group', { name: 'Días de la semana' });
const diasDeLaTira = () => within(tira()).getAllByRole('button');

describe('Pestaña Agenda', () => {
  it('pide la semana actual (lunes a domingo) del profesional, además del mes', async () => {
    const { falso } = await abrirAgenda();
    expect(rangosDeTurnos(falso.consultas)).toEqual([
      semana('2026-12-01', '2026-12-31'),
      semana('2026-12-14', '2026-12-20'),
    ]);
    for (const c of falso.consultas) expect(c.filtros).toEqual([['profesional_id', PROF]]);
  });

  it('tira de 7 días con aria-label de fecha larga, "hoy" y "con turnos"; aria-pressed en el elegido', async () => {
    await abrirAgenda();
    const dias = diasDeLaTira();
    expect(dias.map((d) => d.getAttribute('aria-label'))).toEqual([
      'lun 14, lunes 14 de diciembre',
      'mar 15, martes 15 de diciembre, hoy, con turnos',
      'mié 16, miércoles 16 de diciembre',
      'jue 17, jueves 17 de diciembre',
      'vie 18, viernes 18 de diciembre',
      'sáb 19, sábado 19 de diciembre',
      'dom 20, domingo 20 de diciembre',
    ]);
    expect(dias.map((d) => d.getAttribute('aria-pressed'))).toEqual([
      'false',
      'true',
      'false',
      'false',
      'false',
      'false',
      'false',
    ]);
    // El 16 tiene solo un turno cancelado: no lleva "con turnos".
    expect(dias[2]?.getAttribute('aria-label')).not.toContain('con turnos');
  });

  it('el día de hoy lista sus turnos activos por hora, sin el cancelado', async () => {
    await abrirAgenda();
    expect(screen.getByRole('heading', { level: 2 }).textContent).toBe(
      'martes 15 de diciembre · 2 turnos',
    );
    const filas = screen.getAllByRole('listitem').map((li) => li.textContent);
    expect(filas).toHaveLength(2);
    expect(filas[0]).toContain('García, Ana');
    expect(filas[1]).toContain('López, María José');
    expect(screen.queryByText(/Pérez/)).toBeNull();
  });

  it('elegir otro día sin turnos: "Sin turnos este día" y aria-pressed se mueve', async () => {
    const { falso } = await abrirAgenda();
    const pedidos = rangosDeTurnos(falso.consultas).length;
    await userEvent.click(
      screen.getByRole('button', { name: 'mié 16, miércoles 16 de diciembre' }),
    );
    expect(screen.getByRole('heading', { level: 2 }).textContent).toBe(
      'miércoles 16 de diciembre · 0 turnos',
    );
    expect(screen.getByText('Sin turnos este día')).toBeTruthy();
    expect(
      screen
        .getByRole('button', { name: 'mié 16, miércoles 16 de diciembre' })
        .getAttribute('aria-pressed'),
    ).toBe('true');
    expect(
      screen
        .getByRole('button', { name: 'mar 15, martes 15 de diciembre, hoy, con turnos' })
        .getAttribute('aria-pressed'),
    ).toBe('false');
    // Mismo lunes: no vuelve a pedir la semana.
    expect(rangosDeTurnos(falso.consultas)).toHaveLength(pedidos);
  });

  it('semana siguiente pide el rango nuevo y elige el lunes; semana anterior vuelve dos veces', async () => {
    const { falso } = await abrirAgenda();
    await userEvent.click(screen.getByRole('button', { name: 'Semana siguiente' }));
    await waitFor(() => {
      expect(rangosDeTurnos(falso.consultas).at(-1)).toEqual(semana('2026-12-21', '2026-12-27'));
    });
    expect(await screen.findByText('Sin turnos este día')).toBeTruthy();
    expect(screen.getByRole('heading', { level: 2 }).textContent).toBe(
      'lunes 21 de diciembre · 0 turnos',
    );
    expect(diasDeLaTira()[0]?.getAttribute('aria-pressed')).toBe('true');

    await userEvent.click(screen.getByRole('button', { name: 'Semana anterior' }));
    await userEvent.click(screen.getByRole('button', { name: 'Semana anterior' }));
    await waitFor(() => {
      expect(rangosDeTurnos(falso.consultas).at(-1)).toEqual(semana('2026-12-07', '2026-12-13'));
    });
    // Martes 8: García 10:00.
    await screen.findByRole('button', { name: 'mar 8, martes 8 de diciembre, con turnos' });
    await userEvent.click(
      screen.getByRole('button', { name: 'mar 8, martes 8 de diciembre, con turnos' }),
    );
    expect(screen.getByRole('heading', { level: 2 }).textContent).toBe(
      'martes 8 de diciembre · 1 turno',
    );
    expect(screen.getAllByRole('listitem')[0]?.textContent).toContain('García, Ana');
  });

  it('cruza el año: la semana del 28/12 al 03/01 pide el rango con los dos años', async () => {
    const turnos = [
      ...TURNOS,
      {
        id: 't9',
        paciente_id: 'p1',
        fecha: '2027-01-02',
        hora_inicio: '10:00:00',
        honorario: 8500,
        estado: 'confirmado',
      },
    ];
    const { falso } = await abrirAgenda(clienteDelPanel({ turnos }));
    await userEvent.click(screen.getByRole('button', { name: 'Semana siguiente' }));
    await userEvent.click(screen.getByRole('button', { name: 'Semana siguiente' }));
    await waitFor(() => {
      expect(rangosDeTurnos(falso.consultas).at(-1)).toEqual(semana('2026-12-28', '2027-01-03'));
    });
    expect(
      await screen.findByRole('button', { name: 'sáb 2, sábado 2 de enero, con turnos' }),
    ).toBeTruthy();
  });

  it('una respuesta vieja de otra semana no pisa la semana que se está mirando', async () => {
    fijarAhora();
    const falso = clienteDelPanel();
    const semanaSiguiente = diferida<RespuestaConsulta>();
    // Cola: mes, semana del 14 y semana del 21 (demorada). Después, la función de la fixture.
    falso.responder('turnos', { data: [...TURNOS], error: null });
    falso.responder('turnos', {
      data: TURNOS.filter((t) => t.fecha === '2026-12-15'),
      error: null,
    });
    falso.responder('turnos', semanaSiguiente.promesa);
    montarPanel('agenda', falso.cliente);
    await screen.findByRole('heading', { level: 2, name: 'martes 15 de diciembre · 2 turnos' });

    await userEvent.click(screen.getByRole('button', { name: 'Semana siguiente' }));
    // Exactamente dos regiones vivas: el anuncio de la semana nueva y la carga de sus turnos.
    expect(screen.getAllByRole('status').map((s) => s.textContent)).toEqual([
      'Semana del 21 al 27 de diciembre',
      'Cargando turnos...',
    ]);
    await userEvent.click(screen.getByRole('button', { name: 'Semana anterior' }));
    await screen.findByRole('heading', { level: 2, name: 'lunes 14 de diciembre · 0 turnos' });

    // Llega tarde la semana del 21 con un turno el 14 (dato de otra consulta): se descarta.
    await act(async () => {
      semanaSiguiente.resolver({
        data: [
          {
            id: 'x',
            paciente_id: 'p5',
            fecha: '2026-12-14',
            hora_inicio: '12:00:00',
            honorario: 7000,
            estado: 'confirmado',
          },
        ],
        error: null,
      });
      await semanaSiguiente.promesa;
    });
    expect(screen.getByRole('heading', { level: 2 }).textContent).toBe(
      'lunes 14 de diciembre · 0 turnos',
    );
    expect(screen.queryByText(/Núñez/)).toBeNull();
  });

  it('error al pedir la semana: texto fijo, "Volver a intentar" pide de nuevo y muestra los turnos', async () => {
    fijarAhora();
    const falso = clienteDelPanel();
    // Primero el mes (bien), después la semana (falla). Las siguientes responden con los datos.
    falso.responder('turnos', { data: [...TURNOS], error: null });
    falso.responder('turnos', {
      data: null,
      error: { message: 'canceling statement due to statement timeout', code: '57014' },
    });
    montarPanel('agenda', falso.cliente);
    const alerta = await screen.findByRole('alert');
    expect(alerta.textContent).toContain(ERROR_DATOS);
    expect(document.body.textContent).not.toMatch(/statement|57014/);
    // El encabezado del día no inventa una cantidad mientras hay error.
    expect(screen.getByRole('heading', { level: 2 }).textContent).toBe('martes 15 de diciembre');
    await userEvent.click(within(alerta).getByRole('button', { name: 'Volver a intentar' }));
    expect(
      await screen.findByRole('heading', { level: 2, name: 'martes 15 de diciembre · 2 turnos' }),
    ).toBeTruthy();
    expect(rangosDeTurnos(falso.consultas)).toEqual([
      semana('2026-12-01', '2026-12-31'),
      semana('2026-12-14', '2026-12-20'),
      semana('2026-12-14', '2026-12-20'),
    ]);
  });

  it('domingo: la semana empieza el lunes anterior', async () => {
    fijarAhora('2026-12-20T15:00:00Z');
    const falso = clienteDelPanel();
    montarPanel('agenda', falso.cliente);
    await screen.findByRole('heading', { level: 2, name: /domingo 20 de diciembre/ });
    await waitFor(() => {
      expect(rangosDeTurnos(falso.consultas).at(-1)).toEqual(semana('2026-12-14', '2026-12-20'));
    });
    expect(diasDeLaTira()[6]?.getAttribute('aria-pressed')).toBe('true');
    expect(diasDeLaTira()[6]?.getAttribute('aria-label')).toBe(
      'dom 20, domingo 20 de diciembre, hoy',
    );
  });

  it('muestra la semana como texto: mismo mes, cruce de mes y cruce de año con los dos años', async () => {
    await abrirAgenda();
    expect(screen.getByText('14 al 20 de diciembre')).toBeTruthy();
    await userEvent.click(screen.getByRole('button', { name: 'Semana siguiente' }));
    expect(screen.getByText('21 al 27 de diciembre')).toBeTruthy();
    await userEvent.click(screen.getByRole('button', { name: 'Semana siguiente' }));
    expect(screen.getByText('28 de diciembre de 2026 al 3 de enero de 2027')).toBeTruthy();
    for (let i = 0; i < 5; i++) {
      await userEvent.click(screen.getByRole('button', { name: 'Semana anterior' }));
    }
    expect(screen.getByText('23 al 29 de noviembre')).toBeTruthy();
    await userEvent.click(screen.getByRole('button', { name: 'Semana siguiente' }));
    expect(screen.getByText('30 de noviembre al 6 de diciembre')).toBeTruthy();
  });

  /** Región viva oculta (role="status") que anuncia los cambios de semana y de día. */
  const anuncio = () => screen.getAllByRole('status')[0]?.textContent;

  it('anuncio accesible: vacío al abrir; dice la semana nueva al cambiar y la fecha al elegir día', async () => {
    await abrirAgenda();
    // Con la semana ya cargada, la única región viva es el anuncio, y al abrir no dice nada.
    expect(screen.getAllByRole('status')).toHaveLength(1);
    expect(anuncio()).toBe('');

    await userEvent.click(screen.getByRole('button', { name: 'Semana siguiente' }));
    expect(anuncio()).toBe('Semana del 21 al 27 de diciembre');
    await screen.findByText('Sin turnos este día');

    await userEvent.click(screen.getByRole('button', { name: 'Semana siguiente' }));
    expect(anuncio()).toBe('Semana del 28 de diciembre de 2026 al 3 de enero de 2027');

    await userEvent.click(screen.getByRole('button', { name: 'Semana anterior' }));
    expect(anuncio()).toBe('Semana del 21 al 27 de diciembre');

    await userEvent.click(screen.getByRole('button', { name: 'jue 24, jueves 24 de diciembre' }));
    expect(anuncio()).toBe('jueves 24 de diciembre');
    // El anuncio no lleva cantidades que todavía pueden estar cargando.
    expect(anuncio()).not.toMatch(/turno/);
  });

  it('el anuncio está oculto a la vista pero no con display:none ni aria-hidden', async () => {
    await abrirAgenda();
    const region = screen.getAllByRole('status')[0];
    expect(region?.getAttribute('aria-hidden')).toBeNull();
    expect(region?.hasAttribute('hidden')).toBe(false);
    expect(region?.className).toMatch(/oculto/);
  });

  it('la tira de días queda fuera de la fila de flechas y del texto de la semana', async () => {
    await abrirAgenda();
    const anterior = screen.getByRole('button', { name: 'Semana anterior' });
    expect(anterior.parentElement?.contains(tira())).toBe(false);
    expect(anterior.parentElement?.textContent).toContain('14 al 20 de diciembre');
  });

  it('sin conexión al pedir la semana: "Estás sin conexión" y al volver la red carga sola', async () => {
    fijarAhora();
    const red = vi.spyOn(navigator, 'onLine', 'get').mockReturnValue(true);
    const falso = clienteDelPanel();
    montarPanel('agenda', falso.cliente);
    await screen.findByRole('heading', { level: 2, name: 'martes 15 de diciembre · 2 turnos' });
    // Se corta la red: la semana siguiente falla.
    red.mockReturnValue(false);
    falso.responder('turnos', { data: null, error: { message: 'Failed to fetch', code: '' } });
    await userEvent.click(screen.getByRole('button', { name: 'Semana siguiente' }));
    const alerta = await screen.findByRole('alert');
    expect(within(alerta).getByText(MENSAJE_SIN_CONEXION)).toBeTruthy();
    expect(document.body.textContent).not.toMatch(/Failed to fetch/);
    expect(screen.getByRole('heading', { level: 2 }).textContent).toBe('lunes 21 de diciembre');
    expect(screen.getByRole('heading', { level: 1, name: 'Agenda' })).toBeTruthy();
    const pedidos = rangosDeTurnos(falso.consultas).length;

    red.mockReturnValue(true);
    act(() => {
      window.dispatchEvent(new Event('online'));
    });
    expect(await screen.findByText('Sin turnos este día')).toBeTruthy();
    expect(screen.queryByRole('alert')).toBeNull();
    expect(rangosDeTurnos(falso.consultas)).toHaveLength(pedidos + 1);
    expect(rangosDeTurnos(falso.consultas).at(-1)).toEqual(semana('2026-12-21', '2026-12-27'));
  });
});
