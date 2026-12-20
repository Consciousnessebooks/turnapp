// @vitest-environment jsdom
import { afterEach, describe, expect, it } from 'vitest';
import { act, cleanup, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { vi } from 'vitest';
import { useParams } from 'react-router';
import type { TabPanel } from '../../app/rutas';
import { renderEnRuta, sesionFalsa } from '../../test/renderConSesion';
import { PanelProfesional } from './PanelProfesional';
import {
  clienteDelPanel,
  fechaDeTurno,
  fijarAhora,
  montarPanel,
  pacienteFicticio,
  PACIENTES,
  PROF,
  rangoAR,
  turno,
  TURNOS,
} from '../../test/fixturesPanel';
import { MSG_SIN_CLIENTE } from './ContenidoTab';
import { MENSAJE_SIN_CONEXION } from './useCarga';

// Panel del profesional (§4.5, N-16) con un cliente falso por el contexto de sesión y el reloj
// fijo en el martes 15/12/2026 10:30 de Buenos Aires.

afterEach(() => {
  cleanup();
  vi.useRealTimers();
});

const ERROR_DATOS = 'No pudimos cargar tus datos. Revisá la conexión y volvé a intentar.';
const sinEspaciosDuros = (texto: string | null) => (texto ?? '').replace(/\u00a0/g, ' ');
/** Nombre accesible exacto, con el espacio duro de Intl (U+00A0) tratado como espacio. */
const nombre = (esperado: string) => (accesible: string) =>
  sinEspaciosDuros(accesible) === esperado;

async function esperarHoy() {
  return screen.findByRole('heading', { level: 1, name: /^Buen/ });
}

describe('Panel: estructura y navegación por ruta', () => {
  it('cabecera con marca, "Configuración" y "Salir"; 4 pestañas con la actual seleccionada', async () => {
    fijarAhora();
    const { onSalir } = montarPanel('hoy', clienteDelPanel().cliente);
    await esperarHoy();
    expect(screen.getByText('TURNAPP')).toBeTruthy();
    expect(screen.getByText('Profesional')).toBeTruthy();
    const lista = screen.getByRole('tablist', { name: 'Secciones del panel' });
    const tabs = within(lista).getAllByRole('tab');
    expect(tabs.map((t) => t.textContent)).toEqual(['Hoy', 'Agenda', 'Pacientes', 'Alertas']);
    expect(screen.getByRole('tab', { name: 'Hoy' }).getAttribute('aria-selected')).toBe('true');
    expect(screen.queryByRole('tab', { name: /Configuraci/ })).toBeNull();
    const navCuenta = screen.getByRole('navigation', { name: 'Cuenta' });
    const config = within(navCuenta).getByRole('link', { name: 'Configuración' });
    expect(config.getAttribute('href')).toBe('/panel/configuracion');
    expect(config.getAttribute('aria-current')).toBeNull();
    await userEvent.click(within(navCuenta).getByRole('button', { name: 'Salir' }));
    expect(onSalir).toHaveBeenCalledTimes(1);
  });

  it('las pestañas navegan por ruta (/panel/:tab) sin volver a pedir los datos del mes', async () => {
    fijarAhora();
    const falso = clienteDelPanel();
    const { router } = montarPanel('hoy', falso.cliente);
    await esperarHoy();
    const pedidosPacientes = () => falso.consultas.filter((c) => c.tabla === 'pacientes').length;
    expect(pedidosPacientes()).toBe(1);

    await userEvent.click(screen.getByRole('tab', { name: 'Agenda' }));
    expect(router.state.location.pathname).toBe('/panel/agenda');
    expect(await screen.findByRole('heading', { level: 1, name: 'Agenda' })).toBeTruthy();
    expect(screen.getByRole('tab', { name: 'Agenda' }).getAttribute('aria-selected')).toBe('true');

    await userEvent.click(screen.getByRole('tab', { name: 'Pacientes' }));
    expect(router.state.location.pathname).toBe('/panel/pacientes');
    expect(await screen.findByRole('heading', { level: 1, name: 'Pacientes' })).toBeTruthy();

    // Hoy, Agenda y Pacientes comparten los datos del mes: cambiar entre ellas no vuelve a pedir.
    expect(pedidosPacientes()).toBe(1);

    await userEvent.click(screen.getByRole('tab', { name: 'Alertas' }));
    expect(router.state.location.pathname).toBe('/panel/alertas');
    expect(screen.getByRole('heading', { level: 1, name: 'Alertas' })).toBeTruthy();

    await userEvent.click(screen.getByRole('tab', { name: 'Hoy' }));
    expect(router.state.location.pathname).toBe('/panel/hoy');
    await esperarHoy();
    // Alertas no monta la carga del mes: al volver, se pide de nuevo (una sola vez).
    expect(pedidosPacientes()).toBe(2);
  });

  it('el tabpanel está asociado a la pestaña activa', async () => {
    fijarAhora();
    montarPanel('pacientes', clienteDelPanel().cliente);
    const panel = await screen.findByRole('tabpanel');
    const tab = screen.getByRole('tab', { name: 'Pacientes' });
    expect(panel.getAttribute('aria-labelledby')).toBe(tab.id);
    expect(tab.getAttribute('aria-controls')).toBe(panel.id);
  });

  it('Configuración: sin pestañas, con "Volver al panel" y estado vacío sin datos de ejemplo', async () => {
    fijarAhora();
    const falso = clienteDelPanel();
    const { router } = montarPanel('configuracion', falso.cliente);
    expect(screen.getByRole('heading', { level: 1, name: 'Configuración' })).toBeTruthy();
    expect(screen.queryByRole('tablist')).toBeNull();
    expect(screen.queryByRole('tab')).toBeNull();
    expect(screen.getByText('Todavía no hay opciones para configurar')).toBeTruthy();
    expect(screen.queryAllByRole('listitem')).toHaveLength(0);
    expect(screen.queryAllByRole('textbox')).toHaveLength(0);
    const config = within(screen.getByRole('navigation', { name: 'Cuenta' })).getByRole('link', {
      name: 'Configuración',
    });
    expect(config.getAttribute('aria-current')).toBe('page');
    // Sin datos que mostrar, no consulta la base.
    expect(falso.consultas).toEqual([]);
    await userEvent.click(screen.getByRole('link', { name: 'Volver al panel' }));
    expect(router.state.location.pathname).toBe('/panel/hoy');
    await esperarHoy();
  });

  it('Alertas: estado vacío sin datos de ejemplo y sin consultar la base', () => {
    fijarAhora();
    const falso = clienteDelPanel();
    montarPanel('alertas', falso.cliente);
    expect(screen.getByRole('heading', { level: 1, name: 'Alertas' })).toBeTruthy();
    expect(screen.getByText('No tenés alertas')).toBeTruthy();
    expect(
      screen.getByText(
        'Acá vas a ver cancelaciones, avisos que no llegaron y cambios de tus pacientes.',
      ),
    ).toBeTruthy();
    expect(screen.queryAllByRole('listitem')).toHaveLength(0);
    for (const nombre of ['García', 'López', 'Pérez'])
      expect(screen.queryByText(new RegExp(nombre))).toBeNull();
    expect(falso.consultas).toEqual([]);
  });

  it.each([
    ['null', null],
    ['ausente (contexto sin cliente)', undefined],
  ] as const)('cliente %s: mensaje sin conexión con "Volver a intentar"', (_caso, cliente) => {
    fijarAhora();
    montarPanel('hoy', cliente);
    const alerta = screen.getByRole('alert');
    expect(alerta.textContent).toContain(MSG_SIN_CLIENTE);
    expect(within(alerta).getByRole('button', { name: 'Volver a intentar' })).toBeTruthy();
    expect(screen.queryByText('Cargando tus datos...')).toBeNull();
  });

  it('error al cargar: texto fijo sin detalle técnico y "Volver a intentar" vuelve a pedir', async () => {
    fijarAhora();
    const falso = clienteDelPanel();
    falso.responder('pacientes', {
      data: null,
      error: { message: 'permission denied for table pacientes', code: '42501' },
    });
    montarPanel('hoy', falso.cliente);
    const alerta = await screen.findByRole('alert');
    expect(alerta.textContent).toContain(ERROR_DATOS);
    expect(document.body.textContent).not.toMatch(/permission|42501/);
    await userEvent.click(within(alerta).getByRole('button', { name: 'Volver a intentar' }));
    await esperarHoy();
    expect(falso.consultas.filter((c) => c.tabla === 'pacientes')).toHaveLength(2);
  });

  it('mientras carga muestra "Cargando tus datos..." en role="status"', () => {
    fijarAhora();
    montarPanel('hoy', clienteDelPanel().cliente);
    expect(screen.getByRole('status').textContent).toBe('Cargando tus datos...');
  });
});

describe('Pestaña Hoy', () => {
  it('pide pacientes y turnos del mes en curso del profesional', async () => {
    fijarAhora();
    const falso = clienteDelPanel();
    montarPanel('hoy', falso.cliente);
    await esperarHoy();
    expect(falso.consultas.map((c) => [c.tabla, c.filtros, c.rangos])).toEqual([
      ['pacientes', [['profesional_id', PROF]], []],
      ['recurrencias', [['profesional_id', PROF]], []],
      ['turnos', [['profesional_id', PROF]], rangoAR('2026-12-01', '2026-12-31')],
      // Hay cancelados en el mes: pregunta cuáles fueron conflictos descartados.
      [
        'turnos_eventos',
        [
          ['profesional_id', PROF],
          ['evento', 'conflicto_descartado'],
        ],
        [],
      ],
    ]);
  });

  it('saludo por la hora argentina, fecha larga y cantidad de turnos de hoy', async () => {
    fijarAhora();
    montarPanel('hoy', clienteDelPanel().cliente);
    expect((await esperarHoy()).textContent).toBe('Buen día');
    expect(screen.getByText('martes 15 de diciembre')).toBeTruthy();
    expect(screen.getByText(/· 2 turnos hoy/)).toBeTruthy();
  });

  it('a las 23:30 de Argentina (02:30 UTC del día siguiente) sigue siendo el martes 15', async () => {
    fijarAhora('2026-12-16T02:30:00Z');
    montarPanel('hoy', clienteDelPanel().cliente);
    expect((await screen.findByRole('heading', { level: 1 })).textContent).toBe('Buenas noches');
    expect(screen.getByText('martes 15 de diciembre')).toBeTruthy();
    expect(screen.getByRole('button', { name: 'Turnos hoy: 2' })).toBeTruthy();
  });

  it('a las 14:00 dice "Buenas tardes"', async () => {
    fijarAhora('2026-12-15T17:00:00Z');
    montarPanel('hoy', clienteDelPanel().cliente);
    expect((await screen.findByRole('heading', { level: 1 })).textContent).toBe('Buenas tardes');
  });

  it('4 tarjetas: turnos de hoy y pacientes activos sin cancelados ni bajas; total sin cancelados', async () => {
    fijarAhora();
    montarPanel('hoy', clienteDelPanel().cliente);
    await esperarHoy();
    const nombres = [
      'Turnos hoy: 2',
      'Pacientes activos: 4',
      'Total del mes: $ 41.000',
      'Cancelados: 2',
    ];
    for (const esperado of nombres) {
      const tarjeta = screen.getByRole('button', { name: nombre(esperado) });
      expect(tarjeta.getAttribute('aria-haspopup')).toBe('dialog');
    }
    // La suma con los cancelados daría $ 65.000: no se suman.
    expect(screen.queryByRole('button', { name: /\$\s65\.000/ })).toBeNull();
  });

  it('lista de hoy por hora, sin cancelados, con hora, plan y honorario', async () => {
    fijarAhora();
    montarPanel('hoy', clienteDelPanel().cliente);
    await esperarHoy();
    expect(screen.getByRole('heading', { level: 2, name: 'Turnos de hoy' })).toBeTruthy();
    const filas = screen.getAllByRole('listitem');
    expect(filas).toHaveLength(2);
    expect(sinEspaciosDuros(filas[0]?.textContent ?? null)).toBe(
      'García, Ana10:004 por mes$ 8.500',
    );
    expect(sinEspaciosDuros(filas[1]?.textContent ?? null)).toBe(
      'López, María José18:302 por mes$ 12.000',
    );
    expect(screen.queryByText(/Pérez/)).toBeNull();
  });

  it('sin turnos hoy: "No tenés turnos hoy" y "0 turnos hoy"', async () => {
    fijarAhora();
    const soloOtrosDias = TURNOS.filter((t) => fechaDeTurno(t) !== '2026-12-15');
    montarPanel('hoy', clienteDelPanel({ turnos: soloOtrosDias }).cliente);
    await esperarHoy();
    expect(screen.getByText('No tenés turnos hoy')).toBeTruthy();
    expect(screen.getByText(/· 0 turnos hoy/)).toBeTruthy();
    expect(screen.queryAllByRole('listitem')).toHaveLength(0);
  });

  it('con solo un turno cancelado hoy también queda vacío', async () => {
    fijarAhora();
    const soloCancelado = TURNOS.filter((t) => t.id === 't3');
    montarPanel('hoy', clienteDelPanel({ turnos: soloCancelado }).cliente);
    await esperarHoy();
    expect(screen.getByText('No tenés turnos hoy')).toBeTruthy();
    expect(screen.getByRole('button', { name: 'Turnos hoy: 0' })).toBeTruthy();
    expect(screen.getByRole('button', { name: 'Cancelados: 1' })).toBeTruthy();
    expect(screen.getByRole('button', { name: nombre('Total del mes: $ 0') })).toBeTruthy();
  });

  it('un conflicto descartado no cuenta como cancelado ni aparece en la lista', async () => {
    fijarAhora();
    const turnos = [
      ...TURNOS,
      turno('t8', 'p5', '2026-12-15', '17:00', 7000, 'cancelado_profesional'),
    ];
    const falso = clienteDelPanel({ turnos, descartados: ['t8'] });
    montarPanel('hoy', falso.cliente);
    await esperarHoy();
    expect(screen.getByRole('button', { name: 'Turnos hoy: 2' })).toBeTruthy();
    expect(screen.getByRole('button', { name: 'Cancelados: 2' })).toBeTruthy();
    expect(screen.queryByText(/Núñez/)).toBeNull();
    const eventos = falso.consultas.filter((c) => c.tabla === 'turnos_eventos');
    expect(eventos.at(-1)?.en).toEqual([['turno_id', ['t3', 't5', 't8']]]);
  });

  it('"1 turno hoy" en singular', async () => {
    fijarAhora();
    montarPanel('hoy', clienteDelPanel({ turnos: TURNOS.filter((t) => t.id === 't1') }).cliente);
    await esperarHoy();
    expect(screen.getByText(/· 1 turno hoy/)).toBeTruthy();
  });
});

describe('Pestaña Hoy: detalle de cada tarjeta en un Modal accesible', () => {
  async function abrir(nombreTarjeta: string) {
    fijarAhora();
    montarPanel('hoy', clienteDelPanel().cliente);
    await esperarHoy();
    const tarjeta = screen.getByRole('button', { name: nombre(nombreTarjeta) });
    await userEvent.click(tarjeta);
    const dialogo = screen.getByRole('dialog');
    expect(dialogo.getAttribute('aria-modal')).toBe('true');
    return { tarjeta, dialogo };
  }

  async function cerrarConBoton(dialogo: HTMLElement, tarjeta: HTMLElement) {
    const botones = within(dialogo).getAllByRole('button', { name: 'Cerrar' });
    const ultimo = botones[botones.length - 1];
    if (!ultimo) throw new Error('sin botón Cerrar');
    await userEvent.click(ultimo);
    expect(screen.queryByRole('dialog')).toBeNull();
    await waitFor(() => {
      expect(document.activeElement).toBe(tarjeta);
    });
  }

  it('Turnos hoy: título, turnos activos de hoy con hora y honorario; cierra y devuelve el foco', async () => {
    const { tarjeta, dialogo } = await abrir('Turnos hoy: 2');
    expect(screen.getByRole('dialog', { name: 'Turnos de hoy' })).toBe(dialogo);
    const items = within(dialogo)
      .getAllByRole('listitem')
      .map((li) => sinEspaciosDuros(li.textContent));
    expect(items).toEqual(['García, Ana10:00$ 8.500', 'López, María José18:30$ 12.000']);
    await cerrarConBoton(dialogo, tarjeta);
  });

  it('Pacientes activos: solo activos (activo null cuenta), plan, día, hora y honorario', async () => {
    const { tarjeta, dialogo } = await abrir('Pacientes activos: 4');
    expect(screen.getByRole('dialog', { name: 'Pacientes activos (4)' })).toBe(dialogo);
    const items = within(dialogo)
      .getAllByRole('listitem')
      .map((li) => sinEspaciosDuros(li.textContent));
    expect(items).toEqual([
      'Álvarez, SofíaCada 8 semanas · miércoles 11:00$ 15.000',
      'García, Ana4 por mes · martes 10:00$ 8.500',
      'López, María José2 por mes · jueves 18:30$ 12.000',
      'Núñez, TomásSin plan · sábado 12:00$ 7.000',
    ]);
    expect(within(dialogo).queryByText(/Pérez/)).toBeNull();
    await userEvent.keyboard('{Escape}');
    expect(screen.queryByRole('dialog')).toBeNull();
    await waitFor(() => {
      expect(document.activeElement).toBe(tarjeta);
    });
  });

  it('Pacientes activos: sin serie → solo el plan, sin separador ni día colgados', async () => {
    fijarAhora();
    const sinSerie = pacienteFicticio({
      id: 'p8',
      apellido: 'Ibarra',
      nombre: 'Juana',
      plan: null,
      dia: 0,
      hora: '',
      honorario: 6000,
      activo: true,
      nombre_tutor: null,
    });
    montarPanel('hoy', clienteDelPanel({ pacientes: [...PACIENTES, sinSerie] }).cliente);
    await esperarHoy();
    await userEvent.click(screen.getByRole('button', { name: nombre('Pacientes activos: 5') }));
    const items = within(screen.getByRole('dialog'))
      .getAllByRole('listitem')
      .map((li) => sinEspaciosDuros(li.textContent));
    expect(items).toContain('Ibarra, JuanaSin plan$ 6.000');
    expect(items).toContain('Núñez, TomásSin plan · sábado 12:00$ 7.000');
    for (const i of items) expect(i).not.toMatch(/· *\$|· *·|^· /);
  });

  it('Total del mes: monto sin cancelados y sesiones del mes', async () => {
    const { tarjeta, dialogo } = await abrir('Total del mes: $ 41.000');
    expect(screen.getByRole('dialog', { name: 'Total del mes' })).toBe(dialogo);
    expect(sinEspaciosDuros(dialogo.textContent)).toContain('$ 41.000');
    expect(dialogo.textContent).toContain('4 sesiones en diciembre de 2026');
    await cerrarConBoton(dialogo, tarjeta);
  });

  it('Cancelados: cantidad en el título, fecha larga y hora, sin honorario', async () => {
    const { tarjeta, dialogo } = await abrir('Cancelados: 2');
    expect(screen.getByRole('dialog', { name: 'Cancelados (2)' })).toBe(dialogo);
    const items = within(dialogo)
      .getAllByRole('listitem')
      .map((li) => li.textContent);
    expect(items).toEqual([
      'Pérez, Carlosmartes 15 de diciembre, 09:00',
      'Álvarez, Sofíamiércoles 16 de diciembre, 11:00',
    ]);
    expect(dialogo.textContent).not.toContain('$');
    await cerrarConBoton(dialogo, tarjeta);
  });

  it('el foco queda atrapado dentro del diálogo', async () => {
    const { dialogo } = await abrir('Cancelados: 2');
    for (let i = 0; i < 4; i++) {
      await userEvent.tab();
      expect(dialogo.contains(document.activeElement)).toBe(true);
    }
  });
});

describe('Pestaña Hoy: vacíos de los detalles', () => {
  it('sin pacientes ni turnos: "Todavía no cargaste pacientes.", "Sin cancelaciones este mes." y "1 sesión" en singular', async () => {
    fijarAhora();
    montarPanel('hoy', clienteDelPanel({ pacientes: [], turnos: [] }).cliente);
    await esperarHoy();
    await userEvent.click(screen.getByRole('button', { name: 'Pacientes activos: 0' }));
    expect(screen.getByRole('dialog').textContent).toContain('Todavía no cargaste pacientes.');
    await userEvent.keyboard('{Escape}');
    await userEvent.click(screen.getByRole('button', { name: 'Cancelados: 0' }));
    expect(screen.getByRole('dialog').textContent).toContain('Sin cancelaciones este mes.');
    await userEvent.keyboard('{Escape}');
    await userEvent.click(screen.getByRole('button', { name: 'Turnos hoy: 0' }));
    expect(screen.getByRole('dialog').textContent).toContain('No tenés turnos hoy.');
  });

  it('total con un solo turno: "1 sesión"', async () => {
    fijarAhora();
    montarPanel('hoy', clienteDelPanel({ turnos: TURNOS.filter((t) => t.id === 't4') }).cliente);
    await esperarHoy();
    await userEvent.click(screen.getByRole('button', { name: nombre('Total del mes: $ 8.500') }));
    expect(screen.getByRole('dialog').textContent).toContain('1 sesión en diciembre de 2026');
  });
});

describe('Panel: título, navegación y sin conexión', () => {
  afterEach(() => {
    vi.restoreAllMocks();
  });

  it('las pestañas están dentro de <nav aria-label="Panel">, separado de la navegación "Cuenta"', async () => {
    fijarAhora();
    montarPanel('hoy', clienteDelPanel().cliente);
    await esperarHoy();
    const navPanel = screen.getByRole('navigation', { name: 'Panel' });
    expect(within(navPanel).getByRole('tablist', { name: 'Secciones del panel' })).toBeTruthy();
    expect(within(navPanel).getAllByRole('tab')).toHaveLength(4);
    expect(within(navPanel).queryByRole('link', { name: 'Configuración' })).toBeNull();
    expect(screen.getAllByRole('navigation').map((n) => n.getAttribute('aria-label'))).toEqual([
      'Cuenta',
      'Panel',
    ]);
  });

  it('Configuración no tiene el <nav> de pestañas', () => {
    fijarAhora();
    montarPanel('configuracion', clienteDelPanel().cliente);
    expect(screen.queryByRole('navigation', { name: 'Panel' })).toBeNull();
  });

  it.each([
    ['hoy', 'Buen día'],
    ['agenda', 'Agenda'],
    ['pacientes', 'Pacientes'],
  ] as const)('/panel/%s mientras carga: un solo h1 "%s" y el estado de carga', (tab, titulo) => {
    fijarAhora();
    montarPanel(tab, clienteDelPanel().cliente);
    const h1 = screen.getAllByRole('heading', { level: 1 });
    expect(h1.map((h) => h.textContent)).toEqual([titulo]);
    expect(screen.getByRole('status').textContent).toBe('Cargando tus datos...');
  });

  it.each([
    ['hoy', 'Buen día'],
    ['agenda', 'Agenda'],
    ['pacientes', 'Pacientes'],
  ] as const)('/panel/%s con error: un solo h1 "%s" y la alerta', async (tab, titulo) => {
    fijarAhora();
    const falso = clienteDelPanel();
    falso.responder('pacientes', { data: null, error: { message: 'x', code: '500' } });
    montarPanel(tab, falso.cliente);
    const alerta = await screen.findByRole('alert');
    expect(alerta.textContent).toContain(ERROR_DATOS);
    expect(screen.getAllByRole('heading', { level: 1 }).map((h) => h.textContent)).toEqual([
      titulo,
    ]);
  });

  it.each([
    ['hoy', 'Buen día'],
    ['agenda', 'Agenda'],
    ['pacientes', 'Pacientes'],
  ] as const)('/panel/%s sin cliente: h1 "%s" y el mensaje sin conexión', (tab, titulo) => {
    fijarAhora();
    montarPanel(tab, null);
    expect(screen.getAllByRole('heading', { level: 1 }).map((h) => h.textContent)).toEqual([
      titulo,
    ]);
    expect(screen.getByRole('alert').textContent).toContain(MSG_SIN_CLIENTE);
  });

  it('el saludo del h1 en carga sigue la hora argentina (23:30 → "Buenas noches")', () => {
    fijarAhora('2026-12-16T02:30:00Z');
    montarPanel('hoy', clienteDelPanel().cliente);
    expect(screen.getByRole('heading', { level: 1 }).textContent).toBe('Buenas noches');
  });

  it('sin conexión: "Estás sin conexión", ícono decorativo, texto de ayuda y sin detalle técnico', async () => {
    fijarAhora();
    const red = vi.spyOn(navigator, 'onLine', 'get').mockReturnValue(false);
    const falso = clienteDelPanel();
    falso.responder('pacientes', {
      data: null,
      error: { message: 'TypeError: Failed to fetch', code: '' },
    });
    montarPanel('hoy', falso.cliente);
    const alerta = await screen.findByRole('alert');
    expect(within(alerta).getByText(MENSAJE_SIN_CONEXION)).toBeTruthy();
    expect(alerta.textContent).toContain(
      'Cuando vuelvas a tener internet, cargamos tus datos solos. También podés tocar "Volver a intentar".',
    );
    expect(alerta.textContent).not.toContain(ERROR_DATOS);
    expect(document.body.textContent).not.toMatch(/Failed to fetch|TypeError/);
    const icono = alerta.querySelector('svg');
    expect(icono?.getAttribute('aria-hidden')).toBe('true');
    expect(screen.getByRole('heading', { level: 1 }).textContent).toBe('Buen día');

    // Vuelve la red: carga sola, sin tocar el botón.
    red.mockReturnValue(true);
    act(() => {
      window.dispatchEvent(new Event('online'));
    });
    await screen.findByRole('button', { name: 'Turnos hoy: 2' });
    expect(screen.queryByRole('alert')).toBeNull();
    expect(falso.consultas.filter((c) => c.tabla === 'pacientes')).toHaveLength(2);
  });

  it('sin conexión, "Volver a intentar" también pide de nuevo', async () => {
    fijarAhora();
    vi.spyOn(navigator, 'onLine', 'get').mockReturnValue(false);
    const falso = clienteDelPanel();
    falso.responder('pacientes', { data: null, error: { message: 'Failed to fetch', code: '' } });
    montarPanel('agenda', falso.cliente);
    const alerta = await screen.findByRole('alert');
    expect(within(alerta).getByText(MENSAJE_SIN_CONEXION)).toBeTruthy();
    await userEvent.click(within(alerta).getByRole('button', { name: 'Volver a intentar' }));
    await screen.findByRole('heading', { level: 2, name: 'martes 15 de diciembre · 2 turnos' });
    expect(falso.consultas.filter((c) => c.tabla === 'pacientes')).toHaveLength(2);
  });

  it('error con conexión: sin el ícono ni el texto de "sin conexión"', async () => {
    fijarAhora();
    vi.spyOn(navigator, 'onLine', 'get').mockReturnValue(true);
    const falso = clienteDelPanel();
    falso.responder('pacientes', { data: null, error: { message: 'x', code: '500' } });
    montarPanel('hoy', falso.cliente);
    const alerta = await screen.findByRole('alert');
    expect(alerta.textContent).toContain(ERROR_DATOS);
    expect(alerta.textContent).not.toContain('Cuando vuelvas a tener internet');
    expect(alerta.querySelector('svg')).toBeNull();
  });
});

describe('Panel: ruta base (`base`)', () => {
  function PanelConBase() {
    const { tab } = useParams();
    return (
      <PanelProfesional
        profesionalId={PROF}
        tab={tab as TabPanel}
        base="/vitrina/panel"
        onSalir={() => Promise.resolve()}
      />
    );
  }

  function montarConBase(tab: TabPanel) {
    fijarAhora();
    const sesion = sesionFalsa(
      { estado: 'con-rol', rol: { tipo: 'profesional', profesionalId: PROF } },
      { cliente: clienteDelPanel().cliente },
    );
    return renderEnRuta(<PanelConBase />, '/vitrina/panel/:tab', sesion, `/vitrina/panel/${tab}`);
  }

  it('con `base` las pestañas, "Configuración" y "Volver al panel" quedan bajo esa ruta', async () => {
    const { router } = montarConBase('hoy');
    await esperarHoy();
    const config = within(screen.getByRole('navigation', { name: 'Cuenta' })).getByRole('link', {
      name: 'Configuración',
    });
    expect(config.getAttribute('href')).toBe('/vitrina/panel/configuracion');
    for (const [nombreTab, ruta] of [
      ['Agenda', 'agenda'],
      ['Pacientes', 'pacientes'],
      ['Alertas', 'alertas'],
      ['Hoy', 'hoy'],
    ] as const) {
      await userEvent.click(screen.getByRole('tab', { name: nombreTab }));
      expect(router.state.location.pathname).toBe(`/vitrina/panel/${ruta}`);
    }
    await esperarHoy();
    await userEvent.click(
      within(screen.getByRole('navigation', { name: 'Cuenta' })).getByRole('link', {
        name: 'Configuración',
      }),
    );
    expect(router.state.location.pathname).toBe('/vitrina/panel/configuracion');
    const volver = screen.getByRole('link', { name: 'Volver al panel' });
    expect(volver.getAttribute('href')).toBe('/vitrina/panel/hoy');
    await userEvent.click(volver);
    expect(router.state.location.pathname).toBe('/vitrina/panel/hoy');
    await esperarHoy();
    // Nunca cayó en una ruta fuera de la base (renderEnRuta muestra "destino:<ruta>").
    expect(screen.queryByText(/^destino:/)).toBeNull();
  });

  it('sin `base` sigue usando /panel: "Volver al panel" apunta a /panel/hoy', () => {
    fijarAhora();
    montarPanel('configuracion', clienteDelPanel().cliente);
    expect(screen.getByRole('link', { name: 'Volver al panel' }).getAttribute('href')).toBe(
      '/panel/hoy',
    );
    expect(
      within(screen.getByRole('navigation', { name: 'Cuenta' }))
        .getByRole('link', { name: 'Configuración' })
        .getAttribute('href'),
    ).toBe('/panel/configuracion');
  });
});
