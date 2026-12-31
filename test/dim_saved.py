#!/usr/bin/env python3
"""Whole finished chunks (terrain, carvers, structures, features) against those real Horizon servers saved: build/mpserver,
made by test/sg_server.py. The server loaded square areas with /forceload, one after another. What a chunk's features do
depends on the neighbours decorated before it, so our chunks are decorated in the same order: the areas in the server's
sequence and, inside an area, the chunks ranked one forced chunk after another, x outer, z inner (rank_forced of a single
chunk in Horizon's streaming.rs). RULE=area ranks each area at once (forced_order of the whole square): that is not what the
server did. Nothing is fitted.
  X="structure jigsaw pieces" sh test/t_feat.sh t_dimorder
  uv run --no-project --with numpy python3 test/dim_saved.py [-d dimension] [-a x,z of one area] [-p part/parts] [-v]     about 150 MB
"""
import json, os, struct, subprocess, sys
from collections import Counter
import numpy as np
a = sys.argv[1:]; opt = {k: a[a.index(k)+1] for k in ('-d', '-p', '-a') if k in a}; verbose = '-v' in a
sys.argv = sys.argv[:1]; sys.path.insert(0, 'test'); sys.dont_write_bytecode = True
import deco_chunks as D
DIMS = {'overworld': 0, 'the_nether': 1, 'the_end': 2}
RULE = {'area': lambda q: D.order(*q, 3, forced=True),
        'single': lambda q: [k for x in range(-3, 4) for z in range(-3, 4) for k in D.order(q[0]+x, q[1]+z, 0, forced=True)]}[os.environ.get('RULE', 'single')]
AIR = np.zeros(65536, bool); AIR[[i for i, n in D.NAMES.items() if n in ('air', 'cave_air', 'void_air')]] = True
PLAYER = D.order(*map(int, os.environ['PLAYER'].split(','))) if 'PLAYER' in os.environ else []   # x,z,view distance: who stood there before
AREAS = []                                          # seed, dimension, middle, the areas that touch it in the server's sequence
for seed in (1234, -9077):
    L = [(DIMS[d], (x >> 4, z >> 4)) for _, d, x, z, _ in json.load(open('build/t_sg/located_%d.json' % seed))]
    for dim, c in dict.fromkeys(L):
        AREAS.append((seed, dim, c, list(dict.fromkeys(q for d, q in L if d == dim and max(abs(q[0]-c[0]), abs(q[1]-c[1])) <= 14))))
def area(seed, dim, c, seq):
    files = [w[3] for w in D.worlds if w[0] == seed and w[1] == dim and 'mpserver/sg' in w[2]][0]; lo, n = ((0, 256) if dim else (-64, 384))
    th = {(q['xPos'], q['zPos']): D.saved(q, lo, n) for q in D.read(files, lambda x, z: max(abs(x-c[0]), abs(z-c[1])) <= 5) if q.get('status', q.get('Status')) == 'minecraft:full'}
    if os.environ.get('ALONE'): seq = [c]
    todo = [k for k in dict.fromkeys(k for g in [PLAYER] + [RULE(q) for q in seq] for k in g) if max(abs(k[0]-c[0]), abs(k[1]-c[1])) <= 9]
    xs = [k[0] for k in todo]; zs = [k[1] for k in todo]; want = list(th)
    p = subprocess.run(['build/t_feat/t_dimorder'], input=struct.pack('<q6i', seed, dim, min(xs)-1, min(zs)-1, max(xs)-min(xs)+3, max(zs)-min(zs)+3, 0)
                       + struct.pack('<2i', len(todo), len(want)) + b''.join(struct.pack('<2i', *k) for k in todo+want), stdout=subprocess.PIPE)
    b = p.stdout; assert p.returncode == 0 and len(b) == len(want)*n*544, 'the program stopped'
    t = Counter(chunks=len(th)); pairs = Counter(); bad = {}
    for i, k in enumerate(want):
        o = i*n*544; m = np.frombuffer(b, np.uint16, n*256, o); marks = np.unpackbits(np.frombuffer(b, np.uint8, n*32, o+n*512), bitorder='little'); h = 0
        for j in np.flatnonzero(m != th[k]):
            q = D.NAMES[int(m[j])], D.NAMES[int(th[k][j])]; why = D.kind(*q) or (marks[j] and 'marked for an update')
            if not why and q == ('cave_air', 'air') and AIR[m[j >> 12 << 12:(j >> 12)+1 << 12]].all(): why = 'section of only air'     # Horizon keeps none of it
            if why: t[why] += 1
            else: h += 1; pairs[q] += 1
        t['equal'] += h == 0; t['blocks not'] += h
        if h: bad[k] = h
    print('seed %d dim %d area %d,%d: %d of %d chunks equal, %d blocks not; the world did later: %s' % (
        seed, dim, *c, t['equal'], len(th), t['blocks not'], {k: v for k, v in t.items() if k not in ('chunks', 'equal', 'blocks not')}), flush=True)
    if bad and verbose: print('   ', bad, *pairs.most_common(8), sep='\n    ')
    return dim, len(th), t['equal'], t['blocks not'], sum(v for k, v in t.items() if k not in ('chunks', 'equal', 'blocks not'))
L = [q for q in AREAS if q[1] == int(opt.get('-d', q[1])) and opt.get('-a', '%d,%d' % q[2]) == '%d,%d' % q[2]]
if '-p' in opt: i, n = map(int, opt['-p'].split('/')); L = L[i::n]
S = {}
for q in L:
    d, *v = area(*q); S[d] = [x+y for x, y in zip(S.get(d, [0]*5), [1]+v)]
for d, v in sorted(S.items()): print('dimension %d: %d areas, %d chunks, %d equal, %d blocks not, %d changed by the world later' % (d, *v))
