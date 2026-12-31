#!/usr/bin/env python3
"""Rows for test/t_entstuck.s: python3 -I test/stuck_ref.py build/pack/export/entity-models.json > build/t_entstuck/rows.inc
Arrows, bee stingers and shoulder parrots on a player: for each row the body part and the matrix from it to the last thing
drawn, from Horizon's formulas: mobs/render.rs stuck_in_body, stuck_placements, cube_bounds, shoulder_parrot, body_anim.rs parrot."""
import json, sys
from math import sin, cos, atan2, sqrt, radians, degrees
models = json.load(open(sys.argv[1]))
def mul(a, b): return [[sum(a[i][k]*b[k][j] for k in range(4)) for j in range(4)] for i in range(4)]
def rx(a): c, s = cos(a), sin(a); return [[1,0,0,0],[0,c,-s,0],[0,s,c,0],[0,0,0,1]]
def ry(a): c, s = cos(a), sin(a); return [[c,0,s,0],[0,1,0,0],[-s,0,c,0],[0,0,0,1]]
def rz(a): c, s = cos(a), sin(a); return [[c,-s,0,0],[s,c,0,0],[0,0,1,0],[0,0,0,1]]
def tr(x, y, z): return [[1,0,0,x],[0,1,0,y],[0,0,1,z],[0,0,0,1]]
def sc(x, y, z): return [[x,0,0,0],[0,y,0,0],[0,0,z,0],[0,0,0,1]]
def pose(p, *add):
    x, y, z, a, b, c, i, j, k = [u + v for u, v in zip(p, add[0] if add else [0]*9)]
    return mul(mul(mul(mul(tr(x/16, y/16, z/16), rz(c)), ry(b)), rx(a)), sc(i, j, k))
class Legacy:                                                   # horizon-core random: java.util.Random
    def __init__(s, seed): s.s = (seed ^ 0x5DEECE66D) & (1 << 48) - 1
    def bits(s, n): s.s = (s.s*0x5DEECE66D + 11) & (1 << 48) - 1; return s.s >> 48 - n
    def bound(s, n):
        if n & n - 1 == 0: return n*s.bits(31) >> 31
        while True:
            b = s.bits(31); v = b % n
            if b - v + n - 1 < 1 << 31: return v
    def float(s): return s.bits(24)/(1 << 24)
PARTS = 'head', 'body', 'left_arm', 'right_arm', 'left_leg', 'right_leg'
def boxes(model):
    out = []
    for n in PARTS:
        p = models[model]['children'][n]['polygons']; assert len(p) == 6
        v = [q[:3] for f in p for q in f]
        out.append([f(q[i] for q in v) for f in (min, max) for i in range(3)])
    return out
BOX = [boxes('minecraft:player_slim#main'), boxes('minecraft:player#main')]
def stuck(ident, count, surface, wide):
    r = Legacy(ident)
    for _ in range(min(count, 128)):
        part = r.bound(6); r.bound(1)
        mid = [r.float() for _ in range(3)]
        if surface: k = r.bound(3); mid[k] = 1. if mid[k] > .5 else .5
    b = BOX[wide][part]
    at = [b[k] + mid[k]*(b[3 + k] - b[k]) for k in range(3)]
    dx, dy, dz = [-(m*2 - 1) for m in mid]
    m = tr(*[a/16 for a in at])
    m = mul(mul(m, ry(radians(degrees(atan2(dx, dz)) - 90))), rz(atan2(dy, sqrt(dx*dx + dz*dz))))
    return part, mul(m, pose(models['minecraft:bee_stinger#main' if surface else 'minecraft:arrow#main']['pose']))
def faces(p): return len(p['polygons']) + sum(map(faces, p['children'].values()))
FACES = [faces(models[f'minecraft:{n}#main']) for n in ('arrow', 'bee_stinger')]
def floats(m): return ','.join(f'{m[i][j]:.8f}' for j in range(4) for i in range(4))
print('.set RW_SIZE, 88\nstuck_rows:')
for ident in (7, -123456, 1, 0x7FFFFF00, 4242):
    for surface in (0, 1):
        for wide in (0, 1):
            for n in (*range(1, 26), 40, 127, 128, 129, 255):
                part, m = stuck(ident, n, surface, wide)
                print(f'    .long {ident}, {surface}, {wide}, {n}, {part}, {FACES[surface]}\n    .float {floats(m)}')
print('.set THREE_AND_TWO, %d' % (3*FACES[0] + 2*FACES[1]))
print('stuck_rows_end:\n.set PRW_SIZE, 232\nparrot_rows:')
kids = models['minecraft:parrot#main']['children']
assert models['minecraft:parrot#main']['pose'] == [0]*6 + [1]*3
for left in (1, 0):
    for sneak in (0, 1):
        for variant, yaw, pitch, pos, speed in ((0, 0, 0, 0, 0), (1, 30, -20, 1.5, .4), (4, -50, 60, 7.25, 1)):
            root = tr(.4 if left else -.4, -1.3 if sneak else -1.5, 0)
            head = mul(root, pose(kids['head']['pose'], [0]*3 + [radians(pitch), radians(yaw)] + [0]*4))
            tail = mul(root, pose(kids['tail']['pose'], [0]*3 + [cos(pos*.6662)*.3*speed] + [0]*5))
            wing = kids['left_wing']['pose'][:]; wing[5] = -.0873
            print(f'    .long {(variant + 1) << (0 if left else 3)}, {sneak}\n    .float {yaw}, {pitch}, {pos}, {speed}, 0, 0, 0, 0')
            for m in (head, tail, mul(root, pose(wing))): print('    .float ' + floats(m))
print('parrot_rows_end:')
