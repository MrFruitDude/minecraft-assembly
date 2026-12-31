#!/bin/sh
# Builds and runs test/t_credits.s in build/t_credits: sh test/credits_run.sh [credits.s to test, else src/credits.s]
# With MCASM_MINECRAFT_DIR on a folder that has the official 26.4.1 jar, how many lines its credits make is worked out here, by
# the rules of win_screen.rs's credits_lines, and compared. Only the number leaves the jar.
# UI_DIR=folder with another ui.inc, to test it before its screens are in the shared one.
set -e
cd "$(dirname "$0")/.."
b=build/t_credits; mkdir -p "$b/o"
src=${1:-src/credits.s}
jar="$MCASM_MINECRAFT_DIR/versions/26.4.1/26.4.1.jar"
if [ -n "$MCASM_MINECRAFT_DIR" ] && [ -f "$jar" ]; then
  WT_LINES=$(python3 -I - "$jar" <<'P'
import json, sys, zipfile
n = 0
for s in json.loads(zipfile.ZipFile(sys.argv[1]).read("assets/minecraft/texts/credits.json")):
    n += 5
    for d in s["disciplines"]:
        n += 3 if d["discipline"] else 0
        for t in d["titles"]:
            n += 1 + len(t["names"]) + 2
print(n)
P
)
  export WT_LINES
fi
objs=""
for s in test/t_credits.s test/harness.s test/stub_gui.s src/rt.s src/gui.s src/text.s src/assets.s src/font.s src/json.s src/pack.s src/item.s src/nbt.s src/gfx.s "$src"; do
  o="$b/o/$(basename "$s" .s).o"
  clang -arch arm64 -Wa,-defsym,WIN_TEST=1 -I "${UI_DIR:-src/inc}" -I src/inc -I build/gen -I test -c "$s" -o "$o"
  objs="$objs $o"
done
clang -arch arm64 $objs -o "$b/run" -lz -framework Metal -framework AppKit -framework QuartzCore -framework Foundation -framework CoreGraphics -framework AudioToolbox -framework Security
exec perl -e 'alarm 60; exec @ARGV' "$b/run"
