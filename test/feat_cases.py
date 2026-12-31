#!/usr/bin/env python3
"""Cases for test/t_feat_cases.s and the comparison of what it wrote (docs/oracle/features2.md).
  feat_cases.py make [per]   build/t_feat/setups.bin, and own cases without expected blocks (own_*.bin)
  feat_cases.py show         what the features did with the own cases
  feat_cases.py cmp          build/fixtures2/f2_cases.bin against build/t_feat/out.bin
"""
import struct, sys, collections, os
D = 'build/t_feat/'
AIR = 'minecraft:air'
def bc(x, z): return ((x >> 2) + (z >> 3)) & 3, ((x >> 3) + (z >> 2)) & 3
def runs(s, b, c):
    """[(first y, last y, state)] in order, later ones win"""
    if s == 14: return runs(1, b, c) + [(69+b, 69+b, 'packed_ice')]
    if s in (15, 16): return [(l, h, {15: 'sulfur', 16: 'packed_ice'}[s] if t == 'stone' else t) for l, h, t in runs(4, b, c)]
    if s in (0, 1):
        r = [(-64, -64, 'bedrock'), (-63, -1, 'deepslate[axis=y]'), (0, 65+b, 'stone'), (66+b, 68+b, 'dirt'), (69+b, 69+b, 'grass_block')]
        if s == 1: r += [(50, 68+b, 'packed_ice'), (69+b, 69+b, 'snow_block')]
        return r
    if s in (2, 3):
        return [(-64, -64, 'bedrock'), (-63, 38+b, 'stone'), (39+b, 39+b, 'gravel' if s == 2 else 'sand'), (40+b, 62, 'water')]
    if s in (4, 5, 6, 7):
        r = [(-64, -64, 'bedrock'), (-63, -1, 'deepslate[axis=y]'), (0, 100, 'stone')]
        if s in (4, 5): r += [(20+b, 34+c, 'air')]
        if s == 5: r += [(20+b, 24, 'water')]
        if s == 6: r += [(-40+b, -26+c, 'air')]
        return r
    if s in (8, 9, 10, 11):
        r = [(0, 0, 'bedrock'), (1, 30, 'lava'), (31, 39+b, 'netherrack' if s != 11 else 'blackstone'), (71+c, 126, 'netherrack'), (127, 127, 'bedrock')]
        if s == 9: r += [(39+b, 39+b, 'crimson_nylium')]
        if s == 10: r += [(39+b, 39+b, 'warped_nylium')]
        if s == 11 and b == 0: r += [(39, 39, 'lava')]
        return r
    if s == 12: return [(40, 59+b, 'end_stone')]
    return []
SETUPS = [(0,'plains'),(0,'ice_spikes'),(0,'frozen_ocean'),(0,'warm_ocean'),(0,'dripstone_caves'),(0,'lush_caves'),(0,'deep_dark'),(0,'plains'),
          (1,'crimson_forest'),(1,'crimson_forest'),(1,'warped_forest'),(1,'basalt_deltas'),(2,'end_highlands'),(2,'small_end_islands'),
          (0,'ice_spikes'),(0,'dripstone_caves'),(0,'ice_spikes')]
def yof(s, x, z, what):
    b, c = bc(x, z)
    if not isinstance(what, str): return what
    if what == 'top': return {0: 70+b, 1: 70+b, 14: 70+b, 2: 40+b, 3: 40+b, 12: 60+b}[s]
    if what == 'floor': return {4: 20+b, 5: 20+b, 6: -40+b, 8: 40+b, 9: 40+b, 10: 40+b, 11: 40+b}[s]
    if what == 'roof': return {4: 34+c, 5: 34+c, 6: -26+c, 8: 70+c, 9: 70+c, 10: 70+c, 11: 70+c}[s]
tunnel = [(dx, dy, dz, 'air') for dz in range(8) for dy in range(3) for dx in (-1, 0, 1)]
pocket = [(dx, dy, dz, 'air') for dz in range(-2, 3) for dy in (-2, -1, 0) for dx in range(-2, 3)]      # the origin touches the roof
ROWS = [
 ('blue_ice', 2, 58, [(0,-1,0,'packed_ice'), (1,0,0,'packed_ice')]),
 ('forest_rock pile_hay pile_ice pile_melon pile_pumpkin pile_snow', 0, 'top', []),
 ('bamboo_no_podzol bamboo_some_podzol', 0, 'top', []),
 ('huge_brown_mushroom huge_red_mushroom', 0, 'top', [(0,-1,0,'mycelium')]),
 ('ice_spike', 1, 'top', []), ('ice_crevasse', 14, 'top', []), ('iceberg_packed iceberg_blue', 2, 63, []),
 ('lake_lava sulfur_pool', 0, 'top', []), ('lake_lava sulfur_pool', 4, 'floor', []),
 ('warm_ocean_vegetation', 3, 'top', []), ('vines', 7, 60, [(0,0,0,'air'), (0,1,0,'air')]),
 ('bonus_chest void_start_platform desert_well sulfur_spring', 0, 'top', []),
 ('pointed_dripstone dripstone_cluster large_dripstone large_icicle', 4, 27, []), ('sulfur_spike sulfur_spike_cluster', 15, 27, []), ('icicle_cluster', 16, 27, []),
 ('glow_lichen sculk_vein', 4, 'floor', []), ('glow_lichen sculk_vein', 4, 'roof', []),
 ('sculk_patch_deep_dark sculk_patch_ancient_city', 6, 'floor', []),
 ('moss_patch moss_patch_bonemeal pale_moss_patch pale_moss_patch_bonemeal clay_with_dripleaves clay_pool_with_dripleaves', 4, 'floor', []),
 ('moss_patch_ceiling', 4, 'roof', []), ('underwater_magma', 5, 24, []), ('rooted_azalea_tree rooted_sulfur_spring', 4, 'roof', []),
 ('amethyst_geode', 7, 30, []), ('monster_room', 4, 'floor', []), ('monster_room', 7, 30, tunnel), ('fossil_coal fossil_diamonds', 7, 40, []),
 ('crimson_fungus crimson_fungus_planted', 9, 'floor', []), ('warped_fungus warped_fungus_planted', 10, 'floor', []),
 ('delta small_basalt_columns large_basalt_columns', 11, 'floor', []), ('basalt_blobs blackstone_blobs', 8, 60, []), ('basalt_pillar', 8, 'roof', []),
 ('glowstone_extra', 8, 'roof', [(0,0,0,'glowstone')]), ('weeping_vines', 8, 'roof', []), ('chorus_plant', 12, 'top', []), ('end_island', 13, 75, []),
 ('end_gateway_delayed end_gateway_return end_platform end_podium_active end_podium_inactive', 12, 'top', []), ('end_spike', 12, 'top', []),
 ('rooted_azalea_tree', 0, 50, pocket),
]
def full(s): return s if s.startswith('minecraft:') else 'minecraft:' + s
def make(per):
    os.makedirs(D, exist_ok=True)
    st = {AIR: 0}
    def sid(n): return st.setdefault(full(n), len(st))
    out = b''
    for s, (dim, biome) in enumerate(SETUPS):
        lo, n = (-64, 384) if dim == 0 else (0, 256)
        out += full(biome).encode().ljust(64, b'\0') + struct.pack('<II', dim, 0)
        for b in range(4):
            for c in range(4):
                col = [0]*384
                for a, e, t in runs(s, b, c):
                    for y in range(a, e+1): col[y-lo] = sid(t)
                out += struct.pack('<384H', *col)
    with open(D+'setups.bin', 'wb') as f:
        f.write(b''.join(k.encode().ljust(128, b'\0') for k in list(st)).ljust(64*128, b'\0') + out)
    st, names, cases = {AIR: 0}, [], b''
    for row, (fs, s, y, ed) in enumerate(ROWS):
        for f in fs.split():
            names.append(f)
            for seed in range(1, per+1):
                x = 8 + 16*(seed % 5) - 32 + seed % 7
                z = 3 + 16*(seed % 3) - 16 + seed % 11
                ws = [0, 1, 1234, -99][seed % 4] if f in ('amethyst_geode', 'end_spike') else 1234
                if f == 'end_spike':        # every chunk of the ring in turn
                    import math
                    a = 2*(-math.pi + math.pi/10*(seed % 10)); x, z = math.floor(42*math.cos(a)), math.floor(42*math.sin(a))
                yy = yof(s, x, z, y)
                cases += struct.pack('<qqqHHiiiIIII6I', seed, ws, 0, len(names)-1, s, x, yy, z, 9, 0, 0, len(ed), 0,0,0,0,0,0)
                for dx, dy, dz, t in ed: cases += struct.pack('<bbhHH', dx, dz, dy, sid(t), 0)
    open(D+'own_names.bin', 'wb').write(b''.join(n.encode().ljust(64, b'\0') for n in names))
    open(D+'own_states.bin', 'wb').write(b''.join(k.encode().ljust(128, b'\0') for k in st))
    open(D+'own_cases.bin', 'wb').write(cases)
    print(len(names), 'rows,', len(cases), 'bytes')
def recs(path, raw=False):
    """yields header dict, blocks [(y,z,x,state)], effects"""
    d = open(path, 'rb').read(); o = 0
    while o < len(d):
        h = struct.unpack_from('<qqqHHiiiIIII6I', d, o); o += 80
        r = dict(zip('seed ws next feature setup x y z result blocks effects edits'.split(), h)); r['ticks'] = h[12]  # ns
        r['ed'] = [struct.unpack_from('<bbhHH', d, o+8*i) for i in range(r['edits'])]; o += 8*r['edits']
        b = []
        for i in range(r['blocks']):
            x, y, s, z = struct.unpack_from('<ihHi', d, o); o += 12; b.append((y, z, x, s))
        e = []
        for i in range(r['effects']):
            if raw:
                k, n, x, y, z, a = struct.unpack_from('<IIiiiI', d, o); o += 24
                e.append((k, x, y, z, a, d[o:o+n])); o += (n+7) & ~7
            else:
                k, _, x, y, z, a, bb = struct.unpack_from('<HHiiiqq', d, o); o += 32; e.append((k, x, y, z, a, bb))
        yield r, b, e
def tab(path, n):
    d = open(path, 'rb').read(); return [d[i:i+n].split(b'\0')[0].decode() for i in range(0, len(d), n)]
def nbt(d, o=0):
    """the entries of a compound"""
    def s(o): n = struct.unpack_from('>H', d, o)[0]; return d[o+2:o+2+n].decode(), o+2+n
    def v(t, o):
        if t in (1,2,3,4,5,6):
            f = '>'+' bhiqfd'[t]; return struct.unpack_from(f, d, o)[0], o+struct.calcsize(f)
        if t == 8: return s(o)
        if t == 9:
            t2, n = struct.unpack_from('>bi', d, o); o += 5; r = []
            for _ in range(n): x, o = v(t2, o); r.append(x)
            return r, o
        if t == 10: return nbt(d, o)
        if t == 11:
            n = struct.unpack_from('>i', d, o)[0]; return list(struct.unpack_from('>%di' % n, d, o+4)), o+4+4*n
        raise ValueError(t)
    r = {}
    while d[o]:
        t = d[o]; k, o = s(o+1); r[k], o = v(t, o)
    return r, o+1
def effects(e):
    """the raw effects of out.bin as the fixture's"""
    r = []
    for k, x, y, z, a, d in e:
        if k in (1, 3): r.append((k, x, y, z, a if k == 1 else 0, 0))
        elif k == 2: r.append((2, x, y, z, a >> 8, (a & 255) - 1))
        else:
            n, end = nbt(d); assert end == len(d), 'NBT length'
            i = n['id']
            if 'LootTable' in n:
                t = {'minecraft:chests/simple_dungeon': 0, 'minecraft:chests/spawn_bonus_chest': 1, 'minecraft:archaeology/desert_well': 2}
                r.append((4, x, y, z, n['LootTableSeed'], t.get(n['LootTable'], -1)))
            elif i == 'minecraft:mob_spawner':
                r.append((5, x, y, z, ['minecraft:skeleton', 'minecraft:zombie', 'minecraft:spider'].index(n['SpawnData']['entity']['id']), 0))
            elif i == 'minecraft:end_gateway':
                ex, ey, ez = n['exit_portal']; r.append((6, x, y, z, struct.unpack('<q', struct.pack('<ii', ex, ez))[0], struct.unpack('<q', struct.pack('<iI', ey, n.get('ExactTeleport', 0)))[0]))
            elif i == 'minecraft:end_crystal':
                r.append((7, x, y, z, struct.unpack('<I', struct.pack('<f', n['Rotation'][0]))[0], n['Invulnerable']))
            else: r.append((9, x, y, z, 0, 0))
    return sorted(r)
def norm(l):
    """comparable effects: repeated ticks and marks count once, a gateway without an exit is none, other block entities by place"""
    return sorted({(9, *q[1:4], 0, 0) if q[0] == 9 else q for q in l if not (q[0] == 6 and q[4:] == (-1, -1))})
def show():
    names = tab(D+'own_names.bin', 64); ids = tab(D+'ids.bin', 128)
    agg = collections.OrderedDict()
    for r, b, e in recs(D+'out.bin', True):
        a = agg.setdefault(r['feature'], [0, 0, 0, 0, collections.Counter(), collections.Counter(), 0]); fx = effects(e)
        a[0] += 1; a[1] += r['result'] == 1; a[2] += r['result'] == 2; a[3] += len(b) > 0
        for q in b: a[4][ids[q[3]].replace('minecraft:', '')] += 1
        for q in fx: a[5][q[0]] += 1
        a[6] = max(a[6], r['ticks'])
    for f, a in agg.items():
        print('%-26s cases %d true %d stopped %d changed %d  max %d us  %s %s' % (names[f], a[0], a[1], a[2], a[3], a[6]//1000, dict(a[4].most_common(7)), dict(a[5])))
def cmp():
    F = os.environ.get('F2', 'build/fixtures2/f2_')
    names = [n.replace('minecraft:', '') for n in tab(F+'names.bin', 64)]; m = dict(enumerate(struct.unpack('<%dI' % (os.path.getsize(D+'map.bin')//4), open(D+'map.bin', 'rb').read())))
    agg = collections.OrderedDict(); bad = []; pairs = collections.Counter(); ids = tab(D+'ids.bin', 128)
    for (r, b, e), (o, ob, oe) in zip(recs(F+'cases.bin'), recs(D+'out.bin', True)):
        assert all(r[k] == o[k] for k in 'seed ws feature setup x y z'.split()), 'out.bin is from other cases: run t_feat_cases without an argument'
        a = agg.setdefault(names[r['feature']], collections.Counter())
        want = {q[:3]: m[q[3]] for q in b}; got = {q[:3]: q[3] for q in ob}
        ne = sum(want.get(k) != got.get(k) for k in want.keys() | got.keys()); eq = sum(got.get(k) == v for k, v in want.items())
        fe = norm(e) == norm(effects(oe)); nx = r['next'] == o['next']; rs = r['result'] == o['result']
        nm = lambda s: None if s is None else ids[s].replace('minecraft:', '')
        pairs.update((names[r['feature']], nm(want.get(k)), nm(got.get(k))) for k in want.keys() | got.keys() if want.get(k) != got.get(k))
        a.update(cases=1, equal=eq, unequal=ne, bad=bool(ne or not (fe and nx and rs)), random=not nx, effects=not fe, result=not rs)
        if ne or not (fe and nx and rs): bad.append((names[r['feature']], r['seed'], r['setup'], (r['x'], r['y'], r['z']), ne, nx, fe, rs))
    for f, a in agg.items(): print('%-26s cases %d, bad %d; blocks equal %d, unequal %d; wrong next %d, effects %d, result %d' % (f, *(a[k] for k in 'cases bad equal unequal random effects result'.split())))
    print('total', sum(agg.values(), collections.Counter())); print(*bad[:20], sep='\n'); print('most common differences (feature, Horizon, ours):', *pairs.most_common(20), sep='\n')
if __name__ == '__main__':
    a = sys.argv[1]
    make(int(sys.argv[2]) if len(sys.argv) > 2 else 24) if a == 'make' else show() if a == 'show' else cmp()
