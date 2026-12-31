#!/usr/bin/env python3
"""The numbers test/t_skeltrap.s expects: java.util.Random and the formulas of passengers.rs, equine.rs, finalize.rs and
riders.rs written down a second time. usage: python3 -I test/skeltrap_ref.py OUT.inc"""
import struct, sys
f32 = lambda x: struct.unpack('<f', struct.pack('<f', x))[0]
d64 = lambda x: struct.unpack('<Q', struct.pack('<d', x))[0]
b32 = lambda x: struct.unpack('<I', struct.pack('<f', x))[0]
class Random:
    def __init__(s, seed): s.s = (seed ^ 0x5DEECE66D) & (1 << 48) - 1
    def next(s, bits):
        s.s = (s.s * 0x5DEECE66D + 11) & (1 << 48) - 1
        v = s.s >> (48 - bits)
        return v - (1 << bits) if bits == 32 and v >> 31 else v
    def bound(s, n):
        if n & (n - 1) == 0: return n * s.next(31) >> 31
        while True:
            u = s.next(31); r = u % n
            if u - r + n - 1 < 1 << 31: return r
    def float(s): return f32(s.next(24) * f32(2 ** -24))
    def double(s): return ((s.next(26) << 27) + s.next(27)) * 2.0 ** -53
    def long(s): return ((s.next(32) << 32) + s.next(32)) & (1 << 64) - 1
    def triangle(s, mid, spread): return mid + spread * (s.double() - s.double())
out = []
def quad(name, *v): out.append('.set %s_N, %d\n%s: .quad %s' % (name, len(v), name, ', '.join('0x%x' % x for x in v)))
r = Random(777)                             # the first horse's own random: three pushes, then the next long
quad('R_push', *[d64(r.triangle(0.0, 1.1485)) for _ in range(6)], r.long())
r = Random(4242)                            # the level's: the yaw of the horse a bolt puts down
quad('R_yaw', b32(f32(r.float() * f32(360.0))), r.long())
r = Random(99)                              # finalizeSpawn: jump strength; then no baby; follow range; left hand
j = f32(0.4)
for _ in range(3): j += r.double() * 0.2
r.triangle(0.0, 0.11485); r.float()
quad('R_final', d64(j), r.long())
# seats on a horse at (8.5, -60, 8.5): turned 0 with legs down, 0 reared by a half, 90 reared, a young one reared
hang, seat = f32(0.7), f32(1.31875)
at = lambda up, back, k: (8.5 + back[0] * k, -60.0 + (seat + up * k) - hang, 8.5 + back[1] * k)
quad('R_seats', *[d64(v) for t in (at(0, (0, 0), 1), at(.15 * .5, (0, -.7 * .5), 1), at(.15 * .5, (.7 * .5, 0), 1),
                                  at(.15 * .5, (0, -.7 * .5), .5)) for v in t])
# a horse without AI, seeded 31, on grass, 1200 ticks: ambient call, tail, healing, grazing, the head's way
r = Random(31); amb = tail = count = 0; eat = False; E = S = f32(0); rows = []; ate = heals = 0
for tick in range(1200):
    if r.bound(1000) < amb: amb = -400; r.float(); r.float()
    else: amb += 1
    if r.bound(200) == 0: tail = 1
    if tail: tail = tail + 1 if tail < 8 else 0
    heals += r.bound(900) == 0
    if not eat and r.bound(300) == 0: eat, count, ate = True, 0, ate + 1
    if eat:
        count += 1
        if count > 50: eat, count = False, 0
    a, b = f32(0.4), f32(0.05)
    if eat: E = min(f32(f32(E + f32(f32(1 - E) * a)) + b), 1.0)
    else: E = max(f32(f32(E - f32(E * a)) - b), 0.0)
    rows.append((r.s, b32(E) | (tail != 0) << 32 | eat << 33))
assert ate >= 2 and heals, (ate, heals)
quad('R_idle', *[v for row in rows for v in row])
# up on its hind legs for 20 ticks and down again: standO's way (LD_D6)
S, ways = f32(0), []
for tick in range(30):
    if 20 - (tick + 1) > 0: S = min(f32(f32(S + f32(f32(1 - S) * f32(0.4))) + f32(0.05)), 1.0)
    else:
        c = f32(f32(f32(f32(f32(0.8) * S) * S) * S) - S)
        S = max(f32(f32(S + f32(c * f32(0.6))) - f32(0.05)), 0.0)
    ways.append(b32(S))
quad('R_rear', *ways)
open(sys.argv[1], 'w').write('; made by test/skeltrap_ref.py\n' + '\n'.join(out) + '\n')
