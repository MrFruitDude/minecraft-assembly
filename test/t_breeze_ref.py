"""The numbers of test/t_breeze.s: Horizon's breeze (mobs/breeze.rs, mobs/monster_brain.rs) written down a second
time from the Rust source, on the same stand-ins as test/stub_hostile.s and the same driver as t_breeze.s.

    python3 test/t_breeze_ref.py                prints the tables between the marks in t_breeze.s
    python3 test/t_breeze_ref.py trace SCENE    prints every tick's words, as BZ_TRACE=SCENE makes the test do

Memories are kept as the Rust keeps them (a value and a time to live); the words compared are derived from that.
"""
import math
import struct
import sys

M48 = (1 << 48) - 1
M64 = (1 << 64) - 1
NEVER = 1 << 62


def f32(x):
    return struct.unpack("<f", struct.pack("<f", x))[0]


def bits32(x):
    return struct.unpack("<I", struct.pack("<f", x))[0]


def bits64(x):
    return struct.unpack("<Q", struct.pack("<d", x))[0]


def u32(x):
    return x & 0xFFFFFFFF


class Random:
    """java.util.Random (LegacyRandom)."""

    def __init__(self, seed):
        self.s = (seed ^ 0x5DEECE66D) & M48
        self.cache = None

    def bits(self, n):
        self.s = (self.s * 0x5DEECE66D + 11) & M48
        v = self.s >> (48 - n)
        return v

    def below(self, n):
        if n & (n - 1) == 0:
            return (n * self.bits(31)) >> 31
        while True:
            b = self.bits(31)
            v = b % n
            if b - v + (n - 1) < 1 << 31:
                return v

    def float(self):
        return self.bits(24) * 2.0**-24

    def double(self):
        a = self.bits(26)
        return ((a << 27) + self.bits(27)) * 2.0**-53

    def boolean(self):
        return self.bits(1) != 0

    def gaussian(self):
        if self.cache is not None:
            v, self.cache = self.cache, None
            return v
        while True:
            x = 2.0 * self.double() - 1.0
            y = 2.0 * self.double() - 1.0
            r = x * x + y * y
            if r < 1.0 and r != 0.0:
                break
        m = math.sqrt(-2.0 * math.log(r) / r)
        self.cache = y * m
        return x * m


# ---- trig.rs
SCALE = 10430.378350470453
TABLE = [f32(math.sin(i / SCALE)) for i in range(65536)]
TABLE[0], TABLE[16384], TABLE[32768], TABLE[49152] = 0.0, 1.0, 0.0, -1.0
D2R = struct.unpack("<f", struct.pack("<I", 0x3C8EFA35))[0]
R2D = struct.unpack("<f", struct.pack("<I", 0x42652EE0))[0]
PI32 = f32(math.pi)


def tsin(a):
    if a >= 0.0:
        return TABLE[int(a * SCALE + 0.5) & 65535]
    return -TABLE[int(-a * SCALE + 0.5) & 65535]


def tcos(a):
    return TABLE[int(abs(a) * SCALE + 16384.0 + 0.5) & 65535]


def direction(pitch, yaw):
    yr = f32(f32(-yaw * D2R) - PI32)
    cy, sy = tcos(yr), tsin(yr)
    pr = f32(-pitch * D2R)
    cp, sp = -tcos(pr), tsin(pr)
    return (f32(sy * cp), sp, f32(cy * cp))


ATHI = [4.63647609000806093515e-01, 7.85398163397448278999e-01, 9.82793723247329054082e-01, 1.57079632679489655800e00]
ATLO = [2.26987774529616870924e-17, 3.06161699786838301793e-17, 1.39033110312309984516e-17, 6.12323399573676603587e-17]
AT = [
    3.33333333333329318027e-01, -1.99999999998764832476e-01, 1.42857142725034663711e-01, -1.11111104054623557880e-01,
    9.09088713343650656196e-02, -7.69187620504482999495e-02, 6.66107313738753120669e-02, -5.83357013379057348645e-02,
    4.97687799461593236017e-02, -3.65315727442169155270e-02, 1.62858201153657823623e-02,
]


def fatan(x):
    hx = bits64(x) >> 32
    neg = hx >> 31
    ix = hx & 0x7FFFFFFF
    if ix >= 0x44100000:
        v = ATHI[3] + ATLO[3]
        return -v if neg else v
    i = -1
    if ix < 0x3FDC0000:
        if ix < 0x3E200000:
            return x
    else:
        x = abs(x)
        if ix < 0x3FE60000:
            i, x = 0, (2.0 * x - 1.0) / (2.0 + x)
        elif ix < 0x3FF30000:
            i, x = 1, (x - 1.0) / (x + 1.0)
        elif ix < 0x40038000:
            i, x = 2, (x - 1.5) / (1.0 + 1.5 * x)
        else:
            i, x = 3, -1.0 / x
    z = x * x
    w = z * z
    s1 = z * (AT[0] + w * (AT[2] + w * (AT[4] + w * (AT[6] + w * (AT[8] + w * AT[10])))))
    s2 = w * (AT[1] + w * (AT[3] + w * (AT[5] + w * (AT[7] + w * AT[9]))))
    if i < 0:
        return x - x * (s1 + s2)
    v = ATHI[i] - ((x * (s1 + s2) - ATLO[i]) - x)
    return -v if neg else v


def fatan2(y, x):
    pi, pi_lo, half = 3.14159265358979311598e00, 1.22464679914735320717e-16, 1.57079632679489655800e00
    if x == 1.0:
        return fatan(y)
    yneg, xneg = bits64(y) >> 63, bits64(x) >> 63
    if y == 0.0:
        return y if not xneg else (-pi if yneg else pi)
    if x == 0.0:
        return -half if yneg else half
    k = (((bits64(y) >> 32) & 0x7FFFFFFF) - ((bits64(x) >> 32) & 0x7FFFFFFF)) >> 20
    if k > 60:
        z = half + 0.5 * pi_lo
    elif xneg and k < -60:
        z = 0.0
    else:
        z = fatan(abs(y / x))
    if not xneg:
        return -z if yneg else z
    return (z - pi_lo) - pi if yneg else pi - (z - pi_lo)


PRIME, BASIS = 0x100000001B3, 0xCBF29CE484222325


def fnv(h, words):
    for v in words:
        h = (h ^ v) * PRIME & M64
    return h


SOUNDS = "idle_ground idle_air inhale shoot charge jump land slide whirl deflect".split()


# ---- blocks: the shapes the scenes use
FULL = [(0.0, 0.0, 0.0, 1.0, 1.0, 1.0)]
SHAPES = {
    "stone": FULL,
    "magma": FULL,
    "slab": [(0.0, 0.0, 0.0, 1.0, 0.5, 1.0)],
    "honey": [(0.0625, 0.0, 0.0625, 0.9375, 0.9375, 0.9375)],
    "cactus": [(0.0625, 0.0, 0.0625, 0.9375, 0.9375, 0.9375)],
    "water": [],
    "wall": [(0.25, 0.0, 0.25, 0.75, 1.5, 0.75), (0.0, 0.0, 0.3125, 1.0, 1.5, 0.6875)],
}
DANGEROUS = {"magma", "cactus"}
EPS = 1.0e-7
KINDS = ["stone", "slab", "magma", "honey", "cactus", "water", "wall"]
# patches: kind and the box of cells it fills; one list per value of a scene's PATCH
PATCHES = [
    [],
    [("slab", 4, 0, -32, 31, 0, 31)],
    [("magma", 6, -1, -32, 31, -1, 31)],
    [("honey", -3, 0, -3, 3, 0, 3)],
    [("cactus", 12, 0, -32, 20, 0, 31), ("cactus", -20, 0, -32, -12, 0, 31)],
    [("stone", -4, 3, -4, 4, 3, 4)],
    [("water", -8, 2, -8, 8, 3, 8)],
    [("stone", -32, -30, -32, 31, -1, 31), ("stone", -32, 24, -32, 31, 24, 31)],
    # roofs one, four and five blocks up, and one of six over all of them
    [("stone", -32, 1, -32, -3, 1, 31), ("stone", 3, 4, -32, 31, 4, 31), ("stone", -2, 5, -32, 2, 5, 31),
     ("stone", -32, 6, -32, 31, 6, 31)],
    [("stone", 3, 14, -32, 31, 14, 31)],
    [("wall", 3, 0, -32, 31, 0, 31)],
    [("stone", -32, 0, -32, 31, 2, 31)],
]


class World:
    def __init__(self, patch):
        self.b = {}
        for x in range(-32, 32):
            for z in range(-32, 32):
                self.b[x, -1, z] = "stone"
        for kind, x0, y0, z0, x1, y1, z1 in PATCHES[patch]:
            for x in range(x0, x1 + 1):
                for y in range(y0, y1 + 1):
                    for z in range(z0, z1 + 1):
                        self.b[x, y, z] = kind

    def get(self, x, y, z):
        return self.b.get((x, y, z))

    def clip_down_up(self, p, dy):
        """clip_block straight down or up: traverse_blocks, then VoxelShape.clip in each cell."""
        x, y, z = p
        ty = y + dy
        d = ty - y
        first = math.floor(y + -1e-7 * (ty - y))
        last = math.floor(ty + -1e-7 * (y - ty))
        cx, cz = math.floor(x), math.floor(z)
        step = 1 if dy > 0 else -1
        for cy in range(first, last + step, step):
            boxes = SHAPES.get(self.get(cx, cy, cz), [])
            if not boxes:
                continue
            ny = y + d * 0.001
            lx, ly, lz = x - cx, ny - cy, z - cz
            if any(b[0] <= lx < b[3] and b[1] <= ly < b[4] and b[2] <= lz < b[5] for b in boxes):
                return ny
            best = 1.0
            hit = False
            for b in boxes:
                plane = (b[1] if d > 0 else b[4]) + cy
                t = (plane - y) / d
                if (
                    0.0 < t < best
                    and b[0] + cx - EPS < x < b[3] + cx + EPS
                    and b[2] + cz - EPS < z < b[5] + cz + EPS
                ):
                    best, hit = t, True
            if hit:
                return y + d * best
        return None


# ---- the brain
class Slot:
    def __init__(self):
        self.v, self.ttl = None, NEVER

    def tick(self):
        if self.v is not None and self.ttl != NEVER:
            if self.ttl < 1:
                self.clear()
            else:
                self.ttl -= 1

    def set(self, v, ttl=NEVER):
        self.v, self.ttl = v, ttl

    def clear(self):
        self.v, self.ttl = None, NEVER

    def has(self):
        return self.v is not None

    def left(self):
        return 0 if self.v is None else self.ttl + 1


STANDING, SHOOTING, INHALING, JUMPING, SLIDING = range(5)
EYE = None  # set from the entity type: see main
TIMED = "shoot charge recover shootcd jumpcd inhale".split()
OTHER = "target since hurt near walk jt leaving".split()


def dist2(a, b):
    x, y, z = a[0] - b[0], a[1] - b[1], a[2] - b[2]
    return x * x + y * y + z * z


def floor3(p):
    return tuple(math.floor(v) for v in p)


class Breeze:
    WIDTH, HEIGHT, EYE = f32(0.6), f32(1.77), f32(1.3452)
    FOLLOW, GRAV = 24.0, 0.08

    def __init__(self, scene, world, seed, eid):
        self.sc, self.w = scene, world
        self.r = Random(seed)
        self.level = Random(seed * 7 + 1)
        self.id = eid
        self.pos, self.vel = (scene.sx + 0.5, float(scene.floor), scene.sz + 0.5), (0.0, 0.0, 0.0)
        self.yaw = self.pitch = self.body = self.pyaw = 0.0
        self.log = self.args = BASIS
        self.fall = 0.0
        self.ground = True
        self.water = self.lava = False
        self.depth = 0.0
        self.pose = self.seen_pose = STANDING
        self.age = 0
        self.m = {k: Slot() for k in TIMED + OTHER}
        self.last_damage = None
        self.brain = False
        self.activity = "fight"
        self.positives = 0
        self.cool = 0
        self.run = {k: None for k in ("swim", "slide", "nothing", "shoot", "jump")}
        self.jumped = False
        self.sounds = 0
        self.shots, self.spread, self.way = 0, 0.0, (0.0, 0.0, 0.0)
        self.whirl = 0
        self.amb = 0
        self.anim = [None] * 6
        self.creates = self.starts = self.stops = 0
        self.goal = None
        self.timer = 0
        self.idle = True
        self.stuck = False
        self.reached_flag = True

    # -- what the stand-ins answer
    def info(self, who):
        if who == 1:
            p = self.sc.player
            return p, self.sc.pyaw, (p[1] + 1.8) - p[1], bool(self.sc.vehicle)
        return self.sc.golem, 30.0, (self.sc.golem[1] + float(f32(2.7))) - self.sc.golem[1], self.sc.seated

    def can_attack(self, who):
        if who == 1:
            return not self.sc.creative
        return self.sc.golem_alive

    def attackable(self, who):
        if not self.can_attack(who):
            return False
        if self.m["target"].v == who:
            return dist2(self.info(who)[0], self.pos) <= max(self.FOLLOW, 2.0) ** 2 and self.sc.see
        return self.sc.see

    def rand_near(self, h):
        x = self.r.below(2 * h + 1) - h
        z = self.r.below(2 * h + 1) - h
        if x == 0 and z == 0:
            return None
        return (self.pos[0] + x, self.pos[1], self.pos[2] + z)

    def arg(self, *words):
        self.args = fnv(self.args, words)

    def argv(self, p):
        self.arg(*map(bits64, p))

    def create_path(self, goal):
        self.arg(0)
        self.creates += 1
        self.goal = goal
        p = self.sc.path
        if p == 0 or p == 3 and self.creates % 2 == 0:
            return None
        return p == 1

    def play(self, name, volume=1.0, pitch=1.0, up=0.0):
        self.sounds += 1
        x, y, z = self.pos
        self.log = fnv(self.log, (
            SOUNDS.index(name), bits32(volume) | bits32(pitch) << 32, bits64(x), bits64(y + up), bits64(z), 0, 0, 0))

    # -- helpers
    def floats(self):
        return self.depth > self.EYE or self.lava

    def begin(self, name, lo, hi):
        self.run[name] = self.now + lo + self.level.below(hi + 1 - lo)

    def manhattan(self):
        a, b = self.m["walk"].v[0], floor3(self.pos)
        return sum(abs(a[i] - b[i]) for i in range(3)) <= self.m["walk"].v[1]

    def look_at(self, at):
        xd, yd, zd = at[0] - self.pos[0], at[1] - (self.pos[1] + self.EYE), at[2] - self.pos[2]
        sd = math.sqrt(xd * xd + zd * zd)
        self.pitch = f32(-(math.atan2(yd, sd) * R2D))
        yaw = f32(f32(math.atan2(zd, xd) * R2D) - 90.0)
        if yaw >= 180.0:
            yaw = f32(yaw - 360.0)
        if yaw < -180.0:
            yaw = f32(yaw + 360.0)
        self.yaw = self.body = self.pyaw = yaw

    def behind(self, who):
        p, yaw, _, _ = self.info(who)
        view = f32(f32(yaw + 180.0) + f32(f32(f32(self.r.gaussian()) * 90.0) / 2.0))
        r = f32(4.0 + f32(self.r.float() * 4.0))
        d = direction(0.0, view)
        return tuple(p[i] + d[i] * r for i in range(3))

    def line(self, to):
        if math.sqrt(dist2(to, self.pos)) > 50.0:
            return False
        self.argv(self.pos)
        self.argv(to)
        self.arg(0)
        return self.sc.see

    def look_around(self):
        """brain.rs living_near: everything whose box meets its own, grown by the follow range"""
        half, r = float(self.WIDTH) * 0.5, self.FOLLOW
        x, y, z = self.pos
        self.argv((x - half - r, y - r, z - half - r))
        self.argv((x + half + r, y + float(self.HEIGHT) + r, z + half + r))

    # -- Brain.tick
    def brain_tick(self):
        if not self.brain:
            self.sensors = [self.r.below(20) for _ in range(4)]
            self.order = Random(self.id)
            self.kids = ["nothing", "stroll"]
            self.brain = True
        for s in self.m.values():
            s.tick()
        for i in range(4):
            self.sensors[i] -= 1
            if self.sensors[i] > 0:
                continue
            self.sensors[i] = 20
            if i == 1:
                if self.last_damage and self.age - self.last_damage[1] <= 40:
                    self.m["hurt"].set(self.last_damage[1])
                else:
                    self.m["hurt"].clear()
            if i == 3:
                found = None
                self.look_around()
                near = [(dist2(self.sc.player, self.pos), 1, 1)]   # by distance, then mobs before the player
                if self.sc.golem and self.sc.golem_alive:
                    near.append((dist2(self.sc.golem, self.pos), 0, 2))
                for _, _, who in sorted(near):
                    if self.attackable(who):
                        found = who
                        break
                self.m["near"].set(found) if found else self.m["near"].clear()
        fight = self.activity == "fight"
        m = self.m
        # starts, by priority
        if self.run["swim"] is None and self.floats():
            self.begin("swim", 60, 60)
        if fight:
            self.stop_attacking()
            self.shoot_start()
            self.jump_start()
            self.when_stuck()
            self.slide()
        else:
            self.start_attacking(m["near"].v)
            by = None
            if m["hurt"].has() and self.last_damage and self.last_damage[1] == m["hurt"].v:
                by = self.last_damage[0]
            self.start_attacking(by)
            self.sink_start()
            if self.run["nothing"] is None:
                self.run_one()
        # ticks
        if self.run["swim"] is not None:
            if self.now > self.run["swim"] or not self.floats():
                self.run["swim"] = None
            elif self.r.float() < f32(0.8):
                self.jumped = True
        self.shoot_tick()
        self.sink_tick()
        self.jump_tick()
        if self.run["nothing"] is not None and self.now > self.run["nothing"]:
            self.run["nothing"] = None
        self.activity = "fight" if m["target"].has() and not m["walk"].has() else "idle"

    def start_attacking(self, who):
        if self.m["target"].has() or who is None or not self.can_attack(who):
            return
        self.m["target"].set(who)
        self.m["since"].clear()

    def stop_attacking(self):
        m = self.m
        who = m["target"].v
        if who is None:
            return
        tired = m["since"].has() and self.now - m["since"].v > 200
        if self.attackable(who):
            self.positives = 100
            lost = False
        else:
            self.positives -= 1
            lost = self.positives < 0
        if not self.can_attack(who) or tired or lost:
            m["target"].clear()

    def run_one(self):
        keyed = []
        for k in self.kids:
            r = self.order.float()
            keyed.append((-(r if k == "nothing" else math.sqrt(r)), k))
        keyed.sort(key=lambda e: e[0])
        self.kids = [k for _, k in keyed]
        for k in self.kids:
            if k == "nothing":
                self.begin("nothing", 20, 100)
                return
            if self.m["walk"].has():
                continue
            self.arg(7)
            p = self.rand_near(10)
            if p:
                self.m["walk"].set((floor3(p), 0))
            return

    def shoot_start(self):
        m = self.m
        if self.run["shoot"] is not None or not m["target"].has() or not m["shoot"].has():
            return
        if any(m[k].has() for k in ("shootcd", "charge", "recover", "walk", "jt")) or self.pose != STANDING:
            return
        if not dist2(self.info(m["target"].v)[0], self.pos) < 256.0:
            m["shoot"].clear()
            return
        self.begin("shoot", 20, 20)
        self.pose = SHOOTING
        m["charge"].set(True, 15)
        self.play("inhale")

    def shoot_tick(self):
        m = self.m
        if self.run["shoot"] is None:
            return
        if self.now > self.run["shoot"] or not m["target"].has() or not m["shoot"].has():
            self.run["shoot"] = None
            if self.pose == SHOOTING:
                self.pose = STANDING
            m["shootcd"].set(True, 10)
            m["shoot"].clear()
            return
        p, _, height, rides = self.info(m["target"].v)
        self.look_at(p)
        if m["charge"].has() or m["recover"].has():
            return
        m["recover"].set(True, 4)
        firing = self.pos[1] + self.HEIGHT / 2.0 + f32(0.3)
        self.way = (
            p[0] - self.pos[0],
            p[1] + height * (0.8 if rides else 0.3) - firing,
            p[2] - self.pos[2],
        )
        self.shots += 1
        self.spread = 5.0 - self.sc.difficulty * 4.0
        self.play("shoot", 1.5)

    def jump_start(self):
        m = self.m
        if self.run["jump"] is not None or not m["target"].has():
            return
        if m["jumpcd"].has() or m["shoot"].has() or m["walk"].has() or not self.can_jump():
            return
        self.begin("jump", 200, 200)
        if not m["inhale"].has():
            m["inhale"].set(True, 10)
        self.pose = INHALING
        self.play("charge")
        self.look_at(tuple(v + 0.5 for v in m["jt"].v))

    def can_jump(self):
        m = self.m
        if not self.ground and not self.water or self.floats():
            return False
        if m["jt"].has():
            return True
        who = m["target"].v
        p = self.info(who)[0]
        if dist2(p, self.pos) >= self.FOLLOW * self.FOLLOW:
            m["target"].clear()
            return False
        if f32(f32(math.sqrt(dist2(p, self.pos))) - 4.0) <= 0.0:
            return False
        x, y, z = floor3(self.pos)
        if self.w.get(x, y, z) == "honey":
            return False
        if any(self.w.get(x, y + i, z) not in (None, "water") for i in range(1, 5)):
            return False
        b = self.behind(who)
        hit = self.w.clip_down_up(b, -10.0)
        if hit is None:
            hit = self.w.clip_down_up(b, 10.0)
        if hit is None:
            return False
        t = (math.floor(b[0]), math.floor(hit) + 1, math.floor(b[2]))
        if self.w.get(t[0], t[1] - 1, t[2]) in DANGEROUS:
            return False
        c = tuple(v + 0.5 for v in t)
        if not self.line(c) and not self.line((c[0], c[1] + 4.0, c[2])):
            return False
        m["jt"].set(t)
        return True

    def jump_tick(self):
        m = self.m
        if self.run["jump"] is None:
            return
        if self.now > self.run["jump"] or self.pose == STANDING or m["jumpcd"].has():
            self.run["jump"] = None
            if self.pose in (JUMPING, INHALING):
                self.pose = STANDING
            m["jt"].clear()
            m["inhale"].clear()
            m["leaving"].clear()
            return
        if not self.water:
            m["leaving"].clear()
        if not m["inhale"].has() and self.pose == INHALING:
            t = m["jt"].v
            v = self.leap((t[0] + 0.5, float(t[1]), t[2] + 0.5)) if t else None
            if v is None:
                self.pose = STANDING
                return
            if self.water:
                m["leaving"].set(True)
            self.play("jump")
            self.pose = JUMPING
            self.yaw = self.body
            self.vel = v
            return
        if self.pose == JUMPING and (self.ground or self.water and not m["leaving"].has()):
            self.play("land")
            self.pose = STANDING
            m["jumpcd"].set(True, 2 if m["hurt"].has() else 10)
            m["shoot"].set(True, 100)

    def leap(self, target):
        angles = [40, 55, 60, 75, 80]
        for i in range(5, 1, -1):
            j = self.r.below(i)
            angles[i - 1], angles[j] = angles[j], angles[i - 1]
        top = f32(f32(0.058333334) * self.FOLLOW)
        x, z = target[0] - self.pos[0], target[2] - self.pos[2]
        n = math.sqrt(x * x + z * z)
        x, z = (0.0, 0.0) if n < 9.999999747378752e-6 else (x / n, z / n)
        d = (target[0] - x * 0.5 - self.pos[0], target[1] - self.pos[1], target[2] - z * 0.5 - self.pos[2])
        xz = fatan2(d[2], d[0])
        r2 = d[0] * d[0] + d[2] * d[2]
        r = math.sqrt(r2)
        for a in angles:
            rad = f32(f32(a * PI32) / 180.0)
            c, s = math.cos(rad), math.sin(rad)
            v2 = r2 * self.GRAV / (r * math.sin(f32(2.0 * rad)) - 2.0 * d[1] * (c * c))
            if v2 < 0.0:
                continue
            v = math.sqrt(v2)
            if v > top:
                continue
            k = f32(0.95)
            x, y, z = v * c * math.cos(xz) * k, v * s * k, v * c * math.sin(xz) * k
            if self.sc.boost:   # breeze.rs: the jump boost goes on top, by the share of the way that leads up
                n = math.sqrt(x * x + y * y + z * z)
                y += (0.0 if n < 9.999999747378752e-6 else y / n) * f32(f32(0.1) * self.sc.boost)
            return x, y, z
        return None

    def when_stuck(self):
        m = self.m
        if not m["target"].has() or any(m[k].has() for k in ("inhale", "jt", "walk", "shoot")):
            return
        if not self.water and not self.sc.lev:
            return
        self.level.below(1)
        m["shoot"].set(True, 60)

    def slide(self):
        m = self.m
        if not m["target"].has() or any(m[k].has() for k in ("walk", "jumpcd", "shoot")):
            return
        if not self.ground or self.water or self.pose != STANDING:
            return
        self.level.below(1)
        who = m["target"].v
        p = self.info(who)[0]
        c = tuple(math.floor(v) + 0.5 for v in self.pos)
        x, y, z = (p[i] - c[i] for i in range(3))
        to = None
        if x * x + z * z < 16.0 and abs(y) < 10.0:
            self.argv(p)
            self.arg(5)
            away = self.rand_near(5)
            if away and self.line(away) and dist2(p, away) > dist2(p, self.pos):
                to = away
        if to is None:
            if self.r.boolean():
                to = self.behind(who)
            else:
                d = tuple(p[i] - self.pos[i] for i in range(3))
                a = self.r.double()
                n = math.sqrt(d[0] * d[0] + d[1] * d[1] + d[2] * d[2])
                k = n - (8.0 + a * -4.0)
                d = tuple(v / n for v in d) if n >= 9.999999747378752e-6 else (0.0, 0.0, 0.0)
                to = tuple(self.pos[i] + d[i] * k for i in range(3))
        m["walk"].set((floor3(to), 1))

    def sink_start(self):
        m = self.m
        if self.run["slide"] is not None or not m["walk"].has():
            return
        if self.cool > 0:
            self.cool -= 1
            return
        if self.manhattan():
            m["since"].clear()
            m["walk"].clear()
            return
        goal = m["walk"].v[0]
        path = self.create_path(goal)
        if path:
            m["since"].clear()
        elif not m["since"].has():
            m["since"].set(self.now)
        if path is None:
            self.arg(10, 7)
            self.argv((goal[0] + 0.5, float(goal[1]), goal[2] + 0.5))
            self.arg(bits64(f32(math.pi / 2)))
            if self.sc.path == 3:  # the stand-in's random step: a block further on both axes
                path = self.create_path(floor3((goal[0] + 0.5 + 1.0, float(goal[1]), goal[2] + 0.5 + 1.0)))
        if path is None:
            m["walk"].clear()
            return
        self.begin("slide", 20, 40)
        self.starts += 1
        self.arg(bits64(f32(0.6)))
        self.timer = 7
        self.idle = False
        self.stuck = False
        self.play("slide", up=float(self.HEIGHT) * 0.5)
        self.pose = SLIDING

    def sink_tick(self):
        m = self.m
        if self.run["slide"] is None:
            return
        if self.now <= self.run["slide"] and m["walk"].has() and not self.idle and not self.manhattan():
            return
        self.run["slide"] = None
        if m["walk"].has() and not self.manhattan() and self.stuck:
            self.cool = self.level.below(40)
        self.stops += 1
        self.timer = 0
        self.idle = True
        m["walk"].clear()
        self.pose = STANDING
        if m["target"].has():
            m["shoot"].set(True, 60)

    # -- the tick around it
    def tick(self, now):
        self.now = now
        floor = float(self.sc.floor)
        if self.pose not in (JUMPING, SLIDING):
            self.r.below(1)
        if self.whirl == 0:
            self.whirl = self.r.below(80) + 1
        else:
            self.whirl -= 1
        if self.whirl == 0:
            pitch = f32(f32(0.7) + f32(f32(0.4) * self.r.float()))
            volume = f32(f32(0.8) + f32(f32(0.2) * self.r.float()))
            self.play("whirl", volume, pitch)
        roll = self.r.below(1000)
        t = self.amb
        self.amb += 1
        if roll < t:
            self.amb = -80
            if not (self.m["target"].has() and self.ground):
                self.play("idle_ground" if self.ground else "idle_air")
        self.age += 1
        fall, before = self.fall, self.pos[1]
        self.brain_tick()
        # the driver's world: the body turns on; a slide arrives or gets stuck after some ticks, a jump flies, everything else falls
        self.yaw = f32(self.yaw + 1.0)
        if self.timer > 0:
            self.timer -= 1
            if self.timer == 0:
                self.idle = True
                if self.sc.path == 1:
                    self.pos = (self.goal[0] + 0.5, self.pos[1], self.goal[2] + 0.5)
                else:
                    self.stuck = True
        if self.pose == JUMPING:
            if not self.water and not self.lava:
                if self.ground:
                    self.arg(bits32(0.500001))
                self.arg(bits32(0.0 if self.ground else 0.02))
                self.pos = tuple(self.pos[i] + self.vel[i] for i in range(3))
                x, y, z = self.vel
                self.vel = (x, y + (0.05 * self.sc.lev - y) * 0.2 if self.sc.lev else y - self.GRAV, z)
        elif self.pos[1] > floor and not self.water:
            self.pos = (self.pos[0], self.pos[1] - 0.5, self.pos[2])
        self.ground = self.pos[1] <= floor
        if self.ground:
            self.pos = (self.pos[0], floor, self.pos[2])
            self.vel = (0.0, 0.0, 0.0)
        drop = before - self.pos[1]
        if self.ground and fall > 0.0 and fall + drop > 3.0:   # causeFallDamage
            self.play("land")
        self.fall = 0.0 if self.ground else fall + max(drop, 0.0)
        # ai_step: idle, shoot, slide, slide back, inhale, jump
        a, age = self.anim, self.age + 1
        if self.pose != self.seen_pose:
            for i in (1, 0, 4, 5):
                a[i] = None
            if self.pose == SHOOTING:
                a[1] = age
            if self.pose == INHALING:
                a[4] = age
            if self.pose == SLIDING and a[2] is None:
                a[2] = age
            self.seen_pose = self.pose
        if self.pose == JUMPING and a[5] is None:
            a[5] = age
        if a[0] is None:
            a[0] = age
        if self.pose != SLIDING and a[2] is not None:
            a[3], a[2] = age, None

    def words(self):
        m = self.m
        run = self.run
        on = [
            self.brain, self.activity == "fight", run["swim"] is not None, run["slide"] is not None,
            run["nothing"] is not None, run["shoot"] is not None, run["jump"] is not None,
            self.kids[0] == "stroll", m["walk"].has(), m["jt"].has(), m["leaving"].has(), m["since"].has(),
        ]
        flags = sum(1 << i for i, v in enumerate(on) if v) | self.seen_pose << 12
        ttl = sum(m[k].left() << 8 * i for i, k in enumerate(TIMED))
        pair = lambda a, b: u32(a) | u32(b) << 32
        walk = m["walk"].v
        jt = m["jt"].v
        end = lambda k: run[k] or 0
        an = [v or 0 for v in self.anim]
        return [
            self.pose | flags << 32,
            ttl,
            self.r.s,
            self.level.s,
            *(bits64(v) for v in self.pos),
            *(bits64(v) for v in self.vel),
            bits32(self.yaw) | bits32(self.pitch) << 32,
            pair(m["target"].v or 0, m["near"].v or 0),
            pair(self.positives, self.cool),
            pair(walk[0][0], walk[0][1]) if walk else 0,
            pair(walk[0][2], walk[1]) if walk else 0,
            pair(jt[0], jt[1]) if jt else 0,
            pair(jt[2] if jt else 0, m["since"].v if m["since"].has() else 0),
            pair(an[0], an[2]),
            pair(an[3], an[4]),
            pair(an[5], an[1]),
            pair(self.sounds, self.shots),
            bits32(self.spread) | bits32(0.7) << 32 if self.shots else 0,
            *((bits64(v) for v in self.way) if self.shots else (0, 0, 0)),
            pair(self.amb, self.whirl),
            self.order.s,
            pair(end("swim"), end("slide")),
            pair(end("nothing"), end("shoot")),
            pair(end("jump"), self.jumped),
            pair(self.creates, self.starts),
            pair(self.stops, m["hurt"].v + 1 if m["hurt"].has() else 0),
            self.log,
            self.args,
            bits32(self.body) | bits32(self.pyaw) << 32,
        ]


# seed, id, player x, 4 y, z, yaw, see, path, water, move, hurt every, golem, difficulty, rides, patch, boost, x, floor, z,
# levitation
SCENES = [
    ("a player ten blocks away", 1, 1, 10, 0, 0, 90, 0, 1, 0, 0, 0, 0, 2),
    ("a player three blocks away", 2, 77, 3, 0, 1, -40, 0, 1, 0, 0, 0, 0, 1),
    ("a player that walks about", 3, 5, 9, 0, 3, 10, 0, 1, 0, 1, 0, 0, 3),
    ("seen for forty ticks", 4, 6, 10, 0, 0, 0, 1, 1, 0, 0, 0, 0, 2),
    ("seen now and then", 5, 123456, 8, 0, -8, 200, 2, 1, 0, 1, 0, 0, 2),
    ("in and out of the water", 6, 9, 10, 0, 0, 90, 0, 1, 1, 1, 0, 0, 2),
    ("ways that end or are not there", 7, 10, 12, 0, 5, 0, 0, 9, 0, 1, 0, 0, 2),
    ("hurt by a player it cannot see", 8, 11, 10, 0, 0, 0, 1, 1, 0, 0, 61, 0, 2),
    ("a golem that is nearer", 9, 12, 12, 0, 4, 0, 0, 1, 0, 1, 50, 1, 2),
    ("a player in creative now and then", 10, 13, 10, 0, 0, 0, 0, 1, 0, 2, 0, 0, 2),
    ("slabs, a rider up high", 11, 14, 11, 9, 0, 45, 0, 1, 0, 0, 0, 0, 2, 1, 1),
    ("magma", 12, 15, 4, 0, 0, 90, 0, 1, 0, 1, 0, 0, 2, 0, 2),
    ("honey", 13, 16, 9, 0, 0, 90, 0, 9, 0, 1, 0, 0, 2, 0, 3),
    ("cacti", 14, 17, 8, 5, 0, 90, 0, 1, 0, 1, 0, 0, 2, 0, 4),
    ("under a low roof", 15, 18, 10, 0, 0, 90, 0, 9, 0, 0, 0, 0, 2, 0, 5),
    ("under water that hangs", 16, 19, 10, 0, 0, 90, 0, 1, 0, 0, 7, 0, 2, 0, 6),
    ("a player over a drop, under a roof", 17, 20, 10, 60, 0, 90, 0, 1, 0, 0, 0, 0, 2, 0, 7),
    ("a player as far away as it looks", 18, 21, 24, 0, 0, 90, 0, 2, 0, 0, 0, 0, 2),
    ("a player as far away as it shoots, no way there", 19, 22, 16, 0, 0, 90, 0, 2, 0, 0, 0, 0, 2),
    ("a player right above", 20, 23, 2, 40, 0, 90, 0, 1, 0, 0, 0, 0, 2),
    ("a player high up, nothing below", 21, 24, 9, 60, 0, 90, 0, 1, 0, 0, 0, 0, 2),
    ("roofs of several heights", 22, 25, 8, 0, 3, 90, 0, 1, 0, 1, 0, 0, 2, 0, 8),
    ("a player on a high floor", 23, 26, 9, 60, 0, 90, 0, 1, 0, 0, 0, 0, 2, 0, 9),
    ("walls", 24, 27, 9, 8, 0, 90, 0, 1, 0, 1, 0, 0, 2, 0, 10),
    ("on higher ground, far from the middle", 25, 28, 16, 13, 14, 90, 0, 1, 0, 0, 0, 0, 2, 0, 11, 0, 26, 3, 26),
    ("a golem in a cart, jump boost", 26, 29, 20, 0, 9, 0, 0, 1, 0, 0, 50, 2, 1, 0, 0, 2),
    ("long under water, jump boost", 27, 30, 9, 0, 3, 90, 0, 1, 2, 1, 0, 0, 2, 0, 0, 1),
    ("lifted", 28, 31, 10, 0, 2, 90, 0, 1, 0, 1, 0, 0, 2, 0, 0, 0, 0, 0, 0, 2),
]
SCENES = [r + (0,) * (21 - len(r)) for r in SCENES]
TICKS, CHUNK = 2000, 250


class Scene:
    def __init__(self, row):
        (self.name, self.seed, self.id, self.px, self.py, self.pz, self.yaw0, self.seemode, self.pathmode,
         self.watermode, self.move, self.hurt, self.has_golem, self.difficulty, self.vehicle, self.patch,
         self.boost, self.sx, self.floor, self.sz, self.lev) = row
        self.seated = self.has_golem == 2
        self.golem = (6.5, 0.0, 2.5) if self.has_golem else None

    def at(self, t, b):
        self.see = [True, t < 40, t % 97 < 60][self.seemode]
        self.path = (t >> 7) & 3 if self.pathmode == 9 else self.pathmode
        b.water = b.lava = False
        b.depth = 0.0
        if self.watermode == 2 and 300 <= t % 1000 < 900:
            b.water, b.depth = True, 0.5
        if self.watermode == 1:
            k = t & 255
            b.water = (t & 63) < 40
            if b.water:
                b.depth = 0.5
            if k > 230:
                b.water, b.depth = True, 1.5
            if 200 <= k < 210:
                b.lava = True
        dx = dz = 0
        self.pyaw = float(self.yaw0)
        if self.move == 1:
            k = t // 100
            dx, dz = k * 7 % 19 - 9, k * 5 % 17 - 8
            self.pyaw = float(self.yaw0 + t * 3 % 360)
        self.player = (self.px + dx + 0.5, self.py * 0.25, self.pz + dz + 0.5)
        self.creative = self.move == 2 and t % 300 >= 250
        self.golem_alive = bool(self.has_golem) and t < 600
        if self.hurt and t % self.hurt == self.hurt - 1:
            b.last_damage = (2 if self.golem_alive else 1, b.age)


def play(row, each=None):
    sc = Scene(row)
    b = Breeze(sc, World(sc.patch), sc.seed, sc.id)
    h, out, seen = 0xCBF29CE484222325, [], set()
    for t in range(1, TICKS + 1):
        sc.at(t, b)
        b.tick(t)
        w = b.words()
        b.jumped = False
        seen.add(b.pose)
        if each:
            each(t, w)
        for v in w:
            h = (h ^ v) * 0x100000001B3 & M64
        if t % CHUNK == 0:
            out.append(h)
    return out, b, seen


def main():
    if len(sys.argv) == 3 and sys.argv[1] == "trace":
        play(SCENES[int(sys.argv[2])], lambda t, w: print(t, *("%x" % v for v in w)))
        return
    print(".set SCENES, %d\n.set TICKS, %d\n.set CHUNK, %d" % (len(SCENES), TICKS, CHUNK))
    print("; own seed, id, player x, 4 y, z, yaw, see, path, water, move, hurt every, golem, difficulty, rides, patch, boost,")
    print("; x, floor, z, levitation")
    print("Lscenes:")
    for i, row in enumerate(SCENES):
        print("    .long " + ", ".join(str(v) for v in row[1:]) + " " * 4 + "; %d %s" % (i, row[0]))
    print(".p2align 3\nLhash:")
    for i, row in enumerate(SCENES):
        out, b, seen = play(row)
        print("; %d: %d shots, %d sounds, %d slides, poses %s" % (i, b.shots, b.sounds, b.starts, sorted(seen)))
        for k in range(0, len(out), 4):
            print("    .quad " + ", ".join("0x%016x" % v for v in out[k:k + 4]))
    travel_rows()
    atan_rows()


def travel_rows():
    """living.rs travel_in_air of a breeze that jumps, on the stand-ins: the push it asks for, then the climb, the move,
    and what becomes of its speed. ground, wall, jumping, climb, amplifier or -1; slip, speed; fall; velocity"""
    rows = [
        (0, 0, 0, 0, -1, 0.6, 0.63, 2.0, (0.3, -0.5, 0.2)),
        (1, 0, 0, 0, -1, 0.6, 0.63, 0.0, (0.3, 0.9, 0.2)),
        (1, 0, 0, 0, -1, 0.98, 0.63, 0.0, (0.3, 0.9, -0.2)),
        (1, 0, 0, 0, -1, 0.8, 0.5, 0.0, (0.0, 0.1, 0.0)),
        (1, 0, 0, 0, -1, 0.5, 0.5, 0.0, (0.0, 0.1, 0.0)),
        (0, 0, 0, 1, -1, 0.6, 0.63, 2.0, (0.3, -0.5, -0.2)),
        (0, 0, 0, 1, -1, 0.6, 0.63, 2.0, (-0.3, 0.5, 0.2)),
        (0, 0, 0, 1, -1, 0.6, 0.63, 2.0, (0.1, -0.1, 0.05)),
        (0, 1, 0, 1, -1, 0.6, 0.63, 2.0, (0.1, -0.1, 0.05)),
        (0, 0, 1, 1, -1, 0.6, 0.63, 2.0, (0.1, -0.1, 0.05)),
        (0, 1, 1, 0, -1, 0.6, 0.63, 2.0, (0.1, -0.1, 0.05)),
        (0, 0, 0, 0, 0, 0.6, 0.63, 2.0, (0.1, -0.1, 0.05)),
        (0, 0, 0, 0, 3, 0.6, 0.63, 2.0, (0.1, 0.7, 0.05)),
        (0, 1, 0, 1, 1, 0.6, 0.63, 2.0, (0.1, 0.7, 0.05)),
    ]
    print(".p2align 3\n; " + travel_rows.__doc__.split(". ")[-1] + "; then the push, the move, velocity and fall it leaves")
    print("Lair:")
    for ground, wall, jumping, climb, amp, slip, speed, fall, v in rows:
        friction = min(max(f32(1.0 - f32(1.0 - f32(slip))), 0.0), 1.0) if ground else 1.0
        push = f32(speed) if ground else f32(0.02)
        if ground and friction > f32(0.6):
            push = f32(push * f32(f32(0.21600002) / f32(f32(friction * friction) * friction)))
        args = fnv(BASIS, ([bits32(0.500001)] if ground else []) + [bits32(push)])
        x, y, z = v
        left = fall
        if climb:
            k = f32(0.15)
            x, y, z, left = min(max(x, -k), k), max(y, -k), min(max(z, -k), k), 0.0
        move = (x, y, z)
        if (wall or jumping) and climb:
            y = 0.2
        y = y + (0.05 * (amp + 1) - y) * 0.2 if amp >= 0 else y - 0.08
        print("    .long %d, %d, %d, %d, %d, 0x%x, 0x%x, 0" % (ground, wall, jumping, climb, amp, bits32(slip), bits32(speed)))
        print("    .quad " + ", ".join("0x%x" % bits64(q) for q in (fall, *v)))
        print("    .quad 0x%x, " % args + ", ".join("0x%x" % bits64(q) for q in (*move, x, y, z, left)))
    print(".set AIRS, %d" % len(rows))


def atan_rows():
    """atan2 where fdlibm changes its way: this file's transcription, once it agrees with the JVM's own 21 numbers
    (trig.rs, fdlibm_atan2_matches_java_math_atan2; make.py checks that)"""
    d = lambda hi: struct.unpack("<d", struct.pack("<Q", hi << 32))[0]
    down = lambda v: struct.unpack("<d", struct.pack("<Q", bits64(v) - 1))[0]
    rows = []
    for hi in (0x3FDC0000, 0x3E200000, 0x3FE60000, 0x3FF30000, 0x40038000, 0x44100000):
        for v in (d(hi), down(d(hi))):
            rows += [(v, 1.0), (-v, 1.0), (v * 4.0, -4.0), (-v * 0.5, 0.5)]
    for y in (0.0, -0.0):
        rows += [(y, 1.0), (y, -1.0), (y, 3.0), (y, -3.0), (y, 0.0), (y, -0.0)]
    rows += [(y, x) for y in (2.0, -2.0) for x in (0.0, -0.0)]
    for e in (59, 60, 61, 62, -59, -60, -61, -62):
        rows += [(sy * 1.75 * 2.0**e, sx * 1.5) for sy in (1, -1) for sx in (1, -1)]
    print(".p2align 3\n; y, x, atan2 at the seams of fdlibm\nLseams:")
    for y, x in rows:
        print("    .quad 0x%016x, 0x%016x, 0x%016x" % (bits64(y), bits64(x), bits64(fatan2(y, x))))
    print(".set SEAMS, %d" % len(rows))


if __name__ == "__main__":
    main()
