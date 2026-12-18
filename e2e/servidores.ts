// Puerto del build con variables de Supabase para e2e/panel.spec.ts (ver playwright.config.ts).
export const PUERTO_PANEL = 4174;
export const URL_PANEL = `http://localhost:${String(PUERTO_PANEL)}`;

// Build CON la vitrina (`TURNAPP_VITRINA=1`) para e2e/vitrina.spec.ts, en su propia carpeta: dist/
// queda siempre como el build de producción (sin vitrina), que también revisa ese spec.
export const PUERTO_VITRINA = 4175;
export const URL_VITRINA = `http://localhost:${String(PUERTO_VITRINA)}`;
export const DIST_VITRINA = 'node_modules/.cache/e2e-vitrina';
