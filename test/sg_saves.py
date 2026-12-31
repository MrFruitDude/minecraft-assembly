#!/usr/bin/env python3
"""Structure starts out of worlds that a real Horizon server saved, for test/t_jigsaw.s.
Run: python3 -I test/sg_saves.py [-l]      reads build/mpserver and build/e2e_server, writes build/fixtures2/sg_saved.bin
-l lists them. Nothing of it goes into the repo."""
import gzip, os, struct, sys, zlib
from collections import Counter


def nbt(b):
    p = 0

    def num(f, n):
        nonlocal p
        p += n
        return struct.unpack('>' + f, b[p - n:p])[0]

    def text():
        return take(num('H', 2)).decode('utf8', 'replace')

    def take(n):
        nonlocal p
        p += n
        return b[p - n:p]

    def val(t):
        if t in (1, 2, 3, 4, 5, 6):
            return num('bhiqfd'[t - 1], (1, 2, 4, 8, 4, 8)[t - 1])
        if t == 7:
            return take(num('i', 4))
        if t == 8:
            return text()
        if t == 9:
            k = num('b', 1)
            return [val(k) for _ in range(num('i', 4))]
        if t == 10:
            d = {}
            while (k := num('b', 1)):
                n = text()
                d[n] = val(k)
            return d
        n = num('i', 4)
        f, s = ('i', 4) if t == 11 else ('q', 8)
        return list(struct.unpack('>%d%s' % (n, f), take(n * s)))

    t = num('b', 1)
    text()
    return val(t)


def places(path):
    """sector of every chunk in a region file"""
    with open(path, 'rb') as f:
        h = f.read(4096)
    return [at for at in (v >> 8 for v in struct.unpack('>1024I', h)) if at] if len(h) == 4096 else []


def chunk_at(path, at):
    """one chunk, read on its own"""
    with open(path, 'rb') as f:
        f.seek(at * 4096)
        n, kind = struct.unpack('>IB', f.read(5))
        d = f.read(n - 1)
    if kind == 2:
        d = zlib.decompress(d)
    elif kind == 1:
        d = gzip.decompress(d)
    elif kind != 3:
        print('compression', kind, path)
        return None
    return nbt(d)


def chunks(path):
    for at in places(path):
        c = chunk_at(path, at)
        if c is not None:
            yield c


def seed_of(d):
    if isinstance(d, dict):
        for k, v in d.items():
            if k.lower() in ('seed', 'randomseed') and isinstance(v, int):
                return v
            if (s := seed_of(v)) is not None:
                return s


def main():
    found, status, refs = {}, Counter(), {}
    for top in ('build/mpserver', 'build/e2e_server'):
        for d, _, files in os.walk(top):
            if 'level.dat' not in files:
                continue
            seed = seed_of(nbt(gzip.open(os.path.join(d, 'level.dat')).read()))
            for dd, _, ff in os.walk(os.path.join(d, 'data')):
                for f in ff:
                    if seed is None and f.endswith('.dat'):
                        seed = seed_of(nbt(gzip.open(os.path.join(dd, f)).read()))
            for dd, _, ff in os.walk(d):
                if os.path.basename(dd) != 'region':
                    continue
                dim = 1 if 'nether' in dd or 'DIM-1' in dd else 2 if 'the_end' in dd or 'DIM1' in dd else 0
                for f in sorted(ff):
                    for c in chunks(os.path.join(dd, f)):
                        key = (seed, dim, c['xPos'], c['zPos'])
                        status[seed, dim, c.get('status')] += 1
                        s = c.get('structures', {})
                        refs[key] = {k: v for k, v in s.get('References', {}).items() if v}
                        for name, v in s.get('starts', {}).items():
                            if v.get('id') != 'INVALID':
                                found[key + (name,)] = v
    if '-l' in sys.argv:
        for k, v in sorted(status.items(), key=str):
            print(*k, v)
        for k, v in sorted(found.items(), key=str):
            print(*k, len(v['Children']), 'pieces')
    write(found)
    print(len(found), 'starts', sum(bool(r) for r in refs.values()), 'chunks with references')
    return found, refs


def jhash(s):
    h = 0
    for c in s:
        h = h * 31 + ord(c) & 0xffffffff
    return h


ROT = ['NONE', 'CLOCKWISE_90', 'CLOCKWISE_180', 'COUNTERCLOCKWISE_90']
PROJ = ['rigid', 'terrain_matching']


def element(e):
    """hash of the template or feature, projection"""
    k = e['element_type'].split(':')[1]
    if k == 'list_pool_element':
        return element(e['elements'][0])[0], PROJ.index(e['projection'])
    return jhash(e['feature'] if k == 'feature_pool_element' else e['location']), PROJ.index(e['projection'])


def write(found):
    """sg_saved.bin, little-endian: u32 starts, then each
    {i64 seed, i32 dimension, chunk x, z, u32 hash of the name, u32 pieces, u32 bytes of them}, and per piece
    {i32 box[6], position[3], rotation or O, ground level delta or GD, u32 hash of element or id, projection or -1,
    u32 junctions, {i32 x, y, z, delta y, projection}[]}. Hashes are Java's."""
    out = [struct.pack('<I', len(found))]
    for (seed, dim, cx, cz, name), v in sorted(found.items(), key=str):
        ps = b''
        for c in v['Children']:
            if c['id'] == 'minecraft:jigsaw':
                h, p = element(c['pool_element'])
                j = [(q['source_x'], q['source_ground_y'], q['source_z'], q['delta_y'], PROJ.index(q['dest_proj']))
                     for q in c['junctions']]
                ps += struct.pack('<11iIiI', *c['BB'], c['PosX'], c['PosY'], c['PosZ'], ROT.index(c['rotation']),
                                  c['ground_level_delta'], h, p, len(j))
                ps += b''.join(struct.pack('<5i', *q) for q in j)
            else:
                ps += struct.pack('<11iIiI', *c['BB'], 0, 0, 0, c['O'], c['GD'], jhash(c['id']), -1, 0)
        out.append(struct.pack('<q3i3I', seed, dim, cx, cz, jhash(name), len(v['Children']), len(ps)) + ps)
    os.makedirs('build/fixtures2', exist_ok=True)
    open('build/fixtures2/sg_saved.bin', 'wb').write(b''.join(out))


if __name__ == '__main__':
    main()
