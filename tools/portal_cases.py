#!/usr/bin/env python3
"""Nether portal cases for the test of portal.s (docs/oracle/portal.md).

  portal_cases.py gen    writes build/fixtures2/blocks/portal.jsonl
  portal_cases.py pack   joins them with Horizon's answers (portal.txt) into portal.bin for test/t_portal.s

The cases come from the generator of Horizon's own parity harness (tools/test_nether_portal_parity.py) with a fixed
seed, plus portals at the same distance, which it hardly ever makes. The answers come from Horizon's `world_probe`
example, never from the code under test. Only state ids leave this script, and only into build/.
"""
import json, os, random, struct, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, 'build/fixtures2/blocks')
RES = os.path.join(ROOT, 'build/bench/horizon/horizon-macos-arm64/.local/horizon-client/26.4.1')
COUNT, PLAYERS, TIES, SEED = 260, 140, 200, 20261229


def ties(harness, facts, count, seed):
    """Portals mirrored around the exit that is looked for: several blocks are equally near."""
    rng = random.Random(seed ^ 0x7469)
    states = harness.d.States(facts)
    for _ in range(count):
        from_nether = rng.random() < 0.5
        k = 128 if not from_nether else 2
        source = {}
        x0, z0, y = rng.randrange(-40, 40) * k, rng.randrange(-40, 40) * k, rng.randrange(20, 90)
        harness.portal(states, source, None, (x0, y, z0), True, 2, 3)
        at = [x0 + 0.5, float(y), z0 + 0.5]
        scale = 8.0 if from_nether else 1 / 8
        ax, az = int(at[0] * scale // 1), int(at[2] * scale // 1)
        target, pois = {}, []
        d = rng.choice([3, 5, 9])
        for sx, sz in rng.sample([(d, d), (-d, d), (d, -d), (-d, -d)], rng.choice([2, 3, 4])):
            along = rng.random() < 0.5
            corner = (ax + sx - (along and sx < 0), y, az + sz - ((not along) and sz < 0))
            harness.portal(states, target, pois, corner, along, 2, 3, rng.random() < 0.5)
        rng.shuffle(pois)
        yield {'seed': rng.randrange(1 << 40), 'from': 'nether' if from_nether else 'overworld',
               'source': [[*p, s] for p, s in source.items()], 'target': [[*p, s] for p, s in target.items()],
               'pois': pois, 'entry': [x0, y, z0],
               'entity': {'type': 'minecraft:zombie', 'pos': at, 'bits': [struct.pack('>d', v).hex() for v in at],
                          'dims': [0.6, 1.95], 'reset_forward': True},
               'border': {'x': 0.0, 'z': 0.0, 'size': 59999968.0}}


def players(harness, facts, count, seed):
    """The harness's cases with a player's boxes, standing against the frame as often as not."""
    rng = random.Random(seed ^ 0x706c)
    for case in harness.cases(facts, count, seed + 1):
        e = case['entity']
        e['type'], e['reset_forward'] = 'minecraft:player', True
        e['dims'] = list(rng.choice([(0.6, 1.8), (0.6, 1.8), (0.6, 1.5), (0.6, 0.6)]))
        if rng.random() < 0.5:
            i = rng.choice([0, 2])
            e['pos'][i] = case['entry'][i] + rng.choice([0.3, 0.7, 0.30000001192092896, 0.699999988079071])
            e['pos'][1] = float(case['entry'][1])
            e['bits'] = [struct.pack('>d', v).hex() for v in e['pos']]
        yield case


def gen():
    sys.dont_write_bytecode = True  # leaves no __pycache__ in the reference checkout
    sys.path.insert(0, os.path.join(ROOT, 'reference/horizon/tools'))
    import test_nether_portal_parity as harness
    from pathlib import Path
    facts = harness.h.Facts(Path(RES))
    out = list(harness.cases(facts, COUNT, SEED))
    out += list(harness.logical_height_cases(facts))
    out += list(players(harness, facts, PLAYERS, SEED))
    out += list(ties(harness, facts, TIES, SEED))
    out += list(harness.shape_cases(facts, SEED))
    os.makedirs(OUT, exist_ok=True)
    with open(os.path.join(OUT, 'portal.jsonl'), 'w') as f:
        for case in out:
            if 'target' in case:  # blocks further out than a new portal may stand change nothing
                e, k = case['entity']['pos'], 8.0 if case['from'] == 'nether' else 1 / 8
                b, near = case['border'], []
                x, z = (min(max(e[i] * k, b[a] - b['size'] / 2), b[a] + b['size'] / 2) for i, a in ((0, 'x'), (2, 'z')))
                poi = {tuple(p) for p in case['pois']}
                case['target'] = [c for c in case['target'] if tuple(c[:3]) in poi or
                                  max(abs(c[0] - x), abs(c[2] - z)) < 21]
            f.write(json.dumps(case) + '\n')
    print(len(out), 'cases')


def answers(path):
    """portal.txt -> for each case {first word: rest of the line}, its `set` lines apart."""
    out = []
    for line in open(path):
        w, _, rest = line.rstrip('\n').partition(' ')
        if w == 'case':
            assert int(rest) == len(out)
            out.append(({}, []))
        elif w == 'set':
            at, state = rest.split()
            out[-1][1].append([*map(int, at.split(',')), int(state)])
        else:
            assert w not in out[-1][0]
            out[-1][0][w] = rest
    return out


def pack():
    """portal.bin: u32 cases, then each: u32 1 = shape, u32 bytes of the case, its header, i32[4] {x, y, z, state} lists,
    i32[2] chunks. Layout: PC_* and SC_* in test/t_portal.s."""
    ints = lambda t: [int(v) for v in t.replace('x', ',').split(',')]
    doubles = lambda t: b''.join(bytes.fromhex(v)[::-1] for v in t.split()[:3])
    cells = lambda *lists: b''.join(struct.pack('<4i', *c) for l in lists for c in l)
    chunks = lambda l: sorted({(x >> 4, z >> 4) for x, z in l})
    answer = answers(os.path.join(OUT, 'portal.txt'))
    out = []
    for case, (a, sets) in zip((json.loads(l) for l in open(os.path.join(OUT, 'portal.jsonl'))), answer):
        if case.get('kind') == 'shape':
            def shape(t):
                f = dict(v.split('=') for v in t.split())
                return [f['axis'] == 'x', {'west': 4, 'south': 3}[f['right']], *ints(f['bottom']), *ints(f['size']),
                        int(f['blocks']), (f['valid'] == 'true') + (f['complete'] == 'true')]
            p, src = case['probe']['pos'], case['source']
            near = chunks([(c[0] + i, c[2] + j) for c in src + [p] for i in (-1, 1) for j in (-1, 1)])
            some = a['empty'] != 'none'
            head = struct.pack('<8i', *p, case['probe']['axis'] == 'x', len(src), len(sets), len(near), some)
            head += struct.pack('<18i', *shape(a['shape']), *(shape(a['empty']) if some else [0] * 9))
            body = head + cells(src, sets) + b''.join(struct.pack('<2i', *c) for c in near)
        else:
            e, b, src = case['entity'], case['border'], case['source']
            lim = lambda v: min(max(v, -29999984.0), 29999984.0)
            h = b['size'] / 2
            about, at = ints(a['approximate']), case['entry']
            found = None if a['found'] == 'none' else ints(a['found'])
            centres = [about] + ([found] if found else [])
            tgt = [c for c in case['target'] if any(max(abs(c[0] - m[0]), abs(c[2] - m[2])) < 25 for m in centres)]
            ring = lambda m, r: [(m[0] + i, m[2] + j) for i in range(-r, r + 1, 2) for j in range(-r, r + 1, 2)]
            here = chunks(ring(at, 24))
            there = chunks([p for m in centres for p in ring(m, 26)] + [(c[0], c[2]) for c in tgt])
            head = struct.pack('<11i', case['from'] == 'nether', not e['reset_forward'], case.get('logical_height', 0), len(src),
                               len(tgt), len(case['pois']), len(sets), len(here), len(there), found is not None,
                               a['dest'] != 'none')
            head += struct.pack('<3i', *(found or [0] * 3)) + struct.pack('<3i', *at) + struct.pack('<5i', *ints(a['entry'].replace(' ', ',')))
            head += struct.pack('<3i', *about) + bytes.fromhex(a['dims'].split()[0])[::-1] + bytes.fromhex(a['dims'].split()[1])[::-1]
            head += struct.pack('<f', float(a['dest'].split()[3]) if a['dest'] != 'none' else 0.0)
            head += struct.pack('<4d', lim(b['x'] - h), lim(b['z'] - h), lim(b['x'] + h), lim(b['z'] + h))
            head += doubles(' '.join(e['bits'])) + doubles(a['offset']) + (doubles(a['dest']) if a['dest'] != 'none' else bytes(24))
            body = head + cells(src, tgt, [[*p, 0] for p in case['pois']], sets)
            body += b''.join(struct.pack('<2i', *c) for c in here + there)
        body += bytes(-len(body) % 8)
        out.append(struct.pack('<2I', case.get('kind') == 'shape', len(body) + 8) + body)
    with open(os.path.join(OUT, 'portal.bin'), 'wb') as f:
        f.write(struct.pack('<2I', len(out), 0) + b''.join(out))
    print(len(out), 'cases')


if __name__ == '__main__':
    {'gen': gen, 'pack': pack}[sys.argv[1]]()
