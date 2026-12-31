#!/bin/sh
# Plays the whole game offscreen through scripts (see "scripts" in src/main.s) and checks the results.
#   make build/minecraft-asm-harness && test/e2e.sh
# A whole life in survival is in e2e_survival.sh. E2E_BIN names another build to play.
# Pictures and worlds go to build/e2e. The runs that do not depend on each other go at the same time.
set -u
cd "$(dirname "$0")/.."
out=$PWD/build/e2e
rm -rf "$out"; mkdir -p "$out"
# a copy, so that a build going on at the same time does not change the game under the test
bin=$out/game
cp "${E2E_BIN:-build/minecraft-asm-harness}" "$bin" || exit 2
export MCASM_HOME="$out/home"
fail=0
check() { # check NAME CONDITION...
  name=$1; shift
  if "$@"; then echo "ok    $name"; else echo "FAIL  $name"; fail=1; fi
}
run() { # run NAME WORLD ARGS... with the script on stdin
  name=$1; world=$2; shift 2
  cat > "$out/$name.txt"
  perl -e 'alarm 90; exec @ARGV' "$bin" --offscreen 960x540 --script "$out/$name.txt" --world "$out/$world" "$@" > "$out/$name.out" 2> "$out/$name.err"
  echo "exit $?" >> "$out/$name.out"
}
line() { grep "^$2 " "$out/$1.out" | sed -n "${3:-1}p"; }
exited() { [ "$(line "$1" exit)" = "exit 0" ]; }

# Same seed, different view distance: the same world
run gen4 w_gen4 --seed 12345 --radius 4 <<E &
ready
hash
pos
shot $out/spawn.bmp
time 13000
shot $out/dusk.bmp
time 18000
shot $out/night.bmp
E
run gen8 w_gen8 --seed 12345 --radius 8 <<E &
ready
hash
pos
stats
debug 1
shot $out/far.bmp
openinv
wait 2
screen
shot $out/inventory.bmp
E

# Edit, save, come back
run edit1 w_edit --seed 777 --radius 4 --creative <<E &
ready
wait 40
look 0 90
break
break
break
look 0 60
place 26
wait 1
hit
fly 1
input 16
wait 30
input 0
look 45 60
wait 5
hit
save
wait 1
hash
pos
E

# Survival: walk, fall, dig by hand, pick up what falls out
run move w_move --seed 4242 --radius 4 <<E &
ready
inv
wait 20
pos
input 1
wait 60
pos
input 17
wait 60
pos
input 0
look 0 90
wait 10
hit
buttons 1
wait 120
buttons 0
hit
wait 20
pos
health
inv
shot $out/dug.bmp
E

# Far and back again, more than the chunk table is wide
run travel w_travel --seed 99 --radius 4 --creative <<E &
ready
hash
fly 1
tp 3000 150 -3000
ready
stats
shot $out/travel.bmp
tp -20000 150 20000
ready
stats
tp 8.5 150 8.5
ready
stats
E
wait

run edit2 w_edit --seed 1 --radius 4 <<E
ready
hash
pos
shot $out/reloaded.bmp
E

for n in gen4 gen8 edit1 edit2 move travel; do check "$n finishes" exited $n; done
check "the view distance does not change the world" [ "$(line gen4 hash)" = "$(line gen8 hash)" ]
check "blocks and light survive saving" [ "$(line edit1 hash)" = "$(line edit2 hash)" ]
check "the player stays where they saved" [ "$(line edit1 pos)" = "$(line edit2 pos)" ]
check "breaking removes blocks" [ "$(line edit1 break | cut -d' ' -f2)" -gt 0 ]
check "walking moves" [ "$(line move pos 1)" != "$(line move pos 2)" ]
check "placing puts the block there" [ "$(line edit1 hit 1 | cut -d' ' -f3,4)" = "id 26" ]
check "the inventory opens" [ "$(line gen8 screen)" = "screen 22" ]
check "a survival player starts with nothing" [ "$(grep '^inv' "$out/move.out" | sed -n 1p | tr -d ' ')" = "inv" ]
# grass 18 ticks and dirt 15, four between blocks: three in 120 ticks, then stone, which takes 151
check "three blocks of soil dug by hand are picked up" [ "$(grep '^inv' "$out/move.out" | sed -n 2p)" = "inv 0:dirt*3/0" ]
check "digging by hand reaches the next block" [ "$(line move hit 1)" != "$(line move hit 2)" ]
check "chunks are unloaded behind the player" [ "$(line travel stats 3 | cut -d' ' -f3)" -lt 400 ]
. test/e2e_trouble.sh
"$bin" > /dev/null 2>&1; check "the test build does not open a window" [ $? -ne 0 ]
[ $fail = 0 ] && echo "e2e: all passed"
exit $fail
