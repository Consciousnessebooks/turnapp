// @vitest-environment jsdom
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { act, cleanup, render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { RouterProvider, createMemoryRouter, useLocation } from 'react-router';
import { MSG_CREDENCIALES, SesionProvider } from '../../app/sesion/SesionProvider';
import type { ResultadoIngreso } from '../../app/sesion/contexto';
import { MSG_SIN_CONEXION } from '../../lib/supabase';
import {
  crearClienteFalso,
  diferida,
  type RespuestaConsulta,
} from '../../test/clienteSupabaseFalso';
import { renderEnRuta, sesionFalsa } from '../../test/renderConSesion';
import { Ingresar, MSG_FALTA_CLAVE, MSG_FALTA_EMAIL, MSG_ROL_NO_VERIFICADO } from './Ingresar';

afterEach(() => {
  cleanup();
  document.title = '';
});

beforeEach(() => {
  vi.spyOn(console, 'warn').mockImplementation(() => undefined);
});

function boton() {
  return screen.getByRole<HTMLButtonElement>('button', {
    name: /^(Ingresar|Verificando\.\.\.|Un momento\.\.\.)$/,
  });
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

  it('la región role="alert" está siempre montada y vacía al abrir', () => {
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

  it('con la sesión cargando y sin enviar, el botón dice "Un momento..." y está deshabilitado', () => {
    renderEnRuta(<Ingresar />, '/ingresar', sesionFalsa({ estado: 'cargando' }));
    expect(boton().textContent).toBe('Un momento...');
    expect(boton().disabled).toBe(true);
    expect(screen.getByRole('alert').textContent).toBe('');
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

describe('Ingresar: validación propia y accesibilidad del error', () => {
  function campos() {
    return {
      email: screen.getByLabelText<HTMLInputElement>('Email'),
      clave: screen.getByLabelText<HTMLInputElement>('Contraseña'),
    };
  }

  it('el formulario es noValidate (sin globos del navegador en otro idioma)', () => {
    renderEnRuta(<Ingresar />, '/ingresar', sesionFalsa({ estado: 'sin-sesion' }));
    expect(screen.getByRole('button', { name: 'Ingresar' }).closest('form')?.noValidate).toBe(true);
  });

  it('sin errores: ningún campo inválido ni descrito por el error', () => {
    renderEnRuta(<Ingresar />, '/ingresar', sesionFalsa({ estado: 'sin-sesion' }));
    const { email, clave } = campos();
    for (const campo of [email, clave]) {
      expect(campo.getAttribute('aria-invalid')).toBe('false');
      expect(campo.hasAttribute('aria-describedby')).toBe(false);
    }
    expect(screen.getByRole('alert').id).toBe('ingresar-error');
  });

  it('todo vacío → "Escribí tu email.", foco en el email y sin llamar a ingresar', async () => {
    const usuario = userEvent.setup();
    const ingresar = vi.fn(() => Promise.resolve({ ok: true as const }));
    const limpiarAviso = vi.fn();
    renderEnRuta(
      <Ingresar />,
      '/ingresar',
      sesionFalsa({ estado: 'sin-sesion' }, { ingresar, limpiarAviso }),
    );
    await usuario.click(boton());
    const { email, clave } = campos();
    expect(MSG_FALTA_EMAIL).toBe('Escribí tu email.');
    expect(screen.getByRole('alert').textContent).toBe(MSG_FALTA_EMAIL);
    expect(document.activeElement).toBe(email);
    expect(email.getAttribute('aria-invalid')).toBe('true');
    expect(clave.getAttribute('aria-invalid')).toBe('false');
    expect(email.getAttribute('aria-describedby')).toBe('ingresar-error');
    expect(ingresar).not.toHaveBeenCalled();
    expect(limpiarAviso).toHaveBeenCalled();
    expect(boton().disabled).toBe(false);
  });

  it('email con solo espacios también cuenta como vacío', async () => {
    const usuario = userEvent.setup();
    const ingresar = vi.fn(() => Promise.resolve({ ok: true as const }));
    renderEnRuta(<Ingresar />, '/ingresar', sesionFalsa({ estado: 'sin-sesion' }, { ingresar }));
    // Se escribe en un input de texto equivalente: el de tipo email ya recorta en jsdom.
    const { email } = campos();
    email.type = 'text';
    await usuario.type(email, '   ');
    await usuario.type(campos().clave, 'x');
    await usuario.click(boton());
    expect(screen.getByRole('alert').textContent).toBe(MSG_FALTA_EMAIL);
    expect(ingresar).not.toHaveBeenCalled();
  });

  it('email sin contraseña → "Escribí tu contraseña." y foco en la contraseña', async () => {
    const usuario = userEvent.setup();
    const ingresar = vi.fn(() => Promise.resolve({ ok: true as const }));
    renderEnRuta(<Ingresar />, '/ingresar', sesionFalsa({ estado: 'sin-sesion' }, { ingresar }));
    await usuario.type(campos().email, 'a@b.com');
    await usuario.click(boton());
    const { email, clave } = campos();
    expect(MSG_FALTA_CLAVE).toBe('Escribí tu contraseña.');
    expect(screen.getByRole('alert').textContent).toBe(MSG_FALTA_CLAVE);
    expect(document.activeElement).toBe(clave);
    expect(clave.getAttribute('aria-invalid')).toBe('true');
    expect(email.getAttribute('aria-invalid')).toBe('false');
    expect(clave.getAttribute('aria-describedby')).toBe('ingresar-error');
    expect(ingresar).not.toHaveBeenCalled();
  });

  it('completar y reenviar limpia el error de validación', async () => {
    const usuario = userEvent.setup();
    const pendiente = diferida<ResultadoIngreso>();
    const ingresar = vi.fn(() => pendiente.promesa);
    renderEnRuta(<Ingresar />, '/ingresar', sesionFalsa({ estado: 'sin-sesion' }, { ingresar }));
    await usuario.click(boton());
    expect(screen.getByRole('alert').textContent).toBe(MSG_FALTA_EMAIL);
    await usuario.type(campos().email, 'a@b.com');
    await usuario.type(campos().clave, 'x');
    await usuario.click(boton());
    expect(ingresar).toHaveBeenCalledTimes(1);
    expect(screen.getByRole('alert').textContent).toBe('');
    for (const campo of Object.values(campos())) {
      expect(campo.getAttribute('aria-invalid')).toBe('false');
      expect(campo.hasAttribute('aria-describedby')).toBe(false);
    }
    await act(async () => {
      pendiente.resolver({ ok: true });
      await pendiente.promesa;
    });
  });

  it('error del servidor → los dos campos inválidos y descritos por el error', async () => {
    const usuario = userEvent.setup();
    const ingresar = vi.fn(() =>
      Promise.resolve({ ok: false as const, mensaje: MSG_CREDENCIALES }),
    );
    renderEnRuta(<Ingresar />, '/ingresar', sesionFalsa({ estado: 'sin-sesion' }, { ingresar }));
    await usuario.type(campos().email, 'a@b.com');
    await usuario.type(campos().clave, 'mala');
    await usuario.click(boton());
    await waitFor(() => {
      expect(screen.getByRole('alert').textContent).toBe(MSG_CREDENCIALES);
    });
    for (const campo of Object.values(campos())) {
      expect(campo.getAttribute('aria-invalid')).toBe('true');
      expect(campo.getAttribute('aria-describedby')).toBe('ingresar-error');
    }
  });

  it('error sin conexión → descrito por el error pero sin marcar los campos inválidos', async () => {
    const usuario = userEvent.setup();
    const ingresar = vi.fn(() =>
      Promise.resolve({ ok: false as const, mensaje: MSG_SIN_CONEXION }),
    );
    renderEnRuta(<Ingresar />, '/ingresar', sesionFalsa({ estado: 'sin-sesion' }, { ingresar }));
    await usuario.type(campos().email, 'a@b.com');
    await usuario.type(campos().clave, 'x');
    await usuario.click(boton());
    await waitFor(() => {
      expect(screen.getByRole('alert').textContent).toBe(MSG_SIN_CONEXION);
    });
    expect(ingresar).toHaveBeenCalledTimes(1);
    for (const campo of Object.values(campos())) {
      expect(campo.getAttribute('aria-describedby')).toBe('ingresar-error');
      expect(campo.getAttribute('aria-invalid')).toBe('false');
    }
  });

  it('el aviso del provider describe los campos sin marcarlos inválidos', () => {
    renderEnRuta(
      <Ingresar />,
      '/ingresar',
      sesionFalsa({ estado: 'sin-sesion' }, { aviso: 'Tu usuario todavía no tiene acceso.' }),
    );
    for (const campo of Object.values(campos())) {
      expect(campo.getAttribute('aria-describedby')).toBe('ingresar-error');
      expect(campo.getAttribute('aria-invalid')).toBe('false');
    }
  });

  it('sin haber enviado, un estado error no muestra el mensaje de verificación', () => {
    renderEnRuta(<Ingresar />, '/ingresar', sesionFalsa({ estado: 'error' }));
    expect(screen.getByRole('alert').textContent).toBe('');
    expect(boton().textContent).toBe('Ingresar');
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

  it('si después de enviar el rol no se puede leer: "No pudimos verificar tu cuenta..."', async () => {
    const usuario = userEvent.setup();
    const falso = crearClienteFalso();
    falso.responder('super_admin', { data: null, error: { status: 503 } });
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
      expect(screen.getByRole('alert').textContent).toBe(MSG_ROL_NO_VERIFICADO);
    });
    expect(MSG_ROL_NO_VERIFICADO).toBe('No pudimos verificar tu cuenta. Probá de nuevo más tarde.');
    expect(boton().disabled).toBe(false);
    expect(boton().textContent).toBe('Ingresar');
    expect(screen.getByLabelText('Email').getAttribute('aria-describedby')).toBe('ingresar-error');
    expect(falso.auth.signOut).not.toHaveBeenCalled();
  });

  it('con la sesión cargando después de enviar, el botón dice "Verificando..."', async () => {
    const usuario = userEvent.setup();
    const falso = crearClienteFalso();
    const rolLento = diferida<RespuestaConsulta>();
    falso.responder('super_admin', rolLento.promesa);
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
      expect(falso.consultas).toHaveLength(1);
    });
    expect(boton().textContent).toBe('Verificando...');
    expect(boton().disabled).toBe(true);
    await act(async () => {
      rolLento.resolver({ data: { user_id: 'user-1' }, error: null });
      await rolLento.promesa;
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
