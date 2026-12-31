#!/bin/sh
# test/al_replay.sh OBJECTS [scenes...]: the land animals against Horizon's recording. OBJECTS is a folder with every
# module of the game assembled, build/obj after a make or build/tobj after a make of the test build.
cd "$(dirname "$0")/.." || exit 1
o=$1; shift; b=${AL_OUT:-build/t_animal_land}; mkdir -p "$b"
for s in t_animal_land harness; do clang -arch arm64 -I src/inc -I test -c test/$s.s -o "$b/$s.o" || exit 1; done
clang -arch arm64 -Wl,-dead_strip -Wl,-e,_al_replay "$o"/*.o "$b/t_animal_land.o" "$b/harness.o" -o "$b/replay" -lz -framework Metal \
  -framework AppKit -framework QuartzCore -framework Foundation -framework CoreGraphics -framework AudioToolbox -framework Security || exit 1
python3 -I test/al_scenes.py "$b/scenes.bin" "$@" && "$b/replay" "$b/scenes.bin"
