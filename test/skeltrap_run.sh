#!/bin/sh
# test/skeltrap_run.sh OBJECTS: the skeleton trap in the whole game. OBJECTS is a folder with every module assembled,
# build/obj after a make, or one object made of them (ld -r) without the five modules this assembles itself.
cd "$(dirname "$0")/.." || exit 1
o=$1; b=build/t_skeltrap; mkdir -p "$b/own"; rm -f "$b"/own/*.o
python3 -I test/skeltrap_ref.py "$b/skeltrap_ref.inc" || exit 1
for s in t_skeltrap harness; do clang -arch arm64 -I src/inc -I test -I "$b" -c test/$s.s -o "$b/own/$s.o" || exit 1; done
own="skeltrap mobride animal_land_skelhorse hostile vehicle"
for s in $own; do clang -arch arm64 -Wa,-defsym,HARNESS=1 -I src/inc -I build/gen -c "src/$s.s" -o "$b/own/$s.o" || exit 1; done
l=""; if [ -f "$o" ]; then l=$o; else for m in "$o"/*.o; do [ -f "$b/own/$(basename "$m")" ] || l="$l $m"; done; fi
clang -arch arm64 -Wl,-dead_strip -Wl,-e,_skeltrap_test $l "$b"/own/*.o -o "$b/run" -lz -framework Metal -framework AppKit \
  -framework QuartzCore -framework Foundation -framework CoreGraphics -framework AudioToolbox -framework Security || exit 1
exec perl -e 'alarm 60; exec @ARGV' "$b/run"         # a hang ends after a minute
