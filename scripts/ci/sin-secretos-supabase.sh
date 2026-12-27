#!/usr/bin/env bash
# Falla si algún workflow o acción compuesta usa secretos de Supabase fuera de la lista permitida
# (ESPECIFICACION §8.2). Los nombres de secretos en GitHub Actions no distinguen mayúsculas, así
# que se busca sin distinguirlas, y también las formas `secrets['...']`, `toJSON(secrets)` y
# `secrets: inherit`, que exponen todos los secretos de una vez.
# Permitido: solo `.github/workflows/deploy-produccion.yml` (Fase 2d, modo A), y solo con
# referencias explícitas `secrets.SUPABASE_*`; `toJSON(secrets)`, `secrets: inherit` y `secrets[...]`
# con un índice que no es un texto literal no se permiten en ningún archivo. El entorno `produccion`
# (que guarda esos secretos) tampoco se puede usar desde
# otro archivo. `bootstrap-secretos.yml` se agrega en la Fase 6. PERMITIDOS es una regex anclada a
# la ruta que imprime grep ("ruta:línea:texto").
set -euo pipefail
PERMITIDOS='^\.github/workflows/deploy-produccion\.yml:'
patron_supabase='secrets(\.|\[ *['"'"'"])supabase_|environment.*produccion|^ *name *: *['"'"'"]?produccion['"'"'"]? *$'
# secrets[expresión] (índice no literal) puede armar cualquier nombre: prohibido en todos lados.
patron_todos='tojson\( *secrets *\)|secrets *: *inherit|secrets\[ *[^ '"'"'"]'
dirs=()
for d in .github/workflows .github/actions; do
  if [ -d "$d" ]; then dirs+=("$d"); fi
done
if [ ${#dirs[@]} -eq 0 ]; then
  echo "OK: no hay workflows ni acciones"
  exit 0
fi
# grep sale con 1 si no hay coincidencias (es lo esperado) y con 2 si hubo un error real.
buscar() {
  local estado=0 salida
  salida=$(grep -rniE "$1" "${dirs[@]}") || estado=$?
  if [ "$estado" -gt 1 ]; then
    echo "Error al leer ${dirs[*]} (grep salió con $estado)" >&2
    exit 2
  fi
  printf '%s' "$salida"
}
hallazgos=$(buscar "$patron_supabase")
todos=$(buscar "$patron_todos")
fuera=""
if [ -n "$hallazgos" ]; then
  fuera=$(printf '%s\n' "$hallazgos" | grep -vE "$PERMITIDOS") || true
fi
if [ -n "$todos" ]; then
  fuera=$(printf '%s\n%s\n' "$fuera" "$todos" | grep -v '^$') || true
fi
if [ -n "$fuera" ]; then
  echo "Secretos de Supabase en workflows o acciones no permitidos:"
  printf '%s\n' "$fuera" | cut -d: -f1,2
  exit 1
fi
echo "OK: ningún workflow ni acción no permitidos usa secretos de Supabase"
