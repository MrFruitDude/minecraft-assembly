#!/usr/bin/env python3
"""Boats and minecarts by a second hand: the rules of Horizon's boats/mod.rs and minecarts.rs in plain Python, for
test/t_vehicle.s. Writes build/t_vehicle/boat_ref.bin and cart_ref.bin: the blocks, then every scenario tick by tick,
floats as raw bits.
It was written by the author of vehicle.s from the same source, so it finds slips, not misreadings.
"""
import math, os, struct, sys
F = lambda x: struct.unpack('<f', struct.pack('<f', x))[0]
SCALE = 10430.378350470453
TAB = [F(math.sin(i / SCALE)) for i in range(65536)]
TAB[0] = 0.0; TAB[16384] = 1.0; TAB[32768] = 0.0; TAB[49152] = -1.0
def sin(a): return TAB[int(a * SCALE + .5) & 65535] if a >= 0 else -TAB[int(-a * SCALE + .5) & 65535]
def cos(a): return TAB[int(abs(a) * SCALE + 16384.0 + .5) & 65535]
RAD = struct.unpack('<f', struct.pack('<I', 0x3c8efa35))[0]
fl, ce = math.floor, math.ceil
AIR, STONE, SLAB, WATER, ICE, WATER1, WEB, SOUL, POWDER = 0, 1, 2, 3, 4, 5, 14, 16, 26
SOLID = {STONE: 1.0, SLAB: .5, ICE: 1.0, SOUL: .875}
FRIC = {STONE: F(.6), SLAB: F(.6), ICE: F(.98), SOUL: F(.6)}
LEVEL = {WATER: 8, **{WATER1 + i: 7 - i for i in range(7)}}
W = {}
def fill(x0, y0, z0, x1, y1, z1, s):
    for x in range(x0, x1 + 1):
        for y in range(y0, y1 + 1):
            for z in range(z0, z1 + 1): W[x, y, z] = s
get = lambda x, y, z: W.get((x, y, z), 0)
def own(p): return F(LEVEL.get(get(*p), 0) / 9)
def height(x, y, z):
    s = get(x, y, z)
    if s not in LEVEL: return None
    return (1.0 if get(x, y + 1, z) in LEVEL else own((x, y, z))), LEVEL[s] == 8
WI, HE = 1.375, .5625
def box(p): return [p[0] - WI / 2, p[1], p[2] - WI / 2, p[0] + WI / 2, p[1] + HE, p[2] + WI / 2]
def solids(b):
    out = []
    for x in range(fl(b[0]) - 1, ce(b[3]) + 1):
        for y in range(fl(b[1]) - 2, ce(b[4]) + 1):
            for z in range(fl(b[2]) - 1, ce(b[5]) + 1):
                h = SOLID.get(get(x, y, z))
                if h: out.append([x, y, z, x + 1., y + h, z + 1.])
    return out
EXTRA = []
def meets(a, b, e=0.0): return all(min(a[i + 3], b[i + 3]) - max(a[i], b[i]) > e for i in range(3))
def collide(b, v):
    q = [b[i] + min(v[i], 0) for i in range(3)] + [b[i + 3] + max(v[i], 0) for i in range(3)]
    s = [o for o in solids(q) if meets(o, q)] + EXTRA
    b, r = list(b), list(v)
    order = [1, 2, 0] if abs(v[0]) < abs(v[2]) else [1, 0, 2]
    for a in order:
        d = r[a]
        if d == 0: continue
        for o in s:
            if abs(d) < 1e-7: d = 0.0; break
            if any(not (b[i + 3] - 1e-7 > o[i] and b[i] + 1e-7 < o[i + 3]) for i in range(3) if i != a): continue
            if d > 0 and o[a] - b[a + 3] >= -1e-7: d = min(d, o[a] - b[a + 3])
            if d < 0 and o[a + 3] - b[a] <= 1e-7: d = max(d, o[a + 3] - b[a])
        r[a] = d; b[a] += d; b[a + 3] += d
    return r
def flow(x, y, z):
    o, vx, vz = own((x, y, z)), 0.0, 0.0
    for dx, dz in ((0, -1), (1, 0), (0, 1), (-1, 0)):
        n = (x + dx, y, z + dz); h = own(n); g = 0.0
        if h == 0:
            if get(*n) not in SOLID:
                h = own((n[0], y - 1, n[2]))
                if h > 0: g = F(o - F(h - F(.8888889)))
        else: g = F(o - h)
        if g: vx += F(dx * g); vz += F(dz * g)
    l = math.sqrt(vx * vx + vz * vz)
    return (vx / l, vz / l) if l >= 1e-5 else (0.0, 0.0)
class Boat:
    def __init__(s, p, yaw):
        s.p, s.v, s.yaw, s.dr, s.st, s.known = list(p), [0., 0., 0.], yaw, 0.0, 4, False
        s.wl = s.last = 0.0; s.lf = 0.0; s.inp = 0; s.stuck = [0., 0., 0.]; s.ground = False
    def status(s):
        b = box(s.p); my = b[4] + .001; under = False
        X, Z = range(fl(b[0]), ce(b[3])), range(fl(b[2]), ce(b[5]))
        for x in X:
            for y in range(fl(b[4]), ce(my)):
                for z in Z:
                    h = height(x, y, z)
                    if h and my < F(y + h[0]):
                        if not h[1]: s.wl = b[4]; return 2
                        under = True
        if under: s.wl = b[4]; return 1
        s.wl = -sys.float_info.max; inw = False
        for x in X:
            for y in range(fl(b[1]), ce(b[1] + .001)):
                for z in Z:
                    h = height(x, y, z)
                    if h:
                        l = F(y + h[0]); s.wl = max(s.wl, l); inw |= b[1] < l
        if inw: return 0
        g = [b[0], b[1] - .001, b[2], b[3], b[1], b[5]]; f, n = 0.0, 0
        x0, x1, y0, y1, z0, z1 = [t for i in range(3) for t in (fl(g[i]) - 1, ce(g[i + 3]) + 1)]
        for x in range(x0, x1):
            for z in range(z0, z1):
                e = (x in (x0, x1 - 1)) + (z in (z0, z1 - 1))
                if e == 2: continue
                for y in range(y0, y1):
                    if e == 1 and y in (y0, y1 - 1): continue
                    t = get(x, y, z)
                    if t in SOLID and meets([x, y, z, x + 1., y + SOLID[t], z + 1.], g, 1e-7): f = F(f + FRIC[t]); n += 1
        if n and f > 0: s.lf = F(f / n); return 3
        return 4
    def fluids(s):
        b = box(s.p); b = [t + .001 for t in b[:3]] + [t - .001 for t in b[3:]]; a = [0., 0.]; top = 0.0
        for x in range(fl(b[0]), ce(b[3])):
            for y in range(fl(b[1]), ce(b[4])):
                for z in range(fl(b[2]), ce(b[5])):
                    h = height(x, y, z)
                    if not h or y + h[0] < b[1]: continue
                    top = max(top, y + h[0] - s.p[1]); f = flow(x, y, z); k = top if top < .4 else 1.0
                    a[0] += f[0] * k; a[1] += f[1] * k
        l2 = a[0] * a[0] + a[1] * a[1]
        if l2 < F(1e-5): return
        l = math.sqrt(l2); i = [a[0] / l * .014, a[1] / l * .014]
        n = math.sqrt(i[0] * i[0] + i[1] * i[1])
        if (s.v[0] + i[0]) ** 2 + (s.v[2] + i[1]) ** 2 < 9e-6 and F(1e-5) < n < .0045000000000000005:
            i = [i[0] / n * .0045000000000000005, i[1] / n * .0045000000000000005]
        s.v[0] += i[0]; s.v[2] += i[1]
    def above(s):
        b = box(s.p); y1 = ce(b[4] - s.last)
        for y in range(fl(b[4]), y1):
            m = 0.0
            for x in range(fl(b[0]), ce(b[3])):
                for z in range(fl(b[2]), ce(b[5])):
                    h = height(x, y, z)
                    if h: m = max(m, h[0])
            if m < 1: return F(y + m)
        return F(y1 + 1)
    def tick(s, keys, drive=True):
        old, had, prev = s.st, s.known, list(s.p); s.known = True; s.st = s.status()
        if not drive: s.inp = 0
        s.fluids(); v = s.v; vs, bu, inv = -.04, 0.0, F(.9)
        if had and old == 4 and s.st < 3:
            s.wl = s.p[1] + HE; t = F(s.above() - HE) + .101
            q = box([s.p[0], t, s.p[2]]); q = [c + 1e-7 for c in q[:3]] + [c - 1e-7 for c in q[3:]]
            if not any(meets(o, q) for o in solids(q)): s.p[1] = t; v[1] = 0.0
            s.st = 0
        else:
            if s.st == 0: bu = (s.wl - s.p[1]) / HE
            elif s.st == 2: vs = -7e-4
            elif s.st == 1: bu = F(.01); inv = F(.45)
            elif s.st == 3:
                inv = s.lf
                if drive: s.lf = F(s.lf / 2)
            v[0] *= inv; v[1] += vs; v[2] *= inv; s.dr = F(s.dr * inv)
            if bu > 0: v[1] = (v[1] + bu * (.04 / .65)) * .75
        if drive:
            l, r, u, d = [bool(s.inp >> i & 1) for i in range(4)]; a = 0.0
            if l: s.dr = F(s.dr - 1)
            if r: s.dr = F(s.dr + 1)
            if l != r and not u and not d: a = F(a + F(.005))
            s.yaw = F(s.yaw + s.dr)
            if u: a = F(a + F(.04))
            if d: a = F(a - F(.005))
            v[0] += F(sin(F(-s.yaw * RAD)) * a); v[2] += F(cos(F(s.yaw * RAD)) * a)
        m = list(v)
        if sum(c * c for c in s.stuck) > 1e-7: m = [v[i] * s.stuck[i] for i in range(3)]; s.stuck = [0., 0., 0.]; v[:] = [0., 0., 0.]
        r = collide(box(s.p), m); l2 = r[0] * r[0] + r[1] * r[1] + r[2] * r[2]
        if l2 > 1e-7 or m[0] * m[0] + m[1] * m[1] + m[2] * m[2] - l2 < 1e-7: s.p = [s.p[i] + r[i] for i in range(3)]
        s.ground = m[1] < 0 and r[1] != m[1]; s.last = v[1]
        for i in (0, 2):
            if abs(r[i] - m[i]) >= F(1e-5): v[i] = 0.0
        if r[1] != m[1]: v[1] = 0.0
        def cells(p):
            b = box(p); e = F(1e-5)
            return [range(fl(b[i] + e), fl(b[i + 3] - e) + 1) for i in range(3)]
        A, B = cells(prev), cells(s.p)
        for k, C in enumerate((A, B)):
            if k and prev == s.p: break
            for x in C[0]:
                for y in C[1]:
                    for z in C[2]:
                        if k and x in A[0] and y in A[1] and z in A[2]: continue
                        t = get(x, y, z)
                        if t == POWDER: s.stuck = [F(.9), 1.5, F(.9)]
                        elif t == WEB: s.stuck = [.25, F(.05), .25]
        s.inp = keys
def world():
    fill(-30, 0, -30, 30, 0, 30, STONE)
    fill(-28, -4, -28, -6, -4, 28, STONE); fill(-28, -3, -28, -6, 0, 28, WATER)      # a lake, its surface at 8/9
    fill(4, 0, -28, 12, 0, 28, ICE)
    fill(16, 1, -28, 16, 4, 28, STONE)                                                # a wall
    for i, x in enumerate(range(18, 25)): fill(x, 1, 10, x, 1, 14, WATER + 0 if i == 0 else WATER1 + i - 1)
    fill(18, 1, 9, 25, 2, 9, STONE); fill(18, 1, 15, 25, 2, 15, STONE)
    fill(18, 1, -20, 25, 5, -12, WATER1)                                              # deep running water
    fill(-2, 1, 20, 0, 1, 22, WEB); fill(-2, 1, -22, 0, 2, -20, POWDER)
L, R, U, D = 1, 2, 4, 8
def turns(t): return [U, U | L, U, U | R, R, L, D, D | R, U, 0][t // 17 % 10]
SCEN = [
    ((-17.3, 3.2, 1.7), 33.5, turns, True), ((-17.5, 1.5, -20.25), 0.0, lambda t: 0, False),
    ((6.4, 1.6, -20.3), -12.0, lambda t: U | (R if t % 40 < 4 else 0), True), ((2.1, 1.0, 3.3), -88.0, lambda t: U, True),
    ((-12.2, .4, 9.6), -95.0, lambda t: U, True), ((-15.5, -2.8, 12.3), 200.0, turns, True),
    ((19.7, 1.4, 12.4), 10.0, lambda t: 0, False), ((-1.2, 1.3, 14.1), 3.0, lambda t: U, True),
    ((21.6, 1.7, -16.2), 40.0, turns, True)]
# ---------------------------------------------------------------- minecarts
# rails: state 40 + shape, 50 + shape a powered rail that is on, 60 + shape one that is off
NS, EW, AE, AW, AN, AS, SE, SW, NW, NE = range(10)
EXITS = [((0, 0, -1), (0, 0, 1)), ((-1, 0, 0), (1, 0, 0)), ((-1, -1, 0), (1, 0, 0)), ((-1, 0, 0), (1, -1, 0)),
         ((0, 0, -1), (0, -1, 1)), ((0, -1, -1), (0, 0, 1)), ((0, 0, 1), (1, 0, 0)), ((0, 0, 1), (-1, 0, 0)),
         ((0, 0, -1), (-1, 0, 0)), ((0, 0, -1), (1, 0, 0))]
PLAIN, CHEST, FURN = 0, 1, 2
CW, CH = F(.98), F(.7)
def rail(x, y, z):
    t = get(x, y, z); return (t % 10, t // 10 - 4) if t >= 40 else None
def under(x, y, z):
    x, y, z = fl(x), fl(y), fl(z)
    return (x, y - 1, z) if rail(x, y - 1, z) else (x, y, z)
def line(p, sh):
    (a, b), h = EXITS[sh], (.5, .0625, .5)
    s0 = [p[i] + h[i] + a[i] * .5 for i in range(3)]; s1 = [p[i] + h[i] + b[i] * .5 for i in range(3)]
    return s0, [s1[0] - s0[0], (s1[1] - s0[1]) * 2, s1[2] - s0[2]]
def along(p, s0, d, x, z):
    if d[0] == 0: return z - p[2]
    if d[2] == 0: return x - p[0]
    return ((x - s0[0]) * d[0] + (z - s0[2]) * d[2]) * 2
def railpos(x, y, z):
    p = under(x, y, z); r = rail(*p)
    if not r: return None
    s0, d = line(p, r[0]); t = along(p, s0, d, x, z); o = [s0[i] + d[i] * t for i in range(3)]
    if d[1] < 0: o[1] += 1
    elif d[1] > 0: o[1] += .5
    return o
CARTS = []
class Cart:
    def __init__(s, p, v=(0., 0., 0.), kind=PLAIN, ridden=False, water=False, lean=(0., 0.), push=None, load=0):
        s.p, s.v, s.kind, s.ridden, s.water, s.lean = list(p), list(v), kind, ridden, water, lean
        s.yaw = 0.0; s.flip = False; s.ground = False; s.fuel = 3600 if push else 0; s.push = list(push or (0., 0., 0.)); s.load = load
    def box(s, p=None):
        p = p or s.p; return [p[0] - CW / 2, p[1], p[2] - CW / 2, p[0] + CW / 2, p[1] + CH, p[2] + CW / 2]
    def move(s, m):
        others = [c.box() for c in CARTS if c is not s]; n = [t - 2 for t in s.box()[:3]] + [t + 2 for t in s.box()[3:]]
        global EXTRA; EXTRA = [o for o in others if meets(o, n)] if any(m) else []
        r = collide(s.box(), m); l2 = sum(c * c for c in r)
        if l2 > 1e-7 or sum(c * c for c in m) - l2 < 1e-7: s.p = [s.p[i] + r[i] for i in range(3)]
        s.ground = m[1] < 0 and r[1] > m[1]
        for i in (0, 2):
            if abs(r[i] - m[i]) >= 1e-5: s.v[i] = 0.0
        if r[1] != m[1]: s.v[1] = 0.0
        EXTRA = []
    def cap(s):
        b = .2 if s.water else .4
        return b * (.75 if s.water else .5) if s.kind == FURN else b
    def slow(s):
        v = s.v; w = F(.95)
        if s.kind == CHEST:
            f = 0.0
            for n in [64] * (s.load // 64) + ([s.load % 64] if s.load % 64 else []): f = F(f + F(n / 64))
            sig = fl(F(F(f / 27) * 14)) + (f > 0); k = F(F(.98) + F((15 - sig) * F(.001)))
            if s.water: k = F(k * w)
            return [v[0] * k, 0.0, v[2] * k]
        x, z = v[0], v[2]
        if s.kind == FURN:
            q = s.push
            if q[0] * q[0] + q[1] * q[1] + q[2] * q[2] > 1e-7:
                if q[0] * q[0] + q[2] * q[2] > 1e-4 and x * x + z * z > .001:
                    dot = q[0] * v[0] + q[1] * v[1] + q[2] * v[2]; inv = 1 / (v[0] * v[0] + v[1] * v[1] + v[2] * v[2])
                    pr = [v[i] * dot * inv for i in range(3)]; l = math.sqrt(pr[0] * pr[0] + pr[1] * pr[1] + pr[2] * pr[2])
                    pr = [c / l for c in pr] if l >= F(1e-5) else [0., 0., 0.]
                    ln = math.sqrt(q[0] * q[0] + q[1] * q[1] + q[2] * q[2]); s.push = [c * ln for c in pr]
                x, z = x * .8 + s.push[0], z * .8 + s.push[2]
                if s.water: x, z = x * .1, z * .1
            else: x, z = x * .98, z * .98
        k = .997 if s.ridden else .96; x, z = x * k, z * k
        if s.water: x, z = x * w, z * w
        return [x, 0.0, z]
    def track(s, pos, r):
        sh, pw = r; v = s.v; old = railpos(*s.p); on, off = pw == 1, pw == 2; g = .0078125 * .2 if s.water else .0078125
        if sh == AE: v[0] -= g
        if sh == AW: v[0] += g
        if sh == AN: v[2] += g
        if sh == AS: v[2] -= g
        y = pos[1] + (1. if AE <= sh <= AS else 0.); e0, e1 = EXITS[sh]
        xd, zd = float(e1[0] - e0[0]), float(e1[2] - e0[2]); l = math.sqrt(xd * xd + zd * zd)
        if v[0] * xd + v[2] * zd < 0: xd, zd = -xd, -zd
        hor = lambda: math.sqrt(s.v[0] * s.v[0] + s.v[2] * s.v[2])
        pw_ = min(hor(), 2.0); s.v = v = [pw_ * xd / l, v[1], pw_ * zd / l]
        if s.ridden and any(s.lean) and v[0] ** 2 + v[2] ** 2 < .01: v[0] += s.lean[0] * .001; v[2] += s.lean[1] * .001; off = False
        if off: s.v = v = [0., 0., 0.] if hor() < .03 else [v[0] * .5, 0., v[2] * .5]
        s0, d = line(pos, sh); t = along(pos, s0, d, s.p[0], s.p[2]); s.p = [s0[0] + d[0] * t, y, s0[2] + d[2] * t]
        k, m = .75 if s.ridden else 1.0, s.cap(); cl = lambda c: max(-m, min(m, c)); s.move([cl(k * v[0]), 0.0, cl(k * v[2])])
        for e in (e0, e1):
            if e[1] and fl(s.p[0]) - pos[0] == e[0] and fl(s.p[2]) - pos[2] == e[2]: s.p[1] += e[1]; break
        s.v = s.slow(); new = railpos(*s.p)
        if new and old:
            sp, h = (old[1] - new[1]) * .05, hor()
            if h > 0: s.v[0] *= (h + sp) / h; s.v[2] *= (h + sp) / h
            s.p[1] = new[1]
        dx, dz = fl(s.p[0]) - pos[0], fl(s.p[2]) - pos[2]
        if dx or dz: h = hor(); s.v = [h * dx, s.v[1], h * dz]
        if on:
            h = hor(); solid = lambda x, z: get(x, pos[1], z) == STONE
            if h > .01: s.v[0] += s.v[0] / h * .06; s.v[2] += s.v[2] / h * .06
            elif sh == EW: s.v[0] = .02 if solid(pos[0] - 1, pos[2]) else -.02 if solid(pos[0] + 1, pos[2]) else s.v[0]
            elif sh == NS: s.v[2] = .02 if solid(pos[0], pos[2] - 1) else -.02 if solid(pos[0], pos[2] + 1) else s.v[2]
    def derail(s):
        m = s.cap(); v = s.v; v[0] = max(-m, min(m, v[0])); v[2] = max(-m, min(m, v[2]))
        if s.ground: s.v = v = [c * .5 for c in v]
        s.move(list(v)); v = s.v; f = F(.4) if get(fl(s.p[0]), fl(s.p[1]), fl(s.p[2])) == SOUL else 1.0
        if f == 1.0 and get(fl(s.p[0]), fl(s.p[1] - .500001), fl(s.p[2])) == SOUL: f = F(.4)
        v[0] *= f; v[2] *= f
        if not s.ground: s.v = [c * F(.95) for c in v]
    def tick(s):
        prev, py = list(s.p), s.yaw; s.v[1] -= .005 if s.water else .04; pos = under(*s.p); r = rail(*pos)
        if r: s.track(pos, r)
        else: s.derail()
        xd, zd = prev[0] - s.p[0], prev[2] - s.p[2]
        if xd * xd + zd * zd > .001:
            s.yaw = F(math.atan2(zd, xd) * 180.0 / math.pi)
            if s.flip: s.yaw = F(s.yaw + 180)
        d = F(F(F(s.yaw - py) + 180) % 360.0 - 180)
        if not -170 <= d < 170: s.yaw = F(s.yaw + 180); s.flip = not s.flip
        s.yaw = F(math.fmod(s.yaw, 360.0))
    def bump(s):
        q = s.box(); w = F(.2); q = [q[0] - w, q[1], q[2] - w, q[3] + w, q[4], q[5] + w]; k = F(.1)
        for o in CARTS:
            if o is s or not meets(q, o.box()): continue
            dx, dz = s.p[0] - o.p[0], s.p[2] - o.p[2]; dd = dx * dx + dz * dz
            if dd < F(1e-4): continue
            d = math.sqrt(dd); pw = min(1 / d, 1.0); xa, za = dx / d * pw * k * .5, dz / d * pw * k * .5
            r = 1 / math.sqrt(dd); nx, nz = dx * r, dz * r; a = F(o.yaw * RAD); c, n = cos(a), sin(a); r = 1 / math.sqrt(c * c + n * n)
            if abs(nx * (c * r) + nz * (n * r)) < F(.8): continue
            t, m = o.v, s.v; ft, fo = o.kind == FURN, s.kind == FURN
            if fo and not ft: A = [t[0] * .2 + (m[0] - xa), t[1], t[2] * .2 + (m[2] - za)]; B = [m[0] * .95, m[1], m[2] * .95]
            elif ft and not fo: A = [t[0] * .95, t[1], t[2] * .95]; B = [m[0] * .2 + (t[0] + xa), m[1], m[2] * .2 + (t[2] + za)]
            else:
                x, z = (m[0] + t[0]) / 2, (m[2] + t[2]) / 2
                A = [t[0] * .2 + (x - xa), t[1], t[2] * .2 + (z - za)]; B = [m[0] * .2 + (x + xa), m[1], m[2] * .2 + (z + za)]
            o.v, s.v = A, B
    def variant(s):
        if s.kind == FURN:
            if s.fuel > 0: s.fuel -= 1
            if s.fuel <= 0: s.push = [0., 0., 0.]
def tracks():
    W.clear(); fill(-30, 0, -30, 30, 0, 30, STONE)
    fill(-20, 1, -20, -4, 1, -20, 40 + EW); fill(-20, 1, -4, -4, 1, -4, 40 + EW)       # a round with a hill, driven on one side
    fill(-20, 1, -20, -20, 1, -4, 40 + NS); fill(-4, 1, -20, -4, 1, -4, 40 + NS)
    W[-20, 1, -20] = 40 + SE; W[-4, 1, -20] = 40 + SW; W[-20, 1, -4] = 40 + NE; W[-4, 1, -4] = 40 + NW
    fill(-14, 1, -20, -10, 1, -20, 50 + EW)
    W[-15, 1, -4] = 40 + AE; W[-14, 2, -4] = 40 + AE; fill(-14, 1, -4, -10, 1, -4, STONE); fill(-13, 2, -4, -11, 2, -4, STONE)
    fill(-13, 3, -4, -11, 3, -4, 40 + EW); W[-10, 2, -4] = 40 + AW; W[-9, 1, -4] = 40 + AW
    W[-4, 1, -12] = 40 + AN; W[-4, 1, -13] = STONE; W[-4, 2, -13] = 40 + NS; W[-4, 1, -14] = 40 + AS
    fill(2, 1, -20, 2, 1, -2, 40 + NS); W[2, 1, -20] = 50 + NS; W[2, 1, -21] = STONE; fill(2, 1, -11, 2, 1, -10, 60 + NS)  # starts from a block, brakes
    fill(6, 1, -20, 24, 1, -20, 40 + EW); W[25, 1, -20] = STONE                        # against a wall
    fill(6, 1, -15, 14, 1, -15, 40 + EW)                                               # ends on the floor, then soul sand
    fill(18, 0, -16, 22, 0, -14, SOUL)
    fill(6, 5, -8, 14, 5, -8, 40 + EW); fill(6, 4, -8, 14, 4, -8, STONE)               # ends in the air
    W[8, 1, 0] = 60 + EW; fill(6, 1, 0, 7, 1, 0, 40 + EW); fill(9, 1, 0, 14, 1, 0, 40 + EW)
    W[6, 1, 6] = 40 + EW
    for i in range(6): W[7 + i, 1, 6 + i] = 40 + SW; W[7 + i, 1, 7 + i] = 40 + NE         # a staircase of bends
    fill(-20, 1, 6, -4, 1, 6, 40 + EW); fill(-12, 1, 6, -10, 1, 6, 50 + EW)
def turned(c, yaw): c.yaw = yaw; return c
RUNS = [
    [Cart((-17.5, 1.0625, -19.5), (.2, 0., 0.))], [Cart((-17.5, 1.0625, -19.5), (.2, 0., 0.), ridden=True, lean=(.6, .8))],
    [Cart((-17.5, 1.0625, -19.5), (.2, 0., 0.), CHEST, load=700)], [Cart((-17.5, 1.0625, -19.5), (.2, 0., 0.), FURN, push=(1.3, 0., .2))],
    [Cart((-17.5, 1.0625, -19.5), (.2, 0., 0.), water=True)], [Cart((-6.5, 1.0625, -19.5), (-.1, 0., 0.), FURN, push=(-2., 0., .7), water=True)],
    [Cart((2.5, 1.0625, -19.5))], [Cart((2.5, 1.0625, -4.5), (0., 0., -.39))], [Cart((2.5, 1.0625, -9.6), (0., 0., .02), ridden=True, lean=(0., 1.))],
    [Cart((8.5, 1.0625, -19.5), (.9, 0., .3))], [Cart((8.5, 1.0625, -14.5), (2.5, 0., 0.))], [Cart((8.5, 5.0625, -7.5), (.6, 0., 0.), ridden=True)],
    [Cart((8.5, 5.0625, -7.5), (.6, 0., 0.), CHEST, load=65, water=True)],
    [Cart((9.2, 1.5, .7), (-.2, 0., .1))], [Cart((6.5, 1.0625, 6.5), (.3, 0., .1))], [Cart((27.5, 6.3, 27.5), (.05, 0., -.31))],
    [turned(Cart((8.5, 1.0625, -19.5), (.4, 0., 0.)), 0.), turned(Cart((13.5, 1.0625, -19.5)), 0.)],
    [turned(Cart((8.5, 1.0625, -19.5), (.4, 0., 0.), FURN, push=(1., 0., 0.)), 0.), turned(Cart((11.5, 1.0625, -19.5), kind=CHEST, load=30), 0.), turned(Cart((12.6, 1.0625, -19.5)), 180.)],
    [turned(Cart((-17.5, 1.0625, 6.5), (.4, 0., 0.)), 0.), turned(Cart((-7.5, 1.0625, 6.5), (-.4, 0., 0.), FURN, push=(-1., 0., 0.)), 0.), turned(Cart((-6., 1.0625, 6.5)), 90.)]]
def carts():
    global CARTS
    tracks(); out = bytearray(struct.pack('<I', len(W)))
    for (x, y, z), t in W.items(): out += struct.pack('<4i', x, y, z, t)
    out += struct.pack('<I', len(RUNS)); N = 300
    for run in RUNS:
        CARTS = run; out += struct.pack('<II', len(run), N); kinds = set()
        for c in run: out += struct.pack('<11dfIIII', *c.p, *c.v, *c.lean, *c.push, c.yaw, c.kind, c.ridden, c.water, c.load)
        for t in range(N):
            for c in run:
                c.tick()
                r = rail(*under(*c.p)); kinds.add(r)
                if len(run) > 1: c.bump()
                c.variant()
                out += struct.pack('<6dfI', *c.p, *c.v, c.yaw, c.ground | c.flip << 1)
        print([[round(q, 3) for q in c.p] + [round(c.yaw, 1)] for c in run], len(kinds), 'rails', '' if None not in kinds else 'and none')
    open('build/t_vehicle/cart_ref.bin', 'wb').write(out); print(len(out), 'bytes')
if __name__ == '__main__':
    world(); out = bytearray(struct.pack('<I', len(W)))
    for (x, y, z), t in W.items(): out += struct.pack('<4i', x, y, z, t)
    out += struct.pack('<I', len(SCEN)); seen = set()
    for p, yaw, keys, drive in SCEN:
        b = Boat(p, yaw); out += struct.pack('<3dfII', *p, yaw, drive, 300); s1 = []
        for t in range(300):
            k = keys(t); b.tick(k, drive); s1.append(b.st)
            out += struct.pack('<6dffIII', *b.p, *b.v, b.yaw, b.dr, b.st, k, b.ground)
        seen |= set(s1); print([round(c, 3) for c in b.p], round(b.yaw, 1), 'statuses', sorted(set(s1)))
    os.makedirs('build/t_vehicle', exist_ok=True); open('build/t_vehicle/boat_ref.bin', 'wb').write(out)
    print(len(out), 'bytes; statuses met', sorted(seen))
    carts()
