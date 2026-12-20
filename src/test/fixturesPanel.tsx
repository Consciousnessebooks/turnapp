// Datos ficticios del panel del profesional (solo tests, regla 10) y montaje del panel con un
// cliente falso que llega por el contexto de sesión, como en producción (`useSesion().cliente`).
// Reloj: los tests fijan "ahora" con `fijarAhora` (solo `Date`; timers y promesas reales).
import { useParams } from 'react-router';
import { vi } from 'vitest';
import type { SupabaseClient } from '@supabase/supabase-js';
import { PanelProfesional } from '../features/profesional/PanelProfesional';
import type { TabPanel } from '../app/rutas';
import { crearClienteFalso, type Consulta, type RespuestaConsulta } from './clienteSupabaseFalso';
import { renderEnRuta, sesionFalsa } from './renderConSesion';

export const PROF = 'prof-1';
/** Martes 15 de diciembre de 2026, 10:30 en Buenos Aires. */
export const AHORA = '2026-12-15T13:30:00Z';

export function fijarAhora(instante: string = AHORA): void {
  vi.useFakeTimers({ toFake: ['Date'] });
  vi.setSystemTime(new Date(instante));
}

export type FilaPaciente = Record<string, unknown>;
export type FilaSerie = Record<string, unknown>;
export type FilaTurno = Record<string, unknown>;

/** Paciente ficticio: su fila de `pacientes` y su serie de `recurrencias` (o ninguna). */
export interface PacienteFicticio {
  fila: FilaPaciente;
  serie: FilaSerie | null;
}

// Plan de la UI → serie del esquema de la Fase 2 (§3.3). `null`: paciente sin serie.
const SERIES_POR_PLAN: Record<string, FilaSerie> = {
  semanal: { tipo: 'cada_n_semanas', intervalo_semanas: 1, semanas: null },
  quincenal: { tipo: 'cada_n_semanas', intervalo_semanas: 2, semanas: null },
  mensual: { tipo: 'mensual_ordinal', intervalo_semanas: null, semanas: null },
  bimestral: { tipo: 'cada_n_semanas', intervalo_semanas: 8, semanas: null },
  trimestral: { tipo: 'cada_n_semanas', intervalo_semanas: 12, semanas: null },
  tres_por_mes: { tipo: 'semanas_del_mes', intervalo_semanas: null, semanas: [1, 2, 3] },
  // Serie sin equivalente en los planes de la UI (cada 3 semanas): "Sin plan" con día y hora.
  sin_equivalente: { tipo: 'cada_n_semanas', intervalo_semanas: 3, semanas: null },
};

export interface DatosPaciente {
  id: string;
  apellido: string;
  nombre: string;
  /** Plan de lib/planes, 'sin_equivalente' o `null` (sin serie vigente). */
  plan: string | null;
  /** 0 = domingo … 6 = sábado (se guarda en ISO: domingo = 7). */
  dia: number;
  /** 'HH:MM:SS' como lo devuelve PostgREST. */
  hora: string;
  honorario: number | string;
  activo: boolean | null;
  nombre_tutor: string | null;
}

export function pacienteFicticio(d: DatosPaciente): PacienteFicticio {
  const fila: FilaPaciente = {
    id: d.id,
    apellido: d.apellido,
    nombre: d.nombre,
    honorario: d.honorario,
    activo: d.activo,
    nombre_tutor: d.nombre_tutor,
  };
  const plan = d.plan === null ? undefined : SERIES_POR_PLAN[d.plan];
  const serie: FilaSerie | null = plan
    ? {
        paciente_id: d.id,
        ...plan,
        dia_semana: d.dia === 0 ? 7 : d.dia,
        hora_local: d.hora,
        vigente_desde: '2026-01-05',
        vigente_hasta: null,
      }
    : null;
  return { fila, serie };
}

/** Filas como las devuelve PostgREST (honorario a veces texto, hora con segundos). */
export const PACIENTES: readonly PacienteFicticio[] = [
  pacienteFicticio({
    id: 'p1',
    apellido: 'García',
    nombre: 'Ana',
    plan: 'semanal',
    dia: 2,
    hora: '10:00:00',
    honorario: 8500,
    activo: true,
    nombre_tutor: null,
  }),
  pacienteFicticio({
    id: 'p2',
    apellido: 'López',
    nombre: 'María José',
    plan: 'quincenal',
    dia: 4,
    hora: '18:30:00',
    honorario: '12000',
    activo: null,
    nombre_tutor: 'Pedro',
  }),
  pacienteFicticio({
    id: 'p3',
    apellido: 'Pérez',
    nombre: 'Carlos',
    plan: 'mensual',
    dia: 1,
    hora: '09:00:00',
    honorario: 9000,
    activo: false,
    nombre_tutor: '',
  }),
  pacienteFicticio({
    id: 'p4',
    apellido: 'Álvarez',
    nombre: 'Sofía',
    plan: 'bimestral',
    dia: 3,
    hora: '11:00:00',
    honorario: 15000,
    activo: true,
    nombre_tutor: null,
  }),
  // Serie sin equivalente: "Sin plan", pero con día y hora.
  pacienteFicticio({
    id: 'p5',
    apellido: 'Núñez',
    nombre: 'Tomás',
    plan: 'sin_equivalente',
    dia: 6,
    hora: '12:00:00',
    honorario: 7000,
    activo: true,
    nombre_tutor: null,
  }),
];

/** Instante UTC (ISO, como PostgREST con `.toISOString()`) de una fecha y hora de Argentina (UTC-3). */
export function instanteAR(fecha: string, hora: string): string {
  const [a, m, d] = fecha.split('-').map(Number);
  const [hh, mm] = hora.split(':').map(Number);
  return new Date(Date.UTC(a ?? 0, (m ?? 1) - 1, d ?? 1, (hh ?? 0) + 3, mm ?? 0)).toISOString();
}

/** Fecha de Argentina ('AAAA-MM-DD') del `inicio` de un turno ficticio. */
export function fechaDeTurno(t: FilaTurno): string {
  return new Date(new Date(String(t.inicio)).getTime() - 3 * 3600_000).toISOString().slice(0, 10);
}

export const turno = (
  id: string,
  paciente_id: string,
  fecha: string,
  hora: string,
  honorario: number | string,
  estado: string,
): FilaTurno => ({ id, paciente_id, inicio: instanteAR(fecha, hora), honorario, estado });

/**
 * Diciembre de 2026. Hoy (15): García 10:00 y López 18:30 activos, Pérez 09:00 cancelado.
 * Activos del mes: 8.500 + 12.000 + 8.500 + 12.000 = 41.000. Cancelados: 2.
 */
export const TURNOS: readonly FilaTurno[] = [
  turno('t1', 'p1', '2026-12-15', '10:00', 8500, 'confirmado'),
  turno('t2', 'p2', '2026-12-15', '18:30', '12000', 'confirmado'),
  turno('t3', 'p3', '2026-12-15', '09:00', 9000, 'cancelado_profesional'),
  turno('t4', 'p1', '2026-12-08', '10:00', 8500, 'confirmado'),
  turno('t5', 'p4', '2026-12-16', '11:00', 15000, 'cancelado_paciente'),
  turno('t6', 'p2', '2026-12-03', '18:30', 12000, 'realizado'),
];

/**
 * Rango de instantes que pide el panel para los días de Argentina `desde`–`hasta` (inclusive):
 * desde las 00:00 de `desde` hasta antes de las 00:00 del día siguiente a `hasta` (UTC-3).
 */
export function rangoAR(desde: string, hasta: string): ['gte' | 'lt', string, string][] {
  const fin = new Date(new Date(instanteAR(hasta, '00:00')).getTime() + 86_400_000);
  return [
    ['gte', 'inicio', instanteAR(desde, '00:00')],
    ['lt', 'inicio', fin.toISOString()],
  ];
}

/** Aplica el rango `.gte/.lt/.lte('inicio', ...)` de la consulta a las filas, como PostgREST. */
export function filtrarPorRango(filas: readonly FilaTurno[], consulta: Consulta): FilaTurno[] {
  return filas.filter((f) =>
    consulta.rangos.every(([op, columna, valor]) => {
      const v = String(f[columna]);
      if (op === 'gte') return v >= String(valor);
      return op === 'lt' ? v < String(valor) : v <= String(valor);
    }),
  );
}

/**
 * Aplica el `.or('col.is.null,col.gte.valor')` de las series vigentes, como PostgREST. Otra
 * expresión hace fallar el test: el fixture no la sabe interpretar.
 */
export function filtrarPorOr(filas: readonly FilaSerie[], consulta: Consulta): FilaSerie[] {
  return filas.filter((f) =>
    consulta.o.every((expresion) => {
      const partes = /^(\w+)\.is\.null,(\w+)\.gte\.(\d{4}-\d{2}-\d{2})$/.exec(expresion);
      if (!partes || partes[1] !== partes[2]) throw new Error(`or no soportado: ${expresion}`);
      const v = f[partes[1] ?? ''];
      return v == null || (typeof v === 'string' && v >= (partes[3] ?? ''));
    }),
  );
}

export interface OpcionesPanel {
  pacientes?: readonly PacienteFicticio[];
  turnos?: readonly FilaTurno[];
  /** Ids de turnos con evento `conflicto_descartado` en `turnos_eventos`. */
  descartados?: readonly string[];
}

export function clienteDelPanel({
  pacientes = PACIENTES,
  turnos = TURNOS,
  descartados = [],
}: OpcionesPanel = {}) {
  const falso = crearClienteFalso();
  falso.responderCon('pacientes', (): RespuestaConsulta => ({
    data: pacientes.map((p) => ({ ...p.fila })),
    error: null,
  }));
  falso.responderCon('recurrencias', (consulta): RespuestaConsulta => ({
    data: filtrarPorOr(
      pacientes.flatMap((p) => (p.serie ? [{ ...p.serie }] : [])),
      consulta,
    ),
    error: null,
  }));
  falso.responderCon('turnos', (consulta): RespuestaConsulta => ({
    data: filtrarPorRango(turnos, consulta),
    error: null,
  }));
  falso.responderCon('turnos_eventos', (consulta): RespuestaConsulta => {
    const pedidos = new Set(consulta.en.flatMap(([, valores]) => valores));
    return {
      data: descartados.filter((id) => pedidos.has(id)).map((turno_id) => ({ turno_id })),
      error: null,
    };
  });
  return falso;
}

function PanelEnRuta({ onSalir }: { onSalir: () => Promise<void> }) {
  const { tab } = useParams();
  return <PanelProfesional profesionalId={PROF} tab={tab as TabPanel} onSalir={onSalir} />;
}

/** Monta el panel en `/panel/:tab` con el cliente dado en el contexto de sesión. */
export function montarPanel(tab: TabPanel, cliente: SupabaseClient | null | undefined) {
  const onSalir = vi.fn(() => Promise.resolve());
  const sesion = sesionFalsa(
    { estado: 'con-rol', rol: { tipo: 'profesional', profesionalId: PROF } },
    cliente === undefined ? {} : { cliente },
  );
  const resultado = renderEnRuta(
    <PanelEnRuta onSalir={onSalir} />,
    '/panel/:tab',
    sesion,
    `/panel/${tab}`,
  );
  return { ...resultado, onSalir };
}
