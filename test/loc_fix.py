#!/usr/bin/env python3
"""Turns what a real server said to /locate biome and /locate poi (test/cmd_server.py) into build/t_locate/biomes.bin and
poi.bin for test/t_locate.s. Horizon's /locate poi looks at a section only for the first wanted state of its palette (cmd_locate_poi:
maybe_has stops there, and the loop trusts the cache it fills), so with two kinds of a type it can miss the nearest. Vanilla does
not. Where that explains the answer, the nearest is what is expected. Run: python3 -I test/loc_fix.py build/t_gamecmd/answers"""
import json, math, re, struct, sys
from pathlib import Path
DIM = {'overworld': 0, 'the_nether': 1, 'the_end': 2}
SEED = {'biome1': 1234, 'biome2': -9077}
full = lambda n: '#' + full(n[1:]) if n[0] == '#' else n if ':' in n else 'minecraft:' + n
place = re.compile(r'\[(-?\d+), (-?\d+|~), (-?\d+)\]')
out, n = Path('build/t_locate'), 0
out.mkdir(exist_ok=True)
rows = b''
for name, seed in SEED.items():
    for line, got, took in json.loads(Path(sys.argv[1], name + '.json').read_text()):
        w = line.split()
        at, m = [math.floor(float(v)) for v in w[4:7]], place.search(' '.join(got))
        assert m or 'ould not find' in ' '.join(got), (line, got)
        rows += struct.pack('<q8i64s', seed, DIM[w[2]], *at, bool(m), *(map(int, m.groups()) if m else (0, 0, 0)), full(w[-1]).encode()); n += 1
(out / 'biomes.bin').write_bytes(rows)
KIND = {'blast_furnace': 'armorer', 'smoker': 'butcher', 'barrel': 'fisherman', 'cauldron': 'leatherworker', 'water_cauldron': 'leatherworker',
        'lectern': 'librarian', 'bell': 'meeting', 'beehive': 'beehive', 'oxidized_lightning_rod': 'lightning_rod', 'red_bed[part=head,facing=east]': 'home'}
JOB = {'armorer', 'butcher', 'fisherman', 'leatherworker', 'librarian'}
TAG = {'#acquirable_job_site': JOB, '#village': JOB | {'home', 'meeting'}, '#bee_home': {'beehive'}}
placed = []


def nearest(at, name, early):
    """(place, type) of the nearest; early: as Horizon, with the stop at the first wanted state"""
    want, cache, best, sections = TAG.get(name, {name}), {}, None, {}
    for p, b in placed:
        sections.setdefault((p[0] >> 4, p[2] >> 4, p[1] >> 4), []).append((p, b))
    for key in sorted(sections):
        for b in dict.fromkeys(b for p, b in sections[key]):
            cache[b] = KIND.get(b) in want
            if cache[b] and early:
                break
        for p, b in sorted(sections[key], key=lambda e: (e[0][1], e[0][2], e[0][0])):
            d = sum((x - y) ** 2 for x, y in zip(p, at))
            if cache.get(b) and d <= 256 ** 2 and (best is None or d < best[0]):
                best = d, (p[0], p[2]), 'minecraft:' + KIND[b]
    return best and best[1:]


rows, k, early = b'', 0, 0
for line, got, took in json.loads(Path(sys.argv[1], 'poi.json').read_text()):
    w = line.split()
    if 'setblock' in w:
        i = w.index('setblock')
        at = [int(v) for v in w[i + 1:i + 4]] if i == 0 else [int(a) + int(b[1:] or 0) for a, b in zip(w[2:5], w[i + 1:i + 4])]
        placed.append((at, w[-1]))
        rows += struct.pack('<8i64s64s', 1, *at, 0, 0, 0, 0, full(w[-1]).encode(), b''); k += 1
    elif w[:2] == ['execute', 'positioned'] and 'poi' in w:
        said = ' '.join(got)
        m = place.search(said)
        assert m or 'ould not find' in said, (line, got)
        kind = re.search(r'\((minecraft:\w+)\)', said)
        at = [math.floor(float(v)) for v in w[2:5]]
        real = m and ((int(m[1]), int(m[3])), kind[1] if kind else full(w[-1]))
        assert real == nearest(at, w[-1], True), (line, got)
        want = nearest(at, w[-1], False)
        early += want != real
        rows += struct.pack('<8i64s64s', 0, *at, bool(want), *((want[0][0], 0, want[0][1]) if want else (0, 0, 0)), full(w[-1]).encode(), (want[1] if want else full(w[-1])).encode()); k += 1
(out / 'poi.bin').write_bytes(rows)
print(n, 'biomes,', k, 'points of interest,', early, 'where Horizon misses the nearest')
