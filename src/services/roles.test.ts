import { describe, expect, it } from 'vitest';
import { crearClienteFalso } from '../test/clienteSupabaseFalso';
import { resolverRol } from './roles';

const USER = '11111111-1111-4111-8111-111111111111';

describe('resolverRol', () => {
  it('fila en super_admin → admin, sin consultar profesionales', async () => {
    const falso = crearClienteFalso();
    falso.responder('super_admin', { data: { user_id: USER }, error: null });
    await expect(resolverRol(falso.cliente, USER)).resolves.toEqual({ tipo: 'admin' });
    expect(falso.consultas).toEqual([
      {
        tabla: 'super_admin',
        columnas: 'user_id',
        filtros: [['user_id', USER]],
        rangos: [],
        en: [],
        o: [],
      },
    ]);
  });

  it('fila en profesionales → profesional con su id', async () => {
    const falso = crearClienteFalso();
    falso.responder('profesionales', { data: { id: 'prof-1' }, error: null });
    await expect(resolverRol(falso.cliente, USER)).resolves.toEqual({
      tipo: 'profesional',
      profesionalId: 'prof-1',
    });
    expect(falso.consultas.map((c) => c.tabla)).toEqual(['super_admin', 'profesionales']);
    expect(falso.consultas[1]).toEqual({
      tabla: 'profesionales',
      columnas: 'id',
      filtros: [['user_id', USER]],
      rangos: [],
      en: [],
      o: [],
    });
  });

  it('sin fila en ninguna tabla → sin-acceso', async () => {
    const falso = crearClienteFalso();
    await expect(resolverRol(falso.cliente, USER)).resolves.toEqual({ tipo: 'sin-acceso' });
  });

  it('error al leer super_admin → lanza y no sigue', async () => {
    const falso = crearClienteFalso();
    const error = { code: 'PGRST301', message: 'JWT expired' };
    falso.responder('super_admin', { data: null, error });
    await expect(resolverRol(falso.cliente, USER)).rejects.toBe(error);
    expect(falso.consultas.map((c) => c.tabla)).toEqual(['super_admin']);
  });

  it('error al leer profesionales → lanza (no es "sin acceso")', async () => {
    const falso = crearClienteFalso();
    const error = { code: '42501', message: 'permission denied' };
    falso.responder('profesionales', { data: null, error });
    await expect(resolverRol(falso.cliente, USER)).rejects.toBe(error);
  });

  it('el error de super_admin gana aunque profesionales tenga fila', async () => {
    const falso = crearClienteFalso();
    falso.responder('super_admin', { data: null, error: { status: 503 } });
    falso.responder('profesionales', { data: { id: 'prof-1' }, error: null });
    await expect(resolverRol(falso.cliente, USER)).rejects.toEqual({ status: 503 });
  });
});
