import { MessageCircle } from 'lucide-react';
import { Btn } from '../../components/ui';
import { linkWhatsApp } from '../../lib/contacto';
import { fechaLarga, horaCorta, numeroDeDia } from '../../lib/fechas';
import { formatearARS } from '../../lib/moneda';
import { mensajeWhatsApp, textoHoras, type SituacionTurno, type TurnoPortal } from './turnosPortal';
import styles from './TarjetaTurnoPortal.module.css';

export interface TarjetaTurnoPortalProps {
  turno: TurnoPortal;
  situacion: SituacionTurno;
  /** Honorario a mostrar (el del turno o el precio por sesión). */
  monto: number;
  anticipacionHoras: number;
  celularProfesional?: string | null | undefined;
  /** Orden en la lista, para escalonar la animación de entrada. */
  indice: number;
  onCancelar: (turno: TurnoPortal) => void;
}

/**
 * Tarjeta de un turno (§4.6): cuadrado con el número del día, día completo sin abreviar,
 * "10:00 · $ 8.500" y la acción que corresponde. Si falta menos que la anticipación mínima no hay
 * botón deshabilitado: se explica por qué y se ofrece escribirle al profesional.
 */
export function TarjetaTurnoPortal({
  turno,
  situacion,
  monto,
  anticipacionHoras,
  celularProfesional,
  indice,
  onCancelar,
}: TarjetaTurnoPortalProps) {
  const cancelado = situacion === 'cancelado';
  const whatsapp =
    situacion === 'tarde' ? linkWhatsApp(celularProfesional, mensajeWhatsApp(turno)) : null;
  return (
    <li
      className={[styles.tarjeta, cancelado || situacion === 'pasado' ? styles.apagado : ''].join(
        ' ',
      )}
      style={{ animationDelay: `${String(Math.min(indice, 10) * 0.03)}s` }}
    >
      <div className={styles.fila}>
        <span className={styles.cuadrado} aria-hidden="true">
          {numeroDeDia(turno.fecha)}
        </span>
        <div className={styles.datos}>
          <p className={styles.dia}>{fechaLarga(turno.fecha)}</p>
          <p className={styles.detalle}>
            {horaCorta(turno.hora)} · {formatearARS(monto)}
          </p>
          {cancelado ? <p className={styles.estado}>Cancelado</p> : null}
          {situacion === 'pasado' ? <p className={styles.estado}>Ya pasó</p> : null}
        </div>
        {situacion === 'cancelable' ? (
          <Btn
            variant="danger"
            portal
            onClick={() => {
              onCancelar(turno);
            }}
            aria-label={`Cancelar el turno del ${fechaLarga(turno.fecha)}`}
          >
            Cancelar
          </Btn>
        ) : null}
      </div>
      {situacion === 'tarde' ? (
        <div className={styles.tarde}>
          <p className={styles.explicacion}>
            Faltan menos de {textoHoras(anticipacionHoras)} para este turno, así que ya no se puede
            cancelar desde acá. Si no podés venir, {whatsapp ? 'escribile' : 'avisale'} a tu
            profesional.
          </p>
          {whatsapp ? (
            <a
              className={styles.whatsapp}
              href={whatsapp}
              target="_blank"
              rel="noopener noreferrer"
            >
              <MessageCircle size={20} aria-hidden="true" />
              Escribirle por WhatsApp
            </a>
          ) : null}
        </div>
      ) : null}
    </li>
  );
}
