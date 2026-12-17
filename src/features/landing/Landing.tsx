import {
  BellRing,
  HeartHandshake,
  Repeat,
  ShieldCheck,
  Smartphone,
  Sparkles,
  Wallet,
} from 'lucide-react';
import { Link } from 'react-router';
import { Logo } from '../../components/ui/Logo';
import { MENSAJE_QUIERO_USAR, linkWhatsApp } from '../../lib/contacto';
import { RUTAS } from '../../app/rutas';
import { useTitulo } from '../../app/useTitulo';
import styles from './Landing.module.css';

const FUNCIONES = [
  {
    Icono: BellRing,
    titulo: 'Avisos gratis',
    texto: 'Llegan al celular de cada paciente, sin costo',
  },
  { Icono: Repeat, titulo: 'Turnos solos', texto: 'Se arman solos mes a mes' },
  { Icono: Smartphone, titulo: 'PC + Celular', texto: 'Se instala sin pasar por tiendas' },
  { Icono: Wallet, titulo: 'Honorarios', texto: 'Uno distinto por paciente' },
  { Icono: Sparkles, titulo: 'Ultra simple', texto: 'El paciente solo mira y cancela' },
  { Icono: ShieldCheck, titulo: 'Seguro', texto: 'Cada uno ve solo lo suyo' },
] as const;

/** Portada pública (§4.3). Sin acceso de Super Admin ni demo. */
export function Landing() {
  useTitulo('TURNAPP — Tu agenda clínica en piloto automático');
  const whatsapp = linkWhatsApp(
    import.meta.env.VITE_CONTACTO_WHATSAPP as string | undefined,
    MENSAJE_QUIERO_USAR,
  );

  return (
    <div className={styles.pagina}>
      <header className={styles.nav}>
        <span className={styles.marca}>
          <Logo />
          <span className={styles.nombre}>TURNAPP</span>
        </span>
        <Link to={RUTAS.ingresar} className={styles.ingresarNav}>
          Ingresar
        </Link>
      </header>

      <main>
        <section className={styles.hero}>
          <p className={styles.valor}>
            <HeartHandshake size={14} aria-hidden="true" /> Pensado para profesionales de salud
            mental
          </p>
          <h1 className={styles.titulo}>
            Tu agenda clínica
            <br />
            <span className={styles.gradiente}>en piloto automático</span>
          </h1>
          <p className={styles.bajada}>
            Turnos recurrentes, avisos al celular, cancelaciones con un toque. Sin WhatsApp
            Business.
          </p>
          <div className={styles.acciones}>
            <Link to={RUTAS.ingresar} className={styles.ctaPrincipal}>
              Ingresar
            </Link>
            {whatsapp && (
              <a
                href={whatsapp}
                className={styles.ctaSecundario}
                target="_blank"
                rel="noopener noreferrer"
              >
                Quiero usar TURNAPP
              </a>
            )}
          </div>
        </section>

        <ul className={styles.funciones} aria-label="Qué hace TURNAPP">
          {FUNCIONES.map(({ Icono, titulo, texto }) => (
            <li key={titulo} className={styles.funcion}>
              <Icono size={20} className={styles.icono} aria-hidden="true" />
              <span className={styles.funcionTitulo}>{titulo}</span>
              <span className={styles.funcionTexto}>{texto}</span>
            </li>
          ))}
        </ul>
      </main>

      <footer className={styles.pie}>
        <Link to={RUTAS.terminos}>Términos</Link>
        <Link to={RUTAS.privacidad}>Privacidad</Link>
      </footer>
    </div>
  );
}
