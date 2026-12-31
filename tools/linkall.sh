# Assembles every module into build/round/good (a bad one keeps its last good object) and links build/round/linked
M=$(sed -n '/^MODS/,/^SRC/p' Makefile | sed 's/MODS :=//;s/^SRC.*//;s/\\//')
echo $M | tr ' ' '\n' | xargs -P 4 -n 1 sh tools/linkall1.sh
o=''; for m in $M; do o="$o build/round/good/$m.o"; done
clang -arch arm64 -Wl,-dead_strip $o -o build/round/linked -lz -framework Metal -framework AppKit -framework QuartzCore -framework Foundation -framework CoreGraphics -framework AudioToolbox -framework Security 2>&1 | head -12
ls -la build/round/linked
