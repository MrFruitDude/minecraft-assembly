#!/bin/sh
# test/spear_run.sh OBJECTS [SOURCES]: spears in the whole game. OBJECTS: a folder with every module assembled, build/obj after a
# make. SOURCES: a folder whose modules are assembled and take the place of the ones of the same name.
cd "$(dirname "$0")/.." || exit 1
o=$1; s=$2; b=build/t_spear; mkdir -p "$b/own"; rm -f "$b"/own/*.o
python3 -I test/spear_use_ref.py "$b/spear_ref.inc"; r=$?
[ $r = 3 ] && { echo "spear: SKIP, no reference/horizon"; exit 0; }; [ $r = 0 ] || exit 1
for t in t_spear harness; do clang -arch arm64 -I src/inc -I test -I "$b" -c test/$t.s -o "$b/own/$t.o" || exit 1; done
if [ -n "$s" ]; then for m in "$s"/*.s; do n=$(basename "$m" .s)
  clang -arch arm64 -Wa,-defsym,HARNESS=1 -I src/inc -I build/gen -I src -c "$m" -o "$b/own/$n.o" || exit 1; done; fi
l=""; for m in "$o"/*.o; do [ -f "$b/own/$(basename "$m")" ] || l="$l $m"; done
clang -arch arm64 -Wl,-dead_strip -Wl,-e,_spear_test $l "$b"/own/*.o -o "$b/run" -lz -framework Metal -framework AppKit \
  -framework QuartzCore -framework Foundation -framework CoreGraphics -framework AudioToolbox -framework Security || exit 1
exec perl -e 'alarm 60; exec @ARGV' "$b/run"         # a hang ends after a minute
