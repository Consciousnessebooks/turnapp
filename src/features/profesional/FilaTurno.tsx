import type { CSSProperties } from 'react';
import { Clock } from 'lucide-react';
import { Badge } from '../../components/ui';
import { textoDeBadge } from '../../components/ui/badgeColores';
import { formatearARS } from '../../lib/moneda';
import { planDe } from '../../lib/planes';
import type { TurnoPanel } from '../../services/panel';
import styles from './FilaTurno.module.css';

type VarsPlan = CSSProperties & { '--plan-color': string; '--plan-icono': string };

/**
 * Turno en una lista (ApptRow, §4.5): borde y reloj con el color del plan, nombre, hora, plan y
 * honorario. Las acciones (mover, cancelar, realizado) llegan con la agenda en la Fase 4.
 */
export function FilaTurno({ turno }: { turno: TurnoPanel }) {
  const plan = planDe(turno.frecuencia);
  const vars: VarsPlan = { '--plan-color': plan.color, '--plan-icono': textoDeBadge(plan.color) };
  return (
    <li className={styles.fila} style={vars}>
      <span className={styles.icono} aria-hidden="true">
        <Clock size={18} />
      </span>
      <div className={styles.cuerpo}>
        <span className={styles.nombre}>{turno.paciente}</span>
        <span className={styles.detalle}>
          <span className={styles.hora}>{turno.hora}</span>
          <Badge color={plan.color}>{plan.etiqueta}</Badge>
          <span className={styles.monto}>{formatearARS(turno.honorario)}</span>
        </span>
      </div>
    </li>
  );
}
