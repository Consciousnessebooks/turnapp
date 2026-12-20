// Etiqueta y color de "Sesiones por mes" a partir de la clave de plan (services/panel `planDeSerie`, N-25).
// Equivalencias de DECISIONES D-03: semanal → 4, quincenal → 2, mensual → 1, bimestral y
// trimestral → cada 8 y 12 semanas. La Fase 4 rehace las etiquetas sobre las series.

export interface Plan {
  etiqueta: string;
  /** Token de color del plan (borde, ícono y badge). */
  color: string;
}

const PLANES: Readonly<Record<string, Plan>> = {
  semanal: { etiqueta: '4 por mes', color: 'var(--plan-4)' },
  tres_por_mes: { etiqueta: '3 por mes', color: 'var(--plan-3)' },
  quincenal: { etiqueta: '2 por mes', color: 'var(--plan-2)' },
  mensual: { etiqueta: '1 por mes', color: 'var(--plan-1)' },
  bimestral: { etiqueta: 'Cada 8 semanas', color: 'var(--plan-sin)' },
  trimestral: { etiqueta: 'Cada 12 semanas', color: 'var(--plan-sin)' },
};

export const SIN_PLAN: Plan = { etiqueta: 'Sin plan', color: 'var(--plan-sin)' };

export function planDe(frecuencia: string | null): Plan {
  // `Object.hasOwn`: una frecuencia como 'constructor' o '__proto__' no lee el prototipo.
  return frecuencia && Object.hasOwn(PLANES, frecuencia)
    ? (PLANES[frecuencia] ?? SIN_PLAN)
    : SIN_PLAN;
}

/** Opciones del filtro "Sesiones por mes" en el orden en que se muestran. */
export const OPCIONES_PLAN: readonly { valor: string; etiqueta: string }[] = Object.entries(
  PLANES,
).map(([valor, plan]) => ({ valor, etiqueta: plan.etiqueta }));
