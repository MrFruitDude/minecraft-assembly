"""Rows for test/t_entcrystal.s, worked out from Horizon's formulas and not from the code under test:
beams of crystals and of the dragon (game/mobs/dragon.rs crystal_beam, game/world/end.rs end_crystal_geometry, end_crystal.rs
y), the dying dragon's rays and alpha (dragon/rays.rs, dragon/death_render.rs). A beam's picture repeats every 32 blocks and
Horizon wraps it in the shader; here the tube is cut there, so it is cut here too.
  python3 -I test/crystal_ref.py THE_GAMES.jar > build/t_entcrystal/rows.inc"""
import math, struct, sys, zipfile
F = lambda v: struct.unpack('f', struct.pack('f', v))[0]
SCALE = 10430.378350470453
SIN = [F(math.sin(i / SCALE)) for i in range(65536)]; SIN[0] = SIN[32768] = 0.0; SIN[16384] = 1.0; SIN[49152] = -1.0
msin = lambda a: SIN[int(a * SCALE + .5) & 65535]
def hover(age):
    h = F(F(msin(F(F(age) * F(.2)))) / 2 + .5)
    return F(F(F(h * h) + h) * F(.4) - F(1.4))
class M:                                                # columns
    def __init__(s, c=None): s.c = c or [[float(i == j) for j in range(4)] for i in range(4)]
    def __mul__(s, o): return M([[sum(s.c[k][r] * o.c[c][k] for k in range(4)) for r in range(4)] for c in range(4)])
    def at(s, p): return [sum(s.c[k][r] * p[k] for k in range(3)) + s.c[3][r] for r in range(3)]
def move(x, y, z): m = M(); m.c[3][:3] = [x, y, z]; return m
def scale(x, y, z): m = M(); m.c[0][0], m.c[1][1], m.c[2][2] = x, y, z; return m
def rot(a, t):
    m = M(); i, j = [(1, 2), (2, 0), (0, 1)][a]; c, s = math.cos(t), math.sin(t)
    m.c[i][i] = m.c[j][j] = c; m.c[i][j] = s; m.c[j][i] = -s
    return m
def beam(start, d, time):
    """quads of (x, y, z, u, v, grey), start from the camera"""
    level, long = math.hypot(d[0], d[2]), math.sqrt(sum(a * a for a in d))
    m = move(start[0], start[1] + 2, start[2]) * rot(1, -math.atan2(d[2], d[0]) - math.pi / 2) * rot(0, -math.atan2(level, d[1]) - math.pi / 2)
    v0, v1 = -time * .01, long / 32 - time * .01
    cuts = [v0] + [float(k) for k in range(math.floor(v0) + 1, math.ceil(v1))] + [v1]
    quads = []
    for a, b in zip(cuts, cuts[1:]):
        for i in range(8):
            q = []
            for side, v in ((i, a), (i, b), (i + 1, b), (i + 1, a)):
                f = (v - v0) / (v1 - v0); r = .75 * (.2 + .8 * f); t = side * math.tau / 8
                q.append((*m.at([math.sin(t) * r, math.cos(t) * r, f * long]), side / 8, v - math.floor(a), math.floor(f * 255 + .5)))
            quads.append(q)
    return quads
class Lcg:
    def __init__(s, seed): s.s = (seed ^ 0x5DEECE66D) & (1 << 48) - 1
    def f(s): s.s = (s.s * 0x5DEECE66D + 11) & (1 << 48) - 1; return (s.s >> 24) / (1 << 24)
def rays(m, t):
    over = min((t - .8) / .2, 1) if t > .8 else 0
    inner, outer = int((1 - over) * 255) << 24 | 0xFFFFFF, 0xFF00FF
    r, h, out = Lcg(432), math.sqrt(3) / 2, []
    for _ in range(math.floor((t + t * t) / 2 * 60)):
        a = [r.f() * math.tau for _ in range(6)]; a[5] += t * math.pi / 2
        for k in range(6): m = m * rot(k % 3, a[k])
        long = r.f() * 20 + 5 + over * 10; wide = r.f() * 2 + 1 + over * 2
        o, p = m.at([0, 0, 0]), [m.at(q) for q in ([-h * wide, long, -.5 * wide], [h * wide, long, -.5 * wide], [0, long, wide])]
        for i in range(3):
            a, b = p[i], p[(i + 1) % 3]
            out.append([(*o, inner), (*a, outer), (*b, outer), (*b, outer)])
    return out
png = zipfile.ZipFile(sys.argv[1]).read('assets/minecraft/textures/entity/end_crystal/end_crystal_beam.png')
print('.set BEAM_W, %d\n.set BEAM_H, %d' % struct.unpack_from('>II', png, 16))
fl = lambda v: ', '.join('%.9g' % x for x in v)
def put(label, name, head, quads, beams):
    print(f'{label}:\n    .asciz "{name}"\n    .p2align 3')
    for h in head: print('   ', h)
    print(f'    .long {len(quads)}, 0')
    for q in quads:
        for v in q:
            print('    .float ' + fl(v[:5] if beams else v[:3]))
            print('    .long %#x' % (0xff000000 | v[5] * 0x10101 if beams else v[3]))
names = []
# a crystal: where, age, part of a tick, its target
for n, (name, pos, age, part, target) in enumerate([
    ('short, up', (3.5, 60.0, -7.5), 0, .25, (0, 70, 1)), ('level', (10.5, 5.0, 4.5), 33, .5, (2, 5, 4)),
    ('across three pictures', (30.5, -20.0, 40.5), 1234, .75, (-12, 25, -8)), ('down', (.5, 80.0, .5), 57, 0.0, (0, 10, 0)),
    ('from a multiple of 100 ticks', (5.5, 9.0, 5.5), 200, 0.0, (40, 1, -11))]):
    t = [c + .5 for c in target]; y = hover(age + part)
    names.append(f'c{n}')
    put(f'c{n}', name, ['.quad 0', f'.long {age}, 0', '.double %r, %r, %r' % pos, '.double %r, %r, %r' % pos, '.long %d, %d, %d, 0' % target,
        '.quad 0, 0', '.float %r, 0' % part], beam(t, [pos[0] - t[0], pos[1] - t[1] + y, pos[2] - t[2]], age + part), True)
# the dragon and the crystal that heals it
for n, (name, pos, prev, age, part, crystal, cage) in enumerate([
    ('a dragon above', (4.0, 90.0, -12.0), (3.0, 91.0, -14.0), 77, .5, (22.5, 77.0, 9.5), 1077), ('and near', (-6.0, 71.5, 3.0), (-6.5, 71.0, 3.5), 5, .125, (-9.5, 80.0, 9.5), 9)]):
    at = [a + (b - a) * part for a, b in zip(prev, pos)]
    names.append(f'd{n}')
    put(f'd{n}', name, ['.quad 1', f'.long {age}, {cage}', '.double %r, %r, %r' % pos, '.double %r, %r, %r' % prev,
        '.double %r, %r, %r, 0' % crystal, '.float %r, 0' % part],
        beam(at, [crystal[0] - at[0], crystal[1] + hover(cage + part) - at[1], crystal[2] - at[2]], age + part), True)
print('    .p2align 3\nbeams:\n    .quad ' + ', '.join(names) + ', 0')
names = []
for n, (death, part) in enumerate([(1, 0.0), (10, .5), (50, .25), (100, 0.0), (160, 0.0), (170, .5), (199, .75), (200, .5)]):
    yaw = 35.0; pos = (6.0, 12.0, -30.0); t = min(death + part, 200) / 200
    m = move(*pos) * rot(1, math.radians(-yaw)) * move(0, 0, 1) * scale(-1, -1, 1) * move(0, -1.501, 0) * move(0, -1, -2)
    names.append(f'r{n}')
    put(f'r{n}', 'dying since %g ticks' % (death + part), [f'.long {death}, {math.floor(F(F(1 - F(t)) * 255))}', '.float %r, %r' % (part, yaw), '.double %r, %r, %r' % pos], rays(m, t), False)
print('    .p2align 3\ndeaths:\n    .quad ' + ', '.join(names) + ', 0')
