#!/usr/bin/env python3
"""Compares whole finished chunks (terrain, carvers, structures, decoration) with those real Horizon servers saved
(build/mpserver, build/e2e_server, build/t_worldgen/ref). Two saves of one seed differ by thousands of blocks, because what a chunk's features
do depends on the neighbours decorated before it. So the chunks are decorated in Horizon's own order
(horizon-world/src/worldgen/decoration_order.rs, `order` below), for a player who stands in the middle of the saved area.
Run: sh test/t_decorate.sh t_decorate_chunks; uv run --no-project --with numpy python3 test/deco_chunks.py [options]
  -w N   only world N, or the end of its folder's name     -d N  only dimension N     -a x,z  middle of the area
        -m N  chunks up to N from the middle (4)      -c x,z,r[,n]:x,z,r...  middles and view
         distances of the player one after the other, n chunks decorated before the next
  -f 1    the area was loaded with /forceload, which loads one chunk after the other (N: N at a time)
  -v N   show N unequal blocks per chunk     -k text  only unequal blocks whose names contain text    -p N  pairs"""
import gzip, json, os, struct, subprocess, sys, threading, zlib
from collections import Counter
import numpy as np

sys.dont_write_bytecode = True
sys.path.insert(0, 'test')
import sg_saves as S

o = dict(zip(sys.argv[1::2], sys.argv[2::2]))
IDS, NAMES, DEFAULT, MARKS, AIRS = {}, {}, {}, {}, []
for name, b in json.load(open('build/pack/export/report_blocks.json')).items():
    for s in b['states']:
        p = s.get('properties', {})
        IDS[name, tuple(sorted(p.items()))] = s['id']
        if s.get('default'):
            DEFAULT[name] = p
        NAMES[s['id']] = name[10:] + ('[%s]' % ','.join('%s=%s' % q for q in sorted(p.items())) if p else '')


def state(e):
    if isinstance(e, dict) and '' in e:
        e = e['']
    if isinstance(e, dict):
        e = {k.lower(): v for k, v in e.items()}
        name, p = e.get('name', e.get('id')), e.get('properties', {})
    else:
        name, _, r = e.partition('[')
        p = dict(q.split('=') for q in r.rstrip(']').split(',') if q)
    return IDS[name, tuple(sorted({**DEFAULT[name], **p}.items()))]


def saved(c, miny, layers):
    out = np.zeros(layers * 256, np.uint16)
    for s in c['sections']:
        y = s['Y'] * 16 - miny
        if 'block_states' not in s or not 0 <= y < layers:
            continue
        pal = np.array([state(e) for e in s['block_states']['palette']], np.uint16)
        d = s['block_states'].get('data')
        v = np.zeros(4096, np.int64)
        if d is not None:
            bits = max(4, (len(pal) - 1).bit_length())
            w = np.array(d, np.int64).astype(np.uint64)
            v = (w[:, None] >> (np.arange(64 // bits, dtype=np.uint64) * np.uint64(bits))) & np.uint64((1 << bits) - 1)
            v = v.reshape(-1)[:4096].astype(np.int64)
        out[y * 256:y * 256 + 4096] = pal[v]
    return out


def read(files, inside=None):
    """the chunks of region files one by one, only those whose position `inside` accepts: nothing else is unpacked"""
    for f in files:
        q = os.path.basename(f).split('.')
        if len(q) != 4 or q[3] != 'mca':
            continue
        rx, rz = int(q[1]) * 32, int(q[2]) * 32
        at = [i for i in range(1024) if inside is None or inside(rx + i % 32, rz + i // 32)]
        if not at:
            continue
        with open(f, 'rb') as h:
            head = h.read(4096)
            for i in at if len(head) == 4096 else ():
                o4 = struct.unpack('>I', head[i * 4:i * 4 + 4])[0] >> 8
                if not o4:
                    continue
                h.seek(o4 * 4096)
                n, how = struct.unpack('>IB', h.read(5))
                b = h.read(n - 1)
                yield S.nbt(zlib.decompress(b) if how == 2 else gzip.decompress(b) if how == 1 else b)


worlds = []
for top in ('build/mpserver', 'build/e2e_server', 'build/t_worldgen/ref'):
    for d, _, files in sorted(os.walk(top)):
        if 'level.dat' not in files:
            continue
        seed = S.seed_of(S.nbt(gzip.open(d + '/level.dat').read()))
        for dd, _, ff in os.walk(d + '/data'):
            for f in ff:
                if seed is None and f.endswith('.dat'):
                    seed = S.seed_of(S.nbt(gzip.open(os.path.join(dd, f)).read()))
        regs = {}
        for dd, _, ff in os.walk(d):
            if os.path.basename(dd) == 'region':
                dim = 1 if 'nether' in dd or 'DIM-1' in dd else 2 if 'the_end' in dd or 'DIM1' in dd else 0
                regs.setdefault(dim, []).extend(os.path.join(dd, f) for f in sorted(ff))
        for dim in regs:
            worlds.append((seed, dim, d, regs[dim]))


def kind(a, b):
    """what the running world did to a block after generation, or None: mine a, saved b"""
    A, B = a.split('[')[0], b.split('[')[0]
    fluid = ('water', 'lava', 'bubble_column', 'obsidian', 'cobblestone', 'stone')
    if A == B and A.endswith('_leaves'):
        return 'leaves ticked'
    if B in ('water', 'lava', 'bubble_column') and A in ('air', 'cave_air', 'water', 'lava', 'short_grass', 'leaf_litter'):
        return 'fluid ran'
    if A in ('water', 'lava') and B in fluid:
        return 'fluid ran'
    fall = ('sand', 'gravel', 'red_sand', 'suspicious_gravel', 'suspicious_sand')
    if A in fall and B in ('air', 'water', 'cave_air', 'bubble_column') or B in fall and A in (
            'air', 'water', 'lava', 'cave_air'):
        return 'sand fell'
    if A == B and A.endswith(('fence', 'wall', 'glass_pane', 'iron_bars', 'stairs', 'tripwire')):
        return 'joined neighbours'
    if {A, B} == {'grass_block', 'dirt'}:
        return 'grass spread'
    return None


def order(cx, cz, radius, limit=None, forced=False, flight=0):
    """vanilla_order; forced: the tickets of /forceload add over that square,
    x outer, z inner; flight: how many tickets count at once"""
    M = 2 ** 64 - 1

    def h(x, z):
        v = ((x & 0xffffffff) | (z & 0xffffffff) << 32) * 0x9E3779B97F4A7C15 & M
        v ^= v >> 32
        return (v ^ v >> 16) & 8191
    t = [(max(abs(dx), abs(dz)), -h(cx + dx, cz + dz), i, (cx + dx, cz + dz)) for i, (dx, dz) in
         enumerate((dx, dz) for dx in range(-radius, radius + 1) for dz in range(-radius, radius + 1))]
    tickets = [q[3] for q in (t if forced else sorted(t))]
    active, queued, queues, full, seen, out, levels = [], {}, [[], [], [], []], set(), set(), [], {}
    seq = 0

    def add():
        nonlocal seq
        while len(active) < (flight or (1 << 30 if forced else 4)) and tickets:
            t = tickets.pop(0)
            active.append(t)
            for x in range(t[0] - 3, t[0] + 4):
                for z in range(t[1] - 3, t[1] + 4):
                    own = 31 + max(abs(x - t[0]), abs(z - t[1]))
                    if own >= levels.get((x, z), 99):
                        continue
                    levels[x, z] = own
                    if (x, z) in full or own >= queued.get((x, z), (99, 0))[0]:
                        continue
                    seq += 1
                    queued[x, z] = own, seq
                    queues[own - 31].append((x, z, seq))
    add()
    while any(queues):
        b = next(b for b in range(4) if queues[b])
        x, z, s = queues[b].pop(0)
        if queued.get((x, z)) != (31 + b, s):
            continue
        del queued[x, z]
        r = int(b <= 2)
        for a in range(x - r, x + r + 1):
            for c in range(z - r, z + r + 1):
                if (a, c) not in seen:
                    seen.add((a, c))
                    out.append((a, c))
        if b <= 2:
            full.add((x, z))
        active[:] = [t for t in active if not all((t[0] + i, t[1] + j) in full for i in range(-2, 3) for j in range(-2, 3))]
        add()
    return out


def as_read(blocks):
    """a section without any block reads as plain air in Horizon (terrain.rs, non_air == 0), as in _dc_get"""
    if not AIRS:
        AIRS.extend(i for i, n in NAMES.items() if n in ('air', 'cave_air', 'void_air'))
        AIRS.sort(key=lambda i: NAMES[i] != 'air')
    q = blocks.reshape(-1, 4096).copy()
    q[np.isin(q, AIRS).all(1)] = AIRS[0]
    return q.reshape(-1)


def make(seed, dim, todo):
    """the chunks of todo decorated in that order: {(x, z): (blocks, lowest y, layers)} and the program's words"""
    xs, zs = [k[0] for k in todo], [k[1] for k in todo]
    x0, z0, w, d = min(xs) - 1, min(zs) - 1, max(xs) - min(xs) + 3, max(zs) - min(zs) + 3
    job = 'build/t_decorate/job%d_%d.bin' % (os.getpid(), threading.get_ident())
    with open(job, 'wb') as f:
        f.write(struct.pack('<q6i', seed, dim, len(todo), x0, z0, w, d))
        f.write(b''.join(struct.pack('<2i', *k) for k in todo))
    p = subprocess.run([os.environ.get('DECO_BIN', 'build/t_decorate/t_decorate_chunks'), job], capture_output=True)
    os.remove(job)
    if p.returncode:
        print('  the program stopped with code', p.returncode, p.stderr.decode()[-400:])
        sys.exit(1)
    b, q, out = p.stdout, 0, {}
    while q < len(b):
        x, z, miny, layers, _, _, _, marks = struct.unpack('<8i', b[q:q + 32])
        out[x, z] = np.frombuffer(b[q + 32:q + 32 + layers * 512], np.uint16), miny, layers
        q += 32 + layers * 512
        MARKS[x, z] = np.unpackbits(np.frombuffer(b[q:q + marks], np.uint8), bitorder='little')
        q += marks
    return out, '; '.join(p.stderr.decode().strip().split('\n')[-2:])


def main():
    for n, (seed, dim, d, files) in enumerate(worlds):
        if '-w' in o and o['-w'] != str(n) and not d.endswith(o['-w']) or seed is None or int(o.get('-d', dim)) != dim:
            continue
        have, st = set(), Counter()
        m = int(o.get('-m', 4))
        a = tuple(map(int, o['-a'].split(','))) if '-a' in o else None
        for c in read(files, a and (lambda x, z: max(abs(x - a[0]), abs(z - a[1])) <= m)):
            q = c.get('status', c.get('Status'))
            st[q] += 1
            if q == 'minecraft:full':
                have.add((c['xPos'], c['zPos']))
        if not have:
            continue
        xs, zs = [k[0] for k in have], [k[1] for k in have]
        cx, cz, r = (min(xs) + max(xs)) // 2, (min(zs) + max(zs)) // 2, (max(xs) - min(xs) - 4) // 2
        if '-a' in o:
            (cx, cz), r = a, 3
        print('world %d seed %s dim %d %s %s x %d..%d z %d..%d middle %d,%d view %d' % (
            n, seed, dim, d, dict(st), min(xs), max(xs), min(zs), max(zs), cx, cz, r), flush=True)
        phases = [(cx, cz, r)]
        if '-c' in o:
            phases = [tuple(map(int, q.split(','))) for q in o['-c'].split(':')]
        want = [k for k in have if max(abs(k[0] - cx), abs(k[1] - cz)) <= m]
        near = m + 3
        todo = {}
        for q in phases:
            for k in [k for k in order(*q[:3], forced='-f' in o, flight=int(o.get('-f', 0))) if k not in todo][:q[3] if len(q) > 3 else None]:
                todo[k] = 1
        todo = [k for k in todo if max(abs(k[0] - cx), abs(k[1] - cz)) <= near]
        made, words = make(seed, dim, todo)
        tot, pairs, grid = Counter(), Counter(), {}
        for x, z in sorted(want, key=lambda k: (k[1], k[0])):
            if (x, z) not in made:
                continue
            mine, miny, layers = made[x, z]
            mine = as_read(mine)
            theirs = saved(next(read(files, lambda p, q: (p, q) == (x, z))), miny, layers)
            ne = np.flatnonzero(mine != theirs)
            tot['chunks'] += 1
            why = [kind(NAMES[int(mine[i])], NAMES[int(theirs[i])]) for i in ne]
            why = [k or (MARKS[x, z][i] and 'marked for an update') or None for i, k in zip(ne, why)]
            for k in filter(None, why):
                tot[k] += 1
            tot['equal chunks'] += len(ne) == 0
            ne = [i for i, k in zip(ne, why) if not k]
            tot['equal but for that'] += len(ne) == 0
            tot['blocks'] += len(mine)
            tot['unequal'] += len(ne)
            grid[x, z] = len(ne)
            shown = 0
            for i in ne:
                q = NAMES[int(mine[i])], NAMES[int(theirs[i])]
                pairs[q] += 1
                if shown < int(o.get('-v', 0)) and ('-k' not in o or o['-k'] in q[0] + ' ' + q[1]):
                    shown += 1
                    print('   ', x * 16 + int(i) % 16, miny + int(i) // 256, z * 16 + int(i) // 16 % 16, *q, sep='  ')
        print('  ', dict(tot), words)
        for z in range(cz - m, cz + m + 1):
            print('    z %4d ' % z + ' '.join('%5s' % grid.get((x, z), '.') for x in range(cx - m, cx + m + 1)))
        for (a, b), c in pairs.most_common(int(o.get('-p', 25))):
            print('   %6d  %s  |  %s' % (c, a, b))


if __name__ == '__main__':
    main()
