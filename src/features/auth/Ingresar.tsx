import { useState, type FormEvent } from 'react';
import { ArrowLeft } from 'lucide-react';
import { Link, Navigate } from 'react-router';
import { Logo } from '../../components/ui/Logo';
import { useSesion } from '../../app/sesion/contexto';
import { MSG_CREDENCIALES } from '../../app/sesion/SesionProvider';
import { useTitulo } from '../../app/useTitulo';
import { RUTAS, rutaDeRol } from '../../app/rutas';
import styles from './Ingresar.module.css';

export const MSG_ROL_NO_VERIFICADO = 'No pudimos verificar tu cuenta. Probá de nuevo más tarde.';
export const MSG_FALTA_EMAIL = 'Escribí tu email.';
export const MSG_FALTA_CLAVE = 'Escribí tu contraseña.';

const ID_ERROR = 'ingresar-error';

type Campo = 'email' | 'clave';

/** Un solo login: el rol se resuelve después (§4.4). Sin valores precargados. */
export function Ingresar() {
  useTitulo('Ingresar · TURNAPP');
  const { sesion, aviso, limpiarAviso, ingresar } = useSesion();
  const [email, setEmail] = useState('');
  const [clave, setClave] = useState('');
  const [enviando, setEnviando] = useState(false);
  const [intento, setIntento] = useState(false);
  const [error, setError] = useState<string | null>(null);
  const [campoConError, setCampoConError] = useState<Campo | null>(null);

  if (sesion.estado === 'con-rol') return <Navigate to={rutaDeRol(sesion.rol)} replace />;

  const cargando = sesion.estado === 'cargando';
  const ocupado = enviando || cargando;
  const mensaje =
    error ?? aviso ?? (intento && sesion.estado === 'error' ? MSG_ROL_NO_VERIFICADO : null);
  const textoBoton =
    enviando || (cargando && intento) ? 'Verificando...' : cargando ? 'Un momento...' : 'Ingresar';

  const enviar = (evento: FormEvent<HTMLFormElement>) => {
    evento.preventDefault();
    if (ocupado) return;
    limpiarAviso();
    // Validación propia (noValidate): los globos del navegador pueden salir en otro idioma.
    const faltante: Campo | null = !email.trim() ? 'email' : !clave ? 'clave' : null;
    if (faltante) {
      setCampoConError(faltante);
      setError(faltante === 'email' ? MSG_FALTA_EMAIL : MSG_FALTA_CLAVE);
      document.getElementById(faltante === 'email' ? 'ingresar-email' : 'ingresar-clave')?.focus();
      return;
    }
    setEnviando(true);
    setIntento(true);
    setError(null);
    setCampoConError(null);
    void ingresar(email.trim(), clave).then((resultado) => {
      setEnviando(false);
      if (!resultado.ok) setError(resultado.mensaje);
    });
  };

  // Solo las credenciales rechazadas invalidan los dos campos; sin conexión no es culpa del texto.
  const propsCampo = (campo: Campo) => ({
    'aria-describedby': mensaje ? ID_ERROR : undefined,
    'aria-invalid': campoConError === campo || error === MSG_CREDENCIALES,
  });

  return (
    <div className={styles.pagina}>
      <main className={styles.contenido}>
        <Link to={RUTAS.landing} className={styles.volver}>
          <ArrowLeft size={16} aria-hidden="true" /> Volver
        </Link>
        <div className={styles.encabezado}>
          <Logo tamano="grande" />
          <h1 className={styles.titulo}>Ingresar</h1>
          <p className={styles.subtitulo}>Ingresá con tu email y contraseña</p>
        </div>
        <form className={styles.tarjeta} onSubmit={enviar} noValidate>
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
            {...propsCampo('email')}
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
            {...propsCampo('clave')}
          />
          <div id={ID_ERROR} role="alert" className={styles.error}>
            {mensaje}
          </div>
          <button type="submit" className={styles.enviar} disabled={ocupado}>
            {textoBoton}
          </button>
          <Link to={RUTAS.nuevaClave} className={styles.olvide}>
            Olvidé mi contraseña
          </Link>
        </form>
      </main>
    </div>
  );
}
