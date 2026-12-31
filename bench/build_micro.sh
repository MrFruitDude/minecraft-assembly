#!/bin/sh
# Assembles bench/micro.s with the game's own src/*.s (all but main.s) into build/bench/asm/micro.
set -e
cd "$(dirname "$0")/.."
b=build/bench/asm; mkdir -p "$b"
[ -f build/gen/client_id.inc ] || { echo "run make once first (build/gen/client_id.inc is missing)" >&2; exit 1; }
objs=""
for s in bench/micro.s src/*.s; do
  [ "$s" = src/main.s ] && continue
  o="$b/$(basename "$s" .s).o"
  clang -arch arm64 -I src/inc -I build/gen -c "$s" -o "$o"
  objs="$objs $o"
done
clang -arch arm64 -Wl,-dead_strip $objs -o "$b/micro" -lz -framework Metal -framework AppKit -framework QuartzCore \
  -framework Foundation -framework CoreGraphics -framework AudioToolbox -framework Security
