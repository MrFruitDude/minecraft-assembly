# The other side of t_foreign.s: foreign_check.py make|check FOLDER. FOLDER/before is the world as Horizon left it, FOLDER/w the one the
# test loads and saves. Nothing of the original world is written to.
import glob, gzip, os, shutil, struct, sys, zlib
from nbtfile import read, write
step, out = sys.argv[1:]
SRC = os.environ.get('FOREIGN_WORLD', 'build/bench/horizon-src/.local/perf-bench/horizon/saves/PerfBench')
D = int(os.environ.get('FOREIGN_DIM', '0'))          # 1 the Nether, 2 the End
DIM = '/dimensions/minecraft/%s/region/' % ('overworld', 'the_nether', 'the_end')[D]
NAME = 'minecraft:' + DIM.split('/')[3]
LO, HI = ((-4, 20), (0, 16), (0, 16))[D]             # its sections
REG = os.environ.get('FOREIGN_REGIONS', '0.1').split()
FULL = 'minecraft:full'

def chunks(folder, r, part=None):
    b = open(folder + DIM + 'r.%s.mca' % r, 'rb').read(); rx, rz = map(int, r.split('.'))
    for i in range(1024):
        o, = struct.unpack_from('>I', b, 4 * i)
        if not o or part is not None and i % 4 != part: continue
        p = (o >> 8) * 4096; n, kind = struct.unpack_from('>IB', b, p); d = b[p+5:p+4+n]
        if kind & 128: d = open(folder + DIM + 'c.%d.%d.mcc' % (rx * 32 + i % 32, rz * 32 + i // 32), 'rb').read()
        yield i, kind, read({1: gzip.decompress, 2: zlib.decompress, 3: bytes}[kind & 127](d))

if step == 'make':
    if not all(os.path.exists(SRC + DIM + 'r.%s.mca' % r) for r in REG): sys.exit(1)
    shutil.rmtree(out, ignore_errors=True)
    for d in ('before', 'w'):
        os.makedirs(out + '/' + d + DIM)
        shutil.copy(SRC + '/level.dat', out + '/' + d)
        for f in ('players', 'data'): shutil.copytree(SRC + '/' + f, out + '/' + d + '/' + f)
        for r in REG:
            shutil.copy(SRC + DIM + 'r.%s.mca' % r, out + '/' + d + DIM)
            for c in glob.glob(SRC + DIM + '*.mcc'): shutil.copy(c, out + '/' + d + DIM)
    if D:                                            # the player is there
        for d in ('before', 'w'):
            for f in glob.glob(out + '/' + d + '/players/data/*.dat'):
                p = read(gzip.open(f).read()); p['Dimension'] = ('s', NAME); p['Pos'] = ('L', [('d', 8.5), ('d', 70.0), ('d', 8.5)]); open(f, 'wb').write(gzip.compress(write(p)))
    # Horizon's own test worlds have none of these: entries of a mod, a chest without its block entity, sections beyond our height
    MARK = ('C', {'who': ('s', 'a mod'), 'n': ('J', [1, -2])}); done = 0
    r = REG[0]; b = bytearray(open(out + '/before' + DIM + 'r.%s.mca' % r, 'rb').read())
    for i, kind, c in list(chunks(out + '/before', r)):
        if c['status'][1] != FULL or done == 12: continue
        chest = [e for e in c['block_entities'][1] if e[1]['id'][1] == 'minecraft:chest']
        if not chest and done > 6: continue
        if chest: c['block_entities'][1].remove(chest[0])
        c['somemod:data'] = MARK; c['sections'][1][3][1]['somemod:data'] = MARK
        far = ('C', dict(c['sections'][1][2][1])); far[1]['Y'] = ('b', 25); c['sections'][1].append(far)
        c['sections'][1].append(('C', {'Y': ('b', -5), 'SkyLight': ('B', bytes(2048))}))
        if D: far = ('C', dict(far[1])); far[1]['Y'] = ('b', -2); c['sections'][1].insert(0, far)      # in our store, but not in the dimension
        c['blending_data'] = MARK; z = zlib.compress(write(c), 5); o = len(b) // 4096
        b += struct.pack('>IB', len(z) + 1, 2) + z; b += bytes(-len(b) % 4096)
        struct.pack_into('>I', b, 4 * i, o << 8 | (len(z) + 5 + 4095) // 4096); done += 1
    # Records in files of their own (.mcc): three too long for the region, each in another compression, one that has room in it now, and
    # one that Python packs tighter than we do, so that it outgrows the region.
    import random; rnd = random.Random(5); noise = rnd.randbytes(1 << 20)
    text = bytes(rnd.choices(b'aaaaaacgt', k=4800000))
    todo = ['zlib', 'gzip', 'raw', 'short', 'grows']; pack = {'gzip': gzip.compress, 'raw': bytes}
    rx, rz = map(int, r.split('.'))
    for i, kind, c in list(chunks(out + '/before', r)):
        if c['status'][1] != FULL or 'somemod:data' in c or not todo: continue
        what = todo.pop(0)
        if what == 'grows':
            lo, hi = 4400000, len(text)
            while hi - lo > 5000:
                mid = (lo + hi) // 2; c['somemod:data'] = ('B', text[:mid]); z = zlib.compress(write(c), 9)
                lo, hi = (mid, hi) if len(z) < 255 * 4096 - 5 else (lo, mid)
            c['somemod:data'] = ('B', text[:lo])
        elif what != 'short': c['somemod:data'] = ('B', noise + noise[:9999])
        z = pack.get(what, lambda x: zlib.compress(x, 9))(write(c)); id = {'gzip': 1, 'raw': 3}.get(what, 2); o = len(b) // 4096
        if what != 'grows':
            for d in ('before', 'w'): open(out + '/' + d + DIM + 'c.%d.%d.mcc' % (rx * 32 + i % 32, rz * 32 + i // 32), 'wb').write(z)
            z = b''; id |= 128
        b += struct.pack('>IB', len(z) + 1, id) + z; b += bytes(-len(b) % 4096); struct.pack_into('>I', b, 4 * i, o << 8 | (len(z) + 5 + 4095) // 4096)
        open(out + '/mcc_' + what, 'w').write('c.%d.%d.mcc' % (rx * 32 + i % 32, rz * 32 + i // 32))
    assert not todo
    for d in ('before', 'w'): open(out + '/' + d + DIM + 'r.%s.mca' % r, 'wb').write(b)
    with open(out + '/list', 'wb') as f:
        for r in REG:
            f.write(struct.pack('<2i', *map(int, r.split('.'))))
            at = struct.unpack('>1024I', open(out + '/w' + DIM + 'r.%s.mca' % r, 'rb').read(4096))
            for z in range(32): f.write(struct.pack('<I', sum((at[z * 32 + x] != 0) << x for x in range(32))))
        f.write(struct.pack('<2i', 0x7fffffff, 0))
    sys.exit()

import numpy as np
from collections import Counter
OURS = {'DataVersion', 'xPos', 'zPos', 'yPos', 'status', 'isLightOn', 'sections', 'block_entities', 'Heightmaps', 'block_ticks', 'fluid_ticks', 'entities'}
bad = Counter(); seen = Counter(); first = {}
def want(ok, what, where):
    seen[what] += 1
    if not ok: bad[what] += 1; first.setdefault(what, where)
def cells(q, floor):                       # palette and 4096 indices
    pal = q['palette'][1]
    if len(pal) == 1: return pal, np.zeros(4096, int)
    bits = max(floor, (len(pal) - 1).bit_length()); per = 64 // bits
    d = np.array(q['data'][1], dtype=np.int64).astype(np.uint64); assert len(d) == -(-4096 // per), len(d)
    return pal, ((d[:, None] >> (np.arange(per, dtype=np.uint64) * np.uint64(bits))) & np.uint64((1 << bits) - 1)).astype(int).ravel()[:4096]
def state(e):
    if e[0] == 'C' and '' in e[1]: e = e[1]['']      # a list of mixed types
    return (e[1], None) if e[0] == 's' else (e[1]['id'][1], {k: v[1] for k, v in e[1].get('properties', ('C', {}))[1].items()})
def like(a, b): return a[0] == b[0] and (a[1] is None or all(b[1].get(k) == v for k, v in a[1].items()))
def blocks(a, b):
    pa, ia = cells(a, 4); pb, ib = cells(b, 4); pa = list(map(state, pa)); pb = list(map(state, pb))
    return all(like(pa[k // 5000], pb[k % 5000]) for k in np.unique(ia * 5000 + ib))
where = lambda e: tuple(e[1][k][1] for k in 'xyz')
I = np.arange(98304)
def biomes(d, r, k):                       # what _save_biome said, against the file it was read from
    rec = np.memmap(out + '/bio_' + d, dtype=np.dtype([('at', '<i4', 2), ('id', 'u1', 98304)]), mode='r')
    rx, rz = map(int, r.split('.')); told = {(z & 31) * 32 + (x & 31): n for n, (x, z) in enumerate(rec['at'].tolist()) if (x >> 5, z >> 5) == (rx, rz)}
    for i, kind, c in chunks(out + '/' + d, r, k):
        if c['status'][1] != FULL: fresh.add((r, i))        # the test puts one of its own there
        elif i in told: seen['(chunks with their biomes, %s)' % d] += 1
        else: continue
        if (r, i) in fresh and d == 'before': continue
        ids = rec['id'][told[i]].astype(int)
        for q in c['sections'][1]:
            y = q[1]['Y'][1] + 4
            if not LO <= y - 4 < HI: continue
            pal, ix = cells(q[1]['biomes'][1], 1); pal = [state(e)[0] for e in pal]
            for u in np.unique(ids[y * 4096:][:4096] * 5000 + ix).tolist(): names.add((u // 5000, pal[u % 5000]))
        if (r, i) in fresh:
            want((ids == (((I & 4095) * 0x9e37) >> 9) % ((I >> 12) + 1) + (i & 3))[(LO + 4) * 4096:(HI + 4) * 4096].all(), "the generator's biomes of a new chunk", (r, i))
names = set(); fresh = set()
def part(job):
  r, k = job
  if 1:
    new = {i: (kind, c) for i, kind, c in chunks(out + '/w', r, k)}
    for d in ('before', 'w'): biomes(d, r, k)
    for i, kind, a in chunks(out + '/before', r, k):
        b = new[i][1]; at = (r, i)
        want(b['status'] == ('s', FULL) and 'horizon_asm:biomes' not in b and 'Heightmaps' not in b and 'isLightOn' not in b, 'no stale keys', at)
        if a['status'][1] != FULL:
            want(b['structures'] == a['structures'], 'structures of an unfinished chunk', at); continue
        want(b['yPos'] == ('i', LO) == a['yPos'], 'the lowest section', at)
        for c in (a, b):                       # lists without a mark say the same as none: postgen.s writes them only with marks
            if 'PostProcessing' in c and not any(q[1] for q in c['PostProcessing'][1]): del c['PostProcessing']
        want({k: v for k, v in a.items() if k not in OURS} == {k: v for k, v in b.items() if k not in OURS}, 'chunk entries', at)
        if a['structures'][1]['starts'][1]: seen['(structure starts)'] += 1
        A = {q[1]['Y'][1]: q[1] for q in a['sections'][1]}; B = {q[1]['Y'][1]: q[1] for q in b['sections'][1]}
        want(set(B) == set(y for y in A if 'block_states' in A[y]) and len(B) == len(b['sections'][1]), 'which sections', at)
        for y, q in A.items():
            if y not in B: continue
            light = {'SkyLight', 'BlockLight'} if LO <= y < HI else set()
            want({k: v for k, v in q.items() if k not in light | {'block_states'}} == {k: v for k, v in B[y].items() if k != 'block_states'}, 'biomes and section entries', at + (y,))
            if len(q['biomes'][1]['palette'][1]) > 1: seen['(sections of several biomes)'] += 1
            want(blocks(q['block_states'][1], B[y]['block_states'][1]), 'blocks', at + (y,))
        for e in list(a['block_entities'][1]):  # the Horizon world has skulls where a piston has moved since: nobody keeps those
            x, y, z = where(e); pal, ix = cells(A[y >> 4]['block_states'][1], 4)
            if state(pal[ix[(y & 15) << 8 | (z & 15) << 4 | x & 15]])[0] == 'minecraft:piston_head': a['block_entities'][1].remove(e); seen['(entities without their block)'] += 1
        E = {where(e): e for e in a['block_entities'][1]}; F = {where(e): e for e in b.get('block_entities', (0, []))[1]}
        want(all(F.get(p) == e for p, e in E.items()), 'block entities', at)
        for p, e in E.items():
            if F.get(p) != e: first.setdefault('entity', (e, F.get(p)))
            if 'LootTable' in e[1]: seen['(loot tables)'] += 1
        for p in set(F) - set(E): seen['(new) ' + F[p][1]['id'][1]] += 1
        for k in ('block_ticks', 'fluid_ticks'):
            # Horizon calls every fluid tick by the source's name. Minecraft runs one only if the name fits the block: ours does.
            for t in a[k][1] if k == 'fluid_ticks' else ():
                x, y, z = where(t); q = next(q for q in a['sections'][1] if q[1]['Y'][1] == y >> 4); pal, ix = cells(q[1]['block_states'][1], 4)
                name, props = state(pal[ix[(y & 15) << 8 | (z & 15) << 4 | x & 15]])[:2]
                if name == t[1]['i'][1] and (props or {}).get('level', '0') != '0': t[1]['i'] = ('s', name.replace(':', ':flowing_')); seen['(ticks of flowing fluids)'] += 1
            s = lambda c: sorted(repr(sorted(t[1].items())) for t in c.get(k, (0, []))[1]); seen['(ticks)'] += len(a[k][1])
            want(s(a) == s(b), k, at)
            if s(a) != s(b): first.setdefault('tick', (len(s(a)), len(s(b)), [x for x in s(a) if x not in s(b)][:2], [x for x in s(b) if x not in s(a)][:2]))
  return seen, bad, first, names
if __name__ == '__main__':
    import multiprocessing
    with multiprocessing.get_context('fork').Pool(4) as pool: parts = pool.map(part, [(r, k) for r in REG for k in range(4)])
    for a, b, c, n in parts: seen += a; bad += b; first = {**c, **first}; names |= n
want(len(names) == len({i for i, n in names}) == len({n for i, n in names}) > (24, 3, 0)[D], 'one name for each biome id', sorted(names))
for f in glob.glob(out + '/mcc_*'):
    n = open(f).read(); want(os.path.exists(out + '/w' + DIM + n) == (not f.endswith('short')), 'files of their own', (f, n))
L = read(gzip.open(out + '/w/level.dat').read())['Data'][1]['singleplayer_uuid'][1]
import uuid; u = str(uuid.UUID(bytes=struct.pack('>4i', *L)))
want(read(gzip.open(out + '/w/players/data/%s.dat' % u).read()).get('Dimension') == ('s', NAME), "the player's dimension", u)
want(not glob.glob(out + '/w' + DIM + '.*'), 'nothing left over', '')
for k, v in seen.items(): print('%6d %s%s' % (v, k, ', wrong: %d, first %s' % (bad[k], first[k]) if bad[k] else ''))
for k in ('entity', 'tick'):
    if k in first: print(k, repr(first[k])[:1500])
sys.exit(bool(bad))
