#!/usr/bin/env python3
"""Compares chunks with structures made by build/t_sg/t_sgchunk (test/t_sgchunk.s) with those a real Horizon server
saved (build/mpserver, build/e2e_server): blocks, block entities, entities and the order of references.
Run: uv run --no-project --with numpy python3 test/sg_compare.py [-v] [-r] [-s seed] [-m maxchunks] [name part ...]"""
import gzip, json, os, re, struct, subprocess, sys
from collections import Counter, defaultdict
import numpy as np

sys.path.insert(0, 'test')
sys.dont_write_bytecode = True
import sg_saves as S

args = sys.argv[1:]
verbose = '-v' in args
opt = {}
for o in ('-s', '-m'):
    if o in args:
        i = args.index(o)
        opt[o] = int(args[i + 1])
        del args[i:i + 2]
want = [a for a in args if a not in ('-v', '-r')]
limit = opt.get('-m', 400)

# state ids
IDS, NAMES, DEFAULT = {}, {}, {}
for name, b in json.load(open('build/pack/export/report_blocks.json')).items():
    for s in b['states']:
        p = s.get('properties', {})
        IDS[name, tuple(sorted(p.items()))] = s['id']
        if s.get('default'):
            DEFAULT[name] = p
        NAMES[s['id']] = name[10:] + ('[%s]' % ','.join('%s=%s' % q for q in sorted(p.items())) if p else '')

AIRS = sorted((i for i, n in NAMES.items() if n in ('air', 'cave_air', 'void_air')), key=lambda i: NAMES[i] != 'air')


def state(e):
    if isinstance(e, dict) and '' in e:         # how a list holds values of several types
        e = e['']
    if isinstance(e, dict):
        e = {k.lower(): v for k, v in e.items()}
        name, p = e.get('name', e.get('id')), e.get('properties', {})
    else:
        name, _, r = e.partition('[')
        p = dict(q.split('=') for q in r.rstrip(']').split(',') if q)
    return IDS[name, tuple(sorted({**DEFAULT[name], **p}.items()))]


def saved_blocks(c, miny, layers):
    out = np.zeros(layers * 256, np.uint16)
    for s in c['sections']:
        y = s['Y'] * 16 - miny
        if 'block_states' not in s or not 0 <= y < layers:
            continue
        pal = [state(e) for e in s['block_states']['palette']]
        pal = np.array(pal, np.uint16)
        d = s['block_states'].get('data')
        if d is None:
            v = np.zeros(4096, np.int64)
        else:
            bits = max(4, (len(pal) - 1).bit_length())
            per = 64 // bits
            w = np.array(d, np.int64).astype(np.uint64)
            v = ((w[:, None] >> (np.arange(per, dtype=np.uint64) * np.uint64(bits))) & np.uint64((1 << bits) - 1))
            v = v.reshape(-1)[:4096].astype(np.int64)
        out[y * 256:y * 256 + 4096] = pal[v]
    return out


def compound(b):
    try:
        return S.nbt(b'\x0a\0\0' + b)
    except Exception as e:
        return {'broken': bytes(b)}


def load():
    """where every saved chunk is, its status and its starts. The chunks themselves are read one at a time: all of them
    at once are gigabytes of Python objects"""
    out = {}
    for top in ('build/mpserver', 'build/e2e_server'):
        for d, _, files in os.walk(top):
            if 'level.dat' not in files:
                continue
            seed = S.seed_of(S.nbt(gzip.open(os.path.join(d, 'level.dat')).read()))
            for dd, _, ff in os.walk(os.path.join(d, 'data')):
                for f in ff:
                    if seed is None and f.endswith('.dat'):
                        seed = S.seed_of(S.nbt(gzip.open(os.path.join(dd, f)).read()))
            if '-s' in opt and seed != opt['-s']:
                continue
            for dd, _, ff in os.walk(d):
                if os.path.basename(dd) != 'region':
                    continue
                dim = 1 if 'nether' in dd or 'DIM-1' in dd else 2 if 'the_end' in dd or 'DIM1' in dd else 0
                for f in sorted(ff):
                    p = os.path.join(dd, f)
                    for at in S.places(p):
                        c = S.chunk_at(p, at)
                        starts = {k: v for k, v in c.get('structures', {}).get('starts', {}).items()
                                  if v.get('id') != 'INVALID' and (not want or any(w in k for w in want))}
                        out[seed, dim, c['xPos'], c['zPos']] = (p, at, c.get('status', c.get('Status')), starts, d)
    return out


def ticket_order(tickets, flight):
    """the order in which vanilla decorates (decoration_order.rs, ticket_order)"""
    tickets, active, queued, levels = list(tickets)[::-1], [], {}, {}
    queues, full, seen, order, num = [[], [], [], []], set(), set(), [], 0
    while True:
        active = [t for t in active if any((t[0] + a, t[1] + b) not in full for a in range(-2, 3) for b in range(-2, 3))]
        while len(active) < flight and tickets:
            t = tickets.pop()
            active.append(t)
            for a in range(-3, 4):
                for b in range(-3, 4):
                    c, l = (t[0] + a, t[1] + b), max(abs(a), abs(b))
                    if l >= levels.get(c, 9):
                        continue
                    levels[c] = l
                    if c in full or l >= queued.get(c, (9, 0))[0]:
                        continue
                    num += 1
                    queued[c] = (l, num)
                    queues[l].append((c, num))
        q = next((l for l in range(4) if queues[l]), None)
        if q is None:
            return order
        for k, (c, n) in enumerate(queues[q]):          # what is out of date is dropped
            if queued.get(c) == (q, n):
                break
        else:
            queues[q] = []
            continue
        queues[q] = queues[q][k + 1:]
        del queued[c]
        r = q <= 2
        for x in range(c[0] - r, c[0] + r + 1):
            for z in range(c[1] - r, c[1] + r + 1):
                if (x, z) not in seen:
                    seen.add((x, z))
                    order.append((x, z))
        if r:
            full.add(c)


def player_order(cx, cz, radius):
    def h(x, z):
        v = (x & 0xffffffff | (z & 0xffffffff) << 32) * 0x9e3779b97f4a7c15 & (1 << 64) - 1
        v ^= v >> 32
        return (v ^ v >> 16) & 8191
    t = [(x, z) for x in range(cx - radius, cx + radius + 1) for z in range(cz - radius, cz + radius + 1)]
    t.sort(key=lambda c: (max(abs(c[0] - cx), abs(c[1] - cz)), -h(*c)))
    return ticket_order(t, 4)


AREAS = {}


def areas(top, seed, dim):
    """the chunks this world decorated, in order, as far as that can be told: one list for each part that is connected"""
    if (top, dim) in AREAS:
        return AREAS[top, dim]
    parts = []
    f = 'build/t_sg/located_%s.json' % seed
    if '/sg' in top and os.path.exists(f):              # sg_server.py: one forced square after the other,
        # each chunk of it finished before the next is asked for (set_forced_loaded)
        for name, d, x, z, _ in json.load(open(f)):
            if ('overworld', 'the_nether', 'the_end').index(d) == dim:
                x0, z0, x1, z1 = (x - 48) >> 4, (z - 48) >> 4, (x + 48) >> 4, (z + 48) >> 4
                parts.append(ticket_order([(a, b) for a in range(x0, x1 + 1) for b in range(z0, z1 + 1)], 1))
    else:
        for d, _, ff in os.walk(top + '/players/data'):
            for n in sorted(ff):
                if n.endswith('.dat'):
                    v = S.nbt(gzip.open(os.path.join(d, n)).read())
                    if 'Pos' not in v:
                        continue
                    parts.append(player_order(int(v['Pos'][0] // 16), int(v['Pos'][2] // 16), RADIUS))
    out = []
    for p in parts:
        near = {(x + a, z + b) for x, z in p for a in (-1, 0, 1) for b in (-1, 0, 1)}
        joined = [q for q in out if not near.isdisjoint(q)]
        out = [q for q in out if near.isdisjoint(q)]
        out.append(list(dict.fromkeys(c for q in joined + [p] for c in q)))
    AREAS[top, dim] = out
    return out


RADIUS = 12
ENTS = {}


def saved_entities(path, x, z):
    d = os.path.dirname(os.path.dirname(path)) + '/entities'
    if d not in ENTS:
        ENTS[d] = {}
        for f in sorted(os.listdir(d)) if os.path.isdir(d) else []:
            for at in S.places(os.path.join(d, f)):
                ENTS[d][tuple(S.chunk_at(os.path.join(d, f), at)['Position'])] = os.path.join(d, f), at
    return S.chunk_at(*ENTS[d][x, z])['Entities'] if (x, z) in ENTS[d] else []


def main():
    world = load()
    full = {k for k, c in world.items() if c[2] in ('minecraft:full', 'minecraft:features')}
    names = [s for s in json.load(open('build/t_sg/structures.json'))]
    starts = []
    for (seed, dim, cx, cz), c in sorted(world.items(), key=str):
        starts += [(seed, dim, cx, cz, name[10:], v) for name, v in c[3].items()]
    starts.sort(key=lambda s: (s[0], s[1]))
    jobs = []
    for s in starts:
        boxes = [c['BB'] for c in s[5]['Children']]
        r = [min(b[0] for b in boxes) >> 4, min(b[2] for b in boxes) >> 4,
             max(b[3] for b in boxes) >> 4, max(b[5] for b in boxes) >> 4]
        while (r[2] - r[0] + 1) * (r[3] - r[1] + 1) > limit or r[2] - r[0] > 40 or r[3] - r[1] > 40:
            r = [r[0] + 1, r[1], r[2], r[3]] if r[2] - r[0] >= r[3] - r[1] else [r[0], r[1] + 1, r[2], r[3]]
        jobs.append((s, boxes, r))
    # each start once for every connected area it reaches; without one, its chunks and three around them in any order
    whole, jobs, where = jobs, [], []
    for s, boxes, r in whole:
        at = {(x, z) for x in range(r[0], r[2] + 1) for z in range(r[1], r[3] + 1)}
        n = [i for i, a in enumerate(areas(world[s[0], s[1], s[2], s[3]][4], s[0], s[1])) if not at.isdisjoint(a)] or [-1]
        for i in n:
            jobs.append((s, boxes, r[:]))
            where.append(i)
    k = sorted(range(len(jobs)), key=lambda i: (jobs[i][0][:2], world[jobs[i][0][:4]][4], where[i]))
    jobs, where = [jobs[i] for i in k], [where[i] for i in k]
    with open('build/t_sg/targets.bin', 'wb') as f:
        last = None
        for (s, _, r), w in zip(jobs, where):
            top = world[s[:4]][4]
            if w < 0:
                o = [(x, z) for x in range(r[0] - 3, r[2] + 4) for z in range(r[1] - 3, r[3] + 4)]
            else:
                o = areas(top, s[0], s[1])[w]
                r[:] = [max(r[0], min(c[0] for c in o)), max(r[1], min(c[1] for c in o)),
                        min(r[2], max(c[0] for c in o)), min(r[3], max(c[1] for c in o))]
                if last == (s[:2], top, w):
                    o = []
            last = w >= 0 and (s[:2], top, w)
            if '-r' in sys.argv:            # what depends on the order of decoration shows when it is turned round
                o = o[::-1]
            f.write(struct.pack('<q6i', s[0], s[1], *r, len(o)))
            f.write(struct.pack('<%di' % (2 * len(o)), *(v for c in o for v in c)))
    p = subprocess.Popen(['build/t_sg/t_sgchunk', 'build/t_sg/targets.bin'], stdout=subprocess.PIPE)
    rd = p.stdout.read
    total = defaultdict(Counter)
    for ((seed, dim, cx, cz, name, v), boxes, r), part in zip(jobs, where):
        mine_area = part >= 0 and set(areas(world[seed, dim, cx, cz][4], seed, dim)[part])
        t, pairs, bediff, per = Counter(), Counter(), [], Counter()
        for z in range(r[1], r[3] + 1):
            for x in range(r[0], r[2] + 1):
                h = rd(64)
                if len(h) < 64:
                    print('the program stopped at', name, seed, cx, cz)
                    return
                magic, d, sd, hx, hz, miny, layers, nref, nbe, nent, errs = struct.unpack('<4siq8I'.replace('8I', '4i4I'), h[:48])
                assert magic == b'SGC1' and (hx, hz) == (x, z), (magic, hx, hz, x, z)
                tag = compound(rd(struct.unpack('<Q', rd(8))[0]) + b'\0')['structures']
                refs = [struct.unpack('<Iii', rd(12)) for _ in range(nref)]
                lists = []
                for n in (nbe, nent):
                    l = []
                    for _ in range(n):
                        bx, by, bz, ln = struct.unpack('<3iI', rd(16))
                        l.append(((bx, by, bz), rd(ln)))
                    lists.append(l)
                mine = np.frombuffer(rd(layers * 512), np.uint16)
                if (seed, dim, x, z) not in full or part >= 0 and (x, z) not in mine_area:
                    t['chunks not saved'] += 1
                    continue
                path, at, _, _, _ = world[seed, dim, x, z]
                c = S.chunk_at(path, at)
                t['chunks'] += 1
                t['not finished'] += c.get('status', c.get('Status')) != 'minecraft:full'
                t['stopped'] = errs
                theirs = saved_blocks(c, miny, layers)
                yy, zz, xx = np.meshgrid(np.arange(layers) + miny, np.arange(16) + z * 16, np.arange(16) + x * 16, indexing='ij')
                inside = np.zeros(layers * 256, bool)
                for b in boxes:
                    inside |= ((xx >= b[0]) & (xx <= b[3]) & (yy >= b[1]) & (yy <= b[4]) & (zz >= b[2]) & (zz <= b[5])).reshape(-1)
                # a section without any block but air reads as plain air (terrain.rs, non_air == 0)
                q = mine.reshape(-1, 4096).copy()
                q[np.isin(q, AIRS).all(1)] = AIRS[0]
                mine = q.reshape(-1)
                ne = mine != theirs
                # not differences of the generator: a marked fence, torch, ladder ... takes its shape from its neighbours
                # before the chunk's first tick (postProcessGeneration), and fluids flow once the game runs
                for i in np.flatnonzero(ne & inside):
                    a, b = NAMES[int(mine[i])], NAMES[int(theirs[i])]
                    if a.split('[')[0] == b.split('[')[0] and a.split('[')[0].endswith(('_fence', 'iron_bars')):
                        t['shaped later'] += 1
                        ne[i] = False
                    elif b.startswith(('water[', 'lava[')) and '[level=0' not in b and not a.startswith(('water', 'lava')):
                        t['flowed later'] += 1
                        ne[i] = False
                t['inside'] += int(inside.sum())
                t['inside unequal'] += int((ne & inside).sum())
                t['outside unequal'] += int((ne & ~inside).sum())
                for i in np.flatnonzero(ne & inside):
                    per[x, z] += 1
                    pairs[NAMES[int(mine[i])], NAMES[int(theirs[i])]] += 1
                    if verbose and t['shown'] < 600:
                        t['shown'] += 1
                        print('   ', x * 16 + int(i) % 16, miny + int(i) // 256, z * 16 + int(i) // 16 % 16,
                              NAMES[int(mine[i])], '|', NAMES[int(theirs[i])])
                # references
                m = defaultdict(list)
                for k, a, b in refs:
                    m[names[k][10:]].append([a, b])
                w = {k.split(':')[-1]: [[(q & 0xffffffff ^ 0x80000000) - 0x80000000, q >> 32] for q in l]
                     for k, l in c.get('structures', {}).get('References', {}).items() if l}
                t['refs equal' if m == w else 'refs unequal'] += 1
                if m != w and verbose:
                    print('    references', x, z, dict(m), w)
                # the starts and references as they are saved
                w = c.get('structures', {})
                w = {'starts': {k: v for k, v in w.get('starts', {}).items() if v.get('id') != 'INVALID'},
                     'References': {k: v for k, v in w.get('References', {}).items() if v}}
                if w['starts'] or tag['starts']:
                    t['starts saved'] += 1
                    t['starts unequal'] += w['starts'] != tag['starts']
                    if w['starts'] != tag['starts']:
                        if set(w['starts']) != set(tag['starts']):
                            print('    starts in', x, z, sorted(tag['starts']), sorted(w['starts']))
                        for k in set(w['starts']) & set(tag['starts']):
                            a, b = tag['starts'][k], w['starts'][k]
                            if a != b:
                                print('    start', k, x, z, {q: (a.get(q), b.get(q)) for q in set(a) | set(b) if q != 'Children' and a.get(q) != b.get(q)},
                                      len(a['Children']), len(b['Children']))
                                d = [(i, {q: (e.get(q), f.get(q)) for q in set(e) | set(f) if e.get(q) != f.get(q)}, e.get('id'))
                                     for i, (e, f) in enumerate(zip(a['Children'], b['Children'])) if e != f]
                                t['pieces unequal'] += len(d)
                                for q in d[:3]:
                                    print('       ', *q)
                    t['pieces saved'] += sum(len(v['Children']) for v in w['starts'].values())
                t['reference tags unequal'] += w['References'] != tag['References']
                # block entities within the boxes
                # temples have chests, dispensers and suspicious sand below their box
                deep = 20 if 'pyramid' in name else 0
                keep = lambda q: any(b[0] <= q[0] <= b[3] and b[1] - deep <= q[1] <= b[4] and b[2] <= q[2] <= b[5] for b in boxes)
                a = {q: compound(b) for q, b in lists[0] if keep(q)}
                b = {}
                for e in c.get('block_entities', []):
                    q = (e['x'], e['y'], e['z'])
                    if keep(q):
                        b[q] = {k: u for k, u in e.items() if k not in ('x', 'y', 'z', 'keepPacked')}
                for q in sorted(set(a) | set(b)):
                    s, u = dict(a.get(q, {'-': 1})), dict(b.get(q, {'-': 1}))
                    # what a live game adds when it saves
                    for o in (s, u):
                        if o.get('components') == {}:
                            o.pop('components')
                        if o.get('Items') == []:
                            o.pop('Items')
                        if 'LootTable' not in o:
                            o.pop('LootTableSeed', 0)       # block_entity_nbt.rs saves a seed only with its table
                        for k, u0 in (('BrewTime', 0), ('Fuel', 0), ('total_brew_time', 400), ('total_fuel', 20)):
                            if o.get(k) == u0:
                                o.pop(k)
                        if o.get('patterns') == []:
                            o.pop('patterns')
                        if not o.get('server_data', 1) and not o.get('shared_data', 1):
                            o.pop('server_data'), o.pop('shared_data')
                        for k in ('CookingTimes', 'CookingTotalTimes'):
                            if o.get(k) == [0, 0, 0, 0]:
                                o.pop(k)
                        for k in ('front_text', 'back_text'):
                            if k in o:
                                o[k] = json.loads(re.sub(r'\{"text": ("[^"]*")\}', r'\1', json.dumps(o[k])))
                        if o.get('is_waxed') == 0:
                            o.pop('is_waxed')
                        if not o:
                            o['-'] = 1
                        if o.get('speed_multiplier') == 1.0:
                            o.pop('speed_multiplier')
                        if (o.get('listener') or {}).get('selector') == {'tick': -1} and not o.get('last_vibration_frequency') and not o.get('warning_level'):
                            o.clear()               # sculk that has heard nothing: made from the state alone
                            o['-'] = 1
                        if set(o) == {'cursors'} and o['cursors'] == []:
                            o['-'] = o.pop('cursors') and 0 or 1
                    for k in ('Delay', 'MaxNearbyEntities', 'MaxSpawnDelay', 'MinSpawnDelay', 'RequiredPlayerRange',
                              'SpawnCount', 'SpawnRange', 'SpawnPotentials'):
                        if k not in s:
                            u.pop(k, 0)
                    for o in (s, u):
                        for k in ('x', 'y', 'z'):
                            o.pop(k, 0)
                    t['be equal' if s == u else 'be unequal'] += 1
                    if s != u:
                        bediff.append((q, s, u))
                a = sorted((compound(b).get('id', '?'), tuple(round(u, 3) for u in compound(b)['Pos'])) for q, b in lists[1] if keep(q))
                b = sorted((e['id'], tuple(round(u, 3) for u in e['Pos'])) for e in saved_entities(path, x, z)
                           if keep([int(np.floor(u)) for u in e['Pos']]))
                t['entities'] += len(a)
                t['entities saved'] += len(b)
                t['entities same place'] += len(set(a) & set(b))
        print(name, seed, dim, cx, cz, {k: u for k, u in t.items() if u and k != 'shown'})
        for (a, b), n in [p for p in pairs.most_common() if "sculk" not in p[0][0] + p[0][1]][:12 if verbose else 4]:
            print('   %6d  %s  |  %s' % (n, a, b))
        if verbose:
            print('    by chunk', dict(per))
        for q in bediff[:6 if verbose else 1]:
            print('    block entity', *q)
        total[name].update(t)
    print('\nsum')
    for name, t in sorted(total.items()):
        print('%-26s inside %8d unequal %6d   shaped %d flowed %d   block entities %4d unequal %3d   references %4d unequal %3d   entities %d/%d'
              % (name, t['inside'], t['inside unequal'], t['shaped later'], t['flowed later'], t['be equal'] + t['be unequal'], t['be unequal'],
                 t['refs equal'] + t['refs unequal'], t['refs unequal'], t['entities same place'], t['entities']))


if __name__ == '__main__': main()
