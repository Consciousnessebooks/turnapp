import { Link, Navigate } from 'react-router';
import { PaginaMensaje, claseAccion } from '../components/ui/PaginaMensaje';
import { RUTAS, rutaDeRol } from './rutas';
import { useSesion } from './sesion/contexto';
import { useTitulo } from './useTitulo';

/**
 * Despachador de la app instalada (`start_url`, §7.2). Nunca muestra la landing.
 * - Con sesión: al panel o al admin según el rol.
 * - Sin sesión: guía para pacientes y acceso para profesionales.
 * El caso "token de paciente → /p" y "Vincular esta app" llegan con el acceso del paciente
 * (Fases 3 y 5): hoy no existe ese token.
 */
export function Inicio() {
  useTitulo();
  const { sesion } = useSesion();

  if (sesion.estado === 'con-rol') return <Navigate to={rutaDeRol(sesion.rol)} replace />;

  if (sesion.estado === 'cargando') {
    return (
      <PaginaMensaje titulo="Abriendo TURNAPP">
        <p role="status">Un momento...</p>
      </PaginaMensaje>
    );
  }

  return (
    <PaginaMensaje
      titulo="¿Sos paciente?"
      acciones={
        <Link to={RUTAS.ingresar} className={claseAccion.secundaria}>
          Soy profesional: ingresar
        </Link>
      }
    >
      <p>Abrí el link que te mandó tu profesional.</p>
      {sesion.estado === 'error' && (
        <p role="alert">No pudimos verificar tu cuenta. Probá de nuevo más tarde.</p>
      )}
    </PaginaMensaje>
  );
}
