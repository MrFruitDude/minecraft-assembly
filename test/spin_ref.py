#!/usr/bin/env python3
"""Rows for test/t_entspin.s: python3 -I test/spin_ref.py > build/t_entspin/rows.inc
A player in a Riptide spin: the matrices of both boxes, worked out from Horizon's formulas:
mobs/render.rs base_transform_at, game/interface/perspective.rs spin_attack_geometry. The camera is at (0, 0, 4)."""
from math import sin, cos, acos, radians, sqrt, copysign
def mul(a, b): return [[sum(a[i][k]*b[k][j] for k in range(4)) for j in range(4)] for i in range(4)]
def rx(a): c, s = cos(radians(a)), sin(radians(a)); return [[1,0,0,0],[0,c,-s,0],[0,s,c,0],[0,0,0,1]]
def ry(a): c, s = cos(radians(a)), sin(radians(a)); return [[c,0,s,0],[0,1,0,0],[-s,0,c,0],[0,0,0,1]]
def rz(a): c, s = cos(radians(a)), sin(radians(a)); return [[c,-s,0,0],[s,c,0,0],[0,0,1,0],[0,0,0,1]]
def tr(x, y, z): return [[1,0,0,x],[0,1,0,y],[0,0,1,z],[0,0,0,1]]
def sc(x, y, z): return [[x,0,0,0],[0,y,0,0],[0,0,z,0],[0,0,0,1]]
SPIN, FLY, SNEAK = 1, 2, 4
BED = {1: (270, 0, -1), 2: (90, 0, 1), 3: (0, -1, 0), 4: (180, 1, 0)}
print('.set RW_SIZE, 208\nspin_rows:')
for bits, bed, death, age, p, body, head, pitch0, pitch1, v, swim in (
        (SPIN, 0, 0, 10, 1, 30, 30, 0, 0, (0,0,0), 0), (SPIN, 0, 0, 0, 0, 0, 0, 0, 0, (0,0,0), 0),
        (SPIN, 0, 0, 7, .25, -120, -100, -30, -50, (0,1,0), 0), (SPIN, 0, 0, 1234, .5, 75, 75, 90, 90, (0,-1,0), 0),
        (SPIN|SNEAK, 0, 0, 3, .75, 10, 0, 12, 20, (0,0,0), 0), (SPIN|FLY, 0, 0, 5, .5, 40, 55, -20, -10, (.6,.2,.9), 0),
        (SPIN|FLY, 0, 0, 5, .5, 40, 40, -20, -10, (0,0,0), 0), (SPIN, 5, 0, 10, 1, 30, 30, 0, 0, (0,0,0), 0),
        (SPIN, 1, 0, 4, .5, 30, 30, 15, 15, (0,0,0), 0), (SPIN, 0, 8, 6, .5, 30, 30, 15, 15, (0,0,0), 0),
        (SPIN, 0, 0, 6, .5, -30, -30, 15, 25, (0,0,0), .6), (0, 0, 0, 6, .5, 30, 30, 15, 15, (0,0,0), 0)):
    m = tr(0, 0, -4)
    if bed in BED:                                              # towards the pillow, by the eyes of one who stands
        _, x, z = BED[bed]; m = mul(m, tr(-x*1.52, 0, -z*1.52))
    if not bed:
        if bits & SNEAK: m = mul(m, tr(0, -.125, 0))
        m = mul(m, ry(180 - body))
    pitch = pitch0 + (pitch1 - pitch0)*p
    if death: m = mul(m, rz(min(sqrt((death + p - 1)/20*1.6), 1)*90))
    elif bits & SPIN: m = mul(mul(m, rx(-90 - pitch)), ry((age + p)*-75))
    if bits & FLY:                                              # only the roll is left of the glide
        lx, lz = -sin(radians(head))*cos(radians(pitch)), cos(radians(head))*cos(radians(pitch))
        sp, vl = v[0]**2 + v[2]**2, lx*lx + lz*lz
        if sp > 1e-5 and vl > 1e-5:
            a = copysign(1, v[0]*lz - v[2]*lx)*acos(min(abs(v[0]*lx + v[2]*lz)/sqrt(sp*vl), 1))
            m = mul(m, ry(a*57.29577951308232))
    elif swim: m = mul(m, rx(swim*-90))
    m = mul(mul(mul(m, sc(-1, -1, 1)), sc(.9375, .9375, .9375)), tr(0, -1.501, 0))
    if bed == 5:                                                # mobs/render_pose_tests.rs: (Sleeping, 0, 30.0, SPINNING)
        for q, want in (((0, 1.501, 0), (0, 0, 0)), ((0, .501, 0), (0, 0, -.9375)), ((1, 1.501, 0), (.2426, -.9056, 0))):
            got = [sum(m[i][k]*(*q, 1)[k] for k in range(4)) + (4 if i == 2 else 0) for i in range(3)]
            assert all(abs(a - b) < 2e-4 for a, b in zip(got, want)), (got, want)
    out = []
    for i, k in ((0, .75), (1, 1.5)): out.append(mul(mul(m, ry((age + p)*-(45 + (i + 1)*5))), sc(k, k, k)))
    print(f'    .long {bits}, {bed}, {death}, {age}\n    .float {p}, {body}, {head}, {pitch0}, {pitch1}, {swim}\n    .long 0, 0\n    .double ' + ','.join(map(repr, map(float, v))) + '\n    .quad 0')
    for q in out: print('    .float ' + ','.join(f'{q[i][j]:.8f}' for j in range(4) for i in range(4)))
print('spin_rows_end:')
