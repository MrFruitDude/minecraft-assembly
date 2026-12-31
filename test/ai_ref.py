#!/usr/bin/env python3
"""Expected values for test/t_aicore.s where Horizon's fixtures (docs/oracle/path.md) are missing.

    python3 -I test/ai_ref.py build/t_path

A second port of the same Rust: mobs/goals.rs, goals/stroll.rs, nav.rs, control.rs, geometry/trig.rs. It proves that
the assembly does what its author read, not that he read it right. Writes ai_atan2.bin and ai_steps.bin.
"""
import importlib.util, math, os, random, struct, sys

_s = importlib.util.spec_from_file_location('path_ref', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'path_ref.py'))
P = importlib.util.module_from_spec(_s)
_s.loader.exec_module(P)
f32, fl = P.f32, math.floor
SOLIDRENDER, LEGACYSOLID = 0, 0         # set from parity.inc below
MOVE, LOOK, JUMP, TARGET = 1, 2, 4, 8


def contract(name):
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    for line in open(os.path.join(root, 'src/inc/parity.inc')):
        if line.startswith('.set ' + name + ','):
            return int(line.split(',')[1].split(';')[0], 0)
    raise KeyError(name)


class Rng(P.LegacyRandom):
    def flt(self):
        return self.bits(24) * 2.0 ** -24

    def dbl(self):
        a = self.bits(26)
        return ((a << 27) + self.bits(27)) * 2.0 ** -53


# ---------------------------------------------------------------- trig.rs
def asin(x):
    ps = (1.66666666666666657415e-01, -3.25565818622400915405e-01, 2.01212532134862925881e-01,
          -4.00555345006794114027e-02, 7.91534994289814532176e-04, 3.47933107596021167570e-05)
    qs = (-2.40339491173441421878e+00, 2.02094576023350569471e+00, -6.88283971605453293030e-01, 7.70381505559019352791e-02)
    hi, lo, p4 = 1.57079632679489655800e+00, 6.12323399573676603587e-17, 7.85398163397448278999e-01

    def pq(t):
        p = t * (ps[0] + t * (ps[1] + t * (ps[2] + t * (ps[3] + t * (ps[4] + t * ps[5])))))
        return p, 1.0 + t * (qs[0] + t * (qs[1] + t * (qs[2] + t * qs[3])))
    if x == 1.0:
        return x * hi + x * lo
    if x < 0.5:
        if x < 2.0 ** -27:
            return x
        p, q = pq(x * x)
        return x + x * (p / q)
    t = (1.0 - x) * 0.5
    p, q = pq(t)
    s = math.sqrt(t)
    if struct.unpack('>I', struct.pack('>d', x)[:4])[0] >= 0x3fef3333:
        return hi - (2.0 * (s + s * (p / q)) - lo)
    w = struct.unpack('<d', struct.pack('<Q', struct.unpack('<Q', struct.pack('<d', s))[0] & ~0xFFFFFFFF))[0]
    c = (t - w * w) / (s + w)
    return p4 - (2.0 * s * (p / q) - (lo - 2.0 * c) - (p4 - 2.0 * w))


ASIN = [asin(i / 256.0) for i in range(257)]
COS = [math.cos(a) for a in ASIN]
BIAS = struct.unpack('<d', struct.pack('<Q', 4805340802404319232))[0]
DEG = f32(180.0 / f32(math.pi))


def bits(d):
    return struct.unpack('<q', struct.pack('<d', d))[0]


def atan2(y, x):
    d2 = x * x + y * y
    ny, nx = y < 0.0, x < 0.0
    y, x = -y if ny else y, -x if nx else x
    steep = y > x
    if steep:
        x, y = y, x
    half = 0.5 * d2
    r = struct.unpack('<d', struct.pack('<q', 6910469410427058090 - (bits(d2) >> 1)))[0]
    r *= 1.5 - half * r * r
    x, y = x * r, y * r
    yp = BIAS + y
    i = bits(yp) & 0xFFFFFFFF
    sphi = yp - BIAS
    sd = y * COS[i] - x * sphi
    th = ASIN[i] + (6.0 + sd * sd) * sd * 0.16666666666666666
    if steep:
        th = math.pi / 2 - th
    if nx:
        th = math.pi - th
    return -th if ny else th


def deg(y, x):
    return f32(atan2(y, x) * DEG)


def wrap(a):
    a = math.fmod(a, 360.0)
    if a >= 180.0:
        a = f32(a - 360.0)
    if a < -180.0:
        a = f32(a + 360.0)
    return a


def clamp(v, m):
    return max(-m, min(m, v))


def towards(a, b, m):
    return f32(a + clamp(wrap(f32(b - a)), m))


def ifneeded(base, target, m):
    return f32(target - clamp(wrap(f32(target - base)), m))


def rotlerp(a, b, m):
    r = f32(a + clamp(wrap(f32(b - a)), m))
    return f32(r + 360.0) if r < 0.0 else f32(r - 360.0) if r > 360.0 else r


# ---------------------------------------------------------------- the world
class World:
    def __init__(self, st, cells):
        self.st, self.t = st, P.Terrain(cells)
        self.time = 0
        self.probe = P.Finder(st, self.t, dict(kind=0, width=0.6, height=1.0, water_malus=math.nan, pos=(0, 0, 0), step=0.6,
                                               seed=0, flags=0))

    def solid(self, x, y, z):
        return bool(self.st.raw_flags[self.t.get(x, y, z)] & LEGACYSOLID)

    def air(self, x, y, z):
        return self.st.air[self.t.get(x, y, z)]

    def static(self, x, y, z):
        return self.probe.walk_type(x, y, z)

    def clear(self, a, b):
        """no collision box between two points, by slabs"""
        lo = [fl(min(a[i], b[i])) - 1 for i in range(3)]
        hi = [fl(max(a[i], b[i])) + 1 for i in range(3)]
        d = [b[i] - a[i] for i in range(3)]
        for x in range(lo[0], hi[0] + 1):
            for y in range(lo[1], hi[1] + 1):
                for z in range(lo[2], hi[2] + 1):
                    for q in self.st.shape[self.t.get(x, y, z)]:
                        t0, t1 = 0.0, 1.0
                        for i, c in enumerate((x, y, z)):
                            p, s = q[i] + c - a[i], q[i + 3] + c - a[i]
                            if d[i] == 0.0:
                                if p > 0 or s < 0:
                                    t1 = -1.0
                                continue
                            u, v = p / d[i], s / d[i]
                            t0, t1 = max(t0, min(u, v)), min(t1, max(u, v))
                        if t0 < t1:
                            return False
        return True


class Path:
    def __init__(self, nodes, target):
        self.nodes, self.target, self.next = nodes, target, 0

    def done(self):
        return self.next >= len(self.nodes)


# ---------------------------------------------------------------- the mob
class Mob:
    def __init__(self, w, pos, seed, kind):
        self.w, self.id, self.age = w, 2, 0
        self.pos, self.prev = list(pos), list(pos)
        self.width, self.height, self.eye, self.attr, self.follow, self.step = (kind[k] for k in 'width height eye speed follow step'.split())
        self.animal, self.monster, self.float = kind['animal'], kind['monster'], kind['float']
        self.rng = Rng(seed)
        self.yaw = self.pitch = self.head = self.body = 0.0
        self.speed = self.xxa = self.yya = self.zza = 0.0
        self.jump = self.jumping = self.aggressive = self.target = False
        self.op, self.want, self.mspd = 0, [0.0] * 3, 0.0
        self.lcool, self.lwant, self.lys, self.lxm = 0, [0.0] * 3, 0.0, 0.0
        self.bstable, self.bhead = 0, 0.0
        self.path = self.pend = None
        self.ntick, self.nstuck, self.nstuckp = 0, 0, [0.0] * 3
        self.tonode, self.totimer, self.tolast, self.tolimit = [0, 0, 0], 0, 0, 0.0
        self.nspd, self.delayed, self.recomp, self.ntarget, self.nreach = 0.0, False, 0, None, 0
        self.seen = None
        self.plen = f32(max(self.follow, 16.0))
        self.visit = fl(f32(self.plen * 16.0))

    def dist2(self, p):
        return sum(((a - b) * (a - b) for a, b in zip(self.pos, p)), 0.0)

    def eyey(self):
        return self.pos[1] + self.eye

    def block(self):
        return [fl(v) for v in self.pos]

    # ---- sight
    def sees(self):
        if self.seen is None:
            a, p = (self.pos[0], self.eyey(), self.pos[2]), self.w.player
            b = (p[0], p[1] + self.w.peye, p[2])
            self.seen = sum((u - v) ** 2 for u, v in zip(a, b)) <= 16384 and self.w.clear(a, b)
        return self.seen

    def sees_within(self, rng):
        r = max(rng, 2.0)
        return self.dist2(self.w.player) <= r * r and self.sees()

    # ---- positions
    def value(self, p):
        light = 0.5                     # the stub's light is 15 everywhere
        if self.monster:
            return -light
        if self.animal:
            return 10.0 if self.w.st.name[self.w.t.get(p[0], p[1] - 1, p[2])] == 'grass_block' else light
        return 0.0

    def pick(self, h, v, land):
        best, bw = None, -math.inf
        w = self.w
        for _ in range(10):
            x = self.rng.bound(2 * h + 1) - h
            y = self.rng.bound(2 * v + 1) - v
            z = self.rng.bound(2 * h + 1) - h
            p = [fl(x + self.pos[0]), fl(y + self.pos[1]), fl(z + self.pos[2])]
            if p[1] < -64 or p[1] >= 64 or not w.st.raw_flags[w.t.get(p[0], p[1] - 1, p[2])] & SOLIDRENDER:
                continue
            if land:
                while w.solid(*p):
                    p[1] += 1
                if w.st.fluid[w.t.get(*p)] == 'water':
                    continue
            if P.MALUS[w.static(*p)] != 0.0:
                continue
            if self.value(p) > bw:
                best, bw = p, self.value(p)
        return best and [best[0] + 0.5, float(best[1]), best[2] + 0.5]

    # ---- navigation
    def ndone(self):
        return self.path is None or self.path.done()

    def tmp(self):
        return [self.pos[0], float(fl(self.pos[1] + 0.5)), self.pos[2]]

    def surface(self, p):
        w, (x, y, z) = self.w, p
        inside = lambda y: -64 <= y < 64
        air = lambda y: not inside(y) or w.air(x, y, z)
        if air(y):
            q = min(y - 1, 63)
            while q >= -64 and air(q):
                q -= 1
            if q >= -64:
                return [x, q + 1, z]
            q = max(y + 1, -64)
            while q <= 63 and air(q):
                q += 1
            y = q
        if not (inside(y) and w.solid(x, y, z)):
            return [x, y, z]
        y += 1
        while y <= 63 and w.solid(x, y, z):
            y += 1
        return [x, y, z]

    def maxfall(self):
        if not self.target:
            return 3
        s = int(f32(20.0 - f32(20.0 * f32(0.33)))) - 4
        return fl(max(s, 0) + 3.0)

    def create(self, p, reach):
        """-> (path or None, it is the current one)"""
        if not (-32 <= p[0] < 32 and -32 <= p[2] < 32):
            return None, False
        p = self.surface(p)
        if self.pos[1] < -64:
            return None, False
        if not self.ndone() and self.ntarget == p:
            return self.path, True
        c = dict(kind=P.WALK, width=self.width, height=self.height, water_malus=math.nan, pos=tuple(self.pos), step=self.step, seed=0,
                 flags=1 | (4 if self.float else 0) | 16, targets=[tuple(p)], len=self.plen, reach=reach, visit=self.visit,
                 fall=self.maxfall(), home=(0, 0, 0),
                 malus=(('FireInNeighbor', 16.0), ('Fire', -1.0)) if self.animal else ())
        got = P.Finder(self.w.st, self.w.t, c).find()
        if got is None:
            return None, False
        self.ntarget, self.nreach = list(got[1]), reach
        self.tonode, self.totimer, self.tolimit = [0, 0, 0], 0, 0.0
        return Path([(n.x, n.y, n.z, n.kind) for n in got[0]], got[1]), False

    def apply(self, path, same, speed):
        if path is None:
            self.path = None
            return False
        replaced = False
        if not same and not (self.path and self.path.nodes == path.nodes):
            self.path, replaced = path, True
        if self.ndone():
            return False
        self.nspd = speed
        if replaced:
            self.nstuck, self.nstuckp = self.ntick, self.tmp()
        return True

    def go(self, at, speed, reach=1):
        return self.apply(*self.create([fl(v) for v in at], reach), speed)

    def at(self, i):
        n, half = self.path.nodes[i], int(f32(self.width + 1.0)) * 0.5
        return [n[0] + half, float(n[1]), n[2] + half]

    def next_node_soon(self, mob):
        p = self.path
        if p.next + 1 >= len(p.nodes):
            return False
        n, m = p.nodes[p.next], p.nodes[p.next + 1]
        cur, nxt = (n[0] + 0.5, n[1], n[2] + 0.5), (m[0] + 0.5, m[1], m[2] + 0.5)
        a, b = [u - v for u, v in zip(cur, mob)], [u - v for u, v in zip(nxt, mob)]
        cs, ns = sum(v * v for v in a), sum(v * v for v in b)
        if cs >= 4.0 or not ns < cs and not cs < 0.5:
            return False
        if cs <= 4e-10 or ns <= 4e-10:
            return False
        return sum(u * v for u, v in zip(a, b)) < 0.0

    def nav(self):
        self.ntick += 1
        if self.ndone():
            return
        mob = self.tmp()
        way = f32(self.width / 2.0) if self.width > 0.75 else f32(0.75 - f32(self.width / 2.0))
        n = self.path.nodes[self.path.next]
        close = abs(self.pos[0] - (n[0] + 0.5)) < way and abs(self.pos[2] - (n[2] + 0.5)) < way and abs(self.pos[1] - n[1]) < 1.0
        if close or n[3] not in (P.T_FireInNeighbor, P.T_DamagingInNeighbor, P.T_WalkableDoor) and self.next_node_soon(mob):
            self.path.next += 1
            self.nstuck, self.nstuckp = self.ntick, mob
        self.stuck(mob)
        if not self.ndone():
            t = self.at(self.path.next)
            x, y, z = fl(t[0]), fl(t[1]) - 1, fl(t[2])
            if not self.w.air(x, y, z):
                t[1] = y + self.w.st.top[self.w.t.get(x, y, z)]
            self.setwant(t, self.nspd)

    def stuck(self, mob):
        s = self.speed
        if self.ntick - self.nstuck > 100:
            th = f32(f32((s if s >= 1.0 else f32(s * s)) * 100.0) * 0.25)
            if sum((a - b) ** 2 for a, b in zip(mob, self.nstuckp)) < th * th:
                self.path = None
            self.nstuck, self.nstuckp = self.ntick, mob
        if not self.ndone():
            n = list(self.path.nodes[self.path.next][:3])
            if n == self.tonode:
                self.totimer += self.w.time - self.tolast
            else:
                self.tonode = n
                d = math.sqrt((mob[0] - (n[0] + 0.5)) ** 2 + (mob[1] - n[1]) ** 2 + (mob[2] - (n[2] + 0.5)) ** 2)
                self.tolimit = d / s * 20.0 if s > 0.0 else 0.0
            if self.tolimit > 0.0 and self.totimer > self.tolimit * 3.0:
                self.tonode, self.totimer, self.tolimit, self.path = [0, 0, 0], 0, 0.0, None
            self.tolast = self.w.time

    # ---- controls
    def setwant(self, at, speed):
        self.want, self.mspd = list(at), speed
        if self.op != 3:
            self.op = 1

    def lookat(self, at, ys=10.0, xm=40.0):
        self.lwant, self.lys, self.lxm, self.lcool = list(at), ys, xm, 2

    def setspeed(self):
        self.speed = self.zza = f32(self.mspd * self.attr)

    def move_control(self):
        if self.op == 1:
            self.op = 0
            xd, yd, zd = (a - b for a, b in zip(self.want, self.pos))
            if xd * xd + yd * yd + zd * zd < f32(2.5000003e-7):
                self.zza = 0.0
                return
            self.yaw = rotlerp(self.yaw, f32(deg(zd, xd) - 90.0), 90.0)
            self.setspeed()
            b = self.block()
            s = self.w.t.get(*b)
            top, name = self.w.st.top[s], self.w.st.name[s]
            if (yd > self.step and xd * xd + zd * zd < max(self.width, 1.0)
                    or top > 0.0 and self.pos[1] < top + b[1] and not name.endswith(('_door', 'fence'))):
                self.jump, self.op = True, 3
        elif self.op == 3:
            self.setspeed()
            self.op = 0                 # always on the ground here
        else:
            self.zza = 0.0

    def look_control(self):
        xd, yd, zd = self.lwant[0] - self.pos[0], self.lwant[1] - self.eyey(), self.lwant[2] - self.pos[2]
        sd, eps = math.sqrt(xd * xd + zd * zd), f32(1e-5)
        self.pitch = 0.0
        if self.lcool > 0:
            self.lcool -= 1
            if abs(zd) > eps or abs(xd) > eps:
                self.head = towards(self.head, f32(deg(zd, xd) - 90.0), self.lys)
            if abs(yd) > eps or abs(sd) > eps:
                self.pitch = towards(self.pitch, -deg(yd, sd), self.lxm)
        else:
            self.head = towards(self.head, self.body, 10.0)
        if not self.ndone():
            self.head = ifneeded(self.head, self.body, 75.0)

    def body_control(self):
        dx, dz = self.pos[0] - self.prev[0], self.pos[2] - self.prev[2]
        if dx * dx + dz * dz > f32(2.5000003e-7):
            self.body = self.yaw
            self.head = ifneeded(self.head, self.body, 75.0)
            self.bhead, self.bstable = self.head, 0
        elif abs(f32(self.head - self.bhead)) > 15.0:
            self.bstable, self.bhead = 0, self.head
            self.body = ifneeded(self.body, self.head, 75.0)
        else:
            self.bstable += 1
            if self.bstable > 10:
                fr = min(1.0, max(0.0, f32((self.bstable - 10) / 10.0)))
                self.body = ifneeded(self.body, self.head, f32(75.0 * f32(1.0 - fr)))


# ---------------------------------------------------------------- goals
class Goal:
    flags, every, prio, run = 0, False, 0, False

    def use(self, m): return False
    def cont(self, m): return self.use(m)
    def start(self, m): pass
    def stop(self, m): pass
    def tick(self, m): pass


class Float(Goal):
    flags, every = JUMP, True


class Stroll(Goal):
    flags = MOVE

    def use(self, m):
        if m.rng.bound(60) != 0:
            return False
        self.to = m.pick(10, 7, m.rng.flt() >= f32(0.001))
        return self.to is not None

    def cont(self, m): return not m.ndone()
    def start(self, m): m.go(self.to, 1.0)
    def stop(self, m): m.path = None


class LookAt(Goal):
    flags = LOOK

    def __init__(self, r): self.r, self.time = r, 0
    def use(self, m): return m.rng.flt() < f32(0.02) and m.sees_within(self.r)
    def cont(self, m): return m.dist2(m.w.player) <= f32(self.r * self.r) and self.time > 0
    def start(self, m): self.time = (40 + m.rng.bound(40) + 1) // 2

    def tick(self, m):
        p = m.w.player
        m.lookat((p[0], p[1] + m.w.peye, p[2]))
        self.time -= 1


class LookAround(Goal):
    flags, every, time = MOVE | LOOK, True, 0

    def use(self, m): return m.rng.flt() < f32(0.02)
    def cont(self, m): return self.time >= 0

    def start(self, m):
        r = 2.0 * math.pi * m.rng.dbl()
        self.rel = math.cos(r), math.sin(r)
        self.time = 20 + m.rng.bound(20)

    def tick(self, m):
        self.time -= 1
        m.lookat((m.pos[0] + self.rel[0], m.eyey(), m.pos[2] + self.rel[1]))


class Melee(Goal):
    flags, every = MOVE | LOOK, True

    def __init__(self):
        self.last, self.to, self.recalc, self.until, self.arm = 0, [0.0] * 3, 0, 0, 0

    def reaches(self, m):
        g, h, p = f32(math.sqrt(f32(2.04))) - 0.6, m.width / 2.0, m.w.player
        lo, hi = [m.pos[0] - h - g, m.pos[1], m.pos[2] - h - g], [m.pos[0] + h + g, m.pos[1] + m.height, m.pos[2] + h + g]
        ph = f32(0.6) / 2.0
        a, b = [p[0] - ph, p[1], p[2] - ph], [p[0] + ph, p[1] + f32(1.8), p[2] + ph]
        return all(lo[i] < b[i] and hi[i] > a[i] for i in range(3))

    def use(self, m):
        if m.w.time - self.last < 20:
            return False
        self.last = m.w.time
        if not m.target:
            return False
        m.pend = m.create([fl(v) for v in m.w.player], 0)
        return m.pend[0] is not None or self.reaches(m)

    def cont(self, m): return m.target and not m.ndone()

    def start(self, m):
        m.apply(*m.pend, 1.0)
        m.aggressive, self.recalc, self.until, self.arm = True, 0, 0, 0

    def stop(self, m):
        m.aggressive, m.path = False, None

    def tick(self, m):
        if not m.target:
            return
        p = m.w.player
        m.lookat((p[0], p[1] + m.w.peye, p[2]), 30.0, 30.0)
        self.recalc = max(self.recalc - 1, 0)
        moved = sum((a - b) ** 2 for a, b in zip(p, self.to)) >= 1.0
        if m.sees() and self.recalc <= 0 and (self.to == [0.0] * 3 or moved or m.rng.flt() < f32(0.05)):
            self.to = list(p)
            self.recalc = 4 + m.rng.bound(7)
            d = m.dist2(p)
            self.recalc += 10 if d > 1024.0 else 5 if d > 256.0 else 0
            if not m.go(p, 1.0, 0):
                self.recalc += 15
        self.until = max(self.until - 1, 0)
        if self.until <= 0 and self.reaches(m) and m.sees():
            self.until = 20
        self.arm += 1
        m.aggressive = self.arm >= 5 and self.until < 10


class Nearest(Goal):
    flags = TARGET
    unseen = 0

    def use(self, m): return m.rng.bound(5) == 0 and m.sees_within(m.follow)

    def cont(self, m):
        if not m.target or m.dist2(m.w.player) > m.follow * m.follow:
            return False
        if m.sees():
            self.unseen = 0
        else:
            self.unseen += 1
            if self.unseen > 30:
                return False
        return True

    def start(self, m): m.target, self.unseen = True, 0
    def stop(self, m): m.target = False


class Selector:
    def __init__(self, goals):
        self.g, self.lock = [], {}
        for prio, g in goals:
            g.prio = prio
            self.g.append(g)

    def halt(self, m, g):
        if g.run:
            g.run = False
            g.stop(m)

    def tick(self, m):
        for g in self.g:
            if g.run and not g.cont(m):
                self.halt(m, g)
        self.lock = {b: g for b, g in self.lock.items() if g.run}
        for g in self.g:
            fs = [b for b in (1, 2, 4, 8) if g.flags & b]
            if g.run or any(b in self.lock and g.prio >= self.lock[b].prio for b in fs) or not g.use(m):
                continue
            for b in fs:
                if b in self.lock:
                    self.halt(m, self.lock[b])
                self.lock[b] = g
            g.run = True
            g.start(m)
        self.running(m, True)

    def running(self, m, force):
        for g in self.g:
            if g.run and (force or g.every):
                g.tick(m)

    def mask(self):
        return sum(1 << i for i, g in enumerate(self.g) if g.run)


SCENES = (
    ('minecraft:cow', dict(animal=True, monster=False, float=True),
     lambda: [(0, Float()), (5, Stroll()), (6, LookAt(6.0)), (7, LookAround())], lambda: []),
    ('minecraft:zombie', dict(animal=False, monster=True, float=False),
     lambda: [(2, Melee()), (7, Stroll()), (8, LookAt(8.0)), (8, LookAround())], lambda: [(2, Nearest())]),
)


def scene(job):
    global SOLIDRENDER, LEGACYSOLID
    import json
    s, ti, ticks = job
    SOLIDRENDER, LEGACYSOLID = contract('SF_SOLIDRENDER'), contract('SF_LEGACYSOLID')
    st = P.States()
    with open(os.path.join(P.ROOT, 'build/pack/export/states.json')) as f:
        st.raw_flags = [q['f'] for q in json.load(f)]
    with open(os.path.join(P.ROOT, 'build/pack/export/core.json')) as f:
        types = json.load(f)
    name, kind, goals, targets = SCENES[s]
    et = next(e for e in types['entities'] if e['name'] == name)
    a = et['attrs']
    kind = dict(kind, width=f32(et['w']), height=f32(et['h']), eye=f32(et['eye']), speed=f32(a['minecraft:movement_speed']),
                follow=a['minecraft:follow_range'], step=f32(a['minecraft:step_height']))
    palette = [st.find(p) for p in P.PALETTE]
    data = open(os.path.join(sys.argv[1], 'path_terrain.bin'), 'rb').read()[ti * 16384:(ti + 1) * 16384]
    cells = {(x - 16, y, z - 16): palette[data[(y * 32 + z) * 32 + x]] for y in range(16) for z in range(32) for x in range(32)
             if data[(y * 32 + z) * 32 + x]}
    w = World(st, cells)
    y = max((y for y in range(16) if st.shape[w.t.get(0, y, 0)]), default=0) + 1
    m = Mob(w, (0.5, float(y), 0.5), ti + 7, kind)
    w.player, w.peye = [5.5, float(y), 3.5], f32(1.62)
    G, T = Selector(goals()), Selector(targets())
    out = []
    for tick in range(1, ticks + 1):
        m.prev = list(m.pos)
        m.age += 1
        m.seen = None
        w.time += 1
        if (m.age + m.id) % 2 != 0 and m.age > 1:
            T.running(m, False)
            G.running(m, False)
        else:
            T.tick(m)
            G.tick(m)
        m.nav()
        m.move_control()
        m.look_control()
        m.jumping, m.jump = m.jump, False
        if not m.ndone():
            n = m.path.nodes[m.path.next]
            dx, dz = n[0] + 0.5 - m.pos[0], n[2] + 0.5 - m.pos[2]
            ln = math.sqrt(dx * dx + dz * dz)
            if ln > 0.15:
                m.pos[0] += dx / ln * 0.15
                m.pos[2] += dz / ln * 0.15
            else:
                m.pos = [n[0] + 0.5, float(n[1]), n[2] + 0.5]
        m.body_control()
        fl_ = m.jumping | m.aggressive << 1 | (not m.ndone()) << 2 | m.target << 3
        out.append(struct.pack('<4I6d8f', s, ti, tick, fl_, *m.pos, *m.want, m.yaw, m.pitch, m.head, m.body, m.speed, m.xxa, m.yya, m.zza)
                   + struct.pack('<qII', m.rng.s, G.mask(), T.mask()) + bytes(16))
    assert len(out[0]) == 128, len(out[0])
    return b''.join(out)


def main():
    from multiprocessing import Pool
    out, ticks = sys.argv[1], int(sys.argv[2]) if len(sys.argv) > 2 else 2000
    r = random.Random(3)
    pts = [(r.uniform(-100, 100), r.uniform(-100, 100)) for _ in range(20000 - 196)]
    vs = [s * v for v in (0.0, 1e-9, 1.0, 1e6) for s in (1.0, -1.0)]
    pts += [(a, b) for a in vs for b in vs if a or b]
    with open(os.path.join(out, 'ai_atan2.bin'), 'wb') as f:
        for y, x in pts:
            f.write(struct.pack('<ddf', y, x, deg(y, x)))
    with Pool() as pool:
        parts = pool.map(scene, [(s, ti, ticks) for s in range(len(SCENES)) for ti in range(4)], chunksize=1)
    with open(os.path.join(out, 'ai_steps.bin'), 'wb') as f:
        f.write(b''.join(parts))
    recs = b''.join(parts)
    for s in range(len(SCENES)):
        mine = [struct.unpack_from('<4I6d8fqII', recs, i) for i in range(0, len(recs), 128) if recs[i] == s]
        print(f'{SCENES[s][0]}: {len(mine)} ticks, {sum(bool(q[3] & 4) for q in mine)} on a path, '
              f'{sum(bool(q[3] & 1) for q in mine)} jumping, {sum(bool(q[3] & 8) for q in mine)} with a target')


if __name__ == '__main__':
    main()
