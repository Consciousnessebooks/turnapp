import type { SupabaseClient } from '@supabase/supabase-js';
import { fechaEnZona, rangoDelMes } from '../../lib/fechas';
import {
  cargarPacientes,
  cargarTurnos,
  type PacientePanel,
  type TurnoPanel,
} from '../../services/panel';
import { useCarga } from './useCarga';

export interface DatosDelMes {
  /**
   * Día de hoy en Argentina ('AAAA-MM-DD'). Si el panel se vuelve a dibujar después de
   * medianoche, cambia y se recargan los datos.
   */
  hoy: string;
  pacientes: PacientePanel[];
  /** Turnos del mes de `hoy`, cancelados incluidos. */
  turnos: TurnoPanel[];
}

/** Pacientes y turnos del mes en curso. */
export function usePanelDatos(cliente: SupabaseClient | null, profesionalId: string) {
  const hoy = fechaEnZona();
  const clave = cliente ? `${profesionalId}|${hoy}` : null;
  return useCarga<DatosDelMes>(clave, async () => {
    if (!cliente) throw new Error('sin cliente');
    const pacientes = await cargarPacientes(cliente, profesionalId, hoy);
    const turnos = await cargarTurnos(cliente, profesionalId, rangoDelMes(hoy), pacientes);
    return { hoy, pacientes, turnos };
  });
}
