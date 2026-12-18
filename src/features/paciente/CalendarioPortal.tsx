import { diaDeSemana, horaCorta, nombreDeDia, rangoDelMes, sumarDias } from '../../lib/fechas';
import type { TurnoPortal } from './turnosPortal';
import styles from './CalendarioPortal.module.css';

const INICIALES = ['D', 'L', 'M', 'X', 'J', 'V', 'S'] as const;

export interface CalendarioPortalProps {
  /** Primer día del mes ('AAAA-MM-01'). */
  mes: string;
  /** Turnos vigentes (sin cancelados) del mes. */
  turnos: readonly TurnoPortal[];
  /** Hoy en Argentina ('AAAA-MM-DD'). */
  hoy: string;
}

/** Semanas del mes de domingo a sábado; `null` en los huecos antes del 1 y después del último. */
function semanasDelMes(mes: string): (string | null)[][] {
  const { desde, hasta } = rangoDelMes(mes);
  const celdas: (string | null)[] = Array.from({ length: diaDeSemana(desde) }, () => null);
  for (let d = desde; d <= hasta; d = sumarDias(d, 1)) celdas.push(d);
  while (celdas.length % 7 !== 0) celdas.push(null);
  return Array.from({ length: celdas.length / 7 }, (_, i) => celdas.slice(i * 7, i * 7 + 7));
}

/**
 * Calendario del portal (§4.6): 7 columnas D L M X J V S, días con turno resaltados. Es una tabla
 * para que el lector de pantalla diga el día de la semana; las iniciales se leen completas.
 */
export function CalendarioPortal({ mes, turnos, hoy }: CalendarioPortalProps) {
  const horasPorDia = new Map<string, string[]>();
  for (const t of turnos) {
    horasPorDia.set(t.fecha, [...(horasPorDia.get(t.fecha) ?? []), horaCorta(t.hora)]);
  }
  return (
    <table className={styles.tabla}>
      <caption className={styles.oculto}>Días con turno resaltados</caption>
      <thead>
        <tr>
          {INICIALES.map((inicial, i) => (
            <th key={inicial} scope="col" className={styles.encabezado}>
              <span aria-hidden="true">{inicial}</span>
              <span className={styles.oculto}>{nombreDeDia(i)}</span>
            </th>
          ))}
        </tr>
      </thead>
      <tbody>
        {semanasDelMes(mes).map((semana) => (
          <tr key={semana.find(Boolean) ?? ''}>
            {semana.map((fecha, i) => {
              if (!fecha) return <td key={`vacio-${String(i)}`} />;
              const horas = horasPorDia.get(fecha);
              const clases = [
                styles.dia,
                horas ? styles.conTurno : '',
                fecha === hoy ? styles.hoy : '',
              ].join(' ');
              return (
                <td key={fecha}>
                  <span className={clases} aria-current={fecha === hoy ? 'date' : undefined}>
                    {Number(fecha.slice(8))}
                    {horas ? (
                      <span className={styles.oculto}>, turno a las {horas.join(' y a las ')}</span>
                    ) : null}
                  </span>
                </td>
              );
            })}
          </tr>
        ))}
      </tbody>
    </table>
  );
}
