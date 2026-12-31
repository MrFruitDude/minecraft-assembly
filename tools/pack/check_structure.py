#!/usr/bin/env python3
"""Checks section 29 of the pack against the raw templates and Mojang's block report (which structure.py does
not read): every block of every palette, its class order, block entities, entities and jigsaw records."""
import gzip, json, os, struct, sys, zipfile

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sys.path.insert(0, os.path.join(ROOT, 'tools/pack'))
sys.dont_write_bytecode = True
import export

P = open(os.path.join(ROOT, 'build/pack/26.4.1.pack'), 'rb').read()


def read(b, o, t):
    f = {1: 'b', 2: 'h', 3: 'i', 4: 'q', 5: 'f', 6: 'd'}.get(t)
    if f:
        return struct.unpack_from('>' + f, b, o)[0], o + struct.calcsize(f)
    if t == 8:
        n = int.from_bytes(b[o:o + 2], 'big')
        return b[o + 2:o + 2 + n].decode(), o + 2 + n
    if t == 9:
        e, n, r = b[o], int.from_bytes(b[o + 1:o + 5], 'big'), []
        o += 5
        for _ in range(n):
            v, o = read(b, o, e)
            r.append(v)
        return r, o
    if t == 10:
        r = {}
        while b[o]:
            k, p = read(b, o + 1, 8)
            r[k], o = read(b, p, b[o])
        return r, o + 1
    n = int.from_bytes(b[o:o + 4], 'big')
    w = {7: 1, 11: 4, 12: 8}[t]
    return b[o + 4:o + 4 + n * w], o + 4 + n * w


def main():
    # the section table: find it by the magic instead of trusting an offset
    at = P.find(b'TPL1')
    assert at > 0 and P.find(b'TPL1', at + 4) < 0
    S = memoryview(P)[at:]
    u = lambda f, o: struct.unpack_from('<' + f, S, o)
    _, count, recs, nst, rot, mir, wet, fl, bt = u('9I', 0)
    states = {}
    for name, b in json.load(open(os.path.join(ROOT, 'build/pack/export/report_blocks.json'))).items():
        for s in b['states']:
            states[s['id']] = (name, s.get('properties', {}))
    assert len(states) == nst
    full = json.load(open(os.path.join(ROOT, 'build/pack/export/structure-blocks.json')))
    z = zipfile.ZipFile(export.client_jar())
    names = sorted(n for n in z.namelist() if n.startswith('data/minecraft/structure/') and n.endswith('.nbt'))
    assert len(names) == count
    byname = sorted(('minecraft:' + n[25:-4]).encode() for n in names)
    nb = nn = ne = nj = bad = 0
    for i, name in enumerate(byname):
        r = u('I3HHIIIIIIIIII', recs + i * 64)
        d = gzip.decompress(z.read('data/minecraft/structure/' + name.decode()[10:] + '.nbt'))
        t = read(d, 3 + int.from_bytes(d[1:3], 'big'), 10)[0]
        (_, sx, sy, sz, npals, nblk, nnbt, npal, lists, pal, nbts, nent, ents, njig, jigs) = r
        pals = t['palettes'] if 'palettes' in t else [t['palette']]
        ok = [sx, sy, sz] == t['size'] and npals == len(pals) and nblk == len(t['blocks']) and nent == len(t['entities'])
        raw = {tuple(b['pos']): b for b in t['blocks']}
        ok &= len(raw) == nblk
        for k, p in enumerate(pals):
            last, seen = (-1,), set()
            for j in range(nblk):
                v = u('I', lists + (k * nblk + j) * 4)[0]
                pos = (v & 63, v >> 6 & 63, v >> 12 & 63)
                b = raw[pos]
                seen.add(pos)
                s = u('H', pal + (k * npal + (v >> 18)) * 2)[0]
                e = p[b['state']]
                nm, props = states[s]
                want = e.get('properties', e.get('Properties', {}))
                ok &= nm == e.get('id', e.get('Name')) and all(props.get(a, x) == x for a, x in want.items())
                cls = 2 if 'nbt' in b else 0 if full['full_block'][s] else 1
                key = (cls, pos[1], pos[0], pos[2])
                ok &= key > last
                last = key
                if cls == 2:
                    q = j - (nblk - nnbt)
                    a = u('I', nbts + q * 4)[0]
                    n = u('I', a)[0]
                    ok &= read(bytes(S[a + 4:a + 4 + n]), 3, 10) == (b['nbt'], n)
                    nn += k == 0
                nb += 1
            ok &= len(seen) == nblk
        for j, e in enumerate(t['entities']):
            q = u('3d3iI', ents + j * 40)
            n = u('I', q[6])[0]
            ok &= list(q[:3]) == e['pos'] and list(q[3:6]) == e['blockPos']
            ok &= read(bytes(S[q[6] + 4:q[6] + 4 + n]), 3, 10)[0] == e['nbt']
            ne += 1
        want = [b for b in t['blocks'] if states[u('H', pal + b['state'] * 2)[0]][0] == 'minecraft:jigsaw']
        ok &= len(want) == njig
        for j in range(njig):
            x, y, zz, roll, s, fin, a, b_, c, pp, sp, back = u('4B2H3I2iI', jigs + j * 32)
            front, top, roll = roll >> 1 & 7, roll >> 4, roll & 1
            dirs = ['down', 'up', 'north', 'south', 'west', 'east']
            b = raw[x, y, zz]
            n = b['nbt']
            ok &= pp == n.get('placement_priority', 0) and sp == n.get('selection_priority', 0)
            f = n['final_state']
            if fin == 0xffff:
                ok &= f == 'minecraft:structure_void'
            else:
                nm, props = states[fin]
                base, _, rest = f.partition('[')
                ok &= nm == base and all(props[a_.split('=')[0]] == a_.split('=')[1] for a_ in rest.rstrip(']').split(',') if a_)
            o = states[s][1]['orientation'].split('_')[0]
            want_front, want_top = states[s][1]['orientation'].split('_')
            ok &= dirs[front] == want_front and dirs[top] == want_top
            ok &= bool(roll) == (n.get('joint', 'rollable' if o in ('up', 'down') else 'aligned') == 'rollable')
            nj += 1
        if not ok:
            bad += 1
            print('BAD', name.decode()) if bad < 10 else None
    for s in range(nst):
        nm, p = states[s]
        w = u('H', wet + s * 2)[0]
        can = p.get('waterlogged') == 'false' and not (nm.endswith('_slab') and p.get('type') == 'double')
        if can != (w != 0) or can and states[w] != (nm, dict(p, waterlogged='true')):
            bad += 1
            print('BAD wet', s)
        assert list(u('3H', rot + s * 6)) == full['rotate'][s] and list(u('2H', mir + s * 4)) == full['mirror'][s]
    print('%d templates, %d blocks, %d with NBT, %d entities, %d jigsaws, %d bad' % (count, nb, nn, ne, nj, bad))
    return bad + tables(S, u, at, z) != 0


def tables(S, u, at, z):
    """pools, elements, structures and sets against the JSON they came from"""
    base = 'data/minecraft/worldgen/'
    raw = {k: {'minecraft:' + n[len(base + k) + 1:-5]: json.loads(z.read(n)) for n in z.namelist()
               if n.startswith(base + k + '/') and n.endswith('.json')} for k in ('template_pool', 'structure', 'structure_set')}
    full_id = lambda n: n if ':' in n else 'minecraft:' + n
    h = u('24I', 0)
    npools, pools, nelem, elem, nlists, lists, nsd, sd, nss, ss = h[10:20]
    # strings are offsets into another section: found by the first structure's name, which only that section holds whole
    first = min(raw['structure']).encode()
    text, bad = None, 0
    off = u('I', sd)[0]
    i = P.find(b'\0' + first + b'\0')
    while i >= 0:
        g = lambda o, b=i + 1 - off: P[b + o:P.index(b'\0', b + o)].decode(errors='replace')
        if i + 1 - off >= 0 and all(g(u('I', sd + 192 * k)[0]) == n for k, n in enumerate(sorted(raw['structure'], key=str.encode))):
            text = g
            break
        i = P.find(b'\0' + first + b'\0', i + 1)
    assert text, 'the structure names are not in order'
    assert nsd == len(raw['structure']) and nss == len(raw['structure_set'])
    names = [text(u('I', sd + 192 * k)[0]) for k in range(nsd)]
    snames = [text(u('I', ss + 96 * k)[0]) for k in range(nss)]
    pnames = [text(u('I', pools + 32 * k)[0]) for k in range(npools)]
    tpl = lambda k: text(u('I', u('I', 8)[0] + 64 * k)[0])
    steps = ['raw_generation', 'lakes', 'local_modifications', 'underground_structures', 'surface_structures', 'strongholds',
             'underground_ores', 'underground_decoration', 'fluid_springs', 'vegetal_decoration', 'top_layer_modification']
    adapt = ['none', 'bury', 'beard_thin', 'beard_box', 'encapsulate']
    kinds = ['jigsaw', 'buried_treasure', 'igloo', 'swamp_hut', 'desert_pyramid', 'jungle_temple', 'ruined_portal',
             'woodland_mansion', 'ocean_monument', 'shipwreck', 'ocean_ruin', 'mineshaft', 'stronghold', 'fortress',
             'nether_fossil', 'end_city']

    def same(i, e):
        kind, proj, legacy, _, t, _, feat, sub, n = u('4B2H3I', elem + 32 * i)
        k = e['element_type'].split(':')[-1]
        if k == 'empty_pool_element':
            return kind == 0
        ok = ['rigid', 'terrain_matching'][proj] == e['projection']
        if k == 'list_pool_element':
            return ok and kind == 3 and n == len(e['elements']) and all(same(sub + q, dict(f, projection=e['projection'])) for q, f in enumerate(e['elements']))
        if k == 'feature_pool_element':
            return ok and kind == 2 and (not isinstance(e['feature'], str) or text(feat) == full_id(e['feature']))
        return ok and kind == 1 and legacy == (k == 'legacy_single_pool_element') and (
            tpl(t) == full_id(e['location']) or full_id(e['location']) not in templates)
    templates = {tpl(k) for k in range(u('I', 4)[0])}
    for k, name in enumerate(pnames):
        _, fall, there, n, at_, _ = u('IHHIIi', pools + 32 * k)
        p = raw['template_pool'].get(name)
        ok = (p is not None) == bool(there)
        if p:
            want = [e['element'] for e in p['elements'] for _ in range(e['weight'])]
            ok &= pnames[fall] == full_id(p['fallback']) and n == len(want)
            ok = ok and all(same(i, e) for i, e in zip(u('%dH' % n, at_), want))
        bad += not ok
        ok or print('BAD pool', name)
    for k, name in enumerate(names):
        v = raw['structure'][name]
        kind, step, ad, hm, _, depth, pool = u('6BH', sd + 192 * k + 4)
        ok = kinds[kind] == v['type'].split(':')[-1] and steps[step] == v['step'] and adapt[ad] == v.get('terrain_adaptation', 'none')
        if kind == 0:
            ok &= depth == v['size'] and pnames[pool] == full_id(v['start_pool'])
            ok &= [None, 'WORLD_SURFACE_WG', 'OCEAN_FLOOR_WG'][hm] == v.get('project_start_to_heightmap')
        bad += not ok
        ok or print('BAD structure', name)
    for k, name in enumerate(snames):
        v = raw['structure_set'][name]
        p = v['placement']
        _, kind, tri, red, n, a, b, c, salt, freq, ex, rng, at_ = u('I4B4if2HI', ss + 96 * k)
        got = [u('2H', at_ + 4 * q) for q in range(n)]
        ok = [(names[a_], w) for a_, w in got] == [(full_id(e['structure']), e['weight']) for e in v['structures']]
        ok &= salt == p['salt'] and abs(freq - p.get('frequency', 1)) < 1e-7
        ok &= red == ['default', 'legacy_type_1', 'legacy_type_2', 'legacy_type_3'].index(p.get('frequency_reduction_method', 'default'))
        if kind:
            ok &= (a, b, c) == (p['distance'], p['spread'], p['count'])
        else:
            ok &= (a, b, tri) == (p['spacing'], p['separation'], p.get('spread_type') == 'triangular')
        q = p.get('exclusion_zone')
        ok &= ex == 0xffff if q is None else (snames[ex], rng) == (full_id(q['other_set']), q['chunk_count'])
        bad += not ok
        ok or print('BAD set', name, u('I4B4if2HI', ss + 96 * k), p)
    print('%d pools, %d elements, %d structures, %d sets, %d bad' % (npools, nelem, nsd, nss, bad))
    return bad


if __name__ == "__main__":
    sys.exit(main())
