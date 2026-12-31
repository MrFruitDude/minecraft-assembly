#!/bin/sh
# Builds a structure test into build/t_sg: sh test/sg_build.sh t_structloc | t_jigsaw | t_structure | t_sgchunk | t_sgsave | t_sgspawn | t_sgmem
# The level's functions (_lvl_*), which world generation never calls, become traps.
set -e
cd "$(dirname "$0")/.."
b=build/t_sg; mkdir -p $b; t=$1
mods="structure template jigsaw pieces decorate feat_eval feat_surv feat_pset feat_misc feat_tree feat_tdec feat_leaf feat_cave feat_nether feat_ore feat_end carver surface climate vterrain density noise rng jmath json nbt pack blocks rt blockplace blocktick redstone fluidtick world light ray"
[ "$t" = t_sgsave ] || [ "$t" = t_sgmem ] && mods="$mods worldgen save"
[ "$t" = t_sgspawn ] && mods="$mods worldgen save spawn"
[ "$t" = t_structure ] && mods=$(echo $mods | sed 's/ jigsaw pieces / /')    # it has its own in place of these
objs=""; old=""
for s in test/$t.s test/harness.s $(for m in $mods; do echo src/$m.s; done); do
  o=$b/$(basename $s .s).o; new=0
  [ -f $o ] || new=1
  for d in $s src/inc/*.inc; do [ $d -nt $o ] && new=1; done
  [ $new = 0 ] || old="$old $s"
  objs="$objs $o"
done
[ -z "$old" ] || printf '%s\n' $old | xargs -P 8 -I{} sh -c 'clang -arch arm64 -I src/inc -I build/gen -c {} -o '$b'/$(basename {} .s).o'
L="-lz -framework Metal -framework AppKit -framework QuartzCore -framework Foundation -framework CoreGraphics -framework AudioToolbox -framework Security"
clang -arch arm64 $objs -o $b/$t $L > $b/link.txt 2>&1 && exit 0
{ echo .text; sed -n 's/^  "\(.*\)", referenced from:/\1/p' $b/link.txt | while read s; do echo ".globl $s"; echo "$s: brk #0x77"; done; } > $b/stubs.s
clang -arch arm64 -c $b/stubs.s -o $b/stubs.o
clang -arch arm64 $objs $b/stubs.o -o $b/$t $L || { head -20 $b/link.txt; exit 1; }
