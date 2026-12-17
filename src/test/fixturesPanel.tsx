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
export type FilaTurno = Record<string, unknown>;

/** Filas como las devuelve PostgREST (honorario a veces texto, hora con segundos). */
export const PACIENTES: readonly FilaPaciente[] = [
  {
    id: 'p1',
    apellido: 'García',
    nombre: 'Ana',
    frecuencia: 'semanal',
    dia_semana: 2,
    hora_turno: '10:00:00',
    honorario: 8500,
    activo: true,
    nombre_tutor: null,
  },
  {
    id: 'p2',
    apellido: 'López',
    nombre: 'María José',
    frecuencia: 'quincenal',
    dia_semana: 4,
    hora_turno: '18:30:00',
    honorario: '12000',
    activo: null,
    nombre_tutor: 'Pedro',
  },
  {
    id: 'p3',
    apellido: 'Pérez',
    nombre: 'Carlos',
    frecuencia: 'mensual',
    dia_semana: 1,
    hora_turno: '09:00:00',
    honorario: 9000,
    activo: false,
    nombre_tutor: '',
  },
  {
    id: 'p4',
    apellido: 'Álvarez',
    nombre: 'Sofía',
    frecuencia: 'bimestral',
    dia_semana: 3,
    hora_turno: '11:00:00',
    honorario: 15000,
    activo: true,
    nombre_tutor: null,
  },
  {
    id: 'p5',
    apellido: 'Núñez',
    nombre: 'Tomás',
    frecuencia: null,
    dia_semana: 6,
    hora_turno: '12:00:00',
    honorario: 7000,
    activo: true,
    nombre_tutor: null,
  },
];

const turno = (
  id: string,
  paciente_id: string,
  fecha: string,
  hora_inicio: string,
  honorario: number | string,
  estado: string,
): FilaTurno => ({ id, paciente_id, fecha, hora_inicio, honorario, estado });

/**
 * Diciembre de 2026. Hoy (15): García 10:00 y López 18:30 activos, Pérez 09:00 cancelado.
 * Activos del mes: 8.500 + 12.000 + 8.500 + 12.000 = 41.000. Cancelados: 2.
 */
export const TURNOS: readonly FilaTurno[] = [
  turno('t1', 'p1', '2026-12-15', '10:00:00', 8500, 'confirmado'),
  turno('t2', 'p2', '2026-12-15', '18:30:00', '12000', 'confirmado'),
  turno('t3', 'p3', '2026-12-15', '09:00:00', 9000, 'cancelado'),
  turno('t4', 'p1', '2026-12-08', '10:00:00', 8500, 'confirmado'),
  turno('t5', 'p4', '2026-12-16', '11:00:00', 15000, 'cancelado_paciente'),
  turno('t6', 'p2', '2026-12-03', '18:30:00', 12000, 'realizado'),
];

/** Aplica el rango `.gte/.lte('fecha', ...)` de la consulta a las filas, como PostgREST. */
export function filtrarPorRango(filas: readonly FilaTurno[], consulta: Consulta): FilaTurno[] {
  return filas.filter((f) =>
    consulta.rangos.every(([op, columna, valor]) => {
      const v = String(f[columna]);
      return op === 'gte' ? v >= String(valor) : v <= String(valor);
    }),
  );
}

export interface OpcionesPanel {
  pacientes?: readonly FilaPaciente[];
  turnos?: readonly FilaTurno[];
}

export function clienteDelPanel({ pacientes = PACIENTES, turnos = TURNOS }: OpcionesPanel = {}) {
  const falso = crearClienteFalso();
  falso.responderCon('pacientes', (): RespuestaConsulta => ({ data: [...pacientes], error: null }));
  falso.responderCon('turnos', (consulta): RespuestaConsulta => ({
    data: filtrarPorRango(turnos, consulta),
    error: null,
  }));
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
