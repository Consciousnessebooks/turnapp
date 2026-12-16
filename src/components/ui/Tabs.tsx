import { useRef, type KeyboardEvent } from 'react';
import type { LucideIcon } from 'lucide-react';
import { idPanel, idTab } from './tabsIds';
import styles from './Tabs.module.css';

export interface TabItem<K extends string = string> {
  /** Clave de la pestaña (se usa en los ids). */
  id: K;
  /** Texto visible. */
  label: string;
  /** Ícono de lucide-react (componente). */
  icon: LucideIcon;
  /** Contador opcional (por ejemplo, alertas sin leer). Con 0 o sin valor no se muestra. */
  badge?: number;
  /** Texto para lectores de pantalla del contador. Por defecto "{n} sin leer". */
  badgeLabel?: string;
}

export interface TabsProps<K extends string = string> {
  items: readonly TabItem<K>[];
  /** Pestaña seleccionada. */
  value: K;
  /** Se llama al tocar una pestaña o al moverse con las flechas (activación automática). */
  onChange: (id: K) => void;
  /** Nombre accesible del grupo (por ejemplo "Secciones del panel"). */
  ariaLabel: string;
  /** Prefijo de ids; el `TabPanel` correspondiente tiene que usar el mismo. */
  idBase: string;
  /** `light`: panel profesional (ícono arriba, subrayado cyan). `admin`: Super Admin. */
  variant?: 'light' | 'admin';
  className?: string;
}

/**
 * Pestañas accesibles (ESPECIFICACION §4.5, §4.7, §4.10): `role="tablist"`, roving tabindex,
 * flechas izquierda/derecha, Home y End.
 */
export function Tabs<K extends string>({
  items,
  value,
  onChange,
  ariaLabel,
  idBase,
  variant = 'light',
  className,
}: TabsProps<K>) {
  const refs = useRef(new Map<K, HTMLButtonElement>());

  const ir = (indice: number) => {
    const total = items.length;
    const destino = items[((indice % total) + total) % total];
    if (!destino) return;
    onChange(destino.id);
    refs.current.get(destino.id)?.focus();
  };

  const alTeclear = (e: KeyboardEvent<HTMLButtonElement>, indice: number) => {
    const acciones: Record<string, number> = {
      ArrowRight: indice + 1,
      ArrowLeft: indice - 1,
      Home: 0,
      End: items.length - 1,
    };
    const destino = acciones[e.key];
    if (destino === undefined) return;
    e.preventDefault();
    ir(destino);
  };

  return (
    <div
      role="tablist"
      aria-label={ariaLabel}
      className={[styles.lista, styles[variant], className ?? ''].filter(Boolean).join(' ')}
    >
      {items.map((item, indice) => {
        const activa = item.id === value;
        const Icono = item.icon;
        const contador = item.badge ?? 0;
        return (
          <button
            key={item.id}
            ref={(el) => {
              if (el) refs.current.set(item.id, el);
              else refs.current.delete(item.id);
            }}
            type="button"
            role="tab"
            id={idTab(idBase, item.id)}
            aria-selected={activa}
            aria-controls={idPanel(idBase, item.id)}
            tabIndex={activa ? 0 : -1}
            className={[styles.tab, activa ? styles.activa : ''].filter(Boolean).join(' ')}
            onClick={() => {
              onChange(item.id);
            }}
            onKeyDown={(e) => {
              alTeclear(e, indice);
            }}
          >
            <Icono size={variant === 'admin' ? 16 : 18} aria-hidden="true" />
            <span>{item.label}</span>
            {contador > 0 ? (
              <span className={styles.contador}>
                <span aria-hidden="true">{contador}</span>
                <span className={styles.oculto}>
                  {`, ${item.badgeLabel ?? `${contador} sin leer`}`}
                </span>
              </span>
            ) : null}
          </button>
        );
      })}
    </div>
  );
}
