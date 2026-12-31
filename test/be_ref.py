# Expected numbers for test/t_entbe.s, from the formulas of reference/horizon: block_entity_render.rs (Kind::Sign,
# Kind::Bell), fire_render.rs. Prints the rows of the table; nothing of the game is read.
#   python3 -I test/be_ref.py
from math import cos, sin, pi, radians
I = lambda: [[float(i == j) for j in range(4)] for i in range(4)]
mul = lambda a, b: [[sum(a[i][k]*b[k][j] for k in range(4)) for j in range(4)] for i in range(4)]
def T(x, y, z): m = I(); m[0][3], m[1][3], m[2][3] = x, y, z; return m
def S(x, y, z): m = I(); m[0][0], m[1][1], m[2][2] = x, y, z; return m
def RY(a): m = I(); m[0][0] = m[2][2] = cos(a); m[0][2] = sin(a); m[2][0] = -sin(a); return m
def at(m, x, y, z): return [m[i][0]*x + m[i][1]*y + m[i][2]*z + m[i][3] for i in range(3)]
def chain(*ms):
    r = I()
    for m in ms: r = mul(r, m)
    return r
YROT = dict(south=0, west=90, north=180, east=270)
def sign(state, wall, hanging, angle, back, line, glow):
    turn = RY(pi) if back else I()
    a = RY(radians(-angle))
    if hanging:
        m = chain(T(.5, .9375, .5), a, T(0, -.3125, 0), turn, T(0, -.32, .073), S(.0140625, -.0140625, .0140625)); h = 9
    else:
        m = chain(T(.5, .5, .5), a, T(0, -.3125, -.4375) if wall else I(), turn, T(0, 1/3, .046666667), S(.010416667, -.010416667, .010416667)); h = 10
    # "Hi": H is 6 wide with its gap, i 2: x = -4, the second letter starts at 2
    y, z = line*h - 2*h, .05 if glow else 0
    p = at(m, -4, y, z) + at(m, -4, y + 8, z) + at(m, 2, y, z)
    print('    SIGN "minecraft:%s", %d, %d, %d, %s' % (state, back, line, glow, ', '.join('%.6f' % v for v in p)))
for r in (0, 3, 10): sign('oak_sign[rotation=%d]' % r, 0, 0, r*22.5, r == 10, r % 4, r == 3)
for f in YROT: sign('oak_wall_sign[facing=%s]' % f, 1, 0, YROT[f], f == 'west', 1, f == 'east')
for r in (5, 12): sign('oak_hanging_sign[rotation=%d]' % r, 0, 1, r*22.5, r == 12, 3, r == 5)
for f in YROT: sign('oak_wall_hanging_sign[facing=%s]' % f, 1, 1, YROT[f], f == 'north', 0, 0)
t = 3.5
b = sin(t/pi)/(4 + t/3)
print('; bell 3.5 ticks after a hit: %.6f, sin %.6f, cos %.6f' % (b, sin(b), cos(b)))
def flames(w, h, yaw):
    s = w*1.4; left = h/s; half, y, z, i = .5, 0., .3 - int(left)*.02, 0
    m = chain(RY(pi - radians(yaw)), S(s, s, s)); out = []
    while left > 0:
        out.append(at(m, -half, y, z) + at(m, half, y + 1.4, z))
        left -= .45; y += .45; half *= .9; z -= .03; i += 1
    return out
for w, h, yaw in ((.6, 1.8, 0), (1.4, .9, 130)):
    f = flames(w, h, yaw)
    print('    FLAME %g, %g, %g, %d, %s' % (w, h, yaw, len(f), ', '.join('%.6f' % v for v in f[0] + f[-1])))
