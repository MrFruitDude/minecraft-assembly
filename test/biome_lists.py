# Compares build/t_spawn/biomes.txt (t_spawn.s with REALPACK) with the game's data in the player's own install:
#   python3 -I test/biome_lists.py
import json, os, zipfile, collections, sys
JAR = os.path.expanduser("~/Library/Application Support/minecraft/versions/neoforge-26.4.1.4-beta/neoforge-26.4.1.4-beta.jar")
CATS = ["monster", "creature", "ambient", "axolotls", "underground_water_creature", "water_creature", "water_ambient", "misc"]
if not os.path.exists(JAR): print("SKIP: no 26.4.1 jar"); sys.exit()
ours = collections.defaultdict(collections.Counter)
for l in open("build/t_spawn/biomes.txt"):
    b, c, t, *n = l.split(); ours[b][(CATS[int(c)], t, *map(int, n))] += 1
z = zipfile.ZipFile(JAR); bad = 0; n = 0; names = 0
P = "data/minecraft/worldgen/biome/"
def find(v, key):
    if isinstance(v, dict):
        if key in v: return v[key]
        for x in v.values():
            r = find(x, key)
            if r is not None: return r
for f in z.namelist():
    if not f.startswith(P) or not f.endswith(".json"): continue
    b = "minecraft:" + f[len(P):-5]; names += 1; want = collections.Counter(); j = json.loads(z.read(f))
    m = find(j, "spawns_by_category") or find(j, "spawners") or {}
    for c, l in m.items():
        for e in l:
            k = e.get("count", {}); lo = e.get("minCount", k if isinstance(k, int) else k.get("min_inclusive", k.get("min", k.get("value"))))
            hi = e.get("maxCount", k if isinstance(k, int) else k.get("max_inclusive", k.get("max", k.get("value"))))
            want[(c, e["type"], e["weight"], lo, hi)] += 1; n += 1
    if want != ours[b]: bad += 1; print("DIFFERS", b, "missing", list((want-ours[b]))[:3], "extra", list((ours[b]-want))[:3])
print(f"{names} biomes, {n} entries in the game's data, {bad} biomes differ")
sys.exit(bad > 0)
