#!/usr/bin/env python3
"""Part 2: the whole games. Horizon and vanilla through Horizon's own tools/perf_bench.py (a copy at the
release's commit), ours through its script command `flight` with the same paths, times and memory sampler.

    whole.py asm
    whole.py horizon             offscreen, to set beside ours
    whole.py horizon --windowed  opens a window, to set beside vanilla
    whole.py vanilla             opens a window
    whole.py vanilla --check     builds the driver mod and prints the command, starts no game
"""
import argparse
import json
import os
import shutil
import statistics
import subprocess
import sys
import tempfile
import time

import common as c

SRC = c.OUT / "horizon-src"
RELEASE = c.OUT / "horizon/horizon-macos-arm64"
HARNESS = c.ROOT / "build/minecraft-asm-harness"
SNAPSHOT = c.ROOT / "build/snapshots/harness-slice1"    # frozen build for dry runs while the sources change
RELEASE_NAME = "Horizon Nightly 2026-12-28 (a397cae)"
PIXELS = (1920, 1080)


def perf_bench():
    """Horizon's driver as a module. Its folder is one of build/bench/horizon-src, never reference/horizon."""
    if not (SRC / "tools/perf_bench.py").exists():
        raise SystemExit("run bench/setup.sh first")
    os.environ["JAVA_HOME"] = str(c.JAVA_HOME)
    sys.path.insert(0, str(SRC / "tools"))
    import perf_bench as pb
    return pb


def window_points():
    """The window size to ask for so that a window has 1920x1080 pixels: half of it on a Retina display, since both
    games take --width in points and draw every pixel."""
    out = subprocess.run(["osascript", "-l", "JavaScript", "-e",
                          "ObjC.import('AppKit'); $.NSScreen.screens.objectAtIndex(0).backingScaleFactor"],
                         capture_output=True, text=True)
    scale = round(float(out.stdout.strip() or 1))
    return PIXELS[0] // scale, PIXELS[1] // scale


def horizon_driver(a, game, offscreen):
    """Runs perf_bench.py and saves its reports, one per render distance."""
    size = window_points()     # offscreen too: Horizon scales its hidden window the same way
    name = f"{game}-{'offscreen' if offscreen else 'windowed'}"
    command = [sys.executable, SRC / "tools/perf_bench.py", "--game", game, "--label", name, "--sizes", "%dx%d" % size,
               "--distances", a.distances, "--repeats", a.repeats, "--seconds", a.seconds]
    if a.scenes:
        command += ["--scenes", a.scenes]
    if game == "horizon":
        command += ["--build", RELEASE, "--resources", RELEASE / ".local/horizon-client/26.4.1"]
        if offscreen:
            command.append("--offscreen")
    env = dict(os.environ, JAVA_HOME=str(c.JAVA_HOME), PYTHONDONTWRITEBYTECODE="1")
    env.pop("HORIZON_HOME", None)   # perf_bench makes fresh folders for every run
    started = time.time()
    subprocess.run(list(map(str, command)), cwd=SRC, env=env, check=True)
    for d in a.distances.split(","):
        found = [p for p in (SRC / "benchmarks/perf").glob(f"{name}*-rd{d}.json") if p.stat().st_mtime >= started]
        if len(found) != 1:
            raise SystemExit(f"no single report for {name} at render distance {d}: {found}")
        report = json.loads(found[0].read_text())
        window = report["conditions"].get("window")
        if window != list(PIXELS):
            print(f"WARNING: {name} rd {d} drew at {window}, not {PIXELS}: not comparable", file=sys.stderr)
        app = RELEASE_NAME if game == "horizon" else "Minecraft: Java Edition 26.4.1 (Fabric Loader and the driver mod)"
        c.save(f"{name}-rd{d}", {"part": "whole", "game": game, "app": app, "mode": "offscreen" if offscreen else "windowed",
                                 "preliminary": a.preliminary, "radius": int(d), "pixels": window, "report": report,
                                 "binary_sha256": c.digest(RELEASE / "horizon-client") if game == "horizon" else None})


def asm(a):
    pb = perf_bench()
    harness = HARNESS
    if os.environ.get("BENCH_HARNESS"):
        harness = c.ROOT / os.environ["BENCH_HARNESS"]
    elif a.preliminary and SNAPSHOT.exists():
        harness = SNAPSHOT
    if not harness.exists():
        raise SystemExit("run `make build/minecraft-asm-harness` first")
    digest = c.digest(harness)
    print(f"  asm uses {harness.relative_to(c.ROOT)}", flush=True)
    scenes = [s for s in pb.SCENES if not a.scenes or s[0] in a.scenes.split(",")]
    for d in map(int, a.distances.split(",")):
        runs, load = [], c.load()
        for repeat in range(int(a.repeats)):
            work = c.OUT / "asm-run"
            shutil.rmtree(work, ignore_errors=True)     # a fresh world every time
            work.mkdir(parents=True)
            lines = ["ready", "fly 1", "time 6000"]
            for name, p, q, pitch in scenes:
                at, to = "%g %g %g" % p, "%g %g %g" % q
                lines += [f"tp {at}", f"look {pb.yaw(p, q):g} {pitch:g}", "ready", "wait 40",
                          f"flight {at} {to} {float(a.seconds):g} {pitch:g}"]
            (work / "script.txt").write_text("\n".join(lines) + "\n")
            command = [harness, "--offscreen", "%dx%d" % PIXELS, "--radius", d, "--seed", pb.SEED, "--creative", "--no-audio",
                       "--script", work / "script.txt", "--world", work / "world"]
            started = time.time()
            with (c.LOGS / f"asm-rd{d}.log").open("w") as log:
                proc = subprocess.Popen(list(map(str, command)), stdout=subprocess.PIPE, stderr=log, text=True,
                                        env=dict(os.environ, MCASM_HOME=str(work / "home")))
                sampler = pb.Sampler(proc.pid)
                sampler.start()
                ready, flights, windows = [], [], []
                for line in proc.stdout:
                    at, word = time.time(), line.split()
                    if word[0] == "ready":
                        ready.append((at, float(word[1])))
                    elif word[0] == "flight":
                        flights.append({k: float(v) for k, v in zip(word[1::2], word[2::2])})
                        windows.append((at - float(a.seconds), at))
                code = proc.wait()
                sampler.stop.set()
            if code or len(ready) != len(scenes) + 1 or len(flights) != len(scenes):
                raise SystemExit(f"our game failed ({code}); see {c.LOGS}/asm-rd{d}.log")
            run = {"world_s": round(ready[0][0] - started, 3), "memory": sampler.summary(windows), "scenes": {}}
            for (name, *_), (_, ms), f in zip(scenes, ready[1:], flights):
                run["scenes"][name] = {"load_ms": ms, **f}
                print(f"  asm rd {d:>2} {name:<9} load {ms / 1000:5.2f} s {f['avg_fps']:8.1f} fps  1% {f['low1_fps']:7.1f}"
                      f"  p50 {f['p50_ms']:6.3f}  p99 {f['p99_ms']:6.3f} ms", flush=True)
            runs.append(run)
        shutil.rmtree(c.OUT / "asm-run", ignore_errors=True)
        if c.digest(harness) != digest:
            raise SystemExit(f"{harness} was rebuilt during the run: run it again")
        c.save(f"asm-offscreen-rd{d}", {"part": "whole", "game": "asm", "app": "minecraft-assembly (test build)", "mode": "offscreen",
                                        "preliminary": a.preliminary, "radius": d, "pixels": list(PIXELS), "created": c.now(),
                                        "machine": c.machine(), "load_before": load, "load_after": c.load(),
                                        "seconds": float(a.seconds), "binary": str(harness.relative_to(c.ROOT)), "binary_sha256": digest, "runs": runs})


class Stop(Exception):
    pass


def vanilla_check():
    """Everything of a vanilla run except starting it."""
    pb = perf_bench()
    found = {}

    def driven(args, distance, command, *rest):
        found["command"] = command
        raise Stop

    pb.driven = driven
    args = argparse.Namespace(game="vanilla", heap="2G", settle=2.0, seconds=12.0, timeout=300.0, scenes=None, server=None,
                              width=window_points()[0], height=window_points()[1])
    pb.WORK.mkdir(parents=True, exist_ok=True)
    try:
        pb.run_vanilla(args, 8)
    except Stop:
        pass
    command = found["command"]
    jars = command[command.index("-cp") + 1].split(":")
    missing = [j for j in jars if not os.path.exists(j)]
    if missing:
        raise SystemExit(f"missing from the class path: {missing}")
    flags = [x for x in command[1:command.index("-cp")]]
    subprocess.run([command[0], *flags, "-version"], check=True)      # the JVM takes every flag
    with tempfile.TemporaryDirectory(dir=c.OUT) as t:                 # the hooks the mod needs are in this jar
        out = subprocess.run([str(c.JAVA_HOME / "bin/javap"), "-p", "-cp", jars[0], "net.minecraft.client.Minecraft"],
                             capture_output=True, text=True, cwd=t).stdout
    for hook in ("void runTick(boolean)", "void tick()"):
        if hook not in out:
            raise SystemExit(f"Minecraft has no {hook}")
    print(f"driver mod built, {len(jars)} jars present, JVM flags accepted, window {args.width}x{args.height} points")
    print("not started. The game would run as:\n  " + " ".join("..." if ":" in x and len(x) > 500 else x for x in command))


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("game", choices=["asm", "horizon", "vanilla"])
    p.add_argument("--windowed", action="store_true")
    p.add_argument("--check", action="store_true")
    p.add_argument("--distances", default="8,16")
    p.add_argument("--repeats", default="3")
    p.add_argument("--seconds", default="12")
    p.add_argument("--scenes")
    p.add_argument("--preliminary", action="store_true")
    a = p.parse_args()
    c.LOGS.mkdir(parents=True, exist_ok=True)
    if a.game == "asm":
        asm(a)
    elif a.game == "vanilla" and a.check:
        vanilla_check()
    else:
        horizon_driver(a, a.game, offscreen=a.game == "horizon" and not a.windowed)


if __name__ == "__main__":
    main()
