# Writes test/potfx_cases.inc for test/t_potfx.s: python3 test/gen_potfx.py. A model of its own of items/potions.rs effects_on_death,
# spawn_cobwebs_around and mobs.rs infested_silverfish, with Java's random and 32-bit floats.
import math, struct
F = lambda v: struct.unpack('<f', struct.pack('<f', v))[0]
fb = lambda v: struct.unpack('<I', struct.pack('<f', v))[0]
db = lambda v: struct.unpack('<Q', struct.pack('<d', v))[0]
M = 0x5DEECE66D; K = (1 << 48) - 1
class R:
    def __init__(s, seed): s.s = (seed ^ M) & K
    def n(s, b): s.s = (s.s * M + 11) & K; return s.s >> (48 - b)
    def f(s): return s.n(24) / (1 << 24)
    def i(s, b):
        if b & (b - 1) == 0: return b * s.n(31) >> 31
        while 1:
            v = s.n(31); r = v % b
            if v - r + b - 1 < 1 << 31: return r
SC = 10430.378350470453
T = [F(math.sin(i / SC)) for i in range(65536)]
T[0] = 0.0; T[16384] = 1.0; T[32768] = 0.0; T[49152] = -1.0
sin = lambda a: T[int(a * SC + .5) & 65535] if a >= 0 else -T[int(-a * SC + .5) & 65535]
cos = lambda a: T[int(abs(a) * SC + 16384.5) & 65535]
RAD = struct.unpack('<f', struct.pack('<I', 0x3c8efa35))[0]
PI = F(math.pi); HALF = F(math.pi / 2); TAU = F(math.pi * 2)
def look(pitch, yaw):
    p = F(pitch * RAD); y = F(-yaw * RAD)
    return F(sin(y) * cos(p)), -sin(p), F(cos(y) * cos(p))
def fish(r, l):
    if r.f() > F(.1): return []
    out = []
    for _ in range(1 + r.i(2)):
        a = F(F(r.f() * PI) - HALF); s = F(math.sin(a)); c = F(math.sqrt(F(1 - F(s * s))))
        q = F(a + HALF); b = F(q - F(int(F(q / TAU)) * TAU))
        if b < 0: b = F(b + TAU)
        if b >= PI: c = -c
        k = F(.3); x = F(l[0] * k); y = F(F(l[1] * k) * 1.5); z = F(l[2] * k)
        out.append((F(F(x * c) + F(z * s)), y, F(F(-x * s) + F(z * c))))
    return out
def solid(x, y, z): return y == 59 and (x * 3 + z) % 4 != 0 or y == 60 and x == 1 and z == 1
def webs(r, p):
    want = 2 + r.i(2); got = []
    for _ in range(15):
        at = tuple(c - 1 + r.i(3) for c in p)
        if at not in got and not solid(*at) and solid(at[0], at[1] - 1, at[2]):
            got.append(at)
            if len(got) >= want: break
    return got
o = open('test/potfx_cases.inc', 'w')
o.write('; written by test/gen_potfx.py\n.section __TEXT,__const\n.p2align 3\nCfish:  ; seed, pitch, yaw, count, 0, random after, two velocities\n')
SEED = lambda k: k * 0x9E3779B97F4A7C15 & K    # small seeds in a row draw alike
n = 0; k = 0; two = 0
while n < 60:
    k += 1; seed = SEED(k); r = R(seed)
    if r.f() > F(.1) and k % 40: continue
    pitch = F((k * 37 % 1800) / 10 - 90); yaw = F((k * 113 % 7200) / 10 - 360)
    r = R(seed); v = fish(r, look(pitch, yaw)); two += len(v) == 2
    v2 = (v + [(0, 0, 0)] * 2)[:2]
    o.write(f'    .quad {seed} %% .long {fb(pitch)}, {fb(yaw)}, {len(v)}, 0 %% .quad {r.s}, ' + ', '.join(str(db(c)) for t in v2 for c in t) + '\n'); n += 1
o.write(f'.set NFISH, {n}\nCwebs:  ; seed, block of the feet, count, random after, the places\n')
print('fish', n, 'with two', two); short = 0
for k in range(1, 61):
    seed = SEED(k); p = (k % 7 - 3, 60 if k % 5 else 61, k % 4 - 2); r = R(seed); g = webs(r, p); short += len(g) < 2
    o.write(f'    .quad {seed} %% .long {p[0]}, {p[1]}, {p[2]}, {len(g)} %% .quad {r.s} %% .long ' + ', '.join(str(c) for t in (g + [(0, 0, 0)] * 3)[:3] for c in t) + ', 0\n')
o.write('.set NWEBS, 60\nCwind:  ; seed, radius, 0\n'); print('webs', k, 'fewer than two', short)
for k in range(1, 11):
    seed = SEED(k)
    o.write(f'    .quad {seed} %% .long {fb(F(3 + F(R(seed).f() * 2)))}, 0\n')
o.write('.set NWIND, 10\n.text\n.p2align 2\n')
