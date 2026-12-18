// Datos ficticios de la vitrina (regla 10: solo src/dev, fuera del build de producción).
// Nombres inventados; las fechas se arman alrededor de hoy para que Hoy y Agenda tengan turnos.
import { diaDeSemana, fechaEnZona, rangoDelMes, sumarDias } from '../lib/fechas';

export const PROFESIONAL_VITRINA = 'vitrina';

interface PacienteFicticio {
  id: string;
  apellido: string;
  nombre: string;
  frecuencia: 'semanal' | 'quincenal' | 'mensual' | 'bimestral';
  hora_turno: string;
  honorario: number;
  activo: boolean;
  nombre_tutor: string | null;
  /** Días respecto de hoy en que tiene turno este mes (se filtran al mes actual). */
  desplazamientos: number[];
}

const BASE: PacienteFicticio[] = [
  {
    id: 'v1',
    apellido: 'Acosta',
    nombre: 'Lucía',
    frecuencia: 'semanal',
    hora_turno: '09:00:00',
    honorario: 8500,
    activo: true,
    nombre_tutor: null,
    desplazamientos: [-14, -7, 0, 7, 14],
  },
  {
    id: 'v2',
    apellido: 'Benítez',
    nombre: 'Tomás',
    frecuencia: 'quincenal',
    hora_turno: '11:30:00',
    honorario: 9000,
    activo: true,
    nombre_tutor: 'Laura',
    desplazamientos: [-14, 0, 14],
  },
  {
    id: 'v3',
    apellido: 'Carrizo',
    nombre: 'Martina',
    frecuencia: 'mensual',
    hora_turno: '17:00:00',
    honorario: 12000,
    activo: true,
    nombre_tutor: null,
    desplazamientos: [2],
  },
  {
    id: 'v4',
    apellido: 'Domínguez',
    nombre: 'Julián',
    frecuencia: 'semanal',
    hora_turno: '18:30:00',
    honorario: 8500,
    activo: true,
    nombre_tutor: null,
    desplazamientos: [-6, 1, 8],
  },
  {
    id: 'v5',
    apellido: 'Echeverría',
    nombre: 'Sofía',
    frecuencia: 'bimestral',
    hora_turno: '10:00:00',
    honorario: 10000,
    activo: false,
    nombre_tutor: null,
    desplazamientos: [],
  },
];

/** Filas de `pacientes` con las columnas que pide src/services/panel.ts. */
export function pacientesVitrina() {
  const hoy = fechaEnZona();
  return BASE.map(({ desplazamientos, ...p }) => ({
    ...p,
    dia_semana: diaDeSemana(sumarDias(hoy, desplazamientos[0] ?? 0)),
  }));
}

/** Filas de `turnos` del mes actual; el turno de hoy de Benítez figura cancelado. */
export function turnosVitrina() {
  const hoy = fechaEnZona();
  const { desde, hasta } = rangoDelMes(hoy);
  return BASE.flatMap((p) =>
    p.desplazamientos
      .map((d) => sumarDias(hoy, d))
      .filter((fecha) => fecha >= desde && fecha <= hasta)
      .map((fecha) => ({
        id: `${p.id}-${fecha}`,
        paciente_id: p.id,
        fecha,
        hora_inicio: p.hora_turno,
        honorario: p.honorario,
        estado: p.id === 'v2' && fecha === hoy ? 'cancelado_paciente' : 'confirmado',
      })),
  );
}
