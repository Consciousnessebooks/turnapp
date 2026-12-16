// Una clave secreta nunca va en el frontend: si llega por error, no se crea el cliente.
// Detecta las claves secretas nuevas (`sb_secret_...`) y los JWT legacy con rol `service_role`.

function payloadDeJwt(clave: string): string {
  const parte = clave.split('.')[1];
  if (!parte) return '';
  try {
    return atob(parte.replace(/-/g, '+').replace(/_/g, '/'));
  } catch {
    return '';
  }
}

export function claveEsSecreta(valor: string | undefined | null): boolean {
  const clave = valor?.trim();
  if (!clave) return false;
  if (clave.startsWith('sb_secret_')) return true;
  return /"role"\s*:\s*"service_role"/.test(payloadDeJwt(clave));
}
