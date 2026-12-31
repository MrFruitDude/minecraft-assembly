#!/bin/sh
# test/vil_replay.sh OBJECTS [scenes...]: villagers and iron golems against Horizon's recording. OBJECTS is a folder with
# every module of the game assembled, build/obj after a make or build/tobj after a make of the test build, or a file that
# names them all. "trade" in place of scenes: restocking and prices against vil_trade.bin instead.
cd "$(dirname "$0")/.." || exit 1
o=$1; shift; b=${VIL_OUT:-build/t_vil_replay}; mkdir -p "$b"
t=vil_replay; [ "$1" = trade ] && t=vil_trade
for s in t_$t harness; do clang -arch arm64 -I src/inc -I test -I src -c test/$s.s -o "$b/$s.o" || exit 1; done
if [ -f "$o" ]; then list=$(cat "$o"); else
    list=
    for n in $(python3 -c "import re; print(re.search(r'^MODS := (.*)', open('Makefile').read().replace(chr(92) + chr(10), ' '), re.M)[1])"); do
        list="$list $o/$n.o"
    done
fi
# shellcheck disable=SC2086
clang -arch arm64 -Wl,-dead_strip -Wl,-w -Wl,-e,_$t $list "$b/t_$t.o" "$b/harness.o" -o "$b/${t#vil_}" -lz -framework Metal \
  -framework AppKit -framework QuartzCore -framework Foundation -framework CoreGraphics -framework AudioToolbox -framework Security || exit 1
[ $t = vil_trade ] && exec "$b/trade"
exec python3 -B test/vil_scenes.py "$b/replay" "$b/scenes.bin" "$@"
