#!/usr/bin/env python3
"""trial.s against Horizon's recording of spawners, trial spawners and vaults (docs/oracle/spawners.md).

  spawner_cases.py make CASES           build/fixtures2/blocks/spawner_cases.txt as records for test/t_trial.s
  spawner_cases.py source IN OUT        a copy of trial.s for the test (see below)
  spawner_cases.py check TRACE [-v] [NAME]   what t_trial printed against build/fixtures2/spawners.txt

The copy of trial.s differs from the original only in whom it calls: what it spawns, throws, hangs up, changes and tells of
goes through a function of t_trial.s that prints it. As in the recorder nothing is added to a new mob (finalizeSpawn), its
draws are not the level's, and the UUIDs of a trial spawner's mobs count up. A loaded trial spawner does not wait for its
mobs, which ours does for up to 40 ticks because their chunk may come later. The recorder's world does not let a player stand
in the way of a mob, Horizon's game and ours do: the player is moved away for that question.

Within a tick the order of events is not compared: the recorder puts them together from separate lists. An 'update' that only
ours has is passed over: ours marks the chunk to be saved, also when no client has to hear of it; for a vault only when what
it shows is what Horizon told of last, or before that; the 'end' line has what it shows then. trial.s knows one player, so cases in which more than one counts are left out and reported,
and so are those with sky light in the Nether, which reads none in Horizon's game but does in the recorder.
"""
import base64
import collections
import os
import re
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from sculk_cases import ROOT, States, report  # noqa: E402

CASES = os.path.join(ROOT, 'build/fixtures2/blocks/spawner_cases.txt')
WANT = os.path.join(ROOT, 'build/fixtures2/spawners.txt')
CASE, MORE, PLAYER, BOX, LIGHT, ENT, SNBT, MOVE, USE, END = range(1, 11)
MODES = ['survival', 'creative', 'adventure', 'spectator']
DIMS = ['minecraft:overworld', 'minecraft:the_nether', 'minecraft:the_end']
STATES = ['inactive', 'waiting_for_players', 'active', 'waiting_for_reward_ejection', 'ejecting_reward', 'cooldown']
OPAQUE = ('minecraft:block.vault.ambient', 'minecraft:block.trial_spawner.ambient',
          'minecraft:block.trial_spawner.ambient_ominous', 'minecraft:event.mob_effect.trial_omen')


def cases():
    """(name, options, seat or None, why it is not compared or None)"""
    for line in open(CASES):
        f = line.split()
        d = dict(x.split('=', 1) for x in f[1:])
        ps = [d['p%d' % i].split('/') for i in range(9) if 'p%d' % i in d]
        counts = [i for i, p in enumerate(ps) if p[1] in (MODES[::2] if d['mode'] == 'trial' else MODES[:3])]
        seat = counts[0] if counts else 0 if ps else None
        why = 'more than one player' if len(counts) > 1 else None
        if any(int(u.split('/')[1]) != seat for u in d.get('use', '').split(';') if u):
            why = why or 'a key of another player'
        if d.get('dim') == DIMS[1] and any(re.match(r'l\d+$', k) and not v.split('/')[1].startswith('0,') for k, v in d.items()):
            why = why or 'sky light in the Nether'
        yield f[0], d, seat, why


def make(path):
    st = States()
    recs, texts = [], []

    def rec(op, *ints, xyz=(0, 0, 0), seed=0):
        recs.append((op, list(ints) + [0] * (7 - len(ints)), xyz, seed))

    def text(s):
        texts.append(s)
        return len(texts) - 1
    n = left = 0
    for number, (name, d, seat, why) in enumerate(cases()):
        if why:
            left += 1
            continue
        n += 1
        mode = ['spawner', 'trial', 'vault'].index(d['mode'])
        diff = ['peaceful', 'easy', 'normal', 'hard'].index(d.get('difficulty', 'normal'))
        rec(CASE, mode, int(d.get('ticks', 1)), DIMS.index(d.get('dim', DIMS[0])), diff, int(d.get('darken', 0)),
            int(d.get('thunder', 0)), number, seed=int(d.get('seed', 0)))
        moon = {0.0: 4, 0.125: 3, 0.25: 2, 0.5: 0}[float(d.get('slime', 0))]
        flags = (d.get('rules', '1') != '0') | (d.get('spawners', '1') != '0') << 1
        spot = list(map(int, d['spos'].split(',')))
        rec(MORE, *spot, int(d.get('kill', 0)), moon, flags, text(d.get('biome', 'minecraft:plains')),
            xyz=(int(d.get('t0', 0)), 0, 0), seed=int(d.get('wseed', 0)))
        assert float(int(d.get('t0', 0))) == int(d.get('t0', 0)) and 't0' in d or mode == 0
        for i in range(99):
            if 'k%d' % i in d:
                box, state = d['k%d' % i].split('/')
                rec(BOX, *map(int, box.split(',')), st.id(state))
        if mode:
            block = ['trial_spawner[trial_spawner_state=%s,ominous=%s]', 'vault[vault_state=%s,ominous=%s]'][mode - 1]
            state = d.get('state', ['waiting_for_players', 'inactive'][mode - 1])
            rec(BOX, *spot, *spot, st.id('minecraft:' + block % (state, ['false', 'true'][d.get('ominous') == '1'])))
        for i in range(99):
            if 'l%d' % i in d:
                box, light = d['l%d' % i].split('/')
                sky, blk = map(int, light.split(','))
                rec(LIGHT, *map(int, box.split(',')), sky << 4 | blk)
        for i in range(99):
            if 'e%d' % i in d:
                e = d['e%d' % i].split('/')
                rec(ENT, text(e[0]), xyz=tuple(map(float, e[1].split(','))))
        rec(SNBT, text(base64.b64decode(d.get('snbt', '')).decode()))
        if seat is not None:
            p = d['p%d' % seat].split('/')
            omen, amp = 0, 0
            if len(p) > 2 and ':' in p[2]:
                omen, amp = 1 + (p[2].split(':')[0] != 'trial_omen'), int(p[2].split(':')[1])
            rec(PLAYER, MODES.index(p[1]), seat + 1, omen, amp, xyz=tuple(map(float, p[0].split(','))))
        for m in d.get('move', '').split(';'):
            if m and int(m.split('/')[1]) == seat:
                rec(MOVE, int(m.split('/')[0]), xyz=tuple(map(float, m.split('/')[2].split(','))))
        for u in d.get('use', '').split(';'):
            if u:
                t, _, item, count = u.split('/')
                rec(USE, int(t), text(item), int(count))
        rec(END)
    rec(0)
    pool, where = b'', []
    for line in texts:
        where.append(len(recs) * 64 + len(pool))
        pool += line.encode() + b'\0'
    with open(path, 'wb') as out:
        for op, ints, xyz, seed in recs:
            at = {ENT: 0, SNBT: 0, USE: 1, MORE: 6}.get(op)
            if at is not None:
                ints[at] = where[ints[at]]
            out.write(struct.pack('<I7i3dq', op, *map(int, ints), *map(float, xyz), seed))
        out.write(pool)
    print('%d cases, %d left out' % (n, left))


def source(old, new):
    text = open(old).read()

    def swap(what, to, times):
        nonlocal text
        text, n = re.subn(what, to, text, flags=re.M)
        if n != times:
            sys.exit('trial.s: %r is there %d times, not %d' % (what, n, times))
    for f, times in (('tr_make', 2), ('tr_hang', 1), ('tr_throw', 2), ('sp_delay', 2), ('_spawn_finalize_any', 1), ('_pt_poof', 1),
                     ('_ge_post', 1), ('_vit_effect_remove', 1), ('_vit_effect_add', 1), ('_spawn_fits', 2)):
        swap(r'^((?:\d+:)?\s+bl?\s+)%s\b' % f, r'\1_tt_%s' % f.lstrip('_'), times)
    text, n = re.subn(r'^((?:\d+:)?\s+bl?\s+)_lvl_be_changed\b', r'\1_tt_changed', text, flags=re.M)
    assert n
    swap(r'str w9, \[x21, #TL_GRACE\](?=\n\s+mov x0, sp)', 'str wzr, [x21, #TL_GRACE]', 1)
    text += '\n.globl tr_make, tr_hang, tr_throw, sp_delay, tr_nwblob\n'
    open(new, 'w').write(text)


# ---------------------------------------------------------------- NBT

def payload(b, i, t):
    if t in (1, 2, 3, 4, 5, 6):
        f = {1: '>b', 2: '>h', 3: '>i', 4: '>q', 5: '>f', 6: '>d'}[t]
        n = struct.calcsize(f)
        return struct.unpack_from(f, b, i)[0], i + n
    if t == 8:
        n = struct.unpack_from('>H', b, i)[0]
        return b[i + 2:i + 2 + n].decode('utf-8', 'replace'), i + 2 + n
    if t in (7, 11, 12):
        n = struct.unpack_from('>i', b, i)[0]
        f = '>%d%s' % (n, {7: 'b', 11: 'i', 12: 'q'}[t])
        return list(struct.unpack_from(f, b, i + 4)), i + 4 + struct.calcsize(f)
    if t == 9:
        t, n = struct.unpack_from('>bi', b, i)
        i, out = i + 5, []
        for _ in range(n):
            v, i = payload(b, i, t)
            out.append(v)
        return out, i
    assert t == 10, t
    out = {}
    while b[i]:
        t = b[i]
        k, i = payload(b, i + 1, 8)
        out[k], i = payload(b, i, t)
    return out, i + 1


def nbt(text):
    return payload(bytes.fromhex(text), 0, 10)[0] if text else {}


def full(name):
    return name if ':' in name else 'minecraft:' + name


def low(u):
    return str((u[2] << 32 | u[3] & 0xffffffff))


def stack(s):
    return '%s*%d' % (full(s['id']), s.get('count', 1))


def entity(data):
    """its entity's id as Horizon keeps it (SpawnData::new): with a namespace, none when it is no identifier"""
    i = data.get('entity', {}).get('id') if isinstance(data, dict) else None
    return full(i) if isinstance(i, str) and re.fullmatch(r'([a-z0-9_.-]*:)?[a-z0-9_./-]*', i) else None


def shared(b):
    s = b.get('shared_data', {})
    seen = s.get('display_item')
    return '%s [%s]' % (stack(seen) if seen else '-', ','.join(sorted(low(u) for u in s.get('connected_players', []))))


# ---------------------------------------------------------------- comparing

def near(f):
    """a volume or pitch as the bits of its f32"""
    return '%x' % struct.unpack('<I', struct.pack('<f', float(f)))[0]


def wanted(line):
    """an event of the recorder as (tick, text), or (None, text) for the last ones"""
    f = line.split(' ')
    if not f[0].isdigit():
        return None, line
    t, kind, f = int(f[0]), f[1], f[2:]
    if kind == 'sound':
        f[-2:] = near(f[-2]), near(f[-1])
    elif kind == 'spawn':
        f[0] = full(f[0])
    return t, ' '.join([kind] + f)


class Trace:
    """What t_trial printed as the lines of the recorder: {name: (events, last ones, notes)}"""

    def __init__(self, path):
        reg = report('report_registries.json')

        def names(r):
            return {v['protocol_id']: k for k, v in reg['minecraft:' + r]['entries'].items()}
        self.snd, self.item, self.type, self.eff = names('sound_event'), names('item'), names('entity_type'), names('mob_effect')
        self.st = States()
        order = [c[0] for c in cases()]
        opts = {c[0]: c[1] for c in cases()}
        self.cases = {}
        for line in open(path, errors='replace'):
            f = line.rstrip('\n').split(' ')
            if f[0] == '==':
                name = order[int(f[1])]
                case = self.cases[name] = ([], [], [])
                self.opts, self.known = opts[name], {}
            elif f[0].isdigit():
                e = self.event(f[1], f[2:])
                if e:
                    case[0].append((int(f[0]), e))
            elif f[0] == 'end':
                case[1].extend(self.end(int(f[1]), f[2]))
            elif f[0] == 'next':
                case[1].append(' '.join(f))
            elif line.strip():
                case[2].append(line.strip())

    def props(self, state):
        return dict(p.split('=') for p in self.st.text[state].partition('[')[2].rstrip(']').split(',') if p)

    def event(self, kind, f):
        if kind == 'sound':
            name = self.snd[int(f[0])]
            return None if name in OPAQUE else ' '.join(['sound', name] + f[1:])
        if kind in ('item', 'ispawner'):
            return ' '.join([kind, self.item[int(f[0])]] + f[1:])
        if kind == 'spawn':
            return ' '.join([kind, self.type[int(f[0])]] + f[1:])
        if kind == 'effect':
            return ' '.join([kind, f[0], self.eff[int(f[1])]] + f[2:])
        if kind == 'levent':
            i, x, y, z, data = f
            return 'levent %s %s' % (i, data) + (' at %s,%s,%s' % (x, y, z) if i in ('3012', '3020') else '')
        if kind == 'state':
            p = self.props(int(f[0]))
            return 'state %s %s' % (p.get('trial_spawner_state') or p.get('vault_state'), p['ominous'])
        if kind == 'changed':
            return 'update' + (' ' + shared(nbt(f[0])) if self.opts['mode'] == 'vault' else '')
        return ' '.join([kind] + f)

    def end(self, state, raw):
        b, mode = nbt(raw), self.opts['mode']
        if mode == 'spawner':
            sd = b.get('SpawnData')
            pots = b.get('SpawnPotentials', [])
            return ['end delay=%s next=%s pots=%s' % (b.get('Delay', 20), entity(sd) or '-',
                                                     ','.join('%s*%s' % (entity(p.get('data')) or '-', p.get('weight')) for p in pots))]
        if mode == 'trial':
            return ['end state=%s players=%d mobs=%d cooldown=%s next_spawn=%s total=%s data=%s eject=%s' % (
                self.props(state).get('trial_spawner_state'), len(b.get('registered_players', [])), len(b.get('current_mobs', [])),
                b.get('cooldown_ends_at', 0), b.get('next_mob_spawns_at', 0), b.get('total_mobs_spawned', 0),
                entity(b.get('spawn_data')) or '-', b.get('ejecting_loot_table', '-'))]
        s = b.get('server_data', {})
        return ['end state=%s rewarded=%s resumes=%s eject=%s total=%s shared=%s config=%s' % (
            self.props(state).get('vault_state'), ','.join(map(low, s.get('rewarded_players', []))),
            s.get('state_updating_resumes_at', 0), ','.join(map(stack, s.get('items_to_eject', []))),
            s.get('total_ejections_needed', 0), shared(b), ','.join(sorted(b.get('config', {}))))]


def tidy(events):
    """what may be compared of the events of a case: per tick sorted, an update once, the last state"""
    ticks = collections.defaultdict(list)
    for t, e in events:
        have = ticks[t]
        kind = e.split(' ')[0]
        if kind in ('state', 'update') and any(h.split(' ')[0] == kind for h in have) and (kind == 'state' or e in have):
            if kind == 'state':
                have[:] = [h for h in have if h.split(' ')[0] != 'state'] + [e]
            continue
        have.append(e)
    return {t: sorted(v) for t, v in ticks.items()}


def yaw(a, b):
    """'head' in the recording stands for a turn that nobody can know"""
    out = []
    for w in b:
        if w.endswith(' head'):
            f = w.rsplit(' ', 1)[0]
            a = [f + ' head' if x.rsplit(' ', 1)[0] == f else x for x in a]
        out.append(w)
    return sorted(a), sorted(out)


def check(path, *rest):
    if not os.path.exists(WANT):
        print('SKIP: %s is missing' % WANT)
        return 0
    verbose, only = '-v' in rest, [r for r in rest if r != '-v']
    want = dict(line.rstrip('\n').split(' ', 1) for line in open(WANT))
    got = Trace(path).cases
    tally = collections.defaultdict(collections.Counter)
    first, shown = collections.Counter(), 0
    examples = {}
    events = 0
    for name, d, _, why in cases():
        mode = d['mode']
        if why:
            tally[mode]['not compared: ' + why] += 1
            continue
        if only and not any(name.startswith(o) for o in only):
            continue
        ours, last, notes = got.get(name, ([], [], ['nothing printed']))
        theirs, tail = [], []
        for e in want[name].split(' ; '):
            t, e = wanted(e)
            if t is None:
                tail.append(e)
            else:
                theirs.append((t, e))
        a, b = tidy(ours), tidy(theirs)
        lines, shown_is = [], None
        for t in sorted(set(a) | set(b)):
            x, y = yaw(a.get(t, []), b.get(t, []))
            events += len(y)
            if mode == 'vault':     # its text says what it shows
                x = [e for e in x if e in y or e != shown_is and (shown_is or e[:7] != 'update ')]
                shown_is = ([e for e in y if e[:7] == 'update '] or [shown_is])[-1]
            else:
                x = [e for e in x if e in y or e != 'update']
            lines += [('+%d' % t, e) for e in (collections.Counter(x) - collections.Counter(y)).elements()]
            lines += [('-%d' % t, e) for e in (collections.Counter(y) - collections.Counter(x)).elements()]
        lines += [('+', e) for e in last if e not in tail] + [('-', e) for e in tail if e not in last]
        lines += [('#', n) for n in notes]
        if not lines:
            tally[mode]['same'] += 1
            continue
        tally[mode]['different'] += 1
        key = mode, lines[0][0][0] + ' ' + ' '.join(lines[0][1].split(' ')[:2 if lines[0][1][:3] != 'end' else 1])
        first[key] += 1
        examples.setdefault(key, name)
        if (verbose or only) and shown < 12:
            shown += 1
            print('%s (%s)' % (name, ' '.join('%s=%s' % kv for kv in d.items() if kv[0] not in ('snbt',) and kv[0][0] not in 'kl')))
            for at, e in lines[:24]:
                print('   %-6s %s' % (at, e[:260]))
    for (mode, what), n in first.most_common(40):
        print('%-8s %4d x first difference %s   (%s)' % (mode, n, what, examples[mode, what]))
    for mode in tally:
        print(mode + ': ' + ', '.join('%s %d' % kv for kv in sorted(tally[mode].items(), reverse=True)))
    bad = sum(t['different'] for t in tally.values())
    print('%d events compared, %d failures' % (events, bad))
    return bad != 0


if __name__ == '__main__':
    sys.exit({'make': make, 'source': source, 'check': check}[sys.argv[1]](*sys.argv[2:]))
