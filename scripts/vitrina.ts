// ¿El build incluye la vitrina `/vitrina/*` (ESPECIFICACION §4.11 y §5.6)?
// Solo en las previews de Vercel (`VERCEL_ENV=preview`, disponible en el build según
// https://vercel.com/docs/environment-variables/system-environment-variables, leído el
// 2026-12-18), en `vite dev` y con `TURNAPP_VITRINA=1` (e2e locales). Cualquier otro caso
// (producción, Cloudflare, un build sin variables) la deja afuera: el valor por defecto es el
// seguro.
export function conVitrina(env: Record<string, string | undefined>, modo: string): boolean {
  if (env.VERCEL_ENV === 'production') return false;
  return env.VERCEL_ENV === 'preview' || env.TURNAPP_VITRINA === '1' || modo === 'development';
}
