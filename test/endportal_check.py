#!/usr/bin/env python3
"""src/endportal.s against a second version of Horizon's end.rs, on made-up middles of the End: flat and hilly ground, no
ground, whole, broken and doubled portals, bedrock towers, things in the way.
  sh test/t_feat.sh t_endportal && uv run --no-project --with numpy python3 test/endportal_check.py [N]"""
import collections, os, random, struct, subprocess, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import feat_model as M
S = lambda n, **k: M.text_state(n + ('[' + ','.join('%s=%s' % i for i in k.items()) + ']' if k else ''))
AIR, BED, STONE, PORTAL, OBS = (S(n) for n in ('air', 'bedrock', 'end_stone', 'end_portal', 'obsidian'))
MISC = [S(n) for n in ('chest', 'water', 'oak_leaves', 'torch', 'cobblestone', 'chorus_plant', 'crying_obsidian', 'short_grass', 'lava', 'dragon_egg')]
TOP = M.tag('blocks_motion_in_heightmap_no_leaves')
class W:
    def __init__(w, a, x0, z0): w.a, w.x0, w.z0, w.log = a.copy(), x0, z0, []
    def get(w, x, y, z): i, k = x-w.x0, z-w.z0; return int(w.a[y, k, i]) if 0 <= i < 17 and 0 <= k < 17 and 0 <= y < 256 else AIR
    def set(w, x, y, z, s, f=0):
        w.log.append((x, y, z, s, f)); i, k = x-w.x0, z-w.z0
        if 0 <= i < 17 and 0 <= k < 17 and 0 <= y < 256: w.a[y, k, i] = s
def level(w):
    o = [(0, d, 0) for d in range(4)]
    for z in range(-4, 5):
        for x in range(-4, 5):
            f = float(x*x+z*z)
            if 6.25 <= f < 12.25: o.append((x, 0, z))
            elif f+1.0 < 6.25: o.append((x, -1, z))
    l = [(sum(w.get(x, y+d, z) == BED for x, d, z in o), y) for y in range(1, 253)]; l = [e for e in l if e[0] >= 3]
    return max(l)[1] if l else 0
def ground(w, top):
    if top: y = top-1000-1
    else: y = next((y for y in range(255, -1, -1) if M.blk(w.get(0, y, 0)) in TOP or M.fluid(w.get(0, y, 0)) != 'empty'), -1)
    while w.get(0, y, 0) == BED and y > 63: y -= 1
    return max(y, 1)
def place(w, o, active):
    for y in range(o[1]-1, o[1]+33):
        for z in range(o[2]-4, o[2]+5):
            for x in range(o[0]-4, o[0]+5):
                d = float((x-o[0])**2+(y-o[1])**2+(z-o[2])**2); inside = d < 6.25
                if not (inside or d < 12.25): continue
                w.set(x, y, z, (BED if inside else STONE) if y < o[1] else AIR if y > o[1] else BED if not inside else PORTAL if active else AIR)
    for d in range(4): w.set(o[0], o[1]+d, o[2], BED)
    for f, (a, b) in (('north', (0, -1)), ('south', (0, 1)), ('west', (-1, 0)), ('east', (1, 0))): w.set(o[0]+a, o[1]+2, o[2]+b, S('wall_torch', facing=f))
def platform(w):
    for dz in range(-2, 3):
        for dx in range(-2, 3):
            for dy in range(-1, 3):
                s = OBS if dy == -1 else AIR
                if w.get(100+dx, 49+dy, dz) != s: w.set(100+dx, 49+dy, dz, s, 1)
    return len(w.log)
def second(w, op, a, p, top):
    if op == 0: return level(w), p
    if op == 1: return ground(w, top), p
    if op == 2: place(w, p, a); return 0, p
    if op == 3:
        y = level(w)
        if y: return 0, (0, y, 0)
        o = (0, ground(w, top), 0); place(w, o, a); return 1, o
    if op == 4:
        o = p if a == 1 else (0, level(w) or ground(w, top), 0) if a == 0 else (0, 61, 0); place(w, o, 1); return 0, o if a >= 0 else p
    return platform(w), p
def world(r, x0):
    a = np.full((256, 17, 17), AIR, np.uint16); w = W(a, x0, -8); kind = r.choice(['flat', 'hill', 'none', 'full'])
    if kind != 'none':
        b = r.randint(40, 70)
        for z in range(17):
            for x in range(17): w.a[r.randint(0, 30):{'flat': b, 'hill': b+r.randint(0, 4), 'full': 256}[kind], z, x] = STONE
    if x0 == -8:
        for _ in range(r.choice([0, 0, 1, 1, 2])):
            place(w, (0, r.randint(1, 252), 0), r.random() < .5)
        if r.random() < .3:
            h = r.randint(1, 250); w.a[h:h+r.randint(1, 40), 8, 8] = BED
        if r.random() < .2: w.a[0:r.randint(1, 5)] = BED
        if r.random() < .6:       # somebody was there
            q = r.choice([.02, .3, .9, .97]); m = np.array([r.random() for _ in range(256*289)]).reshape(256, 17, 17) < q; w.a[m & (w.a == BED)] = AIR
    else:
        if r.random() < .6: platform(w)
    for _ in range(r.choice([0, 3, 60])): w.a[r.randint(0, 255) if r.random() < .5 else r.randint(44, 72), r.randint(0, 16), r.randint(0, 16)] = r.choice(MISC + [BED, AIR])
    if r.random() < .3: y = int(max(np.argwhere(w.a[:, 8, 8] != AIR), default=[0])[0]); w.a[min(255, y+1), 8, 8] = r.choice(MISC)
    return w.a
def main():
    n = int(sys.argv[1]) if len(sys.argv) > 1 else 1500; r = random.Random(5); jobs = []; p = 'build/t_feat/endportal.bin'
    with open(p, 'wb') as f:
        for i in range(n):
            op = i % 6; x0 = 92 if op == 5 else -8; a = r.choice([-1, 0, 0, 1]) if op == 4 else r.randint(0, 1); at = (r.randint(-3, 3), r.randint(0, 250), r.randint(-3, 3)) if op in (2, 4) else (7, 7, 7)
            w = world(r, x0); top = 0 if r.random() < .7 else 1000+r.randint(-64, 256); jobs.append((op, a, at, x0, top, w)); f.write(struct.pack('<8i', op, a, *at, x0, -8, top)+w.tobytes())
    d = subprocess.run(['build/t_feat/t_endportal', p], stdout=subprocess.PIPE, check=True).stdout; o = 0; os.remove(p); tot = collections.Counter(); bad = []; seen = collections.Counter()
    for op, a, at, x0, top, w in jobs:
        res, x, y, z, k = struct.unpack_from('<5i', d, o); o += 20; log = list(struct.iter_unpack('<5i', d[o:o+20*k])); o += 20*k; v = W(w, x0, -8)
        q = second(v, op, a, at, top); ok = q == (res, (x, y, z)) and v.log == log; tot.update(cases=1, bad=not ok, calls=k)
        nm = ('level', 'ground', 'place', 'ensure', 'open', 'platform')[op]; seen[nm, 'zero' if res == 0 else 'other'] += 1
        if not ok: bad.append((nm, a, at, top, q, (res, x, y, z), len(v.log), k, next(((s, t) for s, t in zip(v.log, log) if s != t), None)))
    assert o == len(d); print(dict(tot), dict(seen)); print(*bad[:10], sep='\n')
if __name__ == '__main__': main()
