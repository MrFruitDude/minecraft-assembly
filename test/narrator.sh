#!/bin/sh
# test/t_narrator.s against test/narrator_ref.py: src/narrator.s with the real screens.s, gui.s, options.s and text.s. Nothing is heard
set -e
cd "$(dirname "$0")/.."
b=build/t_narrator; mkdir -p $b/o
sc=${SCREENS:-src/screens}          # another copy of screens.s, without its .s
o=""
for s in test/t_narrator test/harness test/stub_piston test/stub_gui test/stub_level src/rt src/narrator src/projectile src/score src/book $sc \
  src/gui src/text src/assets src/font src/json src/pack src/item src/menu src/recipe src/options src/nbt src/rng src/model src/gfx src/entity src/jmath src/toast; do
  clang -arch arm64 -Wa,-defsym,HARNESS=1 -I src/inc -c $s.s -o $b/o/$(basename $s).o; o="$o $b/o/$(basename $s).o"
done
L="-lz -framework Metal -framework AppKit -framework QuartzCore -framework Foundation -framework CoreGraphics -framework AudioToolbox -framework Security"
# what is missing does nothing, or is an empty place
clang -arch arm64 $o -o $b/run $L 2>&1 | sed -n 's/^  "\(_[a-z0-9_]*\)", referenced from:$/\1/p' | while read n; do
  if cat src/*.s src/inc/*.inc $sc.s | grep -q "bl* $n\$"; then printf '.text\n.p2align 2\n.globl %s\n%s: mov x0, #0\n ret\n' $n $n; else echo ".comm $n,64,3"; fi
done > $b/none.s
clang -arch arm64 -c $b/none.s -o $b/o/none.o
clang -arch arm64 $o $b/o/none.o -o $b/run $L
python3 test/narrator_ref.py make
$b/run speak
$b/run
python3 test/narrator_ref.py
test "$(stat -f %z $b/speech.aiff)" -gt 1000
rm -rf $b/o $b/run $b/none.s $b/speech.aiff
