#!/bin/sh
# Offline server packet tests. Link every module but main.s to test/t_remote.s, then run test/remote_*.py in order.
# No window, no server but the test's own on 127.0.0.1.
#   sh test/remote.sh OUTDIR [SOURCE]      SOURCE: a folder with src and Makefile, build/round/tree without one. Its build/obj is used
cd "$(dirname "$0")/.." || exit 2
[ -n "$1" ] || { echo 'remote.sh: OUTDIR is missing'; exit 2; }
O=$1; T=$(cd "${2:-build/round/tree}" && pwd) || exit 2
mkdir -p "$O" || exit 2; O=$(cd "$O" && pwd)
objs=$(sed -n '/^MODS/,/^SRC/p' "$T/Makefile" | sed 's/^MODS *:=//;/^SRC/d;s/\\//g' | tr -s ' \n' '\n\n' | awk 'NF && $0 != "main" && !s[$0]++ {printf "build/obj/%s.o ", $0}')
make -C "$T" -j4 $objs > "$O/build.log" 2>&1 || { grep error "$O/build.log" | head; exit 1; }
for t in t_remote harness; do
  (R=$PWD; cd "$T" && clang -arch arm64 -I src/inc -I src -I build/gen -c "$R/test/$t.s" -o "$O/$t.o") || exit 1
done
(cd "$T" && clang -arch arm64 $objs "$O/t_remote.o" "$O/harness.o" -o "$O/run" -lz -framework Metal -framework AppKit -framework QuartzCore \
  -framework Foundation -framework CoreGraphics -framework AudioToolbox -framework Security) > "$O/link.log" 2>&1 || { grep -v warning "$O/link.log" | head; exit 1; }
all='maps dims mobs tags modes attrs ride border display'
RUN=$O/run; export RUN
bad=0
for t in $all; do
  python3 -B "test/remote_$t.py" > "$O/$t.log" 2>&1
  echo $? > "$O/$t.exit"
  [ "$(cat "$O/$t.exit")" = 0 ] || { bad=$((bad + 1)); grep -E 'FAIL|Error' "$O/$t.log" | head -5; }
  echo "$t: exit $(cat "$O/$t.exit"), $(grep -c '^ok' "$O/$t.log") ok"
done
[ $bad = 0 ] && rm -f "$O/run" "$O"/*.o
echo "remote.sh: $bad of 9 failed"
[ $bad = 0 ]
