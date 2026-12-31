#!/bin/sh
# Builds and runs test/t_tutorial.s in build/t_tutorial: sh test/tutorial_run.sh [folder with the tutorial.s to test, else src]
# Needs a Minecraft install (MCASM_MINECRAFT_DIR) and build/pack/26.4.1.pack. SHOTS=folder also draws each hint there.
set -e
cd "$(dirname "$0")/.."
b=build/t_tutorial; mkdir -p "$b/o"
objs=""
for s in test/t_tutorial.s test/harness.s test/stub_gui.s src/rt.s src/gui.s src/text.s src/assets.s src/font.s src/json.s src/pack.s src/item.s src/nbt.s src/gfx.s src/options.s src/language.s src/model.s src/rng.s src/netbuf.s src/recipe.s; do
  o="$b/o/$(basename "$s" .s).o"
  clang -arch arm64 -I "${1:-src}" -I src/inc -I build/gen -I test -c "$s" -o "$o"
  objs="$objs $o"
done
clang -arch arm64 $objs -o "$b/run" -lz -framework Metal -framework AppKit -framework QuartzCore -framework Foundation -framework CoreGraphics -framework AudioToolbox -framework Security
exec perl -e 'alarm 60; exec @ARGV' "$b/run"
