#!/usr/bin/env python3
"""Rows for test/t_entdisp.s: python3 -I test/entdisp_ref.py > build/t_entdisp/rows.inc
What a block display and a text display look like from the camera, in doubles, by Horizon's game/entities/text_displays.rs,
text_display.rs (Lines::pose) and game/entities/minecarts.rs (emit_model_faces: the face's own normal, turned by the matrix,
gives its light; the side its corners go round counter-clockwise is drawn).
B: matrix by columns, place, how many sides of a full block are seen, and of each its middle and its light 0..255.
T: matrix by columns, place, 1 when its text is seen, matrix of the text's own units before translate(1 - width / 2, -height, 0)."""
from math import sin, cos, radians, sqrt
import random
random.seed(11)
def mul(*ms):
    a = ms[0]
    for b in ms[1:]: a = [[sum(a[i][k]*b[k][j] for k in range(4)) for j in range(4)] for i in range(4)]
    return a
def rx(a): c, s = cos(a), sin(a); return [[1,0,0,0],[0,c,-s,0],[0,s,c,0],[0,0,0,1]]
def ry(a): c, s = cos(a), sin(a); return [[c,0,s,0],[0,1,0,0],[-s,0,c,0],[0,0,0,1]]
def rz(a): c, s = cos(a), sin(a); return [[c,-s,0,0],[s,c,0,0],[0,0,1,0],[0,0,0,1]]
def tr(x, y, z): return [[1,0,0,x],[0,1,0,y],[0,0,1,z],[0,0,0,1]]
def sc(x, y, z): return [[x,0,0,0],[0,y,0,0],[0,0,z,0],[0,0,0,1]]
def at(m, p): return [sum(m[i][k]*q for k, q in enumerate([*p, 1])) for i in range(3)]
def cross(a, b): return [a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0]]
def sub(a, b): return [x-y for x, y in zip(a, b)]
def dot(a, b): return sum(x*y for x, y in zip(a, b))
def unit(v): n = sqrt(dot(v, v)); return [x/n for x in v]
CAM = (0.25, 66.5, -4.5)
LIGHTS = [unit((.2, 1, -.7)), unit((-.2, 1, .7))]
def col(m): return ', '.join(f'{m[i][j]:.9f}' for j in range(4) for i in range(4))
FACES = [((1,1,1),(1,1,0),(0,1,0),(0,1,1)), ((0,0,0),(1,0,0),(1,0,1),(0,0,1)), ((0,0,1),(1,0,1),(1,1,1),(0,1,1)),
         ((1,0,0),(0,0,0),(0,1,0),(1,1,0)), ((1,0,1),(1,0,0),(1,1,0),(1,1,1)), ((0,0,0),(0,0,1),(0,1,1),(0,1,0))]
for f in FACES:                         # counter-clockwise from outside
    out = sub([sum(p[i] for p in f)/4 for i in range(3)], (.5, .5, .5))
    assert dot(cross(sub(f[1], f[0]), sub(f[2], f[0])), out) > 0
def cof(m):                             # what turns a normal: the inverse transposed
    a = [[m[i][j] for j in range(3)] for i in range(3)]
    c = [cross(a[1], a[2]), cross(a[2], a[0]), cross(a[0], a[1])]
    det = dot(a[0], c[0])
    return [[x/det for x in r] for r in c]
nb = 0
def block(m, pos):
    global nb
    w = mul(tr(*sub(pos, CAM)), m)
    n = cof(m); seen = []
    for f in FACES:
        p = [at(w, c) for c in f]
        if dot(cross(sub(p[1], p[0]), sub(p[2], p[0])), p[0]) >= 0: continue
        out = [2*(sum(c[i] for c in f)/4 - .5) for i in range(3)]
        v = unit([dot(r, out) for r in n])
        s = min(1, .4 + .6*sum(max(0, dot(v, l)) for l in LIGHTS))
        seen.append([*[sum(q[i] for q in p)/4 for i in range(3)], s*255])
    print(f'    .float {col(m)}\n    .double {pos[0]}, {pos[1]}, {pos[2]}\n    .quad {len(seen)}')
    for i in range(6): print('    .float ' + ', '.join(f'{x:.7f}' for x in (seen[i] if i < len(seen) else [0]*4)))
    nb += 1
nt = 0
def text(m, pos):
    global nt
    w = mul(tr(*sub(pos, CAM)), m, ry(radians(180)), sc(-.025, -.025, -.025))
    p = [at(w, c) for c in ((0, 0, 0), (0, 1, 0), (1, 1, 0))]    # CORNERS: top left, bottom left, bottom right
    seen = dot(cross(sub(p[1], p[0]), sub(p[2], p[0])), p[0]) < 0
    print(f'    .float {col(m)}\n    .double {pos[0]}, {pos[1]}, {pos[2]}\n    .quad {int(seen)}\n    .float {col(w)}')
    nt += 1
I = tr(0, 0, 0)
R = lambda: mul(ry(random.uniform(-3, 3)), rx(random.uniform(-1.5, 1.5)), rz(random.uniform(-3, 3)))
P = lambda: (round(random.uniform(-6, 6), 3), round(random.uniform(62, 71), 3), round(random.uniform(-12, 3), 3))
print('b_rows:')
for m in (I, sc(-1, 1, 1), sc(1, -1, 1), sc(-1, -1, 1), sc(-1, -1, -1), sc(2, .5, 1)): block(m, (3, 64, 2))
for k in range(10):
    s = [random.choice((-1, 1))*random.uniform(.3, 2) for _ in range(3)]
    block(mul(tr(*[random.uniform(-1, 1) for _ in range(3)]), R(), sc(*s), R()), P())
print('t_rows:')
text(I, (0, 66, -8)); text(I, (0, 66, -1)); text(sc(-1, 1, 1), (0, 66, -8)); text(sc(-1, 1, 1), (0, 66, -1)); text(sc(1, -1, 1), (0, 66, -8))
for k in range(12):
    s = [random.choice((-1, 1))*random.uniform(.3, 3) for _ in range(3)]
    text(mul(tr(*[random.uniform(-1, 1) for _ in range(3)]), R(), sc(*s), R()), P())
print(f'.set B_ROWS, {nb}\n.set T_ROWS, {nt}')
