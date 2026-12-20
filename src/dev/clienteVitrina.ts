// Cliente de Supabase simulado para la vitrina: responde con datos ficticios y nunca sale a la
// red. Cubre solo las consultas de src/services/panel.ts (select + eq + gte/lt/lte + in + or).
import type { SupabaseClient } from '@supabase/supabase-js';
import {
  eventosVitrina,
  pacientesVitrina,
  recurrenciasVitrina,
  turnosVitrina,
} from './datosVitrina';

type Fila = Record<string, unknown>;

const texto = (valor: unknown): string => (typeof valor === 'string' ? valor : '');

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

  eq(columna: string, valor: unknown) {
    // Todos los datos son del profesional de la vitrina: solo se filtran las otras columnas.
    if (columna !== 'profesional_id') this.filtros.push((fila) => fila[columna] === valor);
    return this;
  }

  in(columna: string, valores: readonly unknown[]) {
    this.filtros.push((fila) => valores.includes(fila[columna]));
    return this;
  }

  gte(columna: string, valor: string) {
    this.filtros.push((fila) => String(fila[columna]) >= valor);
    return this;
  }

  lt(columna: string, valor: string) {
    this.filtros.push((fila) => String(fila[columna]) < valor);
    return this;
  }

  /** Solo la forma que usa el panel: `col.is.null,col.gte.valor`. */
  or(expresion: string) {
    const partes = /^(\w+)\.is\.null,\w+\.gte\.(.+)$/.exec(expresion);
    if (!partes) throw new Error(`Filtro or no simulado: ${expresion}`);
    const [, columna = '', valor = ''] = partes;
    this.filtros.push((fila) => fila[columna] == null || texto(fila[columna]) >= valor);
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
  recurrencias: recurrenciasVitrina,
  turnos_eventos: eventosVitrina,
};

/** Solo lo que usa el panel; cualquier otra tabla responde vacía. */
export function clienteVitrina(): SupabaseClient {
  const cliente = {
    from: (tabla: string) => new ConsultaVitrina(TABLAS[tabla]?.() ?? []),
  };
  // Doble cast a propósito: es un simulador parcial (solo `from` con select/eq/gte/lt/lte/in/or) que vive
  // en src/dev y nunca llega al build de producción (N-18); tiparlo entero sería reescribir supabase-js.
  return cliente as unknown as SupabaseClient;
}
