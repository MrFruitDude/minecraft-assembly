#!/usr/bin/env python3
"""Rows for test/t_display.s: python3 -I test/display_ref.py > build/t_display/rows.inc
The matrix of a display that is on its way from one shape to another, by Horizon's text_display.rs (matrix, blend) and glam's
Quat::slerp, in doubles. A row: billboard, entity yaw and pitch, camera yaw and pitch, ticks and partial of 4, shape before,
shape after, matrix by columns."""
from math import sin, cos, radians, acos, sqrt
import random
random.seed(7)
def mul(*ms):
    a = ms[0]
    for b in ms[1:]: a = [[sum(a[i][k]*b[k][j] for k in range(4)) for j in range(4)] for i in range(4)]
    return a
def rx(a): c, s = cos(a), sin(a); return [[1,0,0,0],[0,c,-s,0],[0,s,c,0],[0,0,0,1]]
def ry(a): c, s = cos(a), sin(a); return [[c,0,s,0],[0,1,0,0],[-s,0,c,0],[0,0,0,1]]
def tr(v): return [[1,0,0,v[0]],[0,1,0,v[1]],[0,0,1,v[2]],[0,0,0,1]]
def sc(v): return [[v[0],0,0,0],[0,v[1],0,0],[0,0,v[2],0],[0,0,0,1]]
def quat(q):                            # as it is, not normalised
    x, y, z, w = q
    return [[1-2*(y*y+z*z), 2*(x*y-w*z), 2*(x*z+w*y), 0], [2*(x*y+w*z), 1-2*(x*x+z*z), 2*(y*z-w*x), 0],
            [2*(x*z-w*y), 2*(y*z+w*x), 1-2*(x*x+y*y), 0], [0,0,0,1]]
def slerp(a, b, t):
    d = sum(x*y for x, y in zip(a, b))
    if d < 0: b, d = [-x for x in b], -d
    if d > 1 - 2**-23:
        v = [x*(1-t) + y*t for x, y in zip(a, b)]
        n = sqrt(sum(x*x for x in v))
        return [x/n for x in v]
    o = acos(d)
    return [(x*sin(o*(1-t)) + y*sin(o*t))/sin(o) for x, y in zip(a, b)]
def lerp(a, b, t): return [x + t*(y-x) for x, y in zip(a, b)]
def unit():
    q = [random.gauss(0, 1) for _ in range(4)]
    n = sqrt(sum(x*x for x in q))
    return [round(x/n, 6) for x in q]
def vec(k): return [round(random.uniform(-k, k), 3) for _ in range(3)]
def shape(): return vec(3), vec(2), unit(), unit()
print('mx_rows:')
n = 0
def row(bill, ent, cam, ticks, part, a, b):
    global n
    t = min(1, (ticks + part)/4)
    yaw, pitch = [(ent[0], ent[1]), (cam[0]-180, ent[1]), (ent[0], -cam[1]), (cam[0]-180, -cam[1])][bill]
    m = mul(ry(radians(-yaw)), rx(radians(pitch)), tr(lerp(a[0], b[0], t)), quat(slerp(a[2], b[2], t)), sc(lerp(a[1], b[1], t)), quat(slerp(a[3], b[3], t)))
    print(f'    .long {bill}, {ticks}\n    .float {part}')
    print('    .float ' + ', '.join(str(x) for x in [*ent, *cam, *sum(a, []), *sum(b, [])]))
    print('    .float ' + ', '.join(f'{m[i][j]:.9f}' for j in range(4) for i in range(4)))
    n += 1
I = ([0, 0, 0], [1, 1, 1], [0, 0, 0, 1], [0, 0, 0, 1])
for bill in range(4):
    row(bill, (30, 20), (-75, 40), 4, 0, I, I)
    for ticks, part in ((0, 0), (0, .5), (1, .25), (2, .75), (3, 1), (6, .5)):
        row(bill, (random.randint(-180, 180), random.randint(-90, 90)), (random.randint(-180, 180), random.randint(-90, 90)), ticks, part, shape(), shape())
row(0, (0, 0), (0, 0), 1, 0, I, ([1, 2, 3], [-1, 1, 1], [0, 0, 0, 2], [0, 0, 0, .5]))    # of other lengths
row(0, (0, 0), (0, 0), 4, 0, I, ([1, 2, 3], [-1, 1, 1], [0, .6, 0, 1.6], [.1, 0, 0, .5]))
row(0, (0, 0), (0, 0), 2, 0, ([0]*3, [1]*3, [0, 0, 0, 1], [0, 0, 0, 1]), ([0]*3, [1]*3, [0, 0, 0, -1], [0, 1, 0, 0]))  # the other sign, half a turn
print(f'.set MX_ROWS, {n}')
