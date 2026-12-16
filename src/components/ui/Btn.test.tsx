// @vitest-environment jsdom
import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { Plus } from 'lucide-react';
import { Btn, type BtnVariant } from './Btn';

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
});
