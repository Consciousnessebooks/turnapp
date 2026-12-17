import { useState, useSyncExternalStore } from 'react';
import { RefreshCw } from 'lucide-react';
import { actualizar, leerEstadoActualizacion, suscribirActualizacion } from '../sw/registrar';
import styles from './BannerActualizacion.module.css';

/**
 * "Hay una versión nueva" con "Actualizar" (§7.2). Si no lo tocan, la versión nueva se aplica
 * en el próximo arranque en frío. La región `role="status"` queda siempre montada para que el
 * lector de pantalla anuncie el cambio.
 */
export function BannerActualizacion() {
  const { hayVersionNueva } = useSyncExternalStore(suscribirActualizacion, leerEstadoActualizacion);
  const [actualizando, setActualizando] = useState(false);

  return (
    <div role="status" className={styles.region}>
      {hayVersionNueva && (
        <div className={`${styles.banner} superficie-color`}>
          <span className={styles.texto}>Hay una versión nueva</span>
          <button
            type="button"
            className={styles.boton}
            disabled={actualizando}
            onClick={() => {
              setActualizando(true);
              void actualizar();
            }}
          >
            <RefreshCw size={16} aria-hidden="true" />
            {actualizando ? 'Actualizando...' : 'Actualizar'}
          </button>
        </div>
      )}
    </div>
  );
}
