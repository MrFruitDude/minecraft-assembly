#!/bin/sh
# test/t_locator.s against test/locator_ref.py: src/locator.s with the real play.s, gui.s and projectile.s
set -e
cd "$(dirname "$0")/.."
b=build/t_locator; mkdir -p $b/o
sc=${SCREENS:-src/screens}          # another copy of screens.s, without its .s
o=""
for s in test/t_locator test/harness test/stub_piston test/stub_gui test/stub_level src/rt src/locator src/projectile src/score src/book $sc \
  src/gui src/text src/assets src/font src/json src/pack src/item src/menu src/recipe src/options src/nbt src/rng src/model src/gfx src/play src/netbuf src/entity src/chunkwire src/jmath; do
  clang -arch arm64 -I src/inc -c $s.s -o $b/o/$(basename $s).o; o="$o $b/o/$(basename $s).o"
done
L="-lz -framework Metal -framework AppKit -framework QuartzCore -framework Foundation -framework CoreGraphics -framework AudioToolbox -framework Security"
# what _proj_init only needs the address of becomes an empty place, what it calls does nothing
clang -arch arm64 $o -o $b/run $L 2>&1 | sed -n 's/^  "\(_[a-z0-9_]*\)", referenced from:$/\1/p' | while read n; do
  if grep -q "bl $n\$" src/projectile.s; then printf '.text\n.p2align 2\n.globl %s\n%s: mov x0, #0\n ret\n' $n $n; else echo ".comm $n,64,3"; fi
done > $b/none.s
clang -arch arm64 -c $b/none.s -o $b/o/none.o
clang -arch arm64 $o $b/o/none.o -o $b/run $L
python3 test/locator_ref.py make
$b/run
python3 test/locator_ref.py
rm -rf $b/o $b/run $b/none.s
