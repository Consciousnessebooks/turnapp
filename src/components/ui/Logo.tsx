import { Calendar, Shield } from 'lucide-react';
import styles from './Logo.module.css';

export interface LogoProps {
  /** `chico`: 32px (nav). `grande`: 52px (login). */
  tamano?: 'chico' | 'grande';
  /** Ícono de escudo y gradiente violeta (Super Admin). */
  admin?: boolean;
}

/** Cuadrado con gradiente e ícono (§4.3 y §4.4). Decorativo: el nombre va como texto al lado. */
export function Logo({ tamano = 'chico', admin = false }: LogoProps) {
  const Icono = admin ? Shield : Calendar;
  return (
    <span
      className={[styles.logo, styles[tamano], admin ? styles.admin : ''].join(' ')}
      aria-hidden="true"
    >
      <Icono size={tamano === 'grande' ? 24 : 16} />
    </span>
  );
}
