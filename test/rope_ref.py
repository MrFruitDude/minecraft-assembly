"""Rows for test/t_entrope.s, worked out from Horizon's formulas and not from the code under test: where a lead begins
(mobs/leash.rs leash_offset, quad_leash_offsets; camel.rs body_anchor_y), where it ends (game/entities/leads.rs leash_ends,
player_rope_hold; horizon-client-gameplay leads.rs flight_offset) and the band between (leash_geometry). The camera is at 0.
  python3 -I test/rope_ref.py > build/t_entrope/rows.inc"""
import math, struct
F = lambda v: struct.unpack('f', struct.pack('f', v))[0]
bits = lambda v: struct.unpack('I', struct.pack('f', v))[0]
R = math.pi / 180
wrap = lambda d: (d + 180) % 360 - 180
def rot(v, a):                                              # rot_y
    s, c = math.sin(a), math.cos(a)
    return [v[0] * c + v[2] * s, v[1], v[2] * c - v[0] * s]
def xrot(v, a):                                             # Vec3.xRot
    s, c = math.sin(a), math.cos(a)
    return [v[0], v[1] * c + v[2] * s, v[2] * c - v[1] * s]
add = lambda a, b: [x + y for x, y in zip(a, b)]
class E:
    def __init__(s, kind, pos=(3, -2, 5), step=(.1, .05, -.2), yaw=(20, 50), body=(10, 170), pitch=(10, -30), w=.9, h=1.4, eye=1.3,
                 vel=(0, 0, 0), df=0, flags=1, d=(0, 0, 0), age=200):
        s.kind, s.pos, s.yaw, s.body, s.pitch = kind, list(pos), yaw, body, pitch
        s.prev = [a - b for a, b in zip(pos, step)]
        s.w, s.h, s.eye, s.vel, s.df, s.flags, s.d, s.age = w, h, eye, vel, df, flags, d, age
    def at(s, t): return [a + (b - a) * t for a, b in zip(s.prev, s.pos)]
    def turn(s, t):
        a, b = s.yaw if boat(s.kind) else s.body
        return (a + wrap(b - a) * t) * R
    def put(s):
        q = ', '.join('0x%016x' % struct.unpack('Q', struct.pack('d', v))[0] for v in s.pos + s.prev + list(s.vel))
        f = ', '.join('0x%08x' % bits(v) for v in (s.yaw[1], s.pitch[1], s.yaw[0], s.pitch[0], s.body[1], s.body[0], s.w, s.h, s.eye))
        print('    .quad ' + q); print('    .long ' + f + ', %d, %d, %d, %d, %d, %d' % (s.df, s.flags, *s.d, s.age))
boat = lambda k: k.endswith('_boat') or k.endswith('_raft')
def camel(e):
    baby = e.flags >> 7 & 1; scale = .6 if baby else 1.
    y = e.h - (.09375 if baby else .375)
    high = scale * 1.43; drop = high - scale * .2; low = high - drop
    if e.d[0] or e.d[2]:
        sits = e.d[0] != 0
        time = e.age - (e.d[0] or e.d[2]) + 1
        half, flex, long = (28, .5, 40) if sits else (24, .6, 52)
        bend = high - flex * drop; time = min(max(time, 0), long); first = time < half
        p = time / half if first else (time - half) / (long - half)
        a, b = ((high, bend) if first else (bend, low)) if sits else ((low - high, low - bend) if first else (low - bend, 0))
        y += a + p * (b - a)
    elif e.d[1]: y += low
    return [0, y - .2 * scale, e.w * .56]
SOME = dict(llama=(.75, .5), trader_llama=(.75, .5), wolf=(.6, .4), allay=(.6, .1), bee=(.5, .2), iron_golem=(.875, .4), snow_golem=(.75, .4),
            copper_golem=(.75, 0), fox=(.55, .4), pig=(.6, .4), rabbit=(.6, .4), strider=(.6, .4), parrot=(.5, .4), ocelot=(.5, .4), happy_ghast=(0, 0))
QUAD = dict(donkey=(.04, .41, .18, .73), mule=(.04, .41, .18, .73), zombie_horse=(.04, .41, .18, .73), camel=(.02, .48, .25, .82),
            camel_husk=(.02, .48, .25, .82), sniffer=(-.01, .63, .38, 1.15), horse=(.04, .52, .23, .87), skeleton_horse=(.04, .52, .23, .87))
HOLD = dict(happy_ghast=(-.03125, .4375, .46875, .03125), ghast=(0, .5, .5, 0))
def tied(e):
    if boat(e.kind): return [0, .88 * e.h, .64 * e.w]
    if e.kind in ('camel', 'camel_husk'): return camel(e)
    if e.kind == 'sulfur_cube': return [0, e.h / 2, 0]
    y, z = SOME.get(e.kind, (1, .4))
    return [0, y * e.eye, z * e.w]
def corners(q, e):
    f, b, l, u = q; f *= e.w; b *= e.w; l *= e.w; u *= e.h
    return [[-l, u, b + f], [-l, u, -b + f], [l, u, -b + f], [l, u, b + f]]
def hand(e, t):                                             # Player.getRopeHoldPosition
    side = 1. if e.df >> 1 & 1 else -1.
    pitch = (e.pitch[1] + t * .5 * (e.pitch[0] - e.pitch[1])) * R
    body = (e.body[0] + t * (e.body[1] - e.body[0])) * R
    if e.df >> 15 & 1 or e.df >> 28 & 1:
        yaw = (e.yaw[0] + t * (e.yaw[1] - e.yaw[0])) * R
        lx, lz = -math.sin(yaw), math.cos(yaw); mx, _, mz = e.vel; a = 0
        if mx * mx + mz * mz > 0:
            a = math.copysign(math.acos((mx * lx + mz * lz) / math.hypot(mx, mz)), mx * lz - mz * lx)
        s, c = math.sin(-a), math.cos(-a); x, y = .22 * side, -.11
        v = xrot([x * c + y * s, y * c - x * s, .85], -pitch)
    elif e.df >> 13 & 1: v = xrot([.22 * side, .2, -.15], -pitch)
    else: v = [.22 * side, e.h - 1, -.2 if e.flags >> 11 & 1 else .07]
    return add(e.at(t), rot(v, -body))
def eyes(e, t):                                             # LocalPlayer's
    side = 1. if e.df >> 1 & 1 else -1.
    p = e.at(t); p[1] += e.eye
    return add(p, rot(xrot([.39 * side, -.6, .3], -e.pitch[1] * R), -e.yaw[1] * R))
def light(p):                                               # what t_entrope.s says is there
    x, y, z = map(math.floor, p)
    return x * 3 + y * 5 + z * 7 & 15, x + 2 * y + 11 * z & 15
def strip(a, b, sag):
    d = [q - p for p, q in zip(a, b)]
    k = .05 / 2 / max(math.hypot(d[0], d[2]), 1e-6); ox, oz = d[2] * k, d[0] * k
    def pair(i, fudge):
        p = i / 24
        y = d[1] * p if not sag else d[1] * p * p if d[1] > 0 else d[1] - d[1] * (1 - p) ** 2
        q = add(a, [d[0] * p, y, d[2] * p])
        return add(q, [-ox, fudge, oz]), add(q, [ox, .05 - fudge, -oz])
    for back, fudge in ((0, .05), (1, 0.)):
        for i in range(24):
            f = .7 if i % 2 == back else 1.
            col = 255 << 24 | sum(int(F(F(c) * F(f)) * 255) << 8 * n for n, c in enumerate((.5, .4, .3)))
            (a0, b0), (a1, b1) = pair(i, fudge), pair(i + 1, fudge)
            yield col, (a0, b0, b1, a1)
def case(name, e, o, t=.25):
    """o: an E that is there, ('eyes', E) the own player"""
    here = e.at(t); quad = None
    own = isinstance(o, tuple); h = o[1] if own else o
    if own: to = eyes(h, t)
    elif h.kind in ('player', 'mannequin'): to = hand(h, t)
    elif h.kind == 'leash_knot': to = [math.floor(h.pos[0]) + .5, math.floor(h.pos[1]) + .575, math.floor(h.pos[2]) + .5]
    else:
        to = add(h.at(t), [0, h.eye * .7, 0]); q = (0, .64, .382, .88) if boat(e.kind) else QUAD.get(e.kind)
        if q and h.kind in HOLD:
            quad = [(add(here, rot(a, -e.turn(t))), add(h.at(t), rot(b, -h.turn(t)))) for a, b in zip(corners(q, e), corners(HOLD[h.kind], h))]
    ropes = quad or [(add(here, rot(tied(e), -e.turn(t))), to)]
    (s0, b0), (s1, b1) = light(ropes[0][0]), light(ropes[0][1])
    quads = [q for a, b in ropes for q in strip(a, b, not quad)]
    print('    .p2align 3\n9: .asciz "%s"\n    .p2align 3\n    .asciz "minecraft:%s"\n    .p2align 3\n    .asciz "minecraft:%s"\n    .p2align 3' % (name, e.kind, h.kind))
    e.put(); h.put()
    print('    .long 0x%08x, %d, %d, %d' % (bits(t), own, len(quads), (s0 + s1) // 2 << 4 | (b0 + b1) // 2))
    for col, ps in quads: print('    .long 0x%08x, ' % col + ', '.join('0x%08x' % bits(c) for p in ps for c in p))
    print('    .section __DATA,__const\n    .quad 9b\n    .section __TEXT,__const')
print('.section __DATA,__const\n.p2align 3\nropes:\n.section __TEXT,__const')
cow = lambda **k: E('cow', **k)
knot = E('leash_knot', pos=(6.5, 1.375, -2.5), step=(0, 0, 0), eye=.2, h=.5, w=.375)
for k in ['cow', 'sulfur_cube', *SOME]: case('a %s at a knot' % k.replace('_', ' '), E(k), knot)
for k in [*QUAD, 'oak_boat', 'bamboo_raft', 'spruce_chest_boat']: case('a %s at a knot' % k.replace('_', ' '), E(k, w=1.4, h=1.6), knot, .75)
low = E('leash_knot', pos=(-4.5, -9.625, -2.5), step=(0, 0, 0), eye=.2)
case('down to a knot', cow(), low); case('straight up', E('sulfur_cube', step=(0, 0, 0), pos=(6.5, -3, -2.5)), knot, 0.)
for sits, ages in (((1, 0, 0), (0, 13, 27, 28, 33, 39, 60)), ((0, 0, 1), (0, 11, 23, 24, 40, 51))):
    for a in ages:
        for baby in (0, 128): case('a camel %d ticks %s' % (a, 'down' if sits[0] else 'up'), E('camel', d=[(201 - a) * v for v in sits], flags=1 | baby, h=2.375 if not baby else 1.2, w=1.7), knot)
case('a sitting camel', E('camel', d=(0, 50, 0), h=.945, w=1.7), knot)
for k in ('happy_ghast', 'ghast'):
    g = E(k, pos=(5, 9, -3), w=4., h=4., eye=2.6, body=(-100, 100))
    for m in ('cow', 'llama', 'wolf'): case('a %s at a %s' % (m, k), E(m), g)
    for m in [*QUAD, 'oak_boat', 'bamboo_chest_raft']: case('a %s at a %s' % (m, k), E(m, w=1.4, h=1.6), g)
case('a horse at a cow', E('horse', w=1.4, h=1.6), cow(pos=(-3, 1, 7))); case('a wolf at a boat', E('wolf'), E('oak_boat', pos=(-3, 1, 7), eye=.5625, h=.5625, w=1.375))
for left in (0, 2):
    p = lambda df=0, **k: E('player', **{**dict(pos=(1, -1, -4), h=1.8, w=.6, eye=1.62, df=left | df), **k})
    case('a player stands', cow(), p()); case('a player sneaks', cow(), p(flags=1 | 2048, h=1.5)); case('a player swims', cow(), p(1 << 13, h=.6))
    for n, v in enumerate([(0, -.5, 0), (.5, .1, .2), (-.5, .1, .2), (.3, 0, -.9)]):
        case('a player glides %d' % n, cow(), p(1 << 15, h=.6, vel=v)); case('a player spins %d' % n, cow(), p(1 << 28, h=.6, vel=v))
    for t in (0., .5, 1.): case('through the eyes', cow(), ('eyes', p()), t)
case('a mannequin', cow(), E('mannequin', pos=(1, -1, -4), h=1.8, w=.6, eye=1.62))
print('.section __DATA,__const\n    .quad 0\n.text')
