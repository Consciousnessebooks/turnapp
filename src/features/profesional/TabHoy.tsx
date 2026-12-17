import { useState } from 'react';
import { Calendar, CheckCircle, DollarSign, Users, XCircle } from 'lucide-react';
import { StatCard } from '../../components/ui';
import { fechaLarga, horaEnZona, saludoPorHora } from '../../lib/fechas';
import { formatearARS } from '../../lib/moneda';
import { DetalleHoy, type Detalle } from './DetalleHoy';
import { EstadoVacio } from './EstadoVacio';
import { FilaTurno } from './FilaTurno';
import type { DatosDelMes } from './usePanelDatos';
import styles from './Panel.module.css';

const turnosEnTexto = (n: number) => (n === 1 ? '1 turno' : `${String(n)} turnos`);

/** Pestaña Hoy (§4.5): saludo, fecha, 4 tarjetas con detalle y los turnos de hoy. */
export function TabHoy({ datos }: { datos: DatosDelMes }) {
  const [detalle, setDetalle] = useState<Detalle | null>(null);
  const activos = datos.turnos.filter((t) => !t.cancelado);
  const deHoy = activos.filter((t) => t.fecha === datos.hoy);
  const cancelados = datos.turnos.filter((t) => t.cancelado);
  const pacientesActivos = datos.pacientes.filter((p) => p.activo);
  const total = activos.reduce((suma, t) => suma + t.honorario, 0);

  return (
    <>
      <div className={styles.encabezado}>
        <h1 className={styles.titulo}>{saludoPorHora(horaEnZona())}</h1>
        <p className={styles.bajada}>
          <span className={styles.capital}>{fechaLarga(datos.hoy)}</span>
          {` · ${turnosEnTexto(deHoy.length)} hoy`}
        </p>
      </div>

      <div className={styles.tarjetas}>
        <StatCard
          icon={Calendar}
          label="Turnos hoy"
          value={deHoy.length}
          color="var(--primary)"
          abreDialogo
          onClick={() => {
            setDetalle('hoy');
          }}
        />
        <StatCard
          icon={Users}
          label="Pacientes activos"
          value={pacientesActivos.length}
          color="var(--success)"
          abreDialogo
          onClick={() => {
            setDetalle('pacientes');
          }}
        />
        <StatCard
          icon={DollarSign}
          label="Total del mes"
          value={formatearARS(total)}
          color="var(--warning)"
          abreDialogo
          onClick={() => {
            setDetalle('total');
          }}
        />
        <StatCard
          icon={XCircle}
          label="Cancelados"
          value={cancelados.length}
          color="var(--danger)"
          abreDialogo
          onClick={() => {
            setDetalle('cancelados');
          }}
        />
      </div>

      <h2 className={styles.subtitulo}>Turnos de hoy</h2>
      {deHoy.length === 0 ? (
        <EstadoVacio icono={CheckCircle} titulo="No tenés turnos hoy" />
      ) : (
        <ul className={styles.lista}>
          {deHoy.map((t) => (
            <FilaTurno key={t.id} turno={t} />
          ))}
        </ul>
      )}

      {detalle ? (
        <DetalleHoy
          detalle={detalle}
          datos={datos}
          onClose={() => {
            setDetalle(null);
          }}
        />
      ) : null}
    </>
  );
}
