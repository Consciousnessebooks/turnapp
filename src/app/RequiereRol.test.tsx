// @vitest-environment jsdom
import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, screen } from '@testing-library/react';
import { renderEnRuta, sesionFalsa } from '../test/renderConSesion';
import { RequiereRol } from './RequiereRol';
import { Inicio } from './Inicio';
import type { EstadoSesion } from './sesion/contexto';

afterEach(() => {
  cleanup();
  document.title = '';
});

const PROFESIONAL: EstadoSesion = {
  estado: 'con-rol',
  rol: { tipo: 'profesional', profesionalId: 'prof-1' },
};
const ADMIN: EstadoSesion = { estado: 'con-rol', rol: { tipo: 'admin' } };

describe('RequiereRol', () => {
  it('sin sesión → /ingresar, sin renderizar el contenido', () => {
    const contenido = vi.fn(() => <p>panel</p>);
    renderEnRuta(
      <RequiereRol tipo="profesional">{contenido}</RequiereRol>,
      '/panel/hoy',
      sesionFalsa({ estado: 'sin-sesion' }),
    );
    expect(screen.getByTestId('destino').textContent).toBe('destino:/ingresar');
    expect(contenido).not.toHaveBeenCalled();
  });

  it('cargando → "Abriendo TURNAPP" con role="status"', () => {
    const contenido = vi.fn(() => <p>panel</p>);
    renderEnRuta(
      <RequiereRol tipo="admin">{contenido}</RequiereRol>,
      '/admin',
      sesionFalsa({ estado: 'cargando' }),
    );
    expect(screen.getByRole('heading', { level: 1, name: 'Abriendo TURNAPP' })).toBeTruthy();
    expect(screen.getByRole('status').textContent).toBe('Un momento...');
    expect(contenido).not.toHaveBeenCalled();
  });

  it('error → alerta y "Volver a intentar" a /inicio con recarga completa', () => {
    const contenido = vi.fn(() => <p>panel</p>);
    renderEnRuta(
      <RequiereRol tipo="profesional">{contenido}</RequiereRol>,
      '/panel/hoy',
      sesionFalsa({ estado: 'error' }),
    );
    expect(screen.getByRole('heading', { name: 'No pudimos abrir tu cuenta' })).toBeTruthy();
    expect(screen.getByRole('alert').textContent).toContain('Probá de nuevo');
    const link = screen.getByRole('link', { name: 'Volver a intentar' });
    expect(link.getAttribute('href')).toBe('/inicio');
    expect(contenido).not.toHaveBeenCalled();
  });

  it('profesional en una ruta de admin → /panel/hoy', () => {
    const contenido = vi.fn(() => <p>admin</p>);
    renderEnRuta(
      <RequiereRol tipo="admin">{contenido}</RequiereRol>,
      '/admin',
      sesionFalsa(PROFESIONAL),
    );
    expect(screen.getByTestId('destino').textContent).toBe('destino:/panel/hoy');
    expect(contenido).not.toHaveBeenCalled();
  });

  it('admin en una ruta de profesional → /admin', () => {
    const contenido = vi.fn(() => <p>panel</p>);
    renderEnRuta(
      <RequiereRol tipo="profesional">{contenido}</RequiereRol>,
      '/panel/hoy',
      sesionFalsa(ADMIN),
    );
    expect(screen.getByTestId('destino').textContent).toBe('destino:/admin');
    expect(contenido).not.toHaveBeenCalled();
  });

  it('rol correcto → renderiza el contenido con el rol', () => {
    const contenido = vi.fn((rol: { profesionalId: string }) => (
      <p>{`panel de ${rol.profesionalId}`}</p>
    ));
    renderEnRuta(
      <RequiereRol tipo="profesional">{contenido}</RequiereRol>,
      '/panel/hoy',
      sesionFalsa(PROFESIONAL),
    );
    expect(screen.getByText('panel de prof-1')).toBeTruthy();
    expect(contenido).toHaveBeenCalledWith({ tipo: 'profesional', profesionalId: 'prof-1' });
  });

  it('admin en ruta de admin → renderiza el contenido', () => {
    renderEnRuta(
      <RequiereRol tipo="admin">{() => <p>admin</p>}</RequiereRol>,
      '/admin',
      sesionFalsa(ADMIN),
    );
    expect(screen.getByText('admin')).toBeTruthy();
  });
});

describe('Inicio (/inicio)', () => {
  it('sin sesión: "¿Sos paciente?" y "Soy profesional: ingresar", título neutro', () => {
    renderEnRuta(<Inicio />, '/inicio', sesionFalsa({ estado: 'sin-sesion' }));
    expect(screen.getByRole('heading', { level: 1, name: '¿Sos paciente?' })).toBeTruthy();
    expect(screen.getByText('Abrí el link que te mandó tu profesional.')).toBeTruthy();
    const link = screen.getByRole('link', { name: 'Soy profesional: ingresar' });
    expect(link.getAttribute('href')).toBe('/ingresar');
    expect(screen.queryByRole('alert')).toBeNull();
    expect(document.title).toBe('TURNAPP');
  });

  it('nunca muestra la landing', () => {
    renderEnRuta(<Inicio />, '/inicio', sesionFalsa({ estado: 'sin-sesion' }));
    expect(screen.queryByText(/piloto automático/)).toBeNull();
  });

  it('cargando: "Abriendo TURNAPP"', () => {
    renderEnRuta(<Inicio />, '/inicio', sesionFalsa({ estado: 'cargando' }));
    expect(screen.getByRole('heading', { name: 'Abriendo TURNAPP' })).toBeTruthy();
    expect(screen.getByRole('status')).toBeTruthy();
    expect(document.title).toBe('TURNAPP');
  });

  it('error (sesión sin rol legible): ErrorCuenta, sin la guía de paciente ni la landing', () => {
    renderEnRuta(<Inicio />, '/inicio', sesionFalsa({ estado: 'error' }));
    expect(
      screen.getByRole('heading', { level: 1, name: 'No pudimos abrir tu cuenta' }),
    ).toBeTruthy();
    expect(screen.getByRole('alert').textContent).toBe(
      'Puede que no haya internet. Probá de nuevo en un rato.',
    );
    const link = screen.getByRole('link', { name: 'Volver a intentar' });
    expect(link.getAttribute('href')).toBe('/inicio');
    expect(screen.queryByRole('heading', { name: '¿Sos paciente?' })).toBeNull();
    expect(screen.queryByRole('link', { name: 'Soy profesional: ingresar' })).toBeNull();
    expect(document.title).toBe('TURNAPP');
  });

  it('profesional → /panel/hoy', () => {
    renderEnRuta(<Inicio />, '/inicio', sesionFalsa(PROFESIONAL));
    expect(screen.getByTestId('destino').textContent).toBe('destino:/panel/hoy');
  });

  it('admin → /admin', () => {
    renderEnRuta(<Inicio />, '/inicio', sesionFalsa(ADMIN));
    expect(screen.getByTestId('destino').textContent).toBe('destino:/admin');
  });

  it('con ?fuente=pwa (start_url del manifest) también despacha por rol', () => {
    renderEnRuta(<Inicio />, '/inicio', sesionFalsa(PROFESIONAL), '/inicio?fuente=pwa');
    expect(screen.getByTestId('destino').textContent).toBe('destino:/panel/hoy');
  });
});
