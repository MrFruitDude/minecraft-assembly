#!/bin/bash
# The wormhole's geometry, shader, module and the way through without the game: test/t_wormhole.mm, test/t_whlens.mm, test/t_whway.cpp, then each once for every planted fault,
# which it has to notice. Some seconds. Usage: test/wormhole.sh [folder for its objects]
set -u
cd "$(dirname "$0")/.." || exit 1
T=${1:-$(mktemp -d /tmp/wormhole.XXXXXX)}; mkdir -p "$T"
[ $# -gt 0 ] || trap 'rm -rf "$T"' EXIT
for m in whgeo wormhole jmath whway; do clang -arch arm64 -Wa,-defsym,HARNESS=1 -I src/inc -I build/gen -c src/$m.s -o "$T/$m.o" || exit 1; done
clang++ -std=c++17 -O2 -fobjc-arc -arch arm64 test/t_wormhole.mm "$T"/{whgeo,wormhole,jmath}.o -framework Metal -framework Foundation -o "$T/t" || exit 1
clang++ -std=c++17 -O2 -fobjc-arc -arch arm64 test/t_whlens.mm "$T/whgeo.o" -framework Metal -framework Foundation -framework CoreGraphics -framework ImageIO -o "$T/lens" || exit 1
clang++ -std=c++17 -O2 -arch arm64 test/t_whway.cpp "$T"/{whway,whgeo}.o -o "$T/way" || exit 1
J=(); run() { n=$1; shift; ("$@" > "$T/out.$n" 2>&1; echo $? > "$T/rc.$n") & J+=("$n"); }     # all at once, none hangs on another
rm -f "$T"/rc.* "$T"/out.*
run flat "$T/t"; run film "$T/t" --film 1; run lens "$T/lens"; run way "$T/way"
for l in 8 32; do for v in near aside behind; do run "lens$l.$v" "$T/lens" --throat $l --size 160 90 --rays 5 --view $v; done; done     # thin rings: more rays
for f in 1 2 3 4; do run "way.fault$f" "$T/way" --fault $f; done
for f in 1 2 3 4 5; do run "t.fault$f" "$T/t" --fault $f; done
for f in 6 7; do run "t.fault$f" "$T/t" --film 1 --fault $f; done
for f in 1 3 4 5; do run "lens.fault$f" "$T/lens" --fault $f --view near; done
run lens.fault2 "$T/lens" --fault 2 --view leaving
run lens.fault6 "$T/lens" --fault 6 --view inside
wait; bad=0
for n in "${J[@]}"; do
    rc=$(cat "$T/rc.$n")
    case $n in
    *.fault*)
        if [ "$rc" = 0 ]; then echo "$n was not noticed"; bad=1
        elif ! grep -q ' failed$' "$T/out.$n"; then echo "$n: it did not get to the end"; bad=1
        else echo "$n noticed: $(tail -1 "$T/out.$n")"; fi;;
    *) cat "$T/out.$n"; [ "$rc" = 0 ] || { echo "$n failed"; bad=1; };;
    esac
done
[ $bad = 0 ] && echo "wormhole: all good"
exit $bad
