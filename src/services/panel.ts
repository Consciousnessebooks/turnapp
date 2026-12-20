// Datos del panel del profesional (solo lectura) sobre el esquema de la Fase 2: `pacientes`, la serie
// vigente de `recurrencias` y `turnos` (instantes). Se piden únicamente las columnas que muestra el
// panel: nada de notas, contacto ni tokens (regla 12). Fechas y horas en la zona de Argentina (N-25).
import type { SupabaseClient } from '@supabase/supabase-js';
import { fechaEnZona, horaMinutoEnZona, instanteEnZona, sumarDias } from '../lib/fechas';

export interface PacientePanel {
  id: string;
  apellido: string;
  nombre: string;
  /** Clave de plan derivada de la serie vigente; la UI la muestra como "Sesiones por mes" (lib/planes). */
  frecuencia: string | null;
  /** 0 = domingo … 6 = sábado; -1 sin serie vigente. */
  diaSemana: number;
  /** 'HH:MM'; vacío sin serie vigente. */
  hora: string;
  honorario: number;
  activo: boolean;
  conTutor: boolean;
}

export interface TurnoPanel {
  id: string;
  pacienteId: string;
  /** "Apellido, Nombre". */
  paciente: string;
  frecuencia: string | null;
  /** 'AAAA-MM-DD'. */
  fecha: string;
  /** 'HH:MM'. */
  hora: string;
  honorario: number;
  /** `cancelado_*` cuenta como cancelado. Los descartados por conflicto no se devuelven. */
  cancelado: boolean;
}

/** Error sin detalle técnico: el mensaje es apto para mostrar (regla 12). */
export class ErrorDatosPanel extends Error {
  constructor() {
    super('No pudimos cargar tus datos. Revisá la conexión y volvé a intentar.');
    this.name = 'ErrorDatosPanel';
  }
}

type Fila = Record<string, unknown>;

const texto = (valor: unknown): string => (typeof valor === 'string' ? valor : '');
const numero = (valor: unknown): number => {
  const n = typeof valor === 'number' ? valor : Number(valor);
  return Number.isFinite(n) ? n : 0;
};
const hhmm = (valor: unknown): string => texto(valor).slice(0, 5);

export function nombreCompleto(apellido: string, nombre: string): string {
  return [apellido, nombre].filter(Boolean).join(', ');
}

/** Clave de lib/planes para una serie (§3.3). Lo que no tiene equivalente queda "Sin plan". */
export function planDeSerie(fila: Fila): string | null {
  const tipo = texto(fila.tipo);
  if (tipo === 'mensual_ordinal') return 'mensual';
  if (tipo === 'cada_n_semanas') {
    const claves: Record<number, string> = {
      1: 'semanal',
      2: 'quincenal',
      8: 'bimestral',
      12: 'trimestral',
    };
    return claves[numero(fila.intervalo_semanas)] ?? null;
  }
  if (tipo === 'semanas_del_mes') {
    const cantidad = Array.isArray(fila.semanas) ? fila.semanas.length : 0;
    const claves: Record<number, string> = {
      1: 'mensual',
      2: 'quincenal',
      3: 'tres_por_mes',
      4: 'semanal',
    };
    return claves[cantidad] ?? null;
  }
  return null;
}

/**
 * Serie vigente de cada paciente en `hoy`: la que no terminó antes de `hoy`, la de inicio más
 * temprano (un cambio de plan deja la vieja vigente hasta el día anterior a la nueva).
 */
function seriesVigentes(filas: Fila[], hoy: string): Map<string, Fila> {
  const vigentes = filas
    .filter((f) => f.vigente_hasta == null || texto(f.vigente_hasta) >= hoy)
    .sort((a, b) => texto(a.vigente_desde).localeCompare(texto(b.vigente_desde)));
  const porPaciente = new Map<string, Fila>();
  for (const f of vigentes) {
    const id = texto(f.paciente_id);
    if (!porPaciente.has(id)) porPaciente.set(id, f);
  }
  return porPaciente;
}

function aPaciente(fila: Fila, serie: Fila | undefined): PacientePanel {
  return {
    id: texto(fila.id),
    apellido: texto(fila.apellido),
    nombre: texto(fila.nombre),
    frecuencia: serie ? planDeSerie(serie) : null,
    // ISO 1 = lunes … 7 = domingo → 0 = domingo … 6 = sábado.
    diaSemana: serie ? numero(serie.dia_semana) % 7 : -1,
    hora: serie ? hhmm(serie.hora_local) : '',
    honorario: numero(fila.honorario),
    activo: fila.activo !== false,
    conTutor: texto(fila.nombre_tutor).trim() !== '',
  };
}

function aTurno(fila: Fila, pacientes: Map<string, PacientePanel>): TurnoPanel {
  const pacienteId = texto(fila.paciente_id);
  const paciente = pacientes.get(pacienteId);
  const inicio = new Date(texto(fila.inicio));
  return {
    id: texto(fila.id),
    pacienteId,
    paciente: paciente ? nombreCompleto(paciente.apellido, paciente.nombre) : 'Paciente',
    frecuencia: paciente?.frecuencia ?? null,
    fecha: fechaEnZona(inicio),
    hora: horaMinutoEnZona(inicio),
    honorario: numero(fila.honorario),
    cancelado: texto(fila.estado).startsWith('cancelado'),
  };
}

const porApellido = (a: PacientePanel, b: PacientePanel) =>
  nombreCompleto(a.apellido, a.nombre).localeCompare(nombreCompleto(b.apellido, b.nombre), 'es');

/** Pacientes del profesional con su serie vigente en `hoy` ('AAAA-MM-DD'), por apellido A–Z. */
export async function cargarPacientes(
  cliente: SupabaseClient,
  profesionalId: string,
  hoy: string,
): Promise<PacientePanel[]> {
  const [pacientes, series] = await Promise.all([
    cliente
      .from('pacientes')
      .select('id, apellido, nombre, honorario, activo, nombre_tutor')
      .eq('profesional_id', profesionalId),
    cliente
      .from('recurrencias')
      .select(
        'paciente_id, tipo, dia_semana, hora_local, intervalo_semanas, semanas, vigente_desde, vigente_hasta',
      )
      .eq('profesional_id', profesionalId)
      // Solo las que no terminaron antes de hoy: el historial no viaja (tope de filas de PostgREST).
      .or(`vigente_hasta.is.null,vigente_hasta.gte.${hoy}`),
  ]);
  if (pacientes.error || series.error) throw new ErrorDatosPanel();
  const vigentes = seriesVigentes(series.data, hoy);
  return (pacientes.data as Fila[])
    .map((f) => aPaciente(f, vigentes.get(texto(f.id))))
    .sort(porApellido);
}

/**
 * Turnos entre `desde` y `hasta` (días de Argentina, inclusive), por fecha y hora. El nombre y el
 * plan salen de `pacientes` (ya cargados). Se excluyen los turnos que dejó un conflicto descartado:
 * no son cancelaciones reales (N-23).
 */
export async function cargarTurnos(
  cliente: SupabaseClient,
  profesionalId: string,
  rango: { desde: string; hasta: string },
  pacientes: readonly PacientePanel[],
): Promise<TurnoPanel[]> {
  const desde = instanteEnZona(rango.desde, '00:00');
  const hasta = instanteEnZona(sumarDias(rango.hasta, 1), '00:00');
  const { data, error } = await cliente
    .from('turnos')
    .select('id, paciente_id, inicio, honorario, estado')
    .eq('profesional_id', profesionalId)
    .gte('inicio', desde.toISOString())
    .lt('inicio', hasta.toISOString());
  if (error) throw new ErrorDatosPanel();
  const filas = data as Fila[];
  const cancelados = filas
    .filter((f) => texto(f.estado).startsWith('cancelado'))
    .map((f) => texto(f.id));
  let descartados = new Set<string>();
  if (cancelados.length > 0) {
    const eventos = await cliente
      .from('turnos_eventos')
      .select('turno_id')
      .eq('profesional_id', profesionalId)
      .eq('evento', 'conflicto_descartado')
      .in('turno_id', cancelados);
    if (eventos.error) throw new ErrorDatosPanel();
    descartados = new Set((eventos.data as Fila[]).map((f) => texto(f.turno_id)));
  }
  const indice = new Map(pacientes.map((p) => [p.id, p]));
  return filas
    .filter((f) => !descartados.has(texto(f.id)))
    .map((fila) => aTurno(fila, indice))
    .sort((a, b) => (a.fecha + a.hora).localeCompare(b.fecha + b.hora));
}
