#!/bin/bash
# Commands with a host and two stand-in guests, then the command tree they get.
#   test/guests.sh
# OVER=DIR: sources in DIR are used instead of the ones in src/ (to test a patch before it is applied).
# Works in build/t_gamecmd/guests; the test writes build/t_gamecmd/tree<level>.bin, which t_cmdtree.py reads.
cd "$(dirname "$0")/.." || exit 2
export O=build/t_gamecmd/guests OVER; mkdir -p "$O"; : > "$O/bad"
export INC="${OVER:+-I$OVER/inc} -Isrc/inc -Ibuild/gen -Isrc -Itest -I."
mods=$(python3 -I -c "
import re;print(' '.join(m for m in re.sub(r'\\\\\n',' ',open('Makefile').read().split('MODS :=')[1]).split('\n')[0].split() if m != 'main'))")
# /dialog is tested too, also while the Makefile does not have its module yet
case " $mods " in *" dlgcmd "*) ;; *) mods="$mods dlgcmd";; esac
# the stand-ins of the test take the place of these five of serve.s
sed -E 's/_srv_(players|as|name|uuid|show)([^a-z_0-9]|$)/_srv0_\1\2/g' src/serve.s > "$O/serve.s"
one() { f=src/$1.s; [ -n "$OVER" ] && [ -f "$OVER/$1.s" ] && f=$OVER/$1.s; [ "$1" = serve ] && f=$O/serve.s
  clang -arch arm64 $INC -c "$f" -o "$O/$1.o" || echo "$1" >> "$O/bad"; }
export -f one
echo $mods | tr ' ' '\n' | xargs -P 6 -n 1 bash -c 'one "$0"'
clang -arch arm64 $INC -Wa,-defsym,GUESTS=1 -c test/t_gamecmd.s -o "$O/t.o" || exit 1
clang -arch arm64 $INC -c test/harness.s -o "$O/harness.o" || exit 1
[ -s "$O/bad" ] && { echo "guests: do not assemble: $(cat "$O/bad")"; exit 1; }
clang -arch arm64 $(for m in $mods; do echo "$O/$m.o"; done) "$O/t.o" "$O/harness.o" -o "$O/run" -lz -framework Metal -framework AppKit \
  -framework QuartzCore -framework Foundation -framework CoreGraphics -framework AudioToolbox -framework Security 2>&1 | grep -v 'ld: w'
[ ${PIPESTATUS[0]} = 0 ] || { echo 'guests: does not link'; exit 1; }
"$O/run" > "$O/log" 2>&1; r=$?
grep '^FAIL\|^SKIP' "$O/log" | head -40; echo "guests: exit $r, $(tail -1 "$O/log")"
python3 test/t_cmdtree.py | grep 'FAIL\|SKIP\|tests,'; t=${PIPESTATUS[0]}
[ $r = 0 ] && [ $t = 0 ]
