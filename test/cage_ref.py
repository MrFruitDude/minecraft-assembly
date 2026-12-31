#!/usr/bin/env python3
"""Rows for test/t_entcage.s: python3 -I test/cage_ref.py > build/t_entcage/rows.inc
Where a mob in a spawner, the item in a vault and the item of an ominous item spawner stand, by Horizon's
mobs/spawner.rs (display_pose), game/mobs/spawner.rs (spawner_geometry), game/blocks/vault.rs (vault_geometry, display_spin) and
game/mobs/ominous_item_spawner/mod.rs. Each row has the matrix that takes a corner of the same thing drawn as an entity at
the camera to the corner here: for a mob that is its place, for a stack an item entity's own bob and turn are undone first
(mobs/render.rs item_entity: sin(age / 10 + phase) * .1 + .1 - lowest + 1/16, turn age / 20 + phase)."""
from math import sin, cos, radians
def mul(*ms):
    a = ms[0]
    for b in ms[1:]: a = [[sum(a[i][k]*b[k][j] for k in range(4)) for j in range(4)] for i in range(4)]
    return a
def rx(a): c, s = cos(a), sin(a); return [[1,0,0,0],[0,c,-s,0],[0,s,c,0],[0,0,0,1]]
def ry(a): c, s = cos(a), sin(a); return [[c,0,s,0],[0,1,0,0],[-s,0,c,0],[0,0,0,1]]
def tr(x, y, z): return [[1,0,0,x],[0,1,0,y],[0,0,1,z],[0,0,0,1]]
def sc(x): return [[x,0,0,0],[0,x,0,0],[0,0,x,0],[0,0,0,1]]
CAM = (0.25, 66.5, -4.5)
def rel(at): return tr(*[a - c for a, c in zip(at, CAM)])
def row(kind, what, count, w, h, o, s, part, at, m, flags=0):
    print(f'    ROW {kind}, {what}, {count}, {flags}, {w}, {h}, {o}, {s}, {part}, {at[0]}, {at[1]}, {at[2]}, '
          + ', '.join(f'{m[i][j]:.8f}' for j in range(4) for i in range(4)))
print('cage_rows:')
n = 0
MOBS = [('pig', .9, .9, 0), ('zombie', .6, 1.95, 0), ('zombie', .3, .975, 1), ('slime', 2.08, 2.08, 0), ('silverfish', .4, .3, 0),
        ('creeper', .6, 1.7, 2), ('blaze', .6, 1.8, 0), ('oak_boat', 1.375, .5625, 0),
        ('ender_dragon', 16, 8, 4)]
SPINS = [(20, 60, .25), (3590, 12, .5), (359.5, 361, 1), (0, 0, 0)]    # degrees: no short way round
for i, (what, w, h, flags) in enumerate(MOBS):
    for j, (o, s, p) in enumerate(SPINS):
        at = (3 - i, 64 + j, 2 + j)
        big = max(w, h)
        k = .53125 / big if big > 1 else .53125
        row('K_SPAWNER', what, 1, w, h, o, s, p, at,
            mul(rel(at), tr(.5, .4, .5), ry(radians(o + p*(s - o))), tr(0, -.2, 0), rx(radians(-30)), sc(k)), flags)
AGE, PHASE = 30, 1.0                    # of the item entity it is compared with
LOW = {'diamond': -.125, 'stone': .0625}  # item/generated: 2/16 up at scale 1/2; block/block: 3/16 up at 1/4
def undo(what, p):
    a = AGE + p
    return mul(ry(-(a/20 + PHASE)), tr(0, -(sin(a/10 + PHASE)*.1 + .1 - LOW[what] + 1/16), 0))
def wrap(d): return (d + 180) % 360 - 180
for what in LOW:
    for count in (1, 16, 17, 48, 64):
        for (o, s, p) in ((350, 4, .5), (10, 20, .25)):
            at = (-2, 65, 3)
            row('K_VAULT', what, count, 1, 1, o, s, p, at, mul(rel(at), tr(.5, .4, .5), ry(radians(o + p*wrap(s - o))), undo(what, p)))
        for age, p in ((0, .5), (25, .25), (49, 1), (50, .5), (77, 0)):
            at = (1.5, 65.25, 1.5)
            a = age + p
            row('K_HANGING', what, count, .25, .25, age, 0, p, at, mul(rel(at), sc(min(a, 50)/50), ry(radians(a*40 % 360)), undo(what, p)))
print('cage_rows_end:')
print(f'.set REF_AGE, {AGE}')
