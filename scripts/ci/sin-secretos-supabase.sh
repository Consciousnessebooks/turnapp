#!/usr/bin/env bash
# Falla si algún workflow usa secretos de Supabase fuera de la lista permitida (ESPECIFICACION §8.2).
# Hoy la lista está vacía: los workflows de deploy de base llegan en la Fase 2.
set -euo pipefail
PERMITIDOS='^$'
patron='secrets\.SUPABASE_'
hallazgos=$(grep -rnE "$patron" .github/workflows || true)
fuera=$(printf '%s\n' "$hallazgos" | grep -v '^$' | grep -vE "$PERMITIDOS" || true)
if [ -n "$fuera" ]; then
  echo "Secretos de Supabase en workflows no permitidos:"
  printf '%s\n' "$fuera" | cut -d: -f1,2
  exit 1
fi
echo "OK: ningún workflow no permitido usa secretos de Supabase"
