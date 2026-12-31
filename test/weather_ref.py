"""Rain and snow a second time, written from Horizon's sources (horizon-client-render/src/weather.rs, frame_geometry.rs
weather_geometry, render_tick.rs, horizon-world/src/level/weather.rs, worldgen/biome_temperature.rs), against src/weather.s.
  python3 test/weather_ref.py write     makes build/t_weather/cases.bin for test/t_weather.s
  python3 test/weather_ref.py           checks build/t_weather/made.bin
"""
import ctypes, math, os, random, struct, sys
from emit_ref import Pack

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CASES, MADE = ROOT + "/build/t_weather/cases.bin", ROOT + "/build/t_weather/made.bin"
CMD = struct.Struct("<iI3i2i2I3fqq3dii16f")
assert CMD.size == 160
f32 = lambda v: struct.unpack("<f", struct.pack("<f", v))[0]
u32 = lambda v: v & 0xFFFFFFFF
i32 = lambda v: (v & 0xFFFFFFFF ^ 0x80000000) - 0x80000000
M48 = (1 << 48) - 1
P = Pack()
STATES = [P.state(n) for n in
          ["water"] * 22 + ["water[level=3]", "water[level=8]", "lava", "lava[level=9]", "magma_block", "ice",
           "campfire[lit=true]", "campfire[lit=false]", "soul_campfire[lit=true]", "soul_campfire[lit=false]",
           "campfire[lit=true,waterlogged=true]", "campfire[lit=false,waterlogged=true]", "oak_slab[waterlogged=true]", "stone",
           "grass_block", "snow", "snow[layers=4]", "snow[layers=8]"] + ["air"] * 20 + ["cave_air", "void_air", "short_grass", "seagrass"]]
assert len(STATES) == 64
BN = [P.str(struct.unpack_from("<I", P.b, P.sec[18][0] + 64 * i)[0])[10:] for i in range(P.sec[18][1] // 64)]
BIOMES = [BN.index(n) for n in ("plains", "desert", "snowy_plains", "frozen_ocean", "deep_frozen_ocean", "frozen_ocean", "frozen_peaks",
          "windswept_hills", "taiga", "old_growth_spruce_taiga", "grove", "savanna", "jungle", "deep_frozen_ocean", "ice_spikes")] + [-1]
B = {i: struct.unpack_from("<2f2I", P.b, P.sec[18][0] + 64 * i)[0:0] + struct.unpack_from("<I2fI", P.b, P.sec[18][0] + 64 * i)[1:] for i in BIOMES if i >= 0}


# ---- java.util.Random and StrictMath
def jlog(x):
    r = struct.unpack("<q", struct.pack("<d", x))[0]
    L = [struct.unpack(">d", bytes.fromhex(h))[0] for h in (
        "3fe5555555555593", "3fd999999997fa04", "3fd2492494229359", "3fcc71c51d8e78af", "3fc7466496cb03de",
        "3fc39a09d078c69f", "3fc2f112df3e5244", "3fe62e42fee00000", "3dea39ef35793c76")]
    hi, lo = L[7:]
    hx = r >> 32
    k = (hx >> 20) - 1023
    hx &= 0xFFFFF
    i = hx + 0x95F64 & 0x100000
    x = struct.unpack("<d", struct.pack("<q", (hx | i ^ 0x3FF00000) << 32 | r & 0xFFFFFFFF))[0]
    k += i >> 20
    f = x - 1
    if 0xFFFFF & 2 + hx < 3:
        if f == 0:
            return k * hi + k * lo if k else 0.0
        r = f * f * (0.5 - 0.33333333333333333 * f)
        return k * hi - ((r - k * lo) - f) if k else f - r
    s = f / (2 + f)
    z = s * s
    w = z * z
    r = z * (L[0] + w * (L[2] + w * (L[4] + w * L[6]))) + w * (L[1] + w * (L[3] + w * L[5]))
    if (hx - 0x6147A) | (0x6B851 - hx) > 0:
        h = 0.5 * f * f
        return k * hi - ((h - (s * (h + r) + k * lo)) - f) if k else f - (h - s * (h + r))
    return k * hi - ((s * (f - r) - k * lo) - f) if k else f - s * (f - r)


class Rnd:
    def __init__(s, seed):
        s.s, s.g = (seed ^ 0x5DEECE66D) & M48, None

    def bits(s, n):
        s.s = s.s * 0x5DEECE66D + 11 & M48
        return s.s >> 48 - n

    def i(s, n):
        if n & n - 1 == 0:
            return n * s.bits(31) >> 31
        while True:
            u = s.bits(31)
            r = u % n
            if u - r + n - 1 < 1 << 31:
                return r

    def f(s):
        return s.bits(24) * 2.0 ** -24

    def d(s):
        a = s.bits(26)
        return ((a << 27) + s.bits(27)) * 2.0 ** -53

    def gauss(s):
        if s.g is not None:
            g, s.g = s.g, None
            return g
        while True:
            a, b = 2 * s.d() - 1, 0
            b = 2 * s.d() - 1
            r = a * a + b * b
            if 0 < r < 1:
                m = math.sqrt(-2 * jlog(r) / r)
                s.g = b * m
                return a * m


# ---- the temperature of a place
G = [(1, 1), (-1, 1), (1, -1), (-1, -1), (1, 0), (-1, 0), (1, 0), (-1, 0), (0, 1), (0, -1), (0, 1), (0, -1)]
ROOT3 = math.sqrt(3.0)
SK, UN = 0.5 * (ROOT3 - 1), (3 - ROOT3) / 6


class Simplex:
    def __init__(s, r):
        for _ in range(3):
            r.d()
        p = list(range(256))
        for i in range(256):
            j = i + r.i(256 - i)
            p[i], p[j] = p[j], p[i]
        s.p = p

    def at(s, x, y):
        t = (x + y) * SK
        i, j = math.floor(x + t), math.floor(y + t)
        t = (i + j) * UN
        dx, dy = x - (i - t), y - (j - t)
        a, b = (1, 0) if dx > dy else (0, 1)

        def corner(da, db, u, v):
            c = 0.5 - u * u - v * v - 0.0
            g = G[s.p[i + da + s.p[j + db & 255] & 255] % 12]
            return 0.0 if c < 0 else (c * c) * (c * c) * (g[0] * u + g[1] * v)
        return f32(70.0 * (corner(0, 0, dx, dy) + corner(a, b, dx - a + UN, dy - b + UN)
                           + corner(1, 1, dx - 1 + 2 * UN, dy - 1 + 2 * UN)))


r = Rnd(3456)
FROZEN = [(Simplex(r), q, f32(n / 7.0)) for q, n in ((1.0, 1), (0.5, 2), (0.25, 4))]
HEIGHT, INFO = Simplex(Rnd(1234)), Simplex(Rnd(2345))
C005, C40, C015 = f32(0.05), 40.0, f32(0.15)


def temperature(b, x, y, z, sea=63):
    t, _, flags = B[b]
    if flags & 2:
        v = 0.0
        for n, q, a in FROZEN:
            v = f32(v + f32(a * n.at(x * 0.05 * q, z * 0.05 * q)))
        if f32(v * 7) + INFO.at(x * 0.2, z * 0.2) < 0.3 and INFO.at(x * 0.09, z * 0.09) < 0.8:
            t = f32(0.2)
    if y > sea + 17:
        v = f32(HEIGHT.at(f32(x) / 8, f32(z) / 8) * 8)
        t = f32(t - f32(f32(f32(f32(v + y) - (sea + 17)) * C005) / C40))
    return t


def kind(b, x, y, z, sea=63):
    return 0 if not B[b][2] & 1 else 1 if temperature(b, x, y, z, sea) >= C015 else 2


# ---- the made-up world of the test
class World:
    def __init__(s, salt, base):
        s.salt, s.base = salt, base
        s.sea = -63 if salt & 2 else 63             # every other one is a flat world of a server

    def h(s, x, y, z):
        h = u32(s.salt + x * 0x9E3779B1 + y * 0x85EBCA77 + z * 0xC2B2AE3D)
        h = u32((h ^ h >> 15) * 0x2C1B3C6D)
        return h ^ h >> 12

    def loaded(s, x, z):
        return s.h(x >> 4, 7777, z >> 4) & 7 != 0

    def top(s, x, z):
        return min(max((s.h(x, 9999, z) & 31) + s.base - 16, -64), 320)

    def light(s, x, y, z):
        h = s.h(x ^ 0x55, y, z)
        return (h | (0xF0 if h & 256 else 0)) & 255

    def get(s, x, y, z):
        return STATES[s.h(x, y, z) & 63]

    def biome(s, x, y, z):
        return BIOMES[s.h(x ^ 0x3300, y, z) & 15]

    def kind(s, x, y, z):
        """None without a chunk or a biome"""
        b = s.biome(x, y, z)
        return 0 if not s.loaded(x, z) or b < 0 else kind(b, x, y, z, s.sea)


SNOW = P.state("snow")
RAIN, SMOKE = (P.names("particle_type").index(n) for n in ("rain", "smoke"))
has_weather = lambda c: c["dim"] != 2 and c["flags"] & 3 == 1


def ref_chunk(w, c):
    out, rng, lcg = [], Rnd(c["seed"]), u32(c["seed"])
    for _ in range(c["c"]):
        if rng.i(48):
            continue
        lcg = u32(lcg * 3 + 1013904223)
        v = i32(lcg) >> 2
        x, z = c["a"] * 16 + (v & 15), c["b"] * 16 + (v >> 8 & 15)
        y = w.top(x, z)
        b = w.biome(x, y, z)
        if b < 0:
            continue
        rains = c["rain"] > f32(0.2)
        inside = lambda y: -64 <= y < 320
        rec = lambda *p: P.rec(w.get(*p))
        bits = 0
        if temperature(b, x, y - 1, z, w.sea) < C015 and inside(y - 1) and w.light(x, y - 1, z) & 15 < 10:
            r = rec(x, y - 1, z)
            if r["name"] == "water" and r["props"]["level"] == "0" and any(
                    rec(x + dx, y - 1, z + dz)["fluid"] != 1 for dx, dz in ((-1, 0), (1, 0), (0, -1), (0, 1))):
                bits = 1
        falls = kind(b, x, y - 1, z, w.sea)
        if rains and kind(b, x, y, z, w.sea) == 2 and inside(y) and w.light(x, y, z) & 15 < 10:
            r = rec(x, y, z)
            if (r["air"] or r["name"] == "snow") and w.h(x + SNOW, y, z) >> 5 & 1:
                bits |= 2
        if bits or falls and rains:
            out.append((x, y, z, bits, falls))
    return out, rng.s


def ref_tick(w, c):
    """the particles [(type, position)] and what _se_rain gets"""
    out, sound = [], None
    rain, rad = c["rain"], c["radius"]
    if not has_weather(c) or rain <= 0:
        return out, sound
    bx, by, bz = (math.floor(v) for v in c["eye"])
    rng = Rnd(i64(c["time"] * 312987231))
    d = 2 * rad + 1
    n = int(f32(f32(f32(f32(0.225) * d * d) * rain) * rain))
    if c["parts"] == 1:
        n //= 2
    for _ in range(n):
        x = bx + rng.i(d) - rad
        z = bz + rng.i(d) - rad
        top = w.top(x, z)
        if top <= -64 or abs(top - by) > 10 or w.kind(x, top, z) != 1:
            continue
        sound = x, top - 1, z
        if c["parts"] >= 2:
            break
        dx = rng.d()
        dz = rng.d()
        st = w.get(x, top - 1, z)
        r = P.rec(st)
        hot = r["fluid"] == 2 or r["name"] == "magma_block" or r["name"].endswith("campfire") and r["props"]["lit"] == "true"
        up = max(dx * 0.25 + dz * 0.5 + (st & 3) * 0.125, r["level"] % 16 / 9 if r["fluid"] else 0.0)
        out.append((SMOKE if hot else RAIN, 0, x + dx, top - 1 + up, z + dz, 0.0, 0.0, 0.0))
    return out, sound and (-1, rng.s) + sound + (by, w.top(bx, bz))


i64 = lambda v: (v & (1 << 64) - 1 ^ 1 << 63) - (1 << 63)
i32m = lambda *a: i32(math.prod(a))


def ref_columns(w, c):
    out = [], []
    ex, ey, ez = c["eye"]
    cx, cy, cz = (math.floor(v) for v in c["eye"])
    rad = min(max(c["radius"], 0), 15)
    part, ticks = c["partial"], c["time"]
    for z in range(cz - rad, cz + rad + 1):
        for x in range(cx - rad, cx + rad + 1):
            top = w.top(x, z)
            y0, y1 = max(cy - rad, top), max(cy + rad, top)
            k = w.kind(x, cy, z)
            if y0 == y1 or not k or (x, z) == (cx, cz):
                continue
            light = w.light(x, max(top, cy), z)
            block, sky = light & 15, light >> 4
            a, b = i32(x * x * 3121 + x * 45238971), i32(z * z * 418711 + z * 13761)
            time = f32((ticks & 131071) + part)
            if k == 1:
                speed = f32(3 + Rnd(a ^ b).f())
                t = f32(f32((ticks & 131071) + (a + b & 255)) + part)
                u, v = 0.0, math.fmod(f32(f32(-t / 32) * speed), 32)
            else:
                rng = Rnd(a ^ b)
                u = rng.d()
                du = f32(rng.gauss())
                v = rng.d()
                dv = f32(rng.gauss())
                u = f32(u + f32(f32(time * f32(0.01)) * du))
                v = f32(v + f32(f32(time * dv) * f32(0.001)))
                v = f32(f32(-f32((ticks & 511) + part) / 512) + v)
                block, sky = (block * 3 + 15) // 4, (sky * 3 + 15) // 4
            most = 1.0 if k == 1 else f32(0.8)
            rx, rz = f32(x + 0.5 - ex), f32(z + 0.5 - ez)
            t = min(f32(f32(f32(rx * rx) + f32(rz * rz)) / (rad * rad)), 1.0)
            alpha = f32(f32(most + f32(t * f32(0.5 - most))) * c["level"])
            color = math.floor(f32(alpha * 255)) << 24 | 0xFFFFFF
            far = f32(math.sqrt((x - cx) ** 2 + (z - cz) ** 2))
            hx, hz = f32(-(z - cz) / far) / 2, f32((x - cx) / far) / 2
            out[k - 1].append(((x, z), struct.pack("<9f3I", f32(rx - hx), f32(rz - hz), f32(rx + hx), f32(rz + hz), f32(y0 - ey), f32(y1 - ey),
                              u, f32(f32(y0 * 0.25) + v), f32(f32(y1 * 0.25) + v), color, sky << 4 | block << 12, k - 1)))
    return out[0] + out[1]


# ---- the calls
def matrix(eye, yaw, pitch, fov, aspect):
    """what the camera sees, relative to it: clip = m * v, columns first"""
    f = [-math.sin(yaw) * math.cos(pitch), -math.sin(pitch), math.cos(yaw) * math.cos(pitch)]
    rt = [-math.cos(yaw), 0, -math.sin(yaw)]
    up = [rt[1] * f[2] - rt[2] * f[1], rt[2] * f[0] - rt[0] * f[2], rt[0] * f[1] - rt[1] * f[0]]
    s = 1 / math.tan(fov / 2)
    rows = [[v * s / aspect for v in rt] + [0], [v * s for v in up] + [0], [0, 0, 0, 0.05], f + [0]]
    return [rows[r][c] for c in range(4) for r in range(4)]


def cases():
    rnd = random.Random(5)
    out = []

    def add(op, w, **k):
        c = dict(op=op, salt=w.salt, base=w.base, a=0, b=0, c=0, radius=10, parts=0, dim=0, flags=1, rain=1.0, partial=0.0, level=1.0,
                 time=0, seed=0, eye=(0.0, 0.0, 0.0), vp=None)
        c.update(k)
        for n in ("rain", "partial", "level"):
            c[n] = f32(c[n])
        out.append((w, c))
    place = lambda far: rnd.randrange(-far, far)
    for n in range(8):
        w = World(rnd.getrandbits(32) | 1, 0)
        for _ in range(400):
            far = rnd.choice((100, 5000, 29999000))
            add(rnd.randrange(2), w, a=place(far), b=rnd.choice((rnd.randrange(-64, 320), rnd.randrange(70, 200))), c=place(far),
                rain=rnd.choice((0.2, 0.21, 1, 1)), dim=n % 4, flags=(1, 3, 1, 1)[n % 4])
    for n in range(160):                            # _wx_chunk
        w = World(rnd.getrandbits(32) | 1, rnd.choice((-56, 63, 78, 90, 120, 200, 312)))
        add(2, w, a=place(1800000), b=place(300), c=rnd.choice((0, 3, 3, 1000, 1000, 1000)), rain=rnd.choice((0, 0.2, 0.21, 1, 1)), seed=rnd.getrandbits(47))
    for n in range(120):                            # _wx_tick
        w = World(rnd.getrandbits(32) | 1, rnd.choice((-56, 63, 78, 100)))
        add(3, w, radius=rnd.choice((3, 5, 10, 10, 15)), parts=n % 3 if n % 5 else 0, rain=rnd.choice((0, 0.01, 0.4, 0.77, 1, 1)),
            dim=rnd.choice((0, 0, 0, 3, 2, 1)), flags=rnd.choice((1, 1, 1, 1, 0, 3)), time=rnd.choice((n, rnd.getrandbits(40), -n * 7)),
            eye=(rnd.uniform(-900, 900), w.base + rnd.uniform(-20, 20), rnd.uniform(-9e6, 9e6)))
    for n in range(24):                             # _wx_columns, some with a second and third look at the same world
        w = World(rnd.getrandbits(32) | 1, rnd.choice((-56, 63, 78, 100, 180)))
        far = rnd.choice((50, 3000, 2.9e7))
        eye = rnd.uniform(-far, far), w.base + rnd.uniform(-12, 12), rnd.uniform(-far, far)
        if n == 3:
            eye = -17.0, 70.0, 32.0
        rad = rnd.choice((0, 1, 5, 5, 10, 10, 20))
        t = rnd.choice((rnd.randrange(100000), 131071, 131072 * 5 + 17, rnd.getrandbits(45), -5))
        k = dict(radius=rad, time=t, eye=eye)
        add(4, w, partial=rnd.random(), level=1, **k)
        add(4, w, partial=0.999, level=rnd.random(), **{**k, "time": t + 1})
        add(4, w, partial=0.5, level=rnd.choice((0.3, 1)), **{**k, "eye": (eye[0] + 1.3, eye[1] + rnd.choice((0, 1.1)), eye[2] - 2.2)})
        add(4, w, partial=0.25, vp=matrix(eye, rnd.uniform(0, 7), rnd.uniform(-1.5, 1.5), 1.22, 1.78), **k)
    return out


def main():
    cs = cases()
    if sys.argv[1:] == ["write"]:
        with open(CASES, "wb") as f:
            f.write(struct.pack("<64I16i", *STATES, *BIOMES))
            for w, c in cs:
                f.write(CMD.pack(c["op"], c["salt"], c["a"], c["b"], c["c"], c["radius"], c["parts"], c["dim"], c["flags"], c["rain"], c["partial"],
                                 c["level"], c["time"], c["seed"], *c["eye"], int(c["vp"] is not None), c["base"], *(c["vp"] or [0.0] * 16)))
        return 0
    d, at, bad, n = open(MADE, "rb").read(), 0, 0, dict.fromkeys(
        ("kind 0", "kind 1", "kind 2", "rained on", "dry", "precipitation", "ice", "snow layers", "draws", "splashes", "smoke", "sounds", "rain", "snow", "left out", "seen"), 0)

    def wrong(*a):
        nonlocal bad
        bad += 1
        if bad < 12:
            print(*[str(v)[:300] for v in a])
    for w, c in cs:
        size, = struct.unpack_from("<Q", d, at)
        got = d[at + 8:at + 8 + size]
        at += 8 + size
        op = c["op"]
        if op == 0:
            want = w.kind(c["a"], c["b"], c["c"])
            n["kind %d" % want] += 1
            if got != struct.pack("<Q", want):
                wrong("kind", c, want, got)
        elif op == 1:
            p = c["a"], c["b"], c["c"]
            want = int(has_weather(c) and c["rain"] > f32(0.2) and w.light(*p) >> 4 == 15 and w.top(p[0], p[2]) <= p[1] and w.kind(*p) == 1)
            n["rained on" if want else "dry"] += 1
            if got != struct.pack("<Q", want):
                wrong("rain at", c, want, got)
        elif op == 2:
            want, s = ref_chunk(w, c)
            n["draws"] += c["c"]
            n["precipitation"] += len(want)
            n["ice"] += sum(v[3] & 1 for v in want)
            n["snow layers"] += sum(v[3] >> 1 for v in want)
            if got != b"".join(struct.pack("<5q", *v) for v in want) + struct.pack("<Q", s):
                wrong("chunk", c, want, struct.unpack("<%dq" % (size // 8), got))
        elif op == 3:
            want, s = ref_tick(w, c)
            n["splashes"] += len(want)
            n["smoke"] += sum(v[0] == SMOKE for v in want)
            n["sounds"] += s is not None
            if got != b"".join(struct.pack("<2q6d", *v) for v in want) + (struct.pack("<7q", *s) if s else b""):
                wrong("tick", c, len(want), s, size, struct.unpack("<%dq" % (size // 8), got)[-7:])
        else:
            want = ref_columns(w, c)
            count, = struct.unpack_from("<Q", got)
            have = [got[8 + 48 * i:56 + 48 * i] for i in range(count)]
            if c["vp"] is None:
                n["rain"] += sum(v[1][44] == 0 for v in want)
                n["snow"] += sum(v[1][44] == 1 for v in want)
                if have != [v for _, v in want]:
                    k = next((i for i, (a, b) in enumerate(zip(have, want)) if a != b[1]), -1)
                    wrong("columns", c, count, len(want), k, k >= 0 and (struct.unpack("<9f3I", have[k]), want[k][0], struct.unpack("<9f3I", want[k][1])))
                continue
            i, m = 0, c["vp"]                       # the same in the same order, less what lies outside
            for _, v in want:
                if i < count and have[i] == v:
                    i += 1
                    n["seen"] += 1
                    continue
                n["left out"] += 1
                x0, z0, x1, z1, y0, y1 = struct.unpack_from("<6f", v)
                clip = [[m[r] * x + m[4 + r] * y + m[8 + r] * z + m[12 + r] for r in range(4)] for x, z in ((x0, z0), (x1, z1)) for y in (y0, y1)]
                if not any(all(s * p[a] > p[3] for p in clip) for a in (0, 1) for s in (1, -1)):
                    wrong("left out although seen", c, struct.unpack_from("<6f", v))
            if i != count:
                wrong("more than there are", c, i, count)
    if at != len(d):
        wrong("length", at, len(d))
    print("weather: %d calls, %d wrong; " % (len(cs), bad) + ", ".join("%s %d" % v for v in n.items()))
    return bad > 0


if __name__ == "__main__":
    sys.exit(main())
