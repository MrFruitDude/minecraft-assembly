#!/bin/sh
# sh test/t_decorate.sh test    builds test/<test>.s (t_decorate, t_decorate_chunks, t_decorate_order) with the modules it
# needs into build/t_decorate; only what changed is assembled again. A module that does not assemble just now is taken as it
# was; symbols nobody has yet give 0, and are named.
cd "$(dirname "$0")/.." || exit 1
b=build/t_decorate; t=${1:-t_decorate}; mkdir -p $b; objs=""
mods=$(python3 -I - <<'P'
import re,os
t=open('Makefile').read().replace('\\\n',' ')
m=set(re.search(r'^MODS\s*:?=\s*(.*)$',t,re.M)[1].split())|set(''.split())
m|={f for f in ('feat_end','feat_ore','feat_tree','feat_leaf','feat_tdec','structure','template','jigsaw','pieces') if os.path.exists(f'src/{f}.s')}
print(' '.join(sorted(m-{'main','terrain','features'})))
P
)
for s in test/$t.s test/harness.s $(for m in $mods; do echo src/$m.s; done); do
  o=$b/$(basename $s .s).o; new=0
  [ -f $o ] || new=1
  for d in $s src/inc/*.inc; do [ $d -nt $o ] && new=1; done
  if [ $new = 1 ]; then
    if clang -arch arm64 -I build/gen -I src/inc -c $s -o $o.new 2>$b/err; then mv $o.new $o
    else head -6 $b/err; echo "DOES NOT ASSEMBLE $s"; [ -f $o ] || continue; fi
  fi
  objs="$objs $o"
done
L="-lz -framework Metal -framework AppKit -framework QuartzCore -framework Foundation -framework CoreGraphics -framework AudioToolbox -framework Security"
clang -arch arm64 $objs -o $b/$t $L 2>$b/err && exit 0
u=$(sed -n 's/^  "\(_[a-z][a-z]*_[A-Za-z0-9_]*\)", referenced.*/\1/p' $b/err)
[ -z "$u" ] && { grep -v '^ld: warn' $b/err; exit 1; }
{ echo .text; for x in $u; do printf '.globl %s\n%s:\n' $x $x; done; printf 'mov w0, #0\nret\n'; } > $b/stub.s
echo "STUBBED" $u
clang -arch arm64 -c $b/stub.s -o $b/stub.o && clang -arch arm64 $objs $b/stub.o -o $b/$t $L 2>&1 | grep -v '^ld: warn'
[ -x $b/$t ]
