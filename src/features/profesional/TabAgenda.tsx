import { useState } from 'react';
import type { SupabaseClient } from '@supabase/supabase-js';
import { Calendar, ChevronLeft, ChevronRight } from 'lucide-react';
import { fechaLarga, inicioDeSemana, sumarDias, textoDeSemana } from '../../lib/fechas';
import { cargarTurnos, type PacientePanel } from '../../services/panel';
import { EstadoVacio } from './EstadoVacio';
import { FilaTurno } from './FilaTurno';
import { TiraDeDias } from './TiraDeDias';
import { useCarga } from './useCarga';
import { ErrorCarga } from './ErrorCarga';
import styles from './Panel.module.css';

interface Props {
  cliente: SupabaseClient;
  profesionalId: string;
  hoy: string;
  pacientes: readonly PacientePanel[];
}

const turnosEnTexto = (n: number) => (n === 1 ? '1 turno' : `${String(n)} turnos`);

/** Pestaña Agenda (§4.5): semanas, tira de días y turnos del día elegido. */
export function TabAgenda({ cliente, profesionalId, hoy, pacientes }: Props) {
  const [elegido, setElegido] = useState(hoy);
  // Anuncio para lectores de pantalla al cambiar de semana o de día (vacío al abrir).
  const [anuncio, setAnuncio] = useState('');
  const lunes = inicioDeSemana(elegido);
  const domingo = sumarDias(lunes, 6);
  const semana = useCarga(`${profesionalId}|${lunes}`, () =>
    cargarTurnos(cliente, profesionalId, { desde: lunes, hasta: domingo }, pacientes),
  );
  const turnos = semana.estado === 'ok' ? semana.datos.filter((t) => !t.cancelado) : [];
  const delDia = turnos.filter((t) => t.fecha === elegido);
  const conTurnos = new Set(turnos.map((t) => t.fecha));

  return (
    <>
      <div className={styles.encabezado}>
        <h1 className={styles.titulo}>Agenda</h1>
      </div>

      <div className={styles.semana}>
        <button
          type="button"
          className={styles.flecha}
          aria-label="Semana anterior"
          onClick={() => {
            const nuevo = sumarDias(lunes, -7);
            setElegido(nuevo);
            setAnuncio(`Semana del ${textoDeSemana(nuevo)}`);
          }}
        >
          <ChevronLeft size={18} aria-hidden="true" />
        </button>
        <p className={styles.textoSemana}>{textoDeSemana(lunes)}</p>
        <button
          type="button"
          className={styles.flecha}
          aria-label="Semana siguiente"
          onClick={() => {
            const nuevo = sumarDias(lunes, 7);
            setElegido(nuevo);
            setAnuncio(`Semana del ${textoDeSemana(nuevo)}`);
          }}
        >
          <ChevronRight size={18} aria-hidden="true" />
        </button>
      </div>
      <TiraDeDias
        lunes={lunes}
        hoy={hoy}
        elegido={elegido}
        conTurnos={conTurnos}
        onElegir={(fecha) => {
          setElegido(fecha);
          setAnuncio(fechaLarga(fecha));
        }}
      />
      <p className={styles.oculto} role="status">
        {anuncio}
      </p>

      <h2 className={styles.subtituloDia}>
        <span className={styles.capital}>{fechaLarga(elegido)}</span>
        {semana.estado === 'ok' ? ` · ${turnosEnTexto(delDia.length)}` : ''}
      </h2>
      {semana.estado === 'cargando' ? (
        <p className={styles.bajada} role="status">
          Cargando turnos...
        </p>
      ) : semana.estado === 'error' ? (
        <ErrorCarga
          mensaje={semana.mensaje}
          sinConexion={semana.sinConexion}
          onReintentar={semana.reintentar}
        />
      ) : delDia.length === 0 ? (
        <EstadoVacio icono={Calendar} titulo="Sin turnos este día" />
      ) : (
        <ul className={styles.lista}>
          {delDia.map((t) => (
            <FilaTurno key={t.id} turno={t} />
          ))}
        </ul>
      )}
    </>
  );
}
