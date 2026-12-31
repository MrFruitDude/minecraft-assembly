"""Reference for the first-person hand of entmodel.s: python3 -I test/hand_ref.py entity-models.json out.bin
Written from horizon-client/src/first_person.rs, camera.rs and frame_geometry.rs, apart from the assembly. The bare
arm is anchored to vanilla's own matrices, which first_person.rs has in its tests (one-handed map)."""
import json, math, struct, sys
SCALE = 65536 / (2 * math.pi)
f32 = lambda x: struct.unpack('f', struct.pack('f', x))[0]
TAB = [f32(math.sin(i / SCALE)) for i in range(65536)]
TAB[0] = TAB[32768] = 0.0; TAB[16384] = 1.0; TAB[49152] = -1.0
def msin(a):
    a = f32(a)
    return TAB[int(a * SCALE + .5) & 65535] if a >= 0 else -TAB[int(-a * SCALE + .5) & 65535]
def mcos(a): return TAB[int(abs(f32(a)) * SCALE + 16384.5) & 65535]
PI = math.pi
def mul(*ms):
    r = ms[0]
    for m in ms[1:]:
        r = [[sum(r[i][k] * m[k][j] for k in range(4)) for j in range(4)] for i in range(4)]
    return r
def T(x, y, z): return [[1, 0, 0, x], [0, 1, 0, y], [0, 0, 1, z], [0, 0, 0, 1]]
def S(x, y, z): return [[x, 0, 0, 0], [0, y, 0, 0], [0, 0, z, 0], [0, 0, 0, 1]]
def R(axis, deg):
    c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    m = [[float(i == j) for j in range(4)] for i in range(4)]
    a, b = [(1, 2), (2, 0), (0, 1)]['xyz'.index(axis)]
    m[a][a] = m[b][b] = c; m[a][b] = -s; m[b][a] = s
    return m
def flat(m): return [m[i][j] for j in range(4) for i in range(4)]
def arm(left, inv, a):
    f = -1 if left else 1
    root = math.sqrt(a)
    return mul(T(f * (-.3 * msin(root * PI) + .64000005), .4 * msin(root * 2 * PI) - .6 - inv * .6, -.4 * msin(a * PI) - .71999997),
               R('y', f * 45), R('y', f * msin(root * PI) * 70), R('z', f * msin(a * a * PI) * -20), T(-f, 3.6, 3.5),
               R('z', f * 120), R('x', 200), R('y', f * -135), T(f * 5.6, 0, 0))
def one_map(left, inv, a):
    f = -1 if left else 1
    return mul(T(f * .125, -.125, 0), R('z', f * 10), arm(left, inv, a))
# first_person.rs maps_draw_the_arms_under_them_as_vanilla: from vanilla's PoseStack
VANILLA = [
 (0, 0., 0., [-0.2350201, -0.7860474, -0.5717472, 0, 0.24694103, 0.52063686, -0.8172866, 0, 0.9400987, -0.33326668, 0.07174723, 0, 0.65913033, -1.1543381, -0.73980355, 1]),
 (1, .25, .3, [-0.496764183, 0.842899859, -0.206748933, 0, 0.720257163, 0.267488271, -0.640062213, 0, -0.484205425, -0.466872513, -0.73998332, 0, -0.597159564, -1.41607976, -0.732875586, 1]),
 (0, .6, .85, [-0.47355181, -0.840320408, -0.263837963, 0, 0.0816560537, 0.256377965, -0.963121355, 0, 0.876972735, -0.477631807, -0.0527910516, 0, 0.618886769, -1.64829361, -0.722987831, 1])]
for left, inv, a, want in VANILLA:
    got = flat(one_map(left, inv, a))
    assert max(abs(x - y) for x, y in zip(got, want)) < 1e-5, (left, got)
def swing(f, a):
    root = math.sqrt(a)
    return mul(T(f * -.4 * msin(root * PI), .2 * msin(root * 2 * PI), -.2 * msin(a * PI)),
               R('y', f * (45 - msin(a * a * PI) * 20)), R('z', f * msin(root * PI) * -20), R('x', msin(root * PI) * -80), R('y', f * -45))
def item(left, inv, a, name, use):
    f = -1 if left else 1
    base = T(f * .56, -.52 - inv * .6, -.72)
    if use is None: return mul(base, swing(f, a))
    remaining, dur, partial = use
    used = dur - (remaining - partial + 1)
    if name in ('shield', 'goat_horn', 'spyglass'): return base
    if name == 'brush':
        d = math.fmod(remaining, 10) - partial + 1
        sw = R('x', -15 + 75 * mcos((1 - d / 10) * 2 * PI))
        if left: return mul(base, T(.1, .83, .35), R('x', -80), R('y', -90), sw, T(-.3, .22, .35))
        return mul(base, T(-.25, .22, .35), R('x', -80), R('y', 90), sw)
    row = {'bow': (-.2785682, .18344387, .15731531, -13.935, 35.3, .04), 'crossbow': (-.4785682, -.094387, .05731531, -11.935, 65.3, .04),
           'trident': (-.5, .7, .1, -55, 35.3, .2)}.get(name)
    if row:
        if name == 'bow': p = used / 20; p = min((p * p + 2 * p) / 3, 1)
        else: p = min(used / (25 if name == 'crossbow' else 10), 1)
        x, y, z, pitch, yaw, back = row
        shake = msin((used - .1) * 1.3) * (p - .1) if p > .1 else 0
        return mul(base, T(f * x, y, z), R('x', pitch), R('y', f * yaw), R('z', f * -9.785), T(0, shake * .004, 0), T(0, 0, p * back),
                   S(1, 1, 1 + p * .2), R('y', f * -45))
    time = remaining - partial + 1; fr = time / dur
    j = 1 - fr ** 27
    return mul(T(0, abs(mcos(time / 4 * PI) * .1) if fr < .8 else 0, 0), T(j * .6 * f, j * -.5, 0), R('y', f * j * 90), R('x', j * 10), R('z', f * j * 30), base)
def view(pitch, yaw):               # camera.rs view_matrix, looks along -z
    p, y = math.radians(pitch), math.radians(yaw)
    cp, sp, cy, sy = math.cos(p), math.sin(p), math.cos(y), math.sin(y)
    return [[-cy, 0, -sy, 0], [-sy * sp, cp, cy * sp, 0], [sy * cp, sp, -cy * cp, 0], [0, 0, 0, 1]]
wrap = lambda d: (d + 180) % 360 - 180
def world(pitch, yaw, bobs, partial):
    xb, yb, xo, yo = bobs
    v = view(pitch, yaw)
    return mul([[v[j][i] for j in range(4)] for i in range(4)], R('x', (pitch - (xo + (xb - xo) * partial)) * .1),
               R('y', wrap(yaw - (yo + (yb - yo) * partial)) * .1))
models = json.load(open(sys.argv[1]))
def part(name):                     # an arm of the slim player: where it turns
    def find(m):
        for k, v in m['children'].items():
            if k == name: return v
            r = find(v)
            if r: return r
    return find(models['minecraft:player_slim#main'])['pose']
out = b''
n = 0
def case(name, hand, lefty, height, sw, pitch=0., yaw=180., bobs=None, use=None, partial=.5):
    """height, sw: (a tick ago, now)"""
    global out, n
    bobs = bobs or (pitch, yaw, pitch, yaw)
    left = bool(lefty) != bool(hand)
    inv = 1 - (height[0] + (height[1] - height[0]) * partial)
    now = sw[1] if sw[1] >= sw[0] else sw[1] + 1
    a = sw[0] + (now - sw[0]) * partial
    w = world(pitch, yaw, bobs, partial)
    if name.endswith('_spear'): inv *= 1.95
    if name: m = mul(w, item(left, inv, a, name, use and (use[0], use[1], partial)))
    else:
        p = part('left_arm' if left else 'right_arm')
        m = mul(w, arm(left, inv, a), T(p[0] / 16, p[1] / 16, p[2] / 16), R('z', math.degrees(-.1 if left else .1)))
    out += (('minecraft:' + name) if name else '-').encode().ljust(48, b'\0')
    out += struct.pack('<2i11f2if16f', hand, lefty, height[0], height[1], sw[0], sw[1], pitch, yaw, *bobs, partial,
                       use[0] if use else 0, use[1] if use else 0, 0., *flat(m))
    n += 1
for lefty in (0, 1):
    for hand in (0, 1):
        for name in ('diamond_sword', 'stone', 'iron_spear') + (('',) if hand == 0 else ()):
            for h in ((1., 1.), (.2, .6)):
                for sw in ((0., 0.), (1 / 6, 2 / 6), (4 / 6, 5 / 6), (.5, 0.)):
                    case(name, hand, lefty, h, sw)
            case(name, hand, lefty, (1., 1.), (.3, .5), 25., 40., (20., 30., 10., 20.), partial=.25)
            case(name, hand, lefty, (1., 1.), (0., 0.), -60., -179., (-60., 175., -50., 170.), partial=.75)
        for name, dur in (('bow', 72000), ('crossbow', 72000), ('trident', 72000), ('shield', 72000), ('apple', 32), ('potion', 32),
                          ('dried_kelp', 16), ('brush', 200), ('goat_horn', 140), ('spyglass', 1200)):
            for used in (1, 3, 7, 12, 15, 24, 31, 60):
                if used < dur: case(name, hand, lefty, (1., 1.), (0., 0.), 10., 200., use=(dur - used, dur), partial=.25)
open(sys.argv[2], 'wb').write(struct.pack('<2i', n, 0) + out)
print(n, 'cases')
