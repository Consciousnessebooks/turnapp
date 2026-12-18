import { Link } from 'react-router';
import styles from './Vitrina.module.css';

const PANTALLAS: readonly { ruta: string; nombre: string }[] = [
  { ruta: '/vitrina/panel/hoy', nombre: 'Panel del profesional: Hoy' },
  { ruta: '/vitrina/panel/agenda', nombre: 'Panel del profesional: Agenda' },
  { ruta: '/vitrina/panel/pacientes', nombre: 'Panel del profesional: Pacientes' },
  { ruta: '/vitrina/panel/alertas', nombre: 'Panel del profesional: Alertas' },
  { ruta: '/vitrina/panel/configuracion', nombre: 'Panel del profesional: Configuración' },
  { ruta: '/vitrina/admin/profesionales', nombre: 'Super Admin' },
  { ruta: '/vitrina/portal', nombre: 'Portal del paciente' },
];

/** Índice de la vitrina: un link por pantalla. */
export function IndiceVitrina() {
  return (
    <main className={styles.indice}>
      <h1 className={styles.titulo}>Pantallas de TURNAPP</h1>
      <p className={styles.bajada}>
        Todo lo que ves acá es inventado y nada se guarda. Sirve para revisar cómo se ven las
        pantallas antes de publicarlas.
      </p>
      <ul className={styles.lista}>
        {PANTALLAS.map(({ ruta, nombre }) => (
          <li key={ruta}>
            <Link to={ruta} className={styles.enlace}>
              {nombre}
            </Link>
          </li>
        ))}
      </ul>
    </main>
  );
}
