# Benchmark: Minecraft, Horizon and our game

Three programs on one Mac: Minecraft: Java Edition 26.4.1, Horizon (its Rust rewrite, Nightly 2026-12-28, commit a397cae) and our partial rewrite in ARM64 assembly.

There are two parts. **Only the first one gives all three programs the same input and gets the same result.** The second compares games that do very different amounts of work.

## Part 1: the same functions (`micro`)

Seven functions that return the same bits in all three programs: Xoroshiro `next_long` and `next_gaussian`, Perlin noise at a 3D point, normal noise with 18 layers, a ray against a box, block traversal along a ray, and collision of a moving box against about 21 block boxes. Inputs are the files in `test/fixtures`.

- Ours: `micro.s`, linked with `src/*.s`. Horizon: `rust/`, on the `horizon-core` crate in `reference/horizon` (commit 20fba7c) with the settings of its shipping build. That checkout is newer than the Nightly in part 2, but the crate differs only in `lib.rs`, `nbt.rs` and `prepared_files.rs`, which are not measured. Minecraft: `java/Micro.java`, which calls the game's own classes in the player's jar.
- Every program first checks its results against the fixtures. Then all must print the same sum of result bits. The run stops if one differs.
- Each measurement is a new process. The order of the three rotates. Java warms up for 5 seconds, with the JVM options the launcher uses. The table shows the median of 25 rounds with the fastest and slowest.

Read these numbers with care:

- Our functions are always called. The Rust and Java compilers copy small ones into the loop, so `next_long` measures mostly the call in our case. In the game we pay for that call too.
- **The collision row is not equal work.** Ours walks a plain list of boxes. Minecraft and Horizon handle shapes of any form, which costs more. Do not quote it as a speed-up.
- The same inputs repeat, so the processor learns to predict them. Real play is less regular.
- Minecraft's ray and traversal functions create objects, as they do in the game.
- Our traversal calls the visitor through a pointer. Rust and Java can merge it into the loop.
- Horizon and Minecraft fill whole blocks of noise at once when they generate terrain. Speed at single points does not tell how fast they generate worlds.
- Horizon's function code is built with Rust 1.99.0. Its release uses 1.99.1.

Lighting, meshing and world generation are not here. Our versions take different input or do a simpler job, so there is no equal work to time.

## Part 2: the whole games (`asm`, `horizon`, `horizon-windowed`, `vanilla`)

Every game creates a new world with seed 1234 and flies the same four straight paths: 192 blocks in 12 seconds, at the same height and angle, with view distance 8 and then 16, drawing 1920x1080 pixels. Horizon and Minecraft are driven by Horizon's own `tools/perf_bench.py`. Three runs each.

**These numbers favour our game, and they do not show that assembly is faster.** Our game does far less:

- 50 blocks instead of over 1,000, few mobs, no redstone, no biome colours blending, simpler light and models.
- A different, much simpler world generator. The same coordinates show other scenery, with less in it.
- No server inside. Minecraft and Horizon run a full world simulation next to the picture.
- During a flight our game only streams and draws. It does not run its 20 ticks per second.
- Our test build skips the sign-in screen and starts straight into the world. The others start to a title screen first, then create the world.
- "Loaded" is decided by each game's own signals. Ours is the time its script command `ready` takes.

This list describes our game on 28 December 2026. Check it again before publishing the final numbers.

More limits:

- **Never compare an offscreen row with a windowed row.** Minecraft can only draw to a window. Our test build can only draw offscreen. Horizon runs both ways: offscreen next to ours, windowed next to Minecraft. A window also has to go through macOS, which can hold frames back.
- Minecraft is loaded through Fabric Loader with Horizon's small driver mod. That adds some start time.
- Minecraft's Java code is still being compiled during the first flight. That is how players get it too, but it lowers its first scene.
- Horizon's script waits 2 seconds after loading before each flight. Ours waits almost not at all, which is a small disadvantage for us.
- Every run is silent. No game plays sounds.

Memory is what `ps` reports for the process, read 4 times a second. On Apple chips it includes some graphics memory. For Minecraft it includes the whole Java machine, which may use up to 2 GB for objects.

Our percentiles pick the frame one place higher than Horizon's script does. With thousands of frames that makes no visible difference.

## Run it

Once, about 1.4 GB in `build/bench`:

```sh
bench/setup.sh
```

The final run, on an idle Mac, plugged in, after `make build/minecraft-asm-harness`:

```sh
# 1. Short test. The windowed runs have never been started, so do this first.
bench/run.sh horizon-windowed vanilla --windows --dry
# 2. Everything at once. Close other programs and do not touch the Mac.
bench/run.sh all --windows
```

Step 2 takes roughly 40 minutes, with game windows open for about half of it. The windowed part of that is an estimate.

Or in parts: `bench/run.sh micro asm horizon` opens nothing. `bench/run.sh vanilla horizon-windowed --windows` does the rest. `bench/run.sh check` tests the Minecraft setup without starting it. `--dry` makes a short run that is marked as preliminary. For our game it uses the frozen build `build/snapshots/harness-slice1` while that exists. `BENCH_HARNESS=path` picks another build. The results name the build and its SHA-256.

Results are JSON files in `build/bench/results`. `python3 bench/table.py` prints them as one table (Python 3.11 or newer).

On a Retina display the scripts ask for a window of 960x540 points, which is 1920x1080 pixels. Horizon scales its offscreen picture the same way. The table names every run that drew at another size.

## What it uses

Nothing from Mojang is in this folder. `setup.sh` reads the player's own Minecraft install and copies what it needs to `build/bench`, which git ignores. Horizon also needs Mojang's server jar to prepare its resources. The official launcher does not install that file, so `setup.sh` downloads it from the address in the player's own `26.4.1.json` and checks its SHA-1. Horizon's release describes this step for people who prepare it by hand. No script reads an account file or signs in. Horizon's `perf_bench.py` starts Minecraft without an account, with a made-up player name and the game's `--offlineDeveloperMode` option, in a new empty folder.

Horizon's last numbered release (v0.2.97, October 2026) is for Minecraft 26.3, so the benchmark uses the signed Nightly for 26.4.1.
