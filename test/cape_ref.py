#!/usr/bin/env python3
"""Rows for test/t_entskin.s: python3 -I test/cape_ref.py > build/t_entskin/rows.inc
A player moves by v a tick for n ticks and is drawn at a partial tick; the cape's turn inside the body is worked out here
from camera.rs AvatarBob (tick, cape) and mobs/render.rs cape, as a product of matrices without Euler angles."""
from math import sin, cos, radians
def mul(a, b): return [[sum(a[i][k]*b[k][j] for k in range(3)) for j in range(3)] for i in range(3)]
def rx(a): c, s = cos(a), sin(a); return [[1,0,0],[0,c,-s],[0,s,c]]
def ry(a): c, s = cos(a), sin(a); return [[c,0,s],[0,1,0],[-s,0,c]]
def rz(a): c, s = cos(a), sin(a); return [[c,-s,0],[s,c,0],[0,0,1]]
clamp = lambda x, a, b: max(a, min(b, x))
PI = 3.14159265358979
print('.set CR_SIZE, 72\ncape_rows:')
for v, n, yaw, part in (((0,0,0),1,0,.5), ((0,0,.2),1,0,1), ((0,0,.2),12,0,.25), ((0,0,-.2),12,0,.25), ((.15,0,.05),9,-60,.75), ((-.2,0,.1),20,130,0),
                        ((0,-.6,0),6,0,.5), ((0,.42,0),2,30,.5), ((.02,-.08,.1),7,-20,.9), ((0,0,1.2),5,0,.5), ((11,0,0),3,-90,.5), ((.05,0,-.01),30,-80,.5)):
    prev = pos = (0., 0., 0.); cloak = cloak_o = pos            # first seen standing
    for _ in range(n):
        cloak_o = cloak; c = []; o = list(cloak_o)
        for i in range(3):                                      # the tick begins at the position before it
            d = pos[i] - cloak[i]
            if abs(d) > 10: c.append(pos[i]); o[i] = pos[i]
            else: c.append(cloak[i] + d*.25)
        cloak, cloak_o = tuple(c), tuple(o)
        prev, pos = pos, tuple(pos[i] + v[i] for i in range(3))
    at = [prev[i] + (pos[i]-prev[i])*part for i in range(3)]
    d = [cloak_o[i] + (cloak[i]-cloak_o[i])*part - at[i] for i in range(3)]
    s, c = sin(radians(yaw)), -cos(radians(yaw))
    flap = clamp(d[1]*10, -6, 32); lean = clamp((d[0]*s + d[2]*c)*100, 0, 150); lean2 = clamp((d[0]*c - d[2]*s)*100, -20, 20)
    m = mul(ry(PI), mul(ry(-PI), mul(rx(radians(6 + lean/2 + flap)), mul(rz(radians(lean2/2)), ry(radians(180 - lean2/2))))))
    print('    .float ' + ','.join(map(repr, v)) + f'\n    .long {n}\n    .float {float(yaw)}, {part}\n    .float ' + ','.join(f'{m[i][j]:.8f}' for j in range(3) for i in range(3)) + '\n    .space 12')
print('cape_rows_end:')
