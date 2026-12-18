// @vitest-environment jsdom
import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, render, screen, waitFor, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { PortalPaciente, type PortalPacienteProps } from './PortalPaciente';
import type { TurnoPortal } from './turnosPortal';

// Portal del paciente (§4.6), solo presentación. Reloj fijo por prop `ahora`: martes 15/12/2026
// 10:00 de Argentina. Anticipación mínima 24 horas.

afterEach(() => {
  cleanup();
  document.body.style.overflow = '';
});

const AHORA = new Date('2026-12-15T10:00:00-03:00');

const TURNOS: TurnoPortal[] = [
  { id: 'pasado', fecha: '2026-12-08', hora: '09:00', estado: 'confirmado' },
  // Mañana 09:00: faltan 23 h (menos de 24) → "tarde".
  { id: 'tarde', fecha: '2026-12-16', hora: '09:00:00', estado: 'confirmado' },
  { id: 'cancelado', fecha: '2026-12-18', hora: '09:00', estado: 'cancelado' },
  { id: 'lejos', fecha: '2026-12-22', hora: '11:30', estado: 'confirmado', honorario: 9000 },
  { id: 'enero', fecha: '2027-01-05', hora: '09:00', estado: 'confirmado' },
  { id: 'noviembre', fecha: '2026-11-24', hora: '17:00', estado: 'confirmado' },
];

function montar(props: Partial<PortalPacienteProps> = {}) {
  const onCancelar = vi.fn<(id: string) => Promise<void>>(() => Promise.resolve());
  const onEditarTelefono = vi.fn();
  render(
    <PortalPaciente
      paciente={{ nombre: 'Lucía Acosta', telefono: '+54 9 11 5555-0101' }}
      consultorio={{ nombre: 'Consultorio de prueba', direccion: 'Calle Ficticia 1' }}
      turnos={TURNOS}
      precioSesion={8500}
      anticipacionHoras={24}
      celularProfesional="+54 9 11 5555-0000"
      onCancelar={onCancelar}
      onEditarTelefono={onEditarTelefono}
      ahora={AHORA}
      {...props}
    />,
  );
  return { onCancelar, onEditarTelefono, usuario: userEvent.setup() };
}

const lista = () => screen.getByRole('list', { name: /^Tus turnos de / });
const tarjetas = () => within(lista()).getAllByRole('listitem');
const tarjetaDe = (dia: string) => {
  const t = tarjetas().find((li) => li.textContent.includes(dia));
  if (!t) throw new Error(`sin tarjeta de ${dia}`);
  return t;
};
const titulo = () => screen.getByRole('heading', { level: 2 });

describe('PortalPaciente', () => {
  it('abre en lista del mes de hoy, con los turnos ordenados y el total sin cancelados', () => {
    montar();
    expect(titulo().textContent).toBe('diciembre de 2026');
    expect(screen.getByRole('button', { name: /Lista/ }).getAttribute('aria-pressed')).toBe('true');
    expect(tarjetas().map((li) => li.querySelector('p')?.textContent)).toEqual([
      'martes 8 de diciembre',
      'miércoles 16 de diciembre',
      'viernes 18 de diciembre',
      'martes 22 de diciembre',
    ]);
    expect(screen.getByRole('heading', { level: 1 }).textContent).toBe('Lucía Acosta');
    // 3 vigentes: 8500 + 8500 + 9000 = 26.000.
    const stats = screen.getAllByRole('listitem').map((li) => li.textContent.replace(/\s/g, ' '));
    expect(stats).toContain('3Turnos');
    expect(stats.some((s) => /26\.000Total de diciembre$/.test(s))).toBe(true);
    expect(within(tarjetaDe('8 de diciembre')).getByText('Ya pasó')).toBeTruthy();
    expect(within(tarjetaDe('18 de diciembre')).getByText('Cancelado')).toBeTruthy();
    // Solo el turno lejano tiene "Cancelar".
    expect(screen.getAllByRole('button', { name: /^Cancelar el turno/ })).toHaveLength(1);
    expect(
      screen.getByRole('button', { name: 'Cancelar el turno del martes 22 de diciembre' }),
    ).toBeTruthy();
  });

  it('lista vs calendario: el calendario resalta los días con turno vigente', async () => {
    const { usuario } = montar();
    await usuario.click(screen.getByRole('button', { name: /Calendario/ }));
    expect(screen.getByRole('button', { name: /Calendario/ }).getAttribute('aria-pressed')).toBe(
      'true',
    );
    expect(screen.queryByRole('list', { name: /^Tus turnos de / })).toBeNull();
    const tabla = screen.getByRole('table');
    expect(within(tabla).getAllByRole('columnheader')).toHaveLength(7);
    const conTurno = within(tabla)
      .getAllByRole('cell')
      .map((c) => c.textContent)
      .filter((t) => t.includes('turno'));
    // El cancelado del 18 no se resalta.
    expect(conTurno).toEqual([
      '8, turno a las 09:00',
      '16, turno a las 09:00',
      '22, turno a las 11:30',
    ]);
    expect(tabla.querySelector('[aria-current="date"]')?.textContent).toBe('15');
    await usuario.click(screen.getByRole('button', { name: /Lista/ }));
    expect(screen.queryByRole('table')).toBeNull();
    expect(tarjetas()).toHaveLength(4);
  });

  it('navegación de meses: siguiente cruza el año, anterior vuelve y sigue hacia atrás', async () => {
    const { usuario } = montar();
    await usuario.click(screen.getByRole('button', { name: 'Mes siguiente' }));
    expect(titulo().textContent).toBe('enero de 2027');
    expect(tarjetas().map((li) => li.querySelector('p')?.textContent)).toEqual([
      'martes 5 de enero',
    ]);
    expect(screen.getByText(/Total de enero$/)).toBeTruthy();
    await usuario.click(screen.getByRole('button', { name: 'Mes siguiente' }));
    expect(titulo().textContent).toBe('febrero de 2027');
    expect(screen.getByText('No tenés turnos en febrero.')).toBeTruthy();
    for (let i = 0; i < 3; i++) {
      await usuario.click(screen.getByRole('button', { name: 'Mes anterior' }));
    }
    expect(titulo().textContent).toBe('noviembre de 2026');
    expect(tarjetas()).toHaveLength(1);
    // El calendario sigue al mes elegido.
    await usuario.click(screen.getByRole('button', { name: /Calendario/ }));
    expect(within(screen.getByRole('table')).getByText(', turno a las 17:00')).toBeTruthy();
    expect(screen.getByRole('table').querySelector('[aria-current="date"]')).toBeNull();
  });

  it('"Letra más grande" alterna aria-pressed', async () => {
    const { usuario } = montar();
    const boton = screen.getByRole('button', { name: 'Letra más grande' });
    expect(boton.getAttribute('aria-pressed')).toBe('false');
    await usuario.click(boton);
    expect(boton.getAttribute('aria-pressed')).toBe('true');
    await usuario.click(boton);
    expect(boton.getAttribute('aria-pressed')).toBe('false');
  });

  it('"Editar mi teléfono" avisa con el callback', async () => {
    const { usuario, onEditarTelefono } = montar();
    await usuario.click(screen.getByRole('button', { name: 'Editar mi teléfono' }));
    expect(onEditarTelefono).toHaveBeenCalledTimes(1);
  });

  it('cancelar abre el Modal, "No, volver" no cancela y "Sí, cancelar" confirma', async () => {
    const { usuario, onCancelar } = montar();
    await usuario.click(
      screen.getByRole('button', { name: 'Cancelar el turno del martes 22 de diciembre' }),
    );
    const modal = screen.getByRole('dialog', { name: '¿Cancelar este turno?' });
    expect(modal.textContent).toContain('martes 22 de diciembre a las 11:30');
    await usuario.click(within(modal).getByRole('button', { name: 'No, volver' }));
    expect(screen.queryByRole('dialog')).toBeNull();
    expect(onCancelar).not.toHaveBeenCalled();

    await usuario.click(
      screen.getByRole('button', { name: 'Cancelar el turno del martes 22 de diciembre' }),
    );
    await usuario.click(
      within(screen.getByRole('dialog')).getByRole('button', { name: 'Sí, cancelar' }),
    );
    expect(onCancelar).toHaveBeenCalledExactlyOnceWith('lejos');
    await waitFor(() => {
      expect(screen.queryByRole('dialog')).toBeNull();
    });
    expect(screen.getByRole('status').textContent).toBe(
      'Listo, cancelaste el turno del martes 22 de diciembre.',
    );
  });

  it('si onCancelar falla, el error queda en el modal y "Sí, cancelar" reintenta', async () => {
    const { usuario, onCancelar } = montar();
    onCancelar.mockRejectedValueOnce(new Error('red'));
    await usuario.click(
      screen.getByRole('button', { name: 'Cancelar el turno del martes 22 de diciembre' }),
    );
    const modal = screen.getByRole('dialog');
    await usuario.click(within(modal).getByRole('button', { name: 'Sí, cancelar' }));
    const error = await within(modal).findByText(
      'No pudimos cancelar el turno. Revisá tu conexión y probá de nuevo.',
    );
    expect(error.getAttribute('role')).toBe('alert');
    expect(screen.getByRole('dialog')).toBe(modal);
    expect(screen.getByRole('status').textContent).toBe('');
    await usuario.click(within(modal).getByRole('button', { name: 'Sí, cancelar' }));
    expect(onCancelar).toHaveBeenCalledTimes(2);
    await waitFor(() => {
      expect(screen.queryByRole('dialog')).toBeNull();
    });
    expect(screen.getByRole('status').textContent).toContain('Listo, cancelaste el turno');
  });

  it('mientras guarda dice "Cancelando..." e ignora otro toque y el cierre', async () => {
    let resolver: () => void = () => undefined;
    const { usuario, onCancelar } = montar();
    onCancelar.mockImplementationOnce(
      () =>
        new Promise<void>((r) => {
          resolver = r;
        }),
    );
    await usuario.click(
      screen.getByRole('button', { name: 'Cancelar el turno del martes 22 de diciembre' }),
    );
    const modal = screen.getByRole('dialog');
    await usuario.click(within(modal).getByRole('button', { name: 'Sí, cancelar' }));
    const ocupado = within(modal).getByRole('button', { name: 'Cancelando...' });
    expect(ocupado.getAttribute('aria-busy')).toBe('true');
    await usuario.click(ocupado);
    await usuario.click(within(modal).getByRole('button', { name: 'No, volver' }));
    expect(onCancelar).toHaveBeenCalledTimes(1);
    expect(screen.getByRole('dialog')).toBe(modal);
    resolver();
    await waitFor(() => {
      expect(screen.queryByRole('dialog')).toBeNull();
    });
  });

  it('WhatsApp solo en el turno que está dentro de la anticipación, sin texto clínico', () => {
    montar();
    const links = screen.getAllByRole('link', { name: 'Escribirle por WhatsApp' });
    expect(links).toHaveLength(1);
    const link = links[0];
    expect(tarjetaDe('16 de diciembre').contains(link ?? null)).toBe(true);
    const href = new URL(link?.getAttribute('href') ?? '');
    expect(href.origin + href.pathname).toBe('https://wa.me/5491155550000');
    const texto = href.searchParams.get('text') ?? '';
    expect(texto).toBe('Hola, te escribo por mi turno del miércoles 16 de diciembre a las 09:00.');
    expect(texto).not.toMatch(/\$|8\.?500|sesi[oó]n|terapia|psic|Lucía|Acosta|Consultorio/i);
    expect(link?.getAttribute('rel')).toBe('noopener noreferrer');
    expect(tarjetaDe('16 de diciembre').textContent).toContain(
      'Faltan menos de 24 horas para este turno',
    );
    expect(tarjetaDe('16 de diciembre').textContent).toContain('escribile a tu profesional');
  });

  it.each([null, undefined, '', '123'])(
    'sin celular válido del profesional (%s) no hay link: pide avisarle',
    (celular) => {
      montar({ celularProfesional: celular });
      expect(screen.queryByRole('link', { name: 'Escribirle por WhatsApp' })).toBeNull();
      expect(tarjetaDe('16 de diciembre').textContent).toContain('avisale a tu profesional');
      // Igual no ofrece cancelar dentro de la anticipación.
      expect(
        within(tarjetaDe('16 de diciembre')).queryByRole('button', { name: /^Cancelar/ }),
      ).toBeNull();
    },
  );

  it('anticipación de 1 hora: el turno de mañana se puede cancelar y no hay WhatsApp', () => {
    montar({ anticipacionHoras: 1 });
    expect(screen.queryByRole('link', { name: 'Escribirle por WhatsApp' })).toBeNull();
    expect(screen.getAllByRole('button', { name: /^Cancelar el turno/ })).toHaveLength(2);
    expect(screen.getByText(/cancelá con al menos 1 hora de anticipación/)).toBeTruthy();
  });
});
