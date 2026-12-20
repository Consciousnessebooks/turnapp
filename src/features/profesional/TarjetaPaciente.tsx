import type { CSSProperties } from 'react';
import { Users } from 'lucide-react';
import { Badge } from '../../components/ui';
import { textoDeBadge } from '../../components/ui/badgeColores';
import { nombreDeDia } from '../../lib/fechas';
import { formatearARS } from '../../lib/moneda';
import { planDe } from '../../lib/planes';
import { nombreCompleto, type PacientePanel } from '../../services/panel';
import styles from './FilaTurno.module.css';

type VarsPlan = CSSProperties & { '--plan-color': string; '--plan-icono': string };

/**
 * Tarjeta de paciente (§4.5): plan, "Apellido, Nombre", horario fijo, badges y honorario. Las
 * acciones (Portal, Editar, Avisar) y el estado del acceso llegan en las Fases 4 y 5.
 */
export function TarjetaPaciente({ paciente }: { paciente: PacientePanel }) {
  const plan = planDe(paciente.frecuencia);
  const vars: VarsPlan = { '--plan-color': plan.color, '--plan-icono': textoDeBadge(plan.color) };
  return (
    <li className={styles.fila} style={vars}>
      <span className={styles.icono} aria-hidden="true">
        <Users size={18} />
      </span>
      <div className={styles.cuerpo}>
        <span className={styles.nombre}>{nombreCompleto(paciente.apellido, paciente.nombre)}</span>
        <span className={styles.detalle}>
          <span className={styles.hora}>
            {paciente.diaSemana < 0 ? (
              'Sin día fijo'
            ) : (
              <>
                <span className={styles.capital}>{nombreDeDia(paciente.diaSemana)}</span>{' '}
                {paciente.hora}
              </>
            )}
          </span>
          <Badge color={plan.color}>{plan.etiqueta}</Badge>
          {paciente.conTutor ? <Badge color="var(--warning)">Tutor</Badge> : null}
          {paciente.activo ? null : <Badge color="var(--plan-sin)">De baja</Badge>}
        </span>
      </div>
      <span className={styles.montoDestacado}>{formatearARS(paciente.honorario)}</span>
    </li>
  );
}
