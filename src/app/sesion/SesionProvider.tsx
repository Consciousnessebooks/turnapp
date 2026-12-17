import { useCallback, useEffect, useMemo, useRef, useState, type ReactNode } from 'react';
import type { SupabaseClient } from '@supabase/supabase-js';
import { MSG_SIN_CONEXION, cerrarSesion } from '../../lib/sesion';
import { resolverRol } from '../../services/roles';
import { SesionContexto, type EstadoSesion, type ResultadoIngreso, type Sesion } from './contexto';

export const MSG_SIN_ACCESO = 'Tu usuario todavía no tiene acceso. Escribile al administrador.';
export const MSG_CREDENCIALES = 'Email o contraseña incorrectos.';

interface SesionProviderProps {
  children: ReactNode;
  /**
   * Solo para tests. Sin esta prop, el cliente de `src/lib/supabase.ts` se carga aparte (import
   * dinámico) para que la landing, /inicio y /p no lo bajen en el bundle inicial (§8.1).
   */
  cliente?: SupabaseClient | null;
}

function codigoDe(error: unknown): string {
  if (typeof error === 'object' && error !== null) {
    const { code, status } = error as { code?: unknown; status?: unknown };
    if (typeof code === 'string') return code;
    if (typeof status === 'number') return String(status);
  }
  return 'sin código';
}

/** Sesión y rol de quien usa la app (un solo login; el rol se resuelve después, §4.4). */
export function SesionProvider({ children, cliente: clienteInyectado }: SesionProviderProps) {
  // `undefined` = el cliente todavía se está cargando.
  const [cliente, setCliente] = useState<SupabaseClient | null | undefined>(clienteInyectado);
  const [sesion, setSesion] = useState<EstadoSesion>(
    cliente === null ? { estado: 'sin-sesion' } : { estado: 'cargando' },
  );
  const [aviso, setAviso] = useState<string | null>(null);
  // Cada cambio de sesión invalida la resolución de rol anterior que siga en vuelo.
  const turno = useRef(0);
  // Usuario cuyo rol ya está resuelto. Sus eventos siguientes (TOKEN_REFRESHED, SIGNED_IN al
  // volver a la pestaña, USER_UPDATED) no vuelven a "cargando": eso desmontaría el panel.
  const rolResueltoDe = useRef<string | null>(null);

  useEffect(() => {
    if (clienteInyectado !== undefined) return undefined;
    let vigente = true;
    import('../../lib/supabase')
      .then(({ supabase }) => {
        if (!vigente) return;
        setCliente(supabase);
        if (!supabase) setSesion({ estado: 'sin-sesion' });
      })
      .catch(() => {
        // No se pudo bajar el chunk (sin conexión): se trata como "sin cliente".
        if (!vigente) return;
        setCliente(null);
        setSesion({ estado: 'sin-sesion' });
      });
    return () => {
      vigente = false;
    };
  }, [clienteInyectado]);

  useEffect(() => {
    if (!cliente) return undefined;
    // onAuthStateChange emite INITIAL_SESSION al suscribirse: no hace falta getSession().
    const {
      data: { subscription },
    } = cliente.auth.onAuthStateChange((_evento, sesionActual) => {
      const userId = sesionActual?.user.id;
      if (userId && userId === rolResueltoDe.current) return;
      const miTurno = ++turno.current;
      rolResueltoDe.current = null;
      if (!userId) {
        setSesion({ estado: 'sin-sesion' });
        return;
      }
      setSesion({ estado: 'cargando' });
      // Llamar a Supabase dentro del callback puede trabar el cliente: se difiere.
      window.setTimeout(() => {
        resolverRol(cliente, userId)
          .then(async (rol) => {
            if (miTurno !== turno.current) return;
            if (rol.tipo === 'sin-acceso') {
              setAviso(MSG_SIN_ACCESO);
              await cerrarSesion(cliente);
              // Si el evento SIGNED_OUT no llega, igual se sale de "cargando".
              if (miTurno === turno.current) setSesion({ estado: 'sin-sesion' });
              return;
            }
            rolResueltoDe.current = userId;
            setSesion({ estado: 'con-rol', rol });
          })
          .catch((error: unknown) => {
            if (miTurno !== turno.current) return;
            // Error de red o de permisos: no es "sin acceso", así que no se cierra la sesión.
            console.warn('No se pudo verificar el rol:', codigoDe(error));
            setSesion({ estado: 'error' });
          });
      }, 0);
    });
    return () => {
      subscription.unsubscribe();
    };
  }, [cliente]);

  const ingresar = useCallback(
    async (email: string, clave: string): Promise<ResultadoIngreso> => {
      if (!cliente) return { ok: false, mensaje: MSG_SIN_CONEXION };
      try {
        const { error } = await cliente.auth.signInWithPassword({ email, password: clave });
        if (error) throw error;
        return { ok: true };
      } catch (error: unknown) {
        console.warn('Ingreso fallido:', codigoDe(error));
        const status = (error as { status?: unknown } | null)?.status;
        return { ok: false, mensaje: status === 400 ? MSG_CREDENCIALES : MSG_SIN_CONEXION };
      }
    },
    [cliente],
  );

  const salir = useCallback(async () => {
    // Primero se invalida cualquier rol en vuelo, así no aparece el panel un instante.
    turno.current++;
    rolResueltoDe.current = null;
    await cerrarSesion(cliente ?? null);
    setSesion({ estado: 'sin-sesion' });
  }, [cliente]);

  const limpiarAviso = useCallback(() => {
    setAviso(null);
  }, []);

  const valor = useMemo<Sesion>(
    () => ({ sesion, aviso, limpiarAviso, ingresar, salir, cliente: cliente ?? null }),
    [sesion, aviso, limpiarAviso, ingresar, salir, cliente],
  );

  return <SesionContexto.Provider value={valor}>{children}</SesionContexto.Provider>;
}
