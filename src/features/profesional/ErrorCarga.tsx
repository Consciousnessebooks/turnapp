import { WifiOff } from 'lucide-react';
import { Btn } from '../../components/ui';
import styles from './Panel.module.css';

/** Error de carga sin detalle técnico, con "Volver a intentar". Sin conexión lleva su ícono. */
export function ErrorCarga({
  mensaje,
  onReintentar,
  sinConexion = false,
}: {
  mensaje: string;
  onReintentar: () => void;
  sinConexion?: boolean;
}) {
  return (
    <div className={styles.vacio} role="alert">
      {sinConexion ? <WifiOff size={32} aria-hidden="true" className={styles.vacioIcono} /> : null}
      <p className={styles.vacioTitulo}>{mensaje}</p>
      {sinConexion ? (
        <p className={styles.vacioTexto}>
          Cuando vuelvas a tener internet, cargamos tus datos solos. También podés tocar
          &quot;Volver a intentar&quot;.
        </p>
      ) : null}
      <Btn small onClick={onReintentar}>
        Volver a intentar
      </Btn>
    </div>
  );
}
