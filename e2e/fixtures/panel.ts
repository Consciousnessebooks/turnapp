// Datos ficticios del panel para e2e/panel.spec.ts (regla 10: solo fixtures). Reloj fijo en el
// martes 15 de diciembre de 2026, 10:30 de Buenos Aires.
import type { SupabaseFalso } from '../vigilancia';

export const AHORA = new Date('2026-12-15T13:30:00Z');
export const USUARIO = '00000000-0000-4000-8000-0000000000e2';
export const PROFESIONAL = '00000000-0000-4000-8000-0000000000f1';
export const CLAVE_SESION = 'sb-hszobstcatbyzijbdnpv-auth-token';

/** Columnas que el panel puede pedir (src/services/panel.ts); nada de notas, contacto ni tokens. */
export const COLUMNAS = {
  pacientes: 'id,apellido,nombre,honorario,activo,nombre_tutor',
  recurrencias:
    'paciente_id,tipo,dia_semana,hora_local,intervalo_semanas,semanas,vigente_desde,vigente_hasta',
  turnos: 'id,paciente_id,inicio,honorario,estado',
  turnos_eventos: 'turno_id',
} as const;

const PACIENTES = [
  {
    id: 'p1',
    apellido: 'García',
    nombre: 'Ana',
    honorario: 8500,
    activo: true,
    nombre_tutor: null,
  },
  {
    id: 'p2',
    // Nombre largo a propósito: no puede generar scroll horizontal en 360 px ni al 200 %.
    apellido: 'López de la Santísima Trinidad',
    nombre: 'María José de los Ángeles',
    honorario: '125000',
    activo: null,
    nombre_tutor: 'Pedro',
  },
  {
    id: 'p3',
    apellido: 'Pérez',
    nombre: 'Carlos',
    honorario: 9000,
    activo: false,
    nombre_tutor: null,
  },
];

/** Series vigentes (día ISO: 1 = lunes … 7 = domingo). */
const serie = (paciente_id: string, extra: Record<string, unknown>) => ({
  paciente_id,
  intervalo_semanas: null,
  semanas: null,
  vigente_desde: '2026-01-05',
  vigente_hasta: null,
  ...extra,
});

const RECURRENCIAS = [
  serie('p1', {
    tipo: 'cada_n_semanas',
    intervalo_semanas: 1,
    dia_semana: 2,
    hora_local: '10:00:00',
  }),
  serie('p2', { tipo: 'semanas_del_mes', semanas: [1, 3], dia_semana: 4, hora_local: '18:30:00' }),
  serie('p3', { tipo: 'mensual_ordinal', dia_semana: 1, hora_local: '09:00:00' }),
];

/** Instantes en UTC de horas de Argentina (UTC-3). */
const TURNOS = [
  {
    id: 't1',
    paciente_id: 'p1',
    inicio: '2026-12-15T13:00:00+00:00',
    honorario: 8500,
    estado: 'confirmado',
  },
  {
    id: 't2',
    paciente_id: 'p2',
    inicio: '2026-12-15T21:30:00+00:00',
    honorario: '125000',
    estado: 'confirmado',
  },
  {
    id: 't3',
    paciente_id: 'p3',
    inicio: '2026-12-15T12:00:00+00:00',
    honorario: 9000,
    estado: 'cancelado_profesional',
  },
  {
    id: 't4',
    paciente_id: 'p1',
    inicio: '2026-12-08T13:00:00+00:00',
    honorario: 8500,
    estado: 'confirmado',
  },
];

/** Respuestas del Supabase falso: rol profesional (sin admin), pacientes, series y turnos. */
export const SUPABASE_PANEL: SupabaseFalso = {
  '/rest/v1/super_admin': [],
  '/rest/v1/profesionales': [{ id: PROFESIONAL }],
  '/rest/v1/pacientes': PACIENTES,
  '/rest/v1/recurrencias': RECURRENCIAS,
  '/rest/v1/turnos': TURNOS,
  // El cancelado de Pérez es real: ningún conflicto descartado.
  '/rest/v1/turnos_eventos': [],
};

const base64url = (valor: unknown) => Buffer.from(JSON.stringify(valor)).toString('base64url');

/**
 * Sesión con la forma que guarda supabase-js. El access token se arma acá (sin firma válida: nada
 * lo verifica porque ningún pedido sale) para no dejar un JWT literal en el repo.
 */
export function sesionFalsa(ahora: Date = AHORA): string {
  const iat = Math.floor(ahora.getTime() / 1000);
  const exp = iat + 3600;
  const token = [
    base64url({ alg: 'HS256', typ: 'JWT' }),
    base64url({ sub: USUARIO, role: 'authenticated', aud: 'authenticated', iat, exp }),
    'firma-ficticia',
  ].join('.');
  return JSON.stringify({
    access_token: token,
    token_type: 'bearer',
    expires_in: 3600,
    expires_at: exp,
    refresh_token: 'refresh-ficticio',
    user: {
      id: USUARIO,
      aud: 'authenticated',
      role: 'authenticated',
      app_metadata: {},
      user_metadata: {},
    },
  });
}
