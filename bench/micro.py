#!/usr/bin/env python3
"""Part 1: the same functions on the same inputs in assembly, Horizon's Rust and the game's own Java.

Every fork is a fresh process that runs one benchmark. The order of the three rotates from fork to fork, so
heat and background work spread evenly. Fails when a sum differs or a result does not match the fixtures."""
import argparse
import os
import statistics
import subprocess
from pathlib import Path

import common as c

NAMES = {
    "xoro_long": "Xoroshiro next_long", "xoro_gauss": "Xoroshiro next_gaussian",
    "perlin_get3": "Perlin noise, 3D point", "normal_get3": "Normal noise, 18 layers, 3D point",
    "aabb_clip": "Ray against a box", "traverse": "Block traversal, one ray",
    "collide": "Collision of a moving box",
}
# The launcher's default JVM arguments and the version manifest's own -XX flag: how players run the game.
JVM = ["-Xmx2G", "-XX:+UnlockExperimentalVMOptions", "-XX:+UseG1GC", "-XX:G1NewSizePercent=20",
       "-XX:G1ReservePercent=20", "-XX:MaxGCPauseMillis=50", "-XX:G1HeapRegionSize=32M", "-XX:StackShadowPages=32",
       "--enable-native-access=ALL-UNNAMED", "--add-exports", "java.base/jdk.internal.misc=ALL-UNNAMED"]
CLASSES = c.OUT / "java/classes"
JAVA_RUN = c.OUT / "java/run"


def classpath():
    jars = [c.client_jar()]
    for library in c.manifest()["libraries"]:
        artifact = library.get("downloads", {}).get("artifact")
        if artifact and (path := c.MINECRAFT / "libraries" / artifact["path"]).exists():
            jars.append(path)
    return ":".join(map(str, jars))


def build():
    subprocess.run([c.BENCH / "build_micro.sh"], check=True)
    CLASSES.mkdir(parents=True, exist_ok=True)
    JAVA_RUN.mkdir(parents=True, exist_ok=True)
    subprocess.run([c.JAVA_HOME / "bin/javac", "-proc:none", "-d", CLASSES, "-cp", classpath(),
                    c.BENCH / "java/Micro.java"], check=True)
    if not (c.OUT / "rust/release/micro").exists():
        raise SystemExit("build the Rust side first: bench/run.sh build")


def fork(command, cwd):
    out = subprocess.run(list(map(str, command)), cwd=cwd, capture_output=True, text=True, timeout=600)
    lines = [l.split() for l in out.stdout.splitlines() if l.startswith(("check ", "round "))]
    if out.returncode or len(lines) < 2:
        raise SystemExit(f"{command[0]} failed ({out.returncode}):\n{out.stdout[-1500:]}\n{out.stderr[-1500:]}")
    if lines[0][2] != "0":
        raise SystemExit(f"{command}: {lines[0][2]} results differ from the fixtures")
    return [(int(l[2]) / int(l[3]), l[4]) for l in lines[1:]]


def provenance():
    """What was measured: the source trees change between runs."""
    commit = subprocess.run(["git", "-C", c.ROOT / "reference/horizon", "rev-parse", "HEAD"], capture_output=True, text=True)
    return {"asm_sha256": c.digest(c.OUT / "asm/micro"), "horizon_sha256": c.digest(c.OUT / "rust/release/micro"),
            "horizon_core_commit": commit.stdout.strip(), "client_jar_sha1": c.CLIENT_SHA1}


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--only", help="comma-separated benchmarks: " + ",".join(NAMES))
    p.add_argument("--forks", type=int, default=5)
    p.add_argument("--rounds", type=int, default=5, help="measured rounds per fork")
    p.add_argument("--warm", type=int, default=5000, help="Java warm-up per fork in ms (assembly and Rust: 500)")
    p.add_argument("--preliminary", action="store_true", help="mark the result as a dry run")
    a = p.parse_args()
    build()
    java = [c.JAVA_HOME / "bin/java", *JVM, f"-Dfixtures={c.ROOT / 'test/fixtures'}", "-cp", f"{CLASSES}:{classpath()}", "Micro"]
    sides = [("asm", [c.OUT / "asm/micro"], c.ROOT, 500), ("horizon", [c.OUT / "rust/release/micro"], c.ROOT, 500),
             ("vanilla", java, JAVA_RUN, a.warm)]
    result = {"part": "micro", "created": c.now(), "preliminary": a.preliminary, "machine": c.machine(),
              "binaries": provenance(), "load_before": c.load(), "forks": a.forks, "rounds": a.rounds, "benchmarks": {}}
    for name in a.only.split(",") if a.only else NAMES:
        times, sums = {s[0]: [] for s in sides}, set()
        for f in range(a.forks):
            for side, command, cwd, warm in sides[f % 3:] + sides[:f % 3]:
                rounds = fork([*command, name, a.rounds, warm], cwd)
                times[side] += [t for t, _ in rounds]
                sums |= {s for _, s in rounds}
        if len(sums) != 1:
            raise SystemExit(f"{name}: the sums differ: {sums}")
        entry = {"title": NAMES[name], "sum": sums.pop()}
        for side, t in times.items():
            t.sort()
            q = statistics.quantiles(t, n=4) if len(t) > 1 else [t[0]] * 3
            entry[side] = {"median_ns": round(statistics.median(t), 4), "min_ns": round(t[0], 4), "max_ns": round(t[-1], 4),
                           "iqr_ns": round(q[2] - q[0], 4), "rounds": len(t)}
        result["benchmarks"][name] = entry
        print(f"{name:12} sum {entry['sum']} " + "  ".join(
            f"{s} {entry[s]['median_ns']:.2f} ns ({entry[s]['min_ns']:.2f}-{entry[s]['max_ns']:.2f})" for s in times), flush=True)
    result["load_after"] = c.load()
    c.save("micro", result)


if __name__ == "__main__":
    main()
