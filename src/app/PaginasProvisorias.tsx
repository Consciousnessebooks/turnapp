import { Link } from 'react-router';
import { PaginaMensaje, claseAccion } from '../components/ui/PaginaMensaje';
import { RUTAS } from './rutas';
import { useTitulo } from './useTitulo';

// Rutas de §7.1 que existen desde la 1b-3 pero cuyo contenido llega en fases siguientes.

export function NuevaClave() {
  useTitulo('Recuperar contraseña · TURNAPP');
  return (
    <PaginaMensaje
      titulo="Recuperar tu contraseña"
      acciones={
        <Link to={RUTAS.ingresar} className={claseAccion.secundaria}>
          Volver a ingresar
        </Link>
      }
    >
      <p>Pronto vas a poder elegir una contraseña nueva desde acá.</p>
      <p>Mientras tanto, escribile al administrador de TURNAPP.</p>
    </PaginaMensaje>
  );
}

export function AuthCallback() {
  useTitulo();
  return (
    <PaginaMensaje
      titulo="Este link ya no funciona"
      acciones={
        <Link to={RUTAS.ingresar} className={claseAccion.principal}>
          Ingresar
        </Link>
      }
    >
      <p>Si te llegó por email, pedile uno nuevo al administrador.</p>
    </PaginaMensaje>
  );
}

/** Portal del paciente (§4.6, Fase 5). Sin acceso válido no se muestra nada (§4.9). */
export function PortalSinAcceso() {
  useTitulo();
  return (
    <PaginaMensaje titulo="Este link ya no funciona">
      <p>Pedile uno nuevo a tu profesional.</p>
    </PaginaMensaje>
  );
}

export function PaginaLegal({ tipo }: { tipo: 'terminos' | 'privacidad' }) {
  const titulo = tipo === 'terminos' ? 'Términos y condiciones' : 'Política de privacidad';
  useTitulo(`${titulo} · TURNAPP`);
  return (
    <PaginaMensaje
      titulo={titulo}
      acciones={
        <Link to={RUTAS.landing} className={claseAccion.secundaria}>
          Volver al inicio
        </Link>
      }
    >
      <p>
        Estamos terminando este texto. Va a estar publicado antes de que se sume el primer paciente.
      </p>
    </PaginaMensaje>
  );
}

export function NoExiste() {
  useTitulo();
  return (
    <PaginaMensaje
      titulo="Esta página no existe"
      acciones={
        <Link to={RUTAS.inicio} className={claseAccion.principal}>
          Ir a TURNAPP
        </Link>
      }
    >
      <p>Revisá el link o volvé al inicio.</p>
    </PaginaMensaje>
  );
}
