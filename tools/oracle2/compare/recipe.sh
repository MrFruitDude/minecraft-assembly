#!/bin/sh
# Compares recipe.s and blockent.s with Horizon's fixtures: tools/oracle2/compare/recipe.sh [differences shown per file]
set -e
cd "$(dirname "$0")/../../.."
b=build/oracle2-cmp; mkdir -p "$b"
rem=$(awk '/^\.set IT_REMAINDER,/ { sub(/,/, "", $2); print $3 }' src/inc/parity.inc)
objs=""
for m in recipe blockent item nbt json rng pack rt; do
  clang -arch arm64 -I src/inc -c "src/$m.s" -o "$b/$m.o"; objs="$objs $b/$m.o"
done
clang -arch arm64 -O1 -w -DLIMIT="${1:-8}" -DREMAINDER="$rem" tools/oracle2/compare/recipe.c $objs -o "$b/recipe" -lz
exec "$b/recipe"
