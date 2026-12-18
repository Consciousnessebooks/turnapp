// Cliente de Supabase simulado para la vitrina: responde con datos ficticios y nunca sale a la
// red. Cubre solo las consultas de src/services/panel.ts (select + eq + gte/lte).
import type { SupabaseClient } from '@supabase/supabase-js';
import { pacientesVitrina, turnosVitrina } from './datosVitrina';

type Fila = Record<string, unknown>;

interface Respuesta {
  data: Fila[];
  error: null;
}

class ConsultaVitrina implements PromiseLike<Respuesta> {
  private filtros: ((fila: Fila) => boolean)[] = [];

  constructor(private readonly filas: Fila[]) {}

  select() {
    return this;
  }

  eq() {
    // Todos los datos son del profesional de la vitrina.
    return this;
  }

  gte(columna: string, valor: string) {
    this.filtros.push((fila) => String(fila[columna]) >= valor);
    return this;
  }

  lte(columna: string, valor: string) {
    this.filtros.push((fila) => String(fila[columna]) <= valor);
    return this;
  }

  then<A = Respuesta, B = never>(
    alResolver?: ((valor: Respuesta) => A | PromiseLike<A>) | null,
    alRechazar?: ((motivo: unknown) => B | PromiseLike<B>) | null,
  ): PromiseLike<A | B> {
    const data = this.filas.filter((fila) => this.filtros.every((f) => f(fila)));
    return Promise.resolve({ data, error: null }).then(alResolver, alRechazar);
  }
}

const TABLAS: Record<string, () => Fila[]> = {
  pacientes: pacientesVitrina,
  turnos: turnosVitrina,
};

/** Solo lo que usa el panel; cualquier otra tabla responde vacía. */
export function clienteVitrina(): SupabaseClient {
  const cliente = {
    from: (tabla: string) => new ConsultaVitrina(TABLAS[tabla]?.() ?? []),
  };
  // Doble cast a propósito: es un simulador parcial (solo `from` con select/eq/gte/lte) que vive
  // en src/dev y nunca llega al build de producción (N-18); tiparlo entero sería reescribir supabase-js.
  return cliente as unknown as SupabaseClient;
}
