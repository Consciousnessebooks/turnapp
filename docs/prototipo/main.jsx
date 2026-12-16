// Entrada solo de desarrollo para ver el prototipo de referencia (`npm run prototipo`).
// Nunca entra al build de producción: la usa vite.prototipo.config.ts, no vite.config.ts.
import React from 'react';
import ReactDOM from 'react-dom/client';
import './fuente-prototipo.css';
import App from './TURNAPP-v2-complete.jsx';

ReactDOM.createRoot(document.getElementById('root')).render(
  <React.StrictMode>
    <App />
  </React.StrictMode>,
);
