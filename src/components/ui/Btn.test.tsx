// @vitest-environment jsdom
import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { Plus } from 'lucide-react';
import { Btn, type BtnVariant } from './Btn';
import styles from './Btn.module.css';

afterEach(cleanup);

describe('Btn', () => {
  it('es type="button" por defecto (no envía formularios sin querer)', async () => {
    const usuario = userEvent.setup();
    const enviar = vi.fn();
    render(
      <form
        onSubmit={(e) => {
          e.preventDefault();
          enviar();
        }}
      >
        <Btn>Guardar</Btn>
      </form>,
    );
    const boton = screen.getByRole('button', { name: 'Guardar' });
    expect(boton.getAttribute('type')).toBe('button');
    await usuario.click(boton);
    expect(enviar).not.toHaveBeenCalled();
  });

  it('acepta type="submit"', () => {
    render(<Btn type="submit">Enviar</Btn>);
    expect(screen.getByRole('button', { name: 'Enviar' }).getAttribute('type')).toBe('submit');
  });

  it.each<BtnVariant>(['primary', 'danger', 'ghost', 'accent'])(
    'la variante %s aplica una clase distinta',
    (variante) => {
      render(<Btn variant={variante}>{variante}</Btn>);
      const clases = screen.getByRole('button').className.split(' ');
      render(<Btn variant={variante === 'primary' ? 'ghost' : 'primary'}>otro</Btn>);
      const otras = screen.getByRole('button', { name: 'otro' }).className.split(' ');
      expect(clases).not.toEqual(otras);
    },
  );

  it('primary es la variante por defecto', () => {
    render(
      <>
        <Btn>a</Btn>
        <Btn variant="primary">b</Btn>
      </>,
    );
    expect(screen.getByRole('button', { name: 'a' }).className).toBe(
      screen.getByRole('button', { name: 'b' }).className,
    );
  });

  it('respeta style y className (bug §4.9) y pasa aria-*', () => {
    render(
      <Btn style={{ marginTop: '7px' }} className="extra" aria-describedby="ayuda">
        X
      </Btn>,
    );
    const boton = screen.getByRole('button', { name: 'X' });
    expect(boton.style.marginTop).toBe('7px');
    expect(boton.classList.contains('extra')).toBe(true);
    expect(boton.getAttribute('aria-describedby')).toBe('ayuda');
  });

  it('full y small agregan clases', () => {
    render(
      <>
        <Btn>base</Btn>
        <Btn full small>
          mod
        </Btn>
      </>,
    );
    const base = screen.getByRole('button', { name: 'base' }).classList.length;
    expect(screen.getByRole('button', { name: 'mod' }).classList.length).toBe(base + 2);
  });

  it('portal agrega su clase', () => {
    render(
      <>
        <Btn>base</Btn>
        <Btn portal>portal</Btn>
      </>,
    );
    const base = screen.getByRole('button', { name: 'base' });
    const portal = screen.getByRole('button', { name: 'portal' });
    expect(base.className).not.toMatch(/portal/);
    expect(portal.className).toMatch(/portal/);
    expect(portal.classList.length).toBe(base.classList.length + 1);
  });

  it('disabled no dispara onClick', async () => {
    const usuario = userEvent.setup();
    const onClick = vi.fn();
    render(
      <Btn disabled onClick={onClick}>
        Bloqueado
      </Btn>,
    );
    const boton = screen.getByRole('button', { name: 'Bloqueado' });
    expect((boton as HTMLButtonElement).disabled).toBe(true);
    await usuario.click(boton);
    expect(onClick).not.toHaveBeenCalled();
  });

  it('los íconos son decorativos y no cambian el nombre accesible', () => {
    render(
      <Btn icon={<Plus />} iconEnd={<Plus />}>
        Agregar
      </Btn>,
    );
    const boton = screen.getByRole('button', { name: 'Agregar' });
    const envolturas = boton.querySelectorAll('span[aria-hidden="true"]');
    expect(envolturas).toHaveLength(2);
  });

  describe('motivo', () => {
    const motivoDe = (boton: HTMLElement) =>
      (boton.getAttribute('aria-describedby') ?? '')
        .split(' ')
        .filter(Boolean)
        .map((id) => document.getElementById(id)?.textContent);

    it('con disabled se muestra debajo y describe al botón', () => {
      const { container } = render(
        <Btn disabled motivo="Faltan menos de 24 horas para el turno.">
          Cancelar turno
        </Btn>,
      );
      const boton = screen.getByRole('button', { name: 'Cancelar turno' });
      expect(screen.getByText('Faltan menos de 24 horas para el turno.')).toBeTruthy();
      expect(motivoDe(boton)).toEqual(['Faltan menos de 24 horas para el turno.']);
      // Debajo del botón, fuera de él: no cambia el nombre accesible.
      expect(boton.nextElementSibling?.textContent).toBe('Faltan menos de 24 horas para el turno.');
      expect(boton.textContent).toBe('Cancelar turno');
      expect(container.querySelectorAll('[id]')).toHaveLength(1);
    });

    it('en una fila flex, botón y motivo van juntos en un contenedor en columna (conMotivo)', () => {
      render(
        <div data-testid="fila" style={{ display: 'flex', flexDirection: 'row' }}>
          <Btn>Antes</Btn>
          <Btn disabled motivo="Ya pasó el turno.">
            Mover
          </Btn>
          <Btn>Después</Btn>
        </div>,
      );
      const fila = screen.getByTestId('fila');
      const boton = screen.getByRole('button', { name: 'Mover' });
      const motivo = screen.getByText('Ya pasó el turno.');
      const contenedor = boton.parentElement;
      if (!contenedor) throw new Error('sin contenedor');
      // La fila ve 3 hijos: el motivo no es un ítem suelto de la fila (no queda al costado).
      expect(fila.children).toHaveLength(3);
      expect(contenedor.parentElement).toBe(fila);
      expect(fila.children[1]).toBe(contenedor);
      expect(contenedor.tagName).toBe('SPAN');
      expect(contenedor.classList.contains(styles.conMotivo ?? '')).toBe(true);
      expect(contenedor.classList.contains(styles.conMotivoFull ?? '')).toBe(false);
      expect([...contenedor.children]).toEqual([boton, motivo]);
      expect(motivo.classList.contains(styles.motivo ?? '')).toBe(true);
      expect(styles.conMotivo).toBeTruthy();
    });

    it('con full, el contenedor lleva además conMotivoFull', () => {
      render(
        <Btn full disabled motivo="Sin cupo.">
          Reservar
        </Btn>,
      );
      const contenedor = screen.getByRole('button', { name: 'Reservar' }).parentElement;
      expect(contenedor?.classList.contains(styles.conMotivo ?? '')).toBe(true);
      expect(contenedor?.classList.contains(styles.conMotivoFull ?? '')).toBe(true);
      expect(styles.conMotivoFull).toBeTruthy();
    });

    it('sin motivo visible (habilitado), no hay contenedor: el botón es hijo directo', () => {
      render(
        <div data-testid="fila">
          <Btn motivo="No se ve">Habilitado</Btn>
        </div>,
      );
      expect(screen.getByRole('button').parentElement).toBe(screen.getByTestId('fila'));
    });

    it('sin disabled no se muestra ni describe al botón', () => {
      render(<Btn motivo="No se ve">Habilitado</Btn>);
      const boton = screen.getByRole('button', { name: 'Habilitado' });
      expect(screen.queryByText('No se ve')).toBeNull();
      expect(boton.hasAttribute('aria-describedby')).toBe(false);
    });

    it('con disabled={false} explícito tampoco', () => {
      render(
        <Btn disabled={false} motivo="No se ve">
          Habilitado
        </Btn>,
      );
      expect(screen.queryByText('No se ve')).toBeNull();
      expect(screen.getByRole('button').hasAttribute('aria-describedby')).toBe(false);
    });

    it('con un motivo vacío no agrega nada', () => {
      render(
        <Btn disabled motivo="">
          Vacío
        </Btn>,
      );
      expect(screen.getByRole('button').hasAttribute('aria-describedby')).toBe(false);
      expect(screen.getByRole('button').nextElementSibling).toBeNull();
    });

    it('combina aria-describedby propio con el del motivo, el propio primero', () => {
      render(
        <>
          <p id="ayuda">Ayuda general</p>
          <Btn disabled motivo="Ya pasó el turno." aria-describedby="ayuda">
            Mover
          </Btn>
        </>,
      );
      const boton = screen.getByRole('button', { name: 'Mover' });
      expect(motivoDe(boton)).toEqual(['Ayuda general', 'Ya pasó el turno.']);
    });

    it('sin motivo, el aria-describedby propio se respeta tal cual', () => {
      render(
        <Btn disabled aria-describedby="ayuda">
          Sin motivo
        </Btn>,
      );
      expect(screen.getByRole('button').getAttribute('aria-describedby')).toBe('ayuda');
    });

    it('dos botones con motivo tienen ids distintos', () => {
      render(
        <>
          <Btn disabled motivo="Uno">
            A
          </Btn>
          <Btn disabled motivo="Dos">
            B
          </Btn>
        </>,
      );
      expect(motivoDe(screen.getByRole('button', { name: 'A' }))).toEqual(['Uno']);
      expect(motivoDe(screen.getByRole('button', { name: 'B' }))).toEqual(['Dos']);
    });

    it('el motivo del portal lleva su propia clase (texto de 16 px)', () => {
      render(
        <>
          <Btn disabled motivo="Panel">
            P
          </Btn>
          <Btn portal disabled motivo="Portal">
            Q
          </Btn>
        </>,
      );
      const delPanel = screen.getByText('Panel');
      const delPortal = screen.getByText('Portal');
      expect(delPortal.classList.length).toBe(delPanel.classList.length + 1);
    });

    it('en el portal, deshabilitado sin motivo escribe un error en la consola (desarrollo)', () => {
      const error = vi.spyOn(console, 'error').mockImplementation(() => undefined);
      render(
        <Btn portal disabled>
          Cancelar
        </Btn>,
      );
      expect(error).toHaveBeenCalled();
      expect(String(error.mock.calls[0]?.[0])).toMatch(/portal.*motivo/);
    });

    it.each([
      ['en el portal con motivo', { portal: true, disabled: true, motivo: 'Por esto' }],
      ['en el portal habilitado', { portal: true }],
      ['en el panel deshabilitado sin motivo', { disabled: true }],
    ] as const)('%s no escribe nada en la consola', (_caso, props) => {
      const error = vi.spyOn(console, 'error');
      render(<Btn {...props}>X</Btn>);
      expect(error).not.toHaveBeenCalled();
    });
  });
});
