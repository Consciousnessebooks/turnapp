import { useId, useState } from 'react';
import { Search, Users } from 'lucide-react';
import { nombreDeDia } from '../../lib/fechas';
import { OPCIONES_PLAN } from '../../lib/planes';
import { nombreCompleto, type PacientePanel } from '../../services/panel';
import { EstadoVacio } from './EstadoVacio';
import { TarjetaPaciente } from './TarjetaPaciente';
import styles from './Panel.module.css';

type Orden = 'apellido' | 'mayor' | 'menor';

/** Días en el orden de la semana laboral (0 = domingo, al final). */
const DIAS_FILTRO = [1, 2, 3, 4, 5, 6, 0] as const;
const conMayuscula = (texto: string) => texto.charAt(0).toUpperCase() + texto.slice(1);

const normalizar = (texto: string) =>
  texto
    .normalize('NFD')
    .replace(/\p{Diacritic}/gu, '')
    .toLowerCase();

export function filtrarPacientes(
  pacientes: readonly PacientePanel[],
  busqueda: string,
  plan: string,
  orden: Orden,
  dia = 'todos',
): PacientePanel[] {
  const buscado = normalizar(busqueda.trim());
  const lista = pacientes.filter(
    (p) =>
      (plan === 'todos' || p.frecuencia === plan) &&
      (dia === 'todos' || p.diaSemana === Number(dia)) &&
      (!buscado || normalizar(nombreCompleto(p.apellido, p.nombre)).includes(buscado)),
  );
  if (orden === 'mayor') return lista.sort((a, b) => b.honorario - a.honorario);
  if (orden === 'menor') return lista.sort((a, b) => a.honorario - b.honorario);
  return lista; // ya vienen por apellido A–Z
}

const pacientesEnTexto = (n: number) => (n === 1 ? '1 paciente' : `${String(n)} pacientes`);

/** Pestaña Pacientes (§4.5): búsqueda, filtros "Sesiones por mes" y "Día", orden y tarjetas. */
export function TabPacientes({ pacientes }: { pacientes: readonly PacientePanel[] }) {
  const [busqueda, setBusqueda] = useState('');
  const [plan, setPlan] = useState('todos');
  const [dia, setDia] = useState('todos');
  const [orden, setOrden] = useState<Orden>('apellido');
  const id = useId();
  const lista = filtrarPacientes(pacientes, busqueda, plan, orden, dia);

  return (
    <>
      <div className={styles.encabezado}>
        <h1 className={styles.titulo}>Pacientes</h1>
      </div>

      <div className={styles.filtros}>
        <div className={styles.buscador}>
          <Search size={16} aria-hidden="true" className={styles.buscadorIcono} />
          <label htmlFor={`${id}-buscar`} className={styles.oculto}>
            Buscar por apellido
          </label>
          <input
            id={`${id}-buscar`}
            type="search"
            className={styles.buscadorCampo}
            placeholder="Buscar por apellido..."
            value={busqueda}
            onChange={(e) => {
              setBusqueda(e.target.value);
            }}
          />
        </div>
        <label htmlFor={`${id}-plan`} className={styles.oculto}>
          Sesiones por mes
        </label>
        <select
          id={`${id}-plan`}
          className={styles.selector}
          value={plan}
          onChange={(e) => {
            setPlan(e.target.value);
          }}
        >
          <option value="todos">Todas</option>
          {OPCIONES_PLAN.map((o) => (
            <option key={o.valor} value={o.valor}>
              {o.etiqueta}
            </option>
          ))}
        </select>
        <label htmlFor={`${id}-dia`} className={styles.oculto}>
          Día de la semana
        </label>
        <select
          id={`${id}-dia`}
          className={styles.selector}
          value={dia}
          onChange={(e) => {
            setDia(e.target.value);
          }}
        >
          <option value="todos">Todos los días</option>
          {DIAS_FILTRO.map((d) => (
            <option key={d} value={String(d)}>
              {conMayuscula(nombreDeDia(d))}
            </option>
          ))}
        </select>
        <label htmlFor={`${id}-orden`} className={styles.oculto}>
          Ordenar
        </label>
        <select
          id={`${id}-orden`}
          className={styles.selector}
          value={orden}
          onChange={(e) => {
            setOrden(e.target.value as Orden);
          }}
        >
          <option value="apellido">Apellido A–Z</option>
          <option value="mayor">Mayor honorario</option>
          <option value="menor">Menor honorario</option>
        </select>
      </div>

      <p className={styles.contador} role="status">
        {pacientesEnTexto(lista.length)}
      </p>
      {lista.length === 0 ? (
        <EstadoVacio
          icono={Users}
          titulo={
            pacientes.length === 0
              ? 'Todavía no cargaste pacientes'
              : 'Ningún paciente coincide con la búsqueda'
          }
        />
      ) : (
        <ul className={styles.lista}>
          {lista.map((p) => (
            <TarjetaPaciente key={p.id} paciente={p} />
          ))}
        </ul>
      )}
    </>
  );
}
