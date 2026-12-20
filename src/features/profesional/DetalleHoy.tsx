import { Btn, Modal } from '../../components/ui';
import { fechaLarga, mesYAnio, nombreDeDia } from '../../lib/fechas';
import { formatearARS } from '../../lib/moneda';
import { planDe } from '../../lib/planes';
import { nombreCompleto } from '../../services/panel';
import type { DatosDelMes } from './usePanelDatos';
import styles from './Panel.module.css';

export type Detalle = 'hoy' | 'pacientes' | 'total' | 'cancelados';

const sesiones = (n: number) => (n === 1 ? '1 sesión' : `${String(n)} sesiones`);

interface Props {
  detalle: Detalle;
  datos: DatosDelMes;
  onClose: () => void;
}

/** Drilldown de las tarjetas de Hoy (§4.5). */
export function DetalleHoy({ detalle, datos, onClose }: Props) {
  const activos = datos.turnos.filter((t) => !t.cancelado);
  const cerrar = (
    <div className={styles.accionesModal}>
      <Btn variant="ghost" full onClick={onClose}>
        Cerrar
      </Btn>
    </div>
  );

  if (detalle === 'total') {
    const total = activos.reduce((suma, t) => suma + t.honorario, 0);
    return (
      <Modal title="Total del mes" onClose={onClose}>
        <p className={styles.montoGrande}>{formatearARS(total)}</p>
        <p className={styles.bajada}>
          {sesiones(activos.length)} en {mesYAnio(datos.hoy)}
        </p>
        {cerrar}
      </Modal>
    );
  }

  if (detalle === 'pacientes') {
    const pacientes = datos.pacientes.filter((p) => p.activo);
    return (
      <Modal title={`Pacientes activos (${String(pacientes.length)})`} onClose={onClose}>
        {pacientes.length === 0 ? (
          <p className={styles.bajada}>Todavía no cargaste pacientes.</p>
        ) : (
          <ul className={styles.listaModal}>
            {pacientes.map((p) => (
              <li key={p.id} className={styles.itemModal}>
                <span>
                  <span className={styles.itemNombre}>{nombreCompleto(p.apellido, p.nombre)}</span>
                  <span className={styles.itemDetalle}>
                    {[planDe(p.frecuencia).etiqueta, `${nombreDeDia(p.diaSemana)} ${p.hora}`.trim()]
                      .filter(Boolean)
                      .join(' · ')}
                  </span>
                </span>
                <span className={styles.itemMonto}>{formatearARS(p.honorario)}</span>
              </li>
            ))}
          </ul>
        )}
        {cerrar}
      </Modal>
    );
  }

  const cancelados = detalle === 'cancelados';
  const lista = cancelados
    ? datos.turnos.filter((t) => t.cancelado)
    : activos.filter((t) => t.fecha === datos.hoy);
  const titulo = cancelados ? `Cancelados (${String(lista.length)})` : 'Turnos de hoy';
  const vacio = cancelados ? 'Sin cancelaciones este mes.' : 'No tenés turnos hoy.';
  return (
    <Modal title={titulo} onClose={onClose}>
      {lista.length === 0 ? (
        <p className={styles.bajada}>{vacio}</p>
      ) : (
        <ul className={styles.listaModal}>
          {lista.map((t) => (
            <li key={t.id} className={styles.itemModal}>
              <span>
                <span className={styles.itemNombre}>{t.paciente}</span>
                <span className={styles.itemDetalle}>
                  {cancelados ? `${fechaLarga(t.fecha)}, ${t.hora}` : t.hora}
                </span>
              </span>
              {cancelados ? null : (
                <span className={styles.itemMonto}>{formatearARS(t.honorario)}</span>
              )}
            </li>
          ))}
        </ul>
      )}
      {cerrar}
    </Modal>
  );
}
