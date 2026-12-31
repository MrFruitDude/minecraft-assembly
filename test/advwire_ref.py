"""Packets of advancements for test/t_advwire.s, and what src/advwire.s must make of them: a second implementation, written from
horizon-client/src/game/interface/advancements/mod.rs (remote_advancements) and horizon-protocol/.../advancements.rs of reference/horizon.
    python3 test/advwire_ref.py make      writes build/t_advwire/packets.bin
    python3 test/advwire_ref.py           compares build/t_advwire/states.bin with it"""
import math, pathlib, random, struct, sys

DIR = pathlib.Path(__file__).resolve().parent.parent / 'build/t_advwire'
if len(sys.argv) > 2: DIR = pathlib.Path(sys.argv[2])


def varint(n):
    out = b''
    while n > 127: out += bytes([n & 127 | 128]); n >>= 7
    return out + bytes([n])
def text(s): b = s.encode(); return varint(len(b)) + b
def many(items): return varint(len(items)) + b''.join(items)
def nbt(s): b = s.encode(); return b'\x08' + struct.pack('>H', len(b)) + b


class Adv:
    def __init__(s, r, name, parent):
        s.id, s.parent = name, parent
        s.display = r.random() < .85
        s.title, s.desc = f't{r.randrange(1000)}', f'd{r.randrange(1000)}'
        s.frame, s.toast, s.hidden = r.randrange(3), r.random() < .5, r.random() < .2
        s.back = r.choice([None, 'minecraft:gui/advancements/backgrounds/end', 'other:a/b', '../../x', 'A b']) if r.random() < .4 else None
        names = [f'c{i}' for i in range(r.randrange(7))]
        s.req = [r.sample(names, r.randint(1, min(3, len(names)))) for _ in range(r.randrange(5))] if names else []
        s.names = names
        s.x, s.y = r.choice([0.0, 1.0, 2.5, -1.5, r.uniform(-9, 40)]), r.choice([0.0, .5, 3.0, -2.25, r.uniform(-9, 40)])
        s.x, s.y = struct.unpack('<ff', struct.pack('<ff', s.x, s.y))
    def wire(s):
        d = b'\0'
        if s.display:
            flags = (s.back is not None) | s.toast << 1 | s.hidden << 2
            d = b'\1' + nbt(s.title) + nbt(s.desc) + bytes([1, 1, 0, 0]) + varint(s.frame) + struct.pack('>i', flags) + (text(s.back) if s.back is not None else b'')
        return (text(s.id) + (b'\1' + text(s.parent) if s.parent is not None else b'\0') + d + many([many([text(n) for n in g]) for g in s.req])
                + b'\0' + struct.pack('>ff', s.x, s.y))


def packets():
    r = random.Random(20261229)
    for run in range(60):
        known = [f'a:{i}' for i in range(r.choice([3, 12, 40]))]
        for k in range(8):
            reset = k == 0 or r.random() < .1
            added = []
            for _ in range(r.randrange(len(known) * 2)):
                name = r.choice(known)
                added.append(Adv(r, name, None if r.random() < .15 else r.choice(known + ['a:none'])))
            r.shuffle(added)
            removed = [] if r.random() < .6 else r.sample(known, r.randint(1, 3)) + ['a:gone']
            progress = [(r.choice(known + ['a:none']), [(f'c{i}', r.random() < .6) for i in range(r.randrange(7))]) for _ in range(r.randrange(len(known)))]
            yield reset, added, removed, progress, r.random() < .8
    # a chain sent backwards, and more than may be kept
    yield True, [Adv(r, f'a:{i}', f'a:{i - 1}' if i else None) for i in reversed(range(300))], [], [], True
    yield True, [Adv(r, f'a:{i}', None) for i in range(17000)], [], [], True
    yield True, [], [], [], True


def encode(p):
    reset, added, removed, progress, show = p
    return (bytes([reset]) + many([a.wire() for a in added]) + many([text(n) for n in removed])
            + many([text(n) + many([text(c) + (b'\1' + struct.pack('>q', 12345) if got else b'\0') for c, got in l]) for n, l in progress]) + bytes([show]))


TOASTS = []                                             # one line each, and - after every packet
def states():
    kept, have = [], {}
    for reset, added, removed, progress, show in packets():
        if reset: kept, have = [], {}
        else: kept = [a for a in kept if a.id not in removed]
        for n in removed: have.pop(n, None)
        there = {a.id for a in kept}; ok = [False] * len(added)
        while True:
            before = sum(ok)
            for i, a in enumerate(added):
                if not ok[i] and (a.parent is None or a.parent in there) and (len(there) < 16384 or a.id in there):
                    ok[i] = True; there.add(a.id)
            if sum(ok) == before: break
        order = {a.id: a for a in kept}                         # a dict keeps the order; what is sent again goes to the end
        for a, o in zip(added, ok):
            if o: order.pop(a.id, None); order[a.id] = a
        kept = list(order.values())
        for n, l in progress:
            if n not in order: continue
            have[n] = {c for c, got in l if got}; a = order[n]
            if not reset and show and a.display and a.toast and a.req and all(any(c in have[n] for c in g) for g in a.req):
                TOASTS.append(f'{a.frame} {a.title}')
        TOASTS.append('-')
        at = {a.id: i for i, a in enumerate(kept)}
        out = []
        for a in kept:
            got = sum(any(c in have.get(a.id, ()) for c in g) for g in a.req)
            lost = a.parent is not None and a.parent not in at
            flags = 0 if lost else (a.display | (a.display and a.hidden) << 1 | (len(a.req) > 0 and got == len(a.req)) << 2 | 8 | (a.display and a.toast) << 4)
            back = ''
            if a.display and a.back: back = {'m': 'gui/advancements/backgrounds/end', 'o': 'other:a/b'}.get(a.back[0], 'missingno')
            out.append((a.id, -1 if a.parent is None or lost else at[a.parent], math.floor(a.x * 28), math.floor(a.y * 27),
                        a.frame if a.display else 0, flags, got, len(a.req), a.title if a.display else '', a.desc if a.display else '', back))
        yield out


if sys.argv[1:2] == ['make']:
    DIR.mkdir(parents=True, exist_ok=True)
    with open(DIR / 'packets.bin', 'wb') as f:
        for p in packets():
            b = encode(p); f.write(struct.pack('<I', len(b)) + b)
    sys.exit(0)

d = (DIR / 'states.bin').read_bytes(); at = 0; bad = seen = done = total = 0
for k, want in enumerate(states()):
    if at >= len(d): print('FAIL the states end at', k); bad += 1; break
    n, = struct.unpack_from('<I', d, at); at += 4; got = []
    for _ in range(n):
        nums = struct.unpack_from('<7i', d, at); at += 28; words = []
        for _ in range(4):
            e = d.index(b'\0', at); words.append(d[at:e].decode()); at = e + 1
        got.append((words[0], *nums, *words[1:]))
    seen += n; total += 1; done += sum(1 for g in got if g[5] & 4)
    if got != want:
        bad += 1
        if bad < 4:
            print('FAIL packet', k, len(got), 'kept, expected', len(want))
            for g, w in zip(got, want):
                if g != w: print('  got', g, '\n want', w); break
if at != len(d): bad += 1; print('FAIL more states than packets')
shown = (DIR / 'toasts.txt').read_text().split('\n')[:-1]
if shown != TOASTS: bad += 1; print('FAIL the toasts', next(((i, a, b) for i, (a, b) in enumerate(zip(shown, TOASTS)) if a != b), (len(shown), len(TOASTS))))
print(f'advwire_ref: {total} packets, {seen} advancements compared, {done} of them done, {len(TOASTS) - TOASTS.count("-")} toasts: {bad} wrong')
sys.exit(bool(bad))
