#!/usr/bin/env python3
"""Rows for test/t_entcarry.s: python3 -I test/carry_ref.py build/pack/export/entity-models.json > build/t_entcarry/rows.inc
Blocks that mobs carry and wear: where the corners of a unit cube go from the matrix of a body part, by Horizon's
game/mobs/mob_blocks.rs (antenna_block_matrix, carried_block_matrix, worn_block_geometry, banner_matrix, custom_head_transforms)
and game/mobs/sulfur_cubes.rs (block_transform)."""
import json, sys
from math import sin, cos, radians, pi
models = json.load(open(sys.argv[1]))
def mul(*ms):
    a = ms[0]
    for b in ms[1:]: a = [[sum(a[i][k]*b[k][j] for k in range(4)) for j in range(4)] for i in range(4)]
    return a
def rx(a): c, s = cos(a), sin(a); return [[1,0,0,0],[0,c,-s,0],[0,s,c,0],[0,0,0,1]]
def ry(a): c, s = cos(a), sin(a); return [[c,0,s,0],[0,1,0,0],[-s,0,c,0],[0,0,0,1]]
def rz(a): c, s = cos(a), sin(a); return [[c,-s,0,0],[s,c,0,0],[0,0,1,0],[0,0,0,1]]
def tr(x, y, z): return [[1,0,0,x],[0,1,0,y],[0,0,1,z],[0,0,0,1]]
def sc(x, y=None, z=None): y, z = (x, x) if y is None else (y, z); return [[x,0,0,0],[0,y,0,0],[0,0,z,0],[0,0,0,1]]
def pose(p): return mul(tr(p[0]/16, p[1]/16, p[2]/16), rz(p[5]), ry(p[4]), rx(p[3]), sc(*p[6:9]))
def box(*b): return mul(tr(*[v/16 for v in b[:3]]), sc(*[(h - l)/16 for l, h in zip(b[:3], b[3:])]))
def bounds(part):
    v = [q[:3] for f in part['polygons'] for q in f]
    return box(*[f(q[i] for q in v) for f in (min, max) for i in range(3)])
def floats(m): return ','.join(f'{m[i][j]:.8f}' for j in range(4) for i in range(4))
def row(kind, part, block, baby, which, m): print(f'    ROW {kind}, {part}, {block}, {baby}, {which}, {floats(m)}')
T5 = tr(-.5, -.5, -.5)
print('carry_rows:')
for baby in (0, 1):
    m = mul(sc(1, -1, -1), sc(.5 if baby else 1), tr(-.5, -.518, -.5))
    row('sulfur_cube', 'root', 'stone', baby, 'W_CORE', m)
    main = models['minecraft:sulfur_cube' + ('_small' if baby else '') + '#main']['children']['cube']
    assert main['pose'] == [0]*6 + [1]*3
    row('sulfur_cube', 'root', 'stone', baby, 'W_SHELL', bounds(main))
    skull = models['minecraft:skeleton_skull#main']['children']['head']
    assert skull['pose'] == [0]*6 + [1]*3
    row('sulfur_cube', 'root', 'skeleton_skull', baby, 'W_CORE', mul(sc(.84210527), tr(0, .625, 0), sc(1.1875), bounds(skull)))
unit = mul(tr(-.5, 0, -.5), tr(.5, .5, .5), rz(pi), T5)
row('copper_golem', 'head', 'stone', 0, 'W_FRONT', mul(tr(0, -1.75, 0), unit))
row('enderman', 'root', 'stone', 0, 'W_FRONT', mul(tr(0, .6875, -.75), rx(radians(20)), ry(radians(45)), tr(.25, .1875, .25), sc(-.5, -.5, .5), ry(radians(90))))
row('snow_golem', 'head', 'carved_pumpkin', 0, 'W_FRONT', mul(tr(0, -.34375, 0), ry(pi), sc(.625, -.625, -.625), T5))
print('carry_rows_end:\nbanner_rows:')
# head_item_geometry, the item model's own head display, its transformation. banner_matrix, for captains alone, leaves out the
# half turn of translateToHead, which puts the banner before the face: a plain banner hangs behind the head in Horizon as well
b = mul(tr(0, -.25, 0), ry(pi), sc(.625, -.625, -.625), tr(0, 1, 7/16), ry(pi), sc(1.5), T5, tr(.5, 0, .5), sc(2/3, -2/3, -2/3))
n = 0
def points(part, m, turn):
    global n
    p = part['pose'][:]; p[3] += turn
    m = mul(m, pose(p))
    for f in part['polygons']:
        for q in f:
            v = [q[0]/16, q[1]/16, q[2]/16, 1]
            print('    .float ' + ','.join('%.8f' % sum(m[i][k]*v[k] for k in range(4)) for i in range(4))); n += 1
    for name, c in part['children'].items(): points(c, m, (-.0125 + .01)*pi if name == 'flag' else 0)
points(models['minecraft:standing_banner#main'], b, 0)
points(models['minecraft:standing_banner#flag'], b, 0)
print(f'.set N_BANNER, {n}')
def faces(p): return len(p['polygons']) + sum(map(faces, p['children'].values()))
print(f".set ARMOR, {faces(models['minecraft:wolf_armor#main'])}")
