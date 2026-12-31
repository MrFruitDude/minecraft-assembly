#!/bin/sh
# test/opui.sh OBJECTS: what the edit screens of the operator blocks make of a text. OBJECTS as for test/vil_replay.sh: a
# folder with every module of the game assembled, or a file
# that names them all. INC=folder of includes that go before those of src/inc.
cd "$(dirname "$0")/.." || exit 1
o=$1; t=t_opui; b=build/t_opui; mkdir -p "$b"
for s in $t harness; do clang -arch arm64 ${INC:+-I "$INC"} -I src/inc -I test -I src -c test/$s.s -o "$b/$s.o" || exit 1; done
if [ -f "$o" ]; then list=$(grep -v '/opui\.o$' "$o"); else
    list=
    for n in $(python3 -c "import re; print(re.search(r'^MODS := (.*)', open('Makefile').read().replace(chr(92) + chr(10), ' '), re.M)[1])"); do
        [ "$n" = opui ] || list="$list $o/$n.o"
    done
fi
# shellcheck disable=SC2086
clang -arch arm64 -Wl,-dead_strip -Wl,-w -Wl,-e,_$t $list "$b/$t.o" "$b/harness.o" -o "$b/$t" -lz -framework Metal \
  -framework AppKit -framework QuartzCore -framework Foundation -framework CoreGraphics -framework AudioToolbox -framework Security || exit 1
exec "$b/$t"
