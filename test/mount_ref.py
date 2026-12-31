#!/usr/bin/env python3
"""A ridden horse by a second hand: Horizon's equine.rs ridden_step, living.rs travel_in_air and do_move and the jump bar of
mounts.rs in plain Python, for test/t_mount.s. Writes build/t_vehicle/mount_ref.bin. From the author of mount.s and the same
source, so it finds slips, not misreadings."""
import math, os, struct, sys
for d in (os.path.dirname(os.path.abspath(__file__)), os.path.join(os.getcwd(), 'test')): sys.path.append(d)
import vehicle_ref as V
from vehicle_ref import F, fl, sin, cos, RAD, fill, get, solids, meets, collide, SOLID, FRIC, STONE, SLAB, ICE, SOUL
WI, HE, SPEED, STRENGTH, SEAT = F(1.3964844), F(1.6), F(.225), F(.7), F(1.44375)
FWD, BACK, LEFT, RIGHT, JUMP = 1, 2, 4, 8, 16
def pasture():
    V.W.clear(); fill(-30, 0, -30, 30, 0, 30, STONE)
    fill(-6, 1, 6, 6, 1, 14, STONE); fill(-6, 2, 10, 6, 2, 14, STONE); fill(-6, 3, 12, 6, 3, 14, SLAB)    # steps, the last a slab
    fill(-6, 1, 20, 6, 4, 20, STONE)                                                                      # a wall
    fill(10, 0, -30, 30, 0, 30, ICE); fill(-30, 0, -30, -10, 0, 0, SOUL)
    fill(-30, 1, 10, -20, 2, 20, STONE); fill(12, 1, 5, 14, 1, 7, SLAB)
class Horse:
    def __init__(s, p, yaw):
        s.p, s.v, s.yaw = list(p), [0., 0., 0.], yaw; s.ground = False; s.speed = 0.0; s.sup = None
        s.pend = 0.0; s.stand = 0; s.slide = False; s.a = s.ao = 0.0; s.ticks, s.scale, s.was = 0, 0.0, False
    def box(s, p=None):
        p = p or s.p; h = WI / 2; return [p[0] - h, p[1], p[2] - h, p[0] + h, p[1] + HE, p[2] + h]
    def charge(s, now):
        j = 0.0
        if s.ticks < 0:
            s.ticks += 1
            if s.ticks == 0: s.scale = 0.0
        if s.was and not now:
            s.ticks = -10; n = fl(F(s.scale * 100)); j = 1.0 if n >= 90 else F(F(.4) + F(F(F(.4) * n) / 90))
        elif now and not s.was: s.ticks, s.scale = 0, 0.0
        elif s.was: s.ticks += 1; s.scale = F(s.ticks * F(.1)) if s.ticks < 10 else F(F(.8) + F(F(2 / (s.ticks - 9)) * F(.1)))
        s.was = now
        return j
    def on(s, off):
        x, y, z = s.sup if s.sup else (fl(s.p[0]), 0, fl(s.p[2])); return x, fl(s.p[1] - off), z
    def support(s, back=(0., 0.)):                 # checkSupportingBlock: of the blocks under the box the one nearest to it
        b = s.box(); b = [b[0] - back[0], b[1], b[2] - back[1], b[3] - back[0], b[4], b[5] - back[1]]; q = [b[0], b[1] - 1e-6, b[2], b[3], b[1], b[5]]; best = None
        for o in solids(q):
            if not meets(o, q): continue
            k = [fl(o[0]), fl(o[1]), fl(o[2])]; d = sum((k[i] + .5 - s.p[i]) ** 2 for i in range(3))
            if best is None or d < best[0]: best = (d, k)
        return tuple(best[1]) if best else None
    def climb(s, m):                               # Entity.collide with a step of 1
        b = s.box(); r = collide(b, m); fell = m[1] != r[1] and m[1] < 0
        if (fell or s.ground) and (m[0] != r[0] or m[2] != r[2]):
            g = [b[0], b[1] + r[1], b[2], b[3], b[4] + r[1], b[5]] if fell else b
            q = [g[i] + min(m[i], 0) for i in (0, 1, 2)] + [g[i + 3] + max(m[i], 0) for i in range(3)]
            q[1] = g[1] - (0 if fell else F(1e-5)); q[4] = g[4] + 1.0
            hs = {F(y - g[1]) for o in solids(q) if meets(o, q) for y in (o[1], o[4])}
            for h in sorted(h for h in hs if 0 <= h <= 1.0 and h != F(r[1])):
                t = collide(g, [m[0], h, m[2]])
                if t[0] * t[0] + t[2] * t[2] > r[0] * r[0] + r[2] * r[2]: return [t[0], t[1] - (b[1] - g[1]), t[2]]
        return r
    def tick(s, keys, yaw):
        j = s.charge(bool(keys & JUMP))
        if j > 0: s.pend = j; s.slide = True; s.stand = 20
        f = float((keys & 1) - (keys >> 1 & 1)); l = float((keys >> 2 & 1) - (keys >> 3 & 1)); s.ao = s.a
        v = s.v
        for i in range(3):
            if abs(v[i]) < .003: v[i] = 0.0
        s.yaw = yaw; xx = zz = 0.0
        if not (s.ground and s.pend == 0 and s.stand > 0 and not s.slide):
            zz = f if f > 0 else f * .25; xx = l * .5; s.speed = SPEED
            if s.ground and s.pend > 0:
                x, y, z = (fl(c) for c in s.p); k = 1.0
                v[1] = F(F(STRENGTH * s.pend) * k)
                if zz > 0:
                    a = F(yaw * RAD); v[0] += F(F(F(-.4) * sin(a)) * s.pend); v[2] += F(F(F(.4) * cos(a)) * s.pend)
                s.pend = 0.0
        fr = FRIC[get(*s.on(.500001))] if s.ground and get(*s.on(.500001)) in FRIC else F(.6) if s.ground else 1.0
        sp = (F(s.speed * F(F(.21600002) / F(F(fr * fr) * fr))) if fr > F(.6) else s.speed) if s.ground else F(s.speed * F(.1))
        i, n = [xx, 0.0, zz], xx * xx + zz * zz
        if n >= 1e-7:
            if n > 1: q = math.sqrt(n); i = [c / q for c in i]
            i = [c * sp for c in i]; a = F(yaw * RAD); sn, cs = sin(a), cos(a)
            v[0] += i[0] * cs - i[2] * sn; v[2] += i[2] * cs + i[0] * sn
        m = list(v); r = s.climb(m); d2 = sum(c * c for c in r)
        if d2 > 1e-7 or sum(c * c for c in m) - d2 < 1e-7: s.p = [s.p[k] + r[k] for k in range(3)]
        s.ground = m[1] < 0 and r[1] != m[1]; s.sup = (s.support() or s.support((r[0], r[2]))) if s.ground else None
        for k in (0, 2):
            if abs(r[k] - m[k]) >= F(1e-5): v[k] = 0.0
        if r[1] != m[1]: v[1] = 0.0
        k = F(.4) if SOUL in (get(*[fl(c) for c in s.p]), get(*s.on(.500001))) else 1.0
        v[0] *= k; v[2] *= k
        g = F(fr * F(.91)); s.v = [v[0] * g, (v[1] - .08) * F(.98), v[2] * g]
        if s.stand > 0: s.stand -= 1
        t = s.a
        if s.stand > 0: s.a = min(F(F(t + F(F(1 - t) * F(.4))) + F(.05)), 1.0)
        else:
            s.slide = False; u = F(F(F(F(F(.8) * t) * t) * t) - t); s.a = max(F(F(t + F(u * F(.6))) - F(.05)), 0.0)
    def seat(s):
        def turn(z):
            a = F(F(-s.yaw) * RAD); c, n = cos(a), sin(a); return z * n, z * c
        o = s.ao; at = [s.p[0], s.p[1] + SEAT - .6, s.p[2]]; x, z = turn(0.0); at = [at[0] + x, at[1], at[2] + z]
        x, z = turn(-.7 * o); return [at[0] + x, at[1] + .15 * o, at[2] + z]
def wander(t): return [FWD, FWD | LEFT, FWD | JUMP, FWD, RIGHT, BACK, BACK | LEFT, FWD | RIGHT | JUMP, 0, FWD][t // 13 % 10]
def round_(n): return lambda t: F(37.5 + t * n)
RUNS = [
    ((.5, 1., .3), lambda t: FWD, lambda t: 0.0),                              # up the steps, against the wall
    ((.31, 1., -20.2), wander, round_(3.7)), ((-18.3, 1., -15.7), wander, round_(5.3)), ((19.2, 1., -12.4), wander, round_(-6.1)),
    ((1.5, 1., -5.6), lambda t: FWD | (JUMP if 5 < t % 40 < 6 + t // 40 * 2 else 0), round_(2.9)),
    ((-25.4, 6.3, 15.2), lambda t: FWD if t > 30 else 0, lambda t: -91.5), ((3.2, 1., -14.6), lambda t: JUMP if 10 < t < 13 else FWD if t > 12 else 0, lambda t: 90.0),
    ((13.1, 1., 1.3), lambda t: FWD if t % 30 < 25 else BACK, lambda t: 4.0),
    ((-9.4, 1., -8.2), wander, round_(9.1)), ((9.3, 1., 9.1), wander, round_(-8.7)), ((-2.2, 1., 3.1), lambda t: FWD | LEFT | (JUMP if t % 23 < 9 else 0), round_(4.4))]
if __name__ == '__main__':
    pasture(); W = V.W; N = 300; out = bytearray(struct.pack('<I', len(W)))
    for (x, y, z), t in W.items(): out += struct.pack('<4i', x, y, z, t)
    out += struct.pack('<I', len(RUNS))
    for p, keys, yaw in RUNS:
        h, rec, top = Horse(p, yaw(0)), [], 0
        for t in range(N):
            h.tick(keys(t), yaw(t)); top = max(top, h.p[1])
            if max(abs(h.p[0]), abs(h.p[2])) > 27: break                                                  # the floor ends there
            rec.append(struct.pack('<9dfffIII', *h.p, *h.v, *h.seat(), yaw(t), h.a, h.scale, keys(t), h.ground, h.stand))
        out += struct.pack('<3dII', *p, len(rec), 0) + b''.join(rec)
        print([round(c, 3) for c in h.p], 'top', round(top, 3), len(rec), 'ticks')
    os.makedirs('build/t_vehicle', exist_ok=True); open('build/t_vehicle/mount_ref.bin', 'wb').write(out); print(len(out), 'bytes')
