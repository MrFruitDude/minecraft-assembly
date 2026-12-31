#!/usr/bin/env python3
"""The needles of compass, recovery compass and clock worked out again, for test/t_needle.s.
  needle_ref.py make    writes build/t_needle/cases.bin
  needle_ref.py         compares build/t_needle/out.bin
Rules: NeedleDirectionHelper, CompassAngleState and Time in reference/horizon (item_model.rs)."""
import math, random, struct, sys, pathlib
D = pathlib.Path(__file__).resolve().parent.parent / 'build/t_needle'
C = struct.Struct('<IIIIq3dff3i3i3i4x')
f = lambda v: struct.unpack('<f', struct.pack('<f', v))[0]
def pm(a): return f(math.fmod(f(math.fmod(a, 1.0) + 1.0), 1.0))
class Wob:
    def __init__(s): s.r = s.d = 0.0; s.t = 0
    def go(s, factor, tick, target):
        if s.t != tick:
            s.t = tick
            temp = f(pm(f(f(target - s.r) + 0.5)) - 0.5)
            s.d = f(f(s.d + f(temp * f(0.1))) * f(factor))
            s.r = pm(f(s.r + s.d))
        return s.r
def make():
    r = random.Random(4); out = []; t = 100
    yaw = 0.0; pos = [10.3, 70.0, -4.2]
    for i in range(4000):
        t += r.choice([0, 0, 1, 1, 1, 7])
        yaw = f(yaw + r.uniform(-40, 40)); pos = [p + r.uniform(-1, 1) for p in pos]
        if r.random() < .02: pos = [r.uniform(-3e6, 3e6), r.uniform(-64, 320), r.uniform(-3e6, 3e6)]
        near = lambda: [int(math.floor(p)) + r.randint(-60, 60) for p in pos]
        spawn, death, lode = near(), near(), near()
        if r.random() < .05: pos = [spawn[0] + .5, spawn[1] + .5, spawn[2] + .5]     # on the very spot
        kind = 1 if r.random() < .15 else 0
        item = r.choice([0, 0, 0, 1, 1, 2, 2, 3])
        if item == 0 and r.random() < .4: kind |= 2 | r.choice([0, 0, 0, 4, 8])
        keys = sum(b for b, p in ((1, .9), (2, .8), (4, .1), (8, .1), (16, .2)) if r.random() < p)
        out.append(C.pack(item, kind, r.choice([0, 0, 0, 0, 1, 2, 3]), keys, t, *pos, yaw, f(r.uniform(0, 360)), *spawn, *death, *lode))
    (D / 'cases.bin').write_bytes(b''.join(out))
def check():
    data = (D / 'cases.bin').read_bytes(); got = (D / 'out.bin').read_bytes()
    n = len(data) // C.size; bad = 0; seen = {}
    seed = 0
    def chance():
        nonlocal seed
        seed = (seed * 1103515245 + 12345) & 0xffffffff
        return f((seed >> 8) / 2 ** 24)
    if len(got) != n * 16: print(f'needle: {len(got) // 16} answers for {n} cases'); return 1
    W = {k: Wob() for k in ('s', 's0', 'l', 'l0', 'd', 'd0', 'c', 'c0')}
    for i in range(n):
        item, kind, dim, keys, t, x, y, z, yaw, sun, *b = C.unpack_from(data, i * C.size)
        compass = clock = 0.0; flags = 0; what = 'other'
        if item < 2:
            if item == 1: w, to, ok = 'd', b[3:6], keys & 2 and not keys & 8
            elif kind & 2: w, to, ok = 'l', b[6:9], not kind & 4 and not keys & 16; flags = 8
            else: w, to, ok = 's', b[0:3], keys & 1 and not keys & 4
            c = [to[0] + .5, to[1] + .5, to[2] + .5]; dd = [c[0] - x, c[1] - y, c[2] - z]
            if ok and dd[0] ** 2 + dd[1] ** 2 + dd[2] ** 2 >= f(1e-5):
                a = f(math.atan2(dd[2], dd[0]) / f(f(math.pi) * 2)); oy = f(pm(f(yaw / 360)) - 0.25)
                what = w + (' of another' if kind & 1 else '')
                compass = pm(f(0.5 - f(oy - a)) if kind & 1 else f(a + W[w].go(.8, t, f(0.5 - oy))))
            else: what = w + ' lost'; compass = pm(W[w + '0'].go(.8, t, chance()))
        elif item == 2:
            what = 'clock' if dim == 0 else 'clock elsewhere'
            clock = W['c'].go(.9, t, f(sun / 360)) if dim == 0 else W['c0'].go(.9, t, chance())
        g = struct.unpack_from('<ffII', got, i * 16)
        seen[what] = seen.get(what, 0) + 1
        far = max(min(abs(p - q), 1 - abs(p - q)) for p, q in ((g[0], compass), (g[1], clock)))
        if far > 1e-6 or g[2] != dim or g[3] != flags:
            bad += 1
            if bad < 8: print('case', i, what, 'got', g, 'not', (compass, clock, dim, flags))
    print(f'needle: {n} cases, {bad} differ;', ', '.join(f'{k} {v}' for k, v in sorted(seen.items())))
    return bad != 0
if __name__ == '__main__':
    sys.exit(make() if sys.argv[1:] == ['make'] else check())
