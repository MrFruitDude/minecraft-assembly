#!/usr/bin/env python3
"""sculk.s against Horizon's recording (docs/oracle/sculk.md).

  sculk_cases.py make CASES        build/fixtures2/blocks/sculk_scenarios.txt as records for test/t_sculk.s
  sculk_cases.py check TRACE [-v]  what t_sculk printed against build/fixtures2/sculk.txt

The recording has a line for whatever changed in a tick; the trace has everything after every tick. Compared are, tick by
tick: the watched blocks with what their sensors, shriekers and catalysts hold, all block changes, the player's warning level
and darkness, new entities, level events, sounds and the state of the level's random. Sounds that creatures make for
themselves are counted apart: they are not sculk.s's.
"""
import json
import os
import re
import struct
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SCEN = os.path.join(ROOT, 'build/fixtures2/blocks/sculk_scenarios.txt')
WANT = os.path.join(ROOT, 'build/fixtures2/sculk.txt')
DX = DZ = int(os.environ.get('SHIFT', 8))         # how far the scene is moved: with 8 all its block entities are in one chunk
CASE, BLOCK, CMD, MOB, WATCH, REGION, AT, END = range(1, 9)
OURS = ('block.sculk', 'block.amethyst_block.resonate', 'entity.warden.nearby')
CLIENT = ('block.sculk_shrieker.shriek', 'block.sculk.charge', 'entity.warden.heartbeat')


def report(name):
    return json.load(open(os.path.join(ROOT, 'build/pack/export', name)))


def events():
    text = open(os.path.join(ROOT, 'src/inc/ge.inc')).read()
    return re.findall(r'^\\op (\w+),', text, re.M)


class States:
    def __init__(self):
        self.text, self.ids = {}, {}
        for name, block in report('report_blocks.json').items():
            for s in block['states']:
                props = s.get('properties', {})
                self.ids[name, tuple(sorted(props.items()))] = s['id']
                self.text[s['id']] = name + ('[%s]' % ','.join('%s=%s' % p for p in sorted(props.items())) if props else '')
                if s.get('default'):
                    self.ids[name] = s['id'], props

    def id(self, text):
        name, _, rest = text.partition('[')
        i, props = self.ids[name]
        if not rest:
            return i
        props = dict(props, **dict(kv.split('=') for kv in rest.rstrip(']').split(',')))
        return self.ids[name, tuple(sorted(props.items()))]


def scenarios():
    out = []
    for line in open(SCEN):
        f = line.split()
        if not f or f[0][0] == '#':
            continue
        if f[0] == 'scenario':
            out.append((f[1], dict((kv.split('=') + [''])[:2] for kv in f[2:]), []))
        elif f[0] != 'end':
            out[-1][2].append(f)
    return out


def make(path):
    st, ge = States(), events()
    recs, texts = [], []

    def rec(op, *ints, xyz=(0, 0, 0), seed=0):
        recs.append((op, list(ints) + [0] * (7 - len(ints)), xyz, seed))

    def text(op, line, **k):
        rec(op, len(texts), **k)
        texts.append(line)

    def moved(x, y, z):
        return float(x) + DX, float(y), float(z) + DZ

    def cell(x, y, z):
        return int(x) + DX, int(y), int(z) + DZ
    for n, (name, opts, lines) in enumerate(scenarios()):
        ox, oz = next((int(f[1]), int(f[2])) for f in lines if f[0] == 'origin')
        player = next((f for f in lines if f[0] == 'player'), None)
        words = player[4:] if player else []
        mode = next((['survival', 'creative', 'adventure', 'spectator'].index(w) for w in words
                     if w != 'sneak' and '=' not in w), 0)
        warn = next((int(w[5:]) for w in words if w.startswith('warn=')), -1)
        at = moved(*player[1:4]) if player else (ox + 0.5 + DX, 100.0, oz + 0.5 + DZ)
        rec(CASE, int(opts['ticks']), 0, 'nowardens' not in opts, mode, 'sneak' in words, warn, n, xyz=at,
            seed=int(opts.get('levelseed', 0)))
        text(CMD, '/difficulty ' + opts.get('difficulty', 'normal'))
        if 'border' in opts:
            x, z, size = map(float, opts['border'].split(','))
            text(CMD, '/worldborder center %r %r' % (x + DX, z + DZ))
            text(CMD, '/worldborder set %d' % size)
        for f in lines:
            if f[0] == 'block':
                rec(BLOCK, *cell(*f[1:4]), st.id(f[4]))
            elif f[0] == 'fill':
                a, b = cell(*f[1:4]), cell(*f[4:7])
                for x in range(min(a[0], b[0]), max(a[0], b[0]) + 1):
                    for y in range(min(a[1], b[1]), max(a[1], b[1]) + 1):
                        for z in range(min(a[2], b[2]), max(a[2], b[2]) + 1):
                            rec(BLOCK, x, y, z, st.id(f[7]))
            elif f[0] == 'mob':
                x, y, z = moved(*f[2:5])
                nbt = ['Rotation:[%sf,0f]' % f[5]]
                nbt += [{'noai': 'NoAI:1b', 'persistent': 'PersistenceRequired:1b'}[w] for w in f[7:]]
                text(MOB, '/summon %s %r %r %r {%s}' % (f[1], x, y, z, ','.join(nbt)), seed=int(f[6]))
            elif f[0] == 'watch':
                rec(WATCH, *cell(*f[1:4]))
            elif f[0] == 'region':
                rec(REGION, *cell(*f[1:4]), *cell(*f[4:7]))
            elif f[0] == 'at':
                t, what, *w = f[1:]
                if what == 'event':
                    who = {'none': -1, 'player': -2}.get(w[4])
                    who = int(w[4][1:]) if who is None else who
                    rec(AT, int(t), 0, ge.index(w[0][10:]), who, st.id(w[5]) if len(w) > 5 else -1, xyz=moved(*w[1:4]))
                elif what == 'set':
                    rec(AT, int(t), 4, *cell(*w[:3]), st.id(w[3]))
                else:
                    rec(AT, int(t), {'kill': 1, 'ignite': 2, 'ate': 3}[what], int(w[0][1:]),
                        xyz=(float(w[1]) if len(w) > 1 else 1000.0, 0, 0))
        rec(END)
    rec(0)
    pool, where = b'', []
    for line in texts:
        where.append(len(recs) * 64 + len(pool))
        pool += line.encode() + b'\0'
    with open(path, 'wb') as out:
        for op, ints, xyz, seed in recs:
            if op in (CMD, MOB):
                ints[0] = where[ints[0]]
            out.write(struct.pack('<I7i3dq', op, *map(int, ints), *xyz, seed))
        out.write(pool)
    print('%d scenarios, %d records' % (n + 1, len(recs)))


def dbl(bits, by=0):
    return '%x' % struct.unpack('<Q', struct.pack('<d', struct.unpack('<d', struct.pack('<Q', int(bits, 16)))[0] - by))[0]


def pos(x, y, z):
    return '%d,%s,%d' % (int(x) - DX, y, int(z) - DZ)


class Trace:
    """The numbers of t_sculk as the lines of the recorder, per scenario {tick: [line]}"""

    def __init__(self, path):
        self.st, self.ge = States(), events()
        reg = report('report_registries.json')
        self.snd = {v['protocol_id']: k for k, v in reg['minecraft:sound_event']['entries'].items()}
        self.cases, self.notes = {}, {}
        names = [s[0] for s in scenarios()]
        case = None
        for line in open(path, errors='replace'):
            f = line.split()
            if line.startswith('== '):
                case = names[int(f[1])]
                self.cases[case], self.notes[case] = {}, []
                self.last, self.mob, self.nnew = {}, {}, 0
            elif 'difficulty did not change' in line:
                continue
            elif line[0] == '#' or not f[0].isdigit() and f[0] != 'mob':
                self.notes.setdefault(case, []).append(line.strip())
            elif f[0] == 'mob':
                self.mob[int(f[2])] = 'm' + f[1]
            else:
                self.line(self.cases[case].setdefault(int(f[0]), []), f)

    def change(self, out, key, text):
        if self.last.get(key) != text:
            self.last[key] = text
            out.append(text)

    def who(self, i):
        return {0: 'none', -1: 'player'}.get(int(i)) or self.mob.get(int(i), 'e' + i)

    def info(self, f):
        """takes a vibration off the front of the list f"""
        ev = int(f.pop(0))
        if not ev:
            return '-'
        dist, x, y, z, src, own = [f.pop(0) for _ in range(6)]
        return '%s/%s/%s,%s,%s/%s/%s' % (self.ge[ev - 1], dist, dbl(x, DX), y, dbl(z, DZ), self.who(src), self.who(own))

    def line(self, out, f):
        kind, f = f[1], f[2:]
        if kind == 'blk':
            p, text = pos(*f[:3]), self.st.text[int(f[3])]
            rest = f[4:]
            if rest and rest[0] == 'v':
                num, travel = rest[1:3]
                rest = rest[3:]
                cur = self.info(rest)
                sel = self.info(rest)
                text += ' %s=%s cur=%s travel=%s sel=%s' % ('warn' if 'shrieker' in text else 'freq', num, cur, travel,
                                                          sel + ('@' + rest[0] if sel != '-' else ''))
            elif rest:
                text += ' cursors=%s' % rest[1]
                for c in rest[2:]:
                    x, y, z, charge, update, decay, faces = map(int, c.split(','))
                    text += ' %d,%d,%d:%d:%d:%d:%s' % (x - DX, y, z - DZ, charge, update, decay, '-' if faces < 0 else
                                                       ''.join('dunswe'[i] for i in range(6) if faces >> i & 1))
            self.change(out, p, 'blk %s %s' % (p, text))
        elif kind == 'set':
            out.append('set %s %s' % (pos(*f[:3]), self.st.text[int(f[3])]))
        elif kind == 'warn':
            self.change(out, 'warn', 'warn %s %s dark %s' % (f[0], f[1], '-' if f[3] == '-1' else f[3]))
        elif kind == 'new':
            if f[0] == 'minecraft:experience_orb':
                out.append('new %s value=%s' % (f[0], f[2]))
            else:
                self.mob[int(f[1])] = 'n%d' % (len(self.mob))
                out.append('new %s %s,%s,%s' % (f[0], dbl(f[3], DX), f[4], dbl(f[5], DZ)))
        elif kind == 'level':
            out.append('level %s %s %s' % (f[0], pos(*f[1:4]), f[4]))
        elif kind == 'sound':
            name = self.snd[int(f[0])]
            if name[10:] not in CLIENT:
                out.append('sound %s %s %s %s' % (name, pos(*f[1:4]), f[4], f[5]))
        elif kind == 'rng':
            self.change(out, 'rng', 'rng ' + f[0])


def wanted():
    out = {}
    for line in open(WANT):
        if line.startswith('== '):
            case = out[line[3:].strip()] = {}
        else:
            t, text = line.rstrip('\n').split(' ', 1)
            case.setdefault(int(t), []).append(text)
    return out


def near(line):
    """Positions to a billionth of a block: the scene is moved, so their last bits are others. Distances stay exact"""
    if not line.startswith(('blk', 'new')):
        return line
    return re.sub(r'\b[0-9a-f]{16}\b', lambda m: '%.9f' % struct.unpack('>d', bytes.fromhex(m[0]))[0], line)


def kind_of(line):
    k = line.split(' ', 1)[0]
    if k == 'sound' and not line[16:].startswith(OURS):
        return 'creature sounds'
    return k


def check(path, verbose, only=None, but=None):
    """but: only these scenarios count. Returns the names of those that differ"""
    got, want = Trace(path), wanted()
    ok, bad, kinds, wrong = 0, [], {}, {}
    for case, ticks in want.items():
        if but is not None and case not in but:
            continue
        mine = got.cases.get(case)
        if mine is None:
            bad.append((case, 0, 'did not run', ''))
            continue
        first = None
        for t in sorted(set(ticks) | set(mine)):
            by = {}
            for i, lines in enumerate((ticks.get(t, []), mine.get(t, []))):
                for line in lines:
                    by.setdefault(kind_of(line), ([], []))[i].append(line)
            for k, (a, b) in by.items():
                kinds[k] = kinds.get(k, 0) + max(len(a), len(b))
                diff = [(x, y) for x, y in zip(a + [''] * (len(b) - len(a)), b + [''] * (len(a) - len(b))) if near(x) != near(y)]
                if not diff:
                    continue
                wrong[k] = wrong.get(k, 0) + len(diff)
                if case == only:
                    print(*('%3d want %s\n    got  %s' % (t, a, b) for a, b in diff), sep='\n')
                if k != 'creature sounds' and first is None:
                    first = (case, t, *diff[0])
        if got.notes[case]:
            print(case, *got.notes[case][:3], sep='\n    ')
        if first:
            bad.append(first)
        else:
            ok += 1
    for case, t, a, b in bad if verbose else bad[:12]:
        print('%s, tick %d:\n    want %s\n    got  %s' % (case, t, a, b))
    print('  '.join('%s %d of %d' % (k, n - wrong.get(k, 0), n) for k, n in sorted(kinds.items())))
    print('sculk: %d of %d scenarios are the same, %d differ' % (ok, ok + len(bad), len(bad)))
    return {b[0] for b in bad}


if __name__ == '__main__':
    if not os.path.exists(WANT) or not os.path.exists(SCEN):
        print('sculk: SKIP, no recording')
    elif sys.argv[1] == 'make':
        make(sys.argv[2])
    elif sys.argv[1] == 'both':
        # moved, the block entities tick in the order they were placed, as Horizon's do; as they were, what hangs on the
        # borders of chunks (which of two catalysts equally far is first) is as in Horizon. Each has to be right in one of them
        DX = DZ = 8
        left = check(sys.argv[2], '-v' in sys.argv, sys.argv[-1])
        if left:
            print('those, where Horizon had them:')
            DX = DZ = 0
            left = check(sys.argv[3], '-v' in sys.argv, sys.argv[-1], left)
        print('sculk: %d failures' % len(left))
        sys.exit(bool(left))
    else:
        sys.exit(1 if check(sys.argv[2], '-v' in sys.argv, sys.argv[-1]) else 0)   # a scenario's name last: all its differences
