import { describe, expect, it } from 'vitest';
import { crearClienteFalso, type ClienteFalso } from '../test/clienteSupabaseFalso';
import {
  ErrorDatosPanel,
  cargarPacientes,
  cargarTurnos,
  nombreCompleto,
  planDeSerie,
  type PacientePanel,
} from './panel';

// Acceso a datos del panel sobre el esquema de la Fase 2 (N-20): `pacientes`, la serie vigente de
// `recurrencias` y `turnos` por instante. Solo las columnas que se muestran (regla 12: nada de
// notas, contacto, tokens ni suscripciones), filtros por profesional y rango, mapeo de tipos,
// exclusión de conflictos descartados (N-23) y errores sin detalle técnico. Sin red.

const PROF = 'prof-1';
const HOY = '2026-12-15';
const MENSAJE = 'No pudimos cargar tus datos. Revisá la conexión y volvé a intentar.';
const COLUMNAS_PACIENTES = 'id, apellido, nombre, honorario, activo, nombre_tutor';
const COLUMNAS_SERIES =
  'paciente_id, tipo, dia_semana, hora_local, intervalo_semanas, semanas, vigente_desde, vigente_hasta';
const COLUMNAS_TURNOS = 'id, paciente_id, inicio, honorario, estado';
const PROHIBIDAS = [
  'nota',
  'token',
  'suscripcion',
  'endpoint',
  'p256dh',
  'auth',
  'celular',
  'email',
  'telefono',
  'dni',
  'motivo',
  'detalle',
  'mensaje',
  '*',
];

function columnasDe(lista: string | undefined): string[] {
  return (lista ?? '').split(',').map((c) => c.trim());
}

function sinProhibidas(lista: string | undefined): void {
  const columnas = columnasDe(lista);
  for (const prohibida of PROHIBIDAS) {
    expect(
      columnas.some((c) => c.includes(prohibida)),
      prohibida,
    ).toBe(false);
  }
}

const filaPaciente = (extra: Record<string, unknown> = {}) => ({
  id: 'p1',
  apellido: 'García',
  nombre: 'Ana',
  honorario: 8500,
  activo: true,
  nombre_tutor: null,
  ...extra,
});

const serie = (extra: Record<string, unknown> = {}) => ({
  paciente_id: 'p1',
  tipo: 'cada_n_semanas',
  dia_semana: 2,
  hora_local: '10:00:00',
  intervalo_semanas: 1,
  semanas: null,
  vigente_desde: '2026-01-06',
  vigente_hasta: null,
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

function conDatos(pacientes: unknown[], series: unknown[]): ClienteFalso {
  const falso = crearClienteFalso();
  falso.responder('pacientes', { data: pacientes, error: null });
  falso.responder('recurrencias', { data: series, error: null });
  return falso;
}

describe('nombreCompleto', () => {
  it('"Apellido, Nombre" y sin coma colgada si falta una parte', () => {
    expect(nombreCompleto('García', 'Ana')).toBe('García, Ana');
    expect(nombreCompleto('García', '')).toBe('García');
    expect(nombreCompleto('', 'Ana')).toBe('Ana');
    expect(nombreCompleto('', '')).toBe('');
  });
});

describe('planDeSerie', () => {
  it.each([
    [{ tipo: 'cada_n_semanas', intervalo_semanas: 1 }, 'semanal'],
    [{ tipo: 'cada_n_semanas', intervalo_semanas: 2 }, 'quincenal'],
    [{ tipo: 'cada_n_semanas', intervalo_semanas: 8 }, 'bimestral'],
    [{ tipo: 'cada_n_semanas', intervalo_semanas: 12 }, 'trimestral'],
    // smallint que llega como texto
    [{ tipo: 'cada_n_semanas', intervalo_semanas: '2' }, 'quincenal'],
    [{ tipo: 'mensual_ordinal', ordinal: 1 }, 'mensual'],
    [{ tipo: 'mensual_ordinal', ordinal: -1 }, 'mensual'],
    [{ tipo: 'semanas_del_mes', semanas: [3] }, 'mensual'],
    [{ tipo: 'semanas_del_mes', semanas: [1, 3] }, 'quincenal'],
    [{ tipo: 'semanas_del_mes', semanas: [1, 2, 3] }, 'tres_por_mes'],
    [{ tipo: 'semanas_del_mes', semanas: [2, 3, 4] }, 'tres_por_mes'],
    [{ tipo: 'semanas_del_mes', semanas: [1, 2, 3, 4] }, 'semanal'],
  ] as const)('%j → %s', (fila, plan) => {
    expect(planDeSerie(fila)).toBe(plan);
  });

  it.each([
    // Sin equivalente en los planes de la UI: "Sin plan".
    [{ tipo: 'cada_n_semanas', intervalo_semanas: 3 }],
    [{ tipo: 'cada_n_semanas', intervalo_semanas: 4 }],
    [{ tipo: 'cada_n_semanas', intervalo_semanas: 6 }],
    [{ tipo: 'cada_n_semanas', intervalo_semanas: null }],
    [{ tipo: 'semanas_del_mes', semanas: [1, 2, 3, 4, 1] }],
    [{ tipo: 'semanas_del_mes', semanas: [] }],
    [{ tipo: 'semanas_del_mes', semanas: null }],
    [{ tipo: 'otro', intervalo_semanas: 1 }],
    [{ tipo: null }],
    [{}],
  ] as const)('%j → null', (fila) => {
    expect(planDeSerie(fila)).toBeNull();
  });
});

describe('cargarPacientes', () => {
  it('pide exactamente las columnas que muestra el panel, filtradas por profesional', async () => {
    const falso = conDatos([], []);
    await cargarPacientes(falso.cliente, PROF, HOY);
    expect(falso.consultas).toEqual([
      {
        tabla: 'pacientes',
        columnas: COLUMNAS_PACIENTES,
        filtros: [['profesional_id', PROF]],
        rangos: [],
        en: [],
        o: [],
      },
      {
        tabla: 'recurrencias',
        columnas: COLUMNAS_SERIES,
        filtros: [['profesional_id', PROF]],
        rangos: [],
        en: [],
        // Solo las que no terminaron antes de hoy: el historial no viaja.
        o: [`vigente_hasta.is.null,vigente_hasta.gte.${HOY}`],
      },
    ]);
    for (const c of falso.consultas) sinProhibidas(c.columnas);
  });

  it('mapea tipos de la base: numeric como texto, activo null, tutor en blanco, hora con segundos', async () => {
    const falso = conDatos(
      [
        filaPaciente(),
        filaPaciente({
          id: 'p2',
          apellido: 'López',
          nombre: 'María',
          honorario: '12000.50',
          activo: null,
          nombre_tutor: 'Pedro',
        }),
        filaPaciente({
          id: 'p3',
          apellido: 'Pérez',
          nombre: 'Carlos',
          honorario: null,
          activo: false,
          nombre_tutor: '   ',
        }),
        filaPaciente({
          id: 'p4',
          apellido: 'Sosa',
          nombre: 'Luis',
          honorario: 'no es un número',
          activo: undefined,
          nombre_tutor: '',
        }),
      ],
      [
        serie(),
        serie({
          paciente_id: 'p2',
          dia_semana: 4,
          hora_local: '18:30:00',
          intervalo_semanas: 2,
        }),
        serie({
          paciente_id: 'p3',
          tipo: 'mensual_ordinal',
          dia_semana: '1',
          hora_local: '09:00',
          intervalo_semanas: null,
        }),
      ],
    );
    const lista = await cargarPacientes(falso.cliente, PROF, HOY);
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
        frecuencia: 'mensual',
        diaSemana: 1,
        hora: '09:00',
        honorario: 0,
        activo: false,
        conTutor: false,
      }),
      // Sin serie: sin plan, sin día (-1) y sin hora.
      paciente({
        id: 'p4',
        apellido: 'Sosa',
        nombre: 'Luis',
        frecuencia: null,
        diaSemana: -1,
        hora: '',
        honorario: 0,
        activo: true,
        conTutor: false,
      }),
    ]);
  });

  it('día ISO 7 (domingo) → 0; ISO 1 (lunes) → 1; ISO 6 (sábado) → 6', async () => {
    const falso = conDatos(
      [
        filaPaciente({ id: 'a', apellido: 'A' }),
        filaPaciente({ id: 'b', apellido: 'B' }),
        filaPaciente({ id: 'c', apellido: 'C' }),
      ],
      [
        serie({ paciente_id: 'a', dia_semana: 7 }),
        serie({ paciente_id: 'b', dia_semana: 1 }),
        serie({ paciente_id: 'c', dia_semana: 6 }),
      ],
    );
    const lista = await cargarPacientes(falso.cliente, PROF, HOY);
    expect(lista.map((p) => [p.id, p.diaSemana])).toEqual([
      ['a', 0],
      ['b', 1],
      ['c', 6],
    ]);
  });

  it('serie con plan sin equivalente: "Sin plan" pero con día y hora', async () => {
    const falso = conDatos([filaPaciente()], [serie({ intervalo_semanas: 3 })]);
    const [p] = await cargarPacientes(falso.cliente, PROF, HOY);
    expect(p).toEqual(paciente({ frecuencia: null }));
  });

  it('cambio de plan: la vieja termina ayer y la nueva empieza hoy → la nueva', async () => {
    const falso = conDatos(
      [filaPaciente()],
      [
        serie({ intervalo_semanas: 2, vigente_hasta: '2026-12-14' }),
        serie({ dia_semana: 5, hora_local: '16:00:00', vigente_desde: HOY }),
      ],
    );
    const [p] = await cargarPacientes(falso.cliente, PROF, HOY);
    expect(p).toEqual(paciente({ frecuencia: 'semanal', diaSemana: 5, hora: '16:00' }));
  });

  it('cambio de plan desde mañana: hoy sigue la vieja (sin importar el orden de las filas)', async () => {
    const nueva = serie({ dia_semana: 5, hora_local: '16:00:00', vigente_desde: '2026-12-16' });
    const vieja = serie({ intervalo_semanas: 2, vigente_hasta: HOY });
    for (const filas of [
      [nueva, vieja],
      [vieja, nueva],
    ]) {
      const falso = conDatos([filaPaciente()], filas);
      const [p] = await cargarPacientes(falso.cliente, PROF, HOY);
      expect(p).toEqual(paciente({ frecuencia: 'quincenal' }));
    }
  });

  it('solo una serie futura: muestra esa serie (día, hora y plan) (N-25)', async () => {
    const falso = conDatos(
      [filaPaciente()],
      [
        serie({
          dia_semana: 5,
          hora_local: '16:00:00',
          intervalo_semanas: 2,
          vigente_desde: '2027-01-08',
        }),
      ],
    );
    const [p] = await cargarPacientes(falso.cliente, PROF, HOY);
    expect(p).toEqual(paciente({ frecuencia: 'quincenal', diaSemana: 5, hora: '16:00' }));
  });

  it('serie terminada antes de hoy no cuenta: paciente sin serie', async () => {
    const falso = conDatos([filaPaciente()], [serie({ vigente_hasta: '2026-12-14' })]);
    const [p] = await cargarPacientes(falso.cliente, PROF, HOY);
    expect(p).toEqual(paciente({ frecuencia: null, diaSemana: -1, hora: '' }));
  });

  it('la serie de un paciente no se le asigna a otro', async () => {
    const falso = conDatos(
      [filaPaciente(), filaPaciente({ id: 'p2', apellido: 'López' })],
      [serie({ paciente_id: 'p2', dia_semana: 3 })],
    );
    const lista = await cargarPacientes(falso.cliente, PROF, HOY);
    expect(lista.map((p) => [p.id, p.diaSemana])).toEqual([
      ['p1', -1],
      ['p2', 3],
    ]);
  });

  it('ordena por apellido A–Z con acentos y mayúsculas como en español', async () => {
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
    const falso = conDatos(
      apellidos.map((apellido, i) => filaPaciente({ id: `p${String(i)}`, apellido })),
      [],
    );
    const lista = await cargarPacientes(falso.cliente, PROF, HOY);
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
    const falso = conDatos(
      [
        filaPaciente({ id: 'a', apellido: 'García', nombre: 'Lucía' }),
        filaPaciente({ id: 'b', apellido: 'García', nombre: 'Ana' }),
      ],
      [],
    );
    const lista = await cargarPacientes(falso.cliente, PROF, HOY);
    expect(lista.map((p) => p.nombre)).toEqual(['Ana', 'Lucía']);
  });

  it.each(['pacientes', 'recurrencias'])(
    'error al leer %s → ErrorDatosPanel con el texto fijo, sin el detalle del servidor',
    async (tabla) => {
      const falso = crearClienteFalso();
      const detalle = `permission denied for table ${tabla} (42501) user 1234`;
      const otra = tabla === 'pacientes' ? 'recurrencias' : 'pacientes';
      falso.responder(tabla, { data: null, error: { message: detalle, code: '42501' } });
      falso.responder(otra, { data: [], error: null });
      const error = await cargarPacientes(falso.cliente, PROF, HOY).catch((e: unknown) => e);
      expect(error).toBeInstanceOf(ErrorDatosPanel);
      expect((error as Error).name).toBe('ErrorDatosPanel');
      expect((error as Error).message).toBe(MENSAJE);
      expect(JSON.stringify(error)).not.toContain('42501');
      expect((error as Error).message).not.toContain('permission');
      expect((error as Error & { cause?: unknown }).cause).toBeUndefined();
    },
  );
});

describe('cargarTurnos', () => {
  const pacientes = [
    paciente(),
    paciente({ id: 'p2', apellido: 'López', nombre: 'María', frecuencia: 'quincenal' }),
  ];
  const DIC = { desde: '2026-12-01', hasta: '2026-12-31' };

  const fila = (extra: Record<string, unknown> = {}) => ({
    id: 't',
    paciente_id: 'p1',
    inicio: '2026-12-15T13:00:00+00:00',
    honorario: 1,
    estado: 'confirmado',
    ...extra,
  });

  it('pide las columnas exactas, filtra por profesional y por instantes de Argentina', async () => {
    const falso = crearClienteFalso();
    falso.responder('turnos', { data: [], error: null });
    await cargarTurnos(falso.cliente, PROF, DIC, pacientes);
    expect(falso.consultas).toEqual([
      {
        tabla: 'turnos',
        columnas: COLUMNAS_TURNOS,
        filtros: [['profesional_id', PROF]],
        // Desde las 00:00 del 1/12 en Argentina (UTC-3) hasta antes de las 00:00 del 1/1.
        rangos: [
          ['gte', 'inicio', '2026-12-01T03:00:00.000Z'],
          ['lt', 'inicio', '2027-01-01T03:00:00.000Z'],
        ],
        en: [],
        o: [],
      },
    ]);
    sinProhibidas(falso.consultas[0]?.columnas);
  });

  it('un solo día y cruce de año', async () => {
    const falso = crearClienteFalso();
    falso.responder('turnos', { data: [], error: null });
    falso.responder('turnos', { data: [], error: null });
    await cargarTurnos(falso.cliente, PROF, { desde: HOY, hasta: HOY }, pacientes);
    await cargarTurnos(
      falso.cliente,
      PROF,
      { desde: '2026-12-28', hasta: '2027-01-03' },
      pacientes,
    );
    expect(falso.consultas.map((c) => c.rangos)).toEqual([
      [
        ['gte', 'inicio', '2026-12-15T03:00:00.000Z'],
        ['lt', 'inicio', '2026-12-16T03:00:00.000Z'],
      ],
      [
        ['gte', 'inicio', '2026-12-28T03:00:00.000Z'],
        ['lt', 'inicio', '2027-01-04T03:00:00.000Z'],
      ],
    ]);
  });

  it('mapea nombre y plan desde los pacientes, fecha y hora de Argentina, honorario numérico', async () => {
    const falso = crearClienteFalso();
    falso.responder('turnos', {
      data: [
        fila({
          id: 't1',
          paciente_id: 'p2',
          inicio: '2026-12-15T21:30:00+00:00',
          honorario: '12000',
        }),
        fila({ id: 't2', inicio: '2026-12-15T13:00:00+00:00', honorario: 8500 }),
      ],
      error: null,
    });
    const turnos = await cargarTurnos(falso.cliente, PROF, DIC, pacientes);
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

  it('23:30 de Argentina (02:30 UTC del día siguiente) es del día argentino', async () => {
    const falso = crearClienteFalso();
    falso.responder('turnos', {
      data: [fila({ inicio: '2026-12-16T02:30:00+00:00' })],
      error: null,
    });
    const [t] = await cargarTurnos(falso.cliente, PROF, { desde: HOY, hasta: HOY }, pacientes);
    expect([t?.fecha, t?.hora]).toEqual(['2026-12-15', '23:30']);
    // Y el instante cae dentro del rango pedido para el 15.
    const [gte, lte] = falso.consultas[0]?.rangos ?? [];
    expect('2026-12-16T02:30:00.000Z' >= String(gte?.[2])).toBe(true);
    expect(lte?.[0]).toBe('lt');
    expect('2026-12-16T02:30:00.000Z' < String(lte?.[2])).toBe(true);
    // Las 00:00 del día siguiente ya no entran (lt, no lte).
    expect('2026-12-16T03:00:00.000Z' < String(lte?.[2])).toBe(false);
  });

  it.each([
    ['cancelado_paciente', true],
    ['cancelado_profesional', true],
    ['cancelado_bloqueo', true],
    ['cancelado_cambio_plan', true],
    ['confirmado', false],
    ['realizado', false],
    ['ausente', false],
    ['no_cancelado', false],
    ['Cancelado', false],
    [null, false],
  ] as const)('estado %j → cancelado %s', async (estado, cancelado) => {
    const falso = crearClienteFalso();
    falso.responder('turnos', { data: [fila({ estado })], error: null });
    falso.responder('turnos_eventos', { data: [], error: null });
    const [turno] = await cargarTurnos(falso.cliente, PROF, DIC, pacientes);
    expect(turno?.cancelado).toBe(cancelado);
  });

  it('excluye los cancelados por conflicto descartado; consulta solo los ids cancelados', async () => {
    const falso = crearClienteFalso();
    falso.responder('turnos', {
      data: [
        fila({ id: 'ok', estado: 'confirmado' }),
        fila({ id: 'real', estado: 'cancelado_paciente', inicio: '2026-12-15T14:00:00+00:00' }),
        fila({ id: 'desc', estado: 'cancelado_profesional', inicio: '2026-12-15T20:00:00+00:00' }),
      ],
      error: null,
    });
    falso.responder('turnos_eventos', { data: [{ turno_id: 'desc' }], error: null });
    const turnos = await cargarTurnos(falso.cliente, PROF, DIC, pacientes);
    expect(turnos.map((t) => [t.id, t.cancelado])).toEqual([
      ['ok', false],
      ['real', true],
    ]);
    expect(falso.consultas[1]).toEqual({
      tabla: 'turnos_eventos',
      columnas: 'turno_id',
      filtros: [
        ['profesional_id', PROF],
        ['evento', 'conflicto_descartado'],
      ],
      rangos: [],
      en: [['turno_id', ['real', 'desc']]],
      o: [],
    });
    sinProhibidas(falso.consultas[1]?.columnas);
  });

  it('sin cancelados no consulta turnos_eventos', async () => {
    const falso = crearClienteFalso();
    falso.responder('turnos', {
      data: [fila({ id: 'a' }), fila({ id: 'b', estado: 'realizado' })],
      error: null,
    });
    await cargarTurnos(falso.cliente, PROF, DIC, pacientes);
    expect(falso.consultas.map((c) => c.tabla)).toEqual(['turnos']);
  });

  it('paciente que no está en la lista → "Paciente" y sin plan (no inventa datos)', async () => {
    const falso = crearClienteFalso();
    falso.responder('turnos', {
      data: [fila({ id: 't', paciente_id: 'otro' }), fila({ id: 'u', paciente_id: null })],
      error: null,
    });
    const turnos = await cargarTurnos(falso.cliente, PROF, DIC, pacientes);
    expect(turnos.map((t) => [t.paciente, t.frecuencia])).toEqual([
      ['Paciente', null],
      ['Paciente', null],
    ]);
  });

  it('ordena por fecha y hora de Argentina, cruzando año', async () => {
    const falso = crearClienteFalso();
    falso.responder('turnos', {
      data: [
        fila({ id: 'c', inicio: '2027-01-01T12:00:00+00:00' }),
        // 31/12 21:00 en Argentina, aunque en UTC ya es 2027.
        fila({ id: 'b', inicio: '2027-01-01T00:00:00+00:00' }),
        fila({ id: 'a', inicio: '2026-12-31T11:00:00+00:00' }),
        fila({ id: 'd', inicio: '2027-01-01T13:30:00+00:00' }),
      ],
      error: null,
    });
    const turnos = await cargarTurnos(falso.cliente, PROF, DIC, pacientes);
    expect(turnos.map((t) => [t.id, t.fecha, t.hora])).toEqual([
      ['a', '2026-12-31', '08:00'],
      ['b', '2026-12-31', '21:00'],
      ['c', '2027-01-01', '09:00'],
      ['d', '2027-01-01', '10:30'],
    ]);
  });

  it('error al leer turnos → ErrorDatosPanel con el texto fijo', async () => {
    const falso = crearClienteFalso();
    falso.responder('turnos', {
      data: null,
      error: { message: 'relation "turnos" does not exist' },
    });
    const error = await cargarTurnos(falso.cliente, PROF, DIC, pacientes).catch((e: unknown) => e);
    expect(error).toBeInstanceOf(ErrorDatosPanel);
    expect((error as Error).message).toBe(MENSAJE);
    expect((error as Error).message).not.toContain('relation');
    expect(falso.consultas.map((c) => c.tabla)).toEqual(['turnos']);
  });

  it('error al leer turnos_eventos → ErrorDatosPanel (no muestra descartados como cancelados)', async () => {
    const falso = crearClienteFalso();
    falso.responder('turnos', { data: [fila({ estado: 'cancelado_paciente' })], error: null });
    falso.responder('turnos_eventos', {
      data: null,
      error: { message: 'permission denied for table turnos_eventos', code: '42501' },
    });
    const error = await cargarTurnos(falso.cliente, PROF, DIC, pacientes).catch((e: unknown) => e);
    expect(error).toBeInstanceOf(ErrorDatosPanel);
    expect((error as Error).message).toBe(MENSAJE);
    expect(JSON.stringify(error)).not.toContain('42501');
  });
});
