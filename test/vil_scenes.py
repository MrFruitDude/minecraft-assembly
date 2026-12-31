#!/usr/bin/env python3
"""Packs the scenes of docs/oracle/villager.scn and Horizon's recording of them for test/t_vil_replay.s, runs the replay and
shows Horizon's own lines beside every first difference.
usage: python3 test/vil_scenes.py REPLAY OUT [name or beginning of one...]     TRACE=... another recording (.txt or .txt.gz)"""
import gzip, os, re, struct, subprocess, sys
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ACTS = 'play core rest hide meet idle pre_raid work panic raid'.split()
JOBS = 'none armorer butcher cartographer cleric farmer fisherman fletcher leatherworker librarian mason nitwit shepherd toolsmith weaponsmith'.split()
MEMS = '''home job_site meeting_point potential_job_site golem_detected_recently last_slept last_woken last_worked_at_poi - - - -
- nearest_visible_player nearest_visible_targetable_player walk_target look_target interaction_target breed_target path - nearest_bed hurt_by
hurt_by_entity nearest_hostile hiding_place heard_bell_time - cant_reach_walk_target_since'''.split()
MASK = sum(1 << i for i, m in enumerate(MEMS) if m != '-')
MOST = dict(major_negative=100, minor_negative=200, minor_positive=25, major_positive=20, trading=25)
replay, target, want = sys.argv[1], sys.argv[2], sys.argv[3:]
scenes = []
for line in open(os.environ.get('SCENES') or os.path.join(R, 'docs/oracle/villager.scn')):
    f = line.split()
    if not f or f[0][0] == '#': continue
    if f[0] == 'scenario': cur = dict(name=f[1], o=dict((x.split('=') + [''])[:2] for x in f[2:]), blocks=[], mobs=[], hurts=[], player=None, hand='')
    elif f[0] == 'at': cur['blocks'].append((int(f[1]), f[2:]))
    elif f[0] in ('fill', 'block'): cur['blocks'].append((0, f))
    elif f[0] == 'mob': cur['mobs'].append(f[1:])
    elif f[0] == 'hurt': cur['hurts'].append((int(f[1]), int(f[2])))
    elif f[0] == 'player':
        cur['player'] = [float(v) for v in f[1:4]]
        cur['hand'] = ''.join(x[5:] for x in f[4:] if x.startswith('hand='))
    elif f[0] == 'end': scenes.append(cur)


def snbt(flags):
    """a villager's data for _vil_nbt_read"""
    v, job, level, inv, goss, mem = [], 'none', 1, [], [], ''
    for x in flags:
        k, _, a = x.partition('=')
        if k == 'profession': job = a
        elif k == 'level': level = a
        elif k == 'xp': v.append('Xp:' + a)
        elif k == 'food': v.append('FoodLevel:%sb' % a)
        elif k == 'age': v.append('Age:' + a)
        elif k == 'inv': inv = ['{id:"minecraft:%s",count:%s}' % ((i.split('*') + ['1'])[:2][0], (i.split('*') + ['1'])[1]) for i in a.split(',')]
        elif k == 'gossip':
            _, t, n = a.split(':'); goss.append('{Target:[I;0,4660,0,22136],Type:"%s",Value:%d}' % (t, min(int(n), MOST[t])))
        elif k == 'slept': mem = '"minecraft:last_slept":{value:%sL}' % a
        elif k not in ('persistent', 'noai'): sys.exit('unknown flag ' + x)
    v += ['VillagerDataFinalized:1b', 'VillagerData:{type:"minecraft:plains",profession:"minecraft:%s",level:%s}' % (job, level)]
    if inv: v.append('Inventory:[%s]' % ','.join(inv))
    if goss: v.append('Gossips:[%s]' % ','.join(goss))
    v.append('Brain:{memories:{%s}}' % mem)
    return '{%s}' % ','.join(v)


def row(line):
    """160 bytes of one mob in one tick"""
    c = line.rstrip('\n').split('\t')
    h = c[0].split(' ')
    if len(h) > 2: return struct.pack('<4I', 0, int(h[0]), int(h[1]), 4) + bytes(144)
    v = dict(x.split(' ', 1) for x in c[1:])
    q = lambda t: b''.join(int(x, 16).to_bytes(8, 'little') for x in t.split(','))
    w = lambda t: b''.join(int(x, 16).to_bytes(4, 'little') for x in t.split(','))
    out = struct.pack('<4I', 0, int(h[0]), int(h[1]), 0) + q(v['p']) + q(v['v']) + w(v['r']) + w(v['hp']) \
        + struct.pack('<i', int(v.get('age', 0))) + int(v['rng'], 16).to_bytes(8, 'little')
    if 'vx' in v:
        x = v['vx'].split(' '); x = dict(zip(x[::2], x[1::2]))
        act = [a for a in v['act'].split('|') if a != 'core']
        out += struct.pack('<8i', ACTS.index(act[0]) if act else 1, JOBS.index(x['prof'].split(':')[-1]), int(x['lvl']), int(x['food']), int(x['xp']), int(x['rep']),
                           x['sleep'] != '-', 0 if x['inv'] == '-' else sum(int(i.split('*')[1]) for i in x['inv'].split(',') if '*' in i))
        got = {m.split('=')[0] for m in v.get('mem', '').split()}
        out += struct.pack('<I', sum(1 << i for i, m in enumerate(MEMS) if m in got))
    else: out += struct.pack('<8i', -2, 0, 0, 0, 0, 0, 0, 0)
    return out.ljust(160, b'\0')


chosen = {s['name']: s for s in scenes if not want or any(s['name'].startswith(p) for p in want)}
path = os.environ.get('TRACE') or os.path.join(R, 'build/fixtures2/vil_trace.txt.gz')
blobs, name, seen = {}, None, set()
with (gzip.open if path.endswith('.gz') else open)(path, 'rt') as f:
    for line in f:
        if line.startswith('== '):
            name = line[3:].strip(); seen.add(name)
            if name in chosen: blobs[name] = []
        elif name in chosen and re.match(r'\d+ \d+( removed|\t)', line): blobs[name].append(row(line))
out, n = [], 0
for i, s in enumerate(scenes):
    if s['name'] not in chosen: continue
    if s['name'] not in seen: print('%s: not in the recording' % s['name']); continue
    o, rows, n = s['o'], blobs[s['name']], n + 1
    flags = ('rain' in o) | ('thunder' in o) << 1 | (s['player'] is not None) << 3 | ('daycycle' in o) << 4
    out.append(struct.pack('<10I3d64s64s', i, int(o['ticks']), int(o.get('time', 6000)), flags, int(o.get('difficulty', 2)), len(s['blocks']), len(s['mobs']),
                           len(s['hurts']), len(rows), 0, *(s['player'] or [5000.0, -60.0, 0.0]), s['name'].encode(), s['hand'].encode()))
    for t, b in s['blocks']:
        box, state = ([int(v) for v in b[1:7]], b[7]) if b[0] == 'fill' else ([int(v) for v in b[1:4]] * 2, b[4])
        out.append(struct.pack('<6iII128s', *box, t, 0, state.encode()))
    for m in s['mobs']:
        man = m[0] == 'minecraft:villager'
        data = snbt(m[6:]).encode() if man else b''
        assert len(data) < 512
        out.append(struct.pack('<40s3dfiII512s', m[0].encode(), *map(float, m[1:4]), float(m[4]), int(m[5]), ('noai' in m) | man << 1, 0, data))
    for t, k in s['hurts']: out.append(struct.pack('<4I', t, k, 0, 0))
    out += rows
open(target, 'wb').write(struct.pack('<4I', n, 0, 0, 0) + b''.join(out))
print(n, 'scenes', flush=True)
r = subprocess.run([replay, target], stdout=subprocess.PIPE, stderr=subprocess.STDOUT, cwd=R)
text = r.stdout.decode(errors='replace')
wanted = {(a, int(t) - d, int(m)) for a, t, m in re.findall(r'^@ (\S+) (\d+) (\d+)', text, re.M) for d in (0, 1)}
lines, name = {}, None
if wanted:
    names = {w[0] for w in wanted}
    with (gzip.open if path.endswith('.gz') else open)(path, 'rt') as f:
        for line in f:
            if line.startswith('== '): name = line[3:].strip()
            elif name in names and (k := re.match(r'(\d+) (\d+)', line)) and (name, int(k[1]), int(k[2])) in wanted: lines[name, int(k[1]), int(k[2])] = line.rstrip()
for line in text.splitlines():
    print(line)
    if k := re.match(r'@ (\S+) (\d+) (\d+)', line):
        for d in (1, 0):
            if (w := (k[1], int(k[2]) - d, int(k[3]))) in lines:
                c = [x for x in lines[w].split('\t') if x.split(' ')[0] not in ('leashed', 'hp', 'targets', 'target')]
                print('      theirs ' + '\n             '.join(c))
sys.exit(r.returncode)
