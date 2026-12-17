// @vitest-environment jsdom
import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, screen } from '@testing-library/react';
import { renderEnRuta, sesionFalsa } from '../../test/renderConSesion';
import { MENSAJE_QUIERO_USAR } from '../../lib/contacto';
import { Landing } from './Landing';

afterEach(() => {
  cleanup();
  vi.unstubAllEnvs();
  document.title = '';
});

function montar() {
  return renderEnRuta(<Landing />, '/', sesionFalsa({ estado: 'sin-sesion' }));
}

describe('Landing (§4.3)', () => {
  it('h1 con la propuesta y título de la pestaña', () => {
    montar();
    expect(screen.getByRole('heading', { level: 1 }).textContent).toContain('Tu agenda clínica');
    expect(document.title).toBe('TURNAPP — Tu agenda clínica en piloto automático');
  });

  it('sin "Ver demo", "Admin" ni "Super Admin"', () => {
    montar();
    for (const nombre of [/ver demo/i, /demo/i, /admin/i, /super admin/i]) {
      expect(screen.queryByRole('button', { name: nombre })).toBeNull();
      expect(screen.queryByRole('link', { name: nombre })).toBeNull();
    }
    expect(document.body.textContent).not.toMatch(/demo|admin/i);
  });

  it('dos links "Ingresar" a /ingresar', () => {
    montar();
    const links = screen.getAllByRole('link', { name: 'Ingresar' });
    expect(links).toHaveLength(2);
    for (const link of links) expect(link.getAttribute('href')).toBe('/ingresar');
  });

  it('pie con Términos y Privacidad', () => {
    montar();
    expect(screen.getByRole('link', { name: 'Términos' }).getAttribute('href')).toBe(
      '/legal/terminos',
    );
    expect(screen.getByRole('link', { name: 'Privacidad' }).getAttribute('href')).toBe(
      '/legal/privacidad',
    );
  });

  it('las 6 funciones en una lista con nombre', () => {
    montar();
    const lista = screen.getByRole('list', { name: 'Qué hace TURNAPP' });
    expect(lista.querySelectorAll('li')).toHaveLength(6);
  });

  it.each([
    ['sin variable', undefined],
    ['vacía', ''],
    ['inválida', 'escribinos'],
    ['número local con 0', '011 1234-5678'],
  ])('"Quiero usar TURNAPP" no aparece con VITE_CONTACTO_WHATSAPP %s', (_caso, valor) => {
    if (valor !== undefined) vi.stubEnv('VITE_CONTACTO_WHATSAPP', valor);
    else vi.stubEnv('VITE_CONTACTO_WHATSAPP', undefined);
    montar();
    expect(screen.queryByRole('link', { name: 'Quiero usar TURNAPP' })).toBeNull();
  });

  it('"Quiero usar TURNAPP" aparece con un número válido y abre WhatsApp aparte', () => {
    vi.stubEnv('VITE_CONTACTO_WHATSAPP', '+54 9 11 1234-5678');
    montar();
    const link = screen.getByRole('link', { name: 'Quiero usar TURNAPP' });
    expect(link.getAttribute('href')).toBe(
      `https://wa.me/5491112345678?text=${encodeURIComponent(MENSAJE_QUIERO_USAR)}`,
    );
    expect(link.getAttribute('target')).toBe('_blank');
    expect(link.getAttribute('rel')).toContain('noopener');
    expect(link.getAttribute('rel')).toContain('noreferrer');
  });
});
