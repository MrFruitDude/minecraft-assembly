#!/bin/sh
# sh test/t_feat.sh t_feat|t_feat_cases : builds that test with the world generation modules into build/t_feat/.
# X: more modules to link. Assembles only what changed. Functions of the running level are not linked: each becomes a trap.
cd "$(dirname "$0")/.." || exit 1
b=build/t_feat; t=${1:-t_feat_cases}; mkdir -p $b; objs=""
for m in blockplace blocks blocktick carver climate decorate density endportal feat_cave feat_end feat_eval feat_leaf feat_misc \
  feat_nether feat_ore feat_pset feat_surv feat_tdec feat_tree fluidtick jmath jobs json nbt noise pack redstone rng rt \
  surface template vterrain world worldgen $X /$t /harness; do
  case $m in /*) s=test$m.s;; *) s=src/$m.s;; esac
  o=$b/$(basename $s .s).o; new=$(find $s src/inc build/gen -name '*.[si]*' -newer $o 2>/dev/null | head -1)
  [ -f $o ] && [ -z "$new" ] || clang -arch arm64 -I src/inc -I build/gen -I test -c $s -o $o || exit 1
  objs="$objs $o"
done
link() { clang -arch arm64 $objs "$@" -o $b/$t -lz -framework Metal -framework AppKit -framework QuartzCore -framework Foundation \
  -framework CoreGraphics -framework AudioToolbox -framework Security 2>&1; }
{ echo .text; link | sed -n 's/^ *"\(_[A-Za-z0-9_]*\)", referenced from:.*/.globl \1%%\1: brk #1/p'; } > $b/traps.s
clang -arch arm64 -c $b/traps.s -o $b/traps.o && link $b/traps.o
