import { describe, expect, it } from 'vitest';
import { crearClienteFalso } from '../test/clienteSupabaseFalso';
import {
  ErrorDatosPanel,
  cargarPacientes,
  cargarTurnos,
  nombreCompleto,
  type PacientePanel,
} from './panel';

// Acceso a datos del panel (N-16): columnas reales de la base actual, solo las que se muestran
// (regla 12: nada de notas, tokens ni suscripciones), filtros por profesional y rango, mapeo de
// tipos y errores sin detalle técnico. Sin red: cliente falso de src/test.

const PROF = 'prof-1';
const MENSAJE = 'No pudimos cargar tus datos. Revisá la conexión y volvé a intentar.';
const COLUMNAS_PACIENTES =
  'id, apellido, nombre, frecuencia, dia_semana, hora_turno, honorario, activo, nombre_tutor';
const COLUMNAS_TURNOS = 'id, paciente_id, fecha, hora_inicio, honorario, estado';
const PROHIBIDAS = [
  'notas',
  'nota_sesion',
  'notas_internas',
  'token',
  'suscripcion',
  'endpoint',
  'p256dh',
  'auth',
  'celular',
  'email',
  'telefono',
  '*',
];

function columnasDe(lista: string | undefined): string[] {
  return (lista ?? '').split(',').map((c) => c.trim());
}

const filaPaciente = (extra: Record<string, unknown> = {}) => ({
  id: 'p1',
  apellido: 'García',
  nombre: 'Ana',
  frecuencia: 'semanal',
  dia_semana: 2,
  hora_turno: '10:00:00',
  honorario: 8500,
  activo: true,
  nombre_tutor: null,
  ...extra,
});

const paciente = (extra: Partial<PacientePanel> = {}): PacientePanel => ({
  id: 'p1',
  apellido: 'García',
  nombre: 'Ana',
  frecuencia: 'semanal',
  diaSemana: 2,
  hora: '10:00',
  honorario: 8500,
  activo: true,
  conTutor: false,
  ...extra,
});

describe('nombreCompleto', () => {
  it('"Apellido, Nombre" y sin coma colgada si falta una parte', () => {
    expect(nombreCompleto('García', 'Ana')).toBe('García, Ana');
    expect(nombreCompleto('García', '')).toBe('García');
    expect(nombreCompleto('', 'Ana')).toBe('Ana');
    expect(nombreCompleto('', '')).toBe('');
  });
});

describe('cargarPacientes', () => {
  it('pide exactamente las columnas que muestra el panel, filtradas por profesional', async () => {
    const falso = crearClienteFalso();
    falso.responder('pacientes', { data: [], error: null });
    await cargarPacientes(falso.cliente, PROF);
    expect(falso.consultas).toEqual([
      {
        tabla: 'pacientes',
        columnas: COLUMNAS_PACIENTES,
        filtros: [['profesional_id', PROF]],
        rangos: [],
      },
    ]);
    const columnas = columnasDe(falso.consultas[0]?.columnas);
    for (const prohibida of PROHIBIDAS) {
      expect(
        columnas.some((c) => c.includes(prohibida)),
        prohibida,
      ).toBe(false);
    }
  });

  it('mapea los tipos de la base actual', async () => {
    const falso = crearClienteFalso();
    falso.responder('pacientes', {
      data: [
        filaPaciente(),
        filaPaciente({
          id: 'p2',
          apellido: 'López',
          nombre: 'María',
          frecuencia: 'quincenal',
          dia_semana: 4,
          hora_turno: '18:30:00',
          // numeric de Postgres llega como texto
          honorario: '12000.50',
          activo: null,
          nombre_tutor: 'Pedro',
        }),
        filaPaciente({
          id: 'p3',
          apellido: 'Pérez',
          nombre: 'Carlos',
          frecuencia: null,
          dia_semana: '1',
          hora_turno: '09:00',
          honorario: null,
          activo: false,
          nombre_tutor: '   ',
        }),
        filaPaciente({
          id: 'p4',
          apellido: 'Sosa',
          nombre: 'Luis',
          frecuencia: '',
          hora_turno: null,
          honorario: 'no es un número',
          activo: undefined,
          nombre_tutor: '',
        }),
      ],
      error: null,
    });
    const lista = await cargarPacientes(falso.cliente, PROF);
    expect(lista).toEqual([
      paciente(),
      paciente({
        id: 'p2',
        apellido: 'López',
        nombre: 'María',
        frecuencia: 'quincenal',
        diaSemana: 4,
        hora: '18:30',
        honorario: 12000.5,
        activo: true,
        conTutor: true,
      }),
      paciente({
        id: 'p3',
        apellido: 'Pérez',
        nombre: 'Carlos',
        frecuencia: null,
        diaSemana: 1,
        hora: '09:00',
        honorario: 0,
        activo: false,
        conTutor: false,
      }),
      paciente({
        id: 'p4',
        apellido: 'Sosa',
        nombre: 'Luis',
        frecuencia: null,
        hora: '',
        honorario: 0,
        activo: true,
        conTutor: false,
      }),
    ]);
  });

  it('ordena por apellido A–Z con acentos y mayúsculas como en español', async () => {
    const falso = crearClienteFalso();
    const apellidos = [
      'Zapata',
      'Ñañez',
      'Álvarez',
      'nuñez',
      'Ortiz',
      'Alvarado',
      'Ávila',
      'Núñez',
    ];
    falso.responder('pacientes', {
      data: apellidos.map((apellido, i) => filaPaciente({ id: `p${String(i)}`, apellido })),
      error: null,
    });
    const lista = await cargarPacientes(falso.cliente, PROF);
    expect(lista.map((p) => p.apellido)).toEqual([
      'Alvarado',
      'Álvarez',
      'Ávila',
      'nuñez',
      'Núñez',
      'Ñañez',
      'Ortiz',
      'Zapata',
    ]);
  });

  it('a igual apellido, ordena por nombre', async () => {
    const falso = crearClienteFalso();
    falso.responder('pacientes', {
      data: [
        filaPaciente({ id: 'a', apellido: 'García', nombre: 'Lucía' }),
        filaPaciente({ id: 'b', apellido: 'García', nombre: 'Ana' }),
      ],
      error: null,
    });
    const lista = await cargarPacientes(falso.cliente, PROF);
    expect(lista.map((p) => p.nombre)).toEqual(['Ana', 'Lucía']);
  });

  it('ante un error lanza ErrorDatosPanel con el texto fijo, sin el detalle del servidor', async () => {
    const falso = crearClienteFalso();
    const detalle = 'permission denied for table pacientes (42501) user 1234';
    falso.responder('pacientes', { data: null, error: { message: detalle, code: '42501' } });
    const promesa = cargarPacientes(falso.cliente, PROF);
    await expect(promesa).rejects.toBeInstanceOf(ErrorDatosPanel);
    const error = await promesa.catch((e: unknown) => e);
    expect(error).toBeInstanceOf(Error);
    expect((error as Error).name).toBe('ErrorDatosPanel');
    expect((error as Error).message).toBe(MENSAJE);
    expect(JSON.stringify(error)).not.toContain('42501');
    expect((error as Error).message).not.toContain('permission');
    expect((error as Error & { cause?: unknown }).cause).toBeUndefined();
  });
});

describe('cargarTurnos', () => {
  const pacientes = [
    paciente(),
    paciente({ id: 'p2', apellido: 'López', nombre: 'María', frecuencia: 'quincenal' }),
  ];

  it('pide las columnas exactas, filtra por profesional y por el rango inclusive', async () => {
    const falso = crearClienteFalso();
    falso.responder('turnos', { data: [], error: null });
    await cargarTurnos(
      falso.cliente,
      PROF,
      { desde: '2026-12-01', hasta: '2026-12-31' },
      pacientes,
    );
    expect(falso.consultas).toEqual([
      {
        tabla: 'turnos',
        columnas: COLUMNAS_TURNOS,
        filtros: [['profesional_id', PROF]],
        rangos: [
          ['gte', 'fecha', '2026-12-01'],
          ['lte', 'fecha', '2026-12-31'],
        ],
      },
    ]);
    const columnas = columnasDe(falso.consultas[0]?.columnas);
    for (const prohibida of PROHIBIDAS) {
      expect(
        columnas.some((c) => c.includes(prohibida)),
        prohibida,
      ).toBe(false);
    }
  });

  it('mapea nombre y plan desde los pacientes, hora HH:MM, honorario numérico', async () => {
    const falso = crearClienteFalso();
    falso.responder('turnos', {
      data: [
        {
          id: 't1',
          paciente_id: 'p2',
          fecha: '2026-12-15',
          hora_inicio: '18:30:00',
          honorario: '12000',
          estado: 'confirmado',
        },
        {
          id: 't2',
          paciente_id: 'p1',
          fecha: '2026-12-15',
          hora_inicio: '10:00:00',
          honorario: 8500,
          estado: 'pendiente',
        },
      ],
      error: null,
    });
    const turnos = await cargarTurnos(
      falso.cliente,
      PROF,
      { desde: '2026-12-15', hasta: '2026-12-15' },
      pacientes,
    );
    expect(turnos).toEqual([
      {
        id: 't2',
        pacienteId: 'p1',
        paciente: 'García, Ana',
        frecuencia: 'semanal',
        fecha: '2026-12-15',
        hora: '10:00',
        honorario: 8500,
        cancelado: false,
      },
      {
        id: 't1',
        pacienteId: 'p2',
        paciente: 'López, María',
        frecuencia: 'quincenal',
        fecha: '2026-12-15',
        hora: '18:30',
        honorario: 12000,
        cancelado: false,
      },
    ]);
  });

  it.each([
    ['cancelado', true],
    ['cancelado_paciente', true],
    ['cancelado_profesional', true],
    ['cancelado_bloqueo', true],
    ['confirmado', false],
    ['pendiente', false],
    ['realizado', false],
    ['no_cancelado', false],
    ['Cancelado', false],
    [null, false],
  ] as const)('estado %j → cancelado %s', async (estado, cancelado) => {
    const falso = crearClienteFalso();
    falso.responder('turnos', {
      data: [
        {
          id: 't',
          paciente_id: 'p1',
          fecha: '2026-12-15',
          hora_inicio: '10:00:00',
          honorario: 1,
          estado,
        },
      ],
      error: null,
    });
    const [turno] = await cargarTurnos(falso.cliente, PROF, { desde: 'a', hasta: 'b' }, pacientes);
    expect(turno?.cancelado).toBe(cancelado);
  });

  it('paciente que no está en la lista → "Paciente" y sin plan (no inventa datos)', async () => {
    const falso = crearClienteFalso();
    falso.responder('turnos', {
      data: [
        {
          id: 't',
          paciente_id: 'otro',
          fecha: '2026-12-15',
          hora_inicio: '10:00:00',
          honorario: 1,
          estado: 'confirmado',
        },
        {
          id: 'u',
          paciente_id: null,
          fecha: '2026-12-15',
          hora_inicio: '11:00:00',
          honorario: 1,
          estado: 'confirmado',
        },
      ],
      error: null,
    });
    const turnos = await cargarTurnos(falso.cliente, PROF, { desde: 'a', hasta: 'b' }, pacientes);
    expect(turnos.map((t) => [t.paciente, t.frecuencia])).toEqual([
      ['Paciente', null],
      ['Paciente', null],
    ]);
  });

  it('ordena por fecha y hora, cruzando meses', async () => {
    const falso = crearClienteFalso();
    const fila = (id: string, fecha: string, hora_inicio: string) => ({
      id,
      paciente_id: 'p1',
      fecha,
      hora_inicio,
      honorario: 1,
      estado: 'confirmado',
    });
    falso.responder('turnos', {
      data: [
        fila('c', '2027-01-01', '09:00:00'),
        fila('b', '2026-12-31', '18:00:00'),
        fila('a', '2026-12-31', '08:00:00'),
        fila('d', '2027-01-01', '10:30:00'),
      ],
      error: null,
    });
    const turnos = await cargarTurnos(falso.cliente, PROF, { desde: 'a', hasta: 'b' }, pacientes);
    expect(turnos.map((t) => t.id)).toEqual(['a', 'b', 'c', 'd']);
  });

  it('ante un error lanza ErrorDatosPanel con el texto fijo', async () => {
    const falso = crearClienteFalso();
    falso.responder('turnos', {
      data: null,
      error: { message: 'relation "turnos" does not exist' },
    });
    const error = await cargarTurnos(
      falso.cliente,
      PROF,
      { desde: 'a', hasta: 'b' },
      pacientes,
    ).catch((e: unknown) => e);
    expect(error).toBeInstanceOf(ErrorDatosPanel);
    expect((error as Error).message).toBe(MENSAJE);
    expect((error as Error).message).not.toContain('relation');
  });
});
