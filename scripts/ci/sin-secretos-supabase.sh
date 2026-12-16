#!/usr/bin/env bash
# Falla si algún workflow o acción compuesta usa secretos de Supabase fuera de la lista permitida
# (ESPECIFICACION §8.2). Los nombres de secretos en GitHub Actions no distinguen mayúsculas, así
# que se busca sin distinguirlas, y también las formas `secrets['...']`, `toJSON(secrets)` y
# `secrets: inherit`, que exponen todos los secretos de una vez.
# Hoy la lista está vacía: los workflows de deploy de base llegan en la Fase 2. Cada entrada es una
# regex anclada a la ruta, por ejemplo '^\.github/workflows/desplegar-base\.ya?ml:'.
set -euo pipefail
PERMITIDOS='^$'
patron='secrets(\.|\[ *['"'"'"])supabase_|tojson\( *secrets *\)|secrets *: *inherit'
dirs=()
for d in .github/workflows .github/actions; do
  if [ -d "$d" ]; then dirs+=("$d"); fi
done
if [ ${#dirs[@]} -eq 0 ]; then
  echo "OK: no hay workflows ni acciones"
  exit 0
fi
# grep sale con 1 si no hay coincidencias (es lo esperado) y con 2 si hubo un error real.
estado=0
hallazgos=$(grep -rniE "$patron" "${dirs[@]}") || estado=$?
if [ "$estado" -gt 1 ]; then
  echo "Error al leer ${dirs[*]} (grep salió con $estado)"
  exit 2
fi
fuera=""
if [ -n "$hallazgos" ]; then
  fuera=$(printf '%s\n' "$hallazgos" | grep -vE "$PERMITIDOS") || estado=$?
fi
if [ -n "$fuera" ]; then
  echo "Secretos de Supabase en workflows o acciones no permitidos:"
  printf '%s\n' "$fuera" | cut -d: -f1,2
  exit 1
fi
echo "OK: ningún workflow ni acción no permitidos usa secretos de Supabase"
