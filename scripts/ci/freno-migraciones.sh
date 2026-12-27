#!/usr/bin/env bash
# Freno de migraciones destructivas (ESPECIFICACION §5.4, CLAUDE.md regla 8).
# Falla si una migración nueva tiene drop table, drop column, drop schema, truncate, delete from,
# alter table ... drop (y otras que borran datos, ver freno-migraciones.ts) fuera de cuerpos de
# función, salvo que su primera línea sea "-- APROBADO-POR-MARTIN: AAAA-MM-DD PR #n" y
# docs/DECISIONES.md cite ese mismo texto.
#
# Uso (desde cualquier carpeta del repo):
#   bash scripts/ci/freno-migraciones.sh --base <commit>   migraciones agregadas o cambiadas desde <commit>
#   bash scripts/ci/freno-migraciones.sh --todas           todas las de supabase/migrations
#   bash scripts/ci/freno-migraciones.sh <archivo.sql>...  esos archivos, con ruta desde la raíz del repo
#                                                          (deploy: la lista del dry-run)
# Con --base vacío o 0000000 (primer push de una rama) revisa todas: ante la duda, más y no menos.
# Sale con 0 si pasa, 1 si frena y 2 ante un error de uso, de git o de lectura.
set -euo pipefail

raiz=$(git rev-parse --show-toplevel)
cd "$raiz"

archivos=()
if [ "${1:-}" = "--base" ]; then
  if [ $# -ne 2 ]; then
    echo "Uso: bash scripts/ci/freno-migraciones.sh --base <commit> | --todas | <archivo.sql>..."
    exit 2
  fi
  base="$2"
  if [ -z "$base" ] || [[ $base =~ ^0+$ ]]; then
    echo "Sin commit base: se revisan todas las migraciones."
    set -- --todas
  else
    if ! git cat-file -e "${base}^{commit}" 2>/dev/null; then
      echo "ERROR: el commit base $base no está en el clon (¿falta fetch-depth: 0?)"
      exit 2
    fi
    lista=$(git diff --name-only --diff-filter=ACMR "$base"...HEAD -- 'supabase/migrations/*.sql') || {
      echo "ERROR: git diff contra $base falló"
      exit 2
    }
    if [ -n "$lista" ]; then mapfile -t archivos <<<"$lista"; fi
    echo "Migraciones nuevas o cambiadas desde ${base:0:12}: ${#archivos[@]}"
  fi
fi
if [ "${1:-}" = "--todas" ]; then
  shopt -s nullglob
  archivos=(supabase/migrations/*.sql)
  shopt -u nullglob
elif [ "${1:-}" != "--base" ]; then
  archivos=("$@")
fi

if [ ${#archivos[@]} -eq 0 ]; then
  echo "OK: no hay migraciones nuevas para revisar"
  exit 0
fi
exec node scripts/ci/freno-migraciones.ts "${archivos[@]}"
