#!/bin/sh
# test/t_ptoff.s: PARTICLE=another copy of particle.s, without its .s
set -e
cd "$(dirname "$0")/.."
b=build/t_ptoff; mkdir -p $b; o=""
for s in test/t_ptoff test/harness test/stub_level src/rt ${PARTICLE:-src/particle} src/blocks src/pack src/player src/jmath src/rng src/assets src/json src/model src/textures; do
  clang -arch arm64 -I src/inc -c $s.s -o $b/$(basename $s).o; o="$o $b/$(basename $s).o"
done
clang -arch arm64 $o -o $b/run -lz -framework Metal -framework AppKit -framework QuartzCore -framework Foundation -framework CoreGraphics -framework AudioToolbox -framework Security
$b/run && rm -rf $b
