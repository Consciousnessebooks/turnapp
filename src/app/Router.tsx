import { Suspense, lazy } from 'react';
import { Navigate, Outlet, createBrowserRouter, useNavigate, useParams } from 'react-router';
import { Ingresar } from '../features/auth/Ingresar';
import { Landing } from '../features/landing/Landing';
import { BannerActualizacion } from './BannerActualizacion';
import { ErrorRuta } from './ErrorRuta';
import { Inicio } from './Inicio';
import {
  AuthCallback,
  NoExiste,
  NuevaClave,
  PaginaLegal,
  PortalSinAcceso,
} from './PaginasProvisorias';
import { RequiereRol } from './RequiereRol';
import { RUTAS, esTabPanel } from './rutas';
import { useSesion } from './sesion/contexto';
import { useTitulo } from './useTitulo';

// El panel y el admin se cargan aparte: la landing y el portal no los bajan.
const PanelProfesional = lazy(async () => {
  const modulo = await import('../features/profesional/PanelProfesional');
  return { default: modulo.PanelProfesional };
});
// Admin del prototipo, todavía sin extraer (1b-3c).
const PanelLegado = lazy(() => import('../legado/PanelLegado.jsx'));

function Raiz() {
  return (
    <>
      <BannerActualizacion />
      <Outlet />
    </>
  );
}

function useSalir() {
  const { salir } = useSesion();
  const navegar = useNavigate();
  return async () => {
    await salir();
    void navegar(RUTAS.landing, { replace: true });
  };
}

function Panel() {
  useTitulo('Panel · TURNAPP');
  const salir = useSalir();
  const { tab } = useParams();
  if (!esTabPanel(tab)) return <Navigate to={RUTAS.panelHoy} replace />;
  return (
    <RequiereRol tipo="profesional">
      {(rol) => (
        <Suspense fallback={null}>
          <PanelProfesional profesionalId={rol.profesionalId} tab={tab} onSalir={salir} />
        </Suspense>
      )}
    </RequiereRol>
  );
}

function Admin() {
  useTitulo('Super Admin · TURNAPP');
  const salir = useSalir();
  return (
    <RequiereRol tipo="admin">
      {() => (
        <Suspense fallback={null}>
          <PanelLegado onSalir={salir} />
        </Suspense>
      )}
    </RequiereRol>
  );
}

/** Rutas de §7.1. `/vitrina/*` llega en la 1b-3c, solo en previews. */
export const router = createBrowserRouter([
  {
    element: <Raiz />,
    errorElement: <ErrorRuta />,
    children: [
      { path: RUTAS.landing, element: <Landing /> },
      { path: RUTAS.inicio, element: <Inicio /> },
      { path: RUTAS.ingresar, element: <Ingresar /> },
      { path: RUTAS.authCallback, element: <AuthCallback /> },
      { path: RUTAS.nuevaClave, element: <NuevaClave /> },
      { path: RUTAS.panel, element: <Navigate to={RUTAS.panelHoy} replace /> },
      { path: `${RUTAS.panel}/:tab`, element: <Panel /> },
      { path: `${RUTAS.admin}/*`, element: <Admin /> },
      { path: RUTAS.portal, element: <PortalSinAcceso /> },
      { path: RUTAS.terminos, element: <PaginaLegal tipo="terminos" /> },
      { path: RUTAS.privacidad, element: <PaginaLegal tipo="privacidad" /> },
      { path: '*', element: <NoExiste /> },
    ],
  },
]);
