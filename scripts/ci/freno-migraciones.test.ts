import { spawnSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { afterEach, describe, expect, it } from 'vitest';
import { buscarDestructivas, revisarMigracion, sentencias } from './freno-migraciones.ts';

const SCRIPT_SH = fileURLToPath(new URL('./freno-migraciones.sh', import.meta.url));
const SCRIPT_TS = fileURLToPath(new URL('./freno-migraciones.ts', import.meta.url));
const RAIZ_REPO = fileURLToPath(new URL('../..', import.meta.url));

const reglas = (sql: string) => buscarDestructivas(sql).map((h) => h.regla);

describe('buscarDestructivas', () => {
  it.each([
    ['drop table', 'drop table public.pacientes;'],
    ['drop table', 'DROP   TABLE\n  IF EXISTS public.pacientes;'],
    ['drop column', 'alter table public.turnos drop column notas;'],
    ['drop schema', 'drop schema legado;'],
    ['truncate', 'truncate public.turnos;'],
    ['truncate', 'truncate table public.turnos restart identity;'],
    ['delete from', 'delete from public.turnos where true;'],
    ['delete from', 'with x as (select 1) delete from public.turnos;'],
    ['alter table ... drop', 'alter table public.turnos\n  drop constraint turnos_pk;'],
    [
      'alter table ... drop',
      'alter table if exists only public.turnos alter column x drop not null;',
    ],
    ['drop materialized view', 'drop materialized view public.resumen;'],
    ['drop extension', 'drop extension pg_cron;'],
    ['drop sequence', 'drop sequence public.numero_seq;'],
    ['drop owned', 'drop owned by viejo;'],
    ['drop database', 'drop database postgres;'],
    ['drop ... cascade', 'drop type public.estado cascade;'],
    [
      'merge ... then delete',
      'merge into public.turnos t using x on t.id = x.id\n  when matched then delete;',
    ],
    ['drop policy', 'drop policy if exists leer on public.turnos;'],
    ['disable row level security', 'alter table public.turnos disable row level security;'],
    ['no force row level security', 'alter table public.turnos no force row level security;'],
    ['drop table', 'drop/**/table public.x;'],
    ['delete from', 'delete--c\nfrom public.x;'],
  ])('detecta %s en: %s', (regla, sql) => {
    expect(reglas(sql)).toContain(regla);
  });

  it('ignora los cuerpos de función entre $$ y $tag$', () => {
    const sql = `
create function interno.limpiar() returns void language plpgsql as $$
begin
  delete from public.suscripciones_push;
  truncate interno.limites;
end $$;
create function interno.otra() returns void language sql as $cuerpo$
  delete from public.intentos_vinculacion where true;
  drop table if exists x;
$cuerpo$;`;
    expect(buscarDestructivas(sql)).toEqual([]);
  });

  it('ignora el comando de un job de pg_cron entre $$', () => {
    const sql = `select cron.schedule('limpiar', '0 3 * * *',\n  $$delete from cron.job_run_details where end_time < now()$$);`;
    expect(buscarDestructivas(sql)).toEqual([]);
  });

  it('revisa los bloques do, que corren en la migración', () => {
    expect(reglas('do $$ begin delete from public.turnos; end $$;')).toEqual(['delete from']);
    expect(reglas('do language plpgsql $x$ begin truncate public.turnos; end $x$;')).toEqual([
      'truncate',
    ]);
    expect(reglas("do $$ begin execute 'drop table public.turnos'; end $$;")).toContain(
      'drop table',
    );
    expect(reglas('DO\n$$\nbegin\n  execute $q$drop schema legado$q$;\nend\n$$;')).toContain(
      'drop schema',
    );
  });

  it('ignora comentarios de línea y de bloque (anidados)', () => {
    const sql = `-- acá no hay drop table ni delete from
/* truncate /* anidado: drop schema x */ sigue el comentario: delete from t */
select 1;`;
    expect(buscarDestructivas(sql)).toEqual([]);
  });

  it('no confunde privilegios ni eventos de trigger con borrados', () => {
    const sql = `
revoke update, delete, truncate on public.admin_log from service_role;
grant select, insert, update, delete on public.turnos to authenticated;
alter default privileges in schema public revoke truncate on tables from anon;
create trigger admin_log_sin_truncate before truncate on public.admin_log
  for each statement execute function interno.prohibir();
create or replace trigger t after delete or truncate on public.x
  for each statement execute function interno.f();
comment on table public.x is 'nunca se hace delete from ni truncate';
create policy borrar on public.bloqueos for delete to authenticated using (true);`;
    expect(buscarDestructivas(sql)).toEqual([]);
  });

  it('no toma -- ni ; dentro de cadenas como fin de comentario o de sentencia', () => {
    const sql = "insert into t values ('a -- b; c');\ndelete from t;";
    const hallazgos = buscarDestructivas(sql);
    expect(hallazgos).toEqual([{ linea: 2, regla: 'delete from' }]);
  });

  it('informa la línea donde empieza la sentencia', () => {
    const sql =
      'select 1;\n\n-- comentario\ncreate function f() returns int language sql as $$\nselect 1\n$$;\n\n  drop table public.x;\n';
    expect(buscarDestructivas(sql)).toEqual([{ linea: 8, regla: 'drop table' }]);
  });

  it('merge con then update no frena', () => {
    const sql =
      'merge into public.turnos t using x on t.id = x.id when matched then update set estado = x.estado;';
    expect(buscarDestructivas(sql)).toEqual([]);
  });

  it.each([
    ["do language 'plpgsql' $$ begin delete from public.turnos; end $$;"],
    ['do language "plpgsql" $$ begin delete from public.turnos; end $$;'],
    ['do language plpgsql $cuerpo$ begin delete from public.turnos; end $cuerpo$;'],
    ['DO /* comentario */ LANGUAGE plpgsql\n$$ begin delete from public.turnos; end $$;'],
  ])('revisa el bloque do con cualquier cosa antes del cuerpo: %s', (sql) => {
    expect(reglas(sql)).toEqual(['delete from']);
  });

  it('falla cerrado con as$$ pegado (PostgreSQL lo lee como identificador)', () => {
    const sql = 'create function f() returns void language sql as$$ delete from public.t $$;';
    expect(reglas(sql)).toContain('delete from');
  });

  it("E'\\'' no desarma las cadenas: lo que sigue se revisa", () => {
    const sql = "select E'\\'';\ndelete from public.t;\nselect E'a\\'b' as x; truncate public.t;";
    expect(reglas(sql)).toEqual(['delete from', 'truncate']);
  });

  it('identificadores con $ no abren un cuerpo entre dólares', () => {
    const sentenciasLeidas = sentencias('select a$b$ from t; delete from t;');
    expect(sentenciasLeidas.map((s) => s.texto)).toEqual(['select a$b$ from t', 'delete from t']);
  });
});

describe('revisarMigracion', () => {
  const destructiva = 'drop table legado.pagos;\n';
  const decisiones = 'Textual de Martín: "sí". APROBADO-POR-MARTIN: 2027-01-05 PR #30\n';

  it('frena sin línea de aprobación', () => {
    const r = revisarMigracion('m.sql', destructiva, decisiones);
    expect(r.bloquea).toBe(true);
    expect(r.aprobacion).toBeNull();
  });

  it('pasa con la aprobación en la primera línea y su cita en DECISIONES.md', () => {
    const sql = `-- APROBADO-POR-MARTIN: 2027-01-05 PR #30\n${destructiva}`;
    const r = revisarMigracion('m.sql', sql, decisiones);
    expect(r.bloquea).toBe(false);
    expect(r.aprobacion).toBe('APROBADO-POR-MARTIN: 2027-01-05 PR #30');
  });

  it('frena si DECISIONES.md no cita ese PR (y #3 no vale por #30)', () => {
    const sql = `-- APROBADO-POR-MARTIN: 2027-01-05 PR #3\n${destructiva}`;
    const r = revisarMigracion('m.sql', sql, decisiones);
    expect(r.bloquea).toBe(true);
    expect(r.problemaAprobacion).toContain('no cita');
  });

  it('frena si la fecha de la cita es otra', () => {
    const sql = `-- APROBADO-POR-MARTIN: 2027-01-06 PR #30\n${destructiva}`;
    expect(revisarMigracion('m.sql', sql, decisiones).bloquea).toBe(true);
  });

  it('frena si la aprobación no está en la primera línea', () => {
    const sql = `-- migración de contracción\n-- APROBADO-POR-MARTIN: 2027-01-05 PR #30\n${destructiva}`;
    const r = revisarMigracion('m.sql', sql, decisiones);
    expect(r.bloquea).toBe(true);
    expect(r.problemaAprobacion).toContain('primera');
  });

  it.each(['AAAA-MM-DD PR #n', '2027-02-30 PR #30', '2027-01-05 PR 30', '2027-01-05 #30'])(
    'frena con una línea de aprobación mal formada: %s',
    (cita) => {
      const sql = `-- APROBADO-POR-MARTIN: ${cita}\n${destructiva}`;
      const extra = `${decisiones}APROBADO-POR-MARTIN: ${cita}\n`;
      expect(revisarMigracion('m.sql', sql, extra).bloquea).toBe(true);
    },
  );

  it('frena con una línea de aprobación precedida por BOM', () => {
    const sql = `\uFEFF-- APROBADO-POR-MARTIN: 2027-01-05 PR #30\n${destructiva}`;
    const r = revisarMigracion('m.sql', sql, decisiones);
    expect(r.bloquea).toBe(true);
    expect(r.problemaAprobacion).toContain('primera');
  });

  it('pasa una migración aditiva sin aprobación', () => {
    const sql =
      'create table public.x (id uuid primary key);\nalter table public.x add column y int;\n';
    const r = revisarMigracion('m.sql', sql, '');
    expect(r.bloquea).toBe(false);
    expect(r.hallazgos).toEqual([]);
  });
});

// Integración: el .sh en un repo git temporal, como corre en CI.
const temporales: string[] = [];

afterEach(() => {
  for (const dir of temporales.splice(0)) rmSync(dir, { recursive: true, force: true });
});

function git(cwd: string, ...args: string[]): string {
  const r = spawnSync('git', args, { cwd, encoding: 'utf8' });
  if (r.status !== 0) throw new Error(`git ${args.join(' ')}: ${r.stderr}`);
  return r.stdout.trim();
}

function repo(archivos: Record<string, string>): { dir: string; base: string } {
  const dir = mkdtempSync(join(tmpdir(), 'freno-'));
  temporales.push(dir);
  git(dir, 'init', '-q', '-b', 'main');
  git(dir, 'config', 'user.email', 'prueba@ejemplo.test');
  git(dir, 'config', 'user.name', 'Prueba');
  git(dir, 'config', 'commit.gpgsign', 'false');
  escribir(dir, {
    // El .ts real, para que el .sh lo encuentre en la raíz del repo temporal.
    'scripts/ci/freno-migraciones.ts': readFileSync(SCRIPT_TS, 'utf8'),
    'docs/DECISIONES.md': '# DECISIONES\n',
    'supabase/migrations/20260101000000_vieja.sql':
      'create function f() returns void language sql as $$ delete from t $$;\n',
    ...archivos,
  });
  git(dir, 'add', '-A');
  git(dir, 'commit', '-q', '-m', 'base');
  return { dir, base: git(dir, 'rev-parse', 'HEAD') };
}

function escribir(dir: string, archivos: Record<string, string>) {
  for (const [ruta, contenido] of Object.entries(archivos)) {
    const completa = join(dir, ruta);
    mkdirSync(dirname(completa), { recursive: true });
    writeFileSync(completa, contenido);
  }
}

function commit(dir: string, archivos: Record<string, string>) {
  escribir(dir, archivos);
  git(dir, 'add', '-A');
  git(dir, 'commit', '-q', '-m', 'cambio');
}

function correr(cwd: string, ...args: string[]) {
  const r = spawnSync('bash', [SCRIPT_SH, ...args], { cwd, encoding: 'utf8' });
  return { codigo: r.status, salida: r.stdout + r.stderr };
}

describe('scripts/ci/freno-migraciones.sh', () => {
  it('frena una migración nueva con delete from fuera de funciones', () => {
    const { dir, base } = repo({});
    commit(dir, { 'supabase/migrations/20270101000000_borra.sql': 'delete from public.turnos;\n' });
    const { codigo, salida } = correr(dir, '--base', base);
    expect(codigo, salida).toBe(1);
    expect(salida).toContain('supabase/migrations/20270101000000_borra.sql:1 — delete from');
  });

  it('pasa la misma migración aprobada y citada', () => {
    const { dir, base } = repo({});
    commit(dir, {
      'supabase/migrations/20270101000000_borra.sql':
        '-- APROBADO-POR-MARTIN: 2027-01-05 PR #30\ndelete from public.turnos;\n',
      'docs/DECISIONES.md': '# DECISIONES\nAPROBADO-POR-MARTIN: 2027-01-05 PR #30\n',
    });
    const { codigo, salida } = correr(dir, '--base', base);
    expect(codigo, salida).toBe(0);
    expect(salida).toContain('aprobada');
  });

  it('solo mira las migraciones nuevas respecto de la base', () => {
    const { dir, base } = repo({ 'supabase/migrations/20260102000000_vieja.sql': 'truncate t;\n' });
    commit(dir, { 'supabase/migrations/20270101000000_nueva.sql': 'create table x (id int);\n' });
    const { codigo, salida } = correr(dir, '--base', base);
    expect(codigo, salida).toBe(0);
    expect(salida).toContain('ok: supabase/migrations/20270101000000_nueva.sql');
    expect(salida).not.toContain('20260102000000_vieja.sql');
  });

  it('revisa también una migración existente que se modifica', () => {
    const { dir, base } = repo({});
    commit(dir, { 'supabase/migrations/20260101000000_vieja.sql': 'drop schema legado;\n' });
    expect(correr(dir, '--base', base).codigo).toBe(1);
  });

  it('revisa una migración renombrada', () => {
    const { dir, base } = repo({ 'supabase/migrations/20260102000000_vieja.sql': 'truncate t;\n' });
    git(
      dir,
      'mv',
      'supabase/migrations/20260102000000_vieja.sql',
      'supabase/migrations/20270101000000_otra.sql',
    );
    git(dir, 'commit', '-q', '-m', 'renombre');
    const { codigo, salida } = correr(dir, '--base', base);
    expect(codigo, salida).toBe(1);
    expect(salida).toContain('20270101000000_otra.sql:1 — truncate');
  });

  it('con una aprobada y otra no, sale 1 y frena solo la segunda', () => {
    const { dir, base } = repo({});
    commit(dir, {
      'supabase/migrations/20270101000000_aprobada.sql':
        '-- APROBADO-POR-MARTIN: 2027-01-05 PR #30\ndrop table legado.pagos;\n',
      'supabase/migrations/20270102000000_sin_aprobar.sql': 'drop table legado.turnos;\n',
      'docs/DECISIONES.md': '# DECISIONES\nAPROBADO-POR-MARTIN: 2027-01-05 PR #30\n',
    });
    const { codigo, salida } = correr(dir, '--base', base);
    expect(codigo, salida).toBe(1);
    const frenos = salida.split('\n').filter((l) => l.startsWith('FRENO'));
    expect(frenos, salida).toEqual([
      'FRENO: supabase/migrations/20270102000000_sin_aprobar.sql:1 — drop table',
    ]);
    expect(salida).toContain('1 migración(es) destructiva(s) sin aprobación');
  });

  it('con una lista explícita de archivos, una destructiva sale 1', () => {
    const { dir } = repo({
      'supabase/migrations/20270101000000_a.sql': 'create table a (id int);\n',
      'supabase/migrations/20270102000000_b.sql': 'delete from a;\n',
    });
    const { codigo, salida } = correr(
      dir,
      'supabase/migrations/20270101000000_a.sql',
      'supabase/migrations/20270102000000_b.sql',
    );
    expect(codigo, salida).toBe(1);
    expect(salida).toContain('FRENO: supabase/migrations/20270102000000_b.sql:1 — delete from');
  });

  it.each(['', '0000000000000000000000000000000000000000'])(
    'sin base (%j) revisa todas',
    (base) => {
      const { dir } = repo({ 'supabase/migrations/20260102000000_vieja.sql': 'truncate t;\n' });
      const { codigo, salida } = correr(dir, '--base', base);
      expect(codigo, salida).toBe(1);
      expect(salida).toContain('todas');
    },
  );

  it('falla cerrado si el commit base no existe', () => {
    const { dir } = repo({});
    const { codigo, salida } = correr(dir, '--base', 'deadbeefdeadbeefdeadbeefdeadbeefdeadbeef');
    expect(codigo, salida).toBe(2);
  });

  it('falla cerrado si un archivo pedido no existe', () => {
    const { dir } = repo({});
    const { codigo, salida } = correr(dir, 'supabase/migrations/no_existe.sql');
    expect(codigo, salida).toBe(2);
  });

  it('pasa sin migraciones nuevas', () => {
    const { dir, base } = repo({});
    commit(dir, { 'README.md': 'nada\n' });
    const { codigo, salida } = correr(dir, '--base', base);
    expect(codigo, salida).toBe(0);
    expect(salida).toContain('no hay migraciones nuevas');
  });

  it('pasa sobre todas las migraciones del repo real', () => {
    const { codigo, salida } = correr(RAIZ_REPO, '--todas');
    expect(codigo, salida).toBe(0);
  });
});
