#!/usr/bin/env python3
"""Packs the scenes of docs/oracle/animal_land.scn and Horizon's recording of them for test/t_animal_land.s.

usage: python3 -I test/al_scenes.py OUT [name or name prefix...]
"""
import os, struct, sys
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
rows = {}
data = open(os.path.join(R, 'build/fixtures2/al_trace.bin'), 'rb').read()
for at in range(0, len(data), 128):
    rows.setdefault(struct.unpack_from('<I', data, at)[0], []).append(data[at:at + 128])
scenes, cur = [], None
for line in open(os.path.join(R, 'docs/oracle/animal_land.scn')):
    f = line.split()
    if not f or f[0][0] == '#': continue
    if f[0] == 'scenario':
        o = dict((x.split('=') + [''])[:2] for x in f[2:])
        cur = dict(name=f[1], o=o, blocks=[], mobs=[], hurts=[], player=None, hand='', creative=False)
    elif f[0] in ('fill', 'block', 'chest'): cur['blocks'].append(f)
    elif f[0] == 'mob': cur['mobs'].append(f)
    elif f[0] == 'hurt': cur['hurts'].append((int(f[1]), int(f[2])))
    elif f[0] == 'player':
        cur['player'] = [float(v) for v in f[1:4]]
        for x in f[4:]:
            if x.startswith('hand='): cur['hand'] = x[5:]
            if x == 'creative': cur['creative'] = True
    elif f[0] == 'end': scenes.append(cur)
FLAGS = {'baby': 1, 'noai': 2, 'inlove': 4, 'nectar': 8, 'owned': 16, 'cooldown=0': 32}
# the probe leaves these out, so its recording means nothing from the given tick on
BIRTH = 'no child is born there, and its price in random numbers is not drawn'
LIMIT = {'bee_love': (57, BIRTH), 'fox_love': (57, BIRTH), 'panda_love': (57, BIRTH), 'goat_love': (57, BIRTH), 'turtle_love': (57, BIRTH), 'mooshroom_love': (57, BIRTH), 'armadillo_love': (57, BIRTH), 'sniffer_love': (57, BIRTH),
         'fox_berries': (91, 'the picked bush stays ripe there'),
         'ocelot_chicken': (65, 'Horizon deals the deadly blow after the tick, so the dying chicken gives one more push'),
         'goat_cow': (684, "the ram's own push is not applied there"), 'goat_log': (655, "the ram's own push is not applied there")}
WAIT = {'fox_roof': 6}
out, n = [], 0
for i, s in enumerate(scenes):
    if i not in rows or (sys.argv[2:] and not any(s['name'].startswith(p) for p in sys.argv[2:])): continue
    o, n = s['o'], n + 1
    mine = sorted((r for r in rows[i] if struct.unpack_from('<I', r, 8)[0] < len(s['mobs'])), key=lambda r: struct.unpack_from('<II', r, 4))
    ticks, why = LIMIT.get(s['name'], (int(o['ticks']), ''))
    mine = [r for r in mine if struct.unpack_from('<I', r, 4)[0] <= ticks]
    if why: print('%s: %d of %s ticks, %s' % (s['name'], ticks, o['ticks'], why))
    flags = ('rain' in o) | ('thunder' in o) << 1 | s['creative'] << 2 | (s['player'] is not None) << 3
    p = s['player'] or [5000.0, -60.0, 0.0]
    out.append(struct.pack('<10I3d64s64s', i, ticks, int(o.get('time', 6000)), flags, int(o.get('difficulty', 2)),
                           len(s['blocks']), len(s['mobs']), len(s['hurts']), len(mine), WAIT.get(s['name'], 0), *p, s['name'].encode(), s['hand'].encode()))
    for b in s['blocks']:
        if b[0] == 'fill': box, state, slots = [int(v) for v in b[1:7]], b[7], ''
        else: box, state, slots = [int(v) for v in b[1:4]] * 2, b[4], b[5] if len(b) > 5 else ''
        out.append(struct.pack('<6iII96s128s', *box, int(b[0] == 'chest' or 'beehive' in state), 0, state.encode(), slots.encode()))
    for m in s['mobs']:
        fl, held, count = 0, '', 0
        for x in m[7:]:
            if x.startswith('hand='): held, count = x[5:].split('*')
            else: fl |= FLAGS.get(x, 0)
        out.append(struct.pack('<40s3df3I16s', m[1].encode(), *map(float, m[2:5]), float(m[5]), int(m[6]), fl, int(count), held.encode()))
    for t, k in s['hurts']: out.append(struct.pack('<4I', t, k, 0, 0))
    out += mine
open(sys.argv[1], 'wb').write(struct.pack('<4I', n, 0, 0, 0) + b''.join(out))
print(n, 'scenes')
