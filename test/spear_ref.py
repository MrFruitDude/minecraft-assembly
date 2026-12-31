#!/usr/bin/env python3
"""Reference for spears in test/t_entspear.s: python3 -I test/spear_ref.py "entity-models.json" > build/t_entspear/rows.inc
Written from Horizon's spear.rs, mobs/anim.rs (pose_arm, humanoid), mobs/render.rs (posed_hand) and first_person.rs, apart
from the assembly; anchored to the numbers in spear.rs's own tests before anything is printed."""
import math, struct
from math import pi, sqrt, radians
SCALE = 65536 / (2 * pi)
f32 = lambda x: struct.unpack('f', struct.pack('f', x))[0]
TAB = [f32(math.sin(i / SCALE)) for i in range(65536)]
TAB[0] = TAB[32768] = 0.0; TAB[16384] = 1.0; TAB[49152] = -1.0
def msin(a):
    a = f32(a)
    return TAB[int(a * SCALE + .5) & 65535] if a >= 0 else -TAB[int(-a * SCALE + .5) & 65535]
def mcos(a): return TAB[int(abs(f32(a)) * SCALE + 16384.5) & 65535]
def mul(*ms):
    r = ms[0]
    for m in ms[1:]: r = [[sum(r[i][k] * m[k][j] for k in range(4)) for j in range(4)] for i in range(4)]
    return r
def T(x, y, z): return [[1, 0, 0, x], [0, 1, 0, y], [0, 0, 1, z], [0, 0, 0, 1]]
def Rr(axis, a):
    c, s = math.cos(a), math.sin(a); m = [[float(i == j) for j in range(4)] for i in range(4)]
    p, q = [(1, 2), (2, 0), (0, 1)]['xyz'.index(axis)]
    m[p][p] = m[q][q] = c; m[p][q] = -s; m[q][p] = s
    return m
def R(axis, d): return Rr(axis, radians(d))
def about(r, x, y, z): return mul(T(x, y, z), r, T(-x, -y, -z))
flat = lambda m: [m[i][j] for j in range(4) for i in range(4)]
clamp = lambda v, a, b: a if v < a else b if v > b else v
prog = lambda t, a, b: clamp((t - a) / (b - a), 0., 1.)
# Ease
out_quart = lambda x: 1 - (1 - x) ** 4
out_cubic = lambda x: 1 - (1 - x) ** 3
out_back = lambda x: 1 + 2.70158 * (x - 1) ** 3 + 1.70158 * (x - 1) ** 2
io_sine = lambda x: -(mcos(pi * x) - 1) / 2
def io_expo(x):
    if x in (0, 1): return x
    return 2 ** (20 * x - 10) / 2 if x < .5 else (2 - 2 ** (-20 * x + 10)) / 2
def io_back(x):
    if x < .5: return 4 * x * x * (7.189819 * x - 2.5949094) / 2
    d = 2 * x - 2
    return (d * d * (3.5949094 * d + 2.5949094) + 2) / 2
def io_elastic(x):
    if x in (0, 1): return x
    s = math.sin((20 * x - 11.125) * pi * 4 / 9)
    return -(2 ** (20 * x - 10) * s) / 2 if x < .5 else 2 ** (-20 * x + 10) * s / 2 + 1
out_circ = lambda x: sqrt(1 - (x - 1) ** 2)
in_circ = lambda x: 1 - sqrt(1 - x * x)
class Use:
    def __init__(u, k, t):
        delay, dis, kno, dam = k[0], k[1] + k[0], k[2] + k[0], k[3] + k[0]
        u.rise = prog(t, 0, delay)
        u.start, u.mid, u.end = prog(u.rise, 0, .5), prog(u.rise, .5, .8), prog(u.rise, .8, 1)
        u.sway = prog(t, dis - 20, dis)
        u.lower = out_cubic(io_elastic(prog(t - 20, kno - 40, kno)))
        u.back = prog(t, dam - 5, dam)
        u.inten = 2 * out_circ(u.sway) - 2 * in_circ(u.back)
        u.slow, u.fast = msin(radians(t * 19)) * u.inten, msin(radians(t * 30)) * u.inten
def hit(t): return .4 * (out_quart(prog(t, 1, 3)) - io_sine(prog(t, 3, 10)))
def held(k, since, t, right):
    u, f = Use(k, t), 1 if right else -1
    return mul(T(f * (u.rise * .15 + u.end * -.05 + u.sway * -.1 + u.slow * .005), u.rise * -.075 + u.mid * .075 + u.fast * .01,
                 u.start * .05 + u.end * -.05 + u.slow * .005),
               about(R('x', -65 * io_back(u.rise) - 35 * u.lower + 100 * u.back - .5 * u.fast), 0, .1, 0),
               about(R('y', -f * (-90 * prog(u.rise, .5, .55) + 90 * u.sway + 2 * u.slow)), f * .15, 0, 0), T(0, -hit(since), 0))
def jab(a, right):
    f = 1 if right else -1
    s, m, e = io_sine(prog(a, 0, .05)), out_back(prog(a, .05, .2)), io_expo(prog(a, .4, 1))
    return mul(T(f * .1 * (s - m), -.075 * (s - e), .65 * (s - m)), R('x', -70 * (s - e)), T(0, 0, -.25 * (e - m)))
def arm(k, t, right, hx, hy, low):
    f = 1 if right else -1
    y, x, z = -.1 * f + hy, -pi / 2 + hx + .8 - (.9599311 if low else 0), 0
    y, x = clamp(y, -pi / 3, pi / 3), clamp(x, -2 * pi / 3, pi / 6)
    if t > 0:
        u = Use(k, t)
        y += -f * radians(u.fast) * u.inten
        z = -f * radians(u.slow) * u.inten * .5
        x += radians(-40 * u.start + 30 * u.mid - 20 * u.end + 20 * u.lower + 10 * u.back + .6 * u.slow * u.inten)
    return x, y, z
def thrust(s): return prog(s, .05, .2) ** 2, io_expo(prog(s, .4, 1))
def arm_jab(s):
    a, r = thrust(s)
    return radians(90 * io_sine(prog(s, 0, .05)) - 120 * a + 30 * r)
def item_jab(s, fwd):
    a, r = thrust(s)
    return mul(about(R('x', -70 * (a - r)), 0, -.125, .125), T(0, fwd * (a - r), 0))
def item_use(k, t, s, right):
    a, r = thrust(s); u = Use(k, t); f = 1 if right else -1
    return mul(T(0, 0, -.38 * (1 - out_back(1 - u.rise) - u.back)),
               about(R('x', -(70 * (u.rise - u.back) - 40 * (a - r))), 0, -.03125, .125),
               about(R('y', f * 90 * (u.rise - u.sway + 3 * r + a)), 0, 0, .125))
# spear.rs effective_kinetic_components_drive_the_first_person_pose, the_jab_starts_and_ends_at_rest
K = (20, 200, 400, 600)
for right in (0, 1):
    got = flat(mul(T(.56 if right else -.56, -.52, -.72), held(K, 100, 10, right)))
    want = [1, 0, 0, 0, 0, .8433914, -.53729963, 0, 0, .53729963, .8433914, 0, .635 if right else -.635, -.5418391, -.61627007, 1]
    assert max(abs(a - b) for a, b in zip(got, want)) < 1e-5, got
assert abs(Use(K, 210).sway - .5) < 1e-9 and abs(Use(K, 420).lower - .875) < 1e-6 and abs(Use(K, 617.5).back - .5) < 1e-9
assert arm_jab(0) == 0 and abs(arm_jab(.05) - pi / 2) < 1e-5 and arm_jab(.2) < 0 and abs(arm_jab(1)) < 1e-5
E4 = [[float(i == j) for j in range(4)] for i in range(4)]
near = lambda a, b: max(abs(x - y) for x, y in zip(flat(a), flat(b))) < 1e-5
assert near(jab(0, 1), E4) and near(jab(1, 1), E4) and near(item_jab(0, .38), E4) and near(item_jab(1, .38), E4)
assert abs(jab(.2, 1)[0][3] + jab(.2, 0)[0][3]) < 1e-6

# spear.rs Kinetic::of: name, attack, delay, dismount, knockback, damage (seconds)
SPEARS = [('wooden', .65, .75, 5, 10, 15), ('stone', .75, .7, 4.5, 9, 13.75), ('copper', .85, .65, 4, 8.25, 12.5),
          ('iron', .95, .6, 2.5, 6.75, 11.25), ('golden', .95, .7, 3.5, 8.5, 13.75), ('diamond', 1.05, .5, 3, 6.5, 10),
          ('netherite', 1.15, .4, 2.5, 5.5, 8.75)]
ticks = lambda s: int(f32(f32(s) * 20))
TIER = {n: ([ticks(v) for v in (d, a, b, c)], ticks(at)) for n, at, d, a, b, c in SPEARS}
def human(model, mob, main, off, lefty, using, used, swing, stab, swung, sneak, swim, pitch, yaw, age):
    """HumanoidModel.setupAnim standing still: x, y, z, xr, yr, zr of the right and the left arm. main, off: a tier,
    'other' or None; swing 0..1 of the left arm when swung; yaw: the head
    against the body"""
    hx, hy = radians(pitch), radians(yaw)
    arms = [[*model['right_arm'][:3], 0., 0., 0.], [*model['left_arm'][:3], 0., 0., 0.]]
    for side in (1, 0):
        right, hand = side == 0, int((side == 1) != bool(lefty))
        item, a = (main, off)[hand], arms[side]
        if item in TIER and not (mob and hand):
            x, y, z = arm(TIER[item][0], used if using == hand + 1 else 0, right, hx, hy, swim > 0 and not mob)
            a[3], a[4] = x, y; a[5] += z
        elif item and not mob: a[3], a[4] = a[3] * .5 - pi / 10, 0.
        else: a[4] = 0.
    if swing > 0:
        left = swung; b = msin(sqrt(swing) * 2 * pi) * .2 * (-1 if left else 1)
        arms[0][2], arms[0][0] = msin(b) * 5, -mcos(b) * 5
        arms[1][2], arms[1][0] = -msin(b) * 5, mcos(b) * 5
        a = arms[1 if left else 0]
        if stab and not mob: a[3] += arm_jab(swing)
        else:
            arms[0][4] += b; arms[1][4] += b; arms[1][3] += b
            a[3] -= msin((1 - (1 - swing) ** 4) * pi) * 1.2 + msin(swing * pi) * -(hx - .7) * .75
            a[4] += b * 2; a[5] += msin(swing * pi) * -.4
    for f, a in zip((1, -1), arms):
        if sneak: a[3] += .4; a[1] += 3.2
        a[5] += f * (mcos(age * .09) * .05 + .05); a[3] += f * msin(age * .067) * .05
    return arms
if __name__ == '__main__':
    out = []
    def row(kind, item, off, lefty, use, part, swing, stab, pitch, yaw, low, hold, m_or_v):
        out.append('    .long %d, %d, %d, %d, %d, %d, %d, %d\n    .float %r, %r, %r, 0\n    .float %s' % (
            kind, item, off, lefty, use, stab, low, hold, part, swing, 0. if kind < 2 else pitch,
            ', '.join('%.9g' % v for v in m_or_v)))
    # 0: first person. in use: hold = ticks since the hit + 1 or 0; the jab when use is 0
    for i, n in enumerate(TIER):
        k, at = TIER[n]
        for lefty in (0, 1):
            for off in (0, 1):
                right = lefty == off
                base = lambda inv: T(.56 if right else -.56, -.52 - .6 * inv, -.72)
                marks = sorted({1, k[0] // 2, k[0] - 2, k[0] + 3, k[1] + k[0] - 8, k[1] + k[0] + 4, k[2] + k[0] - 30, k[2] + k[0] - 9,
                                k[2] + k[0] + 11, k[3] + k[0] - 3, k[3] + k[0] + 7})
                for j, t in enumerate(marks):
                    p, since = (.25, .5, .75)[j % 3], (0, 3, 6)[(i + j) % 3]
                    row(0, i, off, lefty, t, p, 0., 0, 0, 0, 0, since,
                        flat(mul(base(0), held(k, since - 1 + p if since else 0, t - 1 + p, right))))
                for s in (.03, .12, .3, .5, .7, .95):
                    row(1, i, off, lefty, 0, .5, s, 1, 0, 0, 0, 0, flat(mul(base(0), jab(s, right))))
    print('spear_first:\n' + '\n'.join(out) + '\nspear_first_end:')
    print('spear_ticks: .long ' + ', '.join(str(v) for n in TIER for v in TIER[n][0] + [TIER[n][1]]))

    # seen from outside: species 0 player, 1 zombie, 2 piglin
    import json, sys
    M = json.load(open(sys.argv[1]))
    def pivots(name):
        got = {}
        def walk(m):
            for k, v in m['children'].items(): got[k] = v['pose']; walk(v)
        walk(M[name]); return got
    MODEL = [pivots('minecraft:player#main'), pivots('minecraft:zombie#main'), pivots('minecraft:piglin#main')]
    names, n = list(TIER), 0
    print('spear_third:')
    def third(sp, main, off=None, lefty=0, using=0, t=0, count=0, server=0, sneak=0, swim=0., angry=0, pitch=0., head=0., age=40, p=.5, body=30.):
        """count: EN_SWING; server: (ticks, kind, hand) as a server said, or 0"""
        global n
        n += 1
        used = t + p if using else 0
        dur = server[0] if server else TIER[main][1] if main in TIER else 6
        s = min((count - 1 + p) / dur, 1) if count else 0.
        stab = bool(count) and (server[1] == 2 if server else main in TIER)
        swung = int(bool(lefty) != bool(server and count and server[2]))
        a = human(MODEL[sp], sp > 0, main, off, lefty, using, used, s, stab, swung, sneak, swim, pitch, head, age + p)
        m = mul(T(0, 0, -4), T(0, -.125 if sneak and not sp else 0, 0), R('y', 180 - body), R('x', swim * -90))
        k = 1 if sp else .9375
        m = mul(m, [[-k, 0, 0, 0], [0, -k, 0, 0], [0, 0, k, 0], [0, 0, 0, 1]], T(0, -1.501, 0))
        mats, hands = [], [E4, E4]
        for side in (0, 1):
            x, y, z, xr, yr, zr = a[side]
            mats.append(mul(m, T(x / 16, y / 16, z / 16), Rr('z', zr), Rr('y', yr), Rr('x', xr)))
            hand = int((side == 1) != bool(lefty)); item = (main, off)[hand]
            if not item: continue
            h = mul(mats[side], R('x', -90), R('y', 180), T(-.0625 if side else .0625, .125, -.625))
            if stab and s > 0 and side == swung: h = mul(h, item_jab(s, .38 if main in TIER else 0))
            if item in TIER and using == hand + 1: h = mul(h, item_use(TIER[item][0], used, s, side == 0))
            hands[hand] = h
        ix = lambda i: names.index(i) if i in TIER else -2 if i else -1
        code = count | ((server[0] << 8 | server[1] << 16 | server[2] << 18) if server and count else 0)
        print('    .long %d, %d, %d, %d, %d, %d, %d, %d, %d, %d' % (sp, ix(main), ix(off), lefty, using, t, code, sneak, angry, age))
        print('    .float ' + ', '.join('%.9g' % v for v in (p, body, head + body, pitch, swim, 0)))
        for q in mats + hands: print('    .float ' + ', '.join('%.9g' % v for v in flat(q)))
    for sp in (0, 1, 2):
        for lefty in (0, 1):
            for i, tier in enumerate(names):
                third(sp, tier, lefty=lefty, pitch=(-70., 0., 20., 85.)[i % 4], head=(-75., 10., 40.)[i % 3], angry=i & 1)
                for c in (1, 2, 3, 6, 10, 13): third(sp, tier, None if c % 2 else 'other', lefty, count=c, pitch=12., head=-20., angry=c & 1)
    for lefty in (0, 1):
        for i, tier in enumerate(names):
            k = TIER[tier][0]
            for j, t in enumerate((1, k[0] // 2, k[0] - 2, k[0] + 4, k[0] + k[1] - 7, k[0] + k[2] - 12, k[0] + k[2] + 9, k[0] + k[3] - 3, k[0] + k[3] + 9)):
                third(0, tier, lefty=lefty, using=1, t=t, pitch=10., head=15., p=(.25, .75)[j & 1], sneak=int(j == 3), swim=.6 if j == 4 else 0.)
                third(0, 'other' if j & 1 else None, tier, lefty=lefty, using=2, t=t, pitch=-10., head=-15., count=4 if j == 2 else 0)
            third(0, tier, tier, lefty=lefty, using=1, t=k[0] + 6, count=5)
            third(0, tier, None, lefty=lefty, count=4, server=(9, 2, 0)); third(0, tier, None, lefty=lefty, count=4, server=(6, 1, 0))
            third(0, tier, 'other', lefty=lefty, count=5, server=(13, 2, 1)); third(i % 3, tier, 'other', lefty=lefty, count=2, server=(8, 1, 1))
            third(i % 2 * 2, 'other', None, lefty=lefty, count=20, server=(40, 1, 0)); third(0, tier, lefty=lefty, count=0, server=(9, 2, 0))
            third(0, 'other', tier, lefty=lefty, count=3, server=(12, 2, 0), sneak=1)
    print('spear_third_end:')
    print(n, 'rows from outside', file=sys.stderr)
