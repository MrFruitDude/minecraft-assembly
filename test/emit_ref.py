"""What the emitters of src/particle.s ought to make, written a second time from Horizon's sources.
  python3 test/emit_ref.py write        makes build/t_particle/cases.bin (worlds and calls) for test/t_emit.s
  python3 test/emit_ref.py              compares what t_emit left in build/t_particle/made.bin
"""
import math, os, random, re, struct, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CASES, MADE = ROOT + "/build/t_particle/cases.bin", ROOT + "/build/t_particle/made.bin"
OPS = re.findall(r"^OP (\w+)$", open(ROOT + "/test/t_emit.s").read(), re.M)
WORLD = 64 * 128 * 64
I64 = lambda v: v & (1 << 64) - 1


class Pack:
    def __init__(s):
        s.b = b = open(ROOT + "/build/pack/26.4.1.pack", "rb").read()
        s.sec = [struct.unpack_from("<2Q", b, 16 + 16 * i) for i in range(32)]
        s.blocks, s.by, s.of = [], {}, {}
        pr = s.sec[3][0]
        for i in range(s.sec[2][1] // 64):
            o = s.sec[2][0] + 64 * i
            name, first, count, default, p0 = struct.unpack_from("<5I", b, o)
            n, = struct.unpack_from("<H", b, o + 20)
            props = {}
            for k in range(p0, p0 + n):
                pn, nv, stride, v0 = struct.unpack_from("<I2HI", b, pr + 16 * k)
                props[s.str(pn)] = (stride, [s.str(struct.unpack_from("<I", b, s.sec[4][0] + 4 * (v0 + j))[0]) for j in range(nv)])
            nm = s.str(name).replace("minecraft:", "")
            d = dict(id=i, name=nm, first=first, count=count, default=default, props=props,
                     ignite=struct.unpack_from("<H", b, o + 52)[0], cls=s.str(struct.unpack_from("<I", b, o + 24)[0]))
            s.blocks.append(d)
            s.by[nm] = d
            for k in range(first, first + count):
                s.of[k] = d
        s.tags = {}                                 # of blocks: name -> block ids
        for i in range(s.sec[9][1] // 16):
            reg, name, first, count = struct.unpack_from("<4I", b, s.sec[9][0] + 16 * i)
            if reg == 0:
                s.tags[s.str(name)[10:]] = set(struct.unpack_from("<%dI" % count, b, s.sec[10][0] + 4 * first))
        s.recs = {}
        s.items = [s.str(struct.unpack_from("<I", b, s.sec[7][0] + 64 * i)[0]).replace("minecraft:", "") for i in range(s.sec[7][1] // 64)]
        s.itemblock = [struct.unpack_from("<H", b, s.sec[7][0] + 64 * i + 4)[0] - 1 for i in range(s.sec[7][1] // 64)]

    def str(s, o):
        a = s.sec[0][0] + o
        return s.b[a:s.b.index(b"\0", a)].decode()

    def state(s, name, **kw):
        """name or name[a=b,c=d]"""
        m = re.fullmatch(r"(\w+)(?:\[(.*)\])?", name)
        d = s.by[m[1]]
        kw = dict(x.split("=") for x in m[2].split(",")) if m[2] else kw
        st = d["default"]
        have = s.props(st)
        for k, v in kw.items():
            stride, vals = d["props"][k]
            st += (vals.index(str(v)) - vals.index(have[k])) * stride
        return st

    def props(s, st):
        d = s.of[st]
        r = st - d["first"]
        return {k: v[r // stride % len(v)] for k, (stride, v) in d["props"].items()}

    def rec(s, st):
        if st in s.recs:
            return s.recs[st]
        o = s.sec[1][0] + 48 * st
        f, = struct.unpack_from("<I", s.b, o + 4)
        coll, outl, light, damp, fluid, level, sturdy, push, rend = struct.unpack_from("<2H7B", s.b, o + 28)
        d = s.of[st]
        r = s.recs[st] = dict(
            flags=f, coll=coll, outl=outl, light=light, fluid=fluid, level=level, sturdy=sturdy, render=rend,
            name=d["name"], id=d["id"], props=s.props(st), full=f & 2, solid=f & 8, air=f & 2048, ignite=d["ignite"])
        return r

    def names(s, reg):
        """of a registry kept in section 22 and 23"""
        for i in range(s.sec[22][1] // 16):
            name, first, count = struct.unpack_from("<3I", s.b, s.sec[22][0] + 16 * i)
            if s.str(name) == "minecraft:" + reg:
                return [s.str(struct.unpack_from("<I", s.b, s.sec[23][0] + 4 * (first + k))[0])[10:] for k in range(count)]
        raise KeyError(reg)

    def shape(s, i):
        a, n = struct.unpack_from("<2I", s.b, s.sec[5][0] + 8 * i)
        return [struct.unpack_from("<6d", s.b, s.sec[6][0] + 48 * (a + k)) for k in range(n)]


class World:
    def __init__(s):
        s.c = [0] * WORLD

    @staticmethod
    def at(x, y, z):
        return ((y + 64) * 64 + z + 32) * 64 + x + 32 if -32 <= x < 32 and -64 <= y < 64 and -32 <= z < 32 else -1

    def get(s, x, y, z):
        i = s.at(x, y, z)
        return 0 if i < 0 else s.c[i]

    def set(s, x, y, z, st):
        i = s.at(x, y, z)
        assert i >= 0, (x, y, z)
        s.c[i] = st

    def fill(s, a, b, st):
        for y in range(a[1], b[1] + 1):
            for z in range(a[2], b[2] + 1):
                for x in range(a[0], b[0] + 1):
                    s.set(x, y, z, st)

    def height(s, x, z):
        for y in range(63, -65, -1):
            if s.get(x, y, z):
                return y + 1
        return -64


class B(bytes):
    """a pointer argument to these bytes"""


LV, PA = object(), object()                         # pointer arguments: the level, the PA of the test
np32 = lambda v: struct.unpack("<f", struct.pack("<f", v))[0]
f32 = lambda v: struct.pack("<f", v) + b"\0\0\0\0"  # an argument in an s register
DIRS = [(0, -1, 0), (0, 1, 0), (0, 0, -1), (0, 0, 1), (-1, 0, 0), (1, 0, 0)]
Z = (0.0, 0.0, 0.0)
K, R, F, SIMPLE = None, None, None, None            # the Pack, particle_ref, f32, its default options


class Cases:
    """Collects the calls for t_emit. Of the group that is being compared it also keeps the reader's place."""
    def __init__(s):
        s.recs, s.worlds, s.data, s.off = [], [], None, 0

    def call(s, op, *x, d=(), out=False):
        kind, blob, xs = 0, b"", []
        for i, a in enumerate(x):
            if isinstance(a, B):
                kind |= 1 << 2 * i
                xs.append(len(blob))
                blob += a + b"\0" * (-len(a) % 8)
            elif a is LV or a is PA:
                kind |= (2 if a is LV else 3) << 2 * i
                xs.append(0)
            else:
                xs.append(int(a))
        assert len(blob) <= 376, op
        kind |= out << 23
        d = [v if isinstance(v, bytes) else struct.pack("<d", v) for v in d]
        r = struct.pack("<2I", OPS.index(op), kind) + b"".join(struct.pack("<Q", I64(v)) for v in xs + [0] * (8 - len(xs)))
        s.recs.append((r + b"".join(d + [b"\0" * 8] * (8 - len(d))) + blob).ljust(512, b"\0"))
        if s.data is None:
            return None, None
        v, = struct.unpack_from("<Q", s.data, s.off)
        s.off += 8
        b = None
        if out:
            b = bytes(s.data[s.off:s.off + 376])
            s.off += 376
        return v, b


def skip(data, off, rec):
    """behind what the call `rec` has written"""
    op, kind = struct.unpack_from("<2I", rec)
    n = OPS[op]
    if n == "_dump":
        k, = struct.unpack_from("<I", data, off)
        off += 4 + 256 * k + 128
        return off + 4 + 48 * struct.unpack_from("<I", data, off)[0]
    if n == "_tiles":
        off += 4 * len(K.of)
    if n == "_items":
        off += 20 * len(K.items)
    return off + 8 + 376 * (kind >> 23 & 1)


class T:
    """One group of calls. `on`: carry them out in the model too and compare."""
    def __init__(s, c, on, look):
        s.c, s.on, s.look, s.out, s.n, s.nsnd, s.made = c, on, look, [], 0, 0, set()
        s.w, s.e, s.snd = World(), None, []
        s.params()

    # ---- the setting
    def world(s, w=None):
        s.w = w or World()
        s.c.worlds = s.c.worlds or [None]           # the first is the empty one
        if w:
            s.c.worlds.append(w)
        s.c.call("_load", len(s.c.worlds) - 1 if w else 0)
        s.tops = {}

    def params(s, rain=1000, biome=None, faces=0, dark=0, flags=0, marker=None, level=0, time=0, light=0xF0):
        s.p = dict(rain=rain, biome=biome, faces=faces, dark=dark, flags=flags, marker=marker, level=level, time=time, light=light)

    def setting(s, **kw):
        s.params(**kw)
        p = s.p
        b = -1 if p["biome"] is None else K.biomes.index(p["biome"])
        s.c.call("_params", p["rain"], b & 0xFFFFFFFF | p["light"] << 32, p["faces"], p["dark"], p["flags"],
                 K.by[p["marker"]]["id"] + 1 if p["marker"] else 0, p["level"], p["time"])

    def seed(s, k, cam=(0.0, 0.0, 0.0), level=0):
        s.c.call("_seed", k, d=cam)
        s.c.call("_pt_level", level)
        if s.on:
            s.e = e = R.Engine([k, k + 1, k + 2, k + 3], s.look["sets"], s.look["fixed"])
            e.cam, e.level = list(cam), level
            s.lr, s.r = e.lr, e.r
            R.block = lambda x, y, z: s.plain(x, y, z)
            R.collide = s.collide

    def set(s, x, y, z, st):
        if isinstance(st, str):
            st = K.state(st)
        s.w.set(x, y, z, st)
        s.c.call("_lvl_set", LV, x, y, z, st, 0)
        s.tops = {}

    def dump(s, where, tick=True):
        if tick:
            s.c.call("_pt_tick", LV)
            if s.on:
                s.e.tick()
        n = len(s.c.recs)
        s.c.call("_dump") if not s.on else s.c.recs.append(None)
        if not s.on:
            return
        c, e = s.c, s.e
        s.made |= {q.ty for q in e.live}
        c.off, k = R.compare(c.data, c.off, e, where, s.out)
        s.n += k
        R.randoms(c.data, c.off, e, where, s.out)
        c.off += 128
        k, = struct.unpack_from("<I", c.data, c.off)
        c.off += 4
        got = []
        for i in range(k):
            a = struct.unpack_from("<2i3d2f", c.data, c.off + 48 * i)
            got.append((a[0],) + a[2:])
        c.off += 48 * k
        want = [(K.sounds.index(n),) + tuple(p) + (float(F(v)), float(F(h))) for n, p, v, h in s.snd]
        if got != want:
            i = next((i for i, (a, b) in enumerate(zip(got, want)) if a != b), min(len(got), len(want)))
            g = got[i:i + 1] and (K.sounds[got[i][0]],) + got[i][1:]
            s.out.append("%s: sound %d of %d is %r, expected %d with %r" % (where, i, k, g, len(want), s.snd[i:i + 1]))
        s.nsnd += k
        s.snd = []

    # ---- looks at the world
    def st(s, p):
        return K.rec(s.w.get(*p))

    def plain(s, x, y, z):
        r = s.st((x, y, z))
        return "air" if r["air"] else ("", "water", "lava")[r["fluid"]] or "stone"

    def collide(s, bb, d):
        for x in range(math.floor(min(bb[0], bb[0] + d[0])) - 1, math.floor(max(bb[3], bb[3] + d[0])) + 2):
            for y in range(math.floor(min(bb[1], bb[1] + d[1])) - 1, math.floor(max(bb[4], bb[4] + d[1])) + 2):
                for z in range(math.floor(min(bb[2], bb[2] + d[2])) - 1, math.floor(max(bb[5], bb[5] + d[2])) + 2):
                    if K.rec(s.w.get(x, y, z))["coll"]:
                        raise AssertionError("something moves against a block here; test/particle_ref.py tests that")
        return d

    def tag(s, p, t):
        return s.st(p)["id"] in K.tags[t]

    def surface(s, x, z):                           # the block below WORLD_SURFACE
        if (x, z) not in s.tops:
            s.tops[x, z] = next((y for y in range(63, -65, -1) if not s.st((x, y, z))["air"]), -65)
        return s.tops[x, z]

    # ---- the engine
    def add(s, ty, p, v=Z, over=False, always=False, **o):
        s.e.add(R.T[ty], list(p), list(v), dict(SIMPLE, **o) if o else SIMPLE, over, always)

    def sound(s, name, p, vol, pitch):
        s.snd.append((name, p, vol, pitch))

    def tint(s, st, x, y, z):
        """BlockColors by name, with the colours that stand for places in test/t_emit.s"""
        r = K.rec(st)
        n, pr = r["name"], r["props"]
        t = {"large_fern": 1, "tall_grass": 1, "fern": 1, "short_grass": 1, "potted_fern": 1, "bush": 1, "sugar_cane": 1,
             "oak_leaves": 2, "jungle_leaves": 2, "acacia_leaves": 2, "dark_oak_leaves": 2, "mangrove_leaves": 2, "vine": 2,
             "water_cauldron": 3, "birch_leaves": 4, "spruce_leaves": 5, "leaf_litter": 6, "attached_melon_stem": 7,
             "attached_pumpkin_stem": 7, "lily_pad": 8}.get(n, 0)
        if n == "redstone_wire":
            t = 16 + int(pr["power"])
        if n in ("melon_stem", "pumpkin_stem"):
            t = 32 + int(pr["age"])
        return bctint(x, y, z, t) if t else 0xFFFFFF

    def blockopts(s, st, x, y, z):
        return dict(tile=s.look["tiles"][st] & 0x1FFFFFFF, tint=s.tint(st, x, y, z))

    def itemopts(s, item):
        return dict(layers=s.look["items"][K.items.index(item)])


bctint = lambda x, y, z, t: (0x4321 * (t + 1) + x * 0x305 + y * 0x1011 + z * 0x70103) & 0xFFFFFF
add3 = lambda a, b: tuple(x + y for x, y in zip(a, b))
mid = lambda p: tuple(c + 0.5 for c in p)
cosT = lambda a: F(R.SINE[int(abs(a) * 10430.378350470453 + 16384.0 + 0.5) & 65535])
rgbF = lambda c: [F(c >> k & 255) / F(255) for k in (16, 8, 0)]


def offset(st, x, z):
    """BlockState.getOffset: x and z"""
    r = K.rec(st)
    if not r["flags"] & 16384:
        return 0.0, 0.0
    i32 = lambda v: (v + (1 << 31) & 0xFFFFFFFF) - (1 << 31)
    i64 = lambda v: (v + (1 << 63) & (1 << 64) - 1) - (1 << 63)
    l = i32(x * 3129871) ^ i64(z * 116129781)
    l = i64(i64(l * l) * 42317861 + l * 11) >> 16
    h = 0.125 if r["name"] in ("pointed_dripstone", "icicle", "sulfur_spike") else 0.25
    f = lambda k: max(-h, min(h, (float(F(l >> k & 15) / F(15)) - 0.5) * 0.5))
    return f(0), f(8)


def outline(st, x, z):
    r = K.rec(st)
    b = K.shape(r["outl"])
    if r["flags"] & 32768:
        ox, oz = offset(st, x, z)
        b = [(a[0] + ox, a[1], a[2] + oz, a[3] + ox, a[4], a[5] + oz) for a in b]
    return b


# ---------------------------------------------------------------- pieces of blocks
NOCRUMB = ("barrier", "structure_void")


def terrain(s, p, v, tile, tint, mined=False):
    """Particle::terrain(ParticleEngine.random), past the limiter"""
    q = R.make_moving(s.r, R.T["block"], list(p), list(v))
    q.spr = ("tile", tile)
    q.rgb(*[F(0.6) * F(tint >> k & 255) / F(255) for k in (16, 8, 0)])
    R.crumb(s.r, q)
    if mined:
        q.power(0.2)
        q.scale(0.6)
    q.rnd = R.Rnd(0)
    s.e.pend.append(q)


def brk(s, st, x, y, z):
    r = K.rec(st)
    if r["name"] in NOCRUMB:
        return
    o = s.blockopts(st, x, y, z)
    for b in outline(st, x, z):
        w = [min(b[i + 3] - b[i], 1.0) for i in range(3)]
        n = [max(math.ceil(k / 0.25), 2) for k in w]
        for i in range(n[0]):
            for j in range(n[1]):
                for k in range(n[2]):
                    rel = [(c + 0.5) / m for c, m in zip((i, j, k), n)]
                    terrain(s, [c + (a * d + e) for c, a, d, e in zip((x, y, z), rel, w, b)], [a - 0.5 for a in rel], **o)


def crack(s, st, x, y, z, face):
    r = K.rec(st)
    bs = outline(st, x, z)
    if r["name"] in NOCRUMB or r["render"] == 1 or not bs:
        return
    b = [min(a[i] for a in bs) for i in range(3)] + [max(a[i] for a in bs) for i in range(3, 6)]
    w2, w1 = R.w8(0.2), R.w8(0.1)
    p = [c + s.r.d() * (b[i + 3] - b[i] - w2) + w1 + b[i] for i, c in enumerate((x, y, z))]
    for i, c in enumerate((x, y, z)):
        if DIRS[face][i] < 0:
            p[i] = c + b[i] - w1
        elif DIRS[face][i] > 0:
            p[i] = c + b[i + 3] + w1
    terrain(s, p, Z, mined=True, **s.blockopts(st, x, y, z))


# ---------------------------------------------------------------- level events
def shapetop(s, p):
    r = s.st(p)
    return 1.0 if r["air"] else max([0.0] + [b[4] for b in K.shape(r["outl"])])


def spawn(s, at, count, xz, h, floating):
    for _ in range(max(count, 0)):
        v = [s.lr.gauss() * 0.02 for _ in range(3)]
        x = at[0] + (0.5 - xz) + s.lr.d() * xz * 2.0
        y = at[1] + s.lr.d() * h
        z = at[2] + (0.5 - xz) + s.lr.d() * xz * 2.0
        if floating or not s.st((math.floor(x), math.floor(y) - 1, math.floor(z)))["air"]:
            s.add("happy_villager", (x, y, z), v)


between = lambda r, a, b: r.d() * (b - a) + a


def on_faces(s, p, lo, hi, ty):
    l = []
    for f in DIRS:
        for _ in range(s.lr.i(hi - lo + 1) + lo):
            sp = [between(s.lr, -0.5, 0.5) for _ in range(3)]
            at, v = [0.0] * 3, [0.0] * 3
            for i in range(3):
                c = p[i] + 0.5
                if f[i]:
                    at[i] = c + f[i] * 0.55
                else:
                    at[i], v[i] = c + between(s.lr, -0.5, 0.5), sp[i]
            l.append((at, v))
    for at, v in l:
        s.add(ty, at, v)


def along(s, axis, p, lo, hi, ty):
    l = []
    for _ in range(s.lr.i(hi - lo + 1) + lo):
        at = [p[i] + 0.5 + between(s.lr, -1.0, 1.0) * (0.5 if i == axis else 0.125) for i in range(3)]
        l.append((at, [between(s.lr, -1.0, 1.0) if i == axis else 0.0 for i in range(3)]))
    for at, v in l:
        s.add(ty, at, v)


def root_fluid(s, p):
    """the block above the root of the stalactite whose tip is at p, or None"""
    for k in range(1, 11):
        q = (p[0], p[1] + k, p[2])
        r = s.st(q)
        if r["name"] != s.st(p)["name"]:
            return s.st((q[0], q[1] + 1, q[2]))
        if r["props"]["vertical_direction"] != "down":
            return None
    return None


def drip_start(st, p):
    ox, oz = offset(st, p[0], p[2])
    return p[0] + 0.5 + ox, p[1] + 0.3125 - 0.0625, p[2] + 0.5 + oz


TWO = {1015, 1016, 1017, 1020, 1022, 1024, 1025, 1026, 1027, 1040, 1041, 1048, 1058}
ONE = {1032, 1039, 1045, 1046, 1047, 1052, 1053, 1054, 1055, 1056, 1057, 3001}


def level_event(s, ev, p, data):
    x, y, z = p
    lr, r = s.lr, s.r
    c = mid(p)
    here = s.w.get(x, y, z)
    H = K.rec(here)
    g3 = lambda rr, k: [rr.gauss() * k for _ in range(3)]
    if ev in TWO or ev in (1501, 1502, 3012, 3013, 3014, 3019, 3020, 3021):
        lr.f(), lr.f()
    if ev in ONE:
        lr.f()
    if ev in (2001, 2014, 3008):
        brk(s, data if data in K.of else 0, x, y, z)
    elif ev in (2019, 2020):
        if not H["air"]:
            crack(s, here, x, y, z, max(0, min(5, data)))
    elif ev == 1500:
        level = min(int(H["props"]["level"]), 7) if H["name"] == "composter" else 0
        h = float(max(2, min(16, 1 + 2 * level))) / 16.0 + 0.03125
        for _ in range(10):
            v = g3(r, 0.02)
            a = x + 0.1875 + 0.625 * float(r.f())
            b = y + h + float(r.f()) * (1.0 - h)
            s.add("composter", (a, b, z + 0.1875 + 0.625 * float(r.f())), v)
    elif ev in (1501, 2009):
        for _ in range(8):
            a = x + lr.d()
            s.add("large_smoke" if ev == 1501 else "cloud", (a, y + 1.2, z + lr.d()))
    elif ev == 1502:
        for _ in range(5):
            s.add("smoke", [k + lr.d() * 0.6 + 0.2 for k in p])
    elif ev == 1503:
        for _ in range(16):
            a = x + (5.0 + lr.d() * 6.0) / 16.0
            s.add("smoke", (a, y + 0.8125, z + (5.0 + lr.d() * 6.0) / 16.0))
    elif ev == 1504:
        if H["props"].get("vertical_direction") != "down":
            return
        a = root_fluid(s, p)
        if a is None:
            return
        hot = s.p["level"] & 4
        f = 1 if a["name"] == "mud" and not hot else a["fluid"]
        lava = f == 2 or f == 0 and hot
        s.add("dripping_dripstone_lava" if lava else "dripping_dripstone_water", drip_start(here, p))
    elif ev == 1505:
        n = H["name"]
        if n in SPREADERS:
            spawn(s, (x, y + 1, z), data * 3, 3.0, 1.0, False)
        elif n == "water":
            spawn(s, p, data * 3, 3.0, 1.0, False)
        elif n in GROWERS:
            at = (x, y - 1, z) if n in ("rooted_dirt", "mangrove_leaves") else p
            spawn(s, at, data, 0.5, shapetop(s, at), True)
    elif ev in (2011, 2012):
        spawn(s, p, data, 0.5, shapetop(s, p), True)
    elif ev in (2000, 2010):
        f = DIRS[abs(math.fmod(data, 6)).__int__()]
        for _ in range(10):
            pw = lr.d() * 0.2 + 0.01
            at = [k + a * 0.6 + 0.5 + a * 0.01 + (lr.d() - 0.5) * b * 0.5 for k, a, b in zip(p, f, (f[2], f[1], f[0]))]
            s.add("smoke" if ev == 2000 else "white_smoke", at, [a * pw + lr.gauss() * 0.01 for a in f])
    elif ev in (2002, 2007):
        at = (x + 0.5, float(y), z + 0.5)
        l = []
        for _ in range(8):
            a = lr.gauss() * 0.15
            b = lr.d() * 0.2
            l.append((a, b, lr.gauss() * 0.15))
        for v in l:
            s.add("item", at, v, **s.itemopts("splash_potion"))
        col = rgbF(data)
        for _ in range(100):
            dist = lr.d() * 4.0
            an = lr.d() * math.pi * 2.0
            v = (math.cos(an) * dist, 0.01 + lr.d() * 0.5, math.sin(an) * dist)
            b = F(0.75) + lr.f() * F(0.25)
            s.add("effect" if ev == 2002 else "instant_effect", (at[0] + v[0] * 0.1, at[1] + 0.3, at[2] + v[2] * 0.1), v,
                  color=[k * b for k in col] + [F(1)], scale=F(dist))
    elif ev == 2003:
        a, b, d = x + 0.5, float(y), z + 0.5
        for _ in range(8):
            vx = r.gauss() * 0.15
            vy = r.d() * 0.2
            s.add("item", (a, b, d), (vx, vy, r.gauss() * 0.15), **s.itemopts("ender_eye"))
        an = 0.0
        while an < math.pi * 2.0:
            co, si = math.cos(an), math.sin(an)
            for k in (-5.0, -7.0):
                s.add("portal", (a + co * 5.0, b - 0.4, d + si * 5.0), (co * k, 0.0, si * k))
            an += math.pi / 20.0
    elif ev in (2004, 3011, 3012, 3021):
        fl = "soul_fire_flame" if ev != 2004 and data == 1 else "flame"
        for _ in range(20):
            at = [k + 0.5 + (lr.d() - 0.5) * 2.0 for k in p]
            s.add("smoke", at)
            s.add(fl, at)
    elif ev == 2006:
        for _ in range(200):
            dist = lr.f() * F(4)
            an = float(lr.f() * R.TAU32)
            vx = float(cosT(an) * dist)
            vy = 0.01 + lr.d() * 0.5
            vz = float(R.tsin(an) * dist)
            s.add("dragon_breath", (x + vx * 0.1, y + 0.3, z + vz * 0.1), (vx, vy, vz), scale=dist)
    elif ev == 2008:
        s.add("explosion", c)
    elif ev == 2013:
        o = s.blockopts(here, x, y, z)
        a, b, d = x + 0.5, y + 1.0, z + 0.5
        i = 0
        while F(i) < F(data) / F(3):
            px = a + r.gauss() / 2.0
            pz = d + r.gauss() / 2.0
            s.add("dust_pillar", (px, b, pz), g3(r, R.w8(0.2)), **o)
            i += 1
        i = 0
        while F(i) < F(data) / F(1.5):
            px = a + 3.5 * math.cos(float(i)) + r.gauss() / 2.0
            pz = d + 3.5 * math.sin(float(i)) + r.gauss() / 2.0
            s.add("dust_pillar", (px, b, pz), g3(r, R.w8(0.05)), **o)
            i += 1
    elif ev in (2015, 2016, 2017, 2018):
        rad = {2015: (16, 8, 16), 2016: (8, 8, 8)}.get(ev, (127, 127, 127))
        to = [k + (data >> h & 255) - q for k, h, q in zip(p, (16, 8, 0), rad)]
        W, Hh = R.w8(0.6), R.w8(2.9)
        for _ in range(128):
            t = lr.d()
            v = [float((lr.f() - F(0.5)) * F(0.2)) for _ in range(3)]
            q = [float(b) + t * (float(a) - float(b)) for a, b in zip(p, to)]
            if ev == 2018:
                at = (q[0] + (lr.d() - 0.5) * W * 2.0, q[1] + lr.d() * Hh, q[2] + (lr.d() - 0.5) * W * 2.0)
                if s.e.level == 2 or s.e.level == 1 and lr.i(3) == 0:
                    continue
            else:
                at = (q[0] + (lr.d() - 0.5) + 0.5, q[1] + lr.d() - 0.5, q[2] + (lr.d() - 0.5) + 0.5)
            s.add("portal", at, v)
    elif ev == 3000:
        s.add("explosion_emitter", c, over=True, always=True)
        lr.f(), lr.f()
    elif ev == 3002 and 0 <= data < 3:
        along(s, data, p, 10, 19, "electric_spark")
    elif ev in (3002, 3003, 3004, 3005):
        on_faces(s, p, 3, 5, {3002: "electric_spark", 3003: "wax_on", 3004: "wax_off", 3005: "scrape"}[ev])
    elif ev == 3009:
        on_faces(s, p, 3, 6, "egg_crack")
    elif ev == 3006:
        n = data >> 6
        if n > 0:
            if r.f() < F(0.3) + F(n) * F(0.1):
                r.f(), r.f()
            m = data & 63
            for i, f in enumerate(DIRS):
                if m and not m >> i & 1:
                    continue
                roll = R.PI32 if i == (0 if not m else 1) else F(0)
                k = (0.65 if f[1] else 0.57) if not m else 0.35
                for _ in range(r.i(n + 1)):
                    at = [q + (a * k if a else r.d() - 0.5) for q, a in zip(c, f)]
                    sp = [(r.d() * 2.0 - 1.0) * R.w8(0.005) for _ in range(3)]
                    s.add("sculk_charge", at, [0.0 if a else q for q, a in zip(sp, f)], scale=roll)
        else:
            k, sp = (40, F(0.45)) if H["full"] else (20, F(0.25))
            for _ in range(k):
                v = [F(2) * r.f() - F(1) for _ in range(3)]
                s.add("sculk_charge_pop", [q + float(a * sp) for q, a in zip(c, v)], [float(a * F(0.07)) for a in v])
    elif ev == 3007:
        for i in range(10):
            s.add("shriek", c, scale=F(i * 5))
        if H["props"].get("waterlogged") != "true":
            r.f()
    elif ev in (3013, 3019, 3020):
        n = 30 + (min(data, 10) if ev != 3020 else 0) * 5
        for _ in range(n):
            a = float(F(2) * lr.f() - F(1)) * 0.65
            b = float(F(2) * lr.f() - F(1)) * 0.65
            s.add("trial_spawner_detection" + ("" if ev == 3013 else "_ominous"),
                  (x + 0.5 + a, y + 0.1 + float(lr.f()) * 0.8, z + 0.5 + b))
        for _ in range(20 * (ev == 3020)):
            at = [k + 0.5 + (lr.d() - 0.5) * 2.0 for k in p]
            v = g3(lr, 0.02)
            s.add("trial_omen", at, v)
            s.add("soul_fire_flame", at, v)
    elif ev in (3014, 3017):
        for _ in range(20):
            at = [k + 0.4 + lr.d() * 0.2 for k in p]
            v = g3(lr, 0.02)
            s.add("small_flame", at, (v[0], v[1], v[2] * 0.25))
            s.add("smoke", at, v)
    elif ev == 3016:
        for _ in range(20):
            a = [between(lr, 0.4, 0.6) for _ in range(3)]
            s.add("soul_fire_flame" if data else "small_flame", add3(p, a), g3(lr, 0.02))
        lr.f(), lr.f()
    elif ev == 3018:
        for _ in range(10):
            v = g3(lr, 0.02)
            s.add("poof", [k + lr.d() for k in p], v)
        lr.f(), lr.f()


SPREADERS = "grass_block crimson_nylium warped_nylium netherrack moss_block pale_moss_block".split()
GROWERS = ("wheat carrots potatoes beetroots oak_sapling cherry_sapling bamboo bamboo_sapling sweet_berry_bush cave_vines "
           "cave_vines_plant kelp kelp_plant rooted_dirt mangrove_leaves mangrove_propagule melon_stem pumpkin_stem sunflower "
           "rose_bush short_grass fern bush sea_pickle glow_lichen seagrass big_dripleaf small_dripleaf cocoa azalea "
           "flowering_azalea pitcher_crop torchflower_crop weeping_vines twisting_vines crimson_fungus brown_mushroom "
           "firefly_bush pink_petals wildflowers pale_hanging_moss short_dry_grass").split()


# ---------------------------------------------------------------- packets
def varint(v):
    v &= 0xFFFFFFFF
    b = b""
    while v > 127:
        b += bytes([v & 127 | 128])
        v >>= 7
    return b + bytes([v])


BLOCKY = ("block", "block_marker", "falling_dust", "dust_pillar", "block_crumble")
ii = lambda *a: struct.pack(">%di" % len(a), *a)
ff = lambda *a: struct.pack(">%df" % len(a), *a)
dd = lambda *a: struct.pack(">%dd" % len(a), *a)
argb = lambda c: rgbF(c) + [F(c >> 24 & 255) / F(255)]
s32 = lambda v: v - (1 << 32) if v >> 31 else v


def particle(s, rnd, name, at):
    """a particle's options at random: its bytes in a packet, and what it is made with (None: not to be drawn)"""
    c, c2 = rnd.getrandbits(32), rnd.getrandbits(32)
    fl = np32(rnd.choice((0.001, 0.5, 1.7, 3.9, 9.0, rnd.uniform(0, 4))))
    dust = lambda v: F(max(0.01, min(4.0, v)))
    if name in BLOCKY:
        st = rnd.choice(s.some)
        return varint(st), lambda: s.blockopts(st, *map(math.floor, at))
    if name in ("entity_effect", "tinted_leaves", "flash"):
        return ii(s32(c)), lambda: dict(color=argb(c))
    if name == "dust":
        return ii(s32(c)) + ff(fl), lambda: dict(color=rgbF(c) + [F(1)], scale=dust(F(fl)))
    if name == "dust_color_transition":
        return ii(s32(c), s32(c2)) + ff(fl), lambda: dict(color=rgbF(c) + [F(1)], to=rgbF(c2), scale=dust(F(fl)))
    if name in ("effect", "instant_effect"):
        return ii(s32(c)) + ff(fl), lambda: dict(color=rgbF(c) + [F(1)], scale=F(fl))
    if name in ("dragon_breath", "sculk_charge", "bubble_column_up", "current_down"):
        return ff(fl), lambda: dict(scale=F(fl))
    if name == "shriek":
        n = rnd.randrange(0, 300)
        return varint(n), lambda: dict(scale=F(n))
    if name == "trail":
        t, n = [k + rnd.uniform(-4, 4) for k in at], rnd.randrange(1, 60)
        return dd(*t) + ii(s32(c)) + varint(n), lambda: dict(target=t, color=rgbF(c) + [F(1)], ticks=n)
    if name == "item":
        it = rnd.choice(K.items[1:])
        return varint(K.items.index(it)) + varint(1) + b"\0\0", lambda: s.itemopts(it)
    if name == "vibration":
        n = rnd.randrange(1, 60)
        if rnd.random() < 0.5:
            x, y, z = (math.floor(k) + rnd.randrange(-5, 6) for k in at)
            v = (x & 0x3FFFFFF) << 38 | (z & 0x3FFFFFF) << 12 | y & 0xFFF
            return b"\0" + struct.pack(">Q", v) + varint(n), lambda: dict(target=list(mid((x, y, z))), ticks=n)
        who = rnd.choice((77, 78))
        up = np32(rnd.uniform(0, 2))
        return b"\1" + varint(who) + ff(up) + varint(n), lambda: dict(target=[5.5, 2.25 + up, -3.5], ticks=n) if who == 77 else None
    n = rnd.randrange(0, 6)
    if name in ("geyser", "geyser_plume"):
        return ii(n), lambda: dict(water=n)
    if name in ("geyser_base", "geyser_poof"):
        return ii(n) + ff(fl), lambda: dict(water=n, impulse=F(fl))
    return b"", lambda: {}


def packet(s, rnd, name, at, dist, speed, count, how, over=False, always=False):
    blob, o = particle(s, rnd, name, at)
    fields = struct.pack("<5Q3d", K.particles.index(name), 0, len(blob), over, always, *at)
    fields += b"".join(f32(v) for v in dist + speed) + struct.pack("<2q", count, how)
    s.c.call("_on_parts", B(fields), B(blob))
    if not s.on:
        return
    o = o()
    if o is None:
        return
    D, V, r = [R.w8(v) for v in dist], [R.w8(v) for v in speed], s.r
    go = lambda p, v: s.add(name, p, v, over, always, **o)
    if count == 0:
        go(at, [a * b for a, b in zip(V, D)])
    for _ in range(max(0, min(count, 16384))):
        if how in (1, 2):
            p = [a + r.d() * b for a, b in zip(at, D)]
            v = [a * r.d() for a in V] if how == 2 else V
        else:
            p = [a + r.gauss() * b for a, b in zip(at, D)]
            v = [r.gauss() * a for a in V]
        go(p, v)


def blast(s, rnd, at, radius, blocks, name, debris, sound=True):
    blob, o = particle(s, rnd, name, at) if name else (b"", None)
    parts, more = [], b""
    for n, sc, sp, w in debris:
        assert not n.startswith(BLOCKY)
        more += varint(K.particles.index(n)) + ff(sc, sp) + varint(w)
        parts.append((TYPES.index(n), sc, sp, w))
    f = bytearray(144)
    struct.pack_into("<3dfxxxxI", f, 0, *at, radius, blocks)
    struct.pack_into("<3Q", f, 40, bool(name), K.particles.index(name) if name else 0, 0)
    struct.pack_into("<2Q", f, 64, len(blob), sound)
    struct.pack_into("<3Q", f, 120, len(debris), 0, len(more))
    s.c.call("_on_blast", B(bytes(f)), B(blob), B(more))
    if s.on:
        if sound:
            s.r.f(), s.r.f()
        if name:
            s.add(name, at, (1.0, 0.0, 0.0), **o())
        if parts:
            s.e.blasts.append((list(at), F(radius), blocks, parts))


# ---------------------------------------------------------------- entities
def around(s, r, ty, n, feet, w, h, up, speed):
    for _ in range(n):
        v = [r.gauss() * speed for _ in range(3)] if speed else Z
        x = feet[0] + w * (2.0 * r.d() - 1.0)
        y = feet[1] + h * r.d() + up
        s.add(ty, (x, y, feet[2] + w * (2.0 * r.d() - 1.0)), v)


def poof(s, feet, w, h):
    r = s.lr
    for _ in range(20):
        v = [r.gauss() * 0.02 for _ in range(3)]
        x = feet[0] + w * (2.0 * r.d() - 1.0) - v[0] * 10.0
        y = feet[1] + h * r.d() - v[1] * 10.0
        s.add("poof", (x, y, feet[2] + w * (2.0 * r.d() - 1.0) - v[2] * 10.0), v)


TAME = "wolf cat parrot nautilus zombie_nautilus horse donkey mule llama trader_llama camel camel_husk skeleton_horse zombie_horse".split()


def entity_event(s, who, ev, feet, w, h):
    s.c.call("_pt_entity_event", K.entities.index(who), ev, d=feet + (w, h))
    if not s.on:
        return
    a = None
    if ev in (20, 60):
        return poof(s, feet, w, h)
    if who == "villager":
        a = {12: ("heart", 5, 1.0, 0.02), 13: ("angry_villager", 5, 1.0, 0.02), 14: ("happy_villager", 5, 1.0, 0.02),
             42: ("splash", 5, 1.0, 0.02)}.get(ev)
    elif who == "allay" and ev == 18:
        a = "heart", 3, 0.5, 0.02
    elif who == "dolphin" and ev == 38:
        a = "happy_villager", 7, 0.2, 0.01
    elif who == "ocelot" and ev in (40, 41) or who in TAME and ev in (6, 7):
        a = "heart" if ev & 1 else "smoke", 7, 0.5, 0.02
    elif ev == 18:
        a = "heart", 7, 0.5, 0.02
    if a:
        around(s, s.r, a[0], a[1], feet, w, h, a[2], a[3])


def lrbytes(k):
    """a Java random of an entity: seed k, no gauss kept"""
    return struct.pack("<4Q", (k ^ 0x5DEECE66D) & (1 << 48) - 1, 0, 0, 0)


def teleport(s, k, a, b, w, h):
    s.c.call("_pt_teleport", B(lrbytes(k)), B(struct.pack("<3d", *a)), B(struct.pack("<3d", *b)), d=(w, h))
    if s.on:
        r = R.Rnd(k)
        for i in range(128):
            t = i / 127.0
            v = [float((r.f() - F(0.5)) * F(0.2)) for _ in range(3)]
            p = [a[j] + t * (b[j] - a[j]) + (r.d() * h if j == 1 else (r.d() - 0.5) * w * 2.0) for j in range(3)]
            s.add("portal", p, v)


def eat(s, k, item, n, at, yaw, pitch):
    s.c.call("_pt_eat", K.items.index(item), 0, n, B(lrbytes(k)), d=at + (f32(yaw), f32(pitch)))
    if not s.on:
        return
    r = R.Rnd(k)
    rad = F(struct.unpack("<f", bytes.fromhex("35fa8e3c"))[0])
    ax, ay = float(-F(pitch) * rad), float(-F(yaw) * rad)
    cx, sx, cy, sy = float(cosT(ax)), float(R.tsin(ax)), float(cosT(ay)), float(R.tsin(ay))

    def turn(x, y, z):
        y, z = y * cx + z * sx, z * cx - y * sx
        return x * cy + z * sy, y, z * cy - x * sy
    l = []
    for _ in range(n):
        a = (float(r.f()) - 0.5) * 0.1
        v = turn(a, float(r.f()) * 0.1 + 0.1, 0.0)
        y = float(-r.f()) * 0.6 - 0.3
        p = turn((float(r.f()) - 0.5) * 0.3, y, 0.6)
        l.append((add3(p, at), (v[0], v[1] + 0.05, v[2])))
    for p, v in l:
        s.add("item", p, v, **s.itemopts(item))


def item_burst(s, item, egg, at):
    s.c.call("_pt_item_burst", K.items.index(item), 0, egg, d=at)
    if s.on:
        for _ in range(8):
            v = [(float(s.r.f()) - 0.5) * 0.08 for _ in range(3)] if egg else Z
            s.add("item", at, v, **s.itemopts(item))


OWN = dict(trial_omen="trial_omen", raid_omen="raid_omen", wind_charged="small_gust", weaving="item_cobweb",
           oozing="item_slime", infested="infested", freezing="freezing")


def swirl(s, effects, amb, hidden, feet, w, h, times):
    """effects: (name, ambient) as _pt_sw_effect makes them"""
    sw, look = b"", []
    for i, (n, a) in enumerate(effects):
        k = K.effects.index(n)
        c, = struct.unpack_from("<I", K.b, K.sec[16][0] + 16 * k + 4)
        _, b = s.c.call("_pt_sw_effect", B(b"\0" * 8), k, a, out=True)
        ty = OWN.get(n, "entity_effect")
        look.append((ty, {} if n in OWN else dict(color=rgbF(c) + [F(38.0) / F(255.0) if a else F(1)])) if s.on else 0)
        want = struct.pack("<2I", TYPES.index(ty), 0xFFFFFFFF if n in OWN else c & 0xFFFFFF | (38 if a else 255) << 24)
        if b and (b[:4] != want[:4] or n not in OWN and b[:8] != want):
            s.out.append("effect %s is %s, expected %s" % (n, b[:8].hex(), want.hex()))
        sw += want
    for _ in range(times):
        s.c.call("_pt_swirl", B(sw), len(effects), amb | hidden << 1, d=feet + (w, h))
        if s.on:
            r = s.r
            if r.i((15 if hidden else 4) * (5 if amb else 1)) == 0:
                ty, o = look[r.i(len(look))]
                x = feet[0] + w * ((2.0 * r.d() - 1.0) * 0.5)
                y = feet[1] + h * r.d()
                s.add(ty, (x, y, feet[2] + w * ((2.0 * r.d() - 1.0) * 0.5)), (1.0, 1.0, 1.0), **o)


def swread(s, rnd):
    """the list of a server's entity data -> what _pt_swirl takes; one that is cut off -> -1"""
    simple = [n for n in K.particles if n not in BLOCKY and not particle(s, rnd, n, Z)[0]]
    l = [rnd.choice(("entity_effect", "entity_effect", "tinted_leaves", "dust", "effect", "item_slime", "item_cobweb", "infested",
                     "small_gust", "trial_omen", "raid_omen", rnd.choice(simple))) for _ in range(rnd.randrange(0, 13))]
    blob, want = varint(len(l)), []
    for n in l:
        o, _ = particle(s, rnd, n, Z)
        blob += varint(K.particles.index(n)) + o
        c = struct.unpack(">I", o[:4])[0] if o else 0xFFFFFFFF
        want.append((TYPES.index(n), c if n in ("entity_effect", "tinted_leaves") else c | 0xFF000000))
    room = rnd.choice((16, 16, 5))
    cut = rnd.randrange(1, len(blob)) if l and rnd.random() < 0.3 else 0
    x0, b = s.c.call("_pt_sw_read", B(b"\0" * 128), room, B(blob[:len(blob) - cut]), len(blob) - cut, out=True)
    if not s.on:
        return
    if cut:
        if s32(x0 & 0xFFFFFFFF) != -1:
            s.out.append("a list of effects cut off gives %d" % x0)
        return
    want = want[:room]
    if x0 != len(want) or b[:8 * len(want)] != b"".join(struct.pack("<2I", *k) for k in want):
        s.out.append("effects %s are %s, expected %s" % (l, b[:8 * len(want)].hex(), want))
    s.lists = getattr(s, "lists", 0) + 1


def sprint(s, support, k, feet, w, mx, mz):
    s.c.call("_pt_sprint", LV, B(struct.pack("<3i", *support)) if support else 0, B(lrbytes(k)) if k else 0, d=feet + (w, mx, mz))
    if not s.on:
        return
    r = R.Rnd(k) if k else s.r
    y = math.floor(feet[1] - R.w8(0.2))
    b = (math.floor(feet[0]), y, math.floor(feet[2]))
    if support:
        tall = any(s.tag(support, t) for t in ("fences", "walls", "fence_gates"))
        b = tuple(support) if tall else (support[0], y, support[2])
    if s.st(b)["render"] == 1:
        return
    x = feet[0] + (r.d() - 0.5) * w
    z = feet[2] + (r.d() - 0.5) * w
    if math.floor(feet[0]) != b[0]:
        x = min(max(x, float(b[0])), b[0] + 1.0)
    if math.floor(feet[2]) != b[2]:
        z = min(max(z, float(b[2])), b[2] + 1.0)
    s.add("block", (x, feet[1] + 0.1, z), (mx * -4.0, 1.5, mz * -4.0), **s.blockopts(s.w.get(*b), *b))


def land(s, st, n, feet, speed):
    s.c.call("_pt_land", st, n, d=feet + (speed,))
    if s.on:
        o = s.blockopts(st, math.floor(feet[0]), math.floor(feet[1] - 0.2), math.floor(feet[2]))
        for _ in range(n):
            p = [a + s.r.gauss() * 0.0 for a in feet]
            s.add("block", p, [s.r.gauss() * speed for _ in range(3)], **o)
        if n == 0:
            s.add("block", feet, Z, **o)


def sweep(s, feet, h, yaw):
    s.c.call("_pt_sweep", d=feet + (h, f32(yaw)))
    if s.on:
        a = float(F(yaw) * F(math.pi / 180))
        s.add("sweep_attack", (feet[0] + float(-R.tsin(a)), feet[1] + h * 0.5, feet[2] + float(cosT(a))))


def splash(s, k, m, feet, w):
    s.c.call("_pt_splash", B(lrbytes(k)), B(struct.pack("<3d", *m)), d=feet + (f32(w),))
    if s.on:
        r = R.Rnd(k)
        y = float(F(math.floor(feet[1])) + F(1))
        for ty in ("bubble", "splash"):
            i = 0
            while F(i) < F(1) + F(w) * F(20):
                x = feet[0] + (r.d() * 2.0 - 1.0) * R.w8(w)
                z = feet[2] + (r.d() * 2.0 - 1.0) * R.w8(w)
                s.add(ty, (x, y, z), (m[0], m[1] - r.d() * R.w8(0.2), m[2]) if ty == "bubble" else m)
                i += 1


def drown(s, n, at, v):
    s.c.call("_pt_drown", n, d=at + v)
    if s.on:
        for _ in range(n):
            s.add("bubble", [a + (s.r.d() - s.r.d()) for a in at], v)


def eye(s, at, was):
    s.c.call("_pt_eye", LV, d=at + was)
    if s.on:
        v = tuple(a - b for a, b in zip(at, was))
        o = [a - b * 0.25 for a, b in zip(at, v)]
        if s.st(tuple(math.floor(a) for a in o))["fluid"] == 1:
            for _ in range(4):
                s.add("bubble", o, v)
        else:
            x = o[0] + s.r.d() * 0.6 - 0.3
            s.add("portal", (x, o[1] - 0.5, o[2] + s.r.d() * 0.6 - 0.3), v)


def breeze(s, on, pose, at, v):
    s.c.call("_pt_breeze", LV, B(struct.pack("<3i", *on)), pose, d=at + v)
    if not s.on:
        return
    b = tuple(math.floor(a) for a in at)
    if s.st(b)["air"]:
        b = on
    if s.st(b)["air"] or pose != 2 and s.st(b)["render"] == 1:
        return
    if pose == 2:
        at = (at[0] + v[0], at[1] + v[1] + R.w8(0.1), at[2] + v[2])
    for _ in range((1, 20, 3)[pose]):
        s.add("block", at, Z, **s.blockopts(s.w.get(*b), *b))


def witch(s, k, feet, h):
    s.c.call("_pt_witch", B(lrbytes(k)) if k else 0, d=feet + (h,))
    if s.on:
        r, i = R.Rnd(k) if k else s.r, 0
        while i < r.i(35) + 10:
            s.add("witch", [a + b + r.gauss() * R.w8(0.13) for a, b in zip(feet, (0.0, h + 0.5, 0.0))], Z)
            i += 1


def spit(s, at, v):
    s.c.call("_pt_spit", d=at + v)
    if s.on:
        for i in range(7):
            k = 0.4 + 0.1 * float(i)
            s.add("spit", at, (v[0] * k, v[1], v[2] * k))


def note(s, x, y, z, n):
    s.c.call("_pt_note", x, y, z, n)
    if s.on:
        s.add("note", (x + 0.5, y + 1.2, z + 0.5), (n / 24.0, 0.0, 0.0))


def redfaces(s, r, p):
    for f in DIRS:
        if s.st(add3(p, f))["solid"]:
            continue
        s.add("dust", [a + (0.5 + 0.5625 * k if k else float(r.f())) for a, k in zip(p, f)], color=RED)


def ore(s, p, k):
    s.c.call("_pt_ore", LV, *p, B(lrbytes(k)) if k else 0)
    if s.on:
        redfaces(s, R.Rnd(k) if k else s.lr, p)


def campsmoke(s, p, signal, smoking):
    r = s.r
    sign = lambda: 1.0 if r.b() else -1.0
    dx = r.d() / 3.0
    x = p[0] + 0.5 + dx * sign()
    y = p[1] + r.d() + r.d()
    dz = r.d() / 3.0
    z = p[2] + 0.5 + dz * sign()
    s.add("campfire_signal_smoke" if signal else "campfire_cosy_smoke", (x, y, z), (0.0, 0.07, 0.0), True, True)
    if smoking:
        dx = r.d() / 4.0 * sign()
        dz = r.d() / 4.0 * sign()
        s.add("smoke", (p[0] + 0.5 + dx, p[1] + 0.4, p[2] + 0.5 + dz), (0.0, 0.005, 0.0))


def campfire(s, p, food):
    s.c.call("_pt_campfire", LV, *p, food)
    if not s.on:
        return
    b, r = s.st(p), s.r
    if b["name"] not in ("campfire", "soul_campfire") or b["props"]["lit"] != "true":
        return
    if r.f() < F(0.11):
        i = 0
        while i < r.i(2) + 2:
            campsmoke(s, p, b["props"]["signal_fire"] == "true", False)
            i += 1
    turn = ["south", "west", "north", "east"].index(b["props"]["facing"])
    for k in range(4):
        if not food >> k & 1 or r.f() >= F(0.2):
            continue
        (sx, sz), (cx, cz) = [((0, 1), (-1, 0)), ((-1, 0), (0, -1)), ((0, -1), (1, 0)), ((1, 0), (0, 1))][(k + turn) % 4]
        at = (p[0] + 0.5 - sx * 0.3125 + cx * 0.3125, p[1] + 0.5, p[2] + 0.5 - sz * 0.3125 + cz * 0.3125)
        for _ in range(4):
            s.add("smoke", at, (0.0, 5.0e-4, 0.0))


# ---------------------------------------------------------------- what blocks do on their own (animate_tick.rs)
DUSTS = dict(sand=0xDBD3A0, red_sand=0xA95821, gravel=0x807C7B, anvil=0xA7A7A7, chipped_anvil=0xA7A7A7,
             damaged_anvil=0xA7A7A7, dragon_egg=0, suspicious_sand=0xF7E9A3, suspicious_gravel=0x707070)
for n, k in zip("white orange magenta light_blue yellow lime pink gray light_gray cyan purple blue brown green red black".split(),
                (0xFFFFFF, 0xD87F33, 0xB24CD8, 0x6699D8, 0xE5E533, 0x7FCC19, 0xF27FA5, 0x4C4C4C, 0x999999, 0x4C7F99,
                 0x7F3FB2, 0x334CB2, 0x664C33, 0x667F33, 0x993333, 0x191919)):
    DUSTS[n + "_concrete_powder"] = k
LEAVES = dict(cherry_leaves=0.1, pale_oak_leaves=0.02, red_poplar_leaves=0.01, orange_poplar_leaves=0.01,
              yellow_poplar_leaves=0.01, azalea_leaves=0.01, flowering_azalea_leaves=0.01, oak_leaves=0.01,
              birch_leaves=0.01, jungle_leaves=0.01, acacia_leaves=0.01, dark_oak_leaves=0.01, mangrove_leaves=0.01,
              spruce_leaves=None)
CANDLES = {1: [(8, 8, 8)], 2: [(6, 7, 8), (10, 8, 7)], 3: [(8, 5, 10), (6, 7, 8), (9, 8, 7)],
           4: [(7, 5, 9), (10, 7, 9), (6, 7, 6), (9, 8, 6)]}
FACES = dict(down=0, up=1, north=2, south=3, west=4, east=5)
AIRS = dict(basalt_deltas=("white_ash", 0.118093334), crimson_forest=("crimson_spore", 0.025),
            soul_sand_valley=("ash", 0.00625), warped_forest=("warped_spore", 0.01428))


def animate(s, x, y, z):
    s.c.call("_pt_animate", LV, x, y, z, PA)
    if not s.on:
        return
    r = s.r
    for _ in range(667):
        for k in (16, 32):
            q = []
            for c in (x, y, z):
                a = c + r.i(k)
                q.append(a - r.i(k))
            if -32 <= q[0] < 32 and -32 <= q[2] < 32:
                one(s, tuple(q), (x, y, z))


def box(s, p):
    """bounds of the collision shape: lowest and highest y, x1 x2 z1 z2"""
    b = K.shape(s.st(p)["coll"])
    if not b:
        return 0.0, 0.0, 0.0, 0.0, 0.0, 0.0
    m = [f(a[i] for a in b) for f, i in ((min, 1), (max, 4), (min, 0), (max, 3), (min, 2), (max, 5))]
    return tuple(m)


def drip_at(s, ty, p, x1, x2, z1, z2, y):
    a = s.r.d()
    s.add(ty, (x1 + (x2 - x1) * a, y, z1 + (z2 - z1) * s.r.d()))


def drip(s, p, ty, solid):
    if s.st(p)["fluid"]:
        return
    lo, hi, x1, x2, z1, z2 = box(s, p)
    x, y, z = p
    if hi < 1.0:
        if solid:
            drip_at(s, ty, p, x, x + 1.0, z, z + 1.0, y + 1.0 - 0.05)
    elif not s.tag(p, "impermeable"):
        at = (x + x1, x + x2, z + z1, z + z2)
        if lo > 0.0:
            drip_at(s, ty, p, *at, y + lo - 0.05)
        elif box(s, (x, y - 1, z))[1] < 1.0 and not s.st((x, y - 1, z))["fluid"]:
            drip_at(s, ty, p, *at, y - 0.05)


def one(s, p, me):
    st = s.st(p)
    block_tick(s, st, p, me)
    x, y, z = p
    r = s.r
    if st["fluid"] == 1:
        still = st["level"] == 8
        if st["level"] < 8:
            if r.i(64) == 0:
                v = r.f() * F(0.25) + F(0.75)
                s.sound("block.water.ambient", mid(p), v, r.f() + F(0.5))
        elif r.i(10) == 0:
            s.add("underwater", [c + r.d() for c in p])
    elif st["fluid"] == 2 and s.st((x, y + 1, z))["air"]:
        if r.i(100) == 0:
            a = x + r.d()
            q = (a, y + 1.0, z + r.d())
            s.add("lava", q)
            v = F(0.2) + r.f() * F(0.2)
            s.sound("block.lava.pop", q, v, F(0.9) + r.f() * F(0.15))
        if r.i(200) == 0:
            v = F(0.2) + r.f() * F(0.2)
            s.sound("block.lava.ambient", (float(x), float(y), float(z)), v, F(0.9) + r.f() * F(0.15))
    if st["fluid"] and r.i(10) == 0:
        drip(s, (x, y - 1, z), "dripping_water" if st["fluid"] == 1 else "dripping_lava", st["sturdy"] & 1)
    if s.p["marker"] == st["name"]:
        s.add("block_marker", mid(p), **s.blockopts(s.w.get(*p), *p))
    if not st["full"] and s.p["biome"] in AIRS:
        ty, chance = AIRS[s.p["biome"]]
        if r.f() <= F(chance):
            s.add(ty, [c + r.d() for c in p])


RED = None


def block_tick(s, st, p, me):
    n, pr = st["name"], st["props"]
    x, y, z = p
    r, add = s.r, s.add
    P0 = (float(x), float(y), float(z))
    lit = pr.get("lit") == "true"
    below, above = (x, y - 1, z), (x, y + 1, z)
    f = DIRS[FACES.get(pr.get("facing"), 0)]
    C = mid(p)
    if n in ("torch", "soul_torch", "copper_torch", "wall_torch", "soul_wall_torch", "copper_wall_torch"):
        fl = {"s": "soul_fire_flame", "c": "copper_fire_flame"}.get(n[0], "flame")
        at = (x + 0.5 - 0.27 * f[0], y + 0.7 + 0.22, z + 0.5 - 0.27 * f[2]) if "wall" in n else (x + 0.5, y + 0.7, z + 0.5)
        add("smoke", at)
        add(fl, at)
    elif n in ("redstone_torch", "redstone_wall_torch") and lit:
        a = [(r.d() - 0.5) * 0.2 for _ in range(3)]
        if "wall" in n:
            at = (x + 0.5 + a[0] - 0.27 * f[0], y + 0.7 + a[1] + 0.22, z + 0.5 + a[2] - 0.27 * f[2])
        else:
            at = (x + 0.5 + a[0], y + 0.7 + a[1], z + 0.5 + a[2])
        add("dust", at, color=RED)
    elif n in ("furnace", "blast_furnace") and lit:
        if r.d() < 0.1:
            s.sound("block.%sfurnace.fire_crackle" % ("blast" if n[0] == "b" else ""), (x + 0.5, float(y), z + 0.5), 1, 1)
        ss = r.d() * 0.6 - 0.3
        dx = f[0] * 0.52 if f[0] else ss
        dy = r.d() * (9.0 if n[0] == "b" else 6.0) / 16.0
        at = (x + 0.5 + dx, y + dy, z + 0.5 + (f[2] * 0.52 if f[2] else ss))
        add("smoke", at)
        if n == "furnace":
            add("flame", at)
    elif n == "smoker" and lit:
        if r.d() < 0.1:
            s.sound("block.smoker.smoke", (x + 0.5, float(y), z + 0.5), 1, 1)
        add("smoke", (x + 0.5, y + 1.1, z + 0.5))
    elif n in ("campfire", "soul_campfire") and lit:
        if r.i(10) == 0:
            v = F(0.5) + r.f()
            s.sound("block.campfire.crackle", C, v, r.f() * F(0.7) + F(0.6))
        if n == "campfire" and r.i(5) == 0:
            i = 0
            while i < r.i(1) + 1:
                a = float(r.f() / F(2))
                add("lava", C, (a, 5.0e-5, float(r.f() / F(2))))
                i += 1
    elif n in LEAVES:
        if y + 1 >= s.p["rain"] and r.i(15) == 1:
            b = s.st(below)
            if not b["flags"] & 4 or not b["full"]:
                a = x + r.d()
                add("dripping_water", (a, y - 0.05, z + r.d()))
        if "poplar" in n and r.i(300) == 0:
            logs = lv = 0
            for d in ((0, -1), (1, 0), (0, 1), (-1, 0)):
                q = (x + d[0], y, z + d[1])
                logs += s.tag(q, "required_for_poplar_leaf_ambience")
                lv += s.st(q)["name"] == n
                if logs == 1 and lv == 3:
                    s.sound("block.poplar_leaves.ambient", P0, 1, 1)
                    break
        ch = LEAVES[n]
        if ch is not None and r.f() < F(ch) and not s.st(below)["full"]:
            a = x + r.d()
            at = (a, y - 0.05, z + r.d())
            if ch != 0.01 or "poplar" in n:
                add(n, at)
            else:
                add("tinted_leaves", at, color=rgbF(0x70922D if "azalea" in n else bctint(x, y, z, 2)) + [F(1)])
    elif n == "nether_portal":
        if r.i(100) == 0:
            s.sound("block.portal.ambient", C, 0.5, r.f() * F(0.4) + F(0.8))
        alongz = any(s.st((x + d, y, z))["name"] == n for d in (-1, 1))
        for _ in range(4):
            at = [c + r.d() for c in p]
            v = [float(r.f() - F(0.5)) * 0.5 for _ in range(3)]
            fl = float(r.i(2) * 2 - 1)
            i = 2 if alongz else 0
            at[i] = p[i] + 0.5 + 0.25 * fl
            v[i] = float(r.f() * F(2)) * fl
            add("portal", at, v)
    elif n == "enchanting_table":
        for oz in range(-2, 3):
            for oy in (0, 1):
                for ox in range(-2, 3):
                    if max(abs(ox), abs(oz)) != 2 or r.i(16):
                        continue
                    if s.tag((x + ox, y + oy, z + oz), "enchantment_power_provider") and s.tag(
                            (x + int(ox / 2), y + oy, z + int(oz / 2)), "enchantment_power_transmitter"):
                        a = float(F(ox) + r.f() - F(0.5))
                        b = float(F(oy) - r.f() - F(1))
                        add("enchant", (x + 0.5, y + 2.0, z + 0.5), (a, b, float(F(oz) + r.f() - F(0.5))))
    elif n == "end_rod":
        at = [c + 0.55 - float(r.f() * F(0.1)) for c in p]
        d = float(F(0.4) - (r.f() + r.f()) * F(0.4))
        if r.i(5) == 0:
            v = [r.gauss() * 0.005 for _ in range(3)]
            add("end_rod", [a + k * d for a, k in zip(at, f)], v)
    elif n == "spore_blossom":
        a = x + r.d()
        add("falling_spore_blossom", (a, y + 0.7, z + r.d()))
        for _ in range(14):
            a = x + r.i(21) - 10
            b = y - r.i(10)
            q = (a, b, z + r.i(21) - 10)
            if not s.st(q)["full"]:
                add("spore_blossom_air", [c + r.d() for c in q])
    elif n == "crying_obsidian":
        if r.i(5) == 0:
            d = DIRS[r.i(6)]
            if d[1] != 1 and not s.st(add3(p, d))["full"]:
                add("dripping_obsidian_tear", [c + (0.5 + k * 0.6 if k else r.d()) for c, k in zip(p, d)])
    elif n == "potent_sulfur" and pr["potent_sulfur_state"] != "dry":
        b = s.st(above)
        if b["fluid"] == 1 and b["level"] == 8:
            for _ in range(2):
                a = x + float(r.f())
                c = y + 1.0 + float(r.f())
                add("sulfur_bubbles", (a, c, z + float(r.f())), always=True)
            if r.i(10) == 0:
                s.sound("block.potent_sulfur.noxious_gas", P0, 1, 1)
    elif n == "wet_sponge":
        d = DIRS[r.i(6)]
        if d[1] != 1 and not s.st(add3(p, d))["full"]:
            if d[1]:
                a = x + r.d()
                at = (a, y - 0.05, z + r.d())
            else:
                b = y + r.d() * 0.8
                a = r.d()
                at = (x + (1.1 if d[0] > 0 else 0.05), b, z + a) if d[0] else (x + a, b, z + (1.1 if d[2] > 0 else 0.05))
            add("dripping_water", at)
    elif n == "mycelium":
        if r.i(10) == 0:
            a = x + r.d()
            add("mycelium", (a, y + 1.1, z + r.d()))
    elif n.endswith("candle_cake") and lit:
        candle(s, (x + 0.5, y + 1.0, z + 0.5))
    elif n.endswith("candle") and lit:
        for o in CANDLES[int(pr["candles"])]:
            candle(s, [c + k / 16.0 for c, k in zip(p, o)])
    elif n == "brewing_stand":
        a = x + 0.4 + float(r.f()) * 0.2
        b = y + 0.7 + float(r.f()) * 0.3
        add("smoke", (a, b, z + 0.4 + float(r.f()) * 0.2))
    elif n == "dried_ghast":
        if pr["waterlogged"] == "true":
            if r.i(40) == 0:
                s.sound("block.dried_ghast.ambient_water", C, 1, 1)
            if r.i(6) == 0:
                a = C[0] + float((r.f() * F(2) - F(1)) / F(3))
                b = C[2] + float((r.f() * F(2) - F(1)) / F(3))
                add("happy_villager", (a, C[1] + 0.4, b), (0.0, float(r.f()), 0.0))
        else:
            if r.i(40) == 0 and s.tag(below, "triggers_ambient_dried_ghast_block_sounds"):
                s.sound("block.dried_ghast.ambient", C, 1, 1)
            if r.i(6) == 0:
                add("white_smoke", C, (0.0, 0.02, 0.0))
    elif n == "firefly_bush":
        if r.i(30) == 0 and s.p["flags"] & 4:
            t = next((b for b in range(63, -65, -1) if motion(s, (x, b, z))), -65)
            if t + 1 <= y:
                s.sound("block.firefly_bush.idle", P0, 1, 1)
        li = s.p["light"]
        if max(li & 15, (li >> 4) - s.p["dark"]) <= 13 and r.d() <= 0.7:
            a = x + r.d() * 10.0 - 5.0
            b = y + r.d() * 5.0
            add("firefly", (a, b, z + r.d() * 10.0 - 5.0))
    elif n == "open_eyeblossom":
        if r.i(700) == 0 and s.st(below)["name"] == "pale_moss_block":
            s.sound("block.eyeblossom.idle", P0, 1, 1)
    elif n == "pale_hanging_moss":
        if r.i(500) == 0 and (s.st(above)["name"] == "pale_oak_leaves" or s.tag(above, "pale_oak_logs")):
            s.sound("block.pale_hanging_moss.idle", P0, 1, 1)
    elif n == "creaking_heart" and pr["creaking_heart_state"] != "uprooted":
        if s.p["flags"] & 8 and r.i(16) == 0 and all(s.tag(add3(p, d), "pale_oak_logs") for d in DIRS):
            s.sound("block.creaking_heart.idle", P0, 1, 1)
    elif n == "dead_bush":
        if r.i(130) == 0:
            if (s.st(below)["name"] == "red_sand" or s.tag(below, "terracotta")) and r.i(3) != 0:
                return
            if drysand(s, below):
                s.sound("block.deadbush.idle", P0, 1, 1)
    elif n in ("short_dry_grass", "tall_dry_grass"):
        if r.i(200) == 0 and drysand(s, below):
            s.sound("block.dry_grass.ambient", (me[0] + 0.5, float(me[1]), me[2] + 0.5), 1, 1)
    elif n == "end_portal":
        a = x + r.d()
        add("smoke", (a, y + 0.8, z + r.d()))
    elif n == "lever" and pr["powered"] == "true":
        if r.f() < F(0.25):
            c = {"ceiling": DIRS[0], "floor": DIRS[1]}.get(pr["face"], f)
            add("dust", [a + 0.5 + 0.1 * -i + 0.2 * -j for a, i, j in zip(p, f, c)], color=RED, scale=F(0.5))
    elif n == "repeater" and pr["powered"] == "true":
        a, b, c = [q + h + (r.d() - 0.5) * 0.2 for q, h in zip(p, (0.5, 0.4, 0.5))]
        o = F(int(pr["delay"]) * 2 - 1 if r.b() else -5) / F(16)
        add("dust", (a + float(o * F(f[0])), b, c + float(o * F(f[2]))), color=RED)
    elif n in ("pointed_dripstone", "icicle") and (pr["vertical_direction"], pr["thickness"], pr["waterlogged"]) == ("down", "tip", "false"):
        k = r.f()
        if n == "icicle":
            if k <= F(0.02):
                add("falling_dust", drip_start(s.w.get(*p), p), tile=0, tint=0xFFFFFF)
        elif k <= F(0.12):
            a = root_fluid(s, p)
            if a is None:
                return
            hot = s.p["level"] & 4
            mud = a["name"] == "mud" and not hot
            if k >= F(0.02) and not mud and a["level"] != 8:
                return
            fl = 1 if mud else a["fluid"]
            lava = fl == 2 or fl == 0 and hot
            add("dripping_dripstone_lava" if lava else "dripping_dripstone_water", drip_start(s.w.get(*p), p))
    elif n in ("ice", "frosted_ice", "brittle_ice"):
        if r.i(10000) == 0 and s.st(below)["name"] == "water" and s.st(above)["air"] and all(
                s.tag((x + a * k, y, z + b * k), "triggers_ambient_ice_block_sounds")
                for a, b in ((0, -1), (1, 0), (0, 1), (-1, 0)) for k in range(1, 9)):
            s.sound("block.ice.ambient", P0, 1, 1)
    elif n == "ice_crystal":
        if r.i(250) == 0 and s.tag(below, "triggers_ambient_ice_crystal_sounds"):
            s.sound("block.ice_crystal.ambient", P0, 1, 1)
    elif n == "wither_rose":
        b = K.shape(st["outl"])
        ox, oz = offset(s.w.get(*p), x, z)
        cx = (min(a[0] for a in b) + max(a[3] for a in b)) / 2.0
        cz = (min(a[2] for a in b) + max(a[5] for a in b)) / 2.0
        for _ in range(3):
            if r.b():
                a = x + cx + ox + r.d() / 5.0
                c = y + (0.5 - r.d())
                add("smoke", (a, c, z + cz + oz + r.d() / 5.0))
    elif n == "end_gateway":
        for _ in range(s.p["faces"]):
            at = [c + r.d() for c in p]
            v = [(r.d() - 0.5) * 0.5 for _ in range(3)]
            fl = r.i(2) * 2 - 1
            i = 2 if r.b() else 0
            at[i] = p[i] + 0.5 + 0.25 * fl
            v[i] = float(r.f() * F(2) * F(fl))
            add("portal", at, v)
    elif n.endswith("lightning_rod"):
        if s.p["flags"] & 1 and s.lr.i(200) <= s.p["time"] % 200 and y == s.surface(x, z):
            along(s, 0 if f[0] else 1 if f[1] else 2, p, 1, 2, "electric_spark")
    elif n == "ender_chest":
        for _ in range(3):
            a = float(r.i(2) * 2 - 1)
            b = float(r.i(2) * 2 - 1)
            at = (x + 0.5 + 0.25 * a, float(F(y) + r.f()), z + 0.5 + 0.25 * b)
            v = float(r.f()) * a
            w = float(r.f() - F(0.5)) * 0.125
            add("portal", at, (v, w, float(r.f()) * b))
    elif n in DUSTS:
        if r.i(16) == 0:
            b = s.st(below)
            if b["flags"] & 16 or b["fluid"] or b["air"]:
                a = x + r.d()
                add("falling_dust", (a, y - 0.05, z + r.d()), tile=0, tint=DUSTS[n])
        if n in ("sand", "red_sand") and s.w.get(*above) == 0 and r.i(2100) == 0 and sandy(s, p):
            s.sound("block.sand.idle", P0, 1, 1)
    elif n in ("beehive", "bee_nest") and pr["honey_level"] == "5":
        i = 0
        while i < r.i(1) + 1:
            i += 1
            if r.f() < F(0.3):
                continue
            lo, hi, x1, x2, z1, z2 = box(s, p)
            if box(s, below)[1] < 1.0 or not s.st(below)["full"]:
                if not s.st(below)["fluid"]:
                    a = r.d()
                    add("dripping_honey", (x + x1 + (x2 - x1) * a, y - 0.05, z + z1 + (z2 - z1) * r.d()))
    elif n in ("redstone_ore", "deepslate_redstone_ore") and lit:
        redfaces(s, r, p)
    elif n == "redstone_wire" and pr["power"] != "0":
        k = F(int(pr["power"])) / F(15)
        cl = lambda v: max(F(0), min(F(1), v))
        col = [F(int(c * F(255))) / F(255) for c in (k * F(0.6) + F(0.4), cl(k * k * F(0.7) - F(0.5)), cl(k * k * F(0.6) - F(0.7)))]

        def line(side, al, a, b):
            span = F(b) - F(a)
            if r.f() < F(0.2) * span:
                on = float(F(a) + span * r.f())
                add("dust", [c + (0.5 + 0.4375 * i + on * j) for c, i, j in zip(p, side, al)], color=col + [F(1)])
        for d in ("north", "east", "south", "west"):
            h = DIRS[FACES[d]]
            if pr[d] == "up":
                line(h, DIRS[1], -0.5, 0.5)
            line(DIRS[0], h, 0.0, 0.3 if pr[d] == "none" else 0.5)
    elif n in ("sculk_sensor", "calibrated_sculk_sensor") and pr["sculk_sensor_phase"] == "active":
        d = DIRS[r.i(6)]
        if not d[1]:
            a = x + 0.5 + (d[0] * 0.6 if d[0] else 0.5 - r.d())
            b = z + 0.5 + (d[2] * 0.6 if d[2] else 0.5 - r.d())
            add("dust_color_transition", (a, y + 0.25, b), (0.0, float(r.f()) * 0.04, 0.0), color=rgbF(0x39D6E0) + [F(1)], to=RED[:3])
    elif n == "respawn_anchor" and pr["charges"] != "0":
        if r.i(100) == 0:
            s.sound("block.respawn_anchor.ambient", C, 1, 1)
        a = x + 0.5 + (0.5 - r.d())
        b = z + 0.5 + (0.5 - r.d())
        add("reverse_portal", (a, y + 1.0, b), (0.0, float(r.f()) * 0.04, 0.0))
    elif n == "bubble_column":
        down = pr["drag"] == "true"
        if down:
            add("current_down", (x + 0.5, y + 0.8, float(z)), always=True, scale=F(0.5))
        else:
            add("bubble_column_up", (x + 0.5, float(y), z + 0.5), (0.0, 0.04, 0.0), always=True, scale=F(0.5))
            add("bubble_column_up", [c + float(r.f()) for c in p], (0.0, 0.04, 0.0), always=True, scale=F(0.5))
        if r.i(200) == 0:
            v = F(0.2) + r.f() * F(0.2)
            s.sound("block.bubble_column." + ("whirlpool" if down else "upwards") + "_ambient", P0, v, F(0.9) + r.f() * F(0.15))
    elif n in ("fire", "soul_fire"):
        if r.i(24) == 0:
            v = F(1) + r.f()
            s.sound("block.fire.ambient", C, v, r.f() * F(0.7) + F(0.3))
        burns = lambda q: n[0] == "s" or s.st(q)["ignite"] and s.st(q)["props"].get("waterlogged") != "true"
        if burns(below) or s.st(below)["sturdy"] & 2:
            for _ in range(3):
                a = x + r.d()
                b = y + r.d() * 0.5 + 0.5
                add("large_smoke", (a, b, z + r.d()))
        else:
            for d, i in ((DIRS[4], 0), (DIRS[5], 0), (DIRS[2], 2), (DIRS[3], 2), (DIRS[1], 1)):
                if burns(add3(p, d)):
                    for _ in range(2):
                        k = [r.d() for _ in range(3)]
                        at = [c + q for c, q in zip(p, k)]
                        at[i] = p[i] + 1.0 - k[i] * R.w8(0.1) if d[i] > 0 else p[i] + k[i] * R.w8(0.1)
                        add("large_smoke", at)


def candle(s, p):
    k = s.r.f()
    if k < F(0.3):
        s.add("smoke", p)
        if k < F(0.17):
            v = F(1) + s.r.f()
            s.sound("block.candle.ambient", mid(p), v, s.r.f() * F(0.7) + F(0.3))
    s.add("small_flame", p)


def motion(s, p):                                   # MOTION_BLOCKING_NO_LEAVES
    b = s.st(p)
    return (s.tag(p, "blocks_motion_in_heightmap") or b["fluid"]) and not b["name"].endswith("_leaves")


def drysand(s, p):
    t = "triggers_ambient_desert_dry_vegetation_block_sounds"
    return s.tag(p, t) and s.tag((p[0], p[1] - 1, p[2]), t)


def sandy(s, p):
    sand = lambda q: s.tag(q, "triggers_ambient_desert_sand_block_sounds")
    air = lambda q: s.st(q)["air"]
    found = 0
    for k, (a, b) in enumerate(((0, -8), (8, 0), (0, 8), (-8, 0))):
        x, z = p[0] + a, p[2] + b
        top = s.surface(x, z)
        if abs(top - p[1]) > 5:
            hit = any(air((x, y + 1, z)) and sand((x, y, z)) for y in range(p[1] + 5, p[1] - 5, -1))
        else:
            hit = air((x, top + 1, z)) and sand((x, top, z))
        found += bool(hit)
        if found > 3:
            return True
        if 4 - (k + 1) + found < 3:
            return False
    return False


# ---------------------------------------------------------------- the cases
TYPES = [m[1] for m in re.findall(r"^TY (\w+), (\w+), k_", open(ROOT + "/src/particle.s").read(), re.M)]


def g_break(part):
    def g(t):
        rnd = random.Random("break%d" % part)
        k = 0
        for b in K.blocks[part::8]:
            if k % 12 == 0:
                if k:
                    t.dump("broken blocks up to " + b["name"])
                t.seed(100 + part * 1000 + k)
            k += 1
            st = b["first"] + rnd.randrange(b["count"])
            x, y, z = (rnd.randrange(-300, 300) for _ in range(3))
            t.c.call("_pt_break", st, x, y, z)
            if t.on:
                brk(t, st, x, y, z)
            f = rnd.randrange(6)
            t.c.call("_pt_crack", st, x, y, z, f)
            if t.on:
                crack(t, st, x, y, z, f)
        t.dump("the last broken blocks")
    return g


EVENTS = {1500: [0, 1], 1501: [0], 2009: [0], 1502: [0], 1503: [0], 1504: [0], 1505: [0, 3, 15, -2], 2000: range(-7, 8),
          2010: range(6), 2001: "states", 2014: "states", 3008: "states", 2019: range(-1, 8), 2020: range(6),
          2002: [0xFF8020, 0x385DC6, -1], 2007: [0xF82423], 2003: [0], 2004: [0], 2006: [0, 1], 2008: [0], 2011: [5, 15, 0],
          2012: [7, -3], 2013: [0, 100, 750, 1, -5], 2015: "far", 2016: "far", 2017: "far", 2018: "far", 3000: [0], 1032: [0],
          3002: [-1, 0, 1, 2, 3], 3003: [0], 3004: [0], 3005: [0], 3009: [0], 3006: [0, 64, 65, 0x7F, 0x143, 0x280, 0x3BF, -64],
          3007: [0], 3011: [0, 1], 3012: [0, 1], 3021: [0, 1], 3013: [1, 3, 20, 0, -4], 3019: [2], 3014: [0], 3016: [0, 1],
          3017: [0], 3018: [0], 3020: [0, 1], 3015: [0], 999: [0]}
EVENTS.update({k: [0] for k in TWO | ONE if k not in EVENTS})
UNDER = ["air", "stone", "composter[level=0]", "composter[level=5]", "composter[level=8]", "sculk_shrieker[waterlogged=true]",
         "sculk_shrieker", "oak_slab", "poppy", "water", "grass_block", "short_grass"]


def g_event(ids, level=0):
    def g(t):
        rnd = random.Random("event%d%d" % (ids[0], level))
        w = World()
        w.fill((-8, 0, -8), (8, 0, 8), K.state("stone"))
        t.world(w)
        for ev in ids:
            l = EVENTS[ev]
            if l == "states":
                l = [rnd.choice(t.some) for _ in range(5)] + [0, 60000]
            if l == "far":
                l = [rnd.getrandbits(24) for _ in range(3)] + [0x7F7F7F, 0x100810]
            blocks = UNDER
            if ev == 1505:
                blocks = SPREADERS + GROWERS + ["water", "stone", "air", "torch", "melon"]
            for i, u in enumerate(blocks):
                if len(l) > 4 and i > 3 and ev != 2013 or ev in TWO | ONE and i > 1:
                    break
                p = tuple(rnd.randrange(-6, 7) for _ in range(3))
                p = (p[0], rnd.choice((1, 1, 3)), p[2])
                old = t.w.get(*p)
                t.set(*p, u)
                for d in l:
                    k = rnd.randrange(1 << 30)
                    t.seed(k, tuple(rnd.uniform(-9, 9) for _ in range(3)), level)
                    if ev == 1504:
                        continue
                    t.c.call("_pt_level_event", LV, ev, *p, d)
                    if t.on:
                        level_event(t, ev, p, d)
                    t.dump("event %d with %d on %s" % (ev, d, u))
                t.set(*p, old)
    return g


def g_drip(t):                                      # event 1504, and note blocks and ores
    rnd = random.Random("drip")
    for i in range(300):
        t.setting(level=rnd.choice((0, 4)))
        p = (rnd.randrange(-20, 20), rnd.randrange(-20, 20), rnd.randrange(-20, 20))
        n = rnd.choice(("pointed_dripstone", "pointed_dripstone", "sulfur_spike", "icicle"))
        top = p[1] + rnd.choice((1, 1, 2, 3, 9, 10, 11))
        for y in range(p[1], top):
            t.set(p[0], y, p[2], "%s[vertical_direction=%s]" % (n, "up" if rnd.random() < 0.05 else "down"))
        t.set(p[0], top, p[2], rnd.choice(("stone", "air")))
        t.set(p[0], top + 1, p[2], rnd.choice(("water", "water[level=3]", "lava", "mud", "air", "stone")))
        t.seed(i, p)
        t.c.call("_pt_level_event", LV, 1504, *p, 0)
        if t.on:
            level_event(t, 1504, p, 0)
        t.dump("drip %d" % i)
    t.setting()
    t.world()
    t.set(3, 1, 3, "stone")
    t.set(4, 2, 3, "oak_slab")
    for i in range(25):
        t.seed(i)
        note(t, i - 12, 3, -i, i)
        ore(t, (4, 1, 3), 0)
        ore(t, (3, 2, 3), i)
        ore(t, (-4, -1, -3), i)
        t.dump("note %d and ores" % i)


def g_packet(names, level):
    def g(t):
        rnd = random.Random("packet%s%d" % (names[0], level))
        for n in names:
            for how in (0, 1, 2, 5):
                for count in (0, 1, 9, -1):
                    for far in (False, True):
                        t.seed(rnd.randrange(1 << 30), level=level)
                        at = tuple(rnd.uniform(-9, 9) + 50 * far for _ in range(3))
                        packet(t, rnd, n, at, [rnd.uniform(0, 2) for _ in range(3)], [rnd.uniform(-1, 1) for _ in range(3)],
                               count, how, rnd.random() < 0.3, rnd.random() < 0.5)
                        t.dump("%d of %s, way %d" % (count, n, how))
    return g


def g_blast(level):
    def g(t):
        rnd = random.Random("blast%d" % level)
        kinds = [n for n in TYPES if n in ("poof", "smoke", "cloud", "flame", "lava", "gust", "large_smoke", "note")]
        for i in range(24):
            w = World()
            t.world() if i % 8 else None
            for _ in range(60):
                t.set(*(rnd.randrange(-4, 5) for _ in range(3)), "stone")
            t.seed(rnd.randrange(1 << 30), level=level)
            for _ in range(rnd.choice((1, 1, 3))):
                d = [(rnd.choice(kinds), rnd.choice((0.5, 1.0, 1.5)), rnd.choice((0.5, 1.0, 2.0)), rnd.randrange(1, 5))
                     for _ in range(rnd.choice((0, 1, 2, 5)))]
                blast(t, rnd, tuple(rnd.uniform(-3, 3) for _ in range(3)), np32(rnd.uniform(1, 6)), rnd.choice((0, 5, 90, 700)),
                      rnd.choice((None, "explosion", "explosion_emitter", "gust_emitter_large", "dust")), d, rnd.random() < 0.6)
            t.dump("explosion %d" % i)
    return g


def g_entity(level):
    def g(t):
        rnd = random.Random("entity%d" % level)
        pos = lambda: tuple(rnd.uniform(-9, 9) for _ in range(3))

        def start():
            t.seed(rnd.randrange(1 << 30), level=level)
        whos = TAME + ["villager", "allay", "dolphin", "ocelot", "cow", "zombie", "fox", "rabbit"]
        for who in whos:
            for ev in (6, 7, 12, 13, 14, 18, 20, 38, 40, 41, 42, 60, 3):
                start()
                entity_event(t, who, ev, pos(), R8(rnd.uniform(0.2, 2)), R8(rnd.uniform(0.3, 3)))
                t.dump("entity event %d of %s" % (ev, who))
        for i in range(60):
            start()
            it = rnd.choice(K.items[1:])
            eat(t, i, it, rnd.choice((5, 16, 0)), pos(), np32(rnd.uniform(-400, 400)), np32(rnd.uniform(-90, 90)))
            item_burst(t, rnd.choice(("egg", "snowball", "brown_egg")), i & 1, pos())
            sweep(t, pos(), R8(1.8), np32(rnd.uniform(-400, 400)))
            splash(t, i, pos(), pos(), np32(rnd.choice((0.6, 1.4, 0.25, 0.05))))
            drown(t, rnd.choice((8, 3, 0)), pos(), pos())
            teleport(t, i, pos(), pos(), R8(0.6), R8(2.9))
            poof_at = pos()
            t.c.call("_pt_poof", d=poof_at + (R8(0.9), R8(1.4)))
            if t.on:
                poof(t, poof_at, R8(0.9), R8(1.4))
            ty = rnd.choice(("heart", "angry_villager", "crit"))
            a = pos()
            t.c.call("_pt_burst", TYPES.index(ty), 6, d=a + (1.0, 2.0, 0.5, i % 3 * 0.01))
            if t.on:
                around(t, t.r, ty, 6, a, 1.0, 2.0, 0.5, i % 3 * 0.01)
            pot = [rnd.randrange(-300, 300) for _ in range(3)] if i % 4 else [rnd.randrange(-4, 5) for _ in range(3)]
            t.c.call("_pt_pot", 0, *[v & 0xffffffff for v in pot])
            if t.on:                                    # decorated_pot.rs: seven at one place, at rest, six draws each
                for _ in range(7):
                    for _ in range(6): t.r.gauss()
                    t.add("dust_plume", (pot[0] + 0.5, pot[1] + 1.2, pot[2] + 0.5), (0.0, 0.0, 0.0), False, False)
            t.dump("eating %s and so on" % it)
        for i in range(40):
            start()
            l = [(rnd.choice(K.effects), rnd.random() < 0.3) for _ in range(rnd.randrange(1, 9))]
            if i < 14:
                l = [(list(OWN)[i // 2], i & 1)]
            swirl(t, l, rnd.random() < 0.3, rnd.random() < 0.3, pos(), R8(0.6), R8(1.8), 40)
            t.dump("swirls of %s" % l[0][0])
        for _ in range(200):
            swread(t, rnd)
        w = World()
        r2 = random.Random("floor")
        for x in range(-8, 9):
            for z in range(-8, 9):
                w.set(x, 0, z, K.state(r2.choice(("stone", "grass_block", "oak_leaves", "air", "water", "sand"))))
                w.set(x, 1, z, K.state(r2.choice(("air", "oak_fence", "cobblestone_wall", "oak_fence_gate", "stone_slab"))))
        t.world(w)
        for i in range(80):
            start()
            a = (rnd.uniform(-7, 7), rnd.choice((1.0, 2.0, 1.5, 2.5, 1.1)), rnd.uniform(-7, 7))
            b = (math.floor(a[0]) + rnd.choice((0, 0, 1)), rnd.choice((0, 1)), math.floor(a[2]) + rnd.choice((0, -1)))
            for _ in range(5):
                sprint(t, b if i & 1 else None, i if i & 2 else 0, a, R8(0.6), rnd.uniform(-0.3, 0.3), rnd.uniform(-0.3, 0.3))
            land(t, rnd.choice(t.some), rnd.choice((0, 5, 40)), a, rnd.choice((0.15, 0.05)))
            t.dump("sprinting and landing %d" % i)
        for i in range(120):                            # behind an ender eye, and under a breeze
            start()
            a = (rnd.uniform(-7, 7), rnd.uniform(0.0, 2.6), rnd.uniform(-7, 7))
            v = tuple(rnd.uniform(-0.6, 0.6) for _ in range(3))
            eye(t, a, tuple(p - q for p, q in zip(a, v)))
            breeze(t, (math.floor(a[0]), math.floor(a[1]) - 1, math.floor(a[2])), i % 3, a, v)
            t.dump("eye and breeze %d" % i)
            start(); a = (a[0], a[1] + 8.0, a[2])                 # free of the blocks
            witch(t, i if i & 1 else None, a, R8(1.95))
            spit(t, a, v)
            t.dump("witch and spit %d" % i)
    return g


R8 = np32                                           # f64 of an f32


def g_camp(t):
    rnd = random.Random("camp")
    b = [K.by[n] for n in ("campfire", "soul_campfire")]
    for i in range(64):
        t.set(i % 8 * 3 - 10, 1, i // 8 * 3 - 10, b[i & 1]["first"] + rnd.randrange(b[0]["count"]))
    for level in (0, 1, 2):
        for i in range(12):
            t.seed(i, level=level)
            for k in range(64):
                for _ in range(3):
                    campfire(t, (k % 8 * 3 - 10, 1, k // 8 * 3 - 10), rnd.choice((0, 15, 6)))
            campfire(t, (0, 0, 0), 15)
            p = (i, 2, -i)
            t.c.call("_pt_campsmoke", *p, i & 1, i >> 1 & 1)
            if t.on:
                campsmoke(t, p, i & 1, i >> 1 & 1)
            t.dump("campfires %d" % i)


def g_limit(t):
    """17,000 and more at once: thinned out above 12,288, never more than 16,384"""
    rnd = random.Random("limit")
    t.seed(5)
    for n in (12000, 2000, 3000, 15000):
        packet(t, rnd, "flame", (0.0, 5.0, 0.0), [1.0] * 3, [0.01] * 3, n, 0)
    t.dump("too many")


ALIVE = ("torch soul_torch copper_torch wall_torch soul_wall_torch copper_wall_torch redstone_torch redstone_wall_torch furnace "
         "blast_furnace smoker campfire soul_campfire nether_portal enchanting_table end_rod spore_blossom crying_obsidian "
         "mycelium brewing_stand ender_chest gravel anvil dragon_egg red_concrete_powder beehive bee_nest redstone_ore "
         "deepslate_redstone_ore redstone_wire respawn_anchor potent_sulfur bubble_column fire soul_fire dried_ghast end_portal "
         "lever repeater pointed_dripstone icicle ice ice_crystal wither_rose end_gateway lightning_rod wet_sponge "
         "suspicious_sand firefly_bush open_eyeblossom pale_hanging_moss creaking_heart dead_bush short_dry_grass sculk_sensor "
         "calibrated_sculk_sensor candle white_candle candle_cake red_candle_cake sand red_sand water lava").split() + list(LEAVES)
FILL = ("stone oak_planks glass oak_slab stone_slab oak_stairs snow oak_log oak_fence tinted_glass water lava white_wool "
        "short_grass bookshelf pale_oak_log soul_sand mud barrier light").split()


def zoo(seed, air=0.35, fill=0.2):
    rnd = random.Random(seed)
    l = []
    for n in ALIVE:
        d = K.by[n]
        l += [d["first"] + rnd.randrange(d["count"]) for _ in range(24)] if d["count"] > 1 else [d["first"]] * 24
    m = []
    for n in FILL:
        d = K.by[n]
        m += [d["first"] + rnd.randrange(d["count"]) for _ in range(8)]
    w = World()
    a, b = int(len(l) * air / (1 - air - fill)), int(len(l) * fill / (1 - air - fill))
    w.c = rnd.choices(l + [0] * a + rnd.choices(m, k=b), k=WORLD)
    return w


def g_zoo(i):
    def g(t):
        rnd = random.Random("zoo%d" % i)
        t.world(zoo("w%d" % i))
        for k in range(10):
            t.setting(rain=rnd.choice((-64, 0, 1000)), biome=rnd.choice([None, "plains"] + list(AIRS)), faces=rnd.randrange(0, 5),
                      dark=rnd.randrange(12), flags=rnd.choice((0, 1, 5, 13, 15)), marker=rnd.choice((None, "barrier", "light")),
                      level=rnd.choice((0, 4)), time=rnd.randrange(1000), light=rnd.choice((0xF0, 0xE, 0x33, 0xD0)))
            me = tuple(rnd.randrange(-3, 4) for _ in range(3))
            t.seed(rnd.randrange(1 << 30), mid(me), rnd.choice((0, 0, 0, 1, 2)))
            animate(t, *me)
            t.dump("random blocks %d, round %d" % (i, k))
    return g


STACKS = ("stone pointed_dripstone! air|stone sulfur_spike! air|stone icicle! air|red_sand red_sand dead_bush|terracotta "
          "terracotta dead_bush|sand sand short_dry_grass|sand sand tall_dry_grass|stone sand dead_bush|sand sand dead_bush|"
          "pale_moss_block open_eyeblossom air|stone pale_hanging_moss pale_oak_log|stone pale_hanging_moss pale_oak_leaves|"
          "soul_sand dried_ghast air|soul_soil dried_ghast[waterlogged=true] air|packed_ice ice_crystal air|"
          "potent_sulfur[potent_sulfur_state=wet] water air|stone firefly_bush air|stone lava air|netherrack fire air|"
          "stone lightning_rod air|stone water water[level=8] stone oak_slab[waterlogged=true] oak_slab air|air air")


def stacks(seed):
    rnd = random.Random(seed)
    l = [[k for k in s.split()] for s in STACKS.split("|")]
    w = World()
    for x in range(-32, 32):
        for z in range(-32, 32):
            y, end = -64, rnd.randrange(-10, 50)
            while y < end:
                for n in rnd.choice(l):
                    if n[-1] == "!":                # a stalactite, then what it hangs from
                        n = n[:-1]
                        k = rnd.randrange(1, 12)
                        for i in range(k):
                            a = "%s[vertical_direction=down,thickness=%s]" % (n, "tip" if i == 0 else "base")
                            if y < 60:
                                w.set(x, y, z, K.state(a))
                            y += 1
                        for a in ("stone", rnd.choice(("water", "water[level=3]", "lava", "mud", "air"))):
                            if y < 60:
                                w.set(x, y, z, K.state(a))
                            y += 1
                        continue
                    if y < 60:
                        w.set(x, y, z, K.state(n))
                    y += 1
    return w


def g_stack(i):
    def g(t):
        rnd = random.Random("stack%d" % i)
        t.world(stacks("s%d" % i))
        for k in range(12):
            t.setting(flags=rnd.choice((4, 1, 5)), level=rnd.choice((0, 4)), time=199, light=rnd.choice((0xF0, 0x22)))
            me = (0, rnd.randrange(0, 20), 0)
            t.seed(rnd.randrange(1 << 30), mid(me))
            for _ in range(3):
                animate(t, *me)
            t.dump("stacks %d, round %d" % (i, k))
    return g


def g_calm(which):
    """Whole landscapes, for the sounds that want a certain neighbourhood"""
    def g(t):
        rnd = random.Random(which)
        w, st = World(), K.state
        ys = range(-64, 64)
        for x in range(-32, 32):
            for z in range(-32, 32):
                for y in ys:
                    if which == "sand":
                        n = "sand" if y < 40 + (x // 8 + z // 8) % 2 * 9 and y % 2 else 0
                    elif which == "ice":
                        n = ("water", "ice", 0)[y % 3]
                    elif which == "poplar":
                        n = rnd.choice(("oak_log", "red_poplar_leaves", "red_poplar_leaves", "red_poplar_leaves"))
                    elif which == "books":
                        a, b = (x + 32) % 5, (z + 32) % 5
                        if y % 2:
                            n = 0 if 0 < a < 4 and 0 < b < 4 and rnd.random() < 0.9 else "bookshelf"
                        else:
                            n = "enchanting_table" if a == b == 2 else 0 if 0 < a < 4 and 0 < b < 4 else "bookshelf"
                    else:
                        n = "creaking_heart[creaking_heart_state=awake]" if (x + y + z) % 2 else "pale_oak_log"
                    if n:
                        w.set(x, y, z, CALM.setdefault(n, 0) or CALM.__setitem__(n, st(n)) or CALM[n])
        t.world(w)
        t.setting(flags=12)
        for k in range(4):
            t.seed(rnd.randrange(1 << 30))
            for _ in range({"sand": 10, "ice": 40}.get(which, 2)):
                animate(t, 0, 0, 0)
            t.dump("%s, round %d" % (which, k))
    return g


CALM = {}


def groups():
    l = [("blocks %d" % i, g_break(i)) for i in range(8)]
    ids = sorted(EVENTS)
    for level in (0, 1, 2):
        l += [("events %d to %d, option %d" % (a[0], a[-1], level), g_event(a, level)) for a in (ids[i::9] for i in range(9))]
        l += [("packets of %s and so on, option %d" % (a[0], level), g_packet(a, level)) for a in (K.particles[i::10] for i in range(10))]
        l += [("explosions, option %d" % level, g_blast(level)), ("entities, option %d" % level, g_entity(level))]
    l += [("drips, notes and ores", g_drip), ("campfires", g_camp), ("the limit", g_limit)]
    l += [("random blocks %d" % i, g_zoo(i)) for i in range(12)]
    l += [("stacks %d" % i, g_stack(i)) for i in range(4)]
    l += [(k, g_calm(k)) for k in ("sand", "ice", "poplar", "books", "heart")]
    return l


def begin(t, g):
    t.some = SOME
    t.setting()
    t.world()
    g(t)


SOME = []


def ready():
    global K, SOME
    K = Pack()
    K.particles, K.sounds = K.names("particle_type"), K.names("sound_event")
    K.entities, K.effects, K.biomes = ([K.str(struct.unpack_from("<I", K.b, K.sec[n][0] + size * i)[0])[10:]
                                        for i in range(K.sec[n][1] // size)] for n, size in ((8, 64), (16, 16), (18, 64)))
    SOME = random.Random("some").sample(range(1, len(K.of)), 400)


def record(c):
    """all the calls of all groups -> where each group starts"""
    c.call("_tiles")
    c.call("_items")
    at = []
    for _, g in groups():
        at.append(len(c.recs))
        begin(T(c, False, None), g)
    return at


def write():
    c = Cases()
    record(c)
    with open(CASES, "wb") as f:
        f.write(struct.pack("<2I", len(c.recs), len(c.worlds)))
        f.write(b"".join(c.recs))
        for w in c.worlds:
            f.write(struct.pack("<%dH" % WORLD, *(w or World()).c))
    print("%d calls, %d worlds" % (len(c.recs), len(c.worlds)))


def load():
    global R, F, SIMPLE, RED
    sys.path.insert(0, ROOT + "/test")
    import particle_ref
    R, F, SIMPLE = particle_ref, particle_ref.F, particle_ref.SIMPLE
    RED = [F(1), F(0), F(0), F(1)]


def work(a):
    i, off, look = a
    import mmap
    with open(MADE, "rb") as f:
        c = Cases()
        c.data, c.off = memoryview(mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ)), off
        name, g = groups()[i]
        t = T(c, True, look)
        try:
            begin(t, g)
        except Exception:
            import traceback
            t.out.append("%s: %s" % (name, traceback.format_exc()[-900:]))
        return i, t.out[:4], len(t.out), t.n, t.nsnd, t.made


def main():
    from multiprocessing import Pool
    load()
    c = Cases()
    at = record(c)
    data = open(MADE, "rb").read()
    if open(CASES, "rb").read(8 + 512 * len(c.recs))[8:] != b"".join(c.recs):
        sys.exit("cases.bin is of another version of this script: write it and run t_emit again")
    offs, off, want = [], 0, set(at)
    for i, r in enumerate(c.recs):
        if i in want:
            offs.append(off)
        off = skip(data, off, r)
    assert off == len(data), "made.bin has %d bytes, expected %d" % (len(data), off)
    n = len(K.of)
    tiles = struct.unpack_from("<%dI" % n, data, 0)
    items = []
    for i in range(len(K.items)):
        a = struct.unpack_from("<I8H", data, 4 * n + 8 + 20 * i)
        items.append(list(a[1:1 + a[0]]))
    head = open(R.DUMP, "rb").read(1 << 24)         # the sets of sprites, as test/particle_ref.py has checked them
    w, h = struct.unpack_from("<2I", head, 0)
    o = 8 + w * h * 4
    first = [struct.unpack_from("<2H", head, o + 4 * i) for i in range(len(TYPES))]
    lst = struct.unpack_from("<1024H", head, o + 4 * len(TYPES))
    fixed = {R.T[k]: items[K.items.index(v)] for k, v in (("item_slime", "slime_ball"), ("item_snowball", "snowball"), ("item_cobweb", "cobweb"))}
    look = dict(sets={i: list(lst[a:a + b]) for i, (a, b) in enumerate(first)}, fixed=fixed, tiles=tiles, items=items)
    names = [g[0] for g in groups()]
    pick = [i for i in range(len(names)) if len(sys.argv) < 2 or sys.argv[1] in names[i]]
    bad = total = snds = 0
    made = set()
    with Pool(min(6, os.cpu_count()), load) as pool:
        for i, out, k, m, q, ty in pool.imap_unordered(work, [(i, offs[i], look) for i in pick]):
            total += m
            snds += q
            made |= ty
            bad += k > 0
            if k:
                print("%s: %d differences\n  %s" % (names[i], k, "\n  ".join(out)))
    print("%d groups, %d particles of %d types and %d sounds compared, %d groups differ" % (len(pick), total, len(made), snds, bad))
    if len(pick) == len(names):
        print("never seen:", " ".join(n for i, n in enumerate(TYPES) if i not in made))
    if not bad:                                     # 230 MB, made again in half a minute
        for f in (CASES, MADE, R.DUMP): os.path.exists(f) and os.remove(f)
    sys.exit(bad != 0)


ready()
if __name__ == "__main__":
    write() if sys.argv[1:] == ["write"] else main()
