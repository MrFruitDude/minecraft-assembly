"""The pull of a lead a second time, in Python, from the rules in docs/PARITY-lead.md: build/t_lead/pull.bin for test/t_lead.s.
A case is what _lead_pull reads and writes (208 bytes, the LP of src/lead.s), then i32 whether it pulls and 4 bytes of nothing."""
import math, os, random, struct

f32 = lambda v: struct.unpack('<f', struct.pack('<f', v))[0]
SCALE = 10430.378350470453
TAB = [f32(math.sin(i / SCALE)) for i in range(65536)]
TAB[0], TAB[16384], TAB[32768], TAB[49152] = 0.0, 1.0, 0.0, -1.0
def msin(a):
    v = TAB[int(abs(a) * SCALE + 0.5) & 65535]
    return v if a >= 0 else -v
def mcos(a): return TAB[int(abs(a) * SCALE + 16384.0 + 0.5) & 65535]
RAD = f32(f32(math.pi) / 180.0)
QUAD = [(-.5, .5, .5), (-.5, .5, -.5), (.5, .5, -.5), (.5, .5, .5)]


def turned(p, yaw):
    a = -f32(yaw * RAD); c, s = mcos(a), msin(a)
    return p[0] * c + p[2] * s, p[1], p[2] * c - p[0] * s


def pull(pos, yaw, size, hpos, hyaw, hsize, move, elastic, quad):
    pairs = list(zip(QUAD, QUAD)) if quad else [((0., .5, .5), (0., .5, 0.))]
    total, spin, some = [0., 0., 0.], 0., 0
    for mine, theirs in pairs:
        l = turned((mine[0] * size[0], mine[1] * size[1], mine[2] * size[0]), yaw)
        r = turned((theirs[0] * hsize[0], theirs[1] * hsize[1], theirs[2] * hsize[0]), hyaw)
        d = [(hpos[k] + r[k]) - (pos[k] + l[k]) for k in range(3)]
        far = math.sqrt(d[0] * d[0] + d[1] * d[1] + d[2] * d[2])
        if far < elastic: continue
        f = [v / far * (far - elastic) for v in d]
        spin += l[2] * f[0] - l[0] * f[2]
        if move[0] * f[0] + move[1] * f[1] + move[2] * f[2] >= 0: f = [v * f32(0.3) for v in f]
        total = [a + b for a, b in zip(total, f)]; some = 1
    if quad and some: total, spin = [v * .25 for v in total], spin * .25
    return some, total, spin


if __name__ == '__main__':
    R, out, n = random.Random(20261229), [], [0, 0, 0]
    sizes = [(f32(w), f32(h)) for w, h in ((.9, .9), (.9, 1.4), (1.3965, 1.6), (.6, 1.7), (4., 4.), (.4, .7), (1.375, .5625), (.375, .5), (1.9, 1.75))]
    # Horizon's own: a horse at a ghast's four corners (mob_tick_selects_quad_only_when_both_live_ends_support_it), a pig at a fence
    cases = [((-7.5, 100., -4.5), 90., sizes[2], (.5, 104., .5), 30., sizes[4], (0., 0., 0.), 6., q) for q in (0, 1)]
    cases += [((16.5, 201., .5), 0., sizes[0], (8.5, 201.375, .5), 0., (.375, .5), (0., 0., 0.), 6., 0)]
    while len(cases) < 20000:
        p = [R.uniform(-300, 300), R.uniform(-60, 300), R.uniform(-300, 300)]; e = R.choice((6., 6., 6., 10.)); a = e + 4
        h = [v + R.uniform(-a, a) for v in p]
        yaw = lambda: f32(R.choice((R.uniform(-180, 180), R.uniform(-2000, 2000), 0., 90., -180.)))
        mv = R.choice(((0., 0., 0.), tuple(R.uniform(-1, 1) for _ in range(3))))
        cases.append((p, yaw(), R.choice(sizes), h, yaw(), R.choice(sizes), mv, e, R.randrange(2)))
    for p, y, s, h, hy, hs, mv, e, q in cases:
        some, f, t = pull(p, y, s, h, hy, hs, mv, e, q); n[some] += 1; n[2] += q
        out.append(struct.pack('<3dfI2d3dfI2d3d3d3dd3dd', *p, y, q, *s, *h, hy, 0, *hs, 0, 0, 0, 0, 0, 0, *mv, e, *f, t) + struct.pack('<ii', some, 0))
    os.makedirs('build/t_lead', exist_ok=True)
    b = b''.join(out); assert len(b) == 216 * len(cases)
    open('build/t_lead/pull.bin', 'wb').write(b)
    print('%d cases, %d pull, %d slack, %d with four ropes' % (len(cases), n[1], n[0], n[2]))
