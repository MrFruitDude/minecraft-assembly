#!/bin/sh
# [OLD=1] setjobs.sh OBJECTS OUT: builds test/t_set.s with every module of the game but main.s, from the objects of a test build, without the GPU's buffers
cd "$(dirname "$0")/.." || exit 2
o=$1; b=$(mktemp -d /tmp/setjobs.XXXXXX); trap 'rm -rf "$b"' EXIT
sed 's/^FN _gfx_mesh_upload$/FN _gfx_mesh_upload0/; s/^FN _gfx_mesh_free$/FN _gfx_mesh_free0/' src/gfx.s > "$b/gfx.s"
for f in "$b/gfx.s" test/t_set.s test/harness.s ${OLD:+test/setold.s}; do clang -arch arm64 -Wa,-defsym,HARNESS=1 -I src/inc -I build/gen -I src -c "$f" -o "$b/$(basename "$f" .s).o" || exit 1; done
clang -arch arm64 "$b"/*.o $(ls "$o"/*.o | grep -vE '/(main|gfx)\.o$') -o "$2" -lz -framework Metal -framework AppKit -framework QuartzCore \
  -framework Foundation -framework CoreGraphics -framework AudioToolbox -framework Security 2>&1 | grep -vE 'tentative|^$'
[ -x "$2" ]
