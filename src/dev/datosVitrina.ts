// Datos ficticios de la vitrina (regla 10: solo src/dev, fuera del build de producción).
// Nombres inventados; las fechas se arman alrededor de hoy para que Hoy y Agenda tengan turnos.
import {
  diaDeSemana,
  fechaEnZona,
  horaEnZona,
  instanteEnZona,
  rangoDelMes,
  sumarDias,
} from '../lib/fechas';

export const PROFESIONAL_VITRINA = 'vitrina';

interface PacienteFicticio {
  id: string;
  apellido: string;
  nombre: string;
  /** `cada_3`: serie sin equivalente ("Sin plan"); `null`: sin serie ("Sin día fijo"). */
  frecuencia: 'semanal' | 'quincenal' | 'mensual' | 'bimestral' | 'cada_3' | null;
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
  {
    id: 'v6',
    apellido: 'Ferreyra',
    nombre: 'Ramiro',
    frecuencia: 'cada_3',
    hora_turno: '13:00:00',
    honorario: 9500,
    activo: true,
    nombre_tutor: null,
    desplazamientos: [1],
  },
  {
    id: 'v7',
    apellido: 'Gutiérrez',
    nombre: 'Elena',
    frecuencia: null,
    hora_turno: '00:00:00',
    honorario: 7500,
    activo: true,
    nombre_tutor: null,
    desplazamientos: [],
  },
];

/** Filas de `pacientes` con las columnas que pide src/services/panel.ts. */
export function pacientesVitrina() {
  return BASE.map(({ id, apellido, nombre, honorario, activo, nombre_tutor }) => ({
    id,
    apellido,
    nombre,
    honorario,
    activo,
    nombre_tutor,
  }));
}

const SERIE: Record<
  NonNullable<PacienteFicticio['frecuencia']>,
  { tipo: string; intervalo_semanas: number | null; semanas: number[] | null }
> = {
  semanal: { tipo: 'cada_n_semanas', intervalo_semanas: 1, semanas: null },
  quincenal: { tipo: 'semanas_del_mes', intervalo_semanas: null, semanas: [1, 3] },
  mensual: { tipo: 'mensual_ordinal', intervalo_semanas: null, semanas: null },
  bimestral: { tipo: 'cada_n_semanas', intervalo_semanas: 8, semanas: null },
  cada_3: { tipo: 'cada_n_semanas', intervalo_semanas: 3, semanas: null },
};

/** Filas de `recurrencias`: una serie vigente por paciente con plan (Gutiérrez no tiene) (día ISO 1 = lunes … 7 = domingo). */
export function recurrenciasVitrina() {
  const hoy = fechaEnZona();
  return BASE.flatMap((p) => (p.frecuencia ? [{ ...p, frecuencia: p.frecuencia }] : [])).map(
    (p) => ({
      paciente_id: p.id,
      ...SERIE[p.frecuencia],
      dia_semana: diaDeSemana(sumarDias(hoy, p.desplazamientos[0] ?? 0)) || 7,
      hora_local: p.hora_turno,
      vigente_desde: sumarDias(hoy, -90),
      vigente_hasta: null,
    }),
  );
}

const DESCARTADO = 'v3-descartado';

/**
 * Filas de `turnos` del mes actual; el turno de hoy de Benítez figura cancelado y uno de Carrizo
 * es un conflicto descartado (no tiene que aparecer en el panel).
 */
export function turnosVitrina() {
  const hoy = fechaEnZona();
  const { desde, hasta } = rangoDelMes(hoy);
  const turnos = BASE.flatMap((p) =>
    p.desplazamientos
      .map((d) => sumarDias(hoy, d))
      .filter((fecha) => fecha >= desde && fecha <= hasta)
      .map((fecha) => ({
        id: `${p.id}-${fecha}`,
        paciente_id: p.id,
        inicio: instanteEnZona(fecha, p.hora_turno).toISOString(),
        honorario: p.honorario,
        estado: p.id === 'v2' && fecha === hoy ? 'cancelado_paciente' : 'confirmado',
      })),
  );
  return [
    ...turnos,
    {
      id: DESCARTADO,
      paciente_id: 'v3',
      inicio: instanteEnZona(hoy, '17:00').toISOString(),
      honorario: 12000,
      estado: 'cancelado_profesional',
    },
  ];
}

/** Filas de `turnos_eventos`: solo el evento que marca el conflicto descartado. */
export function eventosVitrina() {
  return [{ turno_id: DESCARTADO, evento: 'conflicto_descartado' }];
}

/**
 * Portal de Acosta Lucía (/vitrina/portal): un turno dentro de las próximas 24 horas (caso
 * "Escribirle por WhatsApp"), uno cancelado, uno que ya pasó y los semanales que siguen.
 */
export function portalVitrina() {
  const hoy = fechaEnZona();
  const pronto = new Date(Date.now() + 5 * 3_600_000);
  const semanal = (dias: number, estado: 'confirmado' | 'cancelado' = 'confirmado') => ({
    id: `p-${String(dias)}`,
    fecha: sumarDias(hoy, dias),
    hora: '09:00',
    estado,
  });
  return {
    paciente: { nombre: 'Lucía Acosta', telefono: '+54 9 11 5555-0101' },
    consultorio: { nombre: 'Consultorio Palermo', direccion: 'Calle Ficticia 1234, CABA' },
    precioSesion: 8500,
    anticipacionHoras: 24,
    celularProfesional: '+54 9 11 5555-0000',
    turnos: [
      semanal(-7),
      {
        id: 'p-pronto',
        fecha: fechaEnZona(pronto),
        hora: `${String(horaEnZona(pronto)).padStart(2, '0')}:00`,
        estado: 'confirmado' as const,
      },
      semanal(3, 'cancelado'),
      semanal(7),
      semanal(14),
      semanal(21),
    ],
  };
}
