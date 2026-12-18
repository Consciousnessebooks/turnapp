import { diaCorto, fechaLarga, numeroDeDia, sumarDias } from '../../lib/fechas';
import styles from './TiraDeDias.module.css';

interface Props {
  lunes: string;
  hoy: string;
  elegido: string;
  conTurnos: ReadonlySet<string>;
  onElegir: (fecha: string) => void;
}

/**
 * Siete botones de lunes a domingo (§4.5): día abreviado, número y punto si hay turnos. El nombre
 * accesible empieza por el texto visible ("mié 16", WCAG 2.5.3) y sigue con la fecha larga.
 */
export function TiraDeDias({ lunes, hoy, elegido, conTurnos, onElegir }: Props) {
  const dias = Array.from({ length: 7 }, (_, i) => sumarDias(lunes, i));
  return (
    <div className={styles.tira} role="group" aria-label="Días de la semana">
      {dias.map((fecha) => {
        const clases = [
          styles.dia,
          fecha === hoy ? styles.hoy : '',
          fecha === elegido ? styles.elegido : '',
        ];
        const nombre = [
          `${diaCorto(fecha)} ${String(numeroDeDia(fecha))}`,
          fechaLarga(fecha),
          fecha === hoy ? 'hoy' : '',
          conTurnos.has(fecha) ? 'con turnos' : '',
        ]
          .filter(Boolean)
          .join(', ');
        return (
          <button
            key={fecha}
            type="button"
            className={clases.filter(Boolean).join(' ')}
            aria-pressed={fecha === elegido}
            aria-label={nombre}
            onClick={() => {
              onElegir(fecha);
            }}
          >
            <span className={styles.abreviado} aria-hidden="true">
              {diaCorto(fecha)}
            </span>{' '}
            <span className={styles.numero} aria-hidden="true">
              {numeroDeDia(fecha)}
            </span>
            <span
              className={conTurnos.has(fecha) ? styles.punto : styles.sinPunto}
              aria-hidden="true"
            />
          </button>
        );
      })}
    </div>
  );
}
