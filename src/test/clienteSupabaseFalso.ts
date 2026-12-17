// Doble de `SupabaseClient` para tests unitarios (solo tests: nada de producción lo importa).
// Sin red: cada consulta `from(tabla).select().eq().maybeSingle()` devuelve lo que el test
// programó con `responder`, y `auth.onAuthStateChange` guarda el oyente para que el test emita
// eventos con `emitir`.
import { vi } from 'vitest';
import type { SupabaseClient } from '@supabase/supabase-js';

export type EventoAuth =
  'INITIAL_SESSION' | 'SIGNED_IN' | 'SIGNED_OUT' | 'TOKEN_REFRESHED' | 'USER_UPDATED';

export interface RespuestaConsulta {
  data: unknown;
  error: unknown;
}

export interface Consulta {
  tabla: string;
  columnas: string | undefined;
  filtros: [string, unknown][];
}

type Oyente = (evento: EventoAuth, sesion: { user: { id: string } } | null) => void;

/** Promesa que el test resuelve cuando quiere (para probar respuestas fuera de orden). */
export interface Diferida<T> {
  promesa: Promise<T>;
  resolver: (valor: T) => void;
}

export function diferida<T>(): Diferida<T> {
  let resolver: (valor: T) => void = () => undefined;
  const promesa = new Promise<T>((r) => {
    resolver = r;
  });
  return { promesa, resolver };
}

export function crearClienteFalso() {
  const oyentes = new Set<Oyente>();
  const consultas: Consulta[] = [];
  // Cola de respuestas por tabla; si la cola está vacía, `{ data: null, error: null }`.
  const respuestas = new Map<string, (RespuestaConsulta | Promise<RespuestaConsulta>)[]>();
  const desuscribir = vi.fn();

  function emitir(evento: EventoAuth, userId: string | null): void {
    const sesion = userId ? { user: { id: userId } } : null;
    for (const oyente of [...oyentes]) oyente(evento, sesion);
  }

  const auth = {
    onAuthStateChange: vi.fn((oyente: Oyente) => {
      oyentes.add(oyente);
      return {
        data: {
          subscription: {
            unsubscribe: () => {
              desuscribir();
              oyentes.delete(oyente);
            },
          },
        },
      };
    }),
    signInWithPassword: vi.fn<
      (credenciales: { email: string; password: string }) => Promise<{ error: unknown }>
    >(() => Promise.resolve({ error: null })),
    // Como el cliente real: cerrar sesión emite SIGNED_OUT.
    signOut: vi.fn<(opciones?: { scope?: string }) => Promise<{ error: unknown }>>(() => {
      emitir('SIGNED_OUT', null);
      return Promise.resolve({ error: null });
    }),
  };

  function from(tabla: string) {
    const consulta: Consulta = { tabla, columnas: undefined, filtros: [] };
    consultas.push(consulta);
    const constructor = {
      select(columnas: string) {
        consulta.columnas = columnas;
        return constructor;
      },
      eq(columna: string, valor: unknown) {
        consulta.filtros.push([columna, valor]);
        return constructor;
      },
      maybeSingle(): Promise<RespuestaConsulta> {
        const siguiente = respuestas.get(tabla)?.shift();
        return Promise.resolve(siguiente ?? { data: null, error: null });
      },
    };
    return constructor;
  }

  return {
    cliente: { auth, from } as unknown as SupabaseClient,
    auth,
    consultas,
    desuscribir,
    emitir,
    /** Encola la próxima respuesta de `tabla` (puede ser una promesa diferida). */
    responder(tabla: string, respuesta: RespuestaConsulta | Promise<RespuestaConsulta>): void {
      const cola = respuestas.get(tabla) ?? [];
      cola.push(respuesta);
      respuestas.set(tabla, cola);
    },
    cantidadOyentes: () => oyentes.size,
  };
}

export type ClienteFalso = ReturnType<typeof crearClienteFalso>;
