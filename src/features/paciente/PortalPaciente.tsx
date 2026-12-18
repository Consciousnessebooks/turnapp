import { useEffect, useState } from 'react';
import { Toast, type ToastType } from '../../components/ui';
import { fechaEnZona, fechaLarga, mesYAnio, rangoDelMes, sumarDias } from '../../lib/fechas';
import { formatearARS } from '../../lib/moneda';
import { CalendarioPortal } from './CalendarioPortal';
import { ConfirmarCancelacion } from './ConfirmarCancelacion';
import { EncabezadoPortal } from './EncabezadoPortal';
import { NavegacionMes } from './NavegacionMes';
import { SelectorVista, type VistaPortal } from './SelectorVista';
import { TarjetaTurnoPortal } from './TarjetaTurnoPortal';
import { situacionDeTurno, textoHoras, turnosDelMes, type TurnoPortal } from './turnosPortal';
import styles from './PortalPaciente.module.css';

export interface PortalPacienteProps {
  paciente: { nombre: string; telefono: string };
  /** Nombre del consultorio y dirección, si el profesional los cargó. */
  consultorio?: { nombre?: string; direccion?: string } | undefined;
  /** Turnos del paciente (de cualquier mes; se filtran por el mes que se ve). */
  turnos: readonly TurnoPortal[];
  precioSesion: number;
  anticipacionHoras: number;
  /** Celular del profesional para "Escribirle por WhatsApp" (opcional). */
  celularProfesional?: string | null | undefined;
  /** Guarda la cancelación. Si rechaza, el error se muestra en la confirmación. */
  onCancelar: (turnoId: string) => void | Promise<void>;
  onEditarTelefono: () => void;
  /** Instante actual (los tests lo fijan). */
  ahora?: Date;
}

const DURACION_TOAST_MS = 4000;

/**
 * Portal del paciente (ESPECIFICACION §4.6), solo presentación: recibe los datos resueltos y avisa
 * con callbacks. "Letra más grande" sube el tamaño base del contenedor (todo adentro está en em).
 */
export function PortalPaciente({
  paciente,
  consultorio,
  turnos,
  precioSesion,
  anticipacionHoras,
  celularProfesional,
  onCancelar,
  onEditarTelefono,
  ahora = new Date(),
}: PortalPacienteProps) {
  const hoy = fechaEnZona(ahora);
  const [mes, setMes] = useState(() => rangoDelMes(hoy).desde);
  const [vista, setVista] = useState<VistaPortal>('lista');
  const [letraGrande, setLetraGrande] = useState(false);
  const [aConfirmar, setAConfirmar] = useState<TurnoPortal | null>(null);
  const [guardando, setGuardando] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [toast, setToast] = useState<{ msg: string; tipo: ToastType } | null>(null);

  useEffect(() => {
    if (!toast) return undefined;
    const id = setTimeout(() => {
      setToast(null);
    }, DURACION_TOAST_MS);
    return () => {
      clearTimeout(id);
    };
  }, [toast]);

  const delMes = turnosDelMes(turnos, mes);
  const vigentes = delMes.filter((t) => t.estado !== 'cancelado');
  const montoDe = (t: TurnoPortal) => t.honorario ?? precioSesion;
  const total = vigentes.reduce((suma, t) => suma + montoDe(t), 0);
  const nombreMes = mesYAnio(mes).split(' ')[0] ?? '';

  const confirmar = async () => {
    if (!aConfirmar) return;
    setGuardando(true);
    setError(null);
    try {
      await onCancelar(aConfirmar.id);
      setToast({
        msg: `Listo, cancelaste el turno del ${fechaLarga(aConfirmar.fecha)}.`,
        tipo: 'success',
      });
      setAConfirmar(null);
    } catch {
      setError('No pudimos cancelar el turno. Revisá tu conexión y probá de nuevo.');
    } finally {
      setGuardando(false);
    }
  };

  return (
    <div className={[styles.portal, letraGrande ? styles.grande : ''].join(' ')}>
      <EncabezadoPortal
        nombre={paciente.nombre}
        telefono={paciente.telefono}
        consultorio={consultorio?.nombre}
        direccion={consultorio?.direccion}
        stats={[
          { valor: String(vigentes.length), etiqueta: 'Turnos' },
          { valor: formatearARS(precioSesion), etiqueta: 'Por sesión' },
          { valor: formatearARS(total), etiqueta: `Total de ${nombreMes}` },
        ]}
        letraGrande={letraGrande}
        onLetraGrande={() => {
          setLetraGrande((v) => !v);
        }}
        onEditarTelefono={onEditarTelefono}
      />
      <main className={styles.cuerpo}>
        <SelectorVista vista={vista} onCambiar={setVista} />
        <NavegacionMes
          mes={mes}
          onAnterior={() => {
            setMes(rangoDelMes(sumarDias(mes, -1)).desde);
          }}
          onSiguiente={() => {
            setMes(sumarDias(rangoDelMes(mes).hasta, 1));
          }}
        />
        {vista === 'lista' && delMes.length === 0 ? (
          <p className={styles.vacio}>No tenés turnos en {nombreMes}.</p>
        ) : null}
        {vista === 'lista' && delMes.length > 0 ? (
          <ul className={styles.lista} aria-label={`Tus turnos de ${nombreMes}`}>
            {delMes.map((t, i) => (
              <TarjetaTurnoPortal
                key={t.id}
                turno={t}
                situacion={situacionDeTurno(t, anticipacionHoras, ahora)}
                monto={montoDe(t)}
                anticipacionHoras={anticipacionHoras}
                celularProfesional={celularProfesional}
                indice={i}
                onCancelar={(turno) => {
                  setError(null);
                  setAConfirmar(turno);
                }}
              />
            ))}
          </ul>
        ) : null}
        {vista === 'calendario' ? <CalendarioPortal mes={mes} turnos={vigentes} hoy={hoy} /> : null}
        <p className={styles.leyenda}>
          Tus turnos ya están confirmados. Si no podés venir, cancelá con al menos{' '}
          {textoHoras(anticipacionHoras)} de anticipación.
        </p>
      </main>
      {aConfirmar ? (
        <ConfirmarCancelacion
          turno={aConfirmar}
          guardando={guardando}
          error={error}
          letraGrande={letraGrande}
          onConfirmar={() => void confirmar()}
          onCerrar={() => {
            setAConfirmar(null);
          }}
        />
      ) : null}
      <Toast msg={toast?.msg} type={toast?.tipo} portal />
    </div>
  );
}
