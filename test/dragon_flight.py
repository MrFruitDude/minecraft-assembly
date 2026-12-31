#!/usr/bin/env python3
"""Expected flights for test/t_dragon.s, written to test/dragon_flight.inc:  python3 test/dragon_flight.py
A second, separate translation of Horizon's formulas (game/mobs/dragon.rs tick_dragon's steering, place_dragon_parts, record,
sample, wrap; horizon-core geometry/trig.rs). It is no recording of the game: it finds slips in the assembly, not a wrong
reading of the source that both share."""
import math, os, struct

def f(x): return struct.unpack('<f', struct.pack('<f', x))[0]
def q(x): return struct.unpack('<Q', struct.pack('<d', x))[0]
def dq(x): return struct.unpack('<d', struct.pack('<Q', x & (2**64 - 1)))[0]
def fb(b): return struct.unpack('<f', struct.pack('<I', b))[0]
DEG, RAD = fb(0x3c8efa35), fb(0x42652ee0)
SCALE = 10430.378350470453
T = [f(math.sin(i / SCALE)) for i in range(65536)]
T[0], T[16384], T[32768], T[49152] = 0.0, 1.0, 0.0, -1.0
def sin(a): return T[int(a * SCALE + 0.5) & 65535] if a >= 0 else -T[int(-a * SCALE + 0.5) & 65535]
def cos(a): return T[int(abs(a) * SCALE + 16384.0 + 0.5) & 65535]
ASIN = [math.asin(i / 256.0) for i in range(257)]
ACOS = [math.cos(a) for a in ASIN]
BIAS = dq(4805340802404319232)
def atan2(y, x):
    d2 = x * x + y * y
    ny, nx = y < 0, x < 0
    y, x = abs(y), abs(x)
    steep = y > x
    if steep: x, y = y, x
    half = 0.5 * d2
    r = dq(6910469410427058090 - (q(d2) >> 1))
    r *= 1.5 - half * r * r
    x *= r; y *= r
    yp = BIAS + y
    i = q(yp) & 0xffffffff
    s = yp - BIAS
    sd = y * ACOS[i] - x * s
    t = ASIN[i] + (6.0 + sd * sd) * sd * 0.16666666666666666
    if steep: t = math.pi / 2 - t
    if nx: t = math.pi - t
    return -t if ny else t
def wrap(d):
    r = math.fmod(d, 360.0)
    if r >= 180: r -= 360
    if r < -180: r += 360
    return f(r)
def norm(v):
    n = math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2])
    return [0.0, 0.0, 0.0] if n < f(1e-5) else [c / n for c in v]
def dot(a, b): return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
def mul(*a):
    r = a[0]
    for b in a[1:]: r = f(r * b)
    return r

class Dragon:
    def __init__(s, pos, yaw, vel):
        s.p, s.yaw, s.v, s.acc = list(pos), f(yaw), list(vel), 0.0
        s.hist, s.head = [(s.p[1], s.yaw)] * 64, 0
    def sample(s, d): return s.hist[(s.head + 64 - d) & 63]
    def tick(s, t, fly, landing):
        s.yaw = wrap(s.yaw)
        s.head = (s.head + 1) & 63
        s.hist[s.head] = (s.p[1], s.yaw)
        xd, yd, zd = t[0] - s.p[0], t[1] - s.p[1], t[2] - s.p[2]
        aim = norm([xd, yd, zd])
        dist2 = xd * xd + yd * yd + zd * zd
        hor = math.sqrt(xd * xd + zd * zd)
        if hor > 0: yd = min(max(yd / hor, -fly), fly)
        s.v[1] += yd * 0.01
        s.yaw = wrap(s.yaw)
        r = f(s.yaw * DEG)
        d = norm([sin(r), s.v[1], -cos(r)])
        dt = max(f(f(f(dot(d, aim)) + 0.5) / 1.5), 0.0)
        if abs(xd) > f(1e-5) or abs(zd) > f(1e-5):
            rot = f(f(math.sqrt(s.v[0] * s.v[0] + s.v[2] * s.v[2])) + 1.0)
            turn = f(min(rot, 40.0) / rot) if landing else f(f(f(0.7) / min(rot, 40.0)) / rot)
            delta = wrap(f(f(180.0 - f(f(atan2(xd, zd)) * RAD)) - s.yaw))
            delta = min(max(delta, -50.0), 50.0)
            s.acc = f(s.acc * f(0.8))
            s.acc = f(s.acc + f(delta * turn))
            s.yaw = f(s.yaw + f(s.acc * f(0.1)))
        span = f(2.0 / (dist2 + 1.0))
        speed = f(f(0.06) * f(f(dt * span) + f(1.0 - span)))
        r = f(s.yaw * DEG)
        s.v[0] += speed * sin(r)
        s.v[2] += -speed * cos(r)
        s.p = [a + b for a, b in zip(s.p, s.v)]
        slide = 0.8 + 0.15 * (dot(norm(s.v), d) + 1.0) / 2.0
        s.v = [s.v[0] * slide, s.v[1] * 0.9100000262260437, s.v[2] * slide]
    def parts(s):
        a5, a10, a0 = s.sample(5), s.sample(10), s.sample(0)
        tilt = mul(f(a5[0] - a10[0]), 10.0, DEG)
        ct, st = cos(tilt), sin(tilt)
        r1 = f(s.yaw * DEG); s1, c1 = sin(r1), cos(r1)
        r2 = f(r1 - f(s.acc * f(0.01))); s2, c2 = sin(r2), cos(r2)
        y = f(a5[0] - a0[0])
        o = [None] * 8
        o[2] = (mul(s1, 0.5), 0.0, mul(-c1, 0.5))
        o[6] = (mul(c1, 4.5), 2.0, mul(s1, 4.5))
        o[7] = (mul(c1, -4.5), 2.0, mul(s1, -4.5))
        for i, n in ((0, 6.5), (1, 5.5)):
            o[i] = (mul(s2, n, ct), f(y + f(st * n)), mul(-c2, n, ct))
        for i in range(3):
            p0 = s.sample(12 + 2 * i)
            rot = f(r1 + f(wrap(f(p0[1] - a5[1])) * DEG))
            ss, cc = sin(rot), cos(rot)
            dd = (i + 1) * 2.0
            o[3 + i] = (mul(-f(f(s1 * 1.5) + f(ss * dd)), ct),
                        p0[0] - a5[0] - f(f(dd + 1.5) * st) + 1.5,
                        mul(f(f(c1 * 1.5) + f(cc * dd)), ct))
        return [[s.p[k] + v[k] for k in range(3)] for v in o]

CASES = [((0.5, 20.0, 0.5), 30.0, (0.0, 0.0, 0.0), (60.0, 90.0, 50.0), 3.0, False, 8, (1, 12, 40)),
         ((-10.0, 40.0, 8.0), 200.0, (0.3, -0.1, 0.2), (20.0, 5.0, -15.0), 1.5, True, 3, (1, 9, 25))]
out = ['; Written by test/dragon_flight.py: see there. Do not edit',
       '; cases: {u32 phase, u32 0, f64 pos[3], yaw, vel[3], target[3]}, then per stop {u32 tick, u32 yaw bits, f64 pos[3], vel[3], parts[8][3]}']
for pos, yaw, vel, t, fly, land, phase, stops in CASES:
    out.append(f'    .long {phase}, 0')
    out.append('    .quad ' + ', '.join(hex(q(float(v))) for v in (*pos, yaw, *vel, *t)))
    d = Dragon(pos, yaw, vel)
    for n in range(1, stops[-1] + 1):
        d.tick(t, fly, land)
        if n in stops:
            out.append(f'    .long {n}, {struct.unpack("<I", struct.pack("<f", d.yaw))[0]:#x}')
            out.append('    .quad ' + ', '.join(hex(q(v)) for v in (*d.p, *d.v)))
            for p in d.parts(): out.append('    .quad ' + ', '.join(hex(q(v)) for v in p))
            print(phase, n, d.p, d.yaw)
open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'dragon_flight.inc'), 'w').write('\n'.join(out) + '\n')
