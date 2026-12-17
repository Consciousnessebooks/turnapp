// @vitest-environment jsdom
import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, screen, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { clienteDelPanel, fijarAhora, montarPanel, PACIENTES } from '../../test/fixturesPanel';
import { filtrarPacientes } from './TabPacientes';
import type { PacientePanel } from '../../services/panel';

// Pestaña Pacientes (§4.5): búsqueda sin acentos ni mayúsculas, filtro "Sesiones por mes", tres
// órdenes, contador, dos vacíos distintos y badges.

afterEach(() => {
  cleanup();
  vi.useRealTimers();
});

const sinEspaciosDuros = (texto: string | null) => (texto ?? '').replace(/\u00a0/g, ' ');

async function abrirPacientes(pacientes = PACIENTES) {
  fijarAhora();
  montarPanel('pacientes', clienteDelPanel({ pacientes }).cliente);
  await screen.findByRole('heading', { level: 1, name: 'Pacientes' });
}

const nombres = () =>
  screen.queryAllByRole('listitem').map((li) => li.querySelector('div > span')?.textContent ?? '');
const contador = () => screen.getByRole('status').textContent;
const buscador = () => screen.getByRole('searchbox', { name: 'Buscar por apellido' });
const filtroPlan = () => screen.getByRole('combobox', { name: 'Sesiones por mes' });
const orden = () => screen.getByRole('combobox', { name: 'Ordenar' });

describe('Pestaña Pacientes', () => {
  it('lista todos (activos y de baja) por apellido A–Z con acentos, con contador', async () => {
    await abrirPacientes();
    expect(nombres()).toEqual([
      'Álvarez, Sofía',
      'García, Ana',
      'López, María José',
      'Núñez, Tomás',
      'Pérez, Carlos',
    ]);
    expect(contador()).toBe('5 pacientes');
  });

  it('cada tarjeta muestra día y hora, "Sesiones por mes", honorario y los badges Tutor y De baja', async () => {
    await abrirPacientes();
    const filas = screen.getAllByRole('listitem').map((li) => sinEspaciosDuros(li.textContent));
    expect(filas).toEqual([
      'Álvarez, Sofíamiércoles 11:00Cada 8 semanas$ 15.000',
      'García, Anamartes 10:004 por mes$ 8.500',
      'López, María Joséjueves 18:302 por mesTutor$ 12.000',
      'Núñez, Tomássábado 12:00Sin plan$ 7.000',
      'Pérez, Carloslunes 09:001 por mesDe baja$ 9.000',
    ]);
    const lopez = screen.getAllByRole('listitem')[2];
    expect(lopez && within(lopez).getByText('Tutor')).toBeTruthy();
    expect(lopez && within(lopez).queryByText('De baja')).toBeNull();
    const perez = screen.getAllByRole('listitem')[4];
    expect(perez && within(perez).getByText('De baja')).toBeTruthy();
    expect(perez && within(perez).queryByText('Tutor')).toBeNull();
    // `nombre_tutor` vacío no es tutor.
    expect(screen.getAllByText('Tutor')).toHaveLength(1);
  });

  it.each([
    ['nunez', ['Núñez, Tomás']],
    ['NÚÑEZ', ['Núñez, Tomás']],
    ['garcia', ['García, Ana']],
    ['GARCÍA', ['García, Ana']],
    ['  perez  ', ['Pérez, Carlos']],
    ['alv', ['Álvarez, Sofía']],
    ['maria jose', ['López, María José']],
    ['ez', ['Álvarez, Sofía', 'López, María José', 'Núñez, Tomás', 'Pérez, Carlos']],
  ])('buscar %j → %j', async (texto, esperado) => {
    await abrirPacientes();
    await userEvent.type(buscador(), texto);
    expect(nombres()).toEqual(esperado);
    expect(contador()).toBe(
      esperado.length === 1 ? '1 paciente' : `${String(esperado.length)} pacientes`,
    );
  });

  it('búsqueda sin resultados: "Ningún paciente coincide con la búsqueda" y "0 pacientes"', async () => {
    await abrirPacientes();
    await userEvent.type(buscador(), 'zzz');
    expect(screen.getByText('Ningún paciente coincide con la búsqueda')).toBeTruthy();
    expect(screen.queryByText('Todavía no cargaste pacientes')).toBeNull();
    expect(contador()).toBe('0 pacientes');
    await userEvent.clear(buscador());
    expect(contador()).toBe('5 pacientes');
  });

  it('sin pacientes: "Todavía no cargaste pacientes"', async () => {
    await abrirPacientes([]);
    expect(screen.getByText('Todavía no cargaste pacientes')).toBeTruthy();
    expect(screen.queryByText('Ningún paciente coincide con la búsqueda')).toBeNull();
    expect(contador()).toBe('0 pacientes');
  });

  it('filtro "Sesiones por mes": opciones de D-03 y filtra por plan', async () => {
    await abrirPacientes();
    const opciones = within(filtroPlan())
      .getAllByRole('option')
      .map((o) => o.textContent);
    expect(opciones).toEqual([
      'Todas las sesiones por mes',
      '4 por mes',
      '2 por mes',
      '1 por mes',
      'Cada 8 semanas',
      'Cada 12 semanas',
    ]);
    await userEvent.selectOptions(filtroPlan(), '2 por mes');
    expect(nombres()).toEqual(['López, María José']);
    expect(contador()).toBe('1 paciente');
    await userEvent.selectOptions(filtroPlan(), 'Cada 12 semanas');
    expect(screen.getByText('Ningún paciente coincide con la búsqueda')).toBeTruthy();
    await userEvent.selectOptions(filtroPlan(), 'Todas las sesiones por mes');
    expect(contador()).toBe('5 pacientes');
  });

  it('filtro y búsqueda se combinan', async () => {
    await abrirPacientes();
    await userEvent.selectOptions(filtroPlan(), '4 por mes');
    await userEvent.type(buscador(), 'lopez');
    expect(nombres()).toEqual([]);
    await userEvent.clear(buscador());
    await userEvent.type(buscador(), 'garc');
    expect(nombres()).toEqual(['García, Ana']);
  });

  it('los tres órdenes: A–Z, mayor y menor honorario', async () => {
    await abrirPacientes();
    expect(
      within(orden())
        .getAllByRole('option')
        .map((o) => o.textContent),
    ).toEqual(['Apellido A–Z', 'Mayor honorario', 'Menor honorario']);
    await userEvent.selectOptions(orden(), 'Mayor honorario');
    expect(nombres()).toEqual([
      'Álvarez, Sofía',
      'López, María José',
      'Pérez, Carlos',
      'García, Ana',
      'Núñez, Tomás',
    ]);
    await userEvent.selectOptions(orden(), 'Menor honorario');
    expect(nombres()).toEqual([
      'Núñez, Tomás',
      'García, Ana',
      'Pérez, Carlos',
      'López, María José',
      'Álvarez, Sofía',
    ]);
    await userEvent.selectOptions(orden(), 'Apellido A–Z');
    expect(nombres()).toEqual([
      'Álvarez, Sofía',
      'García, Ana',
      'López, María José',
      'Núñez, Tomás',
      'Pérez, Carlos',
    ]);
  });
});

describe('filtrarPacientes (puro)', () => {
  const p = (id: string, apellido: string, honorario: number, frecuencia: string | null) =>
    ({
      id,
      apellido,
      nombre: 'X',
      frecuencia,
      diaSemana: 1,
      hora: '10:00',
      honorario,
      activo: true,
      conTutor: false,
    }) satisfies PacientePanel;

  const base: readonly PacientePanel[] = Object.freeze([
    p('a', 'Abril', 5000, 'semanal'),
    p('b', 'Bravo', 5000, 'mensual'),
    p('c', 'Cruz', 9000, null),
  ]);

  it('no modifica la lista recibida (está congelada)', () => {
    expect(() => filtrarPacientes(base, '', 'todos', 'mayor')).not.toThrow();
    expect(base.map((x) => x.id)).toEqual(['a', 'b', 'c']);
  });

  it('a igual honorario, mantiene el orden A–Z (orden estable)', () => {
    expect(filtrarPacientes(base, '', 'todos', 'mayor').map((x) => x.id)).toEqual(['c', 'a', 'b']);
    expect(filtrarPacientes(base, '', 'todos', 'menor').map((x) => x.id)).toEqual(['a', 'b', 'c']);
  });

  it('un paciente "Sin plan" solo aparece con "todos"', () => {
    expect(filtrarPacientes(base, '', 'semanal', 'apellido').map((x) => x.id)).toEqual(['a']);
    expect(filtrarPacientes(base, '', 'todos', 'apellido')).toHaveLength(3);
  });

  it('búsqueda solo con espacios equivale a sin búsqueda', () => {
    expect(filtrarPacientes(base, '   ', 'todos', 'apellido')).toHaveLength(3);
  });
});
