#!/usr/bin/env python3
"""Rows and answers for test/t_entfood.s: `rows` prints them, `check out.bin` compares what was drawn.
Horizon's game/blocks/campfire.rs (campfire_geometry), game/blocks/brush.rs (brushable_geometry), game/blocks/shelf.rs (shelf_geometry, shelf_owner_yaw), mobs/render.rs
(item_entity, scroll_offset), item_render.rs (bounding_box, rendered_amount, emit_cluster_poses). An item display turns its item
half round (Display.ItemDisplay), which is undone first."""
import struct, sys
from math import sin, cos, radians
CAM = (0.25, 66.5, -4.5)
def mul(*ms):
    a = ms[0]
    for b in ms[1:]: a = [[sum(a[i][k]*b[k][j] for k in range(4)) for j in range(4)] for i in range(4)]
    return a
def rx(a): c, s = cos(a), sin(a); return [[1,0,0,0],[0,c,-s,0],[0,s,c,0],[0,0,0,1]]
def ry(a): c, s = cos(a), sin(a); return [[c,0,s,0],[0,1,0,0],[-s,0,c,0],[0,0,0,1]]
def tr(x, y, z): return [[1,0,0,x],[0,1,0,y],[0,0,1,z],[0,0,0,1]]
def sc(x): return [[x,0,0,0],[0,x,0,0],[0,0,x,0],[0,0,0,1]]
def at(m, p): return [sum(m[i][k]*q for k, q in enumerate([*p, 1])) for i in range(3)]
F = ('south', 'west', 'north', 'east')
rows = []                               # kind, name, item, display context, slot, count, align, nitems, pos, age
def block(name, item, ctx, slot, count=1, align=0, nitems=None, pos=(1, 64, 2)):
    rows.append((0, name, item, ctx, slot, count, align, nitems if nitems is not None else 4 if 'campfire' in name else 3, pos, 0))
for f in F:
    for i in range(4): block(f'minecraft:campfire[facing={f}]', 'beef', 8, i, pos=(-3 + i, 65, 2))
    for i in range(3):
        for a in (0, 1): block(f'minecraft:oak_shelf[facing={f}]', ('diamond', 'stone', 'oak_stairs')[i], 9, i, 1, a, pos=(3, 64 + i, -7))
block('minecraft:soul_campfire[facing=west]', 'porkchop', 8, 2, 5)
for w in 'acacia bamboo birch cherry crimson dark_oak jungle mangrove pale_oak poplar spruce warped'.split():
    block(f'minecraft:{w}_shelf[facing=east]', 'stone', 9, 1, 64)
for it in ('skeleton_skull', 'dragon_head', 'chest', 'shield', 'white_banner', 'trident', 'decorated_pot', 'conduit', 'red_shulker_box', 'player_head',
           'copper_golem_statue', 'ladder', 'oak_fence'):
    for a in (0, 1): block('minecraft:birch_shelf[facing=west]', it, 9, a*2, 1, a)
for f in F: block(f'minecraft:oak_shelf[facing={f}]', 'compass', 9, 2, pos=(-4, 70, 9))
NOTHING = len(rows)
block('minecraft:campfire[facing=west]', 'beef', 8, 1, 0)                       # an empty stack
block('minecraft:oak_shelf[facing=west]', 'stone', 9, 2, 1, 0, 2)               # beyond the stacks it has
block('minecraft:oak_shelf[facing=west]', 'stone', 9, 1, 1, 0, 3, (1, 64, 70))  # too far away
block('minecraft:chiseled_bookshelf[facing=west]', 'stone', 9, 1, 1, 0, 6)      # no shelf
NOTHING_END = len(rows)
for it in ('stone', 'diamond', 'skeleton_skull', 'dragon_head', 'chest', 'shield', 'white_banner', 'trident', 'decorated_pot', 'conduit'):
    for n in (1, 17): rows.append((1, '', it, 0, 0, n, 0, 0, (0, 0, 0), 30))
for what, ages in (('breeze', (0, 1, 10, 25, 37, 49, 50, 1234)), ('breeze_wind_charge', (0, 1, 10, 25, 33, 100)), ('wind_charge', (0, 7, 100))):
    for a in ages: rows.append((2, f'minecraft:{what}', '', 0, 0, 0, 0, 0, (0, 0, 0), a))
def brush(what, dusted, side, item, saved=1, pos=(2, 65, 1)): rows.append((3, f'minecraft:{what}[dusted={dusted}]', item, 8, side, 1, saved, 0, pos, 0))
for s in range(6):
    for d in (1, 2, 3): brush('suspicious_sand', d, s, ('diamond', 'stone', 'oak_stairs')[d - 1])
    brush('suspicious_gravel', 2, s, ('chest', 'shield', 'trident', 'skeleton_skull', 'emerald', 'compass')[s], 1, (-3, 62, -9))
BRUSH0 = len(rows)
brush('suspicious_sand', 2, -1, 'diamond'); brush('suspicious_sand', 0, 3, 'diamond'); brush('suspicious_sand', 2, 3, 'diamond', 0)
brush('suspicious_gravel', 2, 3, 'diamond', 1, (2, 65, 80)); brush('suspicious_sand', 2, 6, 'diamond')
BRUSH1 = len(rows)
if sys.argv[1] == 'rows':
    print('food_rows:')
    for k, n, it, c, s, cnt, a, ni, p, age in rows:
        print(f'    ROW {k}, "{n}", "minecraft:{it}", {c}, {s}, {cnt}, {a}, {ni}, {p[0]}, {p[1]}, {p[2]}, {age}')
    print('food_rows_end:')
    sys.exit()

d = open(sys.argv[2], 'rb').read(); o = 0; bad = 0; worst = 0.0; done = dict(food=0, shelf=0, brushed=0, dropped=0, wind=0, cut=0)
def fail(i, text):
    global bad
    bad += 1
    if bad < 20: print('FAIL row', i, rows[i][:7], rows[i][9], text)
def quads(n):
    global o
    v = [struct.unpack_from('<5f3I', d, o + 32*k) for k in range(4*n)]; o += 128*n
    return [v[4*k:4*k+4] for k in range(n)]
def sub(a, b): return [x - y for x, y in zip(a, b)]
def cross(a, b): return [a[1]*b[2]-a[2]*b[1], a[2]*b[0]-a[0]*b[2], a[0]*b[1]-a[1]*b[0]]
def dot(a, b): return sum(x*y for x, y in zip(a, b))
def area(q): n = cross(sub(q[1][:3], q[0][:3]), sub(q[3][:3], q[0][:3])); return dot(n, n)**.5
def solve(q, p):
    """p in the parallelogram q: (a, b, how far off) with p = q0 + a*(q1 - q0) + b*(q3 - q0)"""
    e, f, w = sub(q[1][:3], q[0][:3]), sub(q[3][:3], q[0][:3]), sub(p, q[0][:3])
    ee, ff, ef, we, wf = dot(e, e), dot(f, f), dot(e, f), dot(w, e), dot(w, f); det = ee*ff - ef*ef
    if det < 1e-12: return 0, 0, 9
    a, b = (we*ff - wf*ef)/det, (wf*ee - we*ef)/det
    r = [w[k] - a*e[k] - b*f[k] for k in range(3)]
    return a, b, dot(r, r)**.5 + max(0, -a, -b, a - 1, b - 1)
for i, (kind, name, item, ctx, slot, count, align, ni, pos, age) in enumerate(rows):
    np, nv, own, yaw = struct.unpack_from('<3If', d, o); opos = struct.unpack_from('<3d', d, o + 16); assert struct.unpack_from('<I', d, o + 40)[0] == i; o += 48
    P, V = quads(np), quads(nv)
    if NOTHING <= i < NOTHING_END or BRUSH0 <= i < BRUSH1:
        if nv: fail(i, f'{nv} quads, not none')
        continue
    if kind == 0 and item == 'decorated_pot':   # its sides seen from behind are left out, other ones than on the display: the box alone
        ys = [v[1] + CAM[1] - pos[1] for q in V for v in q]
        got = min(ys) if align else (min(ys) + max(ys))/2; worst = max(worst, abs(got - (.25 if align else .5)))
        if abs(got - (.25 if align else .5)) > 2e-5: fail(i, f'pot at {min(ys)} to {max(ys)}')
        done['shelf'] += 1
        continue
    if kind == 0:
        if not nv or nv != np: fail(i, f'{nv} quads, {np} expected'); continue
        f = next(k for k, n in enumerate(F) if f'={n}]' in name)
        rel = tr(*[a - c for a, c in zip(pos, CAM)])
        if ctx == 8:
            m = mul(rel, tr(.5, .44921875, .5), ry(radians(-((slot + f) % 4)*90)), rx(radians(90)), tr(-.3125, -.3125, 0), sc(.375), ry(radians(-180)))
            if own: fail(i, 'needles of its own')
            done['food'] += 1
        else:
            lo, hi = min(v[1] for q in P for v in q), max(v[1] for q in P for v in q)
            m = mul(rel, tr(.5, .5, .5), ry(radians((0, -90, -180, -270)[f])), tr((slot - 1)*.3125, -.25 if align else 0, -.25), sc(.25),
                    tr(0, -lo if align else -lo - (hi - lo)/2, 0), ry(radians(-180)))
            if not own or abs(yaw - (180, 270, 0, 90)[f]) > 1e-3 or opos != tuple(a + .5 for a in pos): fail(i, f'needles {own} {yaw} {opos}')
            done['shelf'] += 1
        for p, v in zip(P, V):
            for a, b in zip(p, v):
                w = max(abs(x - y) for x, y in zip(at(m, a[:3]), b[:3])); worst = max(worst, w)
                if w > 2e-5: fail(i, f'corner off by {w}'); break
                if a[3:6] != b[3:6]: fail(i, f'picture {a[3:6]} {b[3:6]}'); break     # the colour has the shade, which turns with it
                if b[7] & 0xff != 0xC7: fail(i, f'light {b[7]:x}'); break
            else: continue
            break
    elif kind == 3:
        if not nv or nv != np: fail(i, f'{nv} quads, {np} expected'); continue
        off = int(name[name.index('=') + 1])*.075
        t, nb, ew = [((.5, -.23 - off, .5), (0, -1, 0), 0), ((.5, .25 + off, .5), (0, 1, 0), 0), ((.5, 0, .25 - off), (0, 0, -1), 0),
                     ((.5, 0, .73 + off), (0, 0, 1), 0), ((.25 - off, 0, .5), (-1, 0, 0), 90), ((.73 + off, 0, .5), (1, 0, 0), 90)][slot]
        m = mul(tr(*[a - c for a, c in zip(pos, CAM)]), tr(0, .5, 0), tr(*t), ry(radians(86 + ew)), sc(.5), ry(radians(-180)))
        x, y, z = (a + b for a, b in zip(pos, nb)); light = (3*x + 5*y + 7*z) & 0xff
        if own: fail(i, 'needles of its own')
        done['brushed'] += 1
        for p, v in zip(P, V):
            w = max(abs(x - y) for a, b in zip(p, v) for x, y in zip(at(m, a[:3]), b[:3])); worst = max(worst, w)
            if w > 2e-5: fail(i, f'corner off by {w}'); break
            if [a[3:6] for a in p] != [b[3:6] for b in v]: fail(i, 'picture'); break
            if any(b[7] & 0xff != light for b in v): fail(i, f'light {v[0][7]:x}, not {light:x}'); break
    elif kind == 1:
        copies = 1 if count == 1 else 3
        if item == 'decorated_pot': copies = 1
        if not nv or nv % copies: fail(i, f'{nv} quads'); continue
        n = nv//copies
        low = min(v[1] for q in (V[:n] if n < 14 or item != 'decorated_pot' else V[:14]) for v in q); want = sin(age/10 + 1)*.1 + .1 + 1/16
        if item == 'decorated_pot' and count > 1: continue    # which copy a face belongs to is not known
        worst = max(worst, abs(low - want))
        if abs(low - want) > 2e-5: fail(i, f'lowest corner {low}, not {want}')
        moves = [sub(V[c*n][0][:3], V[0][0][:3]) for c in range(copies)]
        t = age/20 + 1                                                         # undo its turn: along z the flat ones stand in line
        loc = [at(ry(-t), m) for m in moves]
        zs = [at(ry(-t), v[:3])[2] for q in V[:n] for v in q]; depth = max(zs) - min(zs)
        for c, m in enumerate(loc[1:], 1):
            if depth > .0625: ok = all(abs(x) <= .1501 for x in m) and any(abs(x) > 1e-4 for x in m)
            else: ok = abs(m[0]) <= .0751 and abs(m[1]) <= .0751 and abs(m[2] - c*depth*1.5) < 2e-5
            if not ok: fail(i, f'copy {c} at {m}, depth {depth}')
        done['dropped'] += 1
    else:
        speed, width = (.02, 128) if name.endswith('breeze') else (.03, 64)
        shift = age*speed % 1
        done['wind'] += 1
        # a wind charge also turns about its axis: only pictures and sizes are compared, the breeze's corners as well
        if shift < 1e-6 or shift > 1 - 1e-6:
            if name.endswith('breeze') and [[v[:5] for v in q] for q in P] != [[v[:5] for v in q] for q in V]:
                w = max(abs(x - y) for p, v in zip(P, V) for a, b in zip(p, v) for x, y in zip(a[:5], b[:5]))
                if nv != np or w > 1e-5: fail(i, f'a whole turn of the picture differs by {w}, {np} {nv}')
            elif nv != np: fail(i, f'{np} {nv}')
            continue
        seen = 0
        # body and eyes stand still, all of the wind moves
        mark = {tuple(q) for q in P} & {tuple(q) for q in V} if name.endswith('breeze') else set()
        for ps, vs in (([q for q in P if tuple(q) not in mark], [q for q in V if tuple(q) not in mark]),):
            if not ps: break
            seen += 1
            us = [v[3] for q in ps for v in q]; u0 = round(min(us)*512)/512    # faces are drawn a hair inside of their picture
            est = []
            for q in ps:
                k = 1 if abs(q[0][3] - q[1][3]) > 1e-9 else 3
                ln = dot(*(sub(q[0][:3], q[k][:3]),)*2)**.5*16
                if ln > .5: est.append(abs(q[0][3] - q[k][3])/ln*width)
            du = round(sorted(est)[len(est)//2]*512)/512
            if any(not u0 - 1e-6 <= v[3] <= u0 + du + 1e-6 for q in vs for v in q): fail(i, 'outside of the picture')
            if abs(sum(map(area, ps)) - sum(map(area, vs))) > 1e-4: fail(i, f'area {sum(map(area, ps))} became {sum(map(area, vs))}')
            if len(vs) > len(ps): done['cut'] += len(vs) - len(ps)
            if not name.endswith('breeze'): continue
            for q in vs:
                mid = [sum(v[k] for v in q)/4 for k in range(5)]
                ok = False
                for p in ps:
                    a, b, off = solve(p, mid[:3])
                    if off > 1e-4: continue
                    good = True
                    for v in q:                                                # every corner has the picture's place it had, moved
                        a, b, off = solve(p, v[:3])
                        u = p[0][3] + a*(p[1][3] - p[0][3]) + b*(p[3][3] - p[0][3]); t = p[0][4] + a*(p[1][4] - p[0][4]) + b*(p[3][4] - p[0][4])
                        turn = (v[3] - u)/du - shift
                        if off > 1e-4 or abs(t - v[4]) > 1e-5 or abs(turn - round(turn)) > 1e-3: good = False
                    if good: ok = True; break
                if not ok: fail(i, f'a face shows another part: {q}'); break
        if not seen: fail(i, 'nothing moves')
assert o == len(d)
print(done, f'worst {worst:.3g}')
print(f'entfood pictures: {bad} failures')
