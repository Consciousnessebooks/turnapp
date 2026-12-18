// @vitest-environment jsdom
import { useRef, useState } from 'react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, fireEvent, render, screen, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { Modal } from './Modal';

afterEach(() => {
  cleanup();
  document.body.style.overflow = '';
});

function Demo({
  onClose = () => undefined,
  closeOnOverlay,
  conFoco = false,
}: {
  onClose?: () => void;
  closeOnOverlay?: boolean;
  conFoco?: boolean;
}) {
  const [abierto, setAbierto] = useState(false);
  const inicial = useRef<HTMLInputElement>(null);
  const cerrar = () => {
    onClose();
    setAbierto(false);
  };
  return (
    <>
      <button
        type="button"
        onClick={() => {
          setAbierto(true);
        }}
      >
        Abrir
      </button>
      {abierto ? (
        <Modal
          title="Confirmar turno"
          description="Texto de apoyo"
          onClose={cerrar}
          closeOnOverlay={closeOnOverlay}
          initialFocusRef={conFoco ? inicial : undefined}
        >
          <input aria-label="Nombre" />
          <input aria-label="Nota" ref={inicial} />
          <button type="button">Aceptar</button>
        </Modal>
      ) : null}
    </>
  );
}

async function abrir(props: Parameters<typeof Demo>[0] = {}) {
  const usuario = userEvent.setup();
  render(<Demo {...props} />);
  const disparador = screen.getByRole('button', { name: 'Abrir' });
  await usuario.click(disparador);
  return { usuario, disparador, dialogo: screen.getByRole('dialog') };
}

function Pila({ abiertos }: { abiertos: readonly string[] }) {
  return (
    <>
      {abiertos.includes('Abajo') ? <Modal title="Abajo" onClose={() => undefined} /> : null}
      {abiertos.includes('Arriba') ? <Modal title="Arriba" onClose={() => undefined} /> : null}
    </>
  );
}

describe('Modal', () => {
  it('tiene role dialog, aria-modal y nombre y descripción accesibles', async () => {
    const { dialogo } = await abrir();
    expect(dialogo.getAttribute('aria-modal')).toBe('true');
    const titulo = document.getElementById(dialogo.getAttribute('aria-labelledby') ?? '');
    expect(titulo?.textContent).toBe('Confirmar turno');
    expect(titulo?.tagName).toBe('H2');
    const desc = document.getElementById(dialogo.getAttribute('aria-describedby') ?? '');
    expect(desc?.textContent).toBe('Texto de apoyo');
    expect(screen.getByRole('dialog', { name: 'Confirmar turno' })).toBe(dialogo);
  });

  it('se monta por portal en document.body', async () => {
    const { dialogo } = await abrir();
    expect(dialogo.parentElement?.parentElement).toBe(document.body);
  });

  it('sin descripción no pone aria-describedby', () => {
    render(
      <Modal title="T" onClose={() => undefined}>
        <p>x</p>
      </Modal>,
    );
    expect(screen.getByRole('dialog').hasAttribute('aria-describedby')).toBe(false);
  });

  it('el foco inicial va al primer enfocable ("Cerrar")', async () => {
    await abrir();
    expect(document.activeElement).toBe(screen.getByRole('button', { name: 'Cerrar' }));
  });

  it('respeta initialFocusRef', async () => {
    await abrir({ conFoco: true });
    expect(document.activeElement).toBe(screen.getByLabelText('Nota'));
  });

  it('con solo el título, el foco va a "Cerrar"', () => {
    render(<Modal title="Solo texto" onClose={() => undefined} />);
    expect(document.activeElement).toBe(screen.getByRole('button', { name: 'Cerrar' }));
  });

  it('Tab y Shift+Tab quedan atrapados y son circulares', async () => {
    const { usuario } = await abrir();
    const cerrar = screen.getByRole('button', { name: 'Cerrar' });
    const aceptar = screen.getByRole('button', { name: 'Aceptar' });
    await usuario.tab();
    expect(document.activeElement).toBe(screen.getByLabelText('Nombre'));
    await usuario.tab();
    await usuario.tab();
    expect(document.activeElement).toBe(aceptar);
    await usuario.tab();
    expect(document.activeElement).toBe(cerrar);
    await usuario.tab({ shift: true });
    expect(document.activeElement).toBe(aceptar);
    await usuario.tab({ shift: true });
    expect(document.activeElement).toBe(screen.getByLabelText('Nota'));
  });

  it('si el foco se escapó, Tab lo devuelve adentro', async () => {
    const { usuario, disparador } = await abrir();
    disparador.focus();
    await usuario.tab();
    expect(screen.getByRole('dialog').contains(document.activeElement)).toBe(true);
  });

  it('Escape cierra y devuelve el foco al disparador', async () => {
    const onClose = vi.fn();
    const { usuario, disparador } = await abrir({ onClose });
    await usuario.keyboard('{Escape}');
    expect(onClose).toHaveBeenCalledTimes(1);
    expect(screen.queryByRole('dialog')).toBeNull();
    expect(document.activeElement).toBe(disparador);
  });

  it('el botón "Cerrar" cierra', async () => {
    const onClose = vi.fn();
    const { usuario } = await abrir({ onClose });
    await usuario.click(screen.getByRole('button', { name: 'Cerrar' }));
    expect(onClose).toHaveBeenCalledTimes(1);
  });

  it('tocar el fondo cierra; tocar dentro del panel no', async () => {
    const onClose = vi.fn();
    const { dialogo } = await abrir({ onClose });
    fireEvent.mouseDown(screen.getByLabelText('Nombre'));
    fireEvent.mouseDown(dialogo);
    expect(onClose).not.toHaveBeenCalled();
    const overlay = dialogo.parentElement;
    if (!overlay) throw new Error('sin overlay');
    fireEvent.mouseDown(overlay);
    expect(onClose).toHaveBeenCalledTimes(1);
  });

  it('con closeOnOverlay={false} tocar el fondo no cierra', async () => {
    const onClose = vi.fn();
    const { dialogo } = await abrir({ onClose, closeOnOverlay: false });
    const overlay = dialogo.parentElement;
    if (!overlay) throw new Error('sin overlay');
    fireEvent.mouseDown(overlay);
    expect(onClose).not.toHaveBeenCalled();
    expect(screen.getByRole('dialog')).toBe(dialogo);
  });

  it('bloquea el scroll del body y lo restaura al cerrar', async () => {
    document.body.style.overflow = 'scroll';
    const { usuario } = await abrir();
    expect(document.body.style.overflow).toBe('hidden');
    await usuario.keyboard('{Escape}');
    expect(document.body.style.overflow).toBe('scroll');
  });

  it('con dos modales apilados, Escape cierra solo el de arriba', async () => {
    const usuario = userEvent.setup();
    const cerrarAbajo = vi.fn();
    const cerrarArriba = vi.fn();
    render(
      <>
        <Modal title="Abajo" onClose={cerrarAbajo} />
        <Modal title="Arriba" onClose={cerrarArriba} />
      </>,
    );
    await usuario.keyboard('{Escape}');
    expect(cerrarArriba).toHaveBeenCalledTimes(1);
    expect(cerrarAbajo).not.toHaveBeenCalled();
  });

  it.each([
    ['el primero que se abrió', 'Abajo', 'Arriba'],
    ['el último que se abrió', 'Arriba', 'Abajo'],
  ] as const)(
    'con dos modales, cerrando primero %s, el scroll vuelve recién al cerrar el otro',
    (_caso, primero, segundo) => {
      document.body.style.overflow = 'auto';
      const { rerender } = render(<Pila abiertos={['Abajo']} />);
      expect(document.body.style.overflow).toBe('hidden');
      rerender(<Pila abiertos={['Abajo', 'Arriba']} />);
      expect(document.body.style.overflow).toBe('hidden');
      rerender(<Pila abiertos={[segundo]} />);
      expect(screen.queryByRole('dialog', { name: primero })).toBeNull();
      expect(document.body.style.overflow).toBe('hidden');
      rerender(<Pila abiertos={[]} />);
      expect(document.body.style.overflow).toBe('auto');
    },
  );

  describe('inert en el resto de la página', () => {
    const fondoDe = (nombre: string) => {
      const fondo = screen.getByRole('dialog', { name: nombre }).parentElement;
      if (!fondo) throw new Error('sin fondo');
      return fondo;
    };
    const inertes = () =>
      Array.from(document.body.children).filter((el) => el.hasAttribute('inert'));

    it('mientras está abierto, la app queda inert y el diálogo no; al cerrar se quita', async () => {
      const { usuario, disparador } = await abrir();
      const app = disparador.closest('body > *');
      if (!app) throw new Error('sin raíz');
      expect(app.hasAttribute('inert')).toBe(true);
      expect(fondoDe('Confirmar turno').hasAttribute('inert')).toBe(false);
      expect(screen.getByRole('dialog').closest('[inert]')).toBeNull();
      await usuario.keyboard('{Escape}');
      expect(app.hasAttribute('inert')).toBe(false);
      expect(inertes()).toEqual([]);
    });

    it('otros hijos de body (por ejemplo, otra región montada por portal) también quedan inert', async () => {
      const region = document.createElement('div');
      document.body.appendChild(region);
      try {
        const { usuario } = await abrir();
        expect(region.hasAttribute('inert')).toBe(true);
        await usuario.keyboard('{Escape}');
        expect(region.hasAttribute('inert')).toBe(false);
      } finally {
        region.remove();
      }
    });

    it('al cerrar, el foco vuelve al disparador recién cuando ya no está dentro de algo inert', async () => {
      const { usuario, disparador } = await abrir();
      const enfocar = vi.spyOn(HTMLElement.prototype, 'focus');
      let inertAlEnfocar: boolean | null = null;
      enfocar.mockImplementation(function (this: HTMLElement) {
        if (this === disparador) inertAlEnfocar = this.closest('[inert]') !== null;
      });
      await usuario.keyboard('{Escape}');
      expect(inertAlEnfocar).toBe(false);
      enfocar.mockRestore();
      // Y de verdad termina en el disparador.
      await usuario.click(disparador);
      await usuario.keyboard('{Escape}');
      expect(document.activeElement).toBe(disparador);
    });

    it.each([
      ['el de abajo', 'Abajo', 'Arriba'],
      ['el de arriba', 'Arriba', 'Abajo'],
    ] as const)(
      'apilados (abiertos de a uno), cerrando primero %s: inert se quita recién al cerrar el último',
      (_caso, primero, segundo) => {
        const { container, rerender } = render(<Pila abiertos={['Abajo']} />);
        const app = container;
        expect(app.hasAttribute('inert')).toBe(true);
        expect(fondoDe('Abajo').hasAttribute('inert')).toBe(false);

        rerender(<Pila abiertos={['Abajo', 'Arriba']} />);
        // El de arriba vuelve inert también al de abajo; el suyo no.
        expect(app.hasAttribute('inert')).toBe(true);
        expect(fondoDe('Abajo').hasAttribute('inert')).toBe(true);
        expect(fondoDe('Arriba').hasAttribute('inert')).toBe(false);

        rerender(<Pila abiertos={[segundo]} />);
        expect(screen.queryByRole('dialog', { name: primero })).toBeNull();
        expect(app.hasAttribute('inert')).toBe(true);
        expect(fondoDe(segundo).hasAttribute('inert')).toBe(false);

        rerender(<Pila abiertos={[]} />);
        expect(inertes()).toEqual([]);
      },
    );

    it('dos modales montados en el mismo commit: el de arriba no queda inert', () => {
      const { container, rerender } = render(<Pila abiertos={['Abajo', 'Arriba']} />);
      expect(container.hasAttribute('inert')).toBe(true);
      expect(fondoDe('Abajo').hasAttribute('inert')).toBe(true);
      expect(fondoDe('Arriba').hasAttribute('inert')).toBe(false);
      expect(screen.getByRole('dialog', { name: 'Arriba' }).closest('[inert]')).toBeNull();
      rerender(<Pila abiertos={['Abajo']} />);
      expect(fondoDe('Abajo').hasAttribute('inert')).toBe(false);
      expect(container.hasAttribute('inert')).toBe(true);
      rerender(<Pila abiertos={[]} />);
      expect(inertes()).toEqual([]);
    });

    it('un hijo de body que ya era inert por otra razón sigue inert al cerrar', async () => {
      const ajeno = document.createElement('div');
      ajeno.setAttribute('inert', '');
      document.body.appendChild(ajeno);
      try {
        const { usuario, disparador } = await abrir();
        await usuario.keyboard('{Escape}');
        expect(ajeno.hasAttribute('inert')).toBe(true);
        expect(disparador.closest('[inert]')).toBeNull();
      } finally {
        ajeno.remove();
      }
    });

    it('un hijo de body con data-sin-inerte (región de anuncios) nunca queda inert', async () => {
      const anuncios = document.createElement('div');
      anuncios.setAttribute('data-sin-inerte', '');
      anuncios.setAttribute('role', 'status');
      document.body.appendChild(anuncios);
      const comun = document.createElement('div');
      document.body.appendChild(comun);
      try {
        const { usuario, disparador } = await abrir();
        expect(anuncios.hasAttribute('inert')).toBe(false);
        // Control: el resto sí queda inert.
        expect(comun.hasAttribute('inert')).toBe(true);
        expect(disparador.closest('[inert]')).not.toBeNull();
        await usuario.keyboard('{Escape}');
        expect(anuncios.hasAttribute('inert')).toBe(false);
        expect(comun.hasAttribute('inert')).toBe(false);
      } finally {
        anuncios.remove();
        comun.remove();
      }
    });

    it('cerrar el de abajo con el de arriba abierto: la app sigue inert y el de arriba usable', () => {
      const { container, rerender } = render(<Pila abiertos={['Abajo']} />);
      rerender(<Pila abiertos={['Abajo', 'Arriba']} />);
      rerender(<Pila abiertos={['Arriba']} />);
      expect(screen.queryByRole('dialog', { name: 'Abajo' })).toBeNull();
      expect(container.hasAttribute('inert')).toBe(true);
      const arriba = screen.getByRole('dialog', { name: 'Arriba' });
      expect(arriba.closest('[inert]')).toBeNull();
      expect(inertes()).toEqual([container]);
      const cerrar = within(arriba).getByRole('button', { name: 'Cerrar' });
      cerrar.focus();
      expect(document.activeElement).toBe(cerrar);
      rerender(<Pila abiertos={[]} />);
      expect(container.hasAttribute('inert')).toBe(false);
      expect(inertes()).toEqual([]);
    });

    it('abrir y cerrar muchas veces no deja inert colgado', () => {
      const { container, rerender } = render(<Pila abiertos={[]} />);
      for (let i = 0; i < 5; i++) {
        rerender(<Pila abiertos={['Abajo']} />);
        rerender(<Pila abiertos={['Abajo', 'Arriba']} />);
        rerender(<Pila abiertos={['Arriba']} />);
        rerender(<Pila abiertos={[]} />);
      }
      expect(container.hasAttribute('inert')).toBe(false);
      expect(inertes()).toEqual([]);
    });
  });
});
