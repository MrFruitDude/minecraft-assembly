#!/bin/sh
# test/recreate.sh: what Re-Create (src/recreate.s) reads of a world, on folders it makes itself
cd "$(dirname "$0")/.." || exit 1
b=build/t_recreate; mkdir -p "$b"
clang -arch arm64 -I src/inc -I build/gen -I src -Wa,-defsym,RC_TEST=1 -c "${RECREATE:-src/recreate.s}" -o "$b/recreate.o" || exit 1
clang -arch arm64 -I src/inc -c test/t_recreate.s -o "$b/t_recreate.o" || exit 1
for m in rt nbt options netbuf; do clang -arch arm64 -I src/inc -I build/gen -I src -c "src/$m.s" -o "$b/$m.o" || exit 1; done
clang -arch arm64 -Wl,-dead_strip,-e,_t_recreate "$b"/*.o -o "$b/t_recreate" -lz || exit 1
python3 test/recreate.py "$b/t_recreate" "$b/files"; r=$?
[ $r = 0 ] && rm -r "$b/files"
exit $r
