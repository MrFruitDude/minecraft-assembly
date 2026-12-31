"""Rows for test/t_entfish.s, worked out from Horizon's formulas and not from the code under test: game/items/fishing.rs
fishing_geometry, fishing_line, rod_hand_position, rod_hand_offset, remote_hook_ends; gizmos.rs view_vector;
first_person.rs animation; horizon-core geometry/trig.rs.
  python3 -I test/fishline_ref.py > build/t_entfish/rows.inc"""
import math, struct
F = lambda v: struct.unpack('f', struct.pack('f', v))[0]
b32 = lambda v: struct.unpack('I', struct.pack('f', v))[0]
b64 = lambda v: struct.unpack('Q', struct.pack('d', v))[0]
SCALE = 10430.378350470453
T = [F(math.sin(i / SCALE)) for i in range(65536)]
T[0], T[16384], T[32768], T[49152] = 0., 1., 0., -1.
def sin(a): return T[int(a * SCALE + .5) & 65535] if a >= 0 else -T[int(-a * SCALE + .5) & 65535]
def cos(a): return T[int(abs(a) * SCALE + 16384.5) & 65535]
RAD, PI = F(math.pi / 180), F(math.pi)
def look(yaw, pitch):
    x, y = F(pitch * RAD), F(-yaw * RAD)
    return [F(sin(y) * cos(x)), -sin(x), F(cos(y) * cos(x))]
cross = lambda a, b: [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]
def norm(v):
    n = math.sqrt(sum(a * a for a in v))
    return [a / n for a in v] if n else [0., 0., 0.]
mix = lambda a, b, t: [x + (y - x) * t for x, y in zip(a, b)]
def beside(invert, body, crouch):
    a = F(body * RAD); s, c = sin(a), cos(a); r = invert * .35
    return [-c * r - s * .8, (-.1875 if crouch else 0) - .45, -s * r + c * .8]
def near(invert, yaw, pitch, fov, aspect, old, now, t):
    swing = sin(F(F(math.sqrt(F(old + F((now if now >= old else now + 1) - old) * t))) * PI))
    h = math.tan(F(fov * RAD) / 2) * .05
    f = look(yaw, pitch)
    left = [-a for a in norm(cross(f, [0, 1, 0]))]; up = norm(cross(f, left))
    p = [(f[i] * .05 + up[i] * (h * -.1) - left[i] * (h * aspect * F(invert * F(.525)))) * (960 / fov) for i in range(3)]
    s, c = sin(F(swing * .5)), cos(F(swing * .5))
    p = [p[0] * c + p[2] * s, p[1], p[2] * c - p[0] * s]
    s, c = sin(F(-swing * F(.7))), cos(F(-swing * F(.7)))
    return [p[0], p[1] * c + p[2] * s, p[2] * c - p[1] * s]
OWN, SEEN, OTHER = 0, 1, 2                                  # through the own eyes; the own body from outside; another player
def row(kind, t, hook, hook0, cam, view, pos, pos0, yaw=0., pitch=0., eye=1.62, body=(0., 0.), crouch=0, lefty=0, main=1,
        swing=(0., 0.), fov=70, aspect=16 / 9):
    t, yaw, pitch, eye, aspect = map(F, (t, yaw, pitch, eye, aspect)); body = [F(a) for a in body]; swing = [F(a) for a in swing]
    p = mix(hook0, hook, t)
    invert = 1 if kind == OTHER else 1 if bool(main) != bool(lefty) else -1
    at = mix(pos0, pos, t); at[1] += eye
    turned = F(body[0] + F(F(body[1] - body[0]) * t))
    off = near(invert, yaw, pitch, fov, aspect, *swing, t) if kind == OWN else beside(invert, turned, crouch)
    hand = [a + b for a, b in zip(at, off)]
    d = [F(hand[0] - p[0]), F(hand[1] - (p[1] + .25)), F(hand[2] - p[2])]
    def point(i):
        a = i / 16
        return [p[0] + d[0] * a - cam[0], p[1] + d[1] * (a * a + a) * .5 + .25 - cam[1], p[2] + d[2] * a - cam[2]]
    line = [point(j) for i in range(16) for j in (i, i + 1)]
    f = look(*map(F, view)); r = norm(cross(f, [0, 1, 0])); u = norm(cross(r, f))
    quad = [[p[i] - cam[i] + (r[i] * a + u[i] * b) * .25 for i in range(3)] for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    print('    .quad ' + ', '.join('0x%016x' % b64(v) for v in [*hook, *hook0, *cam, *pos, *pos0]))
    print('    .long ' + ', '.join('0x%08x' % b32(v) for v in [t, *view, yaw, pitch, eye, *body, *swing, fov, aspect]))
    print('    .long %d, %d, %d, %d' % (kind, crouch, lefty, main))
    for v in quad + line: print('    .long ' + ', '.join('0x%08x' % b32(a) for a in v))
print('; made by test/fishline_ref.py\n.section __DATA,__const\n.p2align 3\nrows:')
A = dict(hook=(103.5, 62.9, -40.25), hook0=(103.25, 63.2, -40.5), cam=(100, 65.62, -44), pos=(100, 64, -44), pos0=(99.8, 64.2, -44.3))
n = 0
for kw in (
    dict(kind=OWN, t=0, view=(-43, 21), yaw=-43, pitch=21),
    dict(kind=OWN, t=.25, view=(-43, 21), yaw=-43, pitch=21, main=0),
    dict(kind=OWN, t=.75, view=(130, -60), yaw=130, pitch=-60, lefty=1, fov=110, aspect=1.25),
    dict(kind=OWN, t=.5, view=(200, 88), yaw=200, pitch=88, lefty=1, main=0, fov=30),
    dict(kind=OWN, t=.5, view=(-43, 21), yaw=-43, pitch=21, swing=(1 / 6, 2 / 6)),
    dict(kind=OWN, t=.5, view=(77, 5), yaw=77, pitch=5, swing=(5 / 6, 0), eye=1.27),
    dict(kind=SEEN, t=.25, view=(-43, 21), yaw=-43, pitch=21, body=(-20, -60)),
    dict(kind=SEEN, t=.75, view=(10, 40), yaw=-43, pitch=21, body=(170, 200), crouch=1, eye=1.27),
    dict(kind=SEEN, t=.5, view=(10, 40), body=(33, 33), main=0, swing=(.5, .75)),
    dict(kind=SEEN, t=.5, view=(10, 40), body=(33, 33), lefty=1),
    dict(kind=OTHER, t=0, view=(0, 0), body=(0, 0)),
    dict(kind=OTHER, t=.25, view=(300, -80), body=(-120, 10), lefty=1, main=0),
    dict(kind=OTHER, t=.625, view=(5, 33), body=(90, 80), crouch=1, eye=1.27)):
    row(**{**A, **kw}); n += 1
print('.set ROWS, %d\n.text' % n)
