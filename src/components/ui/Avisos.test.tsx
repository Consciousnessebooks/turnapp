// @vitest-environment jsdom
import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { Toast } from './Toast';
import { PushPill } from './PushPill';

afterEach(cleanup);

describe('Toast', () => {
  it('la región role=status está montada aunque no haya mensaje', () => {
    const { rerender } = render(<Toast msg={null} />);
    const region = screen.getByRole('status');
    expect(region.getAttribute('aria-live')).toBe('polite');
    expect(region.getAttribute('aria-atomic')).toBe('true');
    expect(region.textContent).toBe('');

    rerender(<Toast msg="Turno guardado" />);
    // Es el mismo nodo: el lector de pantalla anuncia el cambio.
    expect(screen.getByRole('status')).toBe(region);
    expect(region.textContent).toBe('Turno guardado');

    rerender(<Toast msg="" />);
    expect(screen.getByRole('status')).toBe(region);
    expect(region.textContent).toBe('');
  });

  it.each(['success', 'info', 'error'] as const)('marca el tipo %s', (tipo) => {
    render(<Toast msg="Hola" type={tipo} />);
    expect(screen.getByText('Hola').getAttribute('data-tipo')).toBe(tipo);
  });

  it('error va en role="alert" y deja role="status" vacío', () => {
    render(<Toast msg="No se pudo guardar" type="error" />);
    expect(screen.getByRole('alert').textContent).toBe('No se pudo guardar');
    expect(screen.getByRole('status').textContent).toBe('');
  });

  it.each(['success', 'info'] as const)(
    '%s va en role="status" y deja role="alert" vacío',
    (tipo) => {
      render(<Toast msg="Turno guardado" type={tipo} />);
      expect(screen.getByRole('status').textContent).toBe('Turno guardado');
      expect(screen.getByRole('alert').textContent).toBe('');
    },
  );

  it('las dos regiones son las mismas al cambiar de tipo', () => {
    const { rerender } = render(<Toast msg={null} />);
    const estado = screen.getByRole('status');
    const alerta = screen.getByRole('alert');
    rerender(<Toast msg="Falló" type="error" />);
    expect(screen.getByRole('alert')).toBe(alerta);
    expect(alerta.textContent).toBe('Falló');
    rerender(<Toast msg="Listo" type="success" />);
    expect(screen.getByRole('status')).toBe(estado);
    expect(estado.textContent).toBe('Listo');
    expect(alerta.textContent).toBe('');
  });

  it('portal agrega su clase', () => {
    const { rerender } = render(<Toast msg="Hola" />);
    const sin = screen.getByText('Hola').className;
    rerender(<Toast msg="Hola" portal />);
    const con = screen.getByText('Hola').className;
    expect(con).not.toBe(sin);
    expect(con).toMatch(/portal/);
    expect(sin).not.toMatch(/portal/);
  });

  it('success es el tipo por defecto', () => {
    render(<Toast msg="Hola" />);
    expect(screen.getByText('Hola').getAttribute('data-tipo')).toBe('success');
  });
});

describe('PushPill', () => {
  const aviso = { title: 'Turno confirmado', body: 'Martes 2 de diciembre, 10:00' };

  it('la región role=status está montada aunque no haya aviso', () => {
    const { rerender } = render(<PushPill push={null} onDismiss={() => undefined} />);
    const region = screen.getByRole('status');
    expect(region.getAttribute('aria-live')).toBe('polite');
    expect(region.textContent).toBe('');
    expect(screen.queryByRole('button')).toBeNull();

    rerender(<PushPill push={aviso} onDismiss={() => undefined} />);
    expect(screen.getByRole('status')).toBe(region);
    expect(region.textContent).toContain('TURNAPP');
    expect(region.textContent).toContain(aviso.title);
    expect(region.textContent).toContain(aviso.body);
  });

  it('"Cerrar aviso" llama a onDismiss', async () => {
    const usuario = userEvent.setup();
    const onDismiss = vi.fn();
    render(<PushPill push={aviso} onDismiss={onDismiss} />);
    const cerrar = screen.getByRole('button', { name: 'Cerrar aviso' });
    expect(cerrar.getAttribute('type')).toBe('button');
    await usuario.click(cerrar);
    expect(onDismiss).toHaveBeenCalledTimes(1);
  });

  it('portal agrega su clase', () => {
    const { rerender } = render(<PushPill push={aviso} onDismiss={() => undefined} />);
    const pill = () => screen.getByText(aviso.title).closest('div')?.parentElement;
    const sin = pill()?.className ?? '';
    rerender(<PushPill push={aviso} onDismiss={() => undefined} portal />);
    const con = pill()?.className ?? '';
    expect(sin).not.toMatch(/portal/);
    expect(con).toMatch(/portal/);
  });

  it('la campana es decorativa', () => {
    render(<PushPill push={aviso} onDismiss={() => undefined} />);
    for (const svg of document.querySelectorAll('svg')) {
      expect(svg.closest('[aria-hidden="true"]')).not.toBeNull();
    }
  });
});
