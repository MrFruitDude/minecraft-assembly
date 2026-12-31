#!/usr/bin/env python3
"""Prints build/bench/results/*.json as one Markdown table. Windowed and offscreen runs stay in separate rows."""
import json
import statistics

import common as c

SIDES = ("vanilla", "horizon", "asm")


def read(name):
    path = c.RESULTS / f"{name}.json"
    return json.loads(path.read_text()) if path.exists() else None


def figures(r):
    """The same figures for all three games: means over every flight (4 scenes x repeats)."""
    if not r:
        return {}
    mean = lambda v: statistics.mean(v) if v else None
    if r["game"] == "asm":
        flights = [f for run in r["runs"] for f in run["scenes"].values()]
        memory = lambda k: mean([run["memory"][k] for run in r["runs"] if run["memory"].get(k)])
        return {"fps": mean([f["avg_fps"] for f in flights]), "low": mean([f["low1_fps"] for f in flights]),
                "p50": mean([f["p50_ms"] for f in flights]), "p99": mean([f["p99_ms"] for f in flights]),
                "load": mean([f["load_ms"] for f in flights]) / 1000, "world": mean([run["world_s"] for run in r["runs"]]),
                "steady": memory("rss_steady_mb"), "peak": memory("rss_peak_mb")}
    m, flights = r["report"]["metrics"], r["report"]["frames"]
    metric = lambda k: m[k]["mean"] if k in m else None
    return {"fps": mean([f["avg_fps"] for f in flights]), "low": mean([f["low_1pct_fps"] for f in flights]),
            "p50": mean([f["p50_ms"] for f in flights]), "p99": mean([f["p99_ms"] for f in flights]),
            "load": mean([v["mean"] for k, v in m.items() if k.startswith("chunks.") and k.endswith(".load_ms")]) / 1000,
            "world": metric("startup.world_ms") / 1000, "steady": metric("memory.rss_steady_mb"),
            "peak": metric("memory.rss_peak_mb")}


def main():
    notes, rows = [], []
    micro = read("micro")
    if micro:
        for b in micro["benchmarks"].values():
            star = " *" if b is micro["benchmarks"].get("collide") else ""
            rows.append([f"{b['title']} (ns per call){star}"] + [
                f"{b[s]['median_ns']:.2f} ({b[s]['min_ns']:.2f} to {b[s]['max_ns']:.2f})" for s in SIDES])
        if micro["preliminary"]:
            notes.append("micro")
    for mode in ("offscreen", "windowed"):
        for d in (8, 16):
            results = {s: read(f"{s}-{mode}-rd{d}") for s in SIDES}
            if not any(results.values()):
                continue
            notes += [f"{s} {mode} rd {d}" for s, r in results.items() if r and r["preliminary"]]
            notes += [f"{s} {mode} rd {d} drew at {r['pixels']}" for s, r in results.items() if r and r["pixels"] != [1920, 1080]]
            fig = {s: figures(r) for s, r in results.items()}
            for key, title, digits in (("fps", "average FPS", 0), ("low", "1% low FPS", 0), ("p50", "median frame, ms", 2),
                                       ("p99", "99% frame, ms", 2), ("load", "load after a teleport, s", 2),
                                       ("world", "start to loaded world, s", 2), ("steady", "memory in flight, MB", 0),
                                       ("peak", "memory peak, MB", 0)):
                rows.append([f"Whole game, {mode}, distance {d}: {title}"] + [
                    f"{fig[s][key]:.{digits}f}" if fig[s].get(key) is not None else "–" for s in SIDES])
    if not rows:
        raise SystemExit("no results yet")
    print("| Measure | Minecraft 26.4.1 (Java) | Horizon (Rust) | Ours (assembly) |\n| --- | ---: | ---: | ---: |")
    for row in rows:
        print("| " + " | ".join(row) + " |")
    print("\nFunctions: median (fastest to slowest round), same inputs and same results. * Our collision only handles plain boxes, theirs any "
          "shape. Whole games: not equal work. See bench/README.md.")
    if notes:
        print("Preliminary or off target: " + ", ".join(notes) + ".")


if __name__ == "__main__":
    main()
