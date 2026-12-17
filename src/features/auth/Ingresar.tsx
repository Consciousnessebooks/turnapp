import { useState, type FormEvent } from 'react';
import { ArrowLeft } from 'lucide-react';
import { Link, Navigate } from 'react-router';
import { Logo } from '../../components/ui/Logo';
import { useSesion } from '../../app/sesion/contexto';
import { useTitulo } from '../../app/useTitulo';
import { rutaDeRol } from '../../app/rutas';
import styles from './Ingresar.module.css';

/** Un solo login: el rol se resuelve después (§4.4). Sin valores precargados. */
export function Ingresar() {
  useTitulo('Ingresar · TURNAPP');
  const { sesion, aviso, limpiarAviso, ingresar } = useSesion();
  const [email, setEmail] = useState('');
  const [clave, setClave] = useState('');
  const [enviando, setEnviando] = useState(false);
  const [error, setError] = useState<string | null>(null);

  if (sesion.estado === 'con-rol') return <Navigate to={rutaDeRol(sesion.rol)} replace />;

  const verificando = enviando || sesion.estado === 'cargando';
  const mensaje = error ?? aviso;

  const enviar = (evento: FormEvent<HTMLFormElement>) => {
    evento.preventDefault();
    if (verificando) return;
    setEnviando(true);
    setError(null);
    limpiarAviso();
    void ingresar(email.trim(), clave).then((resultado) => {
      setEnviando(false);
      if (!resultado.ok) setError(resultado.mensaje);
    });
  };

  return (
    <div className={styles.pagina}>
      <main className={styles.contenido}>
        <Link to="/" className={styles.volver}>
          <ArrowLeft size={16} aria-hidden="true" /> Volver
        </Link>
        <div className={styles.encabezado}>
          <Logo tamano="grande" />
          <h1 className={styles.titulo}>Ingresar</h1>
          <p className={styles.subtitulo}>Ingresá con tu email y contraseña</p>
        </div>
        <form className={styles.tarjeta} onSubmit={enviar}>
          <label htmlFor="ingresar-email" className={styles.etiqueta}>
            Email
          </label>
          <input
            id="ingresar-email"
            className={styles.campo}
            type="email"
            autoComplete="username"
            required
            value={email}
            onChange={(e) => {
              setEmail(e.target.value);
            }}
          />
          <label htmlFor="ingresar-clave" className={styles.etiqueta}>
            Contraseña
          </label>
          <input
            id="ingresar-clave"
            className={styles.campo}
            type="password"
            autoComplete="current-password"
            required
            value={clave}
            onChange={(e) => {
              setClave(e.target.value);
            }}
          />
          <div role="alert" className={styles.error}>
            {mensaje}
          </div>
          <button type="submit" className={styles.enviar} disabled={verificando}>
            {verificando ? 'Verificando...' : 'Ingresar'}
          </button>
          <Link to="/auth/nueva-clave" className={styles.olvide}>
            Olvidé mi contraseña
          </Link>
        </form>
      </main>
    </div>
  );
}
