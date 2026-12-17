// Datos del panel del profesional (solo lectura). Usa las columnas reales de la base actual
// (docs/diagnostico/esquema-2026-11-16.json); la Fase 2 reconstruye el esquema y cambia solo este
// archivo. Se piden únicamente las columnas que muestra el panel: nada de notas ni de tokens.
import type { SupabaseClient } from '@supabase/supabase-js';

export interface PacientePanel {
  id: string;
  apellido: string;
  nombre: string;
  /** Frecuencia de la base actual; la UI la muestra como "Sesiones por mes" (lib/planes). */
  frecuencia: string | null;
  /** 0 = domingo … 6 = sábado. */
  diaSemana: number;
  /** 'HH:MM'. */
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
  /** `cancelado` y sus variantes cuentan como cancelados. */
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

function aPaciente(fila: Fila): PacientePanel {
  return {
    id: texto(fila.id),
    apellido: texto(fila.apellido),
    nombre: texto(fila.nombre),
    frecuencia: texto(fila.frecuencia) || null,
    diaSemana: numero(fila.dia_semana),
    hora: hhmm(fila.hora_turno),
    honorario: numero(fila.honorario),
    // `activo` admite null en la base actual: solo `false` es inactivo.
    activo: fila.activo !== false,
    conTutor: texto(fila.nombre_tutor).trim() !== '',
  };
}

function aTurno(fila: Fila, pacientes: Map<string, PacientePanel>): TurnoPanel {
  const pacienteId = texto(fila.paciente_id);
  const paciente = pacientes.get(pacienteId);
  return {
    id: texto(fila.id),
    pacienteId,
    paciente: paciente ? nombreCompleto(paciente.apellido, paciente.nombre) : 'Paciente',
    frecuencia: paciente?.frecuencia ?? null,
    fecha: texto(fila.fecha),
    hora: hhmm(fila.hora_inicio),
    honorario: numero(fila.honorario),
    cancelado: texto(fila.estado).startsWith('cancelado'),
  };
}

const porApellido = (a: PacientePanel, b: PacientePanel) =>
  nombreCompleto(a.apellido, a.nombre).localeCompare(nombreCompleto(b.apellido, b.nombre), 'es');

/** Pacientes del profesional, por apellido A–Z. */
export async function cargarPacientes(
  cliente: SupabaseClient,
  profesionalId: string,
): Promise<PacientePanel[]> {
  const { data, error } = await cliente
    .from('pacientes')
    .select('id, apellido, nombre, frecuencia, dia_semana, hora_turno, honorario, activo, nombre_tutor')
    .eq('profesional_id', profesionalId);
  if (error) throw new ErrorDatosPanel();
  return ((data ?? []) as Fila[]).map(aPaciente).sort(porApellido);
}

/**
 * Turnos entre `desde` y `hasta` (inclusive, 'AAAA-MM-DD'), por fecha y hora. El nombre y el plan
 * salen de `pacientes` (ya cargados) para no pedir columnas de más.
 */
export async function cargarTurnos(
  cliente: SupabaseClient,
  profesionalId: string,
  rango: { desde: string; hasta: string },
  pacientes: readonly PacientePanel[],
): Promise<TurnoPanel[]> {
  const { data, error } = await cliente
    .from('turnos')
    .select('id, paciente_id, fecha, hora_inicio, honorario, estado')
    .eq('profesional_id', profesionalId)
    .gte('fecha', rango.desde)
    .lte('fecha', rango.hasta);
  if (error) throw new ErrorDatosPanel();
  const indice = new Map(pacientes.map((p) => [p.id, p]));
  return ((data ?? []) as Fila[])
    .map((fila) => aTurno(fila, indice))
    .sort((a, b) => (a.fecha + a.hora).localeCompare(b.fecha + b.hora));
}
