#!/usr/bin/env python3
"""Where the time and the memory of a frame go. Builds a copy of the game with clocks in it, under build/bench/frame; the
sources stay as they are and the game never contains any of this.

    python3 bench/frame.py            everything: view distances 12 and 24, three starts each
    python3 bench/frame.py --radii 12 --repeats 1 --short       a quick look
    python3 bench/frame.py --report                             the tables again from the last measurement

Off the screen at 1920x1080, seed 1234, at noon, creative, no mobs, uncapped. A timed start flies: forest
standing still, the same with parts of the picture left out in turn, ocean with parts left out, forest moving. Then one start
per view distance for what is alive in memory, one with nothing drawn, and one under `sample` (build/bench/frame/profile).
"""
import argparse, hashlib, json, os, re, shutil, statistics, struct, subprocess, sys, time
from pathlib import Path

import common as c

OUT = c.OUT / "frame"
LIBS = [x for f in "Metal AppKit QuartzCore Foundation CoreGraphics AudioToolbox Security".split() for x in ("-framework", f)] + ["-lz"]
SCENES = {"forest": ("-1100 120 -560", "-1100 120 -368", 25), "ocean": ("-300 85 -420", "-300 85 -228", 10)}     # perf_bench.py's
PARTS = ["skin, packs", "stream_update", "sky", "bolts, beams", "stream_draws", "cl_ents", "particles", "HUD"]
# the lines of _gfx_frame a clock goes behind, and what lies between it and the one before
STAMPS = [("    ; Target. win.s may", "wait for the GPU"), ("    ; Lay out the dynamic", "target"), ("    ; Begin. The slot", "copy vertices"),
          ("    ; 1. Opaque and", "begin the pass"), ("1:  ; 2. Sky", "opaque"), ("    ; 3. Entities", "sky pass"),
          ("33: ; 5. Translucent", "entities to swirls"), ("5:  ; 6. See-through", "translucent"), ("91: ; 7. The hands", "veil, clouds, rain, names"),
          ("94: ; 9. What of", "hands"), ('    MSG "endEncoding"', "HUD pass"), ('    MSG "commit"', "end, commit")]
WITHOUT = ["nothing", "opaque", "translucent", "sky", "clouds", "entities", "hud", "everything"]


def once(text, old, new, n=1):
    if text.count(old) != n:
        raise SystemExit(f"frame.py: {old!r} is there {text.count(old)} times, not {n}: the source has changed")
    return text.replace(old, new)


def build(src):
    b = OUT / "obj"
    shutil.rmtree(b, ignore_errors=True); b.mkdir(parents=True)
    main = (src / "main.s").read_text()
    for f in "skinui_frame rl_step stream_update sky_frame bolt_frame beam_frame stream_draws cl_ents pw_quads cl_hud gfx_frame".split():
        main, n = re.subn(rf"\bbl _{f}\b", f"bl _fp_{f}", main)
        if not n: raise SystemExit(f"frame.py: main.s does not call _{f}")
    main = once(main, "    ADR x24, flight_ms\n", "    bl _fp_begin\n    ADR x24, flight_ms\n")
    main = once(main, "3:  cbz w23, 8f\n    ucvtf d0, w23\n", "3:  bl _fp_end\n    cbz w23, 8f\n    ucvtf d0, w23\n")
    if "bl Lbegin                       ; or the HUD" not in main:      # flight.patch: without it the HUD of every frame piles up
        main = once(main, "    fmov s0, #1.0\n    fcvt s1, d15\n    bl Lframe\n", "    bl Lbegin\n    fmov s0, #1.0\n    fcvt s1, d15\n    bl Lframe\n")
    gfx = (src / "gfx.s").read_text()
    a = gfx.index("\nFN _gfx_frame\n"); z = gfx.index("\nLframe_skip:\n", a)
    body = gfx[a:z].split("\n")
    for i, (line, _) in enumerate(STAMPS):
        at = [k for k, l in enumerate(body) if l.startswith(line)]
        if len(at) != 1: raise SystemExit(f"frame.py: {line!r} is there {len(at)} times in _gfx_frame")
        body[at[0]] += f"\n    mrs x16, CNTVCT_EL0\n    adrp x17, _fp_t@PAGE\n    str x16, [x17, _fp_t@PAGEOFF+{8 * i}]"
    gfx = gfx[:a] + "\n".join(body) + gfx[z:]
    (b / "main.s").write_text(main); (b / "gfx.s").write_text(gfx)
    mods = re.search(r"^MODS := (.*)", (c.ROOT / "Makefile").read_text().replace("\\\n", " "), re.M)[1].split()
    flags = ["clang", "-arch", "arm64", "-Wa,-defsym,HARNESS=1", "-I", src / "inc", "-I", c.ROOT / "build/gen", "-I", src, "-c"]
    jobs = [[*flags, (b if m in ("main", "gfx") else src) / f"{m}.s", "-o", b / f"{m}.o"] for m in mods]
    jobs += [[*flags, c.BENCH / "frame_probe.s", "-o", b / "fp_s.o"],
             ["clang", "-arch", "arm64", "-O2", "-g0", "-fobjc-arc", "-fno-omit-frame-pointer", "-c", c.BENCH / "frame_probe.m", "-o", b / "fp_m.o"]]
    run = []
    for j in jobs:      # .incbin paths start at the folder above src
        while len([p for p in run if p.poll() is None]) >= 6: time.sleep(0.01)
        run.append(subprocess.Popen(list(map(str, j)), cwd=src.parent))
    if any(p.wait() for p in run): raise SystemExit("frame.py: a module does not assemble")
    subprocess.run(["clang", "-arch", "arm64", "-Wl,-dead_strip", "-Wl,-w", *sorted(map(str, b.glob("*.o"))), "-o", str(OUT / "game"), *LIBS], check=True)
    shutil.rmtree(b)


def play(name, radius, short, always=0, kind="time"):
    """one start of the game -> its output, with the frames under OUT/name. kind: time, memory or profile"""
    d = OUT / name; shutil.rmtree(d, ignore_errors=True); d.mkdir(parents=True)
    k = 0.3 if short else 1
    lines = ["ready", "spawning 0", "fly 1", "time 6000"]
    def at(scene): p, q, pitch = SCENES[scene]; lines.extend([f"tp {p}", f"look 0 {pitch}", "ready", "wait 40"])
    def fly(scene, s, moving=False):
        p, q, pitch = SCENES[scene]; x, y, z = p.split()
        lines.append(f"flight {p} {q if moving else f'{x} {y} {float(z) + 0.001}'} {s * k:g} {pitch}")
    at("forest"); fly("forest", 1.5)                            # 1: what is still loading may finish
    if kind == "memory": fly("forest", 4)
    else:
        fly("forest", 4); fly("forest", 6)                      # 2 still, 3 without its parts in turn
        at("ocean"); fly("ocean", 1.5); fly("ocean", 6)         # 5 without its parts in turn
        at("forest"); fly("forest", 1.5); fly("forest", 6, True)    # 7 moving
    (d / "script.txt").write_text("\n".join(lines) + "\n")
    env = dict(os.environ, MCASM_HOME=str(d / "home"), FP_OUT=str(d), FP_MASKED=str(1 << 3 | 1 << 5), FP_ALWAYS=str(always))
    if kind == "memory": env["FP_TRACK"] = "1"
    cmd = [OUT / "game", "--offscreen", "1920x1080", "--radius", radius, "--seed", 1234, "--creative", "--no-audio",
           "--script", d / "script.txt", "--world", OUT / "world"]
    out = []
    with (d / "err.txt").open("w") as err:
        p = subprocess.Popen(list(map(str, cmd)), stdout=subprocess.PIPE, stderr=err, text=True, env=env, cwd=c.ROOT)
        for line in p.stdout:
            out.append(line)
            if kind == "profile" and line.startswith("probe begin 6"):      # sample needs a second to begin
                subprocess.Popen(["sample", str(p.pid), "6", "1", "-mayDie", "-file", str(d / "sample.txt")], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            if kind == "memory" and line.startswith("probe begin 2"):
                time.sleep(0.3)
                (d / "vmmap.txt").write_text(subprocess.run(["vmmap", "-summary", str(p.pid)], capture_output=True, text=True).stdout)
        code = p.wait()
    (d / "out.txt").write_text("".join(out))
    if code: raise SystemExit(f"the game ended with {code}: {d}/err.txt")
    shutil.rmtree(d / "home", ignore_errors=True)


FRAME = struct.Struct("<2Q8Q13Q3d2i8I")


def read(name, flight):
    raw = (OUT / name / f"flight{flight}.bin").read_bytes()
    rows, ms = [], 1000 / int(re.search(r"probe clock (\d+)", (OUT / name / "out.txt").read_text())[1])
    for t in FRAME.iter_unpack(raw):
        start, end, part, mark = t[0], t[1], t[2:10], t[10:23]
        g = [(b - a) * ms for a, b in zip(mark, mark[1:])]
        r = {"frame": (end - start) * ms, "gpu": t[23], "vertex": t[24], "fragment": t[25], "mask": t[26], "age": t[27], "n": t[28:]}
        r.update({"part " + p: v * ms for p, v in zip(PARTS, part)}); r.update({"gfx " + s[1]: v for s, v in zip(STAMPS, g)})
        r["gfx"] = (end - mark[0]) * ms
        r["work"] = r["frame"] - r["gfx wait for the GPU"]
        r["part rest of Lframe"] = r["frame"] - r["gfx"] - sum(v * ms for v in part)
        rows.append(r)
    return rows[8:-4] or rows


def mid(rows, k): return statistics.median(r[k] for r in rows)
def three(v, f="%.2f"): return f"{f % statistics.median(v)} ({f % min(v)}-{f % max(v)})"


def report(meta):
    R, N = meta["radii"], meta["repeats"]
    names = lambda r: [f"r{r}_{i}" for i in range(N)]
    print(f"\nmedian of {N} starts (lowest-highest), each start the median of its frames, ms\n")
    keys = ["frame", "work"] + ["part " + p for p in PARTS + ["rest of Lframe"]] + ["gfx " + s[1] for s in STAMPS]
    cols = [(r, f) for r in R for f in (2, 7)]
    data = {(r, f): [read(n, f) for n in names(r)] for r, f in cols}
    print("| forest | " + " | ".join(f"{r}, {'still' if f == 2 else 'moving'}" for r, f in cols) + " |\n|---|" + "---|" * len(cols))
    for k in keys: print(f"| {k} | " + " | ".join(three([mid(x, k) for x in data[c_]], "%.3f") for c_ in cols) + " |")
    print("| 99th percentile of frame | " + " | ".join(three([sorted(r["frame"] for r in x)[int(len(x) * .99)] for x in data[c_]]) for c_ in cols) + " |")
    print("| frames | " + " | ".join(str(sum(map(len, data[c_]))) for c_ in cols) + " |")
    what = ["opaque draws", "opaque quads", "translucent draws", "translucent quads", "entity quads", "HUD quads", "cloud quads", "particle quads"]
    for i, w in enumerate(what): print(f"| {w} | " + " | ".join(str(int(statistics.median(r["n"][i] for x in data[c_] for r in x))) for c_ in cols) + " |")
    print("\nThe GPU's ms for one frame with nothing left out, each frame alone on it\n")
    for r in R:
        for f in (3, 5):
            x = [[y for y in read(n, f) if y["age"] >= 6 and not y["mask"]] for n in names(r)]
            print(f"{r}, {'forest' if f == 3 else 'ocean'}: " + ", ".join(f"{k} {three([mid(y, k) for y in x])}" for k in ("gpu", "vertex", "fragment")))
    print("\nGPU ms that go away without a part (its frames against those with everything, in turns of 24 within one start)\n")
    cols = [(r, f) for r in R for f in (3, 5)]
    print("| without | " + " | ".join(f"{r}, {'forest' if f == 3 else 'ocean'}" for r, f in cols) + " |\n|---|" + "---|" * len(cols))
    table = {}
    for r, f in cols:
        for n in names(r):
            rows = [x for x in read(n, f) if x["age"] >= 6]
            for m in range(8): table.setdefault((r, f, m), []).append(statistics.median(x["gpu"] for x in rows if x["mask"] == m))
    for m, w in enumerate(WITHOUT):
        print(f"| {w} | " + " | ".join(three(table[r, f, 0]) if not m else three([a - b for a, b in zip(table[r, f, 0], table[r, f, m])]) for r, f in cols) + " |")
    print("\nmemory of the timed starts, MB\n")
    for r in R:
        for n in names(r):
            t = (OUT / n / "out.txt").read_text()
            print(n, "; ".join(" ".join(l.split()[2:]) for l in t.split("\n") if l.startswith("probe memory") and re.search(r" (start|before_library|after_library|frame_\d+|flight_\d) ", l)))
    for n in [f"memory_{r}" for r in R] + ["bare"]:
        if not (OUT / n / "vmmap.txt").exists(): continue
        t = (OUT / n / "out.txt").read_text(); last = re.findall(r"probe memory flight_2 .*", t)[0]
        got = re.findall(r"probe alive (\S+) (.*) count (\d+) asked (\d+) held (\d+)", t.split(last)[1])
        print(f"\n{n}, forest, still: {last[13:]}")
        for w, who, k, a, h in sorted(got, key=lambda x: -int(x[4]))[:14]: print(f"  {int(h) / 1048576:8.2f} MB held {int(a) / 1048576:8.2f} asked {k:>6} x {w} {who}")
        print(f"  {sum(int(x[4]) for x in got) / 1048576:8.2f} MB in all, {sum(int(x[2]) for x in got)} pieces")
        for l in (OUT / n / "vmmap.txt").read_text().split("\n"):
            m = re.match(r"(Physical footprint.*|IOAccel.*|Malloc .*|owned.*|Untagged .*|__DATA .*|TOTAL.*)$", l, re.I)
            if m: print("  " + re.sub(r" {3,}", "  ", l)[:110])


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--radii", default="12,24"); p.add_argument("--repeats", type=int, default=3); p.add_argument("--short", action="store_true")
    p.add_argument("--report", action="store_true"); p.add_argument("--src", type=Path, default=c.ROOT / "src")
    a = p.parse_args()
    if not a.report:
        OUT.mkdir(parents=True, exist_ok=True)
        t = time.time(); build(a.src.resolve()); print(f"built in {time.time() - t:.0f} s", flush=True)
        radii = [int(x) for x in a.radii.split(",")]
        shutil.rmtree(OUT / "world", ignore_errors=True)
        play("first", max(radii), True)     # makes the world, so that every measured start finds the same one
        for i in range(a.repeats):
            for r in radii:
                if shutil.disk_usage(OUT).free < 1.5e9: raise SystemExit("frame.py: less than 1.5 GB free on the disk")
                t = time.time(); play(f"r{r}_{i}", r, a.short); print(f"r{r}_{i} {time.time() - t:.0f} s", flush=True)
        play("profile", max(radii), a.short, kind="profile")    # where _stream_update spends its time
        for r in radii: play(f"memory_{r}", r, a.short, kind="memory")
        play("bare", max(radii), a.short, always=7, kind="memory")      # never draws anything: what of the graphics memory is the drawing's
        shutil.rmtree(OUT / "world")
        (OUT / "meta.json").write_text(json.dumps({"radii": radii, "repeats": a.repeats, "machine": c.machine(), "load": c.load(), "date": c.now(),
                                                   "game": hashlib.sha256((OUT / "game").read_bytes()).hexdigest()}))
    report(json.loads((OUT / "meta.json").read_text()))


if __name__ == "__main__":
    main()
