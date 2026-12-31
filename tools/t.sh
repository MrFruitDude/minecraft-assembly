#!/bin/sh
# Assembles and runs one module test in its own build folder:
#   tools/t.sh noise rng jmath jobs      builds test/t_noise.s with src/noise.s, src/rng.s, src/jmath.s, src/jobs.s and src/rt.s
# ASFLAGS="-Wa,-defsym,NAME=1" sets assembler symbols.
# TN=name uses test/t_<name>.s with the listed modules only.
set -e
cd "$(dirname "$0")/.."
m=$1; shift
b=build/t_${TN:-$m}; mkdir -p "$b"
objs=""
old=""; grep -q testold.inc "test/t_${TN:-$m}.s" && old=test/old.s
for s in $(printf '%s\n' "test/t_${TN:-$m}.s" test/harness.s $old src/rt.s "src/$m.s" $(for d in "$@"; do echo "src/$d.s"; done) | awk '!seen[$0]++'); do
  o="$b/$(basename "$s" .s).o"
  clang -arch arm64 $ASFLAGS -I src/inc -c "$s" -o "$o"
  objs="$objs $o"
done
clang -arch arm64 $objs -o "$b/run" -lz -framework Metal -framework AppKit -framework QuartzCore -framework Foundation -framework CoreGraphics -framework AudioToolbox -framework Security
exec "$b/run"
