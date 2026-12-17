// @vitest-environment jsdom
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { act, cleanup, render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { RouterProvider, createMemoryRouter, useLocation } from 'react-router';
import { SesionProvider } from '../../app/sesion/SesionProvider';
import type { ResultadoIngreso } from '../../app/sesion/contexto';
import { MSG_SIN_CONEXION } from '../../lib/supabase';
import { crearClienteFalso, diferida } from '../../test/clienteSupabaseFalso';
import { renderEnRuta, sesionFalsa } from '../../test/renderConSesion';
import { Ingresar } from './Ingresar';

afterEach(() => {
  cleanup();
  document.title = '';
});

beforeEach(() => {
  vi.spyOn(console, 'warn').mockImplementation(() => undefined);
});

function boton() {
  return screen.getByRole<HTMLButtonElement>('button', { name: /Ingresar|Verificando/ });
}

describe('Ingresar', () => {
  it('h1 "Ingresar", campos vacíos sin valores precargados, título de la pestaña', () => {
    renderEnRuta(<Ingresar />, '/ingresar', sesionFalsa({ estado: 'sin-sesion' }));
    expect(screen.getByRole('heading', { level: 1, name: 'Ingresar' })).toBeTruthy();
    const email = screen.getByLabelText<HTMLInputElement>('Email');
    const clave = screen.getByLabelText<HTMLInputElement>('Contraseña');
    expect(email.value).toBe('');
    expect(clave.value).toBe('');
    expect(email.defaultValue).toBe('');
    expect(clave.defaultValue).toBe('');
    expect(email.type).toBe('email');
    expect(clave.type).toBe('password');
    expect(email.autocomplete).toBe('username');
    expect(clave.autocomplete).toBe('current-password');
    expect(email.required && clave.required).toBe(true);
    expect(document.title).toBe('Ingresar · TURNAPP');
  });

  it('la región role="alert" está en el DOM y vacía al abrir (el CSS la oculta vacía)', () => {
    renderEnRuta(<Ingresar />, '/ingresar', sesionFalsa({ estado: 'sin-sesion' }));
    expect(screen.getByRole('alert').textContent).toBe('');
  });

  it('"Olvidé mi contraseña" lleva a /auth/nueva-clave y "Volver" a /', () => {
    renderEnRuta(<Ingresar />, '/ingresar', sesionFalsa({ estado: 'sin-sesion' }));
    expect(screen.getByRole('link', { name: 'Olvidé mi contraseña' }).getAttribute('href')).toBe(
      '/auth/nueva-clave',
    );
    expect(screen.getByRole('link', { name: 'Volver' }).getAttribute('href')).toBe('/');
  });

  it('envía el email sin espacios y la contraseña tal cual; muestra "Verificando..."', async () => {
    const usuario = userEvent.setup();
    const pendiente = diferida<ResultadoIngreso>();
    const limpiarAviso = vi.fn();
    const ingresar = vi.fn(() => pendiente.promesa);
    renderEnRuta(
      <Ingresar />,
      '/ingresar',
      sesionFalsa({ estado: 'sin-sesion' }, { ingresar, limpiarAviso }),
    );
    await usuario.type(screen.getByLabelText('Email'), '  ana@ejemplo.com ');
    await usuario.type(screen.getByLabelText('Contraseña'), ' clave con espacios ');
    await usuario.click(boton());

    expect(ingresar).toHaveBeenCalledWith('ana@ejemplo.com', ' clave con espacios ');
    expect(limpiarAviso).toHaveBeenCalled();
    expect(boton().textContent).toBe('Verificando...');
    expect(boton().disabled).toBe(true);

    // Un segundo envío mientras verifica no vuelve a llamar.
    await usuario.type(screen.getByLabelText('Contraseña'), '{Enter}');
    expect(ingresar).toHaveBeenCalledTimes(1);

    await act(async () => {
      pendiente.resolver({ ok: false, mensaje: 'Email o contraseña incorrectos.' });
      await pendiente.promesa;
    });
    expect(screen.getByRole('alert').textContent).toBe('Email o contraseña incorrectos.');
    expect(boton().textContent).toBe('Ingresar');
    expect(boton().disabled).toBe(false);
    // El email queda cargado (el navegador ya le saca los espacios a un input type="email").
    expect(screen.getByLabelText<HTMLInputElement>('Email').value).toBe('ana@ejemplo.com');
  });

  it('un reintento borra el error anterior mientras verifica', async () => {
    const usuario = userEvent.setup();
    const segundo = diferida<ResultadoIngreso>();
    const ingresar = vi
      .fn<() => Promise<ResultadoIngreso>>()
      .mockResolvedValueOnce({ ok: false, mensaje: MSG_SIN_CONEXION })
      .mockReturnValueOnce(segundo.promesa);
    renderEnRuta(<Ingresar />, '/ingresar', sesionFalsa({ estado: 'sin-sesion' }, { ingresar }));
    await usuario.type(screen.getByLabelText('Email'), 'a@b.com');
    await usuario.type(screen.getByLabelText('Contraseña'), 'x');
    await usuario.click(boton());
    await waitFor(() => {
      expect(screen.getByRole('alert').textContent).toBe(MSG_SIN_CONEXION);
    });
    await usuario.click(boton());
    expect(screen.getByRole('alert').textContent).toBe('');
    await act(async () => {
      segundo.resolver({ ok: true });
      await segundo.promesa;
    });
    expect(screen.getByRole('alert').textContent).toBe('');
  });

  it('muestra el aviso del provider (sin acceso) en la alerta', () => {
    renderEnRuta(
      <Ingresar />,
      '/ingresar',
      sesionFalsa({ estado: 'sin-sesion' }, { aviso: 'Tu usuario todavía no tiene acceso.' }),
    );
    expect(screen.getByRole('alert').textContent).toBe('Tu usuario todavía no tiene acceso.');
  });

  it('con la sesión cargando, el botón dice "Verificando..." y está deshabilitado', () => {
    renderEnRuta(<Ingresar />, '/ingresar', sesionFalsa({ estado: 'cargando' }));
    expect(boton().textContent).toBe('Verificando...');
    expect(boton().disabled).toBe(true);
  });

  it('con rol profesional redirige a /panel/hoy', () => {
    renderEnRuta(
      <Ingresar />,
      '/ingresar',
      sesionFalsa({ estado: 'con-rol', rol: { tipo: 'profesional', profesionalId: 'p' } }),
    );
    expect(screen.getByTestId('destino').textContent).toBe('destino:/panel/hoy');
  });

  it('con rol admin redirige a /admin', () => {
    renderEnRuta(
      <Ingresar />,
      '/ingresar',
      sesionFalsa({ estado: 'con-rol', rol: { tipo: 'admin' } }),
    );
    expect(screen.getByTestId('destino').textContent).toBe('destino:/admin');
  });
});

describe('Ingresar con el SesionProvider real y un cliente falso', () => {
  function Ubicacion() {
    const { pathname } = useLocation();
    return <p data-testid="destino">{`destino:${pathname}`}</p>;
  }

  function montar(falso: ReturnType<typeof crearClienteFalso> | null) {
    const router = createMemoryRouter(
      [
        { path: '/ingresar', element: <Ingresar /> },
        { path: '*', element: <Ubicacion /> },
      ],
      { initialEntries: ['/ingresar'] },
    );
    render(
      <SesionProvider cliente={falso ? falso.cliente : null}>
        <RouterProvider router={router} />
      </SesionProvider>,
    );
  }

  it('sin variables de Supabase: MSG_SIN_CONEXION y el botón vuelve a habilitarse', async () => {
    const usuario = userEvent.setup();
    montar(null);
    await usuario.type(screen.getByLabelText('Email'), 'a@b.com');
    await usuario.type(screen.getByLabelText('Contraseña'), 'x');
    await usuario.click(boton());
    await waitFor(() => {
      expect(screen.getByRole('alert').textContent).toBe(MSG_SIN_CONEXION);
    });
    expect(boton().disabled).toBe(false);
  });

  it('ingreso correcto de un profesional: termina en /panel/hoy', async () => {
    const usuario = userEvent.setup();
    const falso = crearClienteFalso();
    falso.responder('profesionales', { data: { id: 'prof-1' }, error: null });
    falso.auth.signInWithPassword.mockImplementation(() => {
      falso.emitir('SIGNED_IN', 'user-1');
      return Promise.resolve({ error: null });
    });
    montar(falso);
    act(() => {
      falso.emitir('INITIAL_SESSION', null);
    });
    await usuario.type(screen.getByLabelText('Email'), 'a@b.com');
    await usuario.type(screen.getByLabelText('Contraseña'), 'x');
    await usuario.click(boton());
    await waitFor(() => {
      expect(screen.getByTestId('destino').textContent).toBe('destino:/panel/hoy');
    });
  });

  it('usuario sin acceso: vuelve al formulario con el aviso y la sesión cerrada', async () => {
    const usuario = userEvent.setup();
    const falso = crearClienteFalso();
    falso.auth.signInWithPassword.mockImplementation(() => {
      falso.emitir('SIGNED_IN', 'user-1');
      return Promise.resolve({ error: null });
    });
    montar(falso);
    act(() => {
      falso.emitir('INITIAL_SESSION', null);
    });
    await usuario.type(screen.getByLabelText('Email'), 'a@b.com');
    await usuario.type(screen.getByLabelText('Contraseña'), 'x');
    await usuario.click(boton());
    await waitFor(() => {
      expect(screen.getByRole('alert').textContent).toBe(
        'Tu usuario todavía no tiene acceso. Escribile al administrador.',
      );
    });
    expect(falso.auth.signOut).toHaveBeenCalled();
    expect(boton().disabled).toBe(false);
  });
});
