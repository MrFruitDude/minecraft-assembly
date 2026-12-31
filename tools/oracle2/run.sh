#!/bin/sh
# Runs cargo for the oracle with its target directory in a scratch folder (about 20 GB; SCRATCH=DIR chooses the disk):
#   tools/oracle2/run.sh check|quick|client [fixture names]
# The scratch path is kept in build/oracle2-scratch; delete that directory when finished.
set -e
cd "$(dirname "$0")"
root=$(cd ../.. && pwd)
note=$root/build/oracle2-scratch
work=$(cat "$note" 2>/dev/null || true)
if [ -z "$work" ] || [ ! -d "$work" ]; then
    work=$(mktemp -d "${SCRATCH:-${TMPDIR:-/tmp}}/oracle2.XXXXXX") || exit 1
    echo "$work" > "$note"
fi
export CARGO_TARGET_DIR="$work/target" TMPDIR="$work/tmp" RUSTC_BOOTSTRAP=1 RUSTFLAGS="-Zthreads=8"
mkdir -p "$TMPDIR"
free() { df -m /System/Volumes/Data | awk 'NR==2 {print $4}'; }
# 2 GB of the system disk stay free; to start, there is room for most_own on top of that.
# The system disk only gets the dumps and the published files, never anything of cargo; swap grows there too.
# No file read from the player's install goes to the scratch folder: the dumps stay in build/.
least_start=2150 least_free=2048 least_ever=1500 most_own=100
start=$(free); low=$work/lowest; echo "$start" > "$low"
echo "system disk before: $start MB free"
[ "$start" -ge $least_start ] || { echo "stopped: system disk below $least_start MB"; exit 1; }
most=$work/most; echo 0 > "$most"
own() { du -sm "$root/build/oracle2-a" "$root/build/oracle2-b" 2>/dev/null | awk '{n += $1} END {print n + 0}'; }
below() { for c in $(pgrep -P "$1"); do [ "$c" = "$2" ] || { echo "$c"; below "$c" "$2"; }; done; }
# Prints the free space every 10 seconds. Ends this script and its own processes when it stays below least_free
# for half a minute (others' short dips do not count), at once below least_ever or when the dumps are too large.
watch() {
    me=$(sh -c 'echo $PPID'); short=0
    while sleep 10; do
        now=$(free); echo "system disk: $now MB free"
        # What this job itself writes there: the two dumps (the target and TMPDIR are on the external disk).
        own=$(own); [ "$own" -le "$(cat "$most")" ] || echo "$own" > "$most"
        [ "$now" -ge "$(cat "$low")" ] || echo "$now" > "$low"
        if [ "$now" -lt $least_free ]; then short=$((short + 1)); else short=0; fi
        if [ $short -ge 3 ] || [ "$now" -lt $least_ever ] || [ "$own" -gt $most_own ]; then
            echo "stopped: system disk $now MB free (limit $least_free, at once $least_ever), own files $own MB (limit $most_own)"
            mine=$(below $$ "$me"); kill -TERM $$; kill -TERM $mine 2>/dev/null
            return
        fi
    done
}
watch & watcher=$!
finish() {
    kill $watcher 2>/dev/null || true
    rm -rf "$root/build/oracle2-a" "$root/build/oracle2-b" "$root/build/oracle2-a.z"
    end=$(free); least=$(cat "$low"); [ "$end" -ge "$least" ] || least=$end
    echo "system disk after: $end MB free, lowest $least, whole disk down by $((start - least)) MB, own dumps at most $(cat "$most") MB"
}
trap finish EXIT
trap 'exit 1' TERM INT HUP
guard() { "$@"; }
out=$root/build/fixtures2
data=${ORACLE2_DATA:-$root/build/bench/horizon/horizon-macos-arm64/.local/horizon-client/26.4.1}
export ORACLE2_PACK="${ORACLE2_PACK:-$root/build/pack/26.4.1.pack}"
export ORACLE2_IN="$root/build/oracle2-in"
mode=$1; shift
# What this tool's own fixtures take on the disk, in KB; the block cases, sessions and saved structures are other people's.
mine() {
    find "$out" -type f ! -path '*/blocks/*' ! -name 'session_*' ! -name 'sg_saved*' -exec stat -f %b {} + |
        awk '{n += $1} END {print int(n / 2)}'
}
# The same for the dump $a, less the published files it replaces.
more() {
    find "$a" -type f | while IFS= read -r f; do
        old=$(stat -f %b "$out/${f#"$a"/}" 2>/dev/null || echo 0)
        echo $(($(stat -f %b "$f") - old))
    done | awk '{n += $1} END {print int(n / 2)}'
}
# publish BINARY GROUP...: every fixture is dumped twice; it is published only when both dumps agree.
# Each group is its own process, so one that fails does not hold back the others.
publish() {
    bin=$1; shift
    a=$root/build/oracle2-a; b=$root/build/oracle2-b
    for g in "$@"; do
        rm -rf "$a" "$b"; mkdir -p "$a" "$b" "$out"
        first=0; second=0
        case $g in
        # These load the whole world generation: one dump after the other, for the memory.
        fc*|f2cases|dims|sg*) "$bin" "$data" "$a" "$g" || first=1; "$bin" "$data" "$b" "$g" > /dev/null 2>&1 || second=1 ;;
        *)
            "$bin" "$data" "$b" "$g" > /dev/null 2>&1 & twin=$!
            "$bin" "$data" "$a" "$g" || first=1
            wait $twin || second=1 ;;
        esac
        [ $first$second = 00 ] || bad=1
        [ $first$second = 00 ] || echo "FAILED group $g (what it had finished is still published)"
        # A module that did not compile leaves its group empty.
        [ -n "$(ls -A "$a")" ] || { bad=1; echo "nothing from group $g"; continue; }
        # Compressed by the file system; readers see the same bytes. Compared with the second dump below.
        rm -rf "$a.z"; ditto --noclone --hfsCompression "$a" "$a.z" && rm -rf "$a" && mv "$a.z" "$a"
        size=$((($(mine) + $(more)) / 1024 + 1))
        [ $size -le 120 ] || { bad=1; echo "not published: $g would make $size MB of the 120 allowed"; ls -l "$a"; continue; }
        for f in "$a"/*; do
            [ -f "$f" ] || continue
            n=$(basename "$f")
            cmp "$f" "$b/$n" || { bad=1; echo "NOT deterministic: $n"; continue; }
            mv "$f" "$out/.$n.tmp" && mv "$out/.$n.tmp" "$out/$n"
            echo "published $n $(stat -f %z "$out/$n")"
        done
        # Directories of text cases (spawn_chunk).
        for f in "$a"/*/; do
            [ -d "$f" ] || continue
            n=$(basename "$f")
            diff -r "$f" "$b/$n" > /dev/null || { echo "NOT deterministic: $n/"; continue; }
            mkdir -p "$out/$n" && mv "$f"/* "$out/$n/"
            echo "published $n/ $(ls "$out/$n" | wc -l) files"
        done
    done
    rm -rf "$a" "$b"
    echo "my fixtures: $(($(mine) / 1024 + 1)) MB of 120 on the disk"
}
# Horizon's own example world_probe on the cases of tools/blk_cases.py (docs/oracle/blocks.md).
# Skips a family whose answers are newer than its cases.
blocks() {
    CARGO_PROFILE_DEV_DEBUG=0 CARGO_PROFILE_DEV_OPT_LEVEL=1 CARGO_PROFILE_DEV_INCREMENTAL=false \
    CARGO_PROFILE_DEV_DEBUG_ASSERTIONS=false CARGO_PROFILE_DEV_OVERFLOW_CHECKS=false \
        guard cargo build --locked --manifest-path "$root/reference/horizon/Cargo.toml" \
        -p horizon-world --example world_probe || { echo "world_probe did not build"; return 1; }
    probe=$CARGO_TARGET_DIR/debug/examples/world_probe
    b=$out/blocks
    for f in place survive fluid update random redstone portal; do
        case $f in
        place) program=level_place_fixture ;;
        survive) program=level_shape_fixture ;;
        portal) program=portal_travel_fixture ;;
        *) program=block_update_fixture ;;
        esac
        [ -f "$b/$f.jsonl" ] || continue
        [ "$b/$f.txt" -nt "$b/$f.jsonl" ] && continue
        if "$probe" $program "$data" "$b/$f.jsonl" "$b/.$f.1" 2> "$b/.$f.err" &&
            "$probe" $program "$data" "$b/$f.jsonl" "$b/.$f.2" 2>> "$b/.$f.err"; then
            if cmp "$b/.$f.1" "$b/.$f.2"; then
                mv "$b/.$f.1" "$b/$f.txt"
                echo "published blocks/$f.txt: $(wc -l < "$b/$f.jsonl") cases, $(wc -l < "$b/$f.txt") lines, $(stat -f %z "$b/$f.txt") bytes"
            else
                echo "NOT deterministic: $f"
            fi
        else
            echo "FAILED $f after $(wc -l < "$b/.$f.1") lines: $(tail -3 "$b/.$f.err")"
            tail -1 "$b/.$f.1" | cut -c1-300
        fi
        rm -f "$b/.$f.1" "$b/.$f.2" "$b/.$f.err"
    done
}
# New modules are features: when they do not all compile together, each is tried alone and the good ones are used.
quick() {
    [ $# -gt 0 ] || set -- play f2math blockuse fcorder f2cases fcreal dims sgstarts sgblocks vitals worldgen
    good=blockuse,structure,features2,features
    if ! guard cargo build --features "$good" --bin oracle2; then
        good=
        for new in blockuse features2 features structure; do
            guard cargo build --features "$new" --bin oracle2 && good=$good,$new
        done
        guard cargo build --features "$good" --bin oracle2 || return 1
    fi
    echo "quick built with: $good"
    publish "$CARGO_TARGET_DIR/debug/oracle2" "$@"
}
client() {
    [ $# -gt 0 ] || set -- menu recipe projectile vitals path entity interp host nether loot spawn probes model entmodel enchfx water boat cart horse mounts land trade village command spawners
    python3 harness.py "$data" "$ORACLE2_IN" || echo "harness.py failed"
    good=client,mounts,horse,cart,boat,land,water,entmodel,enchfx,projectile,vitals
    if ! guard cargo build --features "$good" --bin oracle2-client; then
        # Keeps every module that compiles on top of the ones before it.
        good=client
        for new in vitals projectile land water entmodel enchfx boat cart horse mounts; do
            guard cargo build --features "$good,$new" --bin oracle2-client && good=$good,$new
        done
        guard cargo build --features "$good" --bin oracle2-client || return 1
    fi
    echo "built with: $good"
    publish "$CARGO_TARGET_DIR/debug/oracle2-client" "$@"
}
# Horizon's own sculk recorder (docs/oracle/sculk.md), in the finished client next to the prepared resources:
# nightly-2026-12-28, whose sculk rules and recorder are those of reference/horizon. No window, no network, a home
# of its own in build/ that is deleted again (it may hold caches of the player's data), nothing written to build/bench.
sculk() {
    h=$root/build/oracle2-home; in=$out/blocks/sculk_scenarios.txt
    for n in 1 2; do
        rm -rf "$h"; mkdir -p "$h/game" "$h/home" "$h/launcher" "$h/data" "$h/config"
        code=0
        (cd "$h/game" && env TMPDIR="$h" HORIZON_HOME="$h/home" HORIZON_LAUNCHER_HOME="$h/launcher" XDG_DATA_HOME="$h/data" \
            XDG_CONFIG_HOME="$h/config" HORIZON_NO_AUDIO=1 HORIZON_LAUNCHER_NO_SELF_UPDATE=1 RUST_MIN_STACK=16777216 \
            HORIZON_SCULK_FIXTURE="$in,$out/.sculk.$n" sandbox-exec -p "(version 1)(allow default)(deny network*)\
(deny file-write* (subpath \"$root/build/bench\"))(deny file-read* (regex #\"/launcher_(msa_credentials|accounts)\"))" \
            "${data%/.local/*}/horizon-client" --offscreen --game-dir "$h/game" --resources "$data") > "$root/build/oracle2-sculk.log" 2>&1 || code=$?
        echo "sculk run $n: exit $code, $(grep -c '^== ' "$out/.sculk.$n") scenarios, home $(du -sm "$h" | cut -f1) MB"
        [ $code = 0 ] || { bad=1; tail -5 "$root/build/oracle2-sculk.log"; }
    done
    rm -rf "$h"
    if [ -z "$bad" ] && cmp "$out/.sculk.1" "$out/.sculk.2"; then
        mv "$out/.sculk.1" "$out/sculk.txt"; rm -f "$out/.sculk.2"
        echo "published sculk.txt $(stat -f %z "$out/sculk.txt")"
    else
        bad=1; echo "sculk not published, the two texts stay as .sculk.1 and .sculk.2"
    fi
}
case $mode in
# The usual turn: the block probes, then both binaries; one failing does not stop the others.
check)
    blocks || true
    client || echo "client failed"
    quick || echo "quick failed" ;;
blocks) blocks ;;
# The first small job: builds the quick binary and makes the play packets only.
play) quick play ;;
quick) quick "$@" ;;
# What is still open. A finished stage is noted in build/oracle2-done and skipped the
# next time; a+b are short groups that share a stage.
rest)
    done=$root/build/oracle2-done; touch "$done"
    for stage in client:trade+village client:nether quick:f2cases client:interp client:land+cart+water sculk:all quick:dims client:mounts+command quick:fcorder+fcreal; do
        grep -qx "$stage" "$done" && continue
        echo "stage $stage"; bad=
        ${stage%%:*} $(echo "${stage#*:}" | tr + " ") || bad=1
        if [ -z "$bad" ]; then echo "$stage" >> "$done"; echo "done $stage"; else echo "FAILED stage $stage"; fi
    done ;;
client) client "$@" ;;
esac
df -h /System/Volumes/Data | tail -1; du -sh "$work"
