#!/usr/bin/env python3
"""A second version of the features of feat_misc.s, feat_cave.s, feat_nether.s and feat_end.s, written from Horizon's Rust
source and not from the assembly. Compares it with what build/t_feat/t_feat_cases wrote for its own cases.
  uv run --no-project --with numpy python3 test/feat_model.py [feature ...] [-v]
It is no proof of equality with Horizon (one reader read the Rust twice); build/fixtures2/f2_cases.bin is (feat_cases.py cmp).
Reads the player's own data from build/pack only.
"""
import hashlib, json, math, struct, sys, os, collections, ctypes
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import feat_cases as C
M64 = (1 << 64) - 1
f32 = lambda x: ctypes.c_float(x).value
i32 = lambda x: ((x + 0x80000000) & 0xffffffff) - 0x80000000
i64 = lambda x: ((x + (1 << 63)) & M64) - (1 << 63)
tdiv = lambda a, b: int(a / b) if abs(a) < 1 << 50 else (abs(a) // abs(b)) * (1 if (a < 0) == (b < 0) else -1)
full = C.full
# ---- the player's data ----------------------------------------------------------------------------------------------
S = json.load(open('build/pack/export/states.json')); core = json.load(open('build/pack/export/core.json'))
B = core['blocks']; byname = {b['name']: b for b in B}
TAG = {t['name']: t['ids'] for t in core['tags'] if t['reg'] == 'minecraft:block'}
shapes = core['shapes']
def pack_json():
    b = open('build/pack/26.4.1.pack', 'rb').read()
    sec = lambda i: b[(o := struct.unpack_from('<QQ', b, 16+16*i))[0]:o[0]+o[1]]
    r, d = sec(24), sec(25); st = next(sec(i) for i in range(32) if b'worldgen/feature/amethyst_geode' in sec(i)); out = {}
    for i in range(len(r)//16):
        a, o, l, _ = struct.unpack_from('<IIII', r, i*16); n = st[a:st.find(b'\0', a)].decode('utf8', 'replace')
        if n.startswith('worldgen/'): out[n[9:]] = d[o:o+l].split(b'\0')[0]
    return out
RAW = pack_json(); CFG = {}
def res(kind, name):
    k = kind + '/' + name.replace('minecraft:', '')
    if k not in CFG: CFG[k] = json.loads(RAW[k])
    return CFG[k]
def blk(s): return S[s]['block']
def name(s): return B[S[s]['block']]['name']
def default(n): return byname[full(n)]['default']
def props(s): return {p['name']: p['values'][v] for p, v in zip(B[blk(s)]['props'], S[s]['v'])}
def prop(s, n):
    for p, v in zip(B[blk(s)]['props'], S[s]['v']):
        if p['name'] == n: return p['values'][v]
def setp(s, n, val):
    b = B[blk(s)]; i = 0; hit = False
    for p, v in zip(b['props'], S[s]['v']):
        if p['name'] == n:
            if val not in p['values']: return None
            v = p['values'].index(val); hit = True
        i = i * len(p['values']) + v
    return b['first'] + i if hit else None
def state(j):
    if isinstance(j, str): return default(j)
    s = default(j.get('id', j.get('Name')))
    for k, v in j.get('properties', j.get('Properties', {})).items(): s = setp(s, k, v)
    return s
def text_state(t):
    n, _, p = full(t).partition('['); s = default(n)
    for kv in p.rstrip(']').split(','):
        if kv: s = setp(s, *kv.split('='))
    return s
def blocks_of(j):
    """block ids of a name, a #tag or a list"""
    if isinstance(j, str): return frozenset(TAG[full(j[1:])]) if j[0] == '#' else frozenset([B.index(byname[full(j)])])
    return frozenset().union(*map(blocks_of, j)) if j else frozenset()
bid = {b['name']: i for i, b in enumerate(B)}
one = lambda *n: frozenset(bid[full(x)] for x in n)
tag = lambda n: frozenset(TAG[full(n)])
fl = lambda s: S[s]['f']
is_air = lambda s: fl(s) & 2048 != 0
solid_block = lambda s: fl(s) & 4096 != 0          # the legacy solid flag
solid_render = lambda s: fl(s) & 8 != 0
replaceable = lambda s: fl(s) & 16 != 0
fluid = lambda s: S[s]['fluid']
source = lambda s: S[s]['fluid'] != 'empty' and S[s]['famount'] == 8 and not S[s]['ffall']
liquid = lambda s: name(s) in ('minecraft:water', 'minecraft:lava', 'minecraft:bubble_column')
D6 = ['down', 'up', 'north', 'south', 'west', 'east']
N = dict(down=(0,-1,0), up=(0,1,0), north=(0,0,-1), south=(0,0,1), west=(-1,0,0), east=(1,0,0))
OPP = dict(down='up', up='down', north='south', south='north', west='east', east='west')
HOR = ['north', 'east', 'south', 'west']; CW = dict(zip(HOR, HOR[1:] + HOR[:1])); CCW = {v: k for k, v in CW.items()}
def rel(p, d, n=1): v = N[d]; return (p[0]+v[0]*n, p[1]+v[1]*n, p[2]+v[2]*n)
def off(p, x, y, z): return (p[0]+x, p[1]+y, p[2]+z)
sturdy = lambda s, d: S[s]['full'] >> D6.index(d) & 1 != 0
def coll_face_full(s, d):
    """does the collision shape cover the face d of the cube"""
    ax = {'x': 0, 'y': 1, 'z': 2}[{'down': 'y', 'up': 'y', 'north': 'z', 'south': 'z', 'west': 'x', 'east': 'x'}[d]]; hi = d in ('up', 'south', 'east')
    o = [a for a in range(3) if a != ax]; r = [[b[o[0]], b[o[1]], b[o[0]+3], b[o[1]+3]] for b in shapes[S[s]['coll']] if (b[ax+3] == 1 if hi else b[ax] == 0)]
    xs = sorted({v for q in r for v in (q[0], q[2])} | {0, 1}); ys = sorted({v for q in r for v in (q[1], q[3])} | {0, 1})
    return bool(r) and all(any(q[0] <= a and q[2] >= b and q[1] <= c and q[3] >= e for q in r) for a, b in zip(xs, xs[1:]) for c, e in zip(ys, ys[1:]))
attach = lambda s, d: sturdy(s, OPP[d]) or coll_face_full(s, OPP[d])   # d: from the plant to its support
# ---- random ---------------------------------------------------------------------------------------------------------
def mix13(v):
    v = (v ^ v >> 30) * 0xbf58476d1ce4e5b9 & M64; v = (v ^ v >> 27) * 0x94d049bb133111eb & M64; return v ^ v >> 31
rotl = lambda v, n: (v << n | v >> (64 - n)) & M64
class Rand:
    """WorldgenRandom around Xoroshiro"""
    def __init__(s, seed):
        lo = seed & M64 ^ 0x6a09e667f3bcc909; s.lo, s.hi = mix13(lo), mix13(lo + 0x9e3779b97f4a7c15 & M64); s.g = None
    def raw(s):
        lo, hi = s.lo, s.hi ^ s.lo; r = rotl(lo + s.hi & M64, 17) + lo & M64
        s.lo = rotl(lo, 49) ^ hi ^ hi << 21 & M64; s.hi = rotl(hi, 28); return r
    def bits(s, n): return s.raw() >> 64 - n
    def int(s, b):
        assert b > 0, 'bound'
        if b & b-1 == 0: return b * s.bits(31) >> 31
        while True:
            x = s.bits(31); v = x % b
            if x - v + b - 1 < 1 << 31: return v
    def long(s): return i64((i32(s.bits(32)) << 32) + i32(s.bits(32)))
    def bool(s): return s.bits(1) != 0
    def float(s): return s.bits(24) / 16777216
    def double(s): h = s.bits(26); return ((h << 27) + s.bits(27)) / 9007199254740992
    def gauss(s):
        if s.g is not None: g, s.g = s.g, None; return g
        while True:
            x = 2*s.double()-1; y = 2*s.double()-1; r = x*x + y*y
            if r < 1 and r != 0: break
        m = math.sqrt(-2*math.log(r)/r); s.g = y*m; return x*m
class Legacy(Rand):
    def __init__(s, seed): s.s = (seed ^ 0x5deece66d) & (1 << 48)-1; s.g = None
    def bits(s, n): s.s = s.s * 0x5deece66d + 11 & (1 << 48)-1; return s.s >> 48 - n
def shuffle(a, r):
    for i in range(len(a), 1, -1): j = r.int(i); a[i-1], a[j] = a[j], a[i-1]
# ---- the world of a case --------------------------------------------------------------------------------------------
class World:
    cols = {}
    def __init__(w, setup, seed, origin, edits):
        w.setup, w.seed = setup, seed; w.dim = C.SETUPS[setup][0]; w.lo, w.n = (-64, 384) if w.dim == 0 else (0, 256)
        w.sea = (63, 32, 0)[w.dim]; w.gen = 384 if w.dim == 0 else 128
        w.zone = origin[0] >> 4, origin[2] >> 4; w.pre = {off(origin, dx, dy, dz): t for dx, dz, dy, t in edits}; w.o = {}; w.fx = []
    def base(w, p):
        k = (w.setup, *C.bc(p[0], p[2])); c = World.cols.get(k)
        if c is None:
            c = World.cols[k] = [default('air')]*w.n
            for a, e, t in C.runs(*k):
                for y in range(a, e+1): c[y-w.lo] = text_state(t)
        return c[p[1]-w.lo]
    def old(w, p): return w.pre.get(p) if p in w.pre else w.base(p)
    def get(w, p):
        if not w.lo <= p[1] < w.lo + w.n: return VOID
        s = w.o.get(p); return w.old(p) if s is None else s
    def can(w, p): return abs((p[0] >> 4) - w.zone[0]) <= 1 and abs((p[2] >> 4) - w.zone[1]) <= 1
    def set(w, p, s):
        if not w.can(p): return False
        if w.lo <= p[1] < w.lo + w.n:
            if w.fx and blk(w.get(p)) != blk(s): w.fx = [e for e in w.fx if e[0] < 4 or e[0] == 7 or e[1:4] != p]
            w.o[p] = s
        n = name(s)
        if n in ('minecraft:brown_mushroom', 'minecraft:red_mushroom'): w.mark(p)
        elif n in ('minecraft:soul_sand', 'minecraft:magma_block'): w.mark(off(p, 0, 1, 0))
        return True
    def level(w):
        """the region's own random, seeded for its middle chunk"""
        if not hasattr(w, 'lr'):
            fork = lambda r: (r.raw(), r.raw())
            def raw(lo, hi): r = Rand(0); r.lo, r.hi = lo & M64, hi & M64; return r
            a, b = fork(Rand(w.seed)); h = hashlib.md5(b'minecraft:worldgen_region_random').digest(); lo, hi = struct.unpack('>QQ', h)
            a, b = fork(raw(lo ^ a, hi ^ b)); w.lr = raw(pseed((w.zone[0]*16, 0, w.zone[1]*16)) ^ a, b)
        return w.lr
    def mark(w, p): w.fx.append((3, *p, 0, 0))
    def tick(w, p, d): w.fx.append((1, *p, d, 0))
    def ftick(w, p, d, lava): w.fx.append((2, *p, d, int(lava)))
    def height(w, kind, x, z):
        up = tag('blocks_motion_in_heightmap_no_leaves' if 'NO_LEAVES' in kind else 'blocks_motion_in_heightmap')
        t = {'WORLD_SURFACE': lambda s: not is_air(s), 'OCEAN_FLOOR': lambda s: blk(s) in up}
        t = t.get(kind.replace('_WG', '')) or (lambda s: blk(s) in up or fluid(s) != 'empty')
        for y in range(w.lo + w.n - 1, w.lo - 1, -1):
            if t(w.get((x, y, z))): return y+1
        return w.lo
    def biome_cold(w): return C.SETUPS[w.setup][1] in ('ice_spikes', 'frozen_ocean')
VOID = default('void_air'); LEAVES = tag('leaves')
def survives(w, s, p):
    n = name(s)[10:]; below = w.get(off(p, 0, -1, 0))
    if n in ('bamboo', 'bamboo_sapling'): return blk(below) in tag('supports_bamboo')
    if n in ('azalea', 'flowering_azalea'): return blk(below) in tag('supports_azalea')
    if n in ('moss_carpet', 'pale_moss_carpet'): return not is_air(below)
    if n in ('short_grass', 'tall_grass'): return blk(below) in tag('supports_vegetation')
    if n == 'small_dripleaf': return blk(below) in tag('supports_small_dripleaf') or fluid(w.get(p)) == 'water' and blk(below) in tag('supports_vegetation')
    if n == 'torch': return S[below]['center'] >> 1 & 1 != 0
    if n in ('melon', 'pumpkin', 'jack_o_lantern', 'sulfur', 'potent_sulfur', 'basalt', 'glowstone', 'suspicious_sand', 'stone', 'gravel', 'dirt', 'rooted_dirt') or 'coral_block' in n: return True
    if n == 'hanging_roots': return sturdy(w.get(off(p, 0, 1, 0)), 'down')
    if n.endswith('_coral_wall_fan'): d = OPP[prop(s, 'facing')]; return sturdy(w.get(rel(p, d)), OPP[d])
    if n.endswith('_coral') or n.endswith('_coral_fan'): return sturdy(below, 'up')
    if n == 'sea_pickle': return sturdy(below, 'up') or any(b[4] == 1 for b in shapes[S[below]['coll']])
    if n in ('tuff', 'sculk_catalyst', 'sculk_shrieker'): return True
    raise NotImplementedError('survival of ' + n)
# ---- providers, predicates, placement -------------------------------------------------------------------------------
def kind(j): return full(j['type'])[10:]
def weighted(r, l, w=lambda e: e['weight']):
    k = r.int(sum(map(w, l)))
    for e in l:
        k -= w(e)
        if k < 0: return e['data']
def uni(r, a, b): return r.int(b-a+1) + a
def isample(j, r):
    if isinstance(j, (int, float)): return int(j)
    k = kind(j)
    if k == 'weighted_list': return isample(weighted(r, j['distribution']), r)
    if k == 'constant': return j['value']
    if k == 'clamped': return max(j['min_inclusive'], min(j['max_inclusive'], isample(j['source'], r)))
    if k == 'trapezoid':
        a, b, pl = j['min'], j['max'], j.get('plateau', 0)
        if pl == 0 and b == -a: q = r.int(b+1); return q - r.int(b+1)
        if pl == b-a: return uni(r, a, b)
        sl = (b-a-pl)//2; q = uni(r, 0, b-a-sl); return a + q + uni(r, 0, sl)
    a, b = j['min_inclusive'], j['max_inclusive']
    if k == 'uniform': return uni(r, a, b)
    if k in ('biased_to_bottom', 'very_biased_to_bottom'):
        v = r.int(r.int(b-a+1)+1); return a + (r.int(v+1) if k[0] == 'v' else v)
    raise NotImplementedError(k)
def ibounds(j):
    if isinstance(j, (int, float)): return int(j), int(j)
    return (j['min_inclusive'], j['max_inclusive'])
def fsample(j, r):
    if isinstance(j, (int, float)): return f32(j)
    k = kind(j)
    if k == 'uniform': a, b = f32(j['min_inclusive']), f32(j['max_exclusive']); return f32(f32(r.float() * f32(b-a)) + a)
    if k == 'clamped_normal':
        v = f32(f32(j['mean']) + f32(f32(r.gauss()) * f32(j['deviation']))); a, b = f32(j['min']), f32(j['max']); return a if v < a else min(v, b)
    raise NotImplementedError(k)
def provide(j, w, r, p, optional=False):
    s = provide_(j, w, r, p)
    return w.get(p) if s is None and not optional else s
def provide_(j, w, r, p):
    if isinstance(j, str) and 'block_state_provider/' + j.replace('minecraft:', '') in RAW: j = res('block_state_provider', j)
    if isinstance(j, str) or 'type' not in j: return state(j)
    k = kind(j)
    if k == 'simple': return state(j['state'])
    if k == 'weighted': return state(weighted(r, j['entries']))
    if k == 'rule_based':
        for e in j['rules']:
            if test(e['if_true'], w, p):
                s = provide_(e['then'], w, r, p)
                if s is not None: return s
        return provide_(j['fallback'], w, r, p) if 'fallback' in j else None
    if k == 'rotated':
        d = j['direction'] if 'direction' in j else D6[r.int(6)]; s = provide(j['state'], w, r, p)
        if set(next((q['values'] for q in B[blk(s)]['props'] if q['name'] == 'axis'), [])) == {'x', 'y', 'z'}: return setp(s, 'axis', dict(down='y', up='y', north='z', south='z', west='x', east='x')[d])
        return s if prop(s, 'facing') is None or setp(s, 'facing', d) is None else setp(s, 'facing', d)
    if k == 'randomized_int': s = provide(j['source'], w, r, p); return setp(s, j['property'], str(isample(j['values'], r)))
    if k == 'random_block':
        b = j['blocks']; l = TAG[full(b[1:])] if isinstance(b, str) and b[0] == '#' else [bid[full(x)] for x in ([b] if isinstance(b, str) else b)]; return default(B[l[r.int(len(l))]]['name'])
    raise NotImplementedError(k)
def anchor(j, w):
    if 'absolute' in j: return j['absolute']
    if 'above_bottom' in j: return w.lo + j['above_bottom']
    if 'below_top' in j: return w.lo + w.gen - 1 - j['below_top']
    if 'relative_to_sea_level' in j: return w.sea + j['relative_to_sea_level']
    raise NotImplementedError(str(j))
def test(j, w, p):
    k = kind(j); q = off(p, *j.get('offset', (0, 0, 0)))
    if k == 'true': return True
    if k == 'not': return not test(j['predicate'], w, p)
    if k == 'all_of': return all(test(e, w, p) for e in j['predicates'])
    if k == 'any_of': return any(test(e, w, p) for e in j['predicates'])
    if k == 'matching_blocks': return blk(w.get(q)) in cached(j, 'blocks', blocks_of)
    if k == 'matching_block_tag': return blk(w.get(q)) in tag_(j['tag'])
    if k == 'solid': return solid_block(w.get(q))
    if k == 'replaceable': return replaceable(w.get(q))
    if k == 'has_sturdy_face': return sturdy(w.get(q), j['direction'])
    if k == 'would_survive': return survives(w, state(j['state']), q)
    if k == 'below_heightmap': return p[1] < w.height(j['heightmap'], p[0], p[2])
    if k == 'height_range': return anchor(j['min_inclusive'], w) <= p[1] <= anchor(j['max_inclusive'], w)
    if k == 'inside_world_bounds': return w.lo <= q[1] < w.lo + w.n
    if k == 'matching_fluids':
        s = w.get(q); n = j['fluids']; assert n in ('water', 'minecraft:water') , n
        return fluid(s) == 'water' and source(s)
    raise NotImplementedError(k)
memo = {}
def tag_(n): return memo.get(n) or memo.setdefault(n, tag(n))
def cached(j, f, fn): k = (id(j), f); return memo[k] if k in memo else memo.setdefault(k, fn(j[f]))
def modify(m, w, r, p):
    k = kind(m)
    if k == 'offset': x = p[0] + isample(m['x'], r); y = p[1] + isample(m['y'], r); return [(x, y, p[2] + isample(m['z'], r))]
    if k == 'count': return [p] * isample(m['count'], r)
    if k == 'block_predicate_filter': return [p] if test(m['predicate'], w, p) else []
    if k == 'rarity_filter': return [p] if r.float() < f32(1/m['chance']) else []
    if k == 'random_chance': return [p] if r.float() < f32(m['chance']) else []
    if k == 'in_square': x = p[0] + r.int(16); return [(x, p[1], p[2] + r.int(16))]
    if k == 'heightmap': h = w.height(m['heightmap'], p[0], p[2]); return [(p[0], h, p[2])] if h > w.lo else []
    if k == 'randomly_selected': return modify(m['placements'][r.int(len(m['placements']))], w, r, p)
    if k == 'environment_scan':
        al = m.get('allowed_search_condition', {'type': 'true'}); t = m['target_condition']
        if not test(al, w, p): return []
        for _ in range(m['max_steps']):
            if test(t, w, p): return [p]
            p = off(p, 0, 1 if m['direction_of_search'] == 'up' else -1, 0)
            if not w.lo <= p[1] < w.lo + w.n: return []
            if not test(al, w, p): break
        return [p] if test(t, w, p) else []
    if k == 'cuboid':
        ny = isample(m['y_size'], r); nx = isample(m['xz_size'], r); nz = isample(m['xz_size'], r); out = []
        for x in range(nx):
            for y in range(ny):
                for z in range(nz):
                    b = (x in (0, nx-1)) + (y in (0, ny-1)) + (z in (0, nz-1))
                    if (m.get('include_edges', True) or b < 2) and (m.get('include_interior', True) or b): out.append(off(p, x, y, z))
        return out
    raise NotImplementedError(k)
def placed(j, w, r, p):
    if isinstance(j, str): j = res('placed_feature', j)
    def go(ms, p):
        if not ms: return feature(j['feature'], w, r, p)
        a = False
        for q in modify(ms[0], w, r, p): a |= go(ms[1:], q)
        return a
    return go(j.get('placement', []), p)
def feature(j, w, r, p):
    if isinstance(j, str): j = res('feature', j)
    return F[kind(j)](w, r, j, p)
F = {}
def feat(fn): F[fn.__name__] = fn; return fn
# ---- the graph and small features of the core agent, as far as mine use them ----------------------------------------
@feat
def sequence(w, r, c, o): return all(placed(f, w, r, o) for f in c['features'])
@feat
def overlay(w, r, c, o):
    a = False
    for f in c['features']: a |= placed(f, w, r, o)
    return a
@feat
def simple_random_selector(w, r, c, o): return placed(c['features'][r.int(len(c['features']))], w, r, o)
@feat
def weighted_random_selector(w, r, c, o): return placed(weighted(r, c['features']), w, r, o)
@feat
def random_boolean_selector(w, r, c, o): return placed(c['feature_true' if r.bool() else 'feature_false'], w, r, o)
@feat
def random_selector(w, r, c, o):
    for e in c['features']:
        if r.float() < f32(e['chance']): return placed(e['feature'], w, r, o)
    return placed(c['default'], w, r, o)
def moss_side(w, s, p, bottom):
    """the sides of a pale moss carpet s at p, forced"""
    isc = lambda q: is_(q, 'pale_moss_carpet'); up = w.get(off(p, 0, 1, 0)); dn = w.get(off(p, 0, -1, 0))
    for d in HOR:
        v = 'low' if attach(w.get(rel(p, d)), d) else 'none'
        if v == 'low':
            if isc(up) and prop(up, 'bottom') == 'false' and prop(up, d) != 'none': v = 'tall'
            if not bottom and isc(dn) and prop(dn, d) == 'none': v = 'none'
        s = setp(s, d, v)
    return s
def put_plant(w, s, p):
    """BlockPlacement.place: single blocks, plants of two halves, pale moss carpets"""
    n = name(s)[10:]; a = off(p, 0, 1, 0); up = w.get(a)
    if n in ('tall_grass', 'small_dripleaf'):
        if not is_air(up) and (S[s]['fluid'], S[s]['famount'], S[s]['ffall']) != (S[up]['fluid'], S[up]['famount'], S[up]['ffall']): return False
        if not is_air(up) and not replaceable(up): return False
        for h, q in (('lower', p), ('upper', a)):
            v = setp(s, 'half', h); w.set(q, wlog(v, fluid(w.get(q)) == 'water') if prop(v, 'waterlogged') is not None else v)
    elif n == 'pale_moss_carpet':
        s = moss_side(w, default(n), p, True); w.set(p, s); isc = is_(up, n)
        if isc and prop(up, 'bottom') == 'true' or not isc and not replaceable(up): return True
        t = moss_side(w, setp(default(n), 'bottom', 'false'), a, False)
        for d in HOR:
            if prop(t, d) != 'none' and not w.level().raw() & 1: t = setp(t, d, 'none')
        if any(prop(t, d) != 'none' for d in HOR) and t != up: w.set(a, t); w.set(p, moss_side(w, s, p, True))
    else: w.set(p, s)
    return True
@feat
def simple_block(w, r, c, o):
    s = provide(c['to_place'], w, r, o, True)
    if s is None or not survives(w, s, o) or not put_plant(w, s, o): return False
    if c.get('schedule_tick'): w.tick(o, 1)
    return True
@feat
def block_column(w, r, c, o):
    h = [isample(l['height'], r) for l in c['layers']]; total = sum(h); d = c['direction']
    if not total: return False
    q = rel(o, d)
    for i in range(total):
        if not test(c['allowed_placement'], w, q):
            cut = total - i
            for k in range(len(h)) if c['prioritize_tip'] else range(len(h)-1, -1, -1): n = min(h[k], cut); cut -= n; h[k] -= n
            break
        q = rel(q, d)
    for l, n in zip(c['layers'], h):
        for _ in range(n): w.set(o, provide(l['provider'], w, r, o)); o = rel(o, d)
    return True
@feat
def random_neighbor_spread(w, r, c, o):
    w.set(o, provide(c['block'], w, r, o)); acc = cached(c, 'accepted_neighbors', blocks_of)
    for _ in range(isample(c['attempts'], r)):
        x = isample(c['xz_offset'], r); y = isample(c['y_offset'], r); p = off(o, x, y, isample(c['xz_offset'], r))
        if test(c['can_replace'], w, p) and sum(blk(w.get(rel(p, d))) in acc for d in D6) == 1: w.set(p, provide(c['block'], w, r, p))
    return True
@feat
def single_block_pillar(w, r, c, o):
    p = o; d = c['direction']
    while test(c.get('can_replace', {'type': 'true'}), w, p) and r.float() < f32(c.get('chance_to_continue', c.get('chance', 1.0))) and w.lo <= p[1] < w.lo + w.n:
        w.set(p, provide(c['block'], w, r, p)); p = rel(p, d)
    if 'cap_feature' in c: placed(c['cap_feature'], w, r, rel(p, OPP[d]))
    return True
# ---- overworld surface ----------------------------------------------------------------------------------------------
@feat
def blue_ice(w, r, c, o):
    W = one('water')
    if o[1] > w.sea-1 or not (blk(w.get(o)) in W or blk(w.get(off(o, 0, -1, 0))) in W): return False
    if not any(blk(w.get(rel(o, d))) in one('packed_ice') for d in D6[1:]): return False
    out = default('blue_ice'); w.set(o, out)
    for _ in range(200):
        dy = r.int(5); dy -= r.int(6); rad = 3
        if dy < 2: rad += tdiv(dy, 2)
        if rad < 1: continue
        dx = r.int(rad); dx -= r.int(rad); dz = r.int(rad); dz -= r.int(rad); p = off(o, dx, dy, dz)
        if not (is_air(w.get(p)) or blk(w.get(p)) in one('water', 'packed_ice', 'ice')): continue
        if any(w.get(rel(p, d)) == out for d in D6): w.set(p, out)
    return True
@feat
def block_blob(w, r, c, o):
    while o[1] > w.lo+3 and not test(c['can_place_on'], w, off(o, 0, -1, 0)): o = off(o, 0, -1, 0)
    if o[1] <= w.lo+3: return False
    s = state(c['state'])
    for _ in range(3):
        a = [r.int(2) for _ in range(3)]; rad = f32(f32(sum(a) * f32(0.333)) + 0.5); rr = f32(rad*rad)
        for z in range(-a[2], a[2]+1):
            for y in range(-a[1], a[1]+1):
                for x in range(-a[0], a[0]+1):
                    if x*x + y*y + z*z <= rr: w.set(off(o, x, y, z), s)
        x = r.int(2)-1; y = -r.int(2); o = off(o, x, y, r.int(2)-1)
    return True
@feat
def block_pile(w, r, c, o):
    if o[1] < w.lo+5: return False
    rx = 2+r.int(2); rz = 2+r.int(2)
    for z in range(-rz, rz+1):
        for y in (0, 1):
            for x in range(-rx, rx+1):
                p = off(o, x, y, z); t = f32(r.float()*10); t = f32(t - f32(r.float()*6))
                if x*x+z*z <= t or r.float() < 0.031:
                    if not is_air(w.get(p)): continue
                    b = w.get(off(p, 0, -1, 0))
                    if r.bool() if blk(b) in one('dirt_path') else sturdy(b, 'up'): w.set(p, provide(c['state_provider'], w, r, p))
    return True
@feat
def bamboo(w, r, c, o):
    if not is_air(w.get(o)): return False
    b = default('bamboo')
    if not survives(w, b, o): return True
    h = r.int(12)+5
    if r.float() < f32(c['probability']):
        rad = r.int(4)+1
        for x in range(-rad, rad+1):
            for z in range(-rad, rad+1):
                if x*x+z*z <= rad*rad:
                    p = (o[0]+x, w.height('WORLD_SURFACE', o[0]+x, o[2]+z)-1, o[2]+z)
                    if blk(w.get(p)) in tag('beneath_bamboo_podzol_replaceable'): w.set(p, default('podzol'))
    p = o; t = state({'id': 'bamboo', 'properties': dict(age='1', leaves='none', stage='0')})
    for _ in range(h):
        if not is_air(w.get(p)): break
        w.set(p, t); p = off(p, 0, 1, 0)
    if p[1]-o[1] >= 3:
        for l, st in (('large', '1'), ('large', '0'), ('small', '0')): w.set(p, setp(setp(t, 'leaves', l), 'stage', st)); p = off(p, 0, -1, 0)
    return True
@feat
def spike(w, r, c, o):
    ice = state(c['state']); rep = lambda p: is_air(w.get(p)) or test(c['can_replace'], w, p)
    while is_air(w.get(o)) and o[1] > w.lo+2: o = off(o, 0, -1, 0)
    if not test(c['can_place_on'], w, o): return False
    o = off(o, 0, r.int(4), 0); h = r.int(4)+7; b = h//4 + r.int(2)
    if b > 1 and r.int(60) == 0: o = off(o, 0, 10+r.int(30), 0)
    for y in range(h):
        rad = f32(f32(1-f32(y/h))*b); ce = math.ceil(rad)
        for x in range(-ce, ce+1):
            fx = abs(x)-0.25
            for z in range(-ce, ce+1):
                fz = abs(z)-0.25
                if (x or z) and f32(fx*fx+fz*fz) > f32(rad*rad): continue
                if (abs(x) == ce or abs(z) == ce) and r.float() > 0.75: continue
                if rep(off(o, x, y, z)): w.set(off(o, x, y, z), ice)
                if y and ce > 1 and rep(off(o, x, -y, z)): w.set(off(o, x, -y, z), ice)
    n = min(1, max(0, b-1))
    for x in range(-n, n+1):
        for z in range(-n, n+1):
            p = off(o, x, -1, z); left = r.int(5) if abs(x) == 1 and abs(z) == 1 else 50
            while p[1] > 50:
                if not rep(p) and w.get(p) != ice: break
                w.set(p, ice); p = off(p, 0, -1, 0); left -= 1
                if left <= 0: p = off(p, 0, -(r.int(5)+1), 0); left = r.int(5)
    return True
@feat
def vines(w, r, c, o):
    if not is_air(w.get(o)): return False
    for d in ('up', 'north', 'south', 'west', 'east'):
        if attach(w.get(rel(o, d)), d): w.set(o, setp(default('vine'), d, 'true')); return True
    return False
@feat
def bonus_chest(w, r, c, o):
    xs = [(o[0] & ~15)+i for i in range(16)]; zs = [(o[2] & ~15)+i for i in range(16)]; shuffle(xs, r); shuffle(zs, r)
    for x in xs:
        for z in zs:
            p = (x, w.height('MOTION_BLOCKING_NO_LEAVES', x, z), z); s = w.get(p)
            if not is_air(s) and shapes[S[s]['coll']]: continue
            w.set(p, default('chest')); w.fx.append((4, *p, r.long(), 1))
            for d in HOR:
                if survives(w, default('torch'), rel(p, d)): w.set(rel(p, d), default('torch'))
            return True
    return False
@feat
def void_start_platform(w, r, c, o):
    cx, cz = o[0] >> 4, o[2] >> 4
    if max(abs(cx), abs(cz)) > 1: return True
    for z in range(cz*16, cz*16+16):
        for x in range(cx*16, cx*16+16):
            if max(abs(8-x), abs(8-z)) <= 16: w.set((x, o[1]+3, z), default('cobblestone' if x == z == 8 else 'stone'))
    return True
def huge_mushroom(w, r, c, o, red):
    h = r.int(3)+4; R = c.get('foliage_radius', 2)
    if r.int(12) == 0: h *= 2
    if o[1] < w.lo+1 or o[1]+h+1 > w.lo+w.n-1 or not test(c['can_place_on'], w, off(o, 0, -1, 0)): return False
    for y in range(h+1):
        q = 0 if red or y <= 3 else R      # the red one asks with a tree height of -1: never within its cap
        for x in range(-q, q+1):
            for z in range(-q, q+1):
                s = w.get(off(o, x, y, z))
                if not (is_air(s) or blk(s) in LEAVES): return False
    def put(p, s):
        if is_air(w.get(p)) or blk(w.get(p)) in tag_('replaceable_by_mushrooms'): w.set(p, s)
    def faces(s, **k):
        if all(prop(s, n) is not None for n in k):
            for n, v in k.items(): s = setp(s, n, 'true' if v else 'false')
        return s
    if red:
        for y in range(h-3, h+1):
            q = R if y < h else R-1; m = R-2
            for x in range(-q, q+1):
                for z in range(-q, q+1):
                    if y >= h or (abs(x) == q) != (abs(z) == q): put(off(o, x, y, z), faces(provide(c['cap_provider'], w, r, o), west=x < -m, east=x > m, north=z < -m, south=z > m, up=y >= h-1))
    else:
        for x in range(-R, R+1):
            for z in range(-R, R+1):
                ex, ez = abs(x) == R, abs(z) == R
                if not (ex and ez): put(off(o, x, h, z), faces(provide(c['cap_provider'], w, r, o), west=x == -R or ez and x == 1-R, east=x == R or ez and x == R-1, north=z == -R or ex and z == 1-R, south=z == R or ex and z == R-1))
    for y in range(h): put(off(o, 0, y, 0), provide(c['stem_provider'], w, r, o))
    return True
F['huge_red_mushroom'] = lambda *a: huge_mushroom(*a, True); F['huge_brown_mushroom'] = lambda *a: huge_mushroom(*a, False)
@feat
def coral_tree(w, r, c, o):
    n = lambda p: placed(c['feature'], w, r, p)
    for _ in range(r.int(3)+1):
        if not n(o): return True
        o = off(o, 0, 1, 0)
    b = r.int(3)+2; ds = HOR[:]; shuffle(ds, r)
    for d in ds[:b]:
        p = rel(o, d); h = r.int(5)+2; seg = 0; j = 0
        while j < h and n(p):
            seg += 1; p = off(p, 0, 1, 0)
            if j == 0 or seg >= 2 and r.float() < 0.25: p = rel(p, d); seg = 0
            j += 1
    return True
@feat
def coral_claw(w, r, c, o):
    n = lambda p: placed(c['feature'], w, r, p)
    if not n(o): return False
    claw = HOR[r.int(4)]; b = r.int(2)+2; ds = [claw, CW[claw], CCW[claw]]; shuffle(ds, r)
    for d in ds[:b]:
        side = r.int(2)+1; p = rel(o, d)
        if d == claw: seg = claw; inw = r.int(3)+2
        else: p = off(p, 0, 1, 0); seg = (d, 'up')[r.int(2)]; inw = r.int(3)+3
        i = 0
        while i < side and n(p): p = rel(p, seg); i += 1
        p = off(rel(p, OPP[seg]), 0, 1, 0)
        for _ in range(inw):
            p = rel(p, claw)
            if not n(p): break
            if r.float() < 0.25: p = off(p, 0, 1, 0)
    return True
@feat
def lake(w, r, c, o):
    if o[1] <= w.lo+4: return False
    o = off(o, -8, -4, -8); g = set()
    for _ in range(r.int(4)+4):
        xr = r.double()*6+3; yr = r.double()*4+2; zr = r.double()*6+3
        xp = r.double()*(16-xr-2)+1+xr/2; yp = r.double()*(8-yr-4)+2+yr/2; zp = r.double()*(16-zr-2)+1+zr/2
        q = lambda v, p, s: ((v-p)/(s/2))*((v-p)/(s/2))
        g |= {(x, y, z) for x in range(1, 15) for z in range(1, 15) for y in range(1, 7) if q(x, xp, xr)+q(y, yp, yr)+q(z, zp, zr) < 1}
    order = [(x, y, z) for x in range(16) for z in range(16) for y in range(8)]
    edge = [e for e in order if e not in g and any((a := off(e, *N[d])) in g for d in D6)]
    fluid_s = provide(c['fluid'], w, r, o)
    for e in edge:
        p = off(o, *e); s = w.get(p)
        if e[1] >= 4 and liquid(s) or e[1] < 4 and not solid_block(s) and s != fluid_s or not test(c['can_place_feature'], w, p): return False
    cave = default('cave_air')
    def above(p):
        for _ in range(2):
            p = off(p, 0, 1, 0)
            if is_air(w.get(p)): return
            w.mark(p)
    for e in order:
        if e in g:
            p = off(o, *e)
            if test(c['can_replace_with_air_or_fluid'], w, p):
                w.set(p, cave if e[1] >= 4 else fluid_s)
                if e[1] >= 4: w.tick(p, 0); above(p)
    bar = provide(c['barrier'], w, r, o)
    if not is_air(bar):
        for e in edge:
            if e[1] < 4 or r.int(2):
                p = off(o, *e)
                if solid_block(w.get(p)) and test(c['can_replace_with_barrier'], w, p): w.set(p, bar); above(p)
    assert fluid(fluid_s) != 'water' or not w.biome_cold()
    return True
@feat
def iceberg(w, r, c, o):
    o = (o[0], w.sea, o[2]); ST = state(c['state']); berg = one('packed_ice', 'snow_block', 'blue_ice'); AIR0 = default('air'); water = default('water'); SB = default('snow_block')
    p2 = lambda v: float(v*v)
    ce = lambda v: math.ceil(v)
    snowtop = r.double() > 0.7; ang = r.double()*2*math.pi; ea = 11-r.int(5); ec = 3+r.int(3); ell = r.double() > 0.7
    over = r.int(6)+6 if ell else r.int(15)+3
    if not ell and r.double() > 0.9: over += r.int(19)+7
    under = min(over+r.int(11), 18); wd = over+r.int(7); wd = min(wd-r.int(5), 11); a = ea if ell else 11
    def sellipse(x, z, l, a, c, g):
        dx, dz = float(x-l[0]), float(z-l[1]); s, k = jsin(g), jcos(g)
        def dv(n, d): return n/d if d else (math.nan if n == 0 or n != n else math.copysign(math.inf, n))
        u = dv(dx*k-dz*s, float(a)); v = dv(dx*s+dz*k, float(c)); return u*u+v*v-1
    def rround(y, h, wd):
        k = f32(3.5-r.float()); sc = f32(f32(1-f32(p2(y)/f32(h*k)))*wd)
        if h > 15+r.int(5):
            t = y//2 if y < 3+r.int(6) else y; sc = f32(f32(1-f32(t/f32(f32(h*k)*f32(0.4))))*wd)
        return ce(sc/2)
    def rsteep(y, h, wd): k = f32(1+f32(r.float()/2)); return ce(f32(f32(1-f32(y/f32(h*k)))*wd)/2)
    def gen(h, x, y, z, rad, a):
        if ell:
            cc = ec-(4-(h-y)) if y > 0 and h-y <= 3 else ec; sg = sellipse(x, z, (0, 0), a, cc, ang)
        else:
            t = f32(10*max(f32(0.2), min(f32(0.8), r.float()))); t = f32(t/rad) if rad else math.inf; sg = t+p2(x)+p2(z)-p2(rad)
        if not sg < 0: return
        p = off(o, x, y, z); cmp_ = -0.5 if ell else float(-6-r.int(3))
        if sg > cmp_ and r.double() > 0.9: return
        s = w.get(p); b = blk(s)
        if is_air(s) or b in one('snow_block', 'ice', 'water'):
            rnd = not ell or r.double() > 0.05
            sn = snowtop and b not in one('water') and float(h-y) <= r.int(max(1, h//(3 if ell else 2)))+float(h)*0.6 and rnd
            w.set(p, SB if sn else ST)
    for x in range(-a, a):
        for z in range(-a, a):
            for y in range(over):
                rad = ce(f32(f32(1-f32(p2(y)/f32(over)))*wd)/2) if ell else rround(y, over, wd)
                if ell or x < rad: gen(over, x, y, z, rad, a)
    q = ea if ell else wd//2
    for x in range(-q, q+1):
        for z in range(-q, q+1):
            for y in range(over+1):
                p = off(o, x, y, z); b = blk(w.get(p))
                if b not in berg and b not in one('snow'): continue
                if is_air(w.get(off(p, 0, -1, 0))): w.set(p, AIR0); w.set(off(p, 0, 1, 0), AIR0)
                elif b in berg and sum(blk(w.get(rel(p, d))) not in berg for d in HOR) >= 3: w.set(p, AIR0)
    for x in range(-a, a):
        for z in range(-a, a):
            for y in range(-1, -under, -1):
                na = ce(f32(a*f32(1-f32(p2(y)/f32(under*8))))) if ell else a; rad = rsteep(-y, under, wd)
                if x < rad: gen(under, x, y, z, rad, na)
    if r.double() > (0.1 if ell else 0.7):
        sx = -1 if r.bool() else 1; sz = -1 if r.bool() else 1; h = over
        def pick():
            v = r.int(max(1, wd//2-2)); return wd//2+1-r.int(max(1, wd-wd//2-1)) if r.bool() else v
        xo = pick(); zo = pick()
        if ell: xo = zo = r.int(max(1, ea-5))
        l = (sx*xo, sz*zo); g = ang+math.pi/2 if ell else r.double()*2*math.pi
        def carve(rad, y, wet):
            a = rad+1+ea//3; cc = min(rad-3, 3)+ec//2-1
            for x in range(-a, a):
                for z in range(-a, a):
                    if sellipse(x, z, l, a, cc, g) < 0:
                        p = off(o, x, y, z)
                        if blk(w.get(p)) in berg:
                            w.set(p, water if wet else AIR0)
                            if not wet and blk(w.get(off(p, 0, 1, 0))) in one('snow'): w.set(off(p, 0, 1, 0), AIR0)
        for y in range(h-3): carve(rround(y, h, wd), y, False)
        y = -1
        while y > -h+r.int(5): carve(rsteep(-y, h, wd), y, True); y -= 1
    return True
@feat
def crevasse(w, r, c, o):
    fs = lambda n: f32(c[n]); cd = isample(c['carve_depth'], r)
    if o[1] <= w.lo+cd: return False
    n = c['max_length']//2; yaw = f32(r.float()*f32(math.pi*2)); fd = isample(c['fill_depth'], r); col = {}
    carv = lambda p: test(c['carvable_blocks'], w, p)
    def surface(x, y, z, rng):
        y += rng//2; e = is_air(w.get((x, y+1, z))); m = max(w.lo, y-rng)
        while y >= m:
            s = w.get((x, y, z))
            if carv((x, y, z)) and e: return y, s
            e = is_air(s); y -= 1
    for k in range(2):
        yw = f32(yaw+f32(k*f32(math.pi))); cx, cz = float(o[0]), float(o[2]); py = o[1]; acc = 0.0
        for st in range(n):
            cx += jcos(yw); cz += jsin(yw); td = f32(r.gauss()); tm = r.float()
            acc = f32(f32(acc*0.5)+f32(f32(td*tm)*fs('twistiness'))); yw = f32(yw+f32(acc*fs('turn_factor')))
            bx, bz = math.floor(cx), math.floor(cz); s = surface(bx, py, bz, c['cursor_surface_search_range'])
            if s is None: continue
            tp = f32(1-f32(f32(st/n)*fs('tapering'))); rad = max(0.5, f32(f32(c['max_width']*0.5)*tp)); rr = f32(rad*rad); md = max(1, int(f32(cd*tp))); er = math.ceil(rad)
            for x in range(bx-er, bx+er+1):
                for z in range(bz-er, bz+er+1):
                    if (x-bx)**2+(z-bz)**2 > rr or (x, z) in col: continue
                    q = surface(x, s[0], z, c['column_surface_search_range'])
                    if q is None: continue
                    d = 1
                    while d < md and carv((x, q[0]-d, z)): d += 1
                    col[x, z] = (q[0], d-1, q[1])
            py = s[0]
    nb = lambda k: [(k[0]+N[d][0], k[1]+N[d][2]) for d in HOR]
    steep = lambda k: any(q in col and abs(col[k][0]-col[q][0]) > 1 for q in nb(k)); k0 = (o[0], o[2]); done = set()
    if k0 in col and not steep(k0):
        done = {k0}; todo = [k0]
        for k in todo:
            for q in nb(k):
                if q in col and q not in done and not steep(q): done.add(q); todo.append(q)
    col = {k: col[k] for k in sorted(done)}
    if len(col) < c['min_footprint']: return False
    lvl = min(o[1]-fd, min(v[0] for v in col.values())-1); same = lambda a, b: blk(a) == blk(b); ok = lambda p: test(c['acceptable_barrier'], w, p)
    for (x, z), (top, d, block) in col.items():
        any_ = False
        for y in range(top, top-d-1, -1):
            p = (x, y, z); f = provide(c['fill_block'], w, r, p, True); fill = f is not None and y <= lvl
            if not fill and any(fluid(w.get(rel(p, h))) != 'empty' for h in HOR): break
            put = f if fill else default('air')
            for h in HOR:
                q = rel(p, h); v = col.get((q[0], q[2]))
                if ok(q) or v and v[0]-v[1] <= y <= v[0]: continue
                if not same(w.get(q), put): w.set(q, block)
            w.set(p, put)
            if fill and y == top-d and not ok(off(p, 0, -1, 0)) and not same(w.get(off(p, 0, -1, 0)), put): w.set(off(p, 0, -1, 0), block)
            any_ = True
        if any_:
            s = provide(c['surface_block'], w, r, (x, top, z), True)
            if s is not None: w.set((x, top, z), s)
    return True
# ---- Java's sin and cos on arm64 (fdlibm with fused multiply-adds) -----------------------------------------------------
_c = ctypes.CDLL(None); _c.fma.restype = ctypes.c_double; _c.fma.argtypes = [ctypes.c_double]*3; fma = _c.fma
_d = lambda b: struct.unpack('<d', struct.pack('<Q', b))[0]; _hw = lambda x: struct.unpack('<q', struct.pack('<d', x))[0] >> 32
S_ = [_d(x) for x in (0xbfc5555555555549, 0x3f8111111110f8a6, 0xbf2a01a019c161d5, 0x3ec71de357b1fe7d, 0xbe5ae5e68a2b9ceb, 0x3de5d93a5acfd57c)]
C_ = [_d(x) for x in (0x3fa555555555554c, 0xbf56c16c16c15177, 0x3efa01a019cb1590, 0xbe927e4f809c52ad, 0x3e21ee9ebdb4b1c4, 0xbda8fae9be8838d4)]
INVP, P1, P1T, P2, P2T, P3, P3T = [_d(x) for x in (0x3fe45f306dc9c883, 0x3ff921fb54400000, 0x3dd0b4611a626331, 0x3dd0b4611a600000, 0x3ba3198a2e037073, 0x3ba3198a2e000000, 0x397b839a252049c1)]
def poly(z, c):
    r = c[-1]
    for k in c[-2::-1]: r = fma(z, r, k)
    return r
def ksin(x, y, red):
    z = x*x; v = z*x; r = poly(z, S_[1:])
    if not red: return fma(v, fma(z, r, S_[0]), x)
    return x + fma(v, S_[0], fma(-z, fma(-v, r, 0.5*y), y))
def kcos(x, y, hw):
    z = x*x; p = poly(z, C_); xy = x*y; zz = z*z
    if hw <= 0x3fd33333: return 1.0 - fma(0.5, z, fma(-zz, p, xy))
    qx = 0.28125 if hw > 0x3fe90000 else _d((hw - 0x200000) << 32)
    return (1.0-qx) - (fma(0.5, z, -qx) - fma(zz, p, -xy))
def rempio2(x):
    hx = _hw(x); ix = hx & 0x7fffffff; pos = hx > 0
    if ix < 0x4002d97c:
        near = ix == 0x3ff921fb
        if pos: z, t = (x-P1-P2, -P2T) if near else (x-P1, -P1T)
        else: z, t = (x+P1+P2, P2T) if near else (x+P1, P1T)
        y = z+t; return (1 if pos else -1), y, (z-y)+t
    t = abs(x); fn = float(math.trunc(fma(t, INVP, 0.5))); n = int(fn); r = fma(-fn, P1, t); w = fn*P1T; y = r-w
    if n > 32 or ix == _hw(n*(math.pi/2)):
        j = ix >> 20; e = lambda v: _hw(v) >> 20 & 0x7ff
        if j - e(y) > 16:
            t = r; w2 = fn*P2; r = t-w2; w = fma(fn, P2T, w2-(t-r)); y = r-w
            if j - e(y) > 49: t = r; w3 = fn*P3; r = t-w3; w = fma(fn, P3T, w3-(t-r)); y = r-w
    y1 = (r-y)-w
    return (n, y, y1) if hx >= 0 else (-n, -y, -y1)
def jsin(x, k=0):
    ix = _hw(x) & 0x7fffffff
    if ix < 0x3e400000: return (x, 1.0)[k]
    if ix <= 0x3fe921fb: return kcos(x, 0.0, ix) if k else ksin(x, 0.0, False)
    n, a, b = rempio2(x); n = n+k & 3; v = kcos(a, b, ix) if n & 1 else ksin(a, b, True)
    return -v if n & 2 else v
jcos = lambda x: jsin(x, 1)
for f, x, y in ((jsin, 0x404921fcfcc2b2f1, 0x3f0a87e85d5af49d), (jcos, 0x3fd33333d22b3d20, 0x3fee921dbcb1c922), (jsin, 0xc1262ac2ad35bfa3, 0xbfefbacd8d55fb04), (jcos, 0x412136d51041526e, 0x3e3dc3d8bd377c4d),
                (jsin, 0xbfe1b3f7fec43873, 0xbfe0d04fc1a57b1d), (jcos, 0x401e6ba3a2f24963, 0x3fcf86e6398c69d5), (jcos, 0x400f271ce0981ec5, 0xbfe75bfc80508df7)): assert f(_d(x)) == _d(y), hex(x)
SCALE = 10430.378350470453; _t = [f32(math.sin(i/SCALE)) for i in range(65536)]; _t[0] = _t[32768] = 0.0; _t[16384] = 1.0; _t[49152] = -1.0
tsin = lambda a: _t[int(a*SCALE+0.5) & 65535] if a >= 0 else -_t[int(-a*SCALE+0.5) & 65535]
tcos = lambda a: _t[int(abs(a)*SCALE+16384.0+0.5) & 65535]
# ---- caves ----------------------------------------------------------------------------------------------------------
WATER = one('water'); LAVA = one('lava'); cannot = tag('features_cannot_replace'); BSO = tag('base_stone_overworld'); AIR = default('air')
is_ = lambda s, n: blk(s) == bid[full(n)]
def wlog(s, v): t = setp(s, 'waterlogged', 'true' if v else 'false'); return s if t is None else t
def safe(w, p, s):
    if blk(w.get(p)) not in cannot: w.set(p, s)
@feat
def no_op(w, r, c, o): return True
@feat
def underwater_magma(w, r, c, o):
    if blk(w.get(o)) not in WATER: return False
    y, n = o[1], 1
    while n < c['floor_search_range'] and blk(w.get((o[0], y, o[2]))) in WATER: y -= 1; n += 1
    if blk(w.get((o[0], y, o[2]))) in WATER: return False
    R = c['placement_radius_around_floor']; pr = f32(c['placement_probability_per_valid_position']); a = False
    occ = lambda q, d: solid_faces(w.get(q), d)
    for dz in range(-R, R+1):
        for dy in range(-R, R+1):
            for dx in range(-R, R+1):
                p = (o[0]+dx, y+dy, o[2]+dz)
                if not r.float() < pr: continue
                s = w.get(p)
                if blk(s) in WATER or is_air(s) or not occ(rel(p, 'down'), 'up') or not all(occ(rel(p, d), OPP[d]) for d in HOR): continue
                w.set(p, default('magma_block')); a = True
    return a
def solid_faces(s, d): return solid_render(s) or fl(s) & 4 != 0 and sturdy(s, d)     # a full occlusion face; the cases have whole blocks only
@feat
def monster_room(w, r, c, o):
    sol = lambda p: solid_block(w.get(p)); xr = r.int(2)+2; zr = r.int(2)+2; X = range(-xr-1, xr+2); Z = range(-zr-1, zr+2); holes = 0
    edge = lambda x, z: x in (X[0], X[-1]) or z in (Z[0], Z[-1])
    for x in X:
        for y in (-1, 4):
            for z in Z:
                if not sol(off(o, x, y, z)): return False
    for x in X:
        for z in Z: holes += edge(x, z) and is_air(w.get(off(o, x, 0, z))) and is_air(w.get(off(o, x, 1, z)))
    if not 1 <= holes <= 5: return False
    cave = default('cave_air')
    for x in X:
        for y in range(3, -2, -1):
            for z in Z:
                p = off(o, x, y, z); s = w.get(p)
                if edge(x, z) or y == -1:
                    if p[1] >= w.lo and not sol(off(p, 0, -1, 0)): w.set(p, cave)
                    elif solid_block(s) and not is_(s, 'chest'): safe(w, p, default('mossy_cobblestone' if y == -1 and r.int(4) else 'cobblestone'))
                elif not is_(s, 'chest') and not is_(s, 'spawner'): safe(w, p, cave)
    for _ in range(2):
        for _ in range(3):
            x = o[0]+r.int(xr*2+1)-xr; p = (x, o[1], o[2]+r.int(zr*2+1)-zr)
            if not is_air(w.get(p)) or sum(sol(rel(p, d)) for d in HOR) != 1: continue
            safe(w, p, orient(w, p))
            if is_(w.get(p), 'chest'): w.fx.append((4, *p, r.long(), 0))
            break
    safe(w, o, default('spawner'))
    if is_(w.get(o), 'spawner'): m = r.int(4); w.fx = [e for e in w.fx if e[0] not in (4, 5) or e[1:4] != o] + [(5, *o, (0, 1, 1, 2)[m], 0)]
    return True
def orient(w, p):
    ch = default('chest'); ren = lambda d: solid_render(w.get(rel(p, d))); hit = []
    for d in HOR:
        if is_(w.get(rel(p, d)), 'chest'): return ch
        if ren(d):
            hit.append(d)
            if len(hit) == 2: break
    if len(hit) == 1: return setp(ch, 'facing', OPP[hit[0]])
    f = prop(ch, 'facing')
    if ren(f): f = OPP[f]
    if ren(f): f = CW[f]
    if ren(f): f = OPP[f]
    return setp(ch, 'facing', f)
# the geode's noise: NormalNoise parity(-4, [1.0]) as in noise/normal.rs, in f32
GRAD = [(1,1,0),(-1,1,0),(1,-1,0),(-1,-1,0),(1,0,1),(-1,0,1),(1,0,-1),(-1,0,-1),(0,1,1),(0,-1,1),(0,1,-1),(0,-1,-1),(1,1,0),(0,-1,1),(-1,1,0),(0,-1,-1)]
def jhash(t):
    h = 0
    for ch in t: h = h*31 + ord(ch) & 0xffffffff
    return i32(h)
def geode_noise(seed, o, lo, n):
    """f32 array [z][y][x] of the cube from o+lo"""
    import numpy as np
    F = np.float32; base = Legacy(seed & M64); ks = [base.long(), base.long()]; out = np.zeros((n, n, n), F)
    amp = 1.0; fac = lambda a: a*(1/3)/(math.sqrt((0.2702247831245211*a)**2)*math.sqrt(2.0)); parity = 1.0*0.5*(1/3)/(0.1*(1.0+1.0/1.0)); amp = parity/fac(1.0); am = F(fac(amp)*amp)
    for k, fq in zip(ks, (0.0625, 0.0625*1.0181268882175227)):
        g = Legacy(0); g.s = (jhash('octave_-4') ^ k ^ 0x5deece66d) & (1 << 48)-1; of = [g.double()*256.0 for _ in range(3)]; P = list(range(256))
        for i in range(256): j = i+g.int(256-i); P[i], P[j] = P[j], P[i]
        P = np.array(P); G = np.array(GRAD, F)
        ax = [np.arange(n)+o[i]+lo for i in range(3)]; sh = [a*fq+b for a, b in zip(ax, of)]; ce = [np.floor(s).astype(np.int64) for s in sh]; d = [(s-c).astype(F) for s, c in zip(sh, ce)]
        fade = [v*v*v*(v*(v*F(6)-F(15))+F(10)) for v in d]; Zc, Yc, Xc = np.meshgrid(ce[2], ce[1], ce[0], indexing='ij'); dz, dy, dx = np.meshgrid(d[2], d[1], d[0], indexing='ij'); fz, fy, fx = np.meshgrid(fade[2], fade[1], fade[0], indexing='ij')
        def corner(i, j, l):
            q = G[P[P[P[Xc+i & 255]+Yc+j & 255]+Zc+l & 255] & 15]; return q[..., 0]*(dx-F(i)) + q[..., 1]*(dy-F(j)) + q[..., 2]*(dz-F(l))
        L = lambda t, a, b: a+t*(b-a)
        v = L(fz, L(fy, L(fx, corner(0,0,0), corner(1,0,0)), L(fx, corner(0,1,0), corner(1,1,0))), L(fy, L(fx, corner(0,0,1), corner(1,0,1)), L(fx, corner(0,1,1), corner(1,1,1))))
        out += v*am
    return out
@feat
def geode(w, r, c, o):
    b = c['blocks']; ly = c.get('layers', {}); cr = c.get('crack', {}); lay = [float(ly.get(k, d)) for k, d in (('filling', 1.7), ('inner_layer', 2.2), ('middle_layer', 3.2), ('outer_layer', 4.2))]
    U = lambda a, e: dict(type='uniform', min_inclusive=a, max_inclusive=e); wall = c.get('outer_wall_distance', U(4, 5)); n = isample(c.get('distribution_points', U(3, 4)), r); adj = n/ibounds(wall)[1]
    s1 = 1/math.sqrt(lay[0]); s2, s3, s4 = [1/math.sqrt(v+adj) for v in lay[1:]]; csz = 1/math.sqrt(cr.get('base_crack_size', 2.0) + r.double()/2 + (adj if n > 3 else 0.0))
    crack = r.float() < cr.get('generate_crack_chance', 1.0); bad = 0; pts = []; inv = cached(b, 'invalid_blocks', blocks_of); no = cached(b, 'cannot_replace', blocks_of)
    for _ in range(n):
        x = isample(wall, r); y = isample(wall, r); p = off(o, x, y, isample(wall, r)); s = w.get(p)
        if is_air(s) or blk(s) in inv:
            bad += 1
            if bad > c['invalid_blocks_threshold']: return False
        pts.append((p, isample(c.get('point_offset', U(1, 2)), r)))
    cp = []
    if crack: k = n*2+1; i = r.int(4); cx, cz = ((k, 0), (0, k), (k, k), (0, 0))[i]; cp = [off(o, cx, y, cz) for y in (7, 5, 1)]
    lo, hi = c.get('min_gen_offset', -16), c.get('max_gen_offset', 16); nz = geode_noise(w.seed, o, lo, hi-lo+1).tolist(); nm = c.get('noise_multiplier', 0.05); pot = []
    d2 = lambda a, q: float((a[0]-q[0])**2+(a[1]-q[1])**2+(a[2]-q[2])**2)
    def put(p, s):
        if blk(w.get(p)) not in no: w.set(p, s)
    for dz in range(lo, hi+1):
        for dy in range(lo, hi+1):
            for dx in range(lo, hi+1):
                p = off(o, dx, dy, dz); nn = nz[dz-lo][dy-lo][dx-lo]*nm; sh = 0.0
                for q, f in pts: sh += 1/math.sqrt(d2(p, q)+f) + nn
                if sh < s4: continue
                if sh >= s1: put(p, provide(b['filling_provider'], w, r, p)); continue
                cs = 0.0
                for q in cp: cs += 1/math.sqrt(d2(p, q)+cr.get('crack_point_offset', 2)) + nn
                if crack and cs >= csz:
                    put(p, AIR)
                    for d in D6:
                        q = rel(p, d); f = fluid(w.get(q))
                        if f != 'empty': w.ftick(q, 0, f == 'lava')
                elif sh >= s2:
                    alt = r.float() < c.get('use_alternate_layer0_chance', 0.0); put(p, provide(b['alternate_inner_layer_provider' if alt else 'inner_layer_provider'], w, r, p))
                    if (alt or not c.get('placements_require_layer0_alternate', True)) and r.float() < c.get('use_potential_placements_chance', 0.35): pot.append(p)
                else: put(p, provide(b['middle_layer_provider' if sh >= s3 else 'outer_layer_provider'], w, r, p))
    for p in pot:
        s = state(b['inner_placements'][r.int(len(b['inner_placements']))])
        for d in D6:
            t = setp(s, 'facing', d); s = s if t is None else t; q = rel(p, d); e = w.get(q); s = wlog(s, source(e))
            if is_air(e) or blk(e) in WATER and S[e]['famount'] == 8: put(q, s); break
    return True
class Spel:
    def __init__(s, w, c): s.w = w; s.base = default(c['base_block']); s.pt = default(c['pointed_block']) if 'pointed_block' in c else None; s.rep = cached(c, 'replaceable_blocks', blocks_of)
    ew = lambda s, t: is_air(t) or blk(t) in WATER
    ewl = lambda s, t: s.ew(t) or blk(t) in LAVA
    isb = lambda s, t: blk(t) == blk(s.base) or blk(t) in s.rep
    def put(s, p):
        if blk(s.w.get(p)) in s.rep: s.w.set(p, s.base); return True
        return False
    def point(s, p, up, th, **k):
        t = setp(setp(s.pt, 'vertical_direction', 'up' if up else 'down'), 'thickness', th); assert t is not None
        for a, v in k.items(): u = setp(t, a, v); t = t if u is None else u
        s.w.set(p, wlog(t, fluid(s.w.get(p)) == 'water'))
    def scan(s, p, rng, ok, edge):
        if not ok(s.w.get(p)): return None
        def go(st):
            y = p[1]; i = 1
            while i < rng and ok(s.w.get((p[0], y, p[2]))): y += st; i += 1
            return y if edge(s.w.get((p[0], y, p[2]))) else None
        ce = go(1); return go(-1), ce
@feat
def speleothem(w, r, c, o):
    s = Spel(w, c); ce, fo = s.isb(w.get(off(o, 0, 1, 0))), s.isb(w.get(off(o, 0, -1, 0)))
    if not (ce or fo): return False
    down = r.bool() if ce and fo else ce; st = -1 if down else 1; b = off(o, 0, -st, 0); s.put(b)
    ch = [f32(c.get(k, d)) for k, d in (('chance_of_taller_generation', 0.2), ('chance_of_directional_spread', 0.7), ('chance_of_spread_radius2', 0.5), ('chance_of_spread_radius3', 0.5))]
    for d in HOR:
        if r.float() > ch[1]: continue
        p = rel(b, d); s.put(p)
        for q in ch[2:]:
            if r.float() > q: break
            p = rel(p, D6[r.int(6)]); s.put(p)
    tall = r.float() < ch[0] and s.ew(w.get(off(o, 0, st, 0)))
    if s.isb(w.get(b)):
        for i, th in enumerate(('frustum', 'tip') if tall else ('tip',)): s.point(off(o, 0, st*i, 0), not down, th)
    return True
def flerp(t, a, b): return a if t < 0 else b if t > 1 else f32(a+f32(t*f32(b-a)))
@feat
def speleothem_cluster(w, r, c, o):
    s = Spel(w, c)
    if not s.ew(w.get(o)): return False
    po = c.get('placement_options', {}); mode = po.get('placement_mode', 'floor_and_ceiling'); wat = po.get('allow_water_placement', True); att = po.get('base_block_transformer') == 'set_attached'; ok = s.ew if wat else is_air
    H = isample(c['height'], r); wet = fsample(c['wetness'], r); den = fsample(c['density'], r); xr = isample(c['radius'], r); zr = isample(c['radius'], r); lay = c['speleothem_block_layer_thickness']; mdc = c['max_distance_from_center_affecting_height_bias']
    lava = lambda x, y, z: blk(w.get((x, y, z))) in LAVA; ws = lambda p: blk(w.get(p)) in BSO or fluid(w.get(p)) == 'water'
    def pool(p):
        t = w.get(p); return not (blk(t) in WATER or blk(t) in (blk(s.base), blk(s.pt)) or fluid(w.get(off(p, 0, 1, 0))) == 'water') and all(ws(rel(p, d)) for d in HOR) and ws(off(p, 0, -1, 0))
    def layer(p, st):
        for _ in range(isample(lay, r)):
            if not s.put(p): break
            p = off(p, 0, st, 0)
    def tall(dx, dz, mx):
        if r.float() > den: return 0
        t = (abs(dx)+abs(dz))/mdc; m = f32(mx/2 if t < 0 else 0.0 if t > 1 else mx/2+t*(0.0-mx/2)); v = f32(m+f32(f32(r.gauss())*c['height_deviation'])); return int(max(0.0, min(v, float(mx))))
    def grow(p, up, h, merge):
        st = 1 if up else -1
        if not s.isb(w.get(off(p, 0, -st, 0))): return
        q = (['base']+['middle']*(h-3) if h >= 3 else [])+(['frustum'] if h >= 2 else [])+([('tip_merge' if merge else 'tip')] if h >= 1 else [])
        for i, th in enumerate(q): s.point(off(p, 0, st*i, 0), up, th, **({'attached': 'true'} if att and not i else {}))
    def avail(p, st, mx):
        n = 0
        while n < mx and ok(w.get(p)): n += 1; p = off(p, 0, st, 0)
        return n
    for dx in range(-xr, xr+1):
        for dz in range(-zr, zr+1):
            chance = flerp(f32(min(xr-abs(dx), zr-abs(dz))/c['max_distance_from_edge_affecting_chance_of_speleothem']), f32(c['chance_of_speleothem_at_max_distance_from_center']), 1.0); x, z = o[0]+dx, o[2]+dz
            col = s.scan((x, o[1], z), c['floor_to_ceiling_search_range'], ok, lambda t: not s.ew(t))
            if col is None: continue
            f, ce = col; mx = H if mode == 'floor_and_ceiling' or None in col else min(H, ce-f-1)
            if mode == 'floor_only': ce = None
            if mode == 'ceiling_only': f = None
            if f is None and ce is None: continue
            if r.float() < wet and f is not None and pool((x, f, z)): w.set((x, f, z), default('water')); f -= 1
            a = b = 0
            if r.double() < chance and ce is not None and not lava(x, ce, z): layer((x, ce, z), 1); a = tall(dx, dz, min(H, ce-f) if mode == 'floor_and_ceiling' and f is not None else mx)
            if r.double() < chance and f is not None and not lava(x, f, z):
                layer((x, f, z), -1); df = c['max_stalagmite_stalactite_height_diff']; b = max(0, a+r.int(df*2+1)-df) if ce is not None else tall(dx, dz, mx)
            if None not in (f, ce) and ce-a <= f+b: l = max(ce-a, f+1); h = min(f+b, ce-1); t = r.int(h+1-l+1)+l; a, b = ce-t, t-1-f
            if ce is not None: a = avail((x, ce-1, z), -1, a)
            if f is not None: b = avail((x, f+1, z), 1, b)
            merge = r.bool() and a > 0 and b > 0 and None not in (f, ce) and a+b == ce-f-1
            if ce is not None: grow((x, ce-1, z), False, a, merge)
            if f is not None: grow((x, f+1, z), True, b, merge)
    return True
@feat
def large_speleothem(w, r, c, o):
    s = Spel(w, c)
    if not s.ew(w.get(o)): return False
    col = s.scan(o, c['floor_to_ceiling_search_range'] if 'floor_to_ceiling_search_range' in c else 30, s.ew, lambda t: s.isb(t) or blk(t) in LAVA)
    if None in col or col[1]-col[0]-1 < 4: return False
    f, ce = col; a, b = ibounds(c['column_radius']); m = max(a, min(b, int(f32((ce-f-1)*f32(c['max_column_radius_to_cave_height_ratio']))))); rad = r.int(m-a+1)+a
    T = []
    for y, up, k in ((ce-1, False, 'stalactite_bluntness'), (f+1, True, 'stalagmite_bluntness')): bl = fsample(c[k], r); T.append([(o[0], y, o[2]), up, rad, bl, fsample(c['height_scale'], r)])
    wind = lambda p: p
    if all(t[2] >= c['min_radius_for_wind'] and t[3] >= f32(c['min_bluntness_for_wind']) for t in T):
        sp = fsample(c['wind_speed'], r); an = f32(r.float()*f32(math.pi)); vx, vz = f32(tcos(an)*sp), f32(tsin(an)*sp); mo = 16-rad; cl = lambda v: max(-mo, min(mo, math.floor(v)))
        wind = lambda p: off(p, cl(vx*float(o[1]-p[1])), 0, cl(vz*float(o[1]-p[1])))
    def hat(t, d):
        q = max(d, t[3])/t[2]*0.384; h = max(0.0, t[4]*(0.75*q**1.3333333333333333-q**0.6666666666666666-0.3333333333333333*math.log(q))); return int(h/0.384*t[2])
    def embedded(p, R):
        if s.ewl(w.get(p)): return False
        an = 0.0; inc = f32(6/R)
        while an < f32(math.pi*2):
            if s.ewl(w.get(off(p, int(f32(tcos(an)*R)), 0, int(f32(tsin(an)*R))))): return False
            an = f32(an+inc)
        return True
    def back(t):
        while t[2] > 1:
            p = t[0]
            for _ in range(min(10, hat(t, 0.0))):
                if blk(w.get(p)) in LAVA: return False
                if embedded(wind(p), t[2]): t[0] = p; return True
                p = off(p, 0, -1 if t[1] else 1, 0)
            t[2] //= 2
        return False
    go = [back(t) for t in T]
    for t, g in zip(T, go):
        if not g: continue
        R = t[2]
        for dx in range(-R, R+1):
            for dz in range(-R, R+1):
                d = f32(math.sqrt(dx*dx+dz*dz))
                if d > R: continue
                h = hat(t, d)
                if h <= 0: continue
                if r.float() < 0.2: h = int(f32(h*f32(f32(r.float()*f32(1-f32(0.8)))+f32(0.8))))
                p = off(t[0], dx, 0, dz); out = False; top = w.height('WORLD_SURFACE_WG', p[0], p[2]) if t[1] else 1 << 30
                for _ in range(h):
                    if p[1] >= top: break
                    q = wind(p); e = w.get(q)
                    if s.ewl(e): out = True; w.set(q, s.base)
                    elif out and blk(e) in BSO: break
                    p = off(p, 0, 1 if t[1] else -1, 0)
    return True
class PosSet:
    """java.util.HashSet<BlockPos> in its iteration order"""
    def __init__(s): s.cap = 16; s.b = {}; s.n = 0
    def add(s, p):
        h = ((p[1]+p[2]*31)*31+p[0]) & 0xffffffff; h ^= h >> 16; l = s.b.setdefault(h & s.cap-1, [])
        if any(q == p for _, q in l): return
        l.append((h, p)); s.n += 1
        if s.n > s.cap*3//4:
            s.cap *= 2; o = s.b; s.b = {}
            for k in sorted(o):
                for e in o[k]: s.b.setdefault(e[0] & s.cap-1, []).append(e)
    def __iter__(s): return (q for k in sorted(s.b) for _, q in s.b[k])
def patch(w, r, c, o, wet):
    inn = 'down' if c['surface'] == 'floor' else 'up'; out = OPP[inn]; rx = isample(c['xz_radius'], r)+1; rz = isample(c['xz_radius'], r)+1; ps = PosSet(); ee = f32(c['extra_edge_column_chance']); eb = f32(c['extra_bottom_block_chance']); rep = cached(c, 'replaceable', blocks_of); vr = c['vertical_range']
    for dx in range(-rx, rx+1):
        for dz in range(-rz, rz+1):
            e = (abs(dx) == rx)+(abs(dz) == rz)
            if e == 2 or e == 1 and (ee == 0 or r.float() > ee): continue
            p = off(o, dx, 0, dz); n = 0
            while is_air(w.get(p)) and n < vr: p = rel(p, inn); n += 1
            n = 0
            while not is_air(w.get(p)) and n < vr: p = rel(p, out); n += 1
            b = rel(p, inn)
            if not is_air(w.get(p)) or not sturdy(w.get(b), out): continue
            dp = isample(c['depth'], r); dp += eb > 0 and r.float() < eb; q = b; good = True
            for i in range(dp):
                s = provide(c['ground_state'], w, r, q); e = w.get(q)
                if blk(s) != blk(e):
                    if blk(e) not in rep: good = i != 0; break
                    w.set(q, s); q = rel(q, inn)
            if good: ps.add(b)
    if wet:
        ws = PosSet()
        for p in ps:
            if all(sturdy(w.get(rel(p, d)), OPP[d]) for d in HOR+['down']): ws.add(p)
        for p in ws: w.set(p, default('water'))
        ps = ws
    vc = f32(c['vegetation_chance'])
    for p in ps:
        if not (vc > 0 and r.float() < vc): continue
        q = rel(off(p, 0, -1, 0) if wet else p, out)
        try: g = placed(c['vegetation_feature'], w, r, q)
        except (NotImplementedError, KeyError): w.partial = True; break
        if wet and g and prop(w.get(p), 'waterlogged') == 'false': w.set(p, wlog(w.get(p), True))
    return bool(ps.n)
@feat
def vegetation_patch(w, r, c, o): return patch(w, r, c, o, False)
@feat
def waterlogged_vegetation_patch(w, r, c, o): return patch(w, r, c, o, True)
FIRE = tag('fire'); BLOCKER = one('sculk', 'sculk_catalyst', 'moving_piston')
face = lambda s, d: prop(s, d) == 'true'
ALL3 = lambda p, a, d: ((p, d), (rel(p, d), a), (rel(rel(p, d), a), OPP[d]))
def vein_place(w, b, old, p, d):
    """MultifaceSpreadeable.getStateForPlacement"""
    if blk(old) == blk(b) and face(old, d) or not attach(w.get(rel(p, d)), d): return None
    return setp(old if blk(old) == blk(b) else wlog(b, True) if fluid(old) == 'water' and source(old) else b, d, 'true')
def vein_into(w, b, sculk, src, p, d):
    e = w.get(p); std = is_air(e) or blk(e) == blk(b) or blk(e) in WATER and source(e)
    if sculk:
        if blk(w.get(rel(p, d))) in BLOCKER: return False
        if f32(sum(abs(p[i]-src[i]) for i in range(3))) == 2 and sturdy(w.get(rel(src, OPP[d])), d): return False
        if fluid(e) != 'empty' and not (fluid(e) == 'water' and source(e)) or blk(e) in FIRE: return False
        std = std or replaceable(e)
    return std and vein_place(w, b, e, p, d) is not None
@feat
def multiface_growth(w, r, c, o):
    b = default(c['block']); sc = is_(b, 'sculk_vein'); on = cached(c, 'can_be_placed_on', blocks_of); aw = lambda s: is_air(s) or blk(s) in WATER
    ds = (['up'] if c.get('can_place_on_ceiling') else [])+(['down'] if c.get('can_place_on_floor') else [])+(HOR if c.get('can_place_on_wall') else [])
    if not aw(w.get(o)): return False
    def grow(p, l):
        for d in l:
            if blk(w.get(rel(p, d))) not in on: continue
            s = vein_place(w, b, w.get(p), p, d)
            if s is None: return False
            w.set(p, s); w.mark(p)
            if r.float() < f32(c.get('chance_of_spreading', 0.5)):
                al = list(D6); shuffle(al, r)
                for q in al:
                    if q in (d, OPP[d]) or not (face(s, d) and not face(s, q)): continue
                    t = next(((t, a) for t, a in ALL3(p, d, q) if vein_into(w, b, sc, p, t, a)), None)
                    if t:
                        n = vein_place(w, b, w.get(t[0]), *t); w.mark(t[0])
                        if w.set(t[0], n): break
            return True
        return False
    l = list(ds); shuffle(l, r)
    if grow(o, l): return True
    for d in l:
        m = [q for q in ds if q != OPP[d]]; shuffle(m, r)
        for _ in range(c.get('search_range', 10)):
            p = rel(o, d); s = w.get(p)
            if not aw(s) and blk(s) != blk(b): break
            if grow(p, m): return True
    return False
@feat
def sculk_patch(w, r, c, o):
    SC, V, WG, RP, IN = default('sculk'), default('sculk_vein'), tag('sculk_replaceable_world_gen'), tag('sculk_replaceable'), tag('sculk_growth_inhibitors')
    kindof = lambda s: 'sculk' if blk(s) == blk(SC) else 'vein' if blk(s) == blk(V) else ''
    fullc = lambda s: fl(s) & 2 != 0; faces = lambda s: [d for d in D6 if face(s, d)]; wsrc = lambda s: blk(s) in WATER and source(s)
    s = w.get(o)
    if not kindof(s) and not ((is_air(s) or wsrc(s)) and any(fullc(w.get(rel(o, d))) for d in D6)): return False
    def spread_all(s, p, types):
        n = 0; oth = blk(s) != blk(V)
        for a in D6:
            if not (oth or face(s, a)): continue
            for d in D6:
                if d in (a, OPP[a]) or not (oth or not face(s, d)): continue
                t = next((t for t in ALL3(p, a, d)[:types] if vein_into(w, V, True, p, *t)), None)
                if t: v = vein_place(w, V, w.get(t[0]), *t); w.mark(t[0]); n += w.set(t[0], v)
        return n
    def discharge(k, s, p):
        if k != 'vein' or blk(s) != blk(V): return
        for d in D6:
            if face(s, d) and blk(w.get(rel(p, d))) == blk(SC): s = setp(s, d, 'false')
        if not faces(s): s = default('water') if fluid(w.get(p)) != 'empty' else AIR
        w.set(p, s)
    def vein(k, p, s, fc):
        if not k:
            if fc is None: return spread_all(w.get(p), p, 1) > 0
            if fc:
                if not is_air(s) and not (fluid(s) == 'water' and source(s)): return False
                v = V; a = False
                for d in fc:
                    if attach(w.get(rel(p, d)), d): v = setp(v, d, 'true'); a = True
                if a: w.set(p, wlog(v, True) if fluid(s) != 'empty' else v)
                return a
        return spread_all(s, p, 3) > 0
    def place_sculk(p):
        s = w.get(p); l = list(D6); shuffle(l, r)
        for d in l:
            q = rel(p, d)
            if not face(s, d) or blk(w.get(q)) not in WG: continue
            w.set(q, SC); spread_all(SC, q, 3)
            for e in D6:
                v = rel(q, e)
                if e != OPP[d] and blk(w.get(v)) == blk(V): discharge('vein', w.get(v), v)
            return True
        return False
    def charge(k, p, ch, decay, sv):
        if not k: return ch if decay > 0 else 0
        if k == 'vein':
            if sv and place_sculk(p): return ch-1
            return math.floor(f32(ch*0.5)) if r.int(5) == 0 else ch
        if r.int(5): return ch
        d2 = float(sum((p[i]-o[i])**2 for i in range(3))); close = d2 < 1; up = off(p, 0, 1, 0)
        def can():
            n = 0
            if not is_air(w.get(up)) and not wsrc(w.get(up)): return False
            for y in range(3):
                for x in range(-4, 5):
                    for z in range(-4, 5): n += blk(w.get(off(p, x, y, z))) in IN
            return n < 3
        if not close and can():
            if r.int(50) < ch: g = setp(default('sculk_shrieker'), 'can_summon', 'true') if r.int(11) == 0 else default('sculk_sensor'); w.set(up, wlog(g, True) if fluid(w.get(up)) != 'empty' else g)
            return max(0, ch-50)
        if r.int(10): return ch
        if close: return ch-1
        t = f32(f32(math.sqrt(d2))-1); return ch-max(1, int(f32(f32(ch*min(1.0, f32(f32(t*t)/529)))*0.5)))
    free = lambda p, d: not sturdy(w.get(rel(p, d)), OPP[d])
    def move(p):
        l = [(x, y, z) for z in (-1, 0, 1) for y in (-1, 0, 1) for x in (-1, 0, 1) if (x == 0 or y == 0 or z == 0) and (x, y, z) != (0, 0, 0)]; shuffle(l, r); best = None
        for v in l:
            q = off(p, *v)
            if (o[0]-q[0])**2+(o[2]-q[2])**2 > 144: continue
            s = w.get(q)
            if not kindof(s): continue
            if sum(map(abs, v)) != 1:
                a = [('west', 'east')[v[0] > 0]]*(v[0] != 0)+[('down', 'up')[v[1] > 0]]*(v[1] != 0)+[('north', 'south')[v[2] > 0]]*(v[2] != 0)
                if not (free(p, a[0]) or free(p, a[1])): continue
            best = q
            if blk(s) == blk(V) and any(blk(w.get(rel(q, d))) in RP for d in faces(s)): break
        return best
    for rd in range(c['spread_rounds']+c['growth_rounds']):
        cur = []; sv = rd < c['spread_rounds']
        for _ in range(c['charge_count']):
            a = c['amount_per_charge']
            while a > 0:
                if len(cur) < 32: cur.append([o, min(a, 1000), 0, 1, None])
                a -= min(a, 1000)
        for _ in range(c['spread_attempts']):
            nxt = []
            for u in cur:
                if max(abs(u[0][i]-o[i]) for i in range(3)) > 1024: continue
                if u[2] > 0: u[2] -= 1; nxt.append(u); continue
                p = u[0]; s = w.get(p); k = kindof(s)
                if sv and vein(k, p, s, u[4]) and k != 'sculk': s = w.get(p); k = kindof(s)
                u[1] = charge(k, p, u[1], u[3], sv)
                if u[1] <= 0: discharge(k, s, p); continue
                q = move(p); discharge(k, s, p)
                if q is None: continue
                u[0] = q; s = w.get(q)
                if kindof(s): u[4] = faces(s)
                u[3] = max(0, u[3]-1) if not k else 1; u[2] = 1; nxt.append(u)
            cur = nxt
    return True
def tree_at(w, r, c, p, y):
    """the tree above the roots. One that is not in this file only moves the random on: the number of its draws follows
    from the next number the case recorded, less the draws of the roots, which are fixed"""
    try: return placed(c['feature'], w, r, p)
    except (NotImplementedError, KeyError):
        q = Rand(0); q.lo, q.hi = r.lo, r.hi; own = y*c['root_placement_attempts']*4 + c['hanging_root_placement_attempts']*6
        for n in range(own+8000):
            v = Rand(0); v.lo, v.hi = q.lo, q.hi
            if v.long() == w.want: break
            q.raw()
        else: return False
        if n < own:                 # refused: a block in its way, seen after the two draws of its height
            if n == 2: r.raw(); r.raw()
            return False
        for _ in range(n-own): r.raw()
        w.tree = p; return True
@feat
def root_system(w, r, c, o):
    if not is_air(w.get(o)): return False
    def room(p):
        for i in range(1, c['required_vertical_space_for_tree']+1):
            s = w.get(off(p, 0, i, 0))
            if not is_air(s) and not (i < c['allowed_vertical_water_for_tree'] and fluid(s) == 'water'): return False
        L, m = c['level_test_distance'], c['max_level_deviation']
        return not L or all(not is_air(w.get(off(rel(p, d, L), 0, -m, 0))) and is_air(w.get(off(rel(p, d, L), 0, m, 0))) for d in HOR)
    def tree():
        p = o
        for y in range(c['root_column_max_height']):
            p = off(p, 0, 1, 0)
            if w.height('WORLD_SURFACE', p[0], p[2]) < p[1]: return False
            if test(c['allowed_tree_position'], w, p) and room(p):
                b = w.get(off(p, 0, -1, 0))
                if fluid(b) == 'lava' or not solid_block(b): return False
                if tree_at(w, r, c, p, y):
                    R = c['root_radius']; rp = cached(c, 'root_replaceable', blocks_of)
                    for l in range(o[1], o[1]+y):
                        for _ in range(c['root_placement_attempts']):
                            x = r.int(R); x -= r.int(R); z = r.int(R); z -= r.int(R); q = (o[0]+x, l, o[2]+z)
                            if blk(w.get(q)) in rp: w.set(q, provide(c['root_state_provider'], w, r, q))
                    return True
        return False
    if tree():
        R, sp = c['hanging_root_radius'], c['hanging_roots_vertical_span']
        for _ in range(c['hanging_root_placement_attempts']):
            x = r.int(R); x -= r.int(R); y = r.int(sp); y -= r.int(sp); z = r.int(R); z -= r.int(R); q = off(o, x, y, z)
            if not is_air(w.get(q)): continue
            s = provide(c['hanging_root_state_provider'], w, r, q)
            if survives(w, s, q) and sturdy(w.get(off(q, 0, 1, 0)), 'down'): w.set(q, s)
    return True
# ---- nether ---------------------------------------------------------------------------------------------------------
@feat
def delta_feature(w, r, c, o):
    bl = one('bedrock', 'nether_bricks', 'nether_brick_fence', 'nether_brick_stairs', 'nether_wart', 'chest', 'spawner') | blocks_of(c['contents'] if isinstance(c['contents'], str) else c['contents']['id'])
    rim = r.double() < 0.9; sx = isample(c['rim_size'], r) if rim else 0; sz = isample(c['rim_size'], r) if rim else 0; rim = rim and sx and sz; rx = isample(c['size'], r); rz = isample(c['size'], r); a = False
    clear = lambda p: blk(w.get(p)) not in bl and all(is_air(w.get(rel(p, d))) == (d == 'up') for d in D6)
    for n in range(max(rx, rz)+1):
        for x in range(-min(rx, n), min(rx, n)+1):
            z = n-abs(x)
            if z > rz: continue
            for zz in ((z, -z) if z else (0,)):
                p = off(o, x, 0, zz)
                if not clear(p): continue
                if rim: w.set(p, state(c['rim'])); a = True
                q = off(p, sx, 0, sz)
                if clear(q): w.set(q, state(c['contents'])); a = True
    return a
@feat
def stepped_column_cluster(w, r, c, o):
    rep = lambda p: test(c['can_replace'], w, p); no = cached(c, 'cannot_place_on', blocks_of); man = lambda a, b: sum(abs(a[i]-b[i]) for i in range(3))
    def ok(p): b = w.get(off(p, 0, -1, 0)); return rep(p) and not is_air(b) and blk(b) not in no
    if not ok(o): return False
    H = isample(c['height'], r); R = min(H, isample(c['cluster_reach'], r)); a = False
    def surface(p, n):
        while p[1] > w.lo+1 and n > 0:
            n -= 1
            if ok(p): return p
            p = off(p, 0, -1, 0)
    def air(p, n):
        while p[1] <= w.lo+w.n-1 and n > 0:
            n -= 1; s = w.get(p)
            if blk(s) in no: return None
            if is_air(s): return p
            p = off(p, 0, 1, 0)
    for _ in range(isample(c['column_count'], r)):
        x = o[0]-R+r.int(2*R+1); r.int(1); p = (x, o[1], o[2]-R+r.int(2*R+1)); h = H-man(p, o)
        if h < 0: continue
        q = isample(c['column_reach'], r)
        for dz in range(-q, q+1):
            for dx in range(-q, q+1):
                e = off(p, dx, 0, dz); n = man(e, p); u = surface(e, n) if rep(e) else air(e, n)
                if u is None: continue
                for _ in range(h-n//2+1):
                    if rep(u): w.set(u, provide(c['block'], w, r, u)); a = True
                    elif not test(c['continue_through'], w, u): break
                    u = off(u, 0, 1, 0)
    return a
@feat
def projected_random_patchy_square(w, r, c, o):
    n = isample(c['size'], r); b = n*n+1
    for x in range(-n, n+1):
        for z in range(-n, n+1):
            if r.int(b) >= b-abs(x)*abs(z): continue
            p = off(o, x, 0, z); k = c['max_projection_height']
            while test(c['project_through'], w, off(p, 0, -1, 0)):
                p = off(p, 0, -1, 0); k -= 1
                if k <= 0: break
            s = provide(c['block'], w, r, p, True)
            if s is not None: w.set(p, s)
    return True
@feat
def netherrack_replace_blobs(w, r, c, o):
    t = blocks_of(c['target'] if isinstance(c['target'], str) else c['target']['id']); y = min(max(o[1], w.lo+1), w.lo+w.n-1); s = state(c['state']); a = False
    while y > w.lo+1 and blk(w.get((o[0], y, o[2]))) not in t: y -= 1
    if y <= w.lo+1: return False
    R = [isample(c['radius'], r) for _ in range(3)]
    for x in range(-R[0], R[0]+1):
        for yy in range(-R[1], R[1]+1):
            for z in range(-R[2], R[2]+1):
                p = (o[0]+x, y+yy, o[2]+z)
                if abs(x)+abs(yy)+abs(z) <= max(R) and blk(w.get(p)) in t: w.set(p, s); a = True
    return a
@feat
def huge_fungus(w, r, c, o):
    pl = c.get('planted', False); stem, hat, dec = state(c['stem_state']), state(c['hat_state']), state(c['decor_state']); air = lambda p: is_air(w.get(p)); vines = is_(hat, 'nether_wart_block')
    if blk(w.get(off(o, 0, -1, 0))) not in blocks_of(c['valid_base_block'] if isinstance(c['valid_base_block'], str) else c['valid_base_block']['id']): return False
    H = r.int(10)+4
    if r.int(12) == 0: H *= 2
    if not pl and o[1]+H+1 >= w.gen: return False
    huge = not pl and r.float() < f32(0.06); w.set(o, AIR)
    def clear(p):
        if pl and not air(off(p, 0, -1, 0)) and not air(p): w.set(p, AIR)
    R = int(huge)
    for x in range(-R, R+1):
        for z in range(-R, R+1):
            for y in range(H):
                p = off(o, x, y, z)
                if not (replaceable(w.get(p)) or test(c['replaceable_blocks'], w, p)): continue
                clear(p)
                if pl or not (huge and x and z) or r.float() < f32(0.1): w.set(p, stem)
    def hang(p):
        p = off(p, 0, -1, 0)
        if not air(p): return
        g = r.int(5)+1
        if r.int(7) == 0: g *= 2
        for h in range(g+1):
            if air(p):
                if h == g or not air(off(p, 0, -1, 0)): w.set(p, setp(default('weeping_vines'), 'age', str(r.int(3)+23))); break
                w.set(p, default('weeping_vines_plant'))
            p = off(p, 0, -1, 0)
    def block(p, a, b, v):
        if r.float() < f32(a): w.set(p, dec)
        elif r.float() < f32(b):
            w.set(p, hat)
            if r.float() < f32(v if vines else 0.0): hang(p)
    n = min(r.int(1+H//3)+5, H); st = H-n
    for y in range(st, H+1):
        rad = 2 if y < H-r.int(3) else 1
        if n > 8 and y < st+4: rad = 3
        rad += huge
        for x in range(-rad, rad+1):
            for z in range(-rad, rad+1):
                e = (abs(x) == rad)+(abs(z) == rad); p = off(o, x, y, z)
                if not replaceable(w.get(p)): continue
                clear(p)
                if y < st+3:
                    if e or y == H:
                        if blk(w.get(off(p, 0, -1, 0))) == blk(hat): w.set(p, hat)
                        elif r.float() < 0.15:
                            w.set(p, hat)
                            if vines and r.int(11) == 0: hang(p)
                elif not e and y != H: block(p, 0.1, 0.2, 0.1)
                elif e == 2: block(p, 0.01, 0.7, 0.083)
                else: block(p, 5.0e-4, 0.98, 0.07)
    return True
# ---- end ------------------------------------------------------------------------------------------------------------
@feat
def chorus_plant(w, r, c, o):
    sup = tag('supports_chorus_plant'); con = one('chorus_plant', 'chorus_flower'); air = lambda p: is_air(w.get(p))
    if not air(o) or blk(w.get(off(o, 0, -1, 0))) not in sup: return False
    def join(p):
        s = default('chorus_plant')
        for d in D6: b = blk(w.get(rel(p, d))); s = setp(s, d, 'true' if b in con or d == 'down' and b in sup else 'false')
        w.set(p, s)
    def grow(p, n):
        h = r.int(4)+1+(n == 0); br = False
        for i in range(1, h+1):
            q = off(p, 0, i, 0)
            if not all(air(rel(q, d)) for d in HOR): return
            join(q); join(off(q, 0, -1, 0))
        if n < 4:
            for _ in range(r.int(4)+(n == 0)):
                d = HOR[r.int(4)]; q = rel(off(p, 0, h, 0), d)
                if max(abs(q[0]-o[0]), abs(q[2]-o[2])) >= 8 or not (air(q) and air(off(q, 0, -1, 0)) and all(air(rel(q, e)) for e in HOR if e != OPP[d])): continue
                br = True; join(q); join(rel(q, OPP[d])); grow(q, n+1)
        if not br: w.set(off(p, 0, h, 0), setp(default('chorus_flower'), 'age', '5'))
    join(o); grow(o, 0); return True
@feat
def end_island(w, r, c, o):
    R = r.int(3)+4.0; y = 0
    while R > 0.5:
        for x in range(math.floor(-R), math.ceil(R)+1):
            for z in range(math.floor(-R), math.ceil(R)+1):
                if x*x+z*z <= (R+1)*(R+1): w.set(off(o, x, y, z), default('end_stone'))
        R -= r.int(2)+0.5; y -= 1
    return True
@feat
def end_platform(w, r, c, o):
    for x in range(-2, 3):
        for z in range(-2, 3):
            for y in range(-1, 3): w.set(off(o, x, y, z), AIR if y >= 0 else default('obsidian'))
    return True
@feat
def end_gateway(w, r, c, o):
    for x in range(-1, 2):
        for y in range(-2, 3):
            for z in range(-1, 2):
                n = (x == 0)+(z == 0); s = 'air' if y == 0 else 'bedrock' if (n == 2 if abs(y) == 2 else n) else 'air'; w.set(off(o, x, y, z), default('end_gateway' if (x, y, z) == (0, 0, 0) else s))
    if 'exit' in c and is_(w.get(o), 'end_gateway'): e = c['exit']; w.fx.append((6, *o, struct.unpack('<q', struct.pack('<ii', e[0], e[2]))[0], struct.unpack('<q', struct.pack('<iI', e[1], c.get('exact', False)))[0]))
    return True
@feat
def end_podium(w, r, c, o):
    for x in range(-4, 5):
        for y in range(-1, 33):
            for z in range(-4, 5):
                d = x*x+y*y+z*z; inn = d < 6.25
                if not inn and d >= 12.25: continue
                w.set(off(o, x, y, z), default(('bedrock' if inn else 'end_stone') if y < 0 else 'air' if y > 0 else 'bedrock' if not inn else 'end_portal' if c.get('active') else 'air'))
    for y in range(4): w.set(off(o, 0, y, 0), default('bedrock'))
    for d in HOR: w.set(rel(off(o, 0, 2, 0), d), setp(default('wall_torch'), 'facing', d))
    return True
@feat
def end_spike(w, r, c, o):
    assert not c.get('spikes'); g = Legacy(Legacy(w.seed & M64).long() & 65535); sz = list(range(10)); shuffle(sz, g)
    for i, s in enumerate(sz):
        an = 2.0*(-math.pi+(math.pi/10)*i); cx, cz = math.floor(42*jcos(an)), math.floor(42*jsin(an))
        if (cx >> 4, cz >> 4) != (o[0] >> 4, o[2] >> 4): continue
        R = 2+s//3; h = 76+s*3
        for x in range(-R, R+1):
            for z in range(-R, R+1):
                for y in range(w.lo, h+11):
                    if x*x+z*z <= R*R+1 and y < h: w.set((cx+x, y, cz+z), default('obsidian'))
                    elif y > 65: w.set((cx+x, y, cz+z), AIR)
        if s in (1, 2):
            for x in range(-2, 3):
                for z in range(-2, 3):
                    for y in range(4):
                        if abs(x) < 2 and abs(z) < 2 and y < 3: continue
                        xe, ze = abs(x) == 2 or y == 3, abs(z) == 2 or y == 3; b = default('iron_bars')
                        for d, v in (('north', xe and z != -2), ('south', xe and z != 2), ('west', ze and x != -2), ('east', ze and x != 2)): b = setp(b, d, 'true' if v else 'false')
                        w.set((cx+x, h+y, cz+z), b)
        a = f32(r.float()*360); w.fx.append((7, cx, h+1, cz, struct.unpack('<I', struct.pack('<f', a))[0], int(c.get('crystal_invulnerable', False)))); w.set((cx, h, cz), default('bedrock')); w.set((cx, h+1, cz), default('fire'))
    return True
# ---- features made of structure templates, read from the client jar of the player's install (no shape updates here) -------------
def nbt_all(d):
    o = 0
    def st():
        nonlocal o; n = struct.unpack_from('>H', d, o)[0]; o += 2+n; return d[o-n:o].decode()
    def num(f):
        nonlocal o; v = struct.unpack_from(f, d, o)[0]; o += struct.calcsize(f); return v
    def v(t):
        if t < 7: return num('>'+' bhiqfd'[t])
        if t in (7, 11, 12): return [num({7: '>b', 11: '>i', 12: '>q'}[t]) for _ in range(num('>i'))]
        if t == 8: return st()
        if t == 9: e = num('>b'); return [v(e) for _ in range(num('>i'))]
        q = {}
        while True:
            t = num('>b')
            if not t: return q
            k = st(); q[k] = v(t)
    num('>b'); st(); return v(10)
JAR = []; TPL = {}
def template_of(n):
    if n in TPL: return TPL[n]
    import zipfile, gzip, glob
    e = 'data/minecraft/structure/%s.nbt' % full(n)[10:]
    if not JAR:
        for j in sorted(glob.glob(os.path.expanduser('~/Library/Application Support/minecraft/versions/*26.4.1*/*.jar'))):
            z = zipfile.ZipFile(j)
            if e in z.namelist(): JAR.append(z); break
    d = JAR[0].read(e); t = nbt_all(gzip.decompress(d) if d[:2] == b'\x1f\x8b' else d); assert 'palette' in t and not t['entities']
    pal = [state(p) for p in t['palette']]; l = [(2 if 'nbt' in b else 0 if fl(pal[b['state']]) & 2 else 1, b['pos'][1], b['pos'][0], b['pos'][2], pal[b['state']]) for b in t['blocks']]
    TPL[n] = t['size'], sorted(l, key=lambda b: b[:4]); return TPL[n]
def turn(x, z, rot): return ((x, z), (-z, x), (-x, -z), (z, -x))[rot]
LOOTED = {blk(s) for s in json.load(open('build/pack/export/structure-blocks.json'))['loot_containers']}; SPIKES = tag('speleothems')
def pseed(p): v = i64(i32(p[0]*3129871) ^ p[2]*116129781 ^ p[1]); return i64(v*v*42317861 + v*11) >> 16
def reshape(w, s, p, d, n):
    """updateShape of the state s at p for its neighbour n in direction d, with the ticks it asks for"""
    b = name(s)[10:]; up = off(p, 0, 1, 0)
    if prop(s, 'waterlogged') == 'true': w.ftick(p, 5, False)
    if b in ('sand', 'red_sand', 'gravel', 'suspicious_sand', 'suspicious_gravel'): w.fx.append((1, *p, 2, 0))
    elif b in ('water', 'lava'):
        if source(s) or source(n): w.ftick(p, 5 if b == 'water' else 30 if w.dim != 1 else 10, b == 'lava')
        if d == 'down' and b == 'water' and source(s) and (blk(n) in tag('enables_bubble_column_drag_down') or blk(n) in tag('enables_bubble_column_push_up')): w.fx.append((1, *p, 20, 0))
    elif blk(s) in SPIKES:
        if d not in ('up', 'down'): return s
        tip = prop(s, 'vertical_direction'); base = OPP[tip]; at = lambda q, v: blk(q) in SPIKES and prop(q, 'vertical_direction') == v
        f, h = w.get(rel(p, tip)), w.get(rel(p, base)); th = prop(f, 'thickness') if blk(f) in SPIKES else None
        if d == base and not (sturdy(h, tip) or at(h, tip) and blk(h) == blk(s)): w.fx.append((1, *p, 2 if tip == 'down' else 1, 0)); return s
        if at(f, base) and blk(f) == blk(s): k = 'tip_merge' if prop(s, 'thickness') == 'tip_merge' or th == 'tip_merge' else 'tip'
        elif not at(f, tip): k = 'tip'
        elif th in ('tip', 'tip_merge'): k = 'frustum'
        else: k = 'middle' if at(h, tip) else 'base'
        return setp(s, 'thickness', k)
    elif b == 'potent_sulfur':
        u = w.get(off(p, 0, -1, 0)); q = fluid(u) == 'empty' or source(u)
        if fluid(w.get(up)) != 'water': k = 'dry'
        elif q and blk(u) in tag('causes_continuous_geyser_eruptions'): k = 'continuous'
        elif q and blk(u) in tag('causes_periodic_geyser_eruptions'): k = 'erupting' if prop(s, 'potent_sulfur_state') == 'erupting' else 'dormant'
        else: k = 'wet'
        return setp(s, 'potent_sulfur_state', k)
    elif b in ('grass_block', 'podzol', 'mycelium'):
        if d == 'up': return setp(s, 'snowy', 'true' if name(n)[10:] in ('snow', 'snow_block', 'powder_snow') else 'false')
    elif b not in PLAIN and not b.endswith(('_ore', '_slab', 'stone', 'sulfur', 'cinnabar')): raise NotImplementedError('shape of ' + b)
    return s
PLAIN = ('air', 'cave_air', 'void_air', 'stone', 'dirt', 'granite', 'diorite', 'andesite', 'tuff', 'deepslate', 'magma_block', 'coal_block', 'bone_block', 'clay', 'bedrock', 'netherrack')
def edges(w, put):
    """updateShapeAtEdge, then updateFromNeighbourShapes of every placed block"""
    a = set(put); lo = [min(p[i] for p in put) for i in range(3)]; hi = [max(p[i] for p in put) for i in range(3)]; R = [range(lo[i], hi[i]+1) for i in range(3)]
    def face(p, d):
        q = rel(p, d); s, n = w.get(p), w.get(q); t = reshape(w, s, p, d, n)
        if t != s: w.set(p, t)
        m = reshape(w, n, q, OPP[d], t)
        if m != n: w.set(q, m)
    for neg, pos, A, B, c, mk in (('north', 'south', R[0], R[1], 2, lambda a, b, c: (a, b, c)), ('down', 'up', R[2], R[0], 1, lambda a, b, c: (b, c, a)), ('west', 'east', R[1], R[2], 0, lambda a, b, c: (c, a, b))):
        for i in A:
            for j in B:
                last = False
                for k in range(lo[c], hi[c]+2):
                    here = mk(i, j, k) in a
                    if here and not last: face(mk(i, j, k), neg)
                    elif last and not here: face(mk(i, j, k-1), pos)
                    last = here
    for p in put:
        s = t = w.get(p)
        for d in ('west', 'east', 'north', 'south', 'down', 'up'): t = reshape(w, t, p, d, w.get(rel(p, d)))
        if t != s: w.set(p, t)
def stamp(w, r, t, p, rot, procs, box=None):
    r.int(1); out = []
    for c, y, x, z, s in t[1]:
        dx, dz = turn(x, z, rot); q = (p[0]+dx, p[1]+y, p[2]+dz); loot = False
        if box and not all(box[i] <= q[i] <= box[i+3] for i in range(3)): continue
        for a in procs:
            k = full(a['processor_type'])[10:]
            if k == 'block_rot':
                if not r.float() <= f32(a['integrity']): break
            elif k == 'protected_blocks':
                if blk(w.get(q)) in tag_(a['value'][1:]): break
            elif k == 'rule':
                for u in a['rules']:
                    assert full(u['input_predicate']['predicate_type'])[10:] == 'block_match' and full(u['location_predicate']['predicate_type'])[10:] == 'always_true'
                    if is_(s, u['input_predicate']['block']): s = state(u['output_state']); loot = 'block_entity_modifier' in u; break
            else: raise NotImplementedError(k)
        else: out.append((q, s, c == 2, loot))
    put = []
    for q, s, be, loot in out:
        if rot & 1 and prop(s, 'axis') in ('x', 'z'): s = setp(s, 'axis', 'z' if prop(s, 'axis') == 'x' else 'x')
        wet = fluid(w.get(q)); assert prop(s, 'facing') is None
        if be: w.set(q, default('barrier'))
        if not w.set(q, s): continue
        put.append(q)
        if be: w.fx.append((4, *q, r.long() if blk(s) in LOOTED else Legacy(pseed(q)).long() if loot else 0, 2 if loot else -1))
        if prop(s, 'waterlogged') is not None and not source(s) and wet == 'water': w.set(q, wlog(s, True)); w.ftick(q, 5, False)
    if put: edges(w, put)
    return True
@feat
def template(w, r, c, o):
    e = weighted(r, c['templates']); assert 'rotations' not in e; t = template_of(e['id']); rot = r.int(4); p = o
    for a, d in ((0, 'west'), (2, 'north')): p = rel(p, HOR[(HOR.index(d)+rot) % 4], t[0][a]//2)
    return stamp(w, r, t, p, rot, c.get('processors', {'processors': []})['processors'])
@feat
def fossil(w, r, c, o):
    rot = r.int(4); i = r.int(len(c['fossil_structures'])); a, b = template_of(c['fossil_structures'][i]), template_of(c['overlay_structures'][i]); cx, cz = o[0] >> 4 << 4, o[2] >> 4 << 4
    s = a[0]; sx, sz = (s[2], s[0]) if rot & 1 else (s[0], s[2]); lx, lz = o[0]-sx//2, o[2]-sz//2; low = min([o[1]]+[w.height('OCEAN_FLOOR_WG', lx+x, lz+z) for x in range(sx) for z in range(sz)])
    y = max(low-15-r.int(10), w.lo+10); p = (lx+(0, s[2]-1, s[0]-1, 0)[rot], y, lz+(0, 0, s[2]-1, s[0]-1)[rot])
    if sum(name(w.get((x, yy, z)))[10:] in ('air', 'cave_air', 'void_air', 'lava', 'water') for x in (lx, lx+sx-1) for yy in (y, y+s[1]-1) for z in (lz, lz+sz-1)) > c['max_empty_corners_allowed']: return False
    box = (cx-16, w.lo, cz-16, cx+31, w.lo+w.n-1, cz+31)
    for t, k in ((a, 'fossil_processors'), (b, 'overlay_processors')): stamp(w, r, t, p, rot, (res('processor_list', c[k]) if isinstance(c[k], str) else c[k])['processors'], box)
    return True
# ---- comparison -----------------------------------------------------------------------------------------------------
def ground(s):
    """rows whose nested plants belong to the core agent: only the ground is compared"""
    return 'water' if fluid(s) == 'water' else name(s) if name(s)[10:] in ('moss_block', 'pale_moss_block', 'clay') else None
def main():
    want = [a for a in sys.argv[1:] if a[0] != '-']; verbose = '-v' in sys.argv; names = C.tab(C.D+'own_names.bin', 64)
    sts = [text_state(t) if t != '' else 0 for t in C.tab(C.D+'own_states.bin', 128)]; agg = collections.OrderedDict(); bad = []; todo = collections.Counter()
    for r, b, e in C.recs(C.D+'out.bin', True):
        n = names[r['feature']]
        if want and not any(n == q or q[-1] == '*' and n.startswith(q[:-1]) for q in want): continue
        o = (r['x'], r['y'], r['z']); w = World(r['setup'], r['ws'], o, [(dx, dz, dy, sts[t]) for dx, dz, dy, t, _ in r['ed']]); rnd = Rand(r['seed'])
        a = agg.setdefault(n, collections.Counter())
        w.want = i64(r['next'])
        try: ok = feature(n, w, rnd, o)
        except (NotImplementedError, KeyError) as x: todo[n, type(x).__name__ + ' ' + str(x)] += 1; continue
        got = {(q[2], q[0], q[1]): q[3] for q in b}; mine = {p: s for p, s in w.o.items() if s != w.old(p)}; part = getattr(w, 'partial', False); see = (lambda k, d: ground(d.get(k, w.old(k)))) if part else (lambda k, d: d.get(k))
        if hasattr(w, 'tree'):      # its blocks and ticks belong to the core agent: compare the roots below it
            root = lambda d: {k: s for k, s in d.items() if k[1] < w.tree[1]-1 and name(s)[10:] in ('rooted_dirt', 'hanging_roots')}
            got, mine = root(got), root(mine); e = []; w.fx = []
        keys = got.keys() | mine.keys()
        if part: keys = {k for k in keys if see(k, got) or see(k, mine)}
        ne = [k for k in keys if see(k, got) != see(k, mine)]; fx = C.effects(e); mf = sorted(w.fx)
        nx = part or i64(r['next']) == rnd.long(); fe = part or sorted(set(fx)) == sorted(set(mf)); rs = part or (r['result'] == 1) == bool(ok)
        a.update(cases=1, equal=len(keys)-len(ne), unequal=len(ne), bad=bool(ne or not (nx and fe and rs)), random=not nx, effects=not fe, result=not rs, changed=bool(got), ground=bool(part))
        if ne or not (nx and fe and rs): bad.append((n, r['seed'], r['setup'], o, len(ne), 'next' if not nx else '', 'fx' if not fe else '', 'result' if not rs else '', [(k, name(got.get(k, w.old(k)))[10:], name(mine.get(k, w.old(k)))[10:]) for k in sorted(ne)[:3]], sorted(set(fx) ^ set(mf))[:3] if not fe else ''))
    for n, a in agg.items():
        if a['cases']: print('%-28s cases %d (%d change blocks), bad %d; blocks equal %d, unequal %d; wrong next %d, effects %d, result %d%s' % (n, *(a[k] for k in 'cases changed bad equal unequal random effects result'.split()), '  (%d ground only)' % a['ground'] if a['ground'] else ''))
    print('total', dict(sum(agg.values(), collections.Counter()))); print('not in the model:', dict(todo)); print(*bad[:40 if verbose else 12], sep='\n')
if __name__ == '__main__': main()
