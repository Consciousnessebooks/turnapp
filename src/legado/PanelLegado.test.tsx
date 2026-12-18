// @vitest-environment jsdom
import { afterEach, beforeEach, describe, expect, it, vi, type MockInstance } from 'vitest';
import { cleanup, fireEvent, render, screen, within } from '@testing-library/react';
import PanelLegado from './PanelLegado';

// PanelLegado.jsx está fuera de ESLint y del typecheck (N-13, N-15): este test es lo único que
// detecta un identificador sin importar (un ícono de lucide, por ejemplo). Recorre todas las
// pestañas del admin y falla si React reporta cualquier error al dibujar.

let errores: MockInstance<typeof console.error>;

beforeEach(() => {
  errores = vi.spyOn(console, 'error').mockImplementation(() => undefined);
});

afterEach(() => {
  cleanup();
});

function pestaña(nombre: string): HTMLElement {
  const barra = screen.getByText('Dashboard').closest('div');
  if (!barra) throw new Error('no se encontró la barra de pestañas');
  return within(barra).getByRole('button', { name: nombre });
}

describe('PanelLegado (admin del prototipo)', () => {
  it('se dibuja y recorre Dashboard, Profesionales y Plataforma sin errores', () => {
    const onSalir = vi.fn(() => Promise.resolve());
    render(<PanelLegado onSalir={onSalir} />);

    expect(screen.getByRole('heading', { name: 'Resumen' })).toBeTruthy();

    fireEvent.click(pestaña('Profesionales'));
    expect(screen.getByRole('heading', { name: 'Profesionales' })).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: /Crear cuenta/ }));
    expect(screen.getByRole('status').textContent).toBe('Cuenta creada (demo)');

    fireEvent.click(pestaña('Plataforma'));
    expect(screen.getByRole('heading', { name: 'Plataforma' })).toBeTruthy();
    expect(screen.getByText('MercadoPago')).toBeTruthy();

    fireEvent.click(pestaña('Dashboard'));
    expect(screen.getByRole('heading', { name: 'Resumen' })).toBeTruthy();

    fireEvent.click(screen.getByRole('button', { name: /Salir/ }));
    expect(onSalir).toHaveBeenCalledTimes(1);

    expect(errores).not.toHaveBeenCalled();
  });
});
