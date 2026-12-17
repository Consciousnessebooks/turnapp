import { StrictMode } from 'react';
import { createRoot } from 'react-dom/client';
import { RouterProvider } from 'react-router';
import '@fontsource-variable/dm-sans/wght.css';
import './styles/tokens.css';
import './styles/base.css';
import { router } from './app/Router';
import { SesionProvider } from './app/sesion/SesionProvider';
import { registrarServiceWorker } from './sw/registrar';

const raiz = document.getElementById('root');
if (!raiz) throw new Error('Falta <div id="root"> en index.html.');

createRoot(raiz).render(
  <StrictMode>
    <SesionProvider>
      <RouterProvider router={router} />
    </SesionProvider>
  </StrictMode>,
);

registrarServiceWorker();
