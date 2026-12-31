"""bundle.s against a model of its own, by thousands of random clicks. The model works with Python's exact fractions
and is written from the rules of BundleItem and BundleContents, not from src/bundle.s.
usage: bundle_model.py RUN DIR [clicks]    RUN = the program made of test/t_bundle.s. exit 0 when both agree on every line"""
import math, os, random, struct, subprocess, sys
from fractions import Fraction as F

KINDS = [('stone', 64), ('dirt', 64), ('ender_pearl', 16), ('egg', 16), ('diamond_sword', 1), ('shulker_box', 1), ('bundle', 1),
         ('red_bundle', 1), ('blue_bundle', 1), ('iron_sword', 1), ('iron_sword', 1), ('beehive', 64), ('stick', 99), ('white_bundle', 1),
         ('black_bundle', 1), ('cobblestone', 64), ('oak_log', 64), ('sand', 64), ('gravel', 64), ('snowball', 16)]
f32 = lambda v: struct.unpack('f', struct.pack('f', v))[0]


class S:                                        # a stack; `inside` is None for what is no bundle
    def __init__(s, kind, n=1, inside=None, sel=-1): s.kind, s.n, s.inside, s.sel = kind, n, inside, sel
    def copy(s, n=None): return S(s.kind, s.n if n is None else n, None if s.inside is None else [x.copy() for x in s.inside], s.sel)
    def key(s): return (s.kind, None if s.inside is None else tuple((x.key(), x.n) for x in s.inside))
    def max(s): return KINDS[s.kind][1]
    def weight(s):
        if s.inside is not None: return F(1, 16) + total(s)
        return F(1) if s.kind == 11 else F(1, s.max())
    def __str__(s):
        t = '%s*%d%s' % (KINDS[s.kind][0], s.n, '/7' if s.kind == 10 else '')
        return t if s.inside is None else t + '[' + ' '.join(map(str, s.inside)) + ']@%d' % s.sel
def total(b): return sum((x.weight() * x.n for x in b.inside), F(0))
def make(kind, n=1):
    if kind == 13: return S(13, n, [S(0, 16)])
    if kind == 14: return S(14, n, [S(2, 3), make(13)])
    return S(kind, n, [] if 'bundle' in KINDS[kind][0] else None)
def room(b, s): return max(0, math.trunc((1 - total(b)) / s.weight()))
def put(b, s):
    n = min(s.n, room(b, s))
    if not n: return 0
    have = 0
    if s.max() > 1 and s.kind != 10:
        for i, x in enumerate(b.inside):
            if x.n < s.max() and x.key() == s.key(): have = b.inside.pop(i).n; break
    left = n + have                             # full stacks go to the front one after the other, the rest last
    while left:
        k = min(left, s.max()); b.inside.insert(0, s.copy(k)); b.inside[0].sel = -1; left -= k   # (the choice of a bundle in a bundle is not kept: a difference)
    s.n -= n
    return n
def take(b):
    if not b.inside: return None
    x = b.inside.pop(b.sel if 0 <= b.sel < len(b.inside) else 0); b.sel = -1
    return x
def shown(n): return min(n, (11 if n > 12 else 12) - -n % 4)


class Model:
    def __init__(m):
        m.at, m.seed, m.wheel, m.hov = {i: None for i in (90, 9, 10, 36, 45, 1, 6)}, (42 ^ 0x5DEECE66D) & (1 << 48) - 1, 0.0, None
        m.out = ''
    def sound(m, name, where='feet'):
        pitch = vol = 1.0
        if name != 'insert_fail':
            m.seed = (m.seed * 0x5DEECE66D + 11) & (1 << 48) - 1
            vol = f32(0.8); pitch = f32(vol + f32(f32((m.seed >> 24) / (1 << 24)) * f32(0.4)))
        x, y, z = (-3.25, 64.5, 7.75) if where == 'feet' else (-3.5, 64.5, 7.5)
        m.out += ' sound:%d,%.3f,%.6f,%.2f,%.2f,%.2f' % (len('minecraft:item.bundle.' + name), vol, pitch, x, y, z)
    def places(m, slot, s): return slot != 6    # nothing here is worn on the chest
    def insert(m, slot, s, n):                  # Slot.safeInsert
        there = m.at[slot]
        if not m.places(slot, s) or there and there.key() != s.key(): return
        n = min(n, s.n, s.max() - (there.n if there else 0))
        if n <= 0: return
        if there: there.n += n
        else: m.at[slot] = s.copy(n)
        s.n -= n
    def click(m, slot, right):
        hand, there = m.at[90], m.at[slot]
        if hand and hand.inside is not None and bool(there) != bool(right):
            if there:
                moved = 0
                if there.kind != 5:
                    n = min(there.n, room(hand, there))
                    if n == there.n or n and m.places(slot, there):
                        part = there.copy(n); there.n -= n; moved = put(hand, part); assert not part.n
                        if not there.n: m.at[slot] = None
                m.sound('insert' if moved else 'insert_fail')
            else:
                x = take(hand)
                if x:
                    m.insert(slot, x, x.n)
                    if x.n: put(hand, x)
                    else: m.sound('remove_one')
            return
        if there and there.inside is not None:
            ok = m.places(slot, there)
            if hand and not right:
                moved = put(there, hand) if ok and hand.kind != 5 else 0
                if not hand.n: m.at[90] = None
                m.sound('insert' if moved else 'insert_fail'); return
            if not hand and right:
                x = take(there) if ok else None
                if x: m.at[90] = x; m.sound('remove_one')
                return
            there.sel = -1
        if not there:                           # a plain click
            if hand: m.insert(slot, hand, 1 if right else hand.n)
        elif not hand:
            n = (there.n + 1) // 2 if right else there.n
            m.at[90] = there.copy(n); there.n -= n
            if not there.n: m.at[slot] = None
        elif m.places(slot, hand):
            if hand.key() == there.key(): m.insert(slot, hand, 1 if right else hand.n)
            elif hand.n <= hand.max(): m.at[90], m.at[slot] = there, hand
        elif hand.key() == there.key() and hand.n + there.n <= hand.max(): hand.n += there.n; m.at[slot] = None
        if m.at[90] and not m.at[90].n: m.at[90] = None
    def bundle(m, slot):                        # one that can be chosen from
        s = m.at.get(slot)
        return s if s and s.inside is not None and slot in (9, 10, 36, 45) else None
    def choose(m, slot, i):
        b = m.bundle(slot); b.sel = i if b.sel != i and 0 <= i < len(b.inside) else -1
        m.out += ' told:%d,%d' % (slot, i)
    def play(m, op, a, b, c):
        m.out = ''
        if op == 'g': m.at[a] = make(b, c) if c else None; return None
        s = m.at.get(a)
        if op == 'c': m.click(a, b)
        elif op == 'w':
            s = m.bundle(a); took = bool(s and s.inside)
            if took:
                y = b / 2
                if m.wheel and (m.wheel > 0) - (m.wheel < 0) != (y > 0) - (y < 0): m.wheel = 0.0
                m.wheel += y; step = math.trunc(m.wheel); m.wheel -= step
                n = shown(len(s.inside))
                if step:
                    i = max(-1, s.sel - (1 if step > 0 else -1)) % n
                    if i != s.sel: m.choose(a, i)
            m.out += ' took:%d' % took
        elif op == 'u':
            if m.bundle(a): m.choose(a, -1)
        elif op == 'h':
            if m.hov is not None and m.hov != a and m.bundle(m.hov): m.choose(m.hov, -1)
            m.hov = a if a >= 0 else None
        elif op in 'dt':
            if op == 'd' or b == 200 or b < 190 and b % 2 == 0:
                x = take(s) if s and s.inside is not None else None
                if x: m.sound('remove_one'); m.out += ' thrown:%s' % x; m.sound('drop_contents', 'block'); m.out += ' used'
        elif op == 'k':
            for x in (s.inside if s and s.inside else []): m.out += ' fell:%s' % x
        elif op == 'v':
            w = total(s) if s and s.inside else F(0)
            m.out += ' bar:%d,%x,%.5f' % ((min(13, 1 + math.trunc(w * 12)), 0xffff5454 if w >= 1 else 0xff7087ff, f32(min(1, w))) if w else (0, 0, 0))
            if s and s.inside is not None:
                n = shown(len(s.inside))
                if 0 <= s.sel < n: m.out += ' item:' + KINDS[s.inside[s.sel].kind][0]
                m.out += ' view:%d,%d,%d,%d,%d,%d,%d(%s)' % (len(s.inside), n, sum(x.n for x in s.inside[n:]), s.sel, min(94, math.trunc(w * 94)),
                    w >= 1, max(1, -(-min(12, len(s.inside)) // 4)), ''.join('%s ' % x for x in s.inside[:n]))
        return m.out + ' |' + ''.join('%s;' % (m.at[i] or '-') for i in (90, 9, 10, 36, 45, 1, 6))


run, where, n = sys.argv[1], sys.argv[2], int(sys.argv[3]) if len(sys.argv) > 3 else 40000
R, ops = random.Random(7), []
SLOTS = (9, 10, 36, 45, 1, 6)
def give(slot, kind=None):
    k = R.randrange(20) if kind is None else kind; ops.append(('g', slot, k, 1 if KINDS[k][1] == 1 else R.randint(1, R.choice((3, KINDS[k][1])))))
def bag(slot):                                  # one with many small things in it
    ops.append(('g', slot, 6, 1)); ops.append(('g', 90, 0, 0))
    for k in R.sample((0, 1, 2, 3, 15, 16, 17, 18, 19, 12, 7, 8), R.randint(1, 12)) * R.choice((1, 2)): ops.append(('g', 90, k, 1)); ops.append(('c', slot, 0, 0))
    ops.append(('g', 90, 0, 0)); ops.append(('v', slot, 0, 0))
while len(ops) < n:
    r, s = R.random(), R.choice(SLOTS)
    if r < .10: give(s, R.choice((6, 7, 8, 13, 14)))
    elif r < .22: give(R.choice(SLOTS + (90,)))
    elif r < .25: ops.append(('g', R.choice((90, s)), 0, 0))
    elif r < .27: bag(s)
    elif r < .70: ops.append(('c', s, R.randrange(2), 0))
    elif r < .80: ops += [('w', s, R.choice((-3, -2, -1, 1, 2, 3)), 0) for _ in range(R.randint(1, 4))]
    elif r < .82: ops.append(('u', s, 0, 0))
    elif r < .86: ops.append(('h', R.choice(SLOTS + (-1,)), 0, 0))
    elif r < .88: ops.append(('d', s, 0, 0))
    elif r < .91: ops.append(('t', s, R.choice((200, 199, 191, 190, 189, 188, 187, 2, 1)), 0))
    elif r < .92: ops.append(('k', s, 0, 0))
    else: ops.append(('v', s, 0, 0))
f = os.path.join(where, 'ops.txt')
open(f, 'w').write(''.join('%s %d %d %d\n' % o for o in ops))
p = subprocess.run([run, f], capture_output=True, text=True, errors='replace')
got, m, bad, i, seen = p.stdout.split('\n'), Model(), 0, 0, {}
for k, o in enumerate(ops):
    want = m.play(*o)
    if want is None: continue
    have = got[i] if i < len(got) else '(nothing)'; i += 1
    for w in ('sound:28', 'sound:33', 'sound:32', 'sound:35', 'thrown', 'fell', 'told', 'took:1', 'item:', 'ffff5454'): seen[w] = seen.get(w, 0) + (w in want)
    if have != want:
        bad += 1
        print('line %d %s\n  want %s\n  have %s' % (k, o, want, have))
        if bad > 3: break
if p.returncode or i != len(got) - 1 and not bad: bad += 1; print('exit', p.returncode, i, len(got), p.stderr[-500:])
print('%d lines played, %s, %s' % (i, seen, '%d differ' % bad if bad else 'all as in the model'))
sys.exit(bool(bad))
