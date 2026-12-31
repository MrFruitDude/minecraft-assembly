#!/usr/bin/env python3
"""A real Horizon server goes on with worlds of ours: whether it reads what _sg_save writes, and takes our villagers.
1. One chunk of ours beside a desert pyramid (test/t_sgsave.s, SG_SPLIT=2) with the nine around it decorated: half of the
   pyramid is built. The server makes the rest, which must be the pyramid our own second session makes.
2. The village and the outpost of build/e2e_structure (test/e2e_structure.py), if they are there: everything is loaded and saved.
Run through the queue:  uv run --no-project --with numpy python3 test/sg_load.py [E2E_FOLDER]"""
import glob, os, re, shutil, subprocess, sys, tempfile, time
from collections import Counter
from pathlib import Path
ROOT = Path(__file__).resolve().parent.parent
os.chdir(ROOT)
sys.dont_write_bytecode = True
e2e, sys.argv = sys.argv[1:], sys.argv[:1]
sys.path[:0] = [str(ROOT / 'tools/mpserver'), 'test']
import numpy as np
import deco_chunks as D
import sg_saves as S
from sg_server import Patient
SEED, AT = 1234, (-2480 >> 4, 6416 >> 4)                    # the pyramid starts one chunk further in x and z
REGION = 'dimensions/minecraft/overworld/region'
bad = []


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)


def make(split):
    d = tempfile.mkdtemp(prefix='sgload.', dir='build/t_sg')
    r = subprocess.run(['build/t_sg/t_sgsave'], capture_output=True, text=True,
                       env=dict(os.environ, SG_DIR=os.path.abspath(d), SG_SEED=str(SEED), SG_X=str(AT[0]), SG_Z=str(AT[1]), SG_SPLIT=str(split)))
    assert r.returncode == 0 and 'FAIL' not in r.stdout + r.stderr, r.stdout + r.stderr
    return Path(d)


def chunks(folder, kind='region'):
    return {tuple(c['Position']) if kind == 'entities' else (c['xPos'], c['zPos']): c
            for f in glob.glob('%s/dimensions/minecraft/overworld/%s/*.mca' % (folder, kind)) for at in S.places(f) for c in [S.chunk_at(f, at)]}


def pyramid(cs):
    return [(k, n, v['Children']) for k, c in cs.items() for n, v in c.get('structures', {}).get('starts', {}).items() if 'pyramid' in n]


def kids(c):
    """what of a start decides how the rest is built"""
    return [{k: v for k, v in q.items() if k in ('id', 'BB', 'HPos', 'O')} for q in c]


half, full = make(2), make(1)
s = Patient('sgload')
s.start(SEED, distance=2)
try:
    for line in ('gamerule random_tick_speed 0', 'tick freeze'): s.command(line)
    world = s.folder / 'world'
    for f in (half / REGION).glob('*.mca'):
        assert not (world / REGION / f.name).exists(); shutil.copy(f, world / REGION / f.name)
    boxes = [(AT[0] * 16 - 32, AT[1] * 16 - 32, AT[0] * 16 + 47, AT[1] * 16 + 47)]
    game = Path(e2e[0]) / 'world' if e2e else None
    if game:
        for r in ('r.1.-1.mca', 'r.1.-2.mca', 'r.-4.2.mca'):
            for kind in ('region', 'entities'):
                a, b = game / 'dimensions/minecraft/overworld' / kind / r, world / 'dimensions/minecraft/overworld' / kind / r
                assert not b.exists(); b.parent.mkdir(exist_ok=True); shutil.copy(a, b)
        boxes += [(800 - 48, -480, 800 + 63, -480 + 63), (800 - 48, -480 - 32, 800 + 63, -481), (-1728 - 32, 1200 - 32, -1728 + 47, 1200 + 47)]
    for x0, z0, x1, z1 in boxes:
        print(s.command(f'forceload add {x0} {z0} {x1} {z1}'), flush=True)
        end, left = time.time() + 90, [(x, z) for x in range(x0, x1, 16) for z in range(z0, z1, 16)]
        while left and time.time() < end:
            if 'passed' in ' '.join(s.command(f'execute if loaded {left[-1][0]} 64 {left[-1][1]}')): left.pop()
            else: time.sleep(0.05)
        check('loaded %d %d' % (x0, z0), not left, len(left))
    time.sleep(2)
    print(s.ask('console save-all flush', 240), flush=True)
finally:
    print('stop:', s.stop(), flush=True)
log = s.log()
odd = [l for l in log.splitlines() if re.search(r'WARN|ERROR|panick|corrupt|invalid|failed', l)]
print('log: %d odd lines' % len(odd), *odd[:12], sep='\n   ')

t, m, h = chunks(world), chunks(full), chunks(half)
p, q, r = pyramid(t), pyramid(m), pyramid(h)
print('      pyramid: half %s\n      server %s\n      ours %s' % (r, p, q))
check('the server keeps the start as it was settled', [(a, b, kids(c)) for a, b, c in p] == [(a, b, kids(c)) for a, b, c in q], '')
if q:
    b = q[0][2][0]['BB']; n = no = 0; pairs = Counter()
    for x in range(b[0] >> 4, (b[3] >> 4) + 1):
        for z in range(b[2] >> 4, (b[5] >> 4) + 1):
            if (x, z) not in t or (x, z) not in m: continue
            u, v = D.saved(t[x, z], -64, 384), D.saved(m[x, z], -64, 384)
            i = np.arange(98304); X, Z, Y = x * 16 + i % 16, z * 16 + i // 16 % 16, i // 256 - 64
            inside = (X >= b[0]) & (X <= b[3]) & (Z >= b[2]) & (Z <= b[5]) & (Y >= b[1]) & (Y <= b[4])
            n += inside.sum(); w = inside & (u != v); no += w.sum()
            pairs.update((D.NAMES[int(u[j])], D.NAMES[int(v[j])]) for j in np.flatnonzero(w))
    print('      %d blocks in its box, unequal %d: %s' % (n, no, pairs.most_common(6)))
    # plants in the box are decoration, whose order around the seam is not the same in the two games
    hard = {q: m for q, m in pairs.items() if not all(e in ('air', 'cave_air') or 'grass' in e or e in ('dead_bush', 'cactus') for e in q)}
    check('the same pyramid apart from plants', n > 0 and not hard, hard)
if game:
    ours, theirs = chunks(game), t
    # only chunks the server had loaded: the others are our own bytes still
    box = {(x, z) for x0, z0, x1, z1 in boxes[1:] for x in range(x0 >> 4, (x1 >> 4) + 1) for z in range(z0 >> 4, (z1 >> 4) + 1)}
    both = [k for k in ours if k in box and k in theirs and 'structures' in ours[k]]
    def st(c): return {k: v for k, v in c['structures'].get('starts', {}).items()}, {k: sorted(v) for k, v in c['structures'].get('References', {}).items() if v}
    diff = [k for k in both if 'structures' not in theirs[k] or st(ours[k]) != st(theirs[k])]
    check('structures of %d chunks of the game are kept (%d starts)' % (len(both), sum(len(ours[k]['structures'].get('starts', {})) for k in both)), not diff, diff[:3])
    a = {tuple(e['UUID']): e['id'] for c in chunks(game, 'entities').values() for e in c['Entities']}
    b = Counter(tuple(e['UUID']) for c in chunks(world, 'entities').values() for e in c['Entities'])
    here = {k: v for k, v in a.items()}
    print('      entities: ours %s' % dict(Counter(here.values())))
    near = {tuple(e['UUID']) for k, c in chunks(game, 'entities').items() if k in box for e in c['Entities']}
    print('      of them in chunks the server had loaded: %d of %d' % (len(near), len(here)))
    check('every entity of ours is there once', all(b[k] == 1 for k in here), Counter(v for k, v in here.items() if b[k] != 1))
for d in (half, full): shutil.rmtree(d)
print('sg_load: %d failures' % len(bad))
sys.exit(bool(bad))
