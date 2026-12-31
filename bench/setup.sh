#!/bin/sh
# Fetches and prepares everything the benchmark needs into build/bench (about 1.4 GB). Safe to run again.
# Every download is pinned by checksum. Nothing is written outside build/bench.
set -e
cd "$(dirname "$0")/.."
root=$PWD; b=$root/build/bench
mc=${MCASM_MINECRAFT_DIR:-$HOME/Library/Application Support/minecraft}
commit=a397caeaceaf33013856fcc42e439022effa5edb          # Horizon Nightly 2026-12-28, targets 26.4.1
zip_sha256=5d1ff2299911a4297689cad5cea3e6985f07ddc2004b3836b353e87c968b5b2d
client_sha1=c51ee711a01fe08367403248f57ab6be85b372ac
server_sha1=20079a472e74225dc17f924ae69eb7710b372f58
export JAVA_HOME=${BENCH_JAVA_HOME:-/Library/Java/JavaVirtualMachines/jdk-25.jdk/Contents/Home}
rel=$b/horizon/horizon-macos-arm64
mkdir -p "$b/results" "$b/logs" "$b/dl/nightly" "$b/dl/server"
sum() { [ -f "$2" ] && [ "$(shasum -a "$1" "$2" | cut -d' ' -f1)" = "$3" ]; }

# 1. Horizon's Nightly. The tag moves, so later the same build is under nightly-2026-12-28-a397cae.
z=$b/dl/nightly/horizon-macos-arm64.zip
if ! sum 256 "$z" $zip_sha256; then
  for tag in nightly nightly-2026-12-28-a397cae; do
    gh release download $tag -R horizon-rust/horizon -p horizon-macos-arm64.zip -D "$b/dl/nightly" --clobber || continue
    sum 256 "$z" $zip_sha256 && break
  done
  sum 256 "$z" $zip_sha256 || { echo "the Horizon zip is not the pinned one" >&2; exit 1; }
fi
[ -x "$rel/horizon-client" ] || { mkdir "$b/horizon"; unzip -q "$z" -d "$b/horizon"; }

# 2. A copy of Horizon's benchmark tools at the same commit: they write beside themselves, and
#    reference/horizon stays untouched.
if [ ! -f "$b/horizon-src/tools/perf_bench.py" ]; then
  mkdir -p "$b/horizon-src"
  git -C reference/horizon archive $commit tools mods/horizon/src/bench research-lock.json crates/horizon-client/Cargo.toml |
    tar -x -C "$b/horizon-src"
fi

# 3. The player's own client, laid out as the official launcher does (this Mac keeps the jar under a NeoForge name).
v=$b/mc/versions/26.4.1; mkdir -p "$v"
if ! sum 1 "$v/26.4.1.jar" $client_sha1; then
  for j in "$mc"/versions/*/*.jar; do sum 1 "$j" $client_sha1 && { cp "$j" "$v/26.4.1.jar"; break; }; done
  sum 1 "$v/26.4.1.jar" $client_sha1 || { echo "no Minecraft 26.4.1 client jar in $mc" >&2; exit 1; }
fi
cp "$mc/versions/26.4.1/26.4.1.json" "$v/"
ln -sfn "$mc/libraries" "$b/mc/libraries"; ln -sfn "$mc/assets" "$b/mc/assets"

# 4. The server jar, which Horizon's preparer needs: Mojang's public download named in the player's 26.4.1.json
#    (Horizon's PLAY.txt, "To prepare this folder by hand").
s=$b/dl/server/server.jar
sum 1 "$s" $server_sha1 || curl -fsS --max-time 900 -o "$s" "https://piston-data.mojang.com/v1/objects/$server_sha1/server.jar"
sum 1 "$s" $server_sha1 || { echo "the server jar is not the pinned one" >&2; exit 1; }

# 5. Resources (20 s). No sounds: every run is silent.
if [ ! -f "$rel/.local/horizon-client/26.4.1/horizon-prepare.json" ]; then
  t=$(mktemp -d)
  (cd "$rel" && export HORIZON_HOME="$t/h" HORIZON_LAUNCHER_HOME="$t/l" XDG_DATA_HOME="$t/d" XDG_CONFIG_HOME="$t/c" \
     HORIZON_NO_AUDIO=1 HORIZON_LAUNCHER_NO_SELF_UPDATE=1
   ./horizon-prepare --prepare --server-jar "$s" --minecraft-dir "$b/mc") > "$b/logs/prepare.log" 2>&1
  rm -rf "$t"
fi
mkdir -p "$b/horizon-src/.local"
ln -sfn "$rel/.local/minecraft" "$b/horizon-src/.local/minecraft"
ln -sfn "$rel/.local/horizon-client" "$b/horizon-src/.local/horizon-client"

# 6. The micro-benchmark on Horizon's crates. 1.99.0 is the installed toolchain closest to the release's 1.99.1.
(cd bench/rust && export CARGO_TARGET_DIR="$b/rust" && cargo +1.99.0 build --release --locked)
echo "ready"
