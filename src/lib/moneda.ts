const ARS = new Intl.NumberFormat('es-AR', {
  style: 'currency',
  currency: 'ARS',
  maximumFractionDigits: 0,
});

/** "$ 8.500" (CLAUDE.md: Intl es-AR, sin decimales). */
export function formatearARS(monto: number): string {
  return ARS.format(monto);
}
