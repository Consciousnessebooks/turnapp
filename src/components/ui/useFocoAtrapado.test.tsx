// @vitest-environment jsdom
import { afterEach, describe, expect, it } from 'vitest';
import { cleanup, render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { enfocables } from './useFocoAtrapado';
import { Modal } from './Modal';

afterEach(() => {
  cleanup();
  document.body.innerHTML = '';
});

function contenedor(html: string): HTMLElement {
  const div = document.createElement('div');
  div.innerHTML = html;
  document.body.appendChild(div);
  return div;
}

const nombres = (lista: HTMLElement[]) => lista.map((el) => el.id);

describe('enfocables', () => {
  it('devuelve los enfocables en orden de documento', () => {
    const c = contenedor(`
      <button id="a">a</button>
      <a id="b" href="/x">b</a>
      <input id="c" />
      <select id="d"></select>
      <textarea id="e"></textarea>
      <div id="f" tabindex="0">f</div>
      <a id="sin-href">no</a>
      <div id="menos-uno" tabindex="-1">no</div>
      <input id="oculto" type="hidden" />
      <button id="deshabilitado" disabled>no</button>
    `);
    expect(nombres(enfocables(c))).toEqual(['a', 'b', 'c', 'd', 'e', 'f']);
  });

  it.each([
    ['display:none en el propio elemento', '<button id="z" style="display:none">z</button>'],
    ['display:none en un ancestro', '<div style="display:none"><button id="z">z</button></div>'],
    ['visibility:hidden', '<button id="z" style="visibility:hidden">z</button>'],
    ['dentro de [hidden]', '<div hidden><button id="z">z</button></div>'],
    ['dentro de [inert]', '<div inert><button id="z">z</button></div>'],
    ['con [inert] propio', '<button id="z" inert>z</button>'],
    ['dentro de aria-hidden', '<div aria-hidden="true"><button id="z">z</button></div>'],
  ])('descarta un enfocable final %s', (_caso, html) => {
    const c = contenedor(`<button id="a">a</button><button id="b">b</button>${html}`);
    expect(nombres(enfocables(c))).toEqual(['a', 'b']);
  });
});

describe('Modal con un enfocable final oculto', () => {
  // React 18 no conoce `inert` como booleano: se pone por ref, como lo haría el código real.
  const ponerInert = (el: HTMLDivElement | null) => el?.setAttribute('inert', '');

  it.each([
    ['display:none', { style: { display: 'none' } }],
    ['hidden', { hidden: true }],
    ['inert', { ref: ponerInert }],
    ['aria-hidden', { 'aria-hidden': true }],
  ] as const)('Tab desde el último visible vuelve al primero (%s)', async (_caso, props) => {
    const usuario = userEvent.setup();
    render(
      <Modal title="Con oculto" onClose={() => undefined}>
        <button type="button">Aceptar</button>
        <div {...props}>
          <button type="button">Oculto</button>
        </div>
      </Modal>,
    );
    const cerrar = screen.getByRole('button', { name: 'Cerrar' });
    const aceptar = screen.getByRole('button', { name: 'Aceptar' });
    expect(document.activeElement).toBe(cerrar);
    await usuario.tab();
    expect(document.activeElement).toBe(aceptar);
    await usuario.tab();
    expect(document.activeElement).toBe(cerrar);
    await usuario.tab({ shift: true });
    expect(document.activeElement).toBe(aceptar);
  });
});
