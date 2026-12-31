g=build/round/good/$1
if clang -arch arm64 -Wa,-defsym,HARNESS=1 -I src/inc -I build/gen -c src/$1.s -o $g.new 2>$g.err; then mv $g.new $g.o; rm -f $g.err; else echo "bad $1: $(grep -m1 error $g.err)"; rm -f $g.new $g.err; fi
