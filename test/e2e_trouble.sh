# Worlds in trouble; part of e2e.sh, which has made build/e2e/w_edit. Nothing a player built may be
# lost, and the game has to say what is wrong.
region() { echo "$out/$1/dimensions/minecraft/overworld/region/r.0.0.mca"; }
sum() { shasum "$1" | cut -d' ' -f1; }
dig() { printf 'ready\nfly 0\nwait 60\nlook 0 90\nbreak\nbreak\nhash\n'; }
for w in locked readonly damaged newer nan; do cp -R "$out/w_edit" "$out/w_$w"; done

# One world, two games
printf 'ready\nwait 100000000\n' > "$out/holder.txt"
"$bin" --offscreen 320x180 --script "$out/holder.txt" --world "$out/w_locked" --radius 2 > "$out/holder.out" 2>&1 &
holder=$!
for i in 1 2 3 4 5 6 7 8 9 10; do
  lsof -p $holder 2> /dev/null | grep -q session.lock && break
  sleep 0.3
done
dig | run second w_locked --radius 2
check "a second game on one world is refused" [ "$(line second exit)" != "exit 0" ]
check "and says why" grep -q "already open" "$out/second.err"
kill -9 $holder; wait $holder 2> /dev/null
dig | run third w_locked --radius 2
check "a world is free again after a crash" exited third

# The rest does not depend on each other and runs at the same time
before=$(sum "$(region w_readonly)")
readonly_case() { # no permission to write
chmod 444 "$out"/w_readonly/dimensions/minecraft/overworld/region/*.mca
dig | run readonly w_readonly --radius 4 --creative
chmod 644 "$out"/w_readonly/dimensions/minecraft/overworld/region/*.mca
}

# Every chunk of a region: a damaged one is copied before it is replaced, one of a kind the game does
# not know is never replaced
python3 - "$(region w_damaged)" 9 "$(region w_newer)" 4 <<'PY'
import sys
for path, kind in zip(sys.argv[1::2], sys.argv[2::2]):
    data = bytearray(open(path, 'rb').read())
    for i in range(1024):
        at = int.from_bytes(data[i*4:i*4+3], 'big') * 4096
        if at:
            data[at+4] = int(kind)
    open(path, 'wb').write(data)
PY
damaged=$(sum "$(region w_damaged)"); newer=$(sum "$(region w_newer)")

# A damaged level.dat is not replaced, however long the path
d=$(printf 'x%.0s' $(seq 1 200))
long=$(printf '%.*s' $((600 - ${#out})) "long/$d/$d/$d")
mkdir -p "$out/$long"; echo "not a level" > "$out/$long/level.dat"

# Speeds that are no numbers. The list is: type 9, name, element type 6, i32 3, three doubles.
python3 - "$out/w_nan/level.dat" <<'PY'
import gzip, struct, sys
data = gzip.open(sys.argv[1]).read()
key = b'\x09\x00\x06Motion\x06\x00\x00\x00\x03'
at = data.index(key) + len(key)
data = data[:at] + struct.pack('>3d', float('nan'), float('inf'), float('nan')) + data[at+24:]
gzip.open(sys.argv[1], 'wb').write(data)
PY
check "the test found the speed" [ $? = 0 ]

readonly_case &
dig | run damaged w_damaged --radius 4 --creative &
dig | run newer w_newer --radius 4 --creative &
dig | run long "$long" --radius 2 &
printf 'ready\nwait 20\npos\n' | run nan w_nan --radius 2 &
wait
for n in third readonly damaged newer; do
  check "$n: a block was broken" [ "$(line $n break | cut -d' ' -f2)" -gt 0 ]
done
check "a failed save ends with an error" [ "$(line readonly exit)" = "exit 1" ]
check "and leaves the saved world alone" [ "$before" = "$(sum "$(region w_readonly)")" ]
check "a damaged region is copied before it is replaced" \
  sh -c "shasum '$(region w_damaged)'.damaged-* | grep -q $damaged"
check "a region of an unknown kind is never replaced" [ "$newer" = "$(sum "$(region w_newer)")" ]
check "and not saving there is an error" [ "$(line newer exit)" = "exit 1" ]
check "a damaged level.dat stays as it is" [ "$(cat "$out/$long/level.dat")" = "not a level" ]
check "and the game does not start" [ "$(line long exit)" != "exit 0" ]
check "speeds that are no numbers are dropped" \
  sh -c "grep '^pos' '$out/nan.out' | grep -v -q -i 'nan\|inf'"
