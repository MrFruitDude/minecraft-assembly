#!/usr/bin/env python3
"""What of the opaque terrain could be left out of a frame: quads turned away from the camera, sections hidden behind others.
Builds the game with bench/terrain_probe.m in it, under build/terrain. The game itself contains none of it.

    python3 -B bench/terrain.py --base ../base            counts, for base and for this tree
    ... --base ../base --pairs 5                                                    and the GPU's time in five pairs
    ... --base ../base --variants                                                   builds the games of test/e2e_facelists.py, runs nothing
"""
import argparse, os, re, shutil, statistics, subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "build/terrain"
LIBS = [x for f in "Metal AppKit QuartzCore Foundation CoreGraphics AudioToolbox Security".split() for x in ("-framework", f)] + ["-lz"]
# from, looking along, pitch: high over a forest straight and across, flat over it, and an ocean
VIEWS = [("-1100 120 -560", (0, 1), 25), ("-1100 120 -560", (-1, 1), 25), ("-1100 90 -560", (1, 1), 0), ("-300 85 -420", (0, 1), 10)]


def free():
    if shutil.disk_usage(ROOT).free < 1 << 30: raise SystemExit("terrain.py: less than 1 GB free on the disk")


def run(jobs):
    run = []
    for cwd, j in jobs:
        while len([p for p in run if p.poll() is None]) >= 6: [p for p in run if p.poll() is None][0].wait()
        run.append(subprocess.Popen(list(map(str, j)), cwd=cwd))
    if any([p.wait() for p in run]): raise SystemExit("terrain.py: a module does not assemble")


def once(text, old, new):
    if text.count(old) != 1: raise SystemExit(f"terrain.py: {old!r} is there {text.count(old)} times, not once: the source has changed")
    return text.replace(old, new)


def build(base, variants):
    """All modules once; of the other games only what differs"""
    inc = (ROOT / "src/inc/contract.inc").read_text()
    for name, value in dict(FP_CAMX=192, FP_DRAWS=224, FP_NDRAWS=232, DR_QUADS=12, DR_BUF=16, DR_SIZE=32, MV_SIZE=16, MV_FLAGS=15).items():
        if not re.search(rf"^\.set {name}, {value}\b", inc, re.M): raise SystemExit(f"terrain.py: {name} is not {value} any more, terrain_probe.m relies on it")
    b = OUT / "obj"; shutil.rmtree(b, ignore_errors=True); b.mkdir(parents=True)
    flags = lambda src: ["clang", "-arch", "arm64", "-Wa,-defsym,HARNESS=1", "-I", src / "inc", "-I", ROOT / "build/gen", "-I", src, "-c"]
    mods = re.search(r"^MODS := (.*)", (ROOT / "Makefile").read_text().replace("\\\n", " "), re.M)[1].split()
    differ = [m for m in mods if (ROOT / f"src/{m}.s").read_bytes() != (base / f"src/{m}.s").read_bytes()]
    print("modules that differ from base:", *differ, flush=True)
    (b / "main_probe.s").write_text(once((ROOT / "src/main.s").read_text(), "    bl _gfx_frame\n", "    bl _tp_gfx_frame\n"))
    # A fault for the pictures to find: east and west exchanged where a section is asked what can be seen of it
    fault = once((ROOT / "src/stream.s").read_text(), "    ldp q6, q7, [x9]                ; and dir_neg", "    ldp q7, q6, [x9]")
    (b / "stream_fault.s").write_text(fault)
    jobs = [(ROOT, [*flags(ROOT / "src"), ROOT / f"src/{m}.s", "-o", b / f"{m}.o"]) for m in mods]
    jobs += [(base, [*flags(base / "src"), base / f"src/{m}.s", "-o", b / f"{m}.base"]) for m in differ]
    jobs += [(ROOT, [*flags(ROOT / "src"), b / f"{m}.s", "-o", b / f"{m}.extra"]) for m in ("main_probe", "stream_fault")]
    objc = ["clang", "-arch", "arm64", "-O2", "-fobjc-arc", "-c", ROOT / "bench/terrain_probe.m", "-o"]
    jobs += [(ROOT, [*objc, b / "probe_base.extra"]), (ROOT, [*objc, b / "probe_new.extra", "-DLISTS=1"])]
    run(jobs)
    def link(name, swap, more=()):
        objs = [b / swap.get(m, f"{m}.o") for m in mods] + [b / m for m in more]
        (b / "list").write_text("\n".join(map(str, objs)) + "\n")
        subprocess.run(["clang", "-arch", "arm64", "-Wl,-dead_strip", "-Wl,-filelist," + str(b / "list"), "-o", str(OUT / name), *LIBS], check=True)
    old = {m: f"{m}.base" for m in differ}
    if variants:
        link("game_base", old); link("game_new", {}); link("game_fault", {"stream": "stream_fault.extra"})
    else:
        link("probe_base", old | {"main": "main_probe.extra"}, ["probe_base.extra"])
        link("probe_new", {"main": "main_probe.extra"}, ["probe_new.extra"])
    shutil.rmtree(b)


def play(game, radius, seconds):
    free()
    home = OUT / "home"; shutil.rmtree(home, ignore_errors=True)
    lines = ["ready", "spawning 0", "fly 1", "time 6000"]
    for at, (dx, dz), pitch in VIEWS:
        x, y, z = map(float, at.split())
        lines += [f"tp {at}", f"look 0 {pitch}", "ready", "wait 40", "ready", f"flight {at} {x + dx * .001:.4f} {y} {z + dz * .001:.4f} {seconds} {pitch}"]
    (OUT / "script.txt").write_text("\n".join(lines) + "\n")
    p = subprocess.run([str(OUT / game), "--offscreen", "1920x1080", "--radius", str(radius), "--seed", "1234", "--creative", "--no-audio",
                        "--script", str(OUT / "script.txt"), "--world", str(OUT / "world")],
                       stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, cwd=ROOT, env=dict(os.environ, MCASM_HOME=str(home)), timeout=300)
    shutil.rmtree(home, ignore_errors=True)
    if p.returncode: raise SystemExit(f"{game} ended with {p.returncode}\n{p.stdout[-3000:]}")
    ms = [float(x) for x in re.findall(r"alone on it, ms: median ([\d.]+)", p.stdout)]
    if len(ms) != len(VIEWS): raise SystemExit(f"{game}: {len(ms)} of {len(VIEWS)} views were counted, give more --seconds; or the lists never settle because the ring is too small\n{p.stdout[-3000:]}")
    return p.stdout, ms


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--base", type=Path, required=True, help="the folder with the src to compare with")
    p.add_argument("--radius", type=int, default=24); p.add_argument("--pairs", type=int, default=1)
    p.add_argument("--seconds", type=float, default=6); p.add_argument("--variants", action="store_true")
    a = p.parse_args()
    OUT.mkdir(parents=True, exist_ok=True); free()
    build(a.base.resolve(), a.variants)
    if a.variants: return
    shutil.rmtree(OUT / "world", ignore_errors=True)
    try:
        got = {"probe_base": [], "probe_new": []}
        for i in range(a.pairs):
            for game in list(got)[::1 if i % 2 == 0 else -1]:
                out, ms = play(game, a.radius, a.seconds); got[game].append(ms)
                if not i: print(f"\n== {game}\n" + "\n".join(l for l in out.split("\n") if l.startswith(("terrain at", "  "))), flush=True)
                if game == "probe_new" and (wrong := [x for x in re.findall(r"quads wrong (\d+)", out) if x != "0"]):
                    raise SystemExit(f"FAIL: the lists of patch 01 are wrong: {wrong}")
        print(f"\nGPU ms, {a.pairs} pair(s), radius {a.radius}: median (lowest to highest)")
        for v, (at, way, pitch) in enumerate(VIEWS):
            print(f"  {at} along {way} pitch {pitch}: " + ", ".join(
                f"{g[6:]} {statistics.median(m[v] for m in r):.3f} ({min(m[v] for m in r):.3f} to {max(m[v] for m in r):.3f})" for g, r in got.items()))
    finally:
        shutil.rmtree(OUT / "world", ignore_errors=True)


if __name__ == "__main__":
    main()
