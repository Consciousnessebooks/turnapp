// Link de WhatsApp para "Quiero usar TURNAPP" (§4.3). El número sale de VITE_CONTACTO_WHATSAPP
// (público: es el contacto comercial). Sin número válido, el botón no se muestra.

export const MENSAJE_QUIERO_USAR = 'Hola, soy profesional de salud mental y quiero probar TURNAPP.';

/** Acepta "+54 9 11 1234-5678" o "5491112345678"; devuelve solo dígitos (8 a 15, E.164). */
export function normalizarNumero(valor: string | undefined | null): string | null {
  if (!valor) return null;
  const limpio = valor.trim().replace(/[\s()-]/g, '');
  const digitos = limpio.startsWith('+') ? limpio.slice(1) : limpio;
  return /^[1-9]\d{7,14}$/.test(digitos) ? digitos : null;
}

export function linkWhatsApp(numero: string | undefined | null, texto: string): string | null {
  const digitos = normalizarNumero(numero);
  if (!digitos) return null;
  return `https://wa.me/${digitos}?text=${encodeURIComponent(texto)}`;
}
