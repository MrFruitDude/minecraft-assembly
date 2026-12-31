#!/bin/sh
# test/opbox.sh: the box of a structure block (src/opbox.s), without the game around it
cd "$(dirname "$0")/.." || exit 1
b=build/t_opbox; mkdir -p "$b"
for s in test/t_opbox.s test/harness.s src/rt.s; do clang -arch arm64 -I src/inc -I test -I src -c $s -o "$b/$(basename $s .s).o" || exit 1; done
clang -arch arm64 -Wl,-e,_t_opbox "$b/t_opbox.o" "$b/harness.o" "$b/rt.o" -o "$b/run" || exit 1
exec "$b/run"
