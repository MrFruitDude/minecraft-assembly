#!/usr/bin/env python3
"""Whole decorated chunks of the Nether and the End against a second version: order and seeds of the features, placement,
biome filter and every feature are done again here, from Horizon's Rust source, on the terrain build/t_feat/t_dims made.
  sh test/t_feat.sh t_dims
  uv run --no-project --with numpy python3 test/dim_check.py                 the chunks of CHUNKS, in parallel parts
       ... scan DIM SEED RADIUS                                              biomes and features around 0,0: where is what
       ... order DIM                                                         the features and the numbers in their seeds
       ... cycle                                                             0,1,2,0 in one process against fresh ones
       ... ref                                                               against Horizon: docs/oracle/dims.md
It is no proof of equality with Horizon (one reader read the Rust twice): that is build/fixtures2/fc_chunks.bin.
"""
import collections, hashlib, json, math, multiprocessing, os, struct, subprocess, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import feat_model as M
from feat_model import C, D6, N, M64, f32, i32, i64, kind, res, default, state, blk, name, off, rel, is_air, isample, anchor, Rand
NETHER = [b['biome'][10:] for b in json.load(open('build/pack/export/report_biomes_nether.json'))['biomes']]
END = ['the_end', 'end_highlands', 'end_midlands', 'small_end_islands', 'end_barrens']
BIOME = [b['name'][10:] if isinstance(b, dict) else b[10:] for b in M.core['biomes']]
# (dim, seed, cx, cz): found with scan
CHUNKS = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'dim_chunks.json'))) if os.path.exists('test/dim_chunks.json') else []

def run(jobs):
    """yields per job (dim, seed, cx, cz), min y, layers, terrain[9][layers*256], quarts[6][6][n], biome ids, changed, effects, head"""
    p = 'build/t_feat/dims_%d.bin' % os.getpid()
    with open(p, 'wb') as f:
        for d, s, x, z in jobs: f.write(struct.pack('<q6i', s, d, x, z, 0, 0, 0))
    q = subprocess.Popen([os.environ.get('T_DIMS', 'build/t_feat/t_dims'), p], stdout=subprocess.PIPE, stderr=subprocess.PIPE); rd = q.stdout.read
    for j in jobs:
        h = rd(64)
        if len(h) < 64: raise SystemExit('t_dims stopped at %s: %s' % (j, q.stderr.read()[-500:]))
        s, d, x, z, lo, n, errs, nb, ne, eb, kb, ns, used = struct.unpack('<q10iqq', h)
        t = np.frombuffer(rd(9*n*512), np.uint16).reshape(9, n, 16, 16); qu = np.frombuffer(rd(18*n), np.uint16).reshape(6, 6, n//4)
        bs = np.frombuffer(rd(288), np.uint8); ids = {i for i in range(256) if any(bs[32*k + i//8] >> (i & 7) & 1 for k in range(9))}
        a = np.frombuffer(rd(12*nb), np.dtype([('x', '<i4'), ('y', '<i2'), ('s', '<u2'), ('z', '<i4')])); eff = rd(eb)
        yield (d, s, x, z), lo, n, t, qu, ids, a, (ne, eff), dict(errs=errs, ns=ns, used=used, kb=kb)
    q.wait(); os.remove(p); assert q.returncode == 0

def effects(ne, d):
    o = 0; e = []
    for _ in range(ne):
        k, n, x, y, z, a = struct.unpack_from('<IIiiiI', d, o); o += 24; e.append((k, x, y, z, a, d[o:o+n])); o += (n+7) & ~7
    assert o == len(d); return C.effects(e)

# ---- the order ------------------------------------------------------------------------------------------------------
def order(dim):
    """per step the names of the placed features: a depth-first search over (step, number of first sight)"""
    num = {}; edges = {}; names = NETHER if dim == 1 else END; lists = {}
    for b in dict.fromkeys(names):
        last = None; lists[b] = res('biome', b)['features']
        for st, l in enumerate(lists[b]):
            for f in l:
                v = (st, num.setdefault(f, len(num))); edges.setdefault(v, set())
                if last is not None: edges[last].add(v)
                last = v
    seen, done = set(), []
    def visit(v):
        if v in seen: return
        seen.add(v)
        for u in sorted(edges[v]): visit(u)
        done.append(v)
    for v in sorted(edges): visit(v)
    inv = {i: f for f, i in num.items()}; out = [[] for _ in range(max(len(l) for l in lists.values()))]
    for st, i in reversed(done): out[st].append(inv[i])
    return out, lists

# ---- the world ------------------------------------------------------------------------------------------------------
class Chunks(M.World):
    def __init__(w, dim, seed, cx, cz, lo, n, terrain, quarts):
        w.dim, w.seed, w.lo, w.n, w.zone, w.o, w.fx, w.q = dim, seed, lo, n, (cx, cz), {}, [], quarts
        w.sea = (63, 32, 0)[dim]; w.gen = 384 if dim == 0 else 128; w.setup = None; w.top = {}
        w.t = np.concatenate([np.concatenate(list(terrain[3*k:3*k+3]), axis=2) for k in range(3)], axis=1).tolist()   # [y][z][x]
        w.x0, w.z0 = cx*16-16, cz*16-16; w.zs = struct.unpack('<q', hashlib.sha256(struct.pack('<q', seed)).digest()[:8])[0]; w.zoom = {}
    def old(w, p):
        x, z = p[0]-w.x0, p[2]-w.z0
        if not (0 <= x < 48 and 0 <= z < 48): raise IndexError('read outside the nine chunks %s' % (p,))
        return w.t[p[1]-w.lo][z][x]
    base = old
    def set(w, p, s):
        r = M.World.set(w, p, s)
        if r and p[1] >= w.top.get((p[0], p[2]), -999): w.top[p[0], p[2]] = p[1]
        return r
    def height(w, k, x, z):
        assert not k.endswith('_WG'), k
        t = M.World.height
        # skip the air above
        key = ('air', x, z)
        if key not in w.top:
            y = w.n-1
            while y >= 0 and is_air(w.t[y][z-w.z0][x-w.x0]): y -= 1
            w.top[key] = y + w.lo
        hi = max(w.top[key], w.top.get((x, z), -999)); lo, n = w.lo, w.n
        try: w.n = hi + 1 - lo; return t(w, k, x, z) if w.n > 0 else lo
        finally: w.n = n
    def biome(w, p):
        """BiomeZoom: the nearest of eight shifted corners of quarters"""
        if p in w.zoom: return w.zoom[p]
        s = [v-2 for v in p]; b = [v >> 2 for v in s]; fr = [(v & 3)/4 for v in s]; best = None
        for c in range(8):
            of = (c >> 2 & 1, c >> 1 & 1, c & 1); q = [b[i]+of[i] for i in range(3)]; m = w.zs
            nx = lambda m, a: i64(i64(m*i64(m*6364136223846793005 + 1442695040888963407)) + a)
            for a in q + q: m = nx(m, a)
            d = 0.0
            for i in range(3): e = fr[i]-of[i] + ((m >> 24 & 1023)/1024 - 0.5)*0.9; d += e*e; m = nx(m, w.zs)
            if best is None or d < best[0]: best = d, q
        q = best[1]; y = max(0, min(w.n//4-1, q[1]-(w.lo >> 2)))
        w.zoom[p] = r = BIOME[w.q[q[0]-w.zone[0]*4+1][q[2]-w.zone[1]*4+1][y]]; return r

# ---- placement the model of single features does not need -------------------------------------------------------------
def hsample(j, w, r):
    if 'type' not in j: return anchor(j, w)
    k = kind(j); a, b = anchor(j['min_inclusive'], w), anchor(j['max_inclusive'], w)
    if k == 'uniform': return a if a > b else a + r.int(b-a+1)
    if k == 'trapezoid':
        pl = j.get('plateau', 0)
        if a > b: return a
        if pl >= b-a: return a + r.int(b-a+1)
        sl = (b-a-pl)//2; v = r.int(b-a-sl+1); return a + v + r.int(sl+1)
    if k == 'very_biased_to_bottom':
        i = j.get('inner', 1); nx = lambda l, h: l if l >= h else l + r.int(h-l+1); u = nx(a+i, b); v = nx(a, u-1); return nx(a, v-1+i)
    raise NotImplementedError(k)
def layers(m, w, r, p):
    """count_on_every_layer: draws a new count before every attempt; the caller takes all positions before it goes on (placement/chain.rs)"""
    empty = lambda s: is_air(s) or name(s) in ('minecraft:water', 'minecraft:lava')
    layer = 0
    while True:
        found = False; i = 0
        while i < isample(m['count'], r):
            x = p[0] + r.int(16); z = p[2] + r.int(16); y = w.height('MOTION_BLOCKING', x, z); above = w.get((x, y, z)); k = 0
            while y >= w.lo+1:
                b = w.get((x, y-1, z))
                if not empty(b) and name(b) != 'minecraft:bedrock' and empty(above):
                    if k == layer: found = True; yield (x, y, z); break
                    k += 1
                above = b; y -= 1
            i += 1
        layer += 1
        if not found: return
class Placer:
    def __init__(s, lists, fn): s.lists, s.fn = lists, fn
    def step(s, m, w, r, p):
        k = kind(m)
        if k == 'biome': return [p] if any(s.fn in l for l in s.lists[w.biome(p)]) else []
        if k == 'height_range': return [(p[0], hsample(m['height'], w, r), p[2])]
        if k == 'fixed_placement': return [tuple(q) for q in m['positions'] if (q[0] >> 4, q[2] >> 4) == (p[0] >> 4, p[2] >> 4)]
        if k == 'count_on_every_layer': return layers(m, w, r, p)
        return M.modify(m, w, r, p)
    def go(s, ms, f, w, r, p):
        if not ms: return M.feature(f, w, r, p)
        for q in list(s.step(ms[0], w, r, p)): s.go(ms[1:], f, w, r, q)
def matches(t, s, r):
    k = full(t['predicate_type'])[10:]
    if k == 'block_match': return blk(s) == M.bid[full(t['block'])]
    if k == 'tag_match': return blk(s) in M.tag_(t['tag'])
    raise NotImplementedError(k)
full = M.full
SIN = [f32(math.sin(i/10430.378350470453)) for i in range(65536)]; SIN[0] = SIN[32768] = 0.0; SIN[16384] = 1.0; SIN[49152] = -1.0
def tsin(a): return SIN[int(a*10430.378350470453+0.5) & 65535]
@M.feat
def ore(w, r, c, o):
    assert c['discard_chance_on_air_exposure'] == 0; n = c['size']; PI = f32(math.pi); a = f32(r.float()*PI); sp = f32(n/8)
    R = math.ceil(f32(f32(f32(f32(n/16)*2)+1)/2)); s, k = M.jsin(a), M.jcos(a)
    x0, x1, z0, z1 = o[0]+s*sp, o[0]-s*sp, o[2]+k*sp, o[2]-k*sp; y0 = float(o[1]+r.int(3)-2); y1 = float(o[1]+r.int(3)-2)
    ce = math.ceil(sp); xs, ys, zs = o[0]-ce-R, o[1]-2-R, o[2]-ce-R; side = 2*(ce+R)
    if not any(ys <= w.wg(x, z) for x in range(xs, xs+side) for z in range(zs, zs+side)): return False
    balls = []
    for i in range(n):
        t = f32(i/n); ss = r.double()*n/16; balls.append([x0+t*(x1-x0), y0+t*(y1-y0), z0+t*(z1-z0), (f32(tsin(f32(PI*t))+1)*ss+1)/2])
    mx = max(b[3] for b in balls); dx, dy, dz = x1-x0, y1-y0, z1-z0; seg = math.sqrt(dx*dx+dy*dy+dz*dz)/n
    for i in range(n-1):
        if balls[i][3] <= 0: continue
        ri = balls[i][3]
        for j in range(i+1, n):
            if balls[j][3] <= 0: continue
            d = (j-i)*seg; dr = ri-balls[j][3]
            if dr*dr > d*d:
                if dr > 0: balls[j][3] = -1.0
                else: balls[i][3] = -1.0; break
            if d > mx: break
    span = {}; fl = math.floor
    for cx, cy, cz, q in balls:
        if q < 0: continue
        xl = max(fl(cx-q), xs); zl = max(fl(cz-q), zs)
        for x in range(xl, max(xl, min(fl(cx+q), xs+side-1))+1):
            rx = q*q-(x+0.5-cx)**2
            if rx <= 0: continue
            for z in range(zl, max(zl, min(fl(cz+q), zs+side-1))+1):
                rz = rx-(z+0.5-cz)**2
                if rz <= 0: continue
                h = math.sqrt(rz); lo = max(fl(cy-0.5-h)+1, w.lo); hi = min(math.ceil(cy-0.5+h)-1, w.lo+w.n-1)
                if lo <= hi: a, b = span.get((x, z), (lo, hi)); span[x, z] = min(a, lo), max(b, hi)
    hit = False
    for (x, z) in sorted(span):
        if not w.can((x, 0, z)): continue
        for y in range(span[x, z][0], span[x, z][1]+1):
            for t in c['targets']:
                if matches(t['target'], w.get((x, y, z)), r): w.o[x, y, z] = state(t['state']); hit = True; break
    return hit
@M.feat
def scattered_ore(w, r, c, o):
    d = f32(c['discard_chance_on_air_exposure'])
    for i in range(r.int(c['size']+1)):
        k = min(i, 7); q = []
        for v in o: a = r.float(); a = f32(f32(a-r.float())*k); q.append(v+math.floor(a+0.5))
        q = tuple(q); s = w.get(q)
        for t in c['targets']:
            if not matches(t['target'], s, r): continue
            skip = d <= 0 or d < 1 and r.float() >= d
            if skip or not any(is_air(w.get(rel(q, e))) for e in D6): w.set(q, state(t['state']))
            break
    return True
@M.feat
def spring_feature(w, r, c, o):
    ok = M.cached(c, 'valid_blocks', M.blocks_of); v = lambda p: blk(w.get(p)) in ok
    if not v(off(o, 0, 1, 0)) or c.get('requires_block_below', True) and not v(off(o, 0, -1, 0)) or not (is_air(w.get(o)) or v(o)): return False
    a = [rel(o, d) for d in ('west', 'east', 'north', 'south', 'down')]
    if sum(map(v, a)) != c.get('rock_count', 4) or sum(is_air(w.get(p)) for p in a) != c.get('hole_count', 1): return False
    f = c['state'].get('id', c['state'].get('Name')); assert c['state']['properties']['source'] == 'true'; w.set(o, default(f)); w.ftick(o, 0, 'lava' in f); return True
old_survives = M.survives
def survives(w, s, p):
    n = name(s)[10:]; below = w.get(off(p, 0, -1, 0))
    if n in ('crimson_roots', 'warped_roots', 'crimson_fungus', 'warped_fungus', 'nether_sprouts'): return blk(below) in M.tag_('supports_'+n)
    if n in ('brown_mushroom', 'red_mushroom'): return M.S[below]['center'] >> 1 & 1 != 0
    if n == 'soul_fire': return blk(below) in M.tag_('soul_fire_base_blocks')
    if n == 'fire': return M.sturdy(below, 'up')        # or something that burns next to it: there is nothing in these dimensions
    return old_survives(w, s, p)
M.survives = survives

def decorate(key, lo, n, terrain, quarts, ids):
    dim, seed, cx, cz = key; plan, lists = PLAN[dim] if dim in PLAN else PLAN.setdefault(dim, order(dim))
    w = Chunks(dim, seed, cx, cz, lo, n, terrain, quarts); there = {BIOME[i] for i in ids}; ran = collections.Counter(); fm = {}
    def wg(x, z):
        if (x, z) not in fm: fm[x, z] = next((y+1 for y in range(lo+n-1, lo-1, -1) if M.fl(w.t[y-lo][z-w.z0][x-w.x0]) & 1), lo)
        return fm[x, z]
    w.wg = wg; r = Rand(seed); a, b = r.long() | 1, r.long() | 1; ds = i64(i64(cx*16*a) + i64(cz*16*b)) ^ seed
    for st, l in enumerate(plan):
        for i, f in enumerate(l):
            if not any(st < len(lists[b]) and f in lists[b][st] for b in there): continue
            r = Rand(ds + i + 10000*st); before = dict(w.o); j = res('placed_feature', f)
            Placer(lists, f).go(j['placement'], j['feature'], w, r, (cx*16, lo, cz*16))
            ran[f[10:]] += sum(before.get(p) != s for p, s in w.o.items())
    return w, ran
PLAN = {}
def compare(jobs):
    out = []
    for key, lo, n, t, q, ids, ch, eff, head in run(jobs):
        try: w, ran = decorate(key, lo, n, t, q, ids)
        except (NotImplementedError, KeyError, IndexError) as e: out.append((key, None, '%s %s' % (type(e).__name__, e), head)); continue
        got = {(int(c['x']), int(c['y']), int(c['z'])): int(c['s']) for c in ch}; mine = {p: s for p, s in w.o.items() if s != w.old(p)}
        ne = [p for p in got.keys() | mine.keys() if got.get(p) != mine.get(p)]; fx = C.norm(effects(*eff)); mf = C.norm(sorted(w.fx))
        out.append((key, len(got.keys() | mine.keys()) - len(ne), [(p, name(got.get(p, w.old(p)))[10:], name(mine.get(p, w.old(p)))[10:]) for p in sorted(ne)], dict(head, fx=len(fx), badfx=sorted(set(fx) ^ set(mf))[:4], ran=ran, there=sorted(BIOME[i] for i in ids))))
    return out
def ref():
    """against Horizon: build/fixtures2/dm_* of docs/oracle/dims.md"""
    F = os.environ.get('DM', 'build/fixtures2/dm_'); sts = [M.text_state(t) for t in C.tab(F+'states.bin', 128)]; ground = {}; quart = {}; deco = {}
    if os.path.exists(F+'ground.bin'):
        d = open(F+'ground.bin', 'rb').read(); m = np.array(sts, np.uint16)
        for o in range(0, len(d), 131104): s, k, x, z, lo, n, _ = struct.unpack_from('<q6i', d, o); ground[k, s, x, z] = lo, m[np.frombuffer(d, np.uint16, n*256, o+32)].reshape(n, 16, 16)
    if os.path.exists(F+'biomes.bin'):
        d = open(F+'biomes.bin', 'rb').read(); names = C.tab(F+'biome_names.bin', 64)
        for o in range(0, len(d), 3104): s, k, x, z, lo, n, _ = struct.unpack_from('<q6i', d, o); quart[k, s, x, z] = [names[i] for i in struct.unpack_from('<%dH' % (n*4), d, o+32)]
    if os.path.exists(F+'chunks.bin'):
        d = open(F+'chunks.bin', 'rb').read(); o = 0
        while o < len(d):
            s, k, case, x, z, nb, ne, failed = struct.unpack_from('<qHHiiIII', d, o); o += 48; b = {}
            for i in range(nb): bx, by, bs, bz = struct.unpack_from('<ihHi', d, o+12*i); b[bx, by, bz] = sts[bs]
            o += 12*nb; e = [struct.unpack_from('<HHiiiqq', d, o+32*i) for i in range(ne)]; o += 32*ne
            if case == 0: deco[k, s, x, z] = b, C.norm(sorted((q[0], *q[2:]) for q in e)), failed
    tot = collections.Counter(); pairs = collections.Counter()
    for key, lo, n, t, q, ids, ch, eff, h in run(sorted(ground.keys() | quart.keys() | deco.keys())):
        r = collections.Counter(); first = ''
        if key in ground:
            glo, g = ground[key]; assert glo == lo and len(g) == n; ne = np.argwhere(g != t[4]); r.update(ground_chunks=1, ground_equal=g.size-len(ne), ground_unequal=len(ne))
            for y, z, x in ne[:200]: pairs['ground', name(int(g[y, z, x]))[10:], name(int(t[4][y, z, x]))[10:]] += 1
            if len(ne): first = 'ground (y z x) %s' % (tuple(ne[0]),)
        if key in quart:
            a = [BIOME[q[1+(i & 3)][1+(i >> 2 & 3)][i >> 4]] for i in range(n*4)]; w = [v[10:] for v in quart[key]]; bad = sum(x != y for x, y in zip(a, w)); r.update(biomes_equal=len(a)-bad, biomes_unequal=bad)
        if key in deco:
            want, fx, failed = deco[key]; got = {(int(c['x']), int(c['y']), int(c['z'])): int(c['s']) for c in ch}; ne = [p for p in want.keys() | got.keys() if want.get(p) != got.get(p)]
            mine = C.norm(effects(*eff)); kinds = {e[0] for e in fx}; r.update(deco_chunks=1, deco_equal=len(want.keys() | got.keys())-len(ne), deco_unequal=len(ne), effects_unequal=len(set(fx) ^ {e for e in mine if e[0] in kinds}), failed=failed)
            nm = lambda v: None if v is None else name(v)[10:]
            for p in ne: pairs['deco', nm(want.get(p)), nm(got.get(p))] += 1
            if ne: first += ' deco %s' % (min(ne),)
        tot.update(r)
        if any(v and k.endswith('unequal') for k, v in r.items()): print(key, dict(r), first)
    print('total', dict(tot)); print('most common differences (Horizon, ours):', *pairs.most_common(20), sep='\n')
def main():
    a = sys.argv[1:]
    if a and a[0] == 'order':
        for st, l in enumerate(order(int(a[1]))[0]): print(st, [(i, f[10:]) for i, f in enumerate(l)])
        return
    if a and a[0] == 'scan':
        d, s, r = map(int, a[1:4]); st = int(a[4]) if len(a) > 4 else 1; jobs = [(d, s, x*st, z*st) for x in range(-r, r+1) for z in range(-r, r+1)]
        with multiprocessing.Pool(6) as p:
            for l in p.imap(scan, [jobs[i::24] for i in range(24)]): print(*l, sep='\n')
        return
    if a and a[0] == 'cycle': return cycle()
    if a and a[0] == 'ref': return ref()
    jobs = [tuple(c) for c in CHUNKS]
    if a and a[0] == 'grid': d, sd, r, st = map(int, a[1:5]); jobs = [(d, sd, x*st, z*st) for x in range(-r, r+1) for z in range(-r, r+1)]
    elif a: jobs = [tuple(map(int, a[:4]))]
    with multiprocessing.Pool(6) as p: res_ = [x for l in p.imap(compare, [sorted(jobs[i::12]) for i in range(12) if jobs[i::12]]) for x in l]
    tot = collections.Counter(); per = collections.Counter(); used = collections.defaultdict(list)
    for key, eq, ne, h in sorted(res_, key=lambda x: x[0]):
        if eq is None: print(key, 'NOT DONE:', ne); tot['not done'] += 1; continue
        tot.update(chunks=1, equal=eq, unequal=len(ne), effects=h['fx'], bad=bool(ne or h['badfx'] or h['errs'])); per.update(h['ran']); used[key[0]].append(h['ns'])
        if a and a[0] == 'grid' and not (ne or h['badfx'] or h['errs']): continue
        print(key, 'equal', eq, 'unequal', len(ne), 'effects', h['fx'], '%.2f ms' % (h['ns']/1e6), ','.join(h['there']), *(['BAD', h['errs'], ne[:4], h['badfx']] if ne or h['badfx'] or h['errs'] else []))
    print(dict(tot)); print('blocks per feature:', dict(per)); print('median ms:', {d: round(sorted(v)[len(v)//2]/1e6, 3) for d, v in used.items()})
def scan(jobs):
    out = []
    for key, lo, n, t, q, ids, ch, eff, h in run(jobs):
        c = collections.Counter(name(int(s))[10:] for s in ch['s']); out.append((key, sorted(BIOME[i] for i in ids), dict(c)))
    return out
def digest(jobs): return [(k, hashlib.sha256(t.tobytes()+q.tobytes()+a.tobytes()+e[1]).hexdigest()[:16], h['used'], h['kb']) for k, lo, n, t, q, ids, a, e, h in run(jobs)]
def cycle():
    one = [(d, s, x, z) for s in (42, 1234) for d in (0, 1, 2, 0, 2, 1) for x, z in ((0, 0), (6, 0), (-3, 2))]
    a = digest(one)
    with multiprocessing.Pool(6) as p: b = [x[0] for x in p.map(digest, [[j] for j in one])]
    bad = [x[0] for x, y in zip(a, b) if x[:2] != y[:2]]; print('chunks %d, unlike those of a fresh process: %d %s' % (len(one), len(bad), bad)); print('KB in use before each world:', [x[2]//1024 for x in a][::3]); print('KB of each world (dim 0, 1, 2, 0, 2, 1 twice) after three chunks:', [x[3] for x in a][2::3])
if __name__ == '__main__': main()
