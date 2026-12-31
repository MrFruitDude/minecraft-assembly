#!/usr/bin/env python3
"""Rows for test/t_entwings.s: python3 -I test/wings_ref.py > build/t_entwings/rows.inc
Somebody is seen standing, then moves with a velocity for n ticks and is drawn at a partial tick. The matrices of both
wings, the head and a leg are worked out here from Horizon's formulas: mobs.rs ElytraAnimation, mobs/render.rs
base_transform_at, mobs/anim.rs humanoid, perspective.rs wings_geometry. The camera is at (0, 0, 4)."""
from math import sin, cos, acos, radians, sqrt, pi, copysign, hypot
def mul(a, b): return [[sum(a[i][k]*b[k][j] for k in range(4)) for j in range(4)] for i in range(4)]
def rx(a): c, s = cos(a), sin(a); return [[1,0,0,0],[0,c,-s,0],[0,s,c,0],[0,0,0,1]]
def ry(a): c, s = cos(a), sin(a); return [[c,0,s,0],[0,1,0,0],[-s,0,c,0],[0,0,0,1]]
def rz(a): c, s = cos(a), sin(a); return [[c,-s,0,0],[s,c,0,0],[0,0,1,0],[0,0,0,1]]
def tr(x, y, z): return [[1,0,0,x],[0,1,0,y],[0,0,1,z],[0,0,0,1]]
def sc(x, y, z): return [[x,0,0,0],[0,y,0,0],[0,0,z,0],[0,0,0,1]]
def chain(*m):
    r = m[0]
    for x in m[1:]: r = mul(r, x)
    return r
def part(x, y, z, a, b, c): return chain(tr(x/16, y/16, z/16), rz(c), ry(b), rx(a))
REST = (pi/12, 0, -pi/12)
def target(fly, sneak, v):
    if fly:
        l = sqrt(sum(x*x for x in v))
        k = 1 - (-v[1]/l)**1.5 if v[1] < 0 and l > 0 else 1
        return (pi/12 + (pi/9 - pi/12)*k, 0, -pi/12 + (-pi/2 + pi/12)*k)
    return (2*pi/9, 0.08726646, -pi/4) if sneak else REST
F, S, B = 1, 2, 4                                               # glides, crouches, small
print('.set WR_SIZE, 336\nwing_rows:')
for who, bits, v, n, body, head, pitch, p in (
        ('player', 0, (0,0,0), 1, 0, 0, 0, .5), ('player', S, (0,0,0), 1, 30, 40, 10, .25), ('player', S, (0,0,0), 9, -75, -75, 0, 1),
        ('player', F, (0,-.1,.8), 1, 0, 0, 5, .5), ('player', F, (0,-.1,.8), 4, 10, 15, 5, .75), ('player', F, (.9,-.4,.9), 12, -40, -30, 25, .5),
        ('player', F, (-1.2,.3,.2), 30, 100, 120, -35, .1), ('player', F, (0,-2,0), 15, 0, 0, 80, .5), ('player', F, (.5,0,-.5), 3, 170, -170, 0, 0),
        ('player', F|S, (.3,-.05,.3), 7, -45, -60, 12, .6),
        ('zombie', 0, (0,0,0), 1, 20, 0, 0, .5), ('zombie', S, (0,0,.2), 5, 20, 20, 0, .5), ('zombie', B, (0,0,0), 2, -50, 0, 0, .5),
        ('skeleton', 0, (0,0,0), 1, 0, 0, 0, 1), ('piglin', 0, (0,0,0), 1, 90, 90, 0, 0), ('armor_stand', 0, (0,0,0), 1, 45, 45, 0, .5),
        ('armor_stand', B, (0,0,0), 1, 45, 45, 0, .5)):
    pl = who == 'player'; now = REST; ticks = 0; vw = vn = (0,0,0); pos = prev = (0.,0.,0.)
    if pl:
        for _ in range(n):
            old = now; t = target(bits & F, bits & S, v)
            now = tuple(a + (b - a)*.3 for a, b in zip(now, t))
            ticks = ticks + 1 if bits & F else 0
            vw, vn = vn, v
        ang = [o + (a - o)*p for o, a in zip(old, now)]
    else: ang = REST
    m = tr(0, 0, -4)
    if pl and bits & S: m = mul(m, tr(0, -.125, 0))
    m = mul(m, ry(radians(180 - body)))
    if pl and bits & F:
        s = min((ticks + p)**2/100, 1)
        m = mul(m, rx(radians(s*(-90 - pitch))))
        lx, lz = -sin(radians(head))*cos(radians(pitch)), cos(radians(head))*cos(radians(pitch))
        w = [a + (b - a)*p for a, b in zip(vw, vn)]
        sp, vl = w[0]**2 + w[2]**2, lx*lx + lz*lz
        if sp > 1e-5 and vl > 1e-5:
            m = mul(m, ry(copysign(1, w[0]*lz - w[2]*lx)*acos(min(abs(w[0]*lx + w[2]*lz)/sqrt(sp*vl), 1))))
    m = mul(m, sc(-1, -1, 1))
    if pl: m = mul(m, sc(.9375, .9375, .9375))
    m = mul(m, tr(0, -1.501, 0))
    w = mul(m, tr(0, 0, .125))
    if bits & B: w = chain(w, tr(0, 12.008/16, 0), sc(.5, .5, .5))
    y = 3 if pl and bits & S else 0
    k = 4095/4096                                               # worn things lie a hair closer to the camera (LF_WORN)
    w = mul(sc(k, k, k), w)
    L, R = mul(w, part(5, y, 0, ang[0], ang[1], ang[2])), mul(w, part(-5, y, 0, ang[0], -ang[1], -ang[2]))
    # what the wings hang from: the head looks up, the legs walk slower the faster it goes; LIMB 3, both speeds 1
    slow = max((sum(x*x for x in v)/.2)**3, 1) if bits & F else 1
    d = radians((head - body + 180) % 360 - 180)
    H = mul(m, part(0, 4.2 if bits & S else 0, 0, -pi/4 if bits & F else radians(pitch), d, 0))
    G = mul(m, part(-1.9, 12, 4 if bits & S else 0, cos((2 + p)*.6662)*1.4/slow, .005, .005))
    print(f'    .asciz "minecraft:{who}"\n    .space {32 - len(who) - 11}\n    .long {bits}, {n}\n    .float {float(body)}, {float(head)}, {float(pitch)}, {p}\n    .double ' + ','.join(map(repr, map(float, v))))
    for q in (L, R, H, G): print('    .float ' + ','.join(f'{q[i][j]:.8f}' for j in range(4) for i in range(4)))
print('wing_rows_end:')
