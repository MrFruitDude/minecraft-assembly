#!/bin/sh
# lvljobs.sh [OBJECTS [lvlswap | lvlload | chain]]: test/t_lvljobs.s, or that one, with every module of the game but main.s, from the objects of a test build
cd "$(dirname "$0")/.." || exit 2
o=${1:-build/tobj}; t=${2:-lvljobs}; b=build/t_$t; mkdir -p $b
[ -e "$o/save.o" ] || { echo "$t: no objects in $o"; exit 2; }
for f in test/t_$t.s test/harness.s; do clang -arch arm64 -Wa,-defsym,HARNESS=1 -I src/inc -I build/gen -c $f -o $b/$(basename $f .s).o || exit 1; done
clang -arch arm64 $b/t_$t.o $b/harness.o $(ls $o/*.o | grep -v '/main\.o$') -o $b/run -lz -framework Metal -framework AppKit -framework QuartzCore \
  -framework Foundation -framework CoreGraphics -framework AudioToolbox -framework Security 2>&1 | grep -v 'tentative\|^$'
exec $b/run
