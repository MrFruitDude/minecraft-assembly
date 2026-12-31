"""A second implementation of the particles, written from Horizon's particles.rs, against the dump of
test/t_particle.s: every number of every living particle, bit by bit, and the state of the four randoms.
  uv run --no-project --with pillow --with numpy python3 test/particle_ref.py [first type] [last type]
"""
import ctypes, glob, io, json, math, os, re, struct, sys, zipfile
from multiprocessing import Pool
import numpy as np

np.seterr(all="ignore")
F = np.float32
LM = ctypes.CDLL(None)
for n in ("cosf", "sinf", "cbrtf"):
    getattr(LM, n).restype = ctypes.c_float
    getattr(LM, n).argtypes = [ctypes.c_float]
cosf = lambda x: F(LM.cosf(float(x)))
sinf = lambda x: F(LM.sinf(float(x)))
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DUMP = ROOT + "/build/t_particle/dump.bin"
SINE = np.fromfile(ROOT + "/test/fixtures/sine_table.bin", dtype="<f4")
PI32, TAU32 = F(math.pi), F(math.tau)
M48 = (1 << 48) - 1
w8 = lambda x: float(F(x))            # f64::from(x as f32)


def tsin(x):
    a = F(SINE[int(abs(x) * 10430.378350470453 + 0.5) & 65535])
    return a if x >= 0 else -a


def jlog(x):
    """StrictMath.log of a positive, normal number (fdlibm)."""
    L = [struct.unpack(">d", bytes.fromhex(h))[0] for h in (
        "3fe5555555555593", "3fd999999997fa04", "3fd2492494229359", "3fcc71c51d8e78af", "3fc7466496cb03de",
        "3fc39a09d078c69f", "3fc2f112df3e5244", "3fe62e42fee00000", "3dea39ef35793c76")]
    a, b, c, d, e, f6, g, hi, lo = L
    n, = struct.unpack("<q", struct.pack("<d", x))
    hx = n >> 32
    k = (hx >> 20) - 1023
    hx &= 0xFFFFF
    i = (hx + 0x95F64) & 0x100000
    x, = struct.unpack("<d", struct.pack("<q", (hx | i ^ 0x3FF00000) << 32 | n & 0xFFFFFFFF))
    k += i >> 20
    f = x - 1
    if (0xFFFFF & (2 + hx)) < 3:
        if f == 0:
            return k * hi + k * lo if k else 0.0
        r = f * f * (0.5 - 0.33333333333333333 * f)
        return k * hi - ((r - k * lo) - f) if k else f - r
    s = f / (2 + f)
    z = s * s
    w = z * z
    r = z * (a + w * (c + w * (e + w * g))) + w * (b + w * (d + w * f6))
    if ((hx - 0x6147A) | (0x6B851 - hx)) > 0:
        h = 0.5 * f * f
        return k * hi - ((h - (s * (h + r) + k * lo)) - f) if k else f - (h - s * (h + r))
    return k * hi - ((s * (f - r) - k * lo) - f) if k else f - s * (f - r)


class Rnd:
    def __init__(s, seed):
        s.s = (seed ^ 0x5DEECE66D) & M48
        s.g = None

    def bits(s, n):
        s.s = (s.s * 0x5DEECE66D + 11) & M48
        v = s.s >> (48 - n)
        return v - (1 << n) if n == 32 and v >> 31 else v

    def f(s):
        return F(s.bits(24)) * F(5.9604645e-8)

    def d(s):
        a = s.bits(26)
        return ((a << 27) + s.bits(27)) * 1.1102230246251565e-16

    def b(s):
        return s.bits(1) != 0

    def i(s, n):
        if n & (n - 1) == 0:
            return (n * s.bits(31)) >> 31
        while True:
            u = s.bits(31)
            r = u % n
            if u - r + n - 1 < 1 << 31:
                return r

    def long(s):
        a = s.bits(32)
        return ((a << 32) + s.bits(32)) & (1 << 64) - 1

    def gauss(s):
        if s.g is not None:
            g, s.g = s.g, None
            return g
        while True:
            a = 2 * s.d() - 1
            b = 2 * s.d() - 1
            r = a * a + b * b
            if r < 1 and r != 0:
                m = math.sqrt(-2 * jlog(r) / r)
                s.g = b * m
                return a * m


NAMES = re.findall(r"^TY (\w+), (\w+), k_\w+(?:, (.*))?$", open(ROOT + "/src/particle.s").read(), re.M)
T = {n: i for i, (_, n, _) in enumerate(NAMES)}
# override_limiter and the translucent layer, from the ParticleType table in options.rs
OVER = {i for i, (_, _, f) in enumerate(NAMES) if "TF_OVER" in f}
TRANS = {i for i, (_, _, f) in enumerate(NAMES) if "TF_TRANS" in f}
PHYS, FREE, STOP, DEAD, GROUND, SPEEDUP, HIDE = 1, 2, 4, 8, 16, 32, 64
L_WORLD, L_FULL, L_15, L_AGE, L_AGE4, L_FLY = range(6)
C_FIX, C_GROW, C_FLAME, C_LAVA, C_PORTAL, C_REV, C_SHRIEK, C_FLASH = range(8)
GLOW = {T[n] for n in ("glow", "wax_on", "wax_off", "electric_spark", "scrape")}


# ---------------------------------------------------------------- the small world of the test
def block(x, y, z):
    if -14 <= x <= -10 and y == 1 and 10 <= z <= 14:
        return "lava"
    if 10 <= x <= 14 and 1 <= y <= 5 and 10 <= z <= 14:
        return "water"
    if x == -7 and 1 <= y <= 3 and -8 <= z <= -2:
        return "stone"
    if -8 <= x <= -3 and y == 1 and -8 <= z <= -2:
        return "slab"
    if -20 <= x <= 20 and y == 0 and -20 <= z <= 20:
        return "stone"
    return "air"


TOP = {"stone": 1.0, "slab": 0.5}


def at(p):
    return tuple(math.floor(c) for c in p)


def fluid(b):
    s = block(*b)
    if s not in ("water", "lava"):
        return None, 0.0
    return s, 1.0 if block(b[0], b[1] + 1, b[2]) == s else 8 / 9.0


EPS = 1e-7


def collide(bb, d):
    lo, hi = bb[:3], bb[3:]
    sl = [min(lo[i], lo[i] + d[i]) for i in range(3)]
    sh = [max(hi[i], hi[i] + d[i]) for i in range(3)]
    rng = [range(math.floor(sl[i] - EPS) - 1, math.floor(sh[i] + EPS) + 2) for i in range(3)]
    boxes = []
    for y in rng[1]:
        for z in rng[2]:
            for x in rng[0]:
                t = TOP.get(block(x, y, z))
                if t and x < sh[0] and x + 1 > sl[0] and y < sh[1] and y + t > sl[1] and z < sh[2] and z + 1 > sl[2]:
                    boxes.append((x, y, z, x + 1.0, y + t, z + 1.0))
    if not boxes:
        return d
    out = [0.0] * 3
    for a in (1, 2, 0) if abs(d[0]) < abs(d[2]) else (1, 0, 2):
        m = d[a]
        if m == 0:
            continue
        l = [lo[i] + out[i] for i in range(3)]
        h = [hi[i] + out[i] for i in range(3)]
        p, q = (a + 1) % 3, (a + 2) % 3
        for b in boxes:
            if abs(m) < EPS:
                m = 0.0
                break
            if any(l[k] + EPS >= b[k + 3] or h[k] - EPS < b[k] for k in (p, q)):
                continue
            if m > 0:
                if h[a] - EPS < b[a] and b[a] - h[a] >= -EPS:
                    m = min(m, b[a] - h[a])
            elif l[a] + EPS >= b[a + 3] and b[a + 3] - l[a] <= EPS:
                m = max(m, b[a + 3] - l[a])
        else:
            if abs(m) < EPS and False:
                m = 0.0
        out[a] = m
    return out


# ---------------------------------------------------------------- one particle
def boxat(p, w, h):
    r = w / 2
    return [p[0] - r, p[1], p[2] - r, p[0] + r, p[1] + h, p[2] + r]


class P:
    def __init__(s, ty, p):                         # blank
        s.ty = ty
        s.pos = list(p)
        s.prev = list(p)
        s.v = [0.0] * 3
        s.w = s.h = F(0.2)
        s.bb = boxat(p, w8(0.2), w8(0.2))
        s.fl = PHYS
        s.age = s.life = 0
        s.grav = F(0)
        s.fric = F(0.98)
        s.size = F(0)
        s.c = [F(1)] * 4
        s.roll = s.oroll = F(0)
        s.spr = None
        s.set = None
        s.uv = [F(0), F(0), F(1), F(1)]
        s.curve = C_FIX
        s.light = L_WORLD
        s.beh = "base"
        s.pre = False
        s.rnd = None

    def flag(s, f, on=True):
        s.fl = s.fl | f if on else s.fl & ~f

    def rgb(s, r, g, b):
        s.c[:3] = [F(r), F(g), F(b)]

    def set_size(s, w, h):
        w, h = F(w), F(h)
        if w != s.w or h != s.h:
            s.w, s.h = w, h
            b, w, h = s.bb, float(w), float(h)
            x = (b[0] + b[3] - w) / 2
            z = (b[2] + b[5] - w) / 2
            s.bb = [x, b[1], z, x + w, b[1] + h, z + w]

    def scale(s, k):
        k = F(k)
        s.size *= k
        s.set_size(F(0.2) * k, F(0.2) * k)

    def power(s, k):
        k, t = float(F(k)), w8(0.1)
        s.v = [s.v[0] * k, (s.v[1] - t) * k + t, s.v[2] * k]

    def mul(s, *k):
        k = k * 3 if len(k) == 1 else k
        s.v = [a * b for a, b in zip(s.v, k)]

    def shift(s, d):
        s.bb = [s.bb[i] + d[i % 3] for i in range(6)]
        b = s.bb
        s.pos = [(b[0] + b[3]) / 2, b[1], (b[2] + b[5]) / 2]

    def move(s, d):
        if s.fl & FREE:
            return s.shift(d)
        if s.fl & STOP:
            return
        m = list(d)
        l = d[0] * d[0] + d[1] * d[1] + d[2] * d[2]
        if s.fl & PHYS and l != 0 and l < 10000:
            m = collide(s.bb, d)
        if any(m):
            s.shift(m)
        if abs(d[1]) >= w8(1e-5) and abs(m[1]) < w8(1e-5):
            s.flag(STOP)
        s.flag(GROUND, d[1] != m[1] and d[1] < 0)
        if d[0] != m[0]:
            s.v[0] = 0.0
        if d[2] != m[2]:
            s.v[2] = 0.0

    def aged(s):                                    # the usual start of a tick
        s.prev = list(s.pos)
        a = s.age
        s.age += 1
        if a >= s.life:
            s.flag(DEAD)
            return False
        return True

    def lived(s):
        s.prev = list(s.pos)
        a = s.life
        s.life -= 1
        if a <= 0:
            s.flag(DEAD)
            return False
        return True

    def base(s):
        if not s.aged():
            return
        s.v[1] -= 0.04 * float(s.grav)
        s.move(list(s.v))
        if s.fl & SPEEDUP and s.pos[1] == s.prev[1]:
            s.v[0] *= 1.1
            s.v[2] *= 1.1
        s.mul(float(s.fric))
        if s.fl & GROUND:
            s.v[0] *= w8(0.7)
            s.v[2] *= w8(0.7)


def ti(x):                                          # as i32
    return int(max(-2147483648.0, min(2147483647.0, float(x)))) if x == x else 0


def life4(r):
    return ti(F(4) / (r.f() * F(0.9) + F(0.1)))


def rsize(r):
    return F(0.1) * (r.f() * F(0.5) + F(0.5)) * F(2)


def make_base_at(r, ty, p):
    q = P(ty, p)
    q.life = life4(r)
    return q


def make_at(r, ty, p):
    q = make_base_at(r, ty, p)
    q.size = rsize(r)
    return q


def make_base_moving(r, ty, p, v):
    life = life4(r)
    d = [v[i] + float((r.f() * F(2) - F(1)) * F(0.4)) for i in range(3)]
    sp = float((r.f() + r.f() + F(1)) * F(0.15))
    l = math.sqrt(d[0] * d[0] + d[1] * d[1] + d[2] * d[2])
    d = [c / l * sp * w8(0.4) for c in d]
    d[1] += w8(0.1)
    q = P(ty, p)
    q.life, q.v = life, d
    return q


def make_moving(r, ty, p, v=(0.0, 0.0, 0.0)):
    q = make_base_moving(r, ty, p, v)
    q.size = rsize(r)
    return q


def crumb(r, q):
    q.grav = F(1)
    q.size /= F(2)
    u = r.f() * F(3)
    v = r.f() * F(3)
    q.uv = [(u + F(1)) / F(4), v / F(4), u / F(4), (v + F(1)) / F(4)]


def lf(r, k, a=0.8, b=0.2):                         # (k / (f64(r) * a + b)) as i32
    return ti(k / (float(r.f()) * a + b))


def fade(t, i, o):
    if t >= F(1) - F(i):
        return (F(1) - t) / F(i)
    return t / F(o) if t <= F(o) else F(1)


SIMPLE = dict(color=[F(1)] * 4, scale=F(1), to=[F(1), F(0), F(0)], tile=None, tint=0, layers=[], target=None,
              ticks=0, water=None, impulse=F(0))
WATERC, LAVAC, TEAR = (0.2, 0.3, 1.0), (1.0, 0.2857143, 0.083333336), (0.51171875, 0.03125, 0.890625)
DRIP = {  # fluid, stage, next, colour, sound
    "dripping_water": ("water", "hang", "falling_water", WATERC, 0),
    "falling_water": ("water", "land!", "splash", WATERC, 0),
    "dripping_lava": ("lava", "cool", "falling_lava", None, 0),
    "falling_lava": ("lava", "land!", "landing_lava", LAVAC, 0),
    "landing_lava": ("lava", "land", None, LAVAC, 0),
    "dripping_honey": (None, "hang", "falling_honey", (0.622, 0.508, 0.082), 0),
    "falling_honey": (None, "land!", "landing_honey", (0.582, 0.448, 0.082), 1),
    "landing_honey": (None, "land", None, (0.522, 0.408, 0.082), 0),
    "falling_nectar": (None, "fall", None, (0.92, 0.782, 0.72), 0),
    "falling_spore_blossom": (None, "fall", None, (0.32, 0.5, 0.22), 0),
    "dripping_obsidian_tear": (None, "hang", "falling_obsidian_tear", TEAR, 0),
    "falling_obsidian_tear": (None, "land!", "landing_obsidian_tear", TEAR, 0),
    "landing_obsidian_tear": (None, "land", None, TEAR, 0),
    "dripping_dripstone_water": ("water", "hang", "falling_dripstone_water", WATERC, 0),
    "falling_dripstone_water": ("water", "land!", "splash", WATERC, 1),
    "dripping_dripstone_lava": ("lava", "cool", "falling_dripstone_lava", None, 0),
    "falling_dripstone_lava": ("lava", "land!", "landing_lava", LAVAC, 1),
}


class Engine:
    def __init__(s, seeds, sets, fixed):
        s.r, s.lr, s.sr, s.seeds = (Rnd(x) for x in seeds)
        s.sets, s.fixed = sets, fixed
        s.live, s.pend, s.elder = [], [], []
        s.level = 0
        s.cam = s.eye = s.feet = None
        s.vy = 0.0
        s.emit, s.blasts, s.starters = [], [], []

    # ---- making
    def plevel(s, always):
        l = s.level
        if always and l == 2 and s.lr.i(10) == 0:
            l = 1
        if l == 1 and s.lr.i(3) == 0:
            l = 2
        return l

    def add(s, ty, p, v=(0.0, 0.0, 0.0), o=SIMPLE, over=False, always=False):
        l = s.plevel(always)
        if not over and ty not in OVER:
            d = [p[i] - s.cam[i] for i in range(3)]
            if d[0] * d[0] + d[1] * d[1] + d[2] * d[2] > 1024 or l == 2:
                return
        s.create(ty, p, v, o)

    def create(s, ty, p, v, o=SIMPLE):
        q = s.make(ty, list(p), list(v), o, s.seeds.long())
        if q is None:
            return
        if q.ty == T["spore_blossom_air"]:
            if sum(1 for x in s.live + s.pend if x.ty == q.ty) >= 1000:
                return
        s.pend.append(q)

    def any(s, ty):
        l = s.sets[ty]
        return l[s.r.i(len(l))] if l else None

    def from_age(s, q):
        if q.fl & DEAD or not q.set:
            return
        n = len(q.set) - 1
        q.spr = q.set[max(0, min(n, max(q.age, 0) * n // max(q.life, 1)))]

    def near(s, p):
        e = s.eye
        return e is not None and (e[0] - p[0]) ** 2 + (e[1] - p[1]) ** 2 + (e[2] - p[2]) ** 2 <= 9

    def make(s, ty, p, v, o, seed):
        n = NAMES[ty][1]
        r, e, lr = Rnd(seed), s.r, s.lr
        if n == "elder_guardian":
            s.pend.append("elder")
            return None
        st = s.sets[ty]
        if n in ("block", "block_crumble", "dust_pillar"):
            if o["tile"] is None:
                return None
            q = make_moving(r, ty, p, v)
            q.spr = ("tile", o["tile"])
            q.rgb(*[F(0.6) * F(o["tint"] >> k & 255) / F(255) for k in (16, 8, 0)])
            crumb(r, q)
            if n == "block_crumble":
                q.v = [0.0] * 3
                q.life = e.i(10) + 1
            elif n == "dust_pillar":
                a = e.gauss() / 30
                b = v[1] + e.gauss() / 2
                q.v = [a, b, e.gauss() / 30]
                q.life = e.i(20) + 20
        elif n == "falling_dust":
            if o["tile"] is None:
                return None
            q = make_at(r, ty, p)
            q.rgb(*[F(o["tint"] >> k & 255) / F(255) for k in (16, 8, 0)])
            q.size *= F(0.67499995)
            b = ti(F(32) / (r.f() * F(0.8) + F(0.2)))
            q.life = max(ti(F(b) * F(0.9)), 1)
            q.rot = (r.f() - F(0.5)) * F(0.1)
            q.roll = r.f() * TAU32
            q.curve, q.beh, q.set = C_GROW, "dust", st
        elif n in ("smoke", "large_smoke", "white_smoke", "ash", "white_ash", "dust_plume", "noxious_gas",
                   "geyser_base", "geyser_poof"):
            g = n.startswith("geyser")
            d, sc, cr, ml, gr, ph, vel = [0.1] * 3, 1.0, 0.3, 8, -0.1, True, v
            if n == "large_smoke":
                sc = 2.5
            elif n == "ash":
                d, cr, ml, gr, ph, vel = [0.1, -0.1, 0.1], 0.5, 20, 0.1, False, [0.0] * 3
            elif n == "dust_plume":
                d, cr, ml, gr, ph = [0.7, 0.6, 0.7], 0.5, 7, 0.5, False
                vel = [v[0], v[1] + w8(0.15), v[2]]
            elif n == "noxious_gas":
                sc, ml, gr = 3.0, 5, -0.02
            elif g:
                if o["water"] is None:
                    return None
                w = F(o["water"])
                d = [float(o["impulse"] + F(0.25) * w)] * 3
                sc, cr, ml, gr = F(3) + F(0.125) * w, 0.0, 0, 0.0
            elif n == "white_ash":
                dr = lambda: float(F(2) * e.f() - F(1))
                x = dr() * -1.9 * dr() * 0.1
                y = float(e.f()) * -0.5 * float(e.f()) * 0.1 * 5
                z = dr() * -1.9 * dr() * 0.1
                d, cr, ml, gr, ph, vel = [0.1, -0.1, 0.1], 0.0, 20, 0.0125, False, [x, y, z]
            if g:
                x = p[0] + float((e.f() - F(0.5)) * F(0.5))
                y = p[1] + float((e.f() - F(0.5)) * F(0.5)) + w8(0.2)
                p = [x, y, p[2] + float((e.f() - F(0.5)) * F(0.5))]
            sc = F(sc)
            q = make_moving(r, ty, p)
            q.fric, q.grav = F(0.96), F(gr)
            q.flag(SPEEDUP)
            q.v = [q.v[i] * w8(d[i]) + vel[i] for i in range(3)]
            c = r.f() * F(cr)
            q.rgb(c, c, c)
            q.size *= F(0.75) * sc
            q.life = max(ti(float(ml) / (float(r.f()) * 0.8 + 0.2) * float(sc)), 1)
            q.flag(PHYS, ph)
            W = [F(186) / F(255), F(177) / F(255), F(194) / F(255)]
            if n in ("white_smoke", "white_ash"):
                q.rgb(*W)
            q.curve, q.beh = C_GROW, "anim"
            if n == "dust_plume":
                k = r.f() * F(0.2)
                q.rgb(*[c - k for c in W])
                q.beh = "plume_dust"
            if n == "noxious_gas":
                q.rgb(1, 1, 1)
                q.life = ti(6.0 / (float(r.f()) * 0.5 + 0.5) * 3.0)
                q.beh, q.fs = "gas", F(q.life) / F(2)
            if g:
                q.fric = F(0.725)
                q.rgb(1, 1, 1)
                q.v[1] = abs(q.v[1])
                q.life = ti(F(25) * (F(0.8) + F(0.2) * lr.f()))
            q.set = st
        elif n == "noxious_gas_cloud":
            q = make_base_at(r, ty, p)
            q.life, q.beh = 20, "cloudgas"
            q.flag(HIDE)
        elif n == "geyser":
            if o["water"] is None:
                return None
            q = make_base_at(r, ty, p)
            q.life, q.beh, q.water, q.aux = 20, "erupt", o["water"], v
            q.flag(HIDE)
        elif n == "geyser_plume":
            if o["water"] is None:
                return None
            w = o["water"]
            x = p[0] + float((e.f() - F(0.5)) * F(0.2))
            y = p[1] + float(e.f())
            p = [x, y, p[2] + float((e.f() - F(0.5)) * F(0.2))]
            ph = 5 * max(w, 1)
            q = make_moving(r, ty, p, v)
            q.flag(SPEEDUP)
            q.life = ph * 5
            q.v[1] = 0.0
            a = (lr.f() - F(0.5)) * F(0.2)
            q.spray = [a, (lr.f() - F(0.5)) * F(0.2)]
            q.fric = F(1)
            q.prop = F(1.5 if w == 1 else 1.0) * F(ph) * F(1.45)
            q.grav = -q.prop
            i = q.size * F(0.75)
            q.mn = i * (F(2) + F(ph) / F(8))
            q.mx = i * (F(3) + F(ph) / F(8))
            q.size = q.mn
            q.y0, q.y1, q.done = p[1], p[1] + float(ph) - 1, False
            q.beh, q.set = "plume", st
        elif n in ("flame", "soul_fire_flame", "copper_fire_flame", "small_flame", "soul", "sculk_soul"):
            q = make_moving(r, ty, p, v)
            q.fric = F(0.96)
            q.v = [q.v[i] * w8(0.01) + v[i] for i in range(3)]
            for i in range(3):
                q.pos[i] += float((r.f() - r.f()) * F(0.05))
            q.prev = list(p)
            q.life = lf(r, 8) + 4
            if "soul" in n and "flame" not in n:
                q.scale(1.5)
                q.beh, q.set = "anim", st
                if n == "sculk_soul":
                    q.light = L_15
            else:
                q.flag(FREE)
                q.curve, q.light = C_FLAME, L_AGE
                if n == "small_flame":
                    q.scale(0.5)
        elif n == "lava":
            q = make_moving(r, ty, p)
            q.grav, q.fric = F(0.75), F(0.999)
            q.mul(w8(0.8))
            q.v[1] = float(r.f() * F(0.4) + F(0.05))
            q.size *= r.f() * F(2) + F(0.2)
            q.life = lf(r, 16)
            q.curve, q.light, q.beh = C_LAVA, L_15, "lava"
        elif n in DRIP:
            fl, stage, nx, col, snd = DRIP[n]
            sp = s.any(ty)
            q = make_at(r, ty, p)
            q.spr = sp
            q.set_size(0.01, 0.01)
            q.grav = F(0.06)
            if stage in ("hang", "cool"):
                q.grav *= F(0.02)
                q.life = 40
            elif stage == "land!":
                q.life = lf(r, 64)
            elif stage == "land":
                q.life = lf(r, 16)
            if n in ("falling_honey", "falling_obsidian_tear"):
                q.grav = F(0.01)
            elif n in ("dripping_honey", "dripping_obsidian_tear"):
                q.grav *= F(0.01)
                q.life = 100
            elif n == "landing_honey":
                q.life = lf(e, 128)
            elif n == "landing_obsidian_tear":
                q.life = lf(e, 28)
            elif n == "falling_nectar":
                q.life, q.grav = lf(e, 16), F(0.007)
            elif n == "falling_spore_blossom":
                q.life = ti(F(64) / (r.f() * (F(0.9) - F(0.1)) + F(0.1)))
                q.grav = F(0.005)
            if fl == "lava" or "tear" in n:
                q.light = L_15
            if col:
                q.rgb(*col)
            q.beh, q.drip = "drip", (fl, stage, nx, snd)
        elif n in ("rain", "splash"):
            q = make_moving(r, ty, p)
            q.v[0] *= w8(0.3)
            q.v[1] = float(r.f() * F(0.2) + F(0.1))
            q.v[2] *= w8(0.3)
            q.set_size(0.01, 0.01)
            q.grav = F(0.06)
            q.life = lf(r, 8)
            if n == "splash":
                q.grav = F(0.04)
                if v[1] == 0 and (v[0] != 0 or v[2] != 0):
                    q.v = [v[0], 0.1, v[2]]
            q.beh = "drop"
        elif n in ("bubble", "bubble_column_up"):
            q = make_at(r, ty, p)
            q.set_size(0.02, 0.02)
            q.size *= r.f() * F(0.6) + F(0.2)
            q.v = [v[i] * w8(0.2) + float((r.f() * F(2) - F(1)) * F(0.02)) for i in range(3)]
            if n == "bubble":
                q.life, q.beh = lf(r, 8), "bubble"
            else:
                q.grav, q.fric = F(-0.125), F(0.85)
                q.life, q.beh, q.pop = lf(r, 40), "column", o["scale"]
        elif n == "sulfur_bubbles":
            q = make_at(r, ty, p)
            q.grav, q.fric = F(-0.04), F(0.85)
            q.set_size(0.02, 0.02)
            q.v[0] = v[0] * w8(0.2) + float((r.f() * F(2) - F(1)) * F(0.02))
            q.v[2] = v[1] * w8(0.2) + float((r.f() * F(2) - F(1)) * F(0.02))
            q.s0 = q.size = F(0.02) + F(0.02) * r.f()
            q.life = 2147483647
            q.beh, q.y0, q.y1, q.yp = "sulfur", p[1], p[1] + 4.0 - 1.0, p[1]
        elif n == "bubble_pop":
            q = make_at(r, ty, p)
            q.life, q.grav, q.v, q.beh, q.set = 4, F(0.008), v, "pop", st
        elif n == "current_down":
            q = make_at(r, ty, p)
            q.life = ti(r.f() * F(60)) + 30
            q.flag(PHYS, False)
            q.v = [0.0, -0.05, 0.0]
            q.set_size(0.02, 0.02)
            q.size *= r.f() * F(0.6) + F(0.2)
            q.grav, q.beh, q.ang, q.rad = F(0.002), "current", F(0), o["scale"]
        elif n in ("underwater", "crimson_spore", "warped_spore", "spore_blossom_air"):
            b = [p[0], p[1] - 0.125, p[2]]
            vel = [0.0, w8(-0.8), 0.0]
            if n == "crimson_spore":
                vel = [e.gauss() * w8(1e-6), e.gauss() * w8(1e-4), e.gauss() * w8(1e-6)]
            elif n == "warped_spore":
                vel = [0.0, float(e.f()) * -1.9 * float(e.f()) * 0.1, 0.0]
            sp = s.any(ty)
            q = make_at(r, ty, b) if n == "underwater" else make_moving(r, ty, b, vel)
            q.set_size(0.01, 0.01)
            q.size *= r.f() * F(0.6) + F(0.2 if n == "underwater" else 0.6)
            q.life = lf(r, 16)
            q.flag(PHYS, False)
            q.fric, q.grav = F(1), F(0)
            if n == "underwater":
                q.rgb(0.4, 0.4, 0.7)
            elif n == "crimson_spore":
                q.rgb(0.9, 0.4, 0.5)
            elif n == "warped_spore":
                q.rgb(0.1, 0.1, 0.3)
                q.set_size(0.001, 0.001)
            else:
                q.life = e.i(501) + 500
                q.grav = F(0.01)
                q.rgb(0.32, 0.5, 0.22)
            q.spr = sp
        elif n in ("portal", "reverse_portal"):
            q = make_at(r, ty, p)
            q.v = v
            q.size = F(0.1) * (r.f() * F(0.2) + F(0.5))
            b = r.f() * F(0.6) + F(0.4)
            q.rgb(b * F(0.9), b * F(0.3), b)
            q.life = ti(r.f() * F(10)) + 40
            q.flag(FREE)
            q.light = L_AGE4
            if n == "portal":
                q.curve, q.beh, q.start = C_PORTAL, "portal", p
            else:
                q.size *= F(1.5)
                q.life = ti(r.f() * F(2)) + 60
                q.curve, q.beh = C_REV, "reverse"
        elif n in ("enchant", "nautilus", "vault_connection"):
            q = make_at(r, ty, p)
            q.c[3] = F(0 if n[0] == "v" else 1)
            q.v = v
            a = [p[i] + v[i] for i in range(3)]
            q.prev, q.pos = list(a), list(a)
            q.bb = boxat(a, float(q.w), float(q.h))
            q.size = F(0.1) * (r.f() * F(0.5) + F(0.2))
            b = r.f() * F(0.6) + F(0.4)
            q.rgb(F(0.9) * b, F(0.9) * b, b)
            q.life = ti(r.f() * F(10)) + 30
            q.fl = q.fl & ~PHYS | FREE
            q.light = L_15 if n[0] == "v" else L_AGE4
            q.beh, q.start = "fly", p
            if n[0] == "v":
                q.scale(1.5)
        elif n in ("crit", "enchanted_hit", "damage_indicator"):
            vel = [v[0], v[1] + 1, v[2]] if n[0] == "d" else v
            q = make_moving(r, ty, p)
            q.fric, q.grav = F(0.7), F(0.5)
            q.v = [q.v[i] * w8(0.1) + vel[i] * 0.4 for i in range(3)]
            c = r.f() * F(0.3) + F(0.6)
            q.rgb(c, c, c)
            q.size *= F(0.75)
            q.life = max(lf(r, 6, 0.8, 0.6), 1)
            q.flag(PHYS, False)
            q.curve, q.beh, q.pre = C_GROW, "crit", True
        elif n in ("heart", "angry_villager"):
            q = make_moving(r, ty, [p[0], p[1] + 0.5, p[2]] if n[0] == "a" else p)
            q.flag(SPEEDUP)
            q.fric = F(0.86)
            q.mul(w8(0.01))
            q.v[1] += 0.1
            q.size *= F(1.5)
            q.life = 16
            q.flag(PHYS, False)
            q.curve = C_GROW
        elif n in ("happy_villager", "composter", "mycelium", "dolphin", "egg_crack"):
            sp = s.any(ty)
            q = make_moving(r, ty, p, v)
            q.spr = sp
            c = r.f() * F(0.1) + F(0.2)
            q.rgb(c, c, c)
            q.set_size(0.02, 0.02)
            q.size *= r.f() * F(0.6) + F(0.5)
            q.mul(w8(0.02))
            q.life = lf(r, 20)
            q.flag(FREE)
            q.beh = "town"
            if n in ("happy_villager", "egg_crack", "composter"):
                q.rgb(1, 1, 1)
            if n == "composter":
                q.life = 3 + lr.i(5)
            if n == "dolphin":
                q.rgb(0.3, 0.5, 1.0)
                q.c[3] = F(1) - e.f() * F(0.7)
                q.life = int(q.life / 2)
        elif n == "freezing":
            q = make_moving(r, ty, p, v)
            q.v = [float((r.f() * F(2) - F(1)) * F(0.01) * F(k)) for k in (1, 0.25, 1)]
            q.grav, q.fric = F(0.125), F(1)
            q.size *= F(0.80999994)
            q.life = max(ti(F(lf(r, 32)) * F(0.9)), 10)
            q.rot = (r.f() - F(0.5)) * F(0.1)
            q.roll = q.rot * F(5)
            q.spr = s.any(ty)
            q.beh, q.landed = "freeze", False
        elif n in ("poof", "snowflake", "spit"):
            snow = n == "snowflake"
            q = make_at(r, ty, p)
            q.grav, q.fric = (F(0.225), F(1)) if snow else (F(-0.1), F(0.9))
            q.v = [v[i] + float((r.f() * F(2) - F(1)) * F(0.05)) for i in range(3)]
            if snow:
                q.size = F(0.1) * (r.f() * r.f() + F(1))
            else:
                c = r.f() * F(0.3) + F(0.7)
                q.rgb(c, c, c)
                q.size = F(0.1) * (r.f() * r.f() * F(6) + F(1))
            q.life = lf(r, 16) + 2
            q.beh, q.set = "snow" if snow else "anim", st
            if n == "spit":
                q.grav = F(0.5)
            if snow:
                q.rgb(0.923, 0.964, 0.999)
        elif n in ("explosion", "sonic_boom", "sweep_attack"):
            q = make_moving(r, ty, p)
            q.life = 4 if n == "sweep_attack" else 6 + r.i(4)
            c = r.f() * F(0.6) + F(0.4)
            q.rgb(c, c, c)
            q.size = F(1) - F(v[0]) * F(0.5)
            if n == "explosion":
                q.size = F(2) * q.size
            if n == "sonic_boom":
                q.life, q.size = 16, F(1.5)
            q.light, q.beh, q.set = L_FULL, "huge", st
        elif n == "explosion_emitter":
            q = make_base_moving(r, ty, p, [0.0] * 3)
            q.life, q.beh = 8, "seed"
            q.flag(HIDE)
        elif n in ("gust", "small_gust"):
            q = make_at(r, ty, p)
            q.life = 12 + r.i(4)
            q.size = F(1)
            q.set_size(1, 1)
            if n[0] == "s":
                q.scale(0.15)
            q.light, q.beh, q.set = L_FULL, "huge", st
        elif n in ("gust_emitter_large", "gust_emitter_small"):
            q = make_base_moving(r, ty, p, [0.0] * 3)
            q.gs, q.life, q.delay = (3.0, 7, 0) if n.endswith("large") else (1.0, 3, 2)
            q.flag(HIDE)
            q.beh = "gustseed"
        elif n.startswith("campfire"):
            sig = "signal" in n
            q = make_at(r, ty, p)
            q.scale(3)
            q.set_size(0.25, 0.25)
            q.life = r.i(50) + (280 if sig else 80)
            q.grav = F(3e-6)
            q.v = [v[0], v[1] + float(r.f() / F(500)), v[2]]
            q.c[3] = F(0.95 if sig else 0.9)
            q.beh = "camp"
        elif n == "note":
            q = make_moving(r, ty, p)
            q.fric = F(0.66)
            q.flag(SPEEDUP)
            q.mul(w8(0.01))
            q.v[1] += 0.2
            c = F(v[0])
            q.rgb(*[max(tsin(float((c + F(k)) * TAU32)) * F(0.65) + F(0.35), F(0)) for k in (0, 0.33333334, 0.6666667)])
            q.size *= F(1.5)
            q.life, q.curve = 6, C_GROW
        elif n in ("dust", "dust_color_transition"):
            q = make_moving(r, ty, p, v)
            q.fric = F(0.96)
            q.flag(SPEEDUP)
            q.mul(w8(0.1))
            q.size *= F(0.75) * o["scale"]
            b = ti(8.0 / (r.d() * 0.8 + 0.2))
            q.life = ti(max(F(b) * o["scale"], F(1)))
            k = r.f() * F(0.4) + F(0.6)
            f = [(r.f() * F(0.2) + F(0.8)) * c * k for c in o["color"][:3]]
            if n == "dust":
                q.rgb(*f)
            else:
                q.trans = (f, [(r.f() * F(0.2) + F(0.8)) * c * k for c in o["to"]])
            q.beh, q.curve, q.set = "anim", C_GROW, st
        elif n in ("sculk_charge", "sculk_charge_pop"):
            q = make_moving(r, ty, p, v)
            q.fric = F(0.96)
            big = n == "sculk_charge"
            q.scale(1.5 if big else 1)
            q.flag(PHYS, False)
            q.v, q.light, q.beh, q.set = v, L_15, "anim", st
            if big:
                q.roll = q.oroll = o["scale"]
            q.life = e.i(12) + 8 if big else e.i(4) + 6
        elif n == "vibration":
            if o["target"] is None:
                return None
            q = P(ty, p)
            q.size, q.life = F(0.3), o["ticks"]
            q.flag(PHYS, False)
            q.light, q.beh, q.dest, q.set = L_15, "vib", o["target"], st
            s.angles(q)
            q.rot0, q.pit0 = q.rot, q.pit
            q.spr = s.any(ty)
        elif n == "shriek":
            q = make_moving(r, ty, p)
            q.size, q.life, q.v = F(0.85), 30, [0.0, 0.1, 0.0]
            q.light, q.curve, q.beh, q.delay = L_15, C_SHRIEK, "shriek", ti(o["scale"])
        elif n == "firework":
            q = s.spark_of(r, ty, p, v)
        elif n in ("totem_of_undying", "end_rod"):
            tot = n[0] == "t"
            q = make_at(r, ty, p)
            q.fric, q.grav = F(0.91), F(1.25 if tot else 0.0125)
            q.v = v
            q.size *= F(0.75)
            q.life = 60 + r.i(12)
            q.fade = None
            if tot:
                q.fric = F(0.6)
                a, b, c = (0.6, 0.6, 0.3) if r.i(4) == 0 else (0.1, 0.4, 0.3)
                x = F(a) + r.f() * F(0.2)
                y = F(b) + r.f() * F(c)
                q.rgb(x, y, r.f() * F(0.2))
            else:
                q.fade = [F(k) / F(255) for k in (0xF2, 0xDE, 0xC9)]
                q.flag(FREE)
            q.light, q.beh, q.set = L_FULL, "simple", st
        elif n.endswith("_leaves"):
            ch = n[0] == "c"
            fall, side, sc, start = (0.25, 2.0, 1.0, 0.0) if ch else (0.07, 10.0, 2.0, 0.021)
            q = make_at(r, ty, p)
            rad = PI32 / F(180)
            q.rs = F(-30 if r.b() else 30) * rad
            q.spin = F(-5 if r.b() else 5) * rad
            q.life = 300
            q.grav = F(fall) * F(1.2) * F(0.0025)
            k = F(sc) * F(0.05 if r.b() else 0.075)
            q.size = k
            q.set_size(k, k)
            q.fric = F(1)
            q.v[1] = -w8(start)
            pr = r.f()
            R = math.pi / 180
            a = float(pr * F(60)) * R
            q.fs = [math.cos(a) * side, math.sin(a) * side]
            q.sp = float(F(1000) + pr * F(3000)) * R
            q.wind, q.ch = side, ch
            if n == "tinted_leaves":
                q.rgb(*o["color"][:3])
            q.beh = "leaf"
        elif n in ("effect", "instant_effect", "entity_effect", "witch", "infested", "trial_omen", "raid_omen"):
            xa = 0.5 - s.sr.d()
            za = 0.5 - s.sr.d()
            q = make_moving(r, ty, p, [xa, v[1], za])
            q.fric, q.grav = F(0.96), F(-0.1)
            q.flag(SPEEDUP)
            q.v[1] *= w8(0.2)
            if v[0] == 0 and v[2] == 0:
                q.v[0] *= w8(0.1)
                q.v[2] *= w8(0.1)
            q.size *= F(0.75)
            q.life = lf(r, 8)
            q.flag(PHYS, False)
            if s.near(q.pos):
                q.c[3] = F(0)
            if n == "witch":
                b = e.f() * F(0.5) + F(0.35)
                q.rgb(b, 0, b)
            elif n == "entity_effect":
                q.c = list(o["color"])
            elif "effect" in n:
                q.rgb(*o["color"][:3])
                q.power(o["scale"])
            q.beh, q.a0, q.set = "spell", q.c[3], st
        elif n in ("cloud", "sneeze"):
            q = make_moving(r, ty, p)
            q.fric = F(0.96)
            q.v = [q.v[i] * w8(0.1) + v[i] for i in range(3)]
            c = F(1) - r.f() * F(0.3)
            q.rgb(c, c, c)
            q.size *= F(1.875)
            q.life = ti(max(F(lf(r, 8, 0.8, 0.3)) * F(2.5), F(1)))
            q.flag(PHYS, False)
            if n[0] == "s":
                q.c = [F(0.22), F(1), F(0.53), F(0.4)]
            q.curve, q.beh, q.set = C_GROW, "cloud", st
        elif n == "dragon_breath":
            q = make_at(r, ty, p)
            q.fric, q.v = F(0.96), v
            a = r.f() * (F(0.8745098) - F(0.7176471)) + F(0.7176471)
            q.rgb(a, 0, r.f() * (F(0.9764706) - F(0.8235294)) + F(0.8235294))
            q.size *= F(0.75)
            q.life = lf(r, 20)
            q.flag(PHYS, False)
            q.curve, q.beh, q.set, q.hit = C_GROW, "breath", st, False
            q.power(o["scale"])
        elif ty in GLOW:
            a = [0.0] * 3
            if n == "glow":
                x = 0.5 - e.d()
                a = [x, v[1], 0.5 - e.d()]
            q = make_moving(r, ty, p, a)
            q.fric = F(0.96)
            q.flag(SPEEDUP)
            q.size *= F(0.75)
            q.flag(PHYS, False)
            q.light, q.beh, q.set = L_AGE, "anim", st
            if n == "electric_spark":
                q.rgb(1, 0.9, 1)
                q.v = [c * 0.25 for c in v]
                q.life = e.i(2) + 2
            elif n == "glow":
                q.rgb(*((0.6, 1, 0.8) if e.b() else (0.08, 0.4, 0.4)))
                q.v[1] *= w8(0.2)
                if v[0] == 0 and v[2] == 0:
                    q.v[0] *= w8(0.1)
                    q.v[2] *= w8(0.1)
                q.life = ti(8.0 / (e.d() * 0.8 + 0.2))
            elif n == "scrape":
                q.rgb(*((0.29, 0.58, 0.51) if e.b() else (0.43, 0.77, 0.62)))
                q.v = [c * 0.01 for c in v]
                q.life = e.i(30) + 10
            else:
                q.rgb(*((0.91, 0.55, 0.08) if n == "wax_on" else (1, 0.9, 1)))
                q.v = [v[0] * 0.01 / 2, v[1] * 0.01, v[2] * 0.01 / 2]
                q.life = e.i(30) + 10
        elif n in ("squid_ink", "glow_squid_ink"):
            q = make_at(r, ty, p)
            q.fric, q.size = F(0.92), F(0.5)
            q.rgb(*([F(k) / F(255) for k in (51, 204, 153)] if n[0] == "g" else (0, 0, 0)))
            q.life = ti(q.size * F(12) / (r.f() * F(0.8) + F(0.2)))
            q.flag(PHYS, False)
            q.v, q.light, q.beh, q.set = v, L_FULL, "ink", st
        elif n in ("item", "item_slime", "item_snowball", "item_cobweb", "sulfur_cube_goo"):
            if n == "sulfur_cube_goo":
                sp = st[0] if st else None
            else:
                l = o["layers"] if n == "item" else s.fixed.get(ty, [])
                sp = ("tile", l[e.i(len(l))]) if l else None
            q = make_moving(r, ty, p)
            q.spr = sp
            crumb(r, q)
            if all(0 <= c <= 1 for c in o["color"][:3]):
                q.rgb(*[q.c[i] * o["color"][i] for i in range(3)])
            if n == "item":
                q.v = [q.v[i] * w8(0.1) + v[i] for i in range(3)]
        elif n == "flash":
            q = make_at(r, ty, p)
            q.life, q.c, q.curve = 4, list(o["color"]), C_FLASH
        elif n == "firefly":
            xa = 0.5 - e.d()
            ya = v[1] if e.b() else -v[1]
            za = 0.5 - e.d()
            sp = s.any(ty)
            q = make_moving(r, ty, p, [xa, ya, za])
            q.spr = sp
            q.flag(SPEEDUP)
            q.fric = F(0.96)
            q.size *= F(0.75)
            q.mul(w8(0.8))
            q.life = e.i(101) + 200
            q.scale(1.5)
            q.c[3] = F(0)
            q.light, q.beh = L_FLY, "firefly"
        elif n.startswith("trial_spawner"):
            q = make_moving(r, ty, p)
            q.fric, q.grav = F(0.96), F(-0.1)
            q.flag(SPEEDUP)
            q.mul(0.0, 0.9, 0.0)
            q.v = [q.v[i] + v[i] for i in range(3)]
            q.size *= F(0.75) * F(1.5)
            q.life = max(ti(F(8) / (r.f() * F(0.5) + F(0.5)) * F(1.5)), 1)
            q.light, q.curve, q.beh, q.set = L_15, C_GROW, "anim", st
        elif n == "ominous_spawning":
            sp = s.any(ty)
            q = make_at(r, ty, p)
            q.spr, q.v = sp, v
            a = [p[i] + v[i] for i in range(3)]
            q.prev, q.pos = list(a), list(a)
            q.size = F(0.1) * (r.f() * F(0.5) + F(0.2))
            q.fl = q.fl & ~PHYS | FREE
            q.life = ti(r.f() * F(5)) + 25
            q.light, q.beh, q.start = L_15, "straight", p
            q.scale(lr.f() * F(2) + F(3))
        elif n == "fishing":
            q = make_moving(r, ty, p)
            r.f()
            q.set_size(0.01, 0.01)
            q.life = lf(r, 8)
            q.v, q.beh, q.set = v, "wake", st
        elif n in ("pause_mob_growth", "reset_mob_growth"):
            q = make_moving(r, ty, p, v)
            q.v = v
            q.v[1] += 0.03 if n[0] == "r" else -0.03
            q.size *= r.f() * F(0.6) + F(0.5)
            q.life = 8
        elif n == "block_marker":
            if o["tile"] is None:
                return None
            q = make_at(r, ty, p)
            q.spr, q.life, q.size = ("tile", o["tile"]), 80, F(0.5)
            q.flag(PHYS, False)
        elif n == "trail":
            if o["target"] is None:
                return None
            q = make_moving(r, ty, p, v)
            j = [F(0.875) + r.f() * F(0.25) for _ in range(3)]
            rnd = lambda x: math.floor(abs(float(x)) + 0.5)
            q.rgb(*[F(max(0, min(255, ti(F(rnd(o["color"][i] * F(255))) * j[i])))) / F(255) for i in range(3)])
            q.size, q.life = F(0.26), o["ticks"]
            q.fl = q.fl & ~PHYS | FREE
            q.light, q.beh, q.dest = L_FULL, "trail", o["target"]
        else:
            raise KeyError(n)
        if q.set is not None:
            s.from_age(q)
        elif q.spr is None:
            q.spr = s.any(ty)
        q.rnd = r
        return q

    def spark_of(s, r, ty, p, v, fade=None, trail=False, twinkle=False):
        q = make_at(r, ty, p)
        q.v, q.grav, q.fric = list(v), F(0.1), F(0.91)
        q.size *= F(0.75)
        q.life = 48 + r.i(12)
        q.c[3] = F(0.99)
        q.light, q.beh, q.set = L_FULL, "spark", s.sets[ty]
        q.fade, q.trail, q.twinkle = fade, trail, twinkle
        return q

    def spark(s, p, v, rgb, fade, trail, twinkle):
        r = Rnd(s.seeds.long())
        q = s.spark_of(r, T["firework"], p, v, fade, trail, twinkle)
        q.rgb(*rgb)
        s.from_age(q)
        q.rnd = r
        s.pend.append(q)
        return q

    @staticmethod
    def angles(q):
        d = [q.pos[i] - q.dest[i] for i in range(3)]
        q.rot = F(math.atan2(d[0], d[2]))
        q.pit = F(math.atan2(d[1], math.sqrt(d[0] * d[0] + d[2] * d[2])))

    # ---- ticking
    def tick(s):
        s.elder = [x - 1 for x in s.elder if x > 0]
        s.starters_tick()
        s.blasts_tick()
        for e in list(s.emit):
            s.emit16(e)
            e[1] -= 1
            if e[1] <= 0:
                s.emit.remove(e)
        for q in s.live:
            s.tick1(q)
        s.live = [q for q in s.live if not q.fl & DEAD]
        pend, s.pend = s.pend, []
        for q in pend:
            if q == "elder":
                s.elder.append(30)
                continue
            if isinstance(q, dict):
                s.starters.append(q)
                continue
            if q.pre:
                q.pre = False
                s.tick1(q)
                if NAMES[q.ty][1] == "enchanted_hit":
                    q.c[0] *= F(0.3)
                    q.c[1] *= F(0.8)
                elif NAMES[q.ty][1] == "damage_indicator":
                    q.life = 20
            n = len(s.live)
            if n >= 16384:
                continue
            if n >= 12288:
                f = F(16384 - n) / F(4096)
                if not s.r.f() < f * f:
                    continue
            s.live.append(q)

    def half(s, q):
        if q.age > q.life // 2:
            q.c[3] = F(1) - (F(q.age) - F(q.life // 2)) / F(q.life)
            return True

    def tick1(s, q):
        b, r = q.beh, q.rnd
        if b == "base":
            q.base()
        elif b == "anim":
            q.base()
            s.from_age(q)
        elif b == "snow":
            q.base()
            s.from_age(q)
            q.mul(w8(0.95), w8(0.9), w8(0.95))
        elif b == "crit":
            q.base()
            q.c[1] *= F(0.96)
            q.c[2] *= F(0.9)
        elif b == "spark" or b == "simple":
            q.base()
            s.from_age(q)
            if s.half(q) and q.fade:
                for i in range(3):
                    q.c[i] += (q.fade[i] - q.c[i]) * F(0.2)
            if b == "spark" and q.trail and q.age < q.life // 2 and (q.age + q.life) % 2 == 0:
                k = s.spark(q.pos, [0.0] * 3, q.c[:3], q.fade, False, q.twinkle)
                k.age = k.life // 2
        elif b == "lava":
            q.base()
            if not q.fl & DEAD and r.f() > F(q.age) / F(q.life):
                s.add(T["smoke"], q.pos, q.v)
        elif b == "drip":
            fl, stage, nx, snd = q.drip
            hang = stage in ("hang", "cool")
            q.prev = list(q.pos)
            if stage == "cool":
                q.rgb(1, F(16) / F(40 - q.life + 16), F(4) / F(40 - q.life + 8))
            l = q.life
            q.life -= 1
            if l <= 0:
                q.flag(DEAD)
                if hang:
                    s.add(T[nx], q.pos, q.v)
                return
            q.v[1] -= float(q.grav)
            q.move(list(q.v))
            if hang:
                q.mul(0.02)
            elif stage == "fall" and q.fl & GROUND:
                q.flag(DEAD)
            elif stage == "land!" and q.fl & GROUND:
                q.flag(DEAD)
                s.add(T[nx], q.pos)
                if snd:
                    r.f()
            if q.fl & DEAD:
                return
            q.mul(w8(0.98))
            if fl:
                c = at(q.pos)
                f, h = fluid(c)
                if f == fl and q.pos[1] < float(c[1]) + h:
                    q.flag(DEAD)
        elif b == "drop":
            if not q.lived():
                return
            q.v[1] -= float(q.grav)
            q.move(list(q.v))
            q.mul(w8(0.98))
            if q.fl & GROUND:
                if r.f() < F(0.5):
                    q.flag(DEAD)
                q.v[0] *= w8(0.7)
                q.v[2] *= w8(0.7)
            c = at(q.pos)
            t = TOP.get(block(*c), -math.inf)
            o = t if t >= 1 else max(t, fluid(c)[1])
            if o > 0 and q.pos[1] < float(c[1]) + o:
                q.flag(DEAD)
        elif b == "bubble":
            if not q.lived():
                return
            q.v[1] += 0.002
            q.move(list(q.v))
            q.mul(w8(0.85))
            if block(*at(q.pos)) != "water":
                q.flag(DEAD)
        elif b == "sulfur":
            q.base()
            if block(*at(q.pos)) != "water" or q.pos[1] >= q.y1 or q.pos[1] <= q.yp:
                q.flag(DEAD)
            for i in (0, 2):
                f = r.f() * F(0.003)
                q.v[i] += float(f if r.b() else -f) * 0.5
            q.move([q.v[0], 0.0, q.v[2]])
            q.size = q.s0 + F((q.pos[1] - q.y0) / (q.y1 - q.y0)) * (F(0.15) - q.s0)
            q.yp = q.pos[1]
        elif b == "gas":
            q.base()
            s.from_age(q)
            if F(q.age) > q.fs:
                q.c[3] = (F(q.life) - (F(q.age) - q.fs)) / F(q.life)
        elif b == "cloudgas":
            q.base()
            if q.age % 2 == 0:
                c = at(q.pos)
                dx = float(s.lr.f() - F(0.5))
                dz = float(s.lr.f() - F(0.5))
                l = math.sqrt(dx * dx + dz * dz)
                dx, dz = (0.0, 0.0) if l < w8(1e-5) else (dx / l, dz / l)
                d = float(s.lr.f() * F(3))
                p = [c[0] + 0.5 + dx * d, c[1] + 0.5 - 0.25, c[2] + 0.5 + dz * d]
                m = [c[i] + 0.5 - p[i] for i in range(3)]
                # nothing solid stands between two points over the test's pool: no clip here
                if block(*at(p)) in ("air", "water") and m[0] * m[0] + m[1] * m[1] + m[2] * m[2] <= 9 \
                        and block(*at([p[0], p[1] - 1, p[2]])) == "water":
                    s.add(T["noxious_gas"], p, always=True)
        elif b == "erupt":
            q.base()
            g = lambda i: dict(SIMPLE, water=q.water, impulse=F(i))
            if q.age % 2 == 0:
                for _ in range(2):
                    s.add(T["geyser_base"], q.pos, q.aux, g(1.5))
            for _ in range(q.water + 2):
                s.add(T["geyser_plume"], q.pos, q.aux, g(0))
            if q.age % 10 == 0:
                for _ in range(20):
                    s.add(T["geyser_poof"], q.pos, q.aux, g(2))
        elif b == "plume":
            q.base()
            if not q.done and (q.v[1] < 0 or q.pos[1] > q.y1 or q.pos[1] == q.prev[1]):
                q.life = min(q.life, q.age + 5)
                q.fric, q.done = F(0), True
            t = max(0.0, min(1.0, (q.pos[1] - q.y0) / (q.y1 - q.y0)))
            q.grav = q.prop * F(math.pow(t, 3)) * F(0.12)
            q.v[0] = t * float(q.spray[0])
            q.v[2] = t * float(q.spray[1])
            s.from_age(q)
            q.size = q.mn + F(t * float(q.mx - q.mn))
        elif b == "column":
            q.base()
            if not q.fl & DEAD and block(*at(q.pos)) != "water":
                q.flag(DEAD)
                if s.lr.f() < q.pop:
                    s.add(T["bubble_pop"], q.pos, always=True)
        elif b == "pop":
            if q.aged():
                q.v[1] -= float(q.grav)
                q.move(list(q.v))
                s.from_age(q)
        elif b == "current":
            if not q.aged():
                return
            q.v[0] += float(q.rad * cosf(q.ang))
            q.v[2] += float(q.rad * sinf(q.ang))
            q.v[0] *= 0.07
            q.v[2] *= 0.07
            q.move(list(q.v))
            if block(*at(q.pos)) != "water" or q.fl & GROUND:
                q.flag(DEAD)
            q.ang += F(0.08)
        elif b == "town":
            if q.lived():
                q.move(list(q.v))
                q.mul(0.99)
        elif b == "portal":
            if q.aged():
                a = F(q.age) / F(q.life)
                k = float(F(1) - (-a + a * a * F(2)))
                q.pos = [q.start[0] + q.v[0] * k, q.start[1] + q.v[1] * k + float(F(1) - a), q.start[2] + q.v[2] * k]
        elif b == "reverse":
            if q.aged():
                k = float(F(q.age) / F(q.life))
                q.pos = [q.pos[i] + q.v[i] * k for i in range(3)]
        elif b == "fly":
            if q.aged():
                a = F(1) - F(q.age) / F(q.life)
                y = F(1) - a
                y *= y
                y *= y
                a = float(a)
                q.pos = [q.start[0] + q.v[0] * a, q.start[1] + q.v[1] * a - float(y * F(1.2)), q.start[2] + q.v[2] * a]
        elif b == "shriek":
            if q.delay > 0:
                q.delay -= 1
            else:
                q.base()
        elif b == "vib":
            if q.aged():
                left = q.life - q.age
                if left > 0:
                    a = 1.0 / left
                    q.pos = [q.pos[i] + (q.dest[i] - q.pos[i]) * a for i in range(3)]
                q.rot0, q.pit0 = q.rot, q.pit
                s.angles(q)
                s.from_age(q)
        elif b == "trail":
            if q.aged():
                left = q.life - q.age
                a = 1.0 / left if left else math.inf
                q.pos = [q.pos[i] + a * (q.dest[i] - q.pos[i]) for i in range(3)]
        elif b == "huge":
            if q.aged():
                s.from_age(q)
        elif b in ("gustseed", "seed"):
            k, n, t = (4.0, 6, "explosion") if b == "seed" else (q.gs, 3, "gust")
            if b == "seed" or q.age % (q.delay + 1) == 0:
                for _ in range(n):
                    p = [q.pos[i] + (r.d() - r.d()) * k for i in range(3)]
                    s.add(T[t], p, [float(F(q.age) / F(q.life)), 0.0, 0.0])
            q.age += 1
            if q.age - (b != "seed") == q.life:
                q.flag(DEAD)
        elif b == "camp":
            q.prev = list(q.pos)
            a = q.age
            q.age += 1
            if a < q.life and q.c[3] > 0:
                for i in (0, 2):
                    f = r.f() / F(5000)
                    q.v[i] += float(f * F(1 if r.b() else -1))
                q.v[1] -= float(q.grav)
                q.move(list(q.v))
                if q.age >= q.life - 60 and q.c[3] > F(0.01):
                    q.c[3] -= F(0.015)
            else:
                q.flag(DEAD)
        elif b == "spell":
            q.base()
            s.from_age(q)
            q.c[3] = F(0) if s.near(q.pos) else q.c[3] + (q.a0 - q.c[3]) * F(0.05)
        elif b == "cloud":
            q.base()
            if not q.fl & DEAD:
                s.from_age(q)
                f = s.feet
                if f:
                    d = (f[0] - q.pos[0]) ** 2 + (f[1] - q.pos[1]) ** 2 + (f[2] - q.pos[2]) ** 2
                    if d < 4 and q.pos[1] > f[1]:
                        y = q.pos[1] + (f[1] - q.pos[1]) * 0.2
                        q.v[1] += (s.vy - q.v[1]) * 0.2
                        q.pos = [q.pos[0], y, q.pos[2]]
                        q.bb = boxat(q.pos, float(q.w), float(q.h))
        elif b == "leaf":
            if not q.lived():
                return
            rel = min(F(300 - q.life) / F(300), F(1))
            xa = za = 0.0
            if q.ch:
                k = math.pow(float(rel), 1.25)
                xa += q.fs[0] * k
                za += q.fs[1] * k
            else:
                k = float(rel)
                xa += k * math.cos(k * q.sp) * q.wind
                za += k * math.sin(k * q.sp) * q.wind
            q.v[0] += xa * w8(0.0025)
            q.v[2] += za * w8(0.0025)
            q.v[1] -= float(q.grav)
            q.rs += q.spin / F(20)
            q.oroll = q.roll
            q.roll += q.rs / F(20)
            q.move(list(q.v))
            if q.fl & GROUND or q.life < 299 and (q.v[0] == 0 or q.v[2] == 0):
                q.flag(DEAD)
                return
            q.mul(float(q.fric))
            q.age += 1
        elif b == "dust":
            if not q.aged():
                return
            s.from_age(q)
            q.oroll = q.roll
            q.roll += PI32 * q.rot * F(2)
            if q.fl & GROUND:
                q.roll = q.oroll = F(0)
            q.move(list(q.v))
            q.v[1] = max(q.v[1] - w8(0.003), w8(-0.14))
        elif b == "ink":
            q.base()
            s.from_age(q)
            s.half(q)
            if not q.fl & DEAD and block(*at(q.pos)) == "air":
                q.v[1] -= w8(0.0074)
        elif b == "firefly":
            q.base()
            if block(*at(q.pos)) != "air":
                q.flag(DEAD)
                return
            q.c[3] = fade(max(F(0), min(F(1), F(q.age) / F(q.life))), 0.3, 0.5)
            if r.f() > F(0.95) or q.age == 1:
                q.v = [float(F(-0.05) + F(0.1) * r.f()) for _ in range(3)]
        elif b == "wake":
            life = 60 - q.life
            if not q.lived():
                return
            q.v[1] -= float(q.grav)
            q.move(list(q.v))
            q.mul(w8(0.98))
            q.set_size(F(life) * F(0.001), F(life) * F(0.001))
            q.spr = q.set[life % 4 * (len(q.set) - 1) // 4]
        elif b == "plume_dust":
            q.grav *= F(0.88)
            q.fric *= F(0.92)
            q.base()
            s.from_age(q)
        elif b == "straight":
            if q.aged():
                t = F(q.age) / F(q.life)
                a = float(F(1) - t)
                q.pos = [q.start[i] + q.v[i] * a for i in range(3)]
                A, B = 0xFF45AEFE, 0xFFFFFFFF
                l = lambda k: F((A >> k & 255) + math.floor(t * F((B >> k & 255) - (A >> k & 255)))) / F(255)
                q.c = [l(16), l(8), l(0), l(24)]
        elif b == "freeze":
            if not q.aged():
                return
            q.oroll = q.roll
            q.roll += PI32 * q.rot * F(2) * F(math.exp(q.age / -8.0))
            if q.fl & GROUND and not q.landed:
                q.life, q.landed = q.age + 20, True
            q.move(list(q.v))
            q.v[1] = max(q.v[1] - w8(0.003), w8(-0.14))
        elif b == "breath":
            if not q.aged():
                return
            s.from_age(q)
            if q.fl & GROUND:
                q.v[1], q.hit = 0.0, True
            if q.hit:
                q.v[1] += 0.002
            q.move(list(q.v))
            if q.pos[1] == q.prev[1]:
                q.v[0] *= 1.1
                q.v[2] *= 1.1
            f = float(q.fric)
            q.v[0] *= f
            q.v[2] *= f
            if q.hit:
                q.v[1] *= f
        else:
            raise KeyError(b)

    # ---- what sheds particles
    def tracking(s, ty, ticks, feet, w, h):
        s.emit16([(ty, feet, w, h)])
        if ticks > 1:
            s.emit.append([(ty, feet, w, h), ticks - 1])

    def emit16(s, e):
        ty, feet, w, h = e[0]
        for _ in range(16):
            x, y, z = [float(s.r.f() * F(2) - F(1)) for _ in range(3)]
            if x * x + y * y + z * z <= 1:
                s.add(ty, [feet[0] + w * (x / 4), feet[1] + h * (0.5 + y / 4), feet[2] + w * (z / 4)], [x, y + 0.2, z])

    def explosion(s, ty, blocks, parts, c, radius):
        s.add(ty, c, [1.0, 0.0, 0.0])
        s.blasts.append((c, F(radius), blocks, parts))

    def blasts_tick(s):
        l, s.blasts = s.blasts, []
        if not l or s.level:
            return
        total = sum(b[2] for b in l)
        r = s.r
        for _ in range(min(total, 512)):
            k = r.i(total)
            for c, radius, n, parts in l:
                if k < n:
                    break
                k -= n
            d = [float(r.f() * F(2) - F(1)) for _ in range(3)]
            m = math.sqrt(d[0] * d[0] + d[1] * d[1] + d[2] * d[2])
            d = [0.0] * 3 if m < w8(1e-5) else [x / m for x in d]
            far = F(LM.cbrtf(float(r.f()))) * radius
            o = [x * float(far) for x in d]
            if block(*at([c[i] + o[i] for i in range(3)])) != "air":
                continue
            v = F(0.5) / (far / radius + F(0.1)) * r.f() * r.f() + F(0.3)
            k = r.i(sum(p[3] for p in parts))
            for ty, sc, sp, w in parts:
                if k < w:
                    break
                k -= w
            v = float(v * F(sp))
            s.add(ty, [c[i] + o[i] * w8(sc) for i in range(3)], [x * v for x in d])

    def firework(s, l, p, v):
        if not l:
            for _ in range(s.r.i(3) + 2):
                x = s.r.gauss() * 0.05
                s.add(T["poof"], p, [x, 0.005, s.r.gauss() * 0.05])
            return
        tw = any(e["twinkle"] for e in l)
        s.pend.append(dict(p=p, v=v, l=l, life=0, end=len(l) * 2 - 1 + (15 if tw else 0), tw=tw))

    def starters_tick(s):
        for q in list(s.starters):
            if q["life"] == 0:
                s.r.f()
            if q["life"] % 2 == 0 and q["life"] // 2 < len(q["l"]):
                s.burst(q, q["l"][q["life"] // 2])
            q["life"] += 1
            if q["life"] > q["end"]:
                if q["tw"]:
                    s.r.f()
                s.starters.remove(q)

    def burst(s, q, e):
        r = s.r
        rgb = lambda c: [F(c >> k & 255) / F(255) for k in (16, 8, 0)]
        cols = e["colors"] or [0x1E1B1B]

        def one(v):
            c = cols[r.i(len(cols))]
            f = rgb(e["fade"][r.i(len(e["fade"]))]) if e["fade"] else None
            s.spark(q["p"], v, rgb(c), f, e["trail"], e["twinkle"])

        sh = e["shape"]
        if sh < 2:
            sp, n = ((0.25, 2), (0.5, 4))[sh]
            for y in range(-n, n + 1):
                for x in range(-n, n + 1):
                    inside = abs(y) != n and abs(x) != n
                    for z in (-n, n) if inside else range(-n, n + 1):
                        a = [float(k) + (r.d() - r.d()) * 0.5 for k in (x, y, z)]
                        m = math.sqrt(a[0] * a[0] + a[1] * a[1] + a[2] * a[2]) / sp + r.gauss() * 0.05
                        one([k / m for k in a])
        elif sh < 4:
            star = [(0.0, 1.0), (0.3455, 0.309), (0.9511, 0.309), (0.3795918367346939, -0.12653061224489795),
                    (0.6122448979591837, -0.8040816326530612), (0.0, -0.35918367346938773)]
            creeper = [(0.0, 0.2), (0.2, 0.2), (0.2, 0.6), (0.6, 0.6), (0.6, 0.2), (0.2, 0.2), (0.2, 0.0), (0.4, 0.0),
                       (0.4, -0.6), (0.2, -0.6), (0.2, -0.4), (0.0, -0.4)]
            pts, turn = (star, 0.34) if sh == 2 else (creeper, 0.034)
            one([pts[0][0] * 0.5, pts[0][1] * 0.5, 0.0])
            base = float(r.f() * PI32)
            for k in range(3):
                a = base + float(F(k) * PI32) * turn
                for (ox, oy), (tx, ty) in zip(pts, pts[1:]):
                    for t in (0.25, 0.5, 0.75, 1.0):
                        x = (ox + (tx - ox) * t) * 0.5
                        y = (oy + (ty - oy) * t) * 0.5
                        z = x * math.sin(a)
                        x *= math.cos(a)
                        one([-x, y, -z])
                        one([x, y, z])
        else:
            bx = r.gauss() * 0.05
            bz = r.gauss() * 0.05
            v = q["v"]
            for _ in range(70):
                x = v[0] * 0.5 + r.gauss() * 0.15 + bx
                z = v[2] * 0.5 + r.gauss() * 0.15 + bz
                one([x, v[1] * 0.5 + r.d() * 0.5, z])
        c = cols[0]
        s.create(T["flash"], q["p"], [0.0] * 3, dict(SIMPLE, color=rgb(c) + [F(c >> 24 & 255) / F(255)]))


# ---------------------------------------------------------------- comparing
FIELDS = "pos prev vel bb rng age life grav fric size rgba roll oroll w h spr uv type curve light flags".split()


def record(b):
    d = struct.unpack_from("<15d", b, 0)
    rng, age, life = struct.unpack_from("<Q2i", b, 120)
    f = struct.unpack_from("<11f", b, 136)
    spr, = struct.unpack_from("<I", b, 180)
    uv = struct.unpack_from("<4f", b, 184)
    ty, beh, curve, light, flags = struct.unpack_from("<4BH", b, 200)
    return dict(pos=d[0:3], prev=d[3:6], vel=d[6:9], bb=d[9:15], rng=rng, age=age, life=life, grav=f[0], fric=f[1],
                size=f[2], rgba=f[3:7], roll=f[7], oroll=f[8], w=f[9], h=f[10], spr=spr, uv=uv, type=ty,
                curve=curve, light=light, flags=flags & 0x77, glass=flags >> 13 & 1)


def mine(q):
    spr = 0xFFFFFFFF if q.spr is None else 0x20000000 | q.spr[1] if isinstance(q.spr, tuple) else q.spr
    t = lambda l: tuple(float(x) for x in l)
    return dict(pos=t(q.pos), prev=t(q.prev), vel=t(q.v), bb=t(q.bb), rng=q.rnd.s, age=q.age, life=q.life,
                grav=float(q.grav), fric=float(q.fric), size=float(q.size), rgba=t(q.c), roll=float(q.roll),
                oroll=float(q.oroll), w=float(q.w), h=float(q.h), spr=spr, uv=t(q.uv), type=q.ty, curve=q.curve,
                light=q.light, flags=q.fl & 0x77)


def bits(x):
    return struct.pack("<%dd" % len(x), *x) if isinstance(x, tuple) else struct.pack("<d", x) if isinstance(x, float) else x


def compare(data, off, e, where, out):
    n, = struct.unpack_from("<I", data, off)
    off += 4
    if n != len(e.live):
        out.append("%s: %d living, expected %d" % (where, n, len(e.live)))
        return off + n * 256, 0
    for i, q in enumerate(e.live):
        a, b = record(data[off:off + 256]), mine(q)
        off += 256
        for f in FIELDS:
            if bits(a[f]) != bits(b[f]):
                out.append("%s particle %d %s: %r, expected %r" % (where, i, f, a[f], b[f]))
                break
        if not isinstance(q.spr, tuple) and a["glass"] != (q.ty in TRANS):
            out.append("%s particle %d layer" % (where, i))
    return off, n


YAW, PITCH, PART = math.radians(37.5), math.radians(-20), F(0.3)
LOOK = np.array([-math.sin(YAW) * math.cos(PITCH), -math.sin(PITCH), math.cos(YAW) * math.cos(PITCH)])
RIGHT = np.array([-math.cos(YAW), 0, -math.sin(YAW)])
UP = np.cross(RIGHT, LOOK)
SPRITES, ATLAS = [], []


def turn(axis, a):
    c, s = math.cos(a), math.sin(a)
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]] if axis == "y" else [[1, 0, 0], [0, c, -s], [0, s, c]])


def quads(e, q):
    """What Horizon's render_slice makes of one particle: a list of quads, and whether it is translucent."""
    n, b, a = NAMES[q.ty][1], q.beh, PART
    if q.fl & HIDE or q.spr is None:
        return []
    if b == "spark" and q.twinkle and q.age >= q.life // 3 and (q.age + q.life) // 3 % 2:
        return []
    if b == "shriek" and q.delay > 0:
        return []
    age = F(q.age) + a
    t = age / F(q.life)
    cl = lambda x: max(F(0), min(F(1), x))
    size = [lambda: q.size, lambda: q.size * cl(t * F(32)), lambda: q.size * (F(1) - t * t * F(0.5)),
            lambda: q.size * (F(1) - t * t), lambda: q.size * (F(1) - (F(1) - t) * (F(1) - t)),
            lambda: q.size * (F(1) - age / (F(q.life) * F(1.5))), lambda: q.size * cl(t * F(0.75)),
            lambda: F(7.1) * tsin(float((age - F(1)) * F(0.25) * PI32))][q.curve]()
    c = list(q.c)
    if n == "flash":
        c[3] = F(0.6) - (age - F(1)) * F(0.25) * F(0.5)
    if b == "fly":
        c[3] = F(0.6) * cl((t - F(0.25)) / (F(1) - F(0.25))) if n == "vault_connection" else F(1)
    if b == "shriek":
        c[3] = F(1) - cl(t)
    if n == "dust_color_transition":
        k = age / (F(q.life) + F(1))
        c[:3] = [x + (y - x) * k for x, y in zip(*q.trans)]
    col = tuple(int(cl(x) * F(255)) for x in c)
    sky, blk = 240, 0
    if q.light == L_FULL:
        blk = 240
    elif q.light == L_15:
        blk = 240
    elif q.light == L_AGE:
        blk = int(cl(t) * F(240))
    elif q.light == L_AGE4:
        k = F(q.age) / F(q.life)
        k = (k * k) * (k * k)
        blk = int(cl(k) * F(240))
    elif q.light == L_FLY:
        sky, blk = 0, int(F(255) * fade(cl(t), 0.1, 0.3))
    if isinstance(q.spr, tuple):
        tex, uv = q.spr[1], q.uv
    else:
        x, y, w, h, fr = SPRITES[q.spr]
        x += e.now % fr * (w + 1)
        tex = 0x80000000
        uv = [(F(o) + F(k) * F(s)) / F(z) for o, k, s, z in zip((x, y) * 2, q.uv, (w, h) * 2, ATLAS * 2)]
    centre = [q.prev[i] + (q.pos[i] - q.prev[i]) * float(a) - e.cam[i] for i in range(3)]
    A, B = np.array([1.0, -1.0, 0.0]), np.array([1.0, 1.0, 0.0])
    if b == "shriek":
        rots = [turn("x", -math.pi / 3), turn("y", -math.pi) @ turn("x", math.pi / 3)]
    elif b == "vib":
        sway = turn("y", math.sin((age - 2 * math.pi) * 0.05) * 2)
        r = q.rot0 + (q.rot - q.rot0) * a
        p = q.pit0 + (q.pit - q.pit0) * a + math.pi / 2
        rots = [turn("y", r) @ turn("x", -p) @ sway, turn("y", r - math.pi) @ turn("x", p) @ sway]
    else:
        r = float(q.oroll + (q.roll - q.oroll) * a) if q.roll != 0 else 0.0
        s, k = math.sin(r), math.cos(r)
        d0, d1 = RIGHT * (k + s) - UP * (k - s), RIGHT * (k - s) + UP * (k + s)
        rots = [np.array([(d0 + d1) / 2, (d1 - d0) / 2, [0, 0, 0]]).T]
    return [(centre, tex, m @ A * float(size), col, m @ B * float(size), (sky, blk), [float(x) for x in uv]) for m in rots]


def compareq(data, off, e, where, out):
    want = [(quads(e, q), q.ty in TRANS) for q in e.live]
    first = [x for l, t in want if not t for x in l]
    want = first + [(x[0], x[1] | 0x40000000) + x[2:] for l, t in want if t for x in l]
    total, got = 0, []
    for cull in (False, True):
        a, b = struct.unpack_from("<2I", data, off)
        off += 8
        got = [struct.unpack_from("<3fI3f4B3f2B2x4f", data, off + 64 * i) for i in range(a + b)]
        off += 64 * (a + b)
        total += a + b
        if not cull:
            if (a, b) != (len(first), len(want) - len(first)):
                out.append("%s: %d + %d quads, expected %d + %d" % (where, a, b, len(first), len(want) - len(first)))
                continue
            every = got
        for i, (g, w) in enumerate(zip(got, want) if not cull else ()):
            near = lambda x, y: all(abs(p - q) <= 3e-6 * (1 + abs(q)) + 1e-6 * abs(q) for p, q in zip(x, y))
            ok = near(g[0:3], w[0]) and g[3] == w[1] and near(g[4:7], w[2]) and g[7:11] == w[3] and near(g[11:14], w[4])
            ok = ok and g[14:16] == w[5] and list(g[16:]) == w[6]
            if not ok:
                out.append("%s quad %d: %r, expected %r" % (where, i, g, w))
                break
    # with the view: the same quads in the same order, and none missing that can be seen
    it = iter(every)
    if not all(g in it for g in got):
        out.append("%s: other quads with the view" % where)
    seen = set(got)
    for g in every:
        if g not in seen:
            p = np.array(g[:3])
            for d in (g[4:7], g[11:14], [-x for x in g[4:7]], [-x for x in g[11:14]]):
                c = p + np.array(d)
                w = c @ LOOK
                if w > 0.05 and abs(c @ RIGHT) * 0.75 < w and abs(c @ UP) * 1.2 < w:
                    out.append("%s: a quad in view is missing" % where)
                    break
    CULLED[0] += len(every) - len(got)
    return off, total


CULLED = [0]
CENTRES = [(3.3, 2.2, 3.7), (-5.3, 1.7, -4.6), (12.4, 2.3, 12.6), (-12.4, 3.2, 12.6), (-5.3, 1.6, -4.6)]
VELS = [(0.0, 0.0, 0.0), (0.1, 0.2, -0.3), (-0.25, 0.0, 0.05), (0.02, -0.4, 0.0)]
NSCEN = len(CENTRES)
QTICKS = [k for k in range(1, 341) if (k <= 24 or k % 13 == 0) and k % 7 == 2]
TICKS = [k for k in range(1, 341) if k <= 24 or k % 13 == 0]


def randoms(data, off, e, where, out):
    for i, r in enumerate((e.r, e.lr, e.sr, e.seeds)):
        st, g, has = struct.unpack_from("<Q8xdQ", data, off + 32 * i)
        if st != r.s or bool(has) != (r.g is not None) or has and g != r.g:
            out.append("%s: random %d differs" % (where, i))


def scenario(args):
    ty, sc, off, sets, fixed = args
    data = np.memmap(DUMP, mode="r", dtype="u1")
    data = memoryview(data)
    k = ty * 10 + sc
    e = Engine([k + 1000, k + 2000, k + 3000, k + 4000], sets, fixed)
    c = CENTRES[sc]
    e.level = max(0, sc - 2)
    e.cam = [c[0], c[1] + 1, c[2] + 5]
    e.eye = [x + 1 for x in c] if sc & 1 else None
    e.feet, e.vy = [c[0] + 0.5, c[1] - 0.5, c[2] + 0.25], 0.125
    o = dict(color=[F(0.3), F(0.6), F(0.9), F(0.8)], scale=F(1.7 if sc & 1 else 0.6), to=[F(0.9), F(0.2), F(0.4)],
             tile=5, tint=0x80C040, layers=[7, 9], target=[c[0] + 2, c[1] + 3, c[2] - 1], ticks=25, water=2,
             impulse=F(1.5))
    for i, v in enumerate(VELS):
        p = [c[j] + (0.17, 0.11, -0.13)[j] * i for j in range(3)]
        if i < 2:
            e.add(ty, p, v, o, always=i == 1)
        else:
            e.create(ty, p, v, o)
    out, total, drawn = [], 0, 0
    for t in range(1, 341):
        e.tick()
        if t in TICKS:
            off, n = compare(data, off, e, "%s in place %d, tick %d" % (NAMES[ty][1], sc, t), out)
            total += n
            if t in QTICKS:
                e.now = (ty * NSCEN + sc) * 340 + t  # the pictures move with the ticks since the start
                off, n = compareq(data, off, e, "%s in place %d, tick %d" % (NAMES[ty][1], sc, t), out)
                drawn += n
            if out:
                break
    if not out:
        randoms(data, off, e, "%s in place %d" % (NAMES[ty][1], sc), out)
    return out[:3], total, drawn


FX = [dict(shape=0, trail=True, twinkle=False, colors=[0xFF8000, 0x3366FF, 0x20C040], fade=[0xFFFFFF, 0x801020]),
      dict(shape=1, trail=False, twinkle=True, colors=[0xE0E010], fade=[]),
      dict(shape=2, trail=False, twinkle=False, colors=[0x10E0E0, 0x123456], fade=[0x00FF00]),
      dict(shape=3, trail=True, twinkle=True, colors=[], fade=[]),
      dict(shape=4, trail=False, twinkle=False, colors=[0xE000E0, 0x223344], fade=[0xFFFF00, 0x0000FF])]


def extra(args):
    """Trackers, two explosions, then fireworks: number, place in the dump, ..."""
    k, off, sets, fixed = args
    data = memoryview(np.memmap(DUMP, mode="r", dtype="u1"))
    seed, step, last = ((9001, 1, 40), (9101, 3, 45))[k] if k < 2 else (9200 + 4 * (k - 2), 7, 70)
    e = Engine([seed + i for i in range(4)], sets, fixed)
    A, B = [3.3, 2.2, 3.7], [-5.3, 2.7, -4.6]
    e.cam = A
    if k == 0:
        e.tracking(T["crit"], 3, A, 0.6, 1.8)
        e.tracking(T["totem_of_undying"], 30, B, 0.6, 1.8)
    elif k == 1:
        e.explosion(T["explosion_emitter"], 100, [(T["poof"], 0.5, 1, 1), (T["smoke"], 1, 1, 1)], A, 4)
        e.explosion(T["explosion"], 500, [(T["flame"], 0.7, 1.5, 3), (T["cloud"], 1.1, 0.5, 2)], B, 6)
    else:
        e.firework(FX if k == 7 else FX[k - 2:k - 1] if k < 7 else [], A, [0.1, 0.3, -0.2])
    out, total, name = [], 0, ["trackers", "explosions"][k] if k < 2 else "firework %d" % (k - 2)
    for t in range(1, last + 1):
        e.tick()
        if t % step == 0:
            off, n = compare(data, off, e, "%s, tick %d" % (name, t), out)
            total += n
            if out:
                break
    if not out:
        randoms(data, off, e, name, out)
    return out[:3], total


def atlas(data):
    """The pictures and the lists of every type against the jar itself."""
    from PIL import Image
    w, h = struct.unpack_from("<2I", data, 0)
    px = np.frombuffer(data, "u1", w * h * 4, 8).reshape(h, w, 4)
    off = 8 + w * h * 4
    first = np.frombuffer(data, "<u2", len(NAMES) * 2, off).reshape(-1, 2)
    off += len(NAMES) * 4
    lst = np.frombuffer(data, "<u2", 1024, off)
    off += 2048
    spr = np.frombuffer(data, "<u2", 303 * 8, off).reshape(-1, 8)
    off += 303 * 16
    ATLAS[:] = [w, h]
    SPRITES[:] = [tuple(int(v) for v in r[:5]) for r in spr]
    sets = {i: [int(x) for x in lst[a:a + n]] for i, (a, n) in enumerate(first)}
    bad, seen = [], {}
    for jar in glob.glob(os.path.expanduser("~/Library/Application Support/minecraft/versions/*26.4.1*/*.jar")):
        z = zipfile.ZipFile(jar)
        if "assets/minecraft/particles/copper_fire_flame.json" in z.namelist():
            break
    names = set(z.namelist())
    used = np.zeros((h, w), int)
    for i, (_, n, _) in enumerate(NAMES):
        f = "assets/minecraft/particles/%s.json" % n
        want = json.loads(z.read(f)).get("textures", []) if f in names else []
        if len(want) != len(sets[i]):
            bad.append("%s has %d pictures, expected %d" % (n, len(sets[i]), len(want)))
        for a, t in zip(sets[i], want):
            if seen.setdefault(a, t) != t:
                bad.append("sprite %d is %s and %s" % (a, seen[a], t))
    for a, t in seen.items():
        im = np.asarray(Image.open(io.BytesIO(z.read("assets/minecraft/textures/particle/%s.png" % t.split(":")[1]))).convert("RGBA"))
        x, y, sw, sh, fr = (int(v) for v in spr[a][:5])
        ih, iw = im.shape[:2]
        n = ih // iw if ih % iw == 0 else 1
        if (sw, sh * n, fr) != (iw, ih, n):
            bad.append("%s: size %d %d %d" % (t, sw, sh, fr))
            continue
        for k in range(n):
            xx = x + k * (sw + 1)
            used[y:y + sh, xx:xx + sw] += 1
            if not np.array_equal(px[y:y + sh, xx:xx + sw], im[k * sh:(k + 1) * sh]):
                bad.append("%s: other texels" % t)
    if used.max() > 1:
        bad.append("pictures overlap")
    print("atlas %dx%d, %d pictures of %d types: %s" % (w, h, len(seen), sum(1 for s in sets.values() if s), bad[:5] or "same as in the jar"))
    return off, sets, len(bad)


def start(sprites, size):                           # of a worker
    SPRITES[:], ATLAS[:] = sprites, size


def main():
    data = open(DUMP, "rb").read()
    off, sets, bad = atlas(data)
    lo = int(sys.argv[1]) if len(sys.argv) > 1 else 0
    hi = int(sys.argv[2]) if len(sys.argv) > 2 else len(NAMES) - 1
    tiles = struct.unpack_from("<3I", data, len(data) - 12)
    fixed = {T[n]: [t] for n, t in zip(("item_slime", "item_snowball", "item_cobweb"), tiles)}
    jobs = []
    for ty in range(len(NAMES)):
        for sc in range(NSCEN):
            if lo <= ty <= hi:
                jobs.append((ty, sc, off, sets, fixed))
            for t in TICKS:
                n, = struct.unpack_from("<I", data, off)
                off += 4 + n * 256
                for _ in range(2 * (t in QTICKS)):
                    off += 8 + 64 * sum(struct.unpack_from("<2I", data, off))
            off += 128
    more = []
    for k in range(9):
        more.append((k, off, sets, fixed))
        for _ in range((40, 15)[k] if k < 2 else 10):
            n, = struct.unpack_from("<I", data, off)
            off += 4 + n * 256
        off += 128
    failed, total, drawn = set(), 0, 0
    with Pool(min(6, os.cpu_count()), start, (SPRITES, ATLAS)) as pool:
        for (ty, sc, *_), (out, n, m) in zip(jobs, pool.imap(scenario, jobs, 4)):
            total += n
            drawn += m
            if out:
                bad += 1
                if ty not in failed:
                    print("\n".join(out[:2]))
                failed.add(ty)
        for out, n in pool.imap(extra, more):
            total += n
            bad += bool(out)
            if out:
                print("\n".join(out[:2]))
    if off != len(data) - 12:
        bad += 1
        print("the dump is %d bytes too long" % (len(data) - 12 - off))
    print("%d scenarios, %d states and %d quads compared, %d failed" % (len(jobs) + len(more), total, drawn, bad))
    if not bad: os.truncate(DUMP, min(1 << 24, len(data)))      # test/emit_ref.py reads this much of it, then deletes it
    sys.exit(bad != 0)


if __name__ == "__main__":
    main()
