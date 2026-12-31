#!/bin/sh
# test/dpsel.sh: the data packs of a new world (src/dpsel.s with src/respack.s), on folders it makes itself
cd "$(dirname "$0")/.." || exit 1
b=build/t_dpsel; mkdir -p "$b/o"; I="${INC:--I src/inc}"
clang -arch arm64 $I -I src/inc -c "${DPSEL:-src/dpsel.s}" -o "$b/o/dpsel.o" || exit 1
clang -arch arm64 $I -I src/inc -c "${RESPACK:-src/respack.s}" -o "$b/o/respack.o" || exit 1
for m in rt json gfx assets options; do [ -f src/$m.s ] || continue; clang -arch arm64 -I src/inc -I build/gen -I src -c "src/$m.s" -o "$b/o/$m.o" || exit 1; done
clang -arch arm64 -I src/inc -c test/t_dpsel.s -o "$b/o/t_dpsel.o" || exit 1
clang -arch arm64 -Wl,-dead_strip,-e,_t_dpsel "$b"/o/*.o -o "$b/t_dpsel" -lz -framework Metal -framework AppKit -framework QuartzCore -framework Foundation -framework CoreGraphics || exit 1
python3 test/dpsel.py "$b/t_dpsel" "$PWD/$b/files"; r=$?
[ $r = 0 ] && rm -r "$b/files"
exit $r
