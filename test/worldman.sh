#!/bin/sh
# test/worldman.sh: Make Backup and Reset Icon of src/worldman.s on folders it makes itself. Needs no other module
cd "$(dirname "$0")/.." || exit 1
b=build/t_worldman; mkdir -p "$b"
for s in t_worldman harness; do clang -arch arm64 -I src/inc -I test -I src -c test/$s.s -o "$b/$s.o" || exit 1; done
clang -arch arm64 -I src/inc -I src -c src/rt.s -o "$b/rt.o" || exit 1
clang -arch arm64 -Wl,-e,_t_worldman "$b/t_worldman.o" "$b/harness.o" "$b/rt.o" -o "$b/t_worldman" -lz || exit 1
exec uv run --no-project python3 test/worldman.py "$b/t_worldman" "$b/files"
