#!/usr/bin/env python3
"""Structures over a restart: build/t_sg/t_sgsave (test/t_sgsave.s) makes 25 chunks around a place in one go, and again with the
world closed after the middle one. Blocks, block entities, entities and the saved structures of the two must be the same.
Run: uv run --no-project --with numpy python3 test/sg_save.py [seed dim x z ...]     x, z in blocks. -l: also with the saved
structures thrown away between the sessions, which shows what reading them back is good for. -o: each place from six sides, so that the
edge between the sessions goes through it."""
import os, shutil, subprocess, sys, tempfile, time
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
import numpy as np
sys.path.insert(0, 'test')
sys.dont_write_bytecode = True
import sg_saves as S

# located by test/sg_locate.py; kinds whose pieces change while they are placed, and two of pools
PLACES = [(1234, 0, 2096, -864, 'jungle pyramid'), (1234, 0, -2464, 6432, 'desert pyramid'), (1234, 0, -1264, 560, 'igloo'),
          (1234, 0, -359, -151, 'buried treasure'), (1234, 0, -80, 16, 'mineshaft'), (1234, 0, 176, 32, 'ocean ruin'),
          (1234, 1, 224, 128, 'fortress'), (1234, 0, -1728, 1200, 'pillager outpost')]
args = sys.argv[1:]
lose = '-l' in args
sides = '-o' in args
nums = [int(a) for a in args if a not in ('-l', '-o')]
if nums:
    PLACES = [(*nums[i:i + 4], '') for i in range(0, len(nums), 4)]
if sides:
    PLACES = [(p[0], p[1], p[2] + 16 * i, p[3] + 16 * j, p[4]) for p in PLACES for i, j in
              ((-1, 0), (1, 0), (0, -1), (0, 1), (-1, -1), (1, 1))]



def world(d):
    out = {}
    for top, _, files in os.walk(d):
        for f in files:
            if f.endswith('.mca') and '/region' in top:
                for at in S.places(os.path.join(top, f)):
                    c = S.chunk_at(os.path.join(top, f), at)
                    out[c['xPos'], c['zPos']] = c
    return out


def run(p, split, lost=0):
    d = tempfile.mkdtemp(prefix='sgsave.', dir='build/t_sg')
    try:
        e = dict(os.environ, SG_DIR=os.path.abspath(d), SG_SEED=str(p[0]), SG_DIM=str(p[1]), SG_X=str(p[2] >> 4),
                 SG_Z=str(p[3] >> 4), SG_SPLIT=str(split), SG_LOSE=str(lost))
        t = time.time()
        r = subprocess.run(['build/t_sg/t_sgsave'], env=e, capture_output=True, text=True, timeout=300)
        return r.returncode, (r.stdout + r.stderr).strip(), world(d), time.time() - t
    finally:
        shutil.rmtree(d)


KINDS = 'campfire', 'soul_campfire', 'sculk_sensor', 'calibrated_sculk_sensor', 'sculk_shrieker', 'sculk_catalyst'


def without(c):
    """blocks of KINDS, and how many of them have no block entity"""
    have = {(e['x'], e['y'], e['z']) for e in c.get('block_entities', [])}
    n = lack = 0
    for s in c.get('sections', []):
        b = s.get('block_states', {})
        names = [(e if isinstance(e, str) else e.get('Name') or e.get('') or e.get('id', ''))[10:].split('[')[0] for e in b.get('palette', [])]
        hit = [i for i, q in enumerate(names) if q in KINDS]
        if not hit:
            continue
        bits = max(4, (len(names) - 1).bit_length())
        a = np.array(b['data'], np.int64).astype(np.uint64)
        per = 64 // bits
        i = np.arange(4096)
        v = (a[i // per] >> (i % per * bits).astype(np.uint64)) & np.uint64((1 << bits) - 1)
        for at in np.flatnonzero(np.isin(v, hit)):
            n += 1
            lack += (c['xPos'] * 16 + int(at & 15), s['Y'] * 16 + int(at >> 8), c['zPos'] * 16 + int(at >> 4 & 15)) not in have
    return n, lack


def tags(c, key):
    return sorted(repr(sorted(e.items())) for e in c.get(key, []))


def compare(a, b):
    n = Counter()
    for k in sorted(set(a) | set(b)):
        x, y = a.get(k), b.get(k)
        if x is None or y is None:
            n['chunks only in one'] += 1
            continue
        n['chunks'] += 1
        for w in (x, y):
            p, q = without(w)
            n['campfires and sculk'] += p
            n['DIFF of them without block entity'] += q
        n['finished'] += x['status'].endswith('full')
        if x['status'] != y['status']:
            n['DIFF status'] += 1
        sx, sy = ({s['Y']: s.get('block_states') for s in c.get('sections', [])} for c in (x, y))
        n['DIFF sections'] += sum(repr(sx.get(q)) != repr(sy.get(q)) for q in set(sx) | set(sy))
        for key in ('block_entities', 'entities'):
            p, q = Counter(tags(x, key)), Counter(tags(y, key))
            n[key] += sum(p.values())
            n['DIFF ' + key] += sum(((p - q) + (q - p)).values())
        sa, sb = x.get('structures', {}), y.get('structures', {})
        n['starts'] += len(sa.get('starts', {}))
        n['DIFF starts'] += repr(sa.get('starts')) != repr(sb.get('starts'))
        n['DIFF references'] += repr(sa.get('References')) != repr(sb.get('References'))
    return n


def show(n):
    return ', '.join('%s %d' % q for q in n.items() if q[1])


def one(p):
    with ThreadPoolExecutor(2) as t:
        a, b = t.map(lambda s: run(p, s), (0, 1))
    text = ['%s %d %d %d %d: %.1f s' % (p[4], *p[:4], b[3])]
    bad = a[0] or b[0]
    for r in (a, b):
        if r[0] or 'FAIL' in r[1]:
            text.append(r[1][-600:])
    n = compare(a[2], b[2])
    bad = bad or any(v for k, v in n.items() if 'DIFF' in k or 'only' in k)
    text.append('  restart: ' + show(n))
    if lose:
        n = compare(a[2], run(p, 1, 1)[2])
        text.append('  restart, structures lost: ' + show(n))
    return bad, '\n'.join(text)


bad = 0
for p in PLACES:
    b, text = one(p)
    bad += bool(b)
    print(text, flush=True)
print('sg_save: %d of %d places differ' % (bad, len(PLACES)))
sys.exit(bad > 0)
