import { Btn } from '../../components/ui';
import styles from './Panel.module.css';

/** Error de carga sin detalle técnico, con "Volver a intentar". */
export function ErrorCarga({
  mensaje,
  onReintentar,
}: {
  mensaje: string;
  onReintentar: () => void;
}) {
  return (
    <div className={styles.vacio} role="alert">
      <p className={styles.vacioTitulo}>{mensaje}</p>
      <Btn small onClick={onReintentar}>
        Volver a intentar
      </Btn>
    </div>
  );
}
