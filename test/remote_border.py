"""border.s without a server: the six packets of the world border against WorldBorder and WorldBorderRenderer worked out here,
its movement, what stands in the player's way, the warning and the wall; no window.

    python3 -B test/remote_border.py         (after build/t_remote/build.sh; RUN=another build)
"""
import math, random, shutil, struct

import remote_live as live
from remote_tags import var

FOLDER = live.ROOT / 'build/t_remote/border'
f32 = lambda v: struct.unpack('>f', struct.pack('>f', v))[0]
MAX = 59999968.0


class Border:
    """horizon-core/src/geometry/border.rs and worldborder.rs"""
    def __init__(self):
        self.x = self.z = 0.0; self.limit = 29999984; self.still(MAX); self.blocks, self.time = 5, 300
    def still(self, size): self.size = self.before = size; self.left = 0; self.a = self.b = size; self.dur = 0; self.moving = False
    def set(self, size): self.still(min(max(size, 1.0), MAX))
    def lerp(self, a, b, n):
        if a == b: return self.still(b)
        self.a, self.b, self.dur, self.left, self.moving = a, b, n, n, True
        self.size = self.before = a
    def tick(self):
        if not self.moving: return
        self.left -= 1
        self.before = self.size
        part = (self.dur - self.left) / self.dur
        self.size = self.a + part * (self.b - self.a) if part < 1 else self.b
        if self.left <= 0: self.still(self.b)
    def bounds(self, partial=0.0):
        s = self.before + partial * (self.size - self.before)
        c = lambda v: min(max(v, -self.limit), self.limit)
        return c(self.x - s / 2), c(self.z - s / 2), c(self.x + s / 2), c(self.z + s / 2)
    def distance(self, x, z):
        a, b, c, d = self.bounds(); return min(x - a, c - x, z - b, d - z)
    def within(self, x, z, m=0.0):
        a, b, c, d = self.bounds(); return a - m <= x < c + m and b - m <= z < d + m
    def warning(self, x, z):
        speed = abs(self.a - self.b) / self.dur if self.moving else 0.0
        far = max(float(self.blocks), min(speed * self.time, abs(self.b - self.size)))
        d = f32(self.distance(x, z))
        return (1.0 - f32(d / far) if far else math.inf) if d < far else 0.0


def main():
    shutil.rmtree(FOLDER, ignore_errors=True)
    live.LIVE = FOLDER
    (FOLDER / 'home').mkdir(parents=True)
    check = live.check
    c = live.Client()
    c.do('bare', quiet=True)
    b = Border()
    r = random.Random(5)
    bad = {}

    def send(ident, body):
        ok, out = c.do(f'packet {ident} {body.hex()}', quiet=True)
        if out != ['packet 0']:
            check(f'packet {ident} is taken', False, out)

    def line(command): return [[float(v) for v in l.split()[1:]] for l in c.do(command, quiet=True)[1]]
    def close(a, b, eps=0.0): return len(a) == len(b) and all(abs(p - q) <= eps * max(1, abs(q)) for p, q in zip(a, b))
    def note(what, ok, more):
        if not ok: bad.setdefault(what, []).append(more)

    def state(x=0.0, z=0.0):
        got = line(f'border {x!r} {z!r}')[0]
        want = [b.x, b.z, b.size, b.b if b.moving else b.size, b.left, b.limit, b.blocks, b.time, b.distance(x, z), b.within(math.trunc(x), math.trunc(z))]
        note('the fields, how far and what is inside', got == want, (got, want))

    def boxes(x, z, move):
        lo = [min(x, x + move[0]) - .3, 64.0, min(z, z + move[1]) - .3]
        hi = [max(x, x + move[0]) + .3, 65.8, max(z, z + move[1]) + .3]
        got = line('bboxes ' + ' '.join(map(repr, lo + hi + [x, z])))
        m = max(1.0, hi[0] - lo[0], hi[2] - lo[2])
        want = []
        if b.distance(x, z) < 2 * m and b.within(x, z, m):
            p, q, s, t = b.bounds(); far = 1e11
            for w in ([-far, -far, -far, math.floor(p), far, far], [math.ceil(s), -far, -far, far, far, far],
                      [-far, -far, -far, far, far, math.floor(q)], [-far, -far, math.ceil(t), far, far, far]):
                if all(w[i] < hi[i] and w[i + 3] > lo[i] for i in range(3)): want.append(w)
        note('what stands in the way', got[0] == [bool(want), len(want)] and got[1:] == want, (x, z, move, got, want))
        return bool(want)

    def wall(chunks, partial, cam, me):
        got = line(f'bframe {chunks} {partial} ' + ' '.join(map(repr, [*cam, *me])))
        w = b.warning(*me)
        note('the warning', got[0][6] == w or abs(got[0][6] - w) < 2e-7 * max(1, abs(w)), (got[0][6], w))
        rd = chunks * 16.0
        x0, z0, x1, z1 = b.bounds(partial)
        x, y, z = cam
        deep = x0 + rd < x < x1 - rd and z0 + rd < z < z1 - rd
        far = x < x0 - rd or x > x1 + rd or z < z0 - rd or z > z1 + rd
        alpha = 0.0 if deep or far else min(max((1 - b.distance(x, z) / rd) ** 4, 0.0), 1.0)
        if f32(alpha) <= 0:
            note('no wall where none is near', got[0][0] == 0 and len(got) == 1, got[0])
            return 0
        tint = 0x20a0ff if not b.moving else 0xff3030 if b.b < b.a else 0x40ff80
        color = [f32((tint >> s & 255) / 255) for s in (16, 8, 0)] + [alpha]
        note('its colour and how clear it is', close(got[0][2:6], color, 3e-7), (got[0], color))
        h = max(chunks * 64, 2048)
        v0 = -((y * .5) % 1.0); v1 = v0 + h
        ex0, ex1, ez0, ez1 = x0 + .01, x1 - .01, z0 + .01, z1 - .01
        ax, bx = max(math.floor(x - rd), ex0), min(math.ceil(x + rd), ex1)
        az, bz = max(math.floor(z - rd), ez0), min(math.ceil(z + rd), ez1)
        ux, uz = (math.floor(ax) & 1) * .5, (math.floor(az) & 1) * .5
        vx, vz = ux + (bx - ax) / 2, uz + (bz - az) / 2
        quads = {0: ((ax, ez1, ux), (bx, ez1, vx)), 1: ((ax, az, uz), (ax, bz, vz)),
                 2: ((bx, az, ux), (ax, az, vx)), 3: ((ex1, bz, uz), (ex1, az, vz))}
        near = sorted([(z - z0, 0, 2), (z1 - z, 1, 0), (x - x0, 2, 1), (x1 - x, 3, 3)])
        want = []
        for d, _, k in near:
            if d < rd:
                (px, pz, pu), (qx, qz, qu) = quads[k]
                want += [[px - x, -y - h, pz - z, pu, v1], [qx - x, -y - h, qz - z, qu, v1], [qx - x, -y + h, qz - z, qu, v0], [px - x, -y + h, pz - z, pu, v0]]
        flat = lambda l: [v for q in l for v in q]
        note('its corners, the nearest side first', got[0][0] * 4 == len(want) == len(got) - 1 and close(flat(got[1:]), flat(want), 3e-6), (cam, got[:3], want[:2]))
        return len(want) // 4

    state()
    seen = blocked = 0
    d = lambda *v: struct.pack('>%dd' % len(v), *v)
    for n in range(150):
        k = r.randrange(8)
        if k == 0:
            b.x, b.z = r.uniform(-50, 50), r.uniform(-50, 50); a, e = r.uniform(4, 90), r.uniform(4, 90); t = r.choice([0, 0, 7, 400])
            b.lerp(a, e, t) if t else b.set(e)
            b.limit, b.blocks, b.time = r.choice([29999984, 29999984, 40]), r.randrange(12), r.randrange(400)
            send(45, d(b.x, b.z, a, e) + var(t) + var(b.limit) + var(b.blocks) + var(b.time))
        elif k == 1: b.x, b.z = r.uniform(-50, 50), float(r.randrange(-50, 50)); send(91, d(b.x, b.z))
        elif k in (2, 3): a, e, t = r.uniform(4, 90), r.uniform(4, 90), r.randrange(1, 30); b.lerp(a, e, t); send(92, d(a, e) + var(t))
        elif k == 4: e = r.choice([0.25, r.uniform(1, 90), 20.0, 21.0, 7e7]); b.set(e); send(93, d(e))
        elif k == 5: b.time = r.randrange(400); send(94, var(b.time))
        elif k == 6: b.blocks = r.randrange(20); send(95, var(b.blocks))
        if n % 3 == 0:
            t = r.randrange(1, 12)
            c.do(f'btick {t}', quiet=True)
            for _ in range(t): b.tick()
        p, q, s, t = b.bounds()
        s, t = min(s, p + 200), min(t, q + 200)
        x, z = r.choice([p, s, (p + s) / 2]) + r.uniform(-3, 3), r.choice([q, t, (q + t) / 2]) + r.uniform(-3, 3)
        state(x, z)
        blocked += boxes(x, z, (r.uniform(-2, 2), r.uniform(-2, 2)))
        seen += wall(r.choice([2, 4, 8, 12]), r.choice([0, .25, 1]), (x + r.uniform(-20, 20), r.uniform(-64, 300), z + r.uniform(-20, 20)), (x, z)) > 0
    for what in ('the fields, how far and what is inside', 'what stands in the way', 'the warning', 'no wall where none is near',
                 'its colour and how clear it is', 'its corners, the nearest side first'):
        check(what, what not in bad, (len(bad.get(what, [])), bad.get(what, [''])[0]))
    check('walls were seen and stood in the way', seen > 40 and blocked > 30, (seen, blocked))
    c.do('packet 93', quiet=True)
    b2 = line('border 0 0')[0]
    check('a cut packet changes nothing', b2[2] == b.size, (b2, b.size))
    print('client ended with', c.stop())
    err = (FOLDER / 'stderr.txt').read_text()
    check('nothing on stderr', not err.strip(), err[-300:])
    print(f'{len(live.bad)} failed: {live.bad}' if live.bad else 'all passed')
    live.sys.exit(bool(live.bad))


if __name__ == '__main__':
    main()
