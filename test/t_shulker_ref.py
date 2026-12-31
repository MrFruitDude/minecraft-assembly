"""The numbers of test/t_shulker.s: Horizon's shulker (mobs/shulker.rs) written down a second time from the Rust
source, in the same small world and with the same driver as t_shulker.s.

    python3 test/t_shulker_ref.py                prints the tables between the marks in t_shulker.s
    python3 test/t_shulker_ref.py trace SCENE    prints every tick's words, as SH_TRACE=SCENE makes the test do

Block shapes are written by hand below, whether they cover a side is found by counting squares, and what is derived in
hostile.s (box, eyes) is worked out afresh from the state here.
"""
import math
import struct
import sys

from t_breeze_ref import M64, PI32, R2D, Random, bits32, bits64, f32, tsin, u32

TICKS, CHUNK = 400, 50
STEPS = [(0, -1, 0), (0, 1, 0), (0, 0, -1), (0, 0, 1), (-1, 0, 0), (1, 0, 0)]
# name, boxes in sixteenths
KINDS = [
    ("air", []),
    ("stone", [(0, 0, 0, 16, 16, 16)]),
    ("oak_slab[type=bottom]", [(0, 0, 0, 16, 8, 16)]),
    ("oak_slab[type=top]", [(0, 8, 0, 16, 16, 16)]),
    ("soul_sand", [(0, 0, 0, 16, 14, 16)]),
    ("bedrock", [(0, 0, 0, 16, 16, 16)]),
    ("oak_stairs[facing=north,half=bottom,shape=straight]", [(0, 0, 0, 16, 8, 16), (0, 8, 0, 16, 16, 8)]),
    ("moving_piston", []),
    ("oak_fence", [(6, 0, 6, 10, 24, 10)]),
    ("composter", [(0, 0, 0, 16, 2, 16), (0, 2, 0, 16, 16, 2), (0, 2, 14, 16, 16, 16), (0, 2, 2, 2, 16, 14),
                   (14, 2, 2, 16, 16, 14)]),
    ("short_grass", []),
    ("oak_stairs[facing=west,half=top,shape=straight]", [(0, 8, 0, 16, 16, 16), (0, 0, 0, 8, 8, 16)]),
]
AIR, STONE, SLAB, TOP, SOUL, BEDROCK, STAIRS, PISTON, FENCE, COMPOSTER, GRASS, STAIRS2 = range(len(KINDS))
NAMES = ["ambient", "open", "close", "shoot", "teleport"]
EVENTS = ["teleport", "container_open", "container_close"]
DAMAGE = ["generic", "arrow", "trident", "mob_projectile"]
OTHERS = ["shulker", "pig", "happy_ghast", "bat"]
SIZES = {"shulker": (1.0, 1.0), "pig": (0.9, 0.9), "happy_ghast": (4.0, 4.0), "bat": (0.5, 0.9)}
PLAYER = 4242                               # the test's _xpl_player_id
FILL, SEAT, SEES, HURT, DIFF, NOAI, RIDE, SPAWN, HEALTH, BORDER, COLOUR, PLACE, RAW, FORGET = range(1, 15)
CREATIVE, SPECTATOR, GONE, ABSENT = 1, 2, 4, 8


def covers(kind, side):
    """Block.isFaceFull: the layer of the shape at that side has every one of its 256 squares."""
    axis = [i for i in range(3) if STEPS[side][i]][0]
    far = STEPS[side][axis] > 0
    a, b = [i for i in range(3) if i != axis]
    seen = set()
    for box in KINDS[kind][1]:
        if (box[axis + 3] >= 16 and box[axis] < 16) if far else box[axis] <= 0:
            for u in range(box[a], min(box[a + 3], 16)):
                for v in range(box[b], min(box[b + 3], 16)):
                    seen.add((u, v))
    return len(seen) == 256


def meets(a, b):
    return all(a[i] < b[i + 3] and a[i + 3] > b[i] for i in range(3))


def grown(box, by):
    return [v - by for v in box[:3]] + [v + by for v in box[3:]]


def progress(side, low, high, foot):
    lo, hi = [-0.5, 0.0, -0.5], [0.5, 1.0, 0.5]
    most, least = max(low, high), min(low, high)
    for i in range(3):
        d = STEPS[side][i] * most
        if d < 0.0:
            lo[i] += d
        elif d > 0.0:
            hi[i] += d
    for i in range(3):
        d = -STEPS[side][i] * (1.0 + least)
        if d < 0.0:
            lo[i] -= d
        elif d > 0.0:
            hi[i] -= d
    return [lo[i] + foot[i] for i in range(3)] + [hi[i] + foot[i] for i in range(3)]


def lift(peek):
    return f32(0.5 - f32(tsin(f32(f32(0.5 + peek) * PI32)) * 0.5))


def way(*bits):
    v = [struct.unpack("<f", struct.pack("<I", b))[0] for b in bits]
    return v[:3], v[3:]


# where the head looks on each face, and what is to its right: face_quat * Z and the open side's step x that, worked out
# once in C with glam 0.30.10's own f32 formulas (quat.rs, euler.rs), because their last bits are not those of a plain axis
WAYS = [
    way(0x00000000, 0x00000000, 0x3F800000, 0x3F800000, 0x00000000, 0x00000000),
    way(0x00000000, 0x33BBBD2E, 0xBF800000, 0x3F800000, 0x00000000, 0x00000000),
    way(0x00000000, 0xBF7FFFFF, 0x00000000, 0x3F7FFFFF, 0x00000000, 0x80000000),
    way(0x00000000, 0xBF7FFFFF, 0x00000000, 0xBF7FFFFF, 0x80000000, 0x80000000),
    way(0x00000000, 0xBF7FFFFE, 0x33000000, 0x00000000, 0xB3000000, 0xBF7FFFFE),
    way(0x00000000, 0xBF7FFFFE, 0x33000000, 0x00000000, 0x33000000, 0x3F7FFFFE),
]


class Entity:
    def __init__(self, n, name, pos):
        self.id, self.name, self.pos = n, name, list(pos)
        self.w, self.h = map(f32, SIZES.get(name, (0.3125, 0.3125)))
        self.alive, self.removed, self.baby, self.nophys = True, False, False, False
        self.face, self.now, self.colour = 0, 0.0, 0

    def box(self):
        half = f32(self.w * 0.5)
        x, y, z = self.pos
        return [x - half, y, z - half, x + half, y + self.h, z + half]

    def shell(self):
        return progress(self.face ^ 1, -1.0, lift(self.now), self.pos)


class World:
    def __init__(self):
        self.cells = {}
        self.list = []
        self.log = 0xCBF29CE484222325
        self.vehicle = {}
        self.border = (-29999984.0, -29999984.0, 29999984.0, 29999984.0)
        self.war, self.sees = 2, True
        self.player = dict(pos=[0.0, 0.0, 0.0], flags=ABSENT, vehicle=0)

    def note(self, *w):
        for v in w:
            self.log = (self.log ^ (v & M64)) * 0x100000001B3 & M64

    def sound(self, name, pos, volume, pitch):
        self.note(NAMES.index(name), bits32(volume) | bits32(pitch) << 32, bits64(pos[0]), bits64(pos[1]))
        self.note(bits64(pos[2]), 0, 0, 0)

    def event(self, name, pos):
        self.note(100 + EVENTS.index(name) + 0x700, *map(bits64, pos))

    def spawn(self, name, pos):
        if len(self.list) == 64:
            return None
        e = Entity(len(self.list) + 1, name, pos)
        self.list.append(e)
        return e

    def get(self, x, y, z):
        return self.cells.get((x, y, z), AIR)

    def blocked(self, box):
        lo = [math.floor(v) for v in box[:3]]
        hi = [math.floor(v) for v in box[3:]]
        for x in range(lo[0], hi[0] + 1):
            for y in range(lo[1] - 1, hi[1] + 1):
                for z in range(lo[2], hi[2] + 1):
                    for b in KINDS[self.get(x, y, z)][1]:
                        if meets([b[i] / 16.0 + (x, y, z)[i % 3] for i in range(6)], box):
                            return True
        return False

    def root(self, n):
        while self.vehicle.get(n, 0):
            n = self.vehicle[n]
        return n

    def player_box(self):
        x, y, z = self.player["pos"]
        return [x - 0.3, y, z - 0.3, x + 0.3, y + 1.8, z + 0.3]

    def player_here(self):
        return not self.player["flags"] & (ABSENT | SPECTATOR)


class Shulker(Entity):
    def __init__(self, w, seed, pos, face):
        self.w_ = w
        w.list.append(self)
        Entity.__init__(self, 1, "shulker", pos)
        self.face = face
        self.r, self.level = Random(seed), Random(seed * 7 + 1)
        self.raw, self.before = 0, 0.0
        self.colour = 16
        self.covered, self.armour, self.health = False, 0.0, 30.0
        self.noai = False
        self.target = 0
        self.amb = 0
        self.head = self.pitch = 0.0
        self.cool, self.wanted = 0, None
        self.attack = self.peeking = None
        self.last = None
        self.age = 0

    def cell(self):
        return [math.floor(v) for v in self.pos]

    # -- space
    def clear(self, box):
        box = grown(box, 1.0e-7)
        for e in self.w_.list:
            if e is self or e.removed or not e.alive:
                continue
            if e.name == "shulker" and meets(e.shell(), box):
                return False
            if e.name == "happy_ghast" and not e.baby and meets(e.box(), box):
                return False
        return True

    def stay(self, p, face):
        kind = self.w_.get(*p)
        if kind != AIR and not (kind == PISTON and p == self.cell()):
            return False
        s = STEPS[face]
        if not covers(self.w_.get(p[0] + s[0], p[1] + s[1], p[2] + s[2]), face ^ 1):
            return False
        box = grown(progress(face ^ 1, -1.0, 1.0, (p[0] + 0.5, float(p[1]), p[2] + 0.5)), -1.0e-6)
        return not self.w_.blocked(box) and self.clear(box)

    def find(self, p):
        for face in range(6):
            if self.stay(p, face):
                return face
        return None

    def leave(self):
        w = self.w_
        if self.noai or self.health <= 0.0:
            return False
        old = self.cell()
        for _ in range(5):
            t = [old[i] + self.r.below(17) - 8 for i in range(3)]
            if t[1] <= -64 or w.get(*t) != AIR:
                continue
            x0, z0, x1, z1 = w.border
            if not (x0 <= t[0] < x1 and z0 <= t[2] < z1):
                continue
            unit = grown([float(v) for v in t] + [v + 1.0 for v in t], -1.0e-6)
            if w.blocked(unit) or not self.clear(unit):
                continue
            face = self.find(t)
            if face is None:
                continue
            if w.get(*(t[i] + STEPS[face][i] for i in range(3))) == BEDROCK:
                continue
            w.vehicle.pop(self.id, None)
            self.face = face
            w.sound("teleport", self.pos, 1.0, 1.0)
            self.pos = [t[0] + 0.5, float(t[1]), t[2] + 0.5]
            w.event("teleport", [v + 0.5 for v in old])
            pack = 0
            for i in range(3):
                pack = pack << 8 | (t[i] - old[i] + 8) & 255
            w.note(2016, pack | u32(old[0]) << 32, u32(old[1]), u32(old[2]))
            self.raw, self.target = 0, 0
            return True
        return False

    # -- the lid
    def lid(self, amount):
        if self.covered:
            self.armour -= 20.0
        self.covered = amount == 0
        if self.covered:
            self.armour += 20.0
        self.w_.sound("close" if amount == 0 else "open", self.pos, 1.0, 1.0)
        self.w_.event("container_close" if amount == 0 else "container_open", self.pos)
        self.raw = amount

    def ease(self):
        old = self.now
        goal = f32(self.raw * f32(0.01))
        clamp = lambda v, lo, hi: lo if v < lo else min(v, hi)
        if old > goal:
            new = clamp(f32(old - f32(0.05)), goal, 1.0)
        else:
            new = clamp(f32(old + f32(0.05)), 0.0, goal)
        self.before, self.now = old, new
        if new != old:
            self.push(old, new)

    def push(self, old, new):
        w = self.w_
        a, b = lift(old), lift(new)
        by = f32(b - a)
        if by <= 0.0:
            return
        side = self.face ^ 1
        axis = [i for i in range(3) if STEPS[side][i]][0]
        by *= STEPS[side][axis]
        area = progress(side, a, b, self.pos)
        root = w.root(self.id)
        for e in w.list:
            if e.removed or e.name == "shulker" or e.nophys or w.root(e.id) == root:
                continue
            if meets(e.box(), area):
                w.note(e.id, axis, bits64(by), 0)
                e.pos[axis] += by
        p = w.player
        if w.player_here() and meets(w.player_box(), area):
            if not (p["vehicle"] and w.root(p["vehicle"]) == root):
                w.note(0, axis, bits64(by), 0)
                p["pos"][axis] += by

    # -- goals
    def foe(self):
        return bool(self.target) and not self.w_.player["flags"] & (CREATIVE | SPECTATOR | GONE) and self.w_.war != 0

    def near(self):
        axis = [1, 2, 0][self.face >> 1]
        return abs(self.w_.player["pos"][axis] - self.pos[axis]) <= 4.5

    def shoot(self):
        w = self.w_
        if w.war == 0:
            return
        self.attack -= 1
        if not self.target:
            return
        x, y, z = w.player["pos"]
        self.wanted, self.cool = (x, y + 1.62, z), 2
        d = [w.player["pos"][i] - self.pos[i] for i in range(3)]
        if d[0] * d[0] + d[1] * d[1] + d[2] * d[2] >= 400.0:
            self.target = 0
            return
        if self.attack > 0:
            return
        self.attack = 20 + self.r.below(10) * 20 // 2
        self.r.bits(32)
        self.r.bits(32)
        box = self.shell()
        at = [box[i] + (box[i + 3] - box[i]) * 0.5 for i in range(3)]
        e = w.spawn("shulker_bullet", at)
        if e:
            self.last = e
            axis = [1, 2, 0][self.face >> 1]
            w.note(PLAYER | axis << 32, *map(bits64, at))
            w.note(1, self.id, 0, 0)
            e.removed, e.alive = True, False
        pitch = f32(f32(f32(self.r.float() - self.r.float()) * f32(0.2)) + 1.0)
        w.sound("shoot", self.pos, 2.0, pitch)

    def eye(self):
        return f32(0.5 * f32(1.0 + self.now)) if self.face == 0 and self.now > 0.0 else 0.5

    def look(self):
        self.pitch = 0.0
        if self.cool > 0:
            self.cool -= 1
            out = [
                f32(self.wanted[0] - self.pos[0]),
                f32(self.wanted[1] - (self.pos[1] + self.eye())),
                f32(self.wanted[2] - self.pos[2]),
            ]
            forward, right = WAYS[self.face]
            dot = lambda a, b: f32(f32(f32(a[0] * b[0]) + f32(a[1] * b[1])) + f32(a[2] * b[2]))
            r, f = dot(right, out), dot(forward, out)
            if abs(r) <= f32(1.0e-5) and abs(f) <= f32(1.0e-5):
                return
            goal, most = f32(math.atan2(-r, f) * R2D), 180.0
        else:
            goal, most = self.body, 10.0
        d = f32(math.fmod(f32(goal - self.head), 360.0))
        if d >= 180.0:
            d = f32(d - 360.0)
        if d < -180.0:
            d = f32(d + 360.0)
        self.head = f32(self.head + max(-most, min(d, most)))

    def think(self, t):
        w = self.w_
        p = w.player
        if not self.target and w.sees and not p["flags"] and w.war != 0 and self.near():
            self.target = 1
        if self.attack is not None and not self.foe():
            self.attack = None
            self.lid(0)
        if self.attack is None and self.foe():
            self.attack = 20
            self.lid(100)
        if self.attack is not None:
            self.shoot()
        if t % 2 == 0:
            if self.peeking is not None and not (not self.target and self.peeking > 0):
                self.peeking = None
                if not self.target:
                    self.lid(0)
            if self.peeking is None and not self.target and self.r.below(20) == 0 and self.stay(self.cell(), self.face):
                self.peeking = 10 * (1 + self.r.below(3))
                self.lid(30)
            if self.peeking is not None:
                self.peeking -= 1
        self.look()

    def tick(self, t):
        w = self.w_
        self.body = self.pitch = 33.0  # the test sets both before each tick
        self.moving = True
        roll = self.r.below(1000)
        was = self.amb
        self.amb += 1
        if roll < was:
            self.amb = -120
            if self.raw != 0:
                pitch = f32(f32(f32(self.r.float() - self.r.float()) * f32(0.2)) + 1.0)
                w.sound("ambient", self.pos, 1.0, pitch)
        if not self.noai:
            self.think(t)
            self.moving, self.body = False, 0.0
        if not w.vehicle.get(self.id, 0) and not self.stay(self.cell(), self.face):
            face = self.find(self.cell())
            if face is None:
                self.leave()
            else:
                self.face = face
        self.ease()

    def hurt(self, name, amount):
        w = self.w_
        if self.raw == 0 and name in ("arrow", "trident"):
            w.note(0, 0, 0, 0)
            return
        self.health = f32(self.health - amount)
        if self.health < 15.0 and self.r.below(4) == 0:
            self.leave()
        elif name == "mob_projectile" and self.raw != 0:
            pos, box = list(self.pos), self.shell()
            if self.leave():
                area = grown(box, 8.0)
                n = 0
                for e in w.list:
                    if e is not self and e.name == "shulker" and e.alive and not e.removed and meets(e.shell(), area):
                        n += 1
                if not self.level.float() < f32(n / 5.0):
                    e = w.spawn("shulker", pos)
                    if e:
                        self.last = e
                        e.colour = self.colour
        w.note(1, 0, 0, 0)

    def words(self):
        pair = lambda a, b: u32(a) | u32(b) << 32
        fpair = lambda a, b: bits32(a) | bits32(b) << 32
        flags = (self.covered | (self.attack is not None) << 1 | (self.peeking is not None) << 2 | self.moving << 3)
        eye = self.eye()
        tall = f32(1.0 + lift(self.now)) if self.face == 0 and self.now > 0.0 else 1.0
        last = self.last
        return [
            pair(self.colour, self.face),
            pair(self.raw, flags),
            fpair(self.now, self.before),
            fpair(self.armour, self.health),
            self.r.s,
            self.level.s,
            *(bits64(v) for v in self.pos),
            fpair(self.head, self.pitch),
            fpair(self.body, self.body),
            fpair(1.0, tall),
            fpair(eye, eye),
            bits64(0.25 if self.moving else 0.0),
            pair(self.target, self.amb),
            pair(self.attack or 0, self.peeking or 0),
            self.w_.log,
            pair(self.w_.vehicle.get(self.id, 0), last.id if last else 0),
            pair(last.name == "shulker", last.colour) if last else 0,
        ]


WORDS = 19


# ---- the scenes: rows of tick, what, up to seven numbers; places of entities in quarters of a block
def fill(t, kind, x0, y0, z0, x1=None, y1=None, z1=None):
    return (t, FILL, kind, x0, y0, z0, x0 if x1 is None else x1, y0 if y1 is None else y1, z0 if z1 is None else z1)


def seat(t, x, y, z, flags=0, vehicle=0):
    return (t, SEAT, x, y, z, flags, vehicle)


def other(t, name, x, y, z, face=0, peek=0, how=0):
    """how: 1 dead, 2 a baby, 4 passes through blocks"""
    return (t, SPAWN, OTHERS.index(name), x, y, z, face, peek, how)


FLOOR = fill(1, STONE, -14, -1, -14, 14, -1, 14)


def round_trip(over=(2, 12, 2)):
    """a player that goes about it, now near, now out of the plane or too far, and on the axis of its head"""
    places = [(40, 0, 2), (30, 8, 30), (-20, 4, 26), (-34, 30, -6), (2, 16, -38), over, (90, 0, 2), (20, -10, -9),
              (3, 6, 1), (-60, 3, -40)]
    return [seat(1 + 40 * i, *p) for i, p in enumerate(places)]


def side(face):
    x, y, z = STEPS[face]
    return fill(1, STONE, x, y, z)


def kinds_about(at):
    rows, t = [], 2
    for n in range(12):
        for k in range(1, 12):
            rows += [fill(t, k if f == n % 6 else (k * 5 + n * 7 + f * 3) % 12, *STEPS[f]) for f in range(6)]
            t += 3
    return [r for r in rows if r[0] <= TICKS]


SCENES = [
    ("on a floor, a player about", 1, (0, 0, 0), 0, [FLOOR] + round_trip()),
    ("under a ceiling", 2, (0, 0, 0), 1, [side(1)] + round_trip((2, -14, 2))),
    ("on the north wall", 3, (0, 0, 0), 2, [side(2)] + round_trip()),
    ("on the south wall", 4, (0, 0, 0), 3, [side(3)] + round_trip()),
    ("on the west wall", 5, (0, 0, 0), 4, [side(4)] + round_trip()),
    ("on the east wall", 6, (0, 0, 0), 5, [side(5)] + round_trip()),
    ("alone, it peeks", 7, (0, 0, 0), 0, [FLOOR]),
    ("a player it cannot see", 8, (3, 0, -4), 0, [FLOOR, seat(1, 20, 0, 0), (1, SEES, 0), (200, SEES, 1),
                                               (260, SEES, 0)]),
    ("a creative player, a spectator, a dead one", 9, (0, 0, 0), 0,
     [FLOOR, seat(1, 20, 0, 0), seat(50, 20, 0, 0, CREATIVE), seat(120, 20, 0, 0), seat(170, 20, 0, 0, SPECTATOR),
      seat(220, 20, 0, 0), seat(270, 20, 0, 0, GONE), seat(320, 20, 0, 0)]),
    ("peaceful comes and goes", 10, (0, 0, 0), 0, [FLOOR, seat(1, 20, 0, 0), (100, DIFF, 0), (200, DIFF, 1),
                                                    (300, DIFF, 0), (350, DIFF, 3)]),
]
for face in range(6):
    a = STEPS[face ^ 1]
    # a pig half in the lid's way, one that passes through blocks, a bat, one on its vehicle, the player, a shulker,
    # a pig at the closed end, one that rides the rider of the same vehicle
    SCENES.append((
        "its lid pushes, side %d" % (face ^ 1), 11 + face, (0, 0, 0), face,
        [side(face), other(1, "pig", 2 + a[0] * 3, 1 + a[1] * 3, 2 + a[2] * 3),
         other(1, "pig", 3 + a[0] * 3, 1 + a[1] * 3, 2 + a[2] * 3, how=4),
         other(1, "bat", 1 + a[0] * 4, 1 + a[1] * 4, 3 + a[2] * 4),
         other(1, "bat", 2 + a[0] * 5, 1 + a[1] * 5, 1 + a[2] * 5), other(1, "pig", 40, 0, 40),
         (1, RIDE, 5, 6), (1, RIDE, 1, 6), seat(1, 2 + a[0] * 4, 0 + a[1] * 4, 2 + a[2] * 4),
         other(1, "shulker", 2 + a[0] * 8, 0 + a[1] * 8, 2 + a[2] * 8, face),
         other(1, "pig", 2 - a[0] * 2, 1 - a[1] * 2, 2 - a[2] * 2),
         other(1, "pig", 2 + a[0] * 4, 1 + a[1] * 4, 2 + a[2] * 4), (1, RIDE, 9, 5),
         seat(60, 2 + a[0] * 4, 0 + a[1] * 4, 2 + a[2] * 4, 0, 6), (90, FORGET), (90, SEES, 0),
         seat(90, 2 + a[0] * 4, 0 + a[1] * 4, 2 + a[2] * 4),
         seat(125, 2 + a[0] * 4, 0 + a[1] * 4, 2 + a[2] * 4, 0, 5), (130, SEES, 1), (150, FORGET), (150, SEES, 0),
         seat(165, 2 + a[0] * 4, 0 + a[1] * 4, 2 + a[2] * 4, 0, 2), (170, RIDE, 1, 0), (170, SEES, 1),
         seat(230, 2 + a[0] * 4, 0 + a[1] * 4, 2 + a[2] * 4, SPECTATOR),
         seat(280, 2 + a[0] * 4, 0 + a[1] * 4, 2 + a[2] * 4)]))
SCENES += [
    ("its hold goes, another is there, then none", 20, (0, 0, 0), 0,
     [FLOOR, fill(1, STONE, 0, 2, 0), fill(1, STONE, 1, 0, 0), seat(1, 20, 0, 6), fill(60, AIR, -14, -1, -14, 14, -1, 14),
      fill(120, AIR, 1, 0, 0), fill(121, STONE, 0, 0, 1), fill(180, AIR, 0, 0, 1),
      fill(240, STONE, -14, -3, -14, 14, -3, 14), fill(300, AIR, -14, -3, -14, 14, -3, 14),
      fill(300, SLAB, -14, 6, -14, 14, 6, 14), fill(330, TOP, -14, 2, -14, 14, 2, 14)]),
    ("hurt, more and more", 21, (0, 0, 0), 0,
     [FLOOR, seat(1, 20, 0, 6)] + [(5 + 9 * i, HURT, i % 4, 2 + i % 3) for i in range(43)]
     + [(100 + 50 * i, HEALTH, 58) for i in range(6)]),
    ("hurt while it hides", 22, (-5, 0, 6), 0,
     [FLOOR, (1, HEALTH, 40)] + [(5 + 7 * i, HURT, 1 + i % 3, 1) for i in range(55)]
     + [(50 * i, HEALTH, 40) for i in range(1, 8)]),
    ("bullets, more of them each time", 23, (0, 0, 0), 0,
     [FLOOR, seat(1, 20, 0, 6), (1, COLOUR, 11)] + [(26 + 13 * i, HURT, 3, 1) for i in range(28)]
     + [(20 + 20 * i, HEALTH, 120) for i in range(19)] + [(200, COLOUR, 16)]),
    ("bullets, in company", 24, (0, 0, 0), 1,
     [fill(1, STONE, -14, 1, -14, 14, 1, 14), seat(1, 20, 0, 6), other(1, "shulker", 34, 0, 2, 1, 100),
      other(1, "shulker", -34, 0, 2, 4, 100), other(1, "shulker", 6, 0, 46, 3, 0), other(1, "shulker", 14, 0, 14, 1, 40, 1)]
     + [(30 + 11 * i, HURT, 3, 1) for i in range(30)] + [(20 + 20 * i, HEALTH, 120) for i in range(19)]),
    ("killed", 25, (0, 0, 0), 0, [FLOOR, seat(1, 20, 0, 6), (90, HURT, 3, 200), (150, HURT, 0, 4), (151, HURT, 3, 4)]),
    ("no mind of its own", 26, (0, 0, 0), 0,
     [FLOOR, seat(1, 20, 0, 6), (60, NOAI, 1), fill(100, AIR, 0, -1, 0), fill(110, STONE, -1, 0, 0),
      (130, HURT, 3, 1), (131, HURT, 0, 90), (132, HURT, 0, 1), (133, HURT, 0, 1), (134, HURT, 0, 1), (200, NOAI, 0)]),
    ("it rides", 27, (0, 0, 0), 2,
     [FLOOR, side(2), other(1, "pig", 6, 0, 2), (20, RIDE, 1, 2), fill(60, AIR, -14, -1, -14, 14, -1, 14),
      (90, PLACE, -7, 5, -1), seat(120, 20, 0, 6), (200, RIDE, 1, 0), fill(230, STONE, -14, -1, -14, 14, -1, 14),
      (260, RIDE, 1, 2), (261, HEALTH, 40)] + [(262 + 4 * i, HURT, 0, 0) for i in range(12)]),
    ("every sort of hold", 28, (0, 0, 0), 0, [(1, NOAI, 1)] + kinds_about((0, 0, 0))),
    ("something in its own block", 29, (0, 0, 0), 0,
     [FLOOR, fill(20, PISTON, 0, 0, 0), fill(60, GRASS, 0, 0, 0), fill(100, PISTON, -14, 0, -14, 14, 5, 14),
      fill(160, AIR, -14, 0, -14, 14, 5, 14), fill(200, PISTON, 0, 0, 0), fill(260, STONE, 0, 0, 0)]),
    ("a border close by", 30, (0, 0, 0), 0,
     [FLOOR, (1, BORDER, -3, -2, 4, 5), (1, HEALTH, 40)] + [(3 + 3 * i, HURT, 0, 0) for i in range(130)]
     + [(200, BORDER, -14, 0, 0, 14)]),
    ("near the bottom of the world, left of zero", 31, (-9, -60, -11), 0,
     [fill(1, STONE, -30, -61, -30, 10, -61, 10), fill(1, STONE, -30, -64, -30, 10, -64, 10), (1, HEALTH, 40)]
     + [(3 + 3 * i, HURT, 0, 0) for i in range(130)]),
    ("over bedrock", 32, (0, 0, 0), 0,
     [fill(1, BEDROCK, -14, -1, -14, 14, -1, 14), fill(1, STONE, -14, -1, 3, 14, -1, 5), (1, HEALTH, 40)]
     + [(3 + 3 * i, HURT, 0, 0) for i in range(130)]),
    ("a happy ghast in the way", 33, (0, 0, 0), 0,
     [FLOOR, (1, NOAI, 1), side(4), side(5), other(30, "happy_ghast", 2, 4, 2, how=2),
      other(60, "happy_ghast", 10, 4, 2), fill(100, STONE, 0, 2, 0), other(140, "shulker", 6, 0, 2, 5, 30),
      other(180, "shulker", -2, 0, 2, 4, 100, 1), other(220, "shulker", -6, 0, 2, 4, 100), (300, NOAI, 0)]),
    ("a small ghast, a dead one, one beside it, one from the north west", 35, (0, 0, 0), 0,
     [FLOOR, (1, NOAI, 1), side(4), other(30, "happy_ghast", 2, 4, 2, how=2), other(60, "happy_ghast", 2, 4, 2, how=1),
      other(90, "happy_ghast", 12, 4, 2), other(120, "happy_ghast", -5, 4, -5)]),
    ("a ghast from the south east", 36, (0, 0, 0), 0,
     [FLOOR, (1, NOAI, 1), side(4), other(60, "happy_ghast", 10, 4, 10)]),
    ("a dead shulker over it, a shut one, an open one", 37, (0, 0, 0), 0,
     [FLOOR, (1, NOAI, 1), side(4), other(30, "shulker", 2, 4, 2, how=1), other(60, "shulker", 2, 8, 2, 1),
      other(90, "shulker", 2, 8, 2, 1, 100)]),
    ("a player at twenty blocks", 38, (0, 5, 0), 0,
     [fill(1, STONE, -14, 4, -14, 14, 4, 14), seat(1, 78, 20, 2), seat(60, 83, 20, 2), seat(100, 20, 20, 2),
      seat(140, 50, 84, 2), seat(180, 2, 20, 20), seat(220, 50, 83, 2), seat(260, 2, 20, -78), seat(300, 2, 20, -79),
      seat(340, 2, 24, 78)]),
    ("others in half of the places it can go", 40, (0, 0, 0), 0,
     [(1, BORDER, -2, -2, 3, 3), fill(1, STONE, -2, -12, -2, 2, 12, 2)]
     + [fill(1, AIR, -2, y, -2, 2, y, 2) for y in (-2, 0, 2)]
     + [other(1, "shulker", 4 * x + 2, 4 * y, 4 * z + 2, (x + 2 * z) % 6, 100 * (z == 1))
        for y in (-2, 0, 2) for x in range(-2, 3) for z in range(-2, 3) if (x + y // 2 + z) % 2]
     + [(1, HEALTH, 40)] + [(2 + i, HURT, 0, 0) for i in range(398)]),
    ("bullets, in a crowd", 39, (0, 0, 0), 0,
     [FLOOR, seat(1, 20, 0, 6), other(1, "shulker", 14, 0, 14), other(1, "shulker", -10, 0, 14),
      other(1, "shulker", 14, 0, -10), other(1, "shulker", -10, 0, -10, how=1), other(1, "pig", 10, 0, 2)]
     + [(2 + 28 * i, PLACE, 2 + 8 * (i % 5) - 16, 0, 2 + 8 * (i // 5) - 8) for i in range(14)]
     + [(3 + 2 * i, HURT, 3, 1) for i in range(198)] + [(10 + 10 * i, HEALTH, 120) for i in range(39)]
     + [(6 + 6 * i, RAW, 100) for i in range(65)]),
    ("lids that want too much or too little", 34, (0, 0, 0), 0,
     [FLOOR, (1, NOAI, 1), (2, RAW, -1), (30, RAW, 127), (70, RAW, 55), (100, RAW, 0), (140, RAW, -128), (200, RAW, 3)]),
]


def play(row, each=None):
    name, seed, pos, face, ops = row
    w = World()
    m = Shulker(w, seed, (pos[0] + 0.5, float(pos[1]), pos[2] + 0.5), face)
    ops = sorted(ops, key=lambda r: r[0])
    p = w.player
    h, out = 0xCBF29CE484222325, []
    for t in range(1, TICKS + 1):
        for op in ops:
            if op[0] != t:
                continue
            what, a = op[1], op[2:]
            if what == FILL:
                for x in range(a[1], a[4] + 1):
                    for y in range(a[2], a[5] + 1):
                        for z in range(a[3], a[6] + 1):
                            w.cells[x, y, z] = a[0]
            elif what == SEAT:
                p["pos"], p["flags"], p["vehicle"] = [v * 0.25 for v in a[:3]], a[3], a[4]
            elif what == SEES:
                w.sees = bool(a[0])
            elif what == HURT:
                m.hurt(DAMAGE[a[0]], float(a[1]))
            elif what == DIFF:
                w.war = a[0]
            elif what == NOAI:
                m.noai = bool(a[0])
            elif what == RIDE:
                w.vehicle[a[0]] = a[1]
                if a[0] == 1 and a[1]:
                    m.face = 0
            elif what == SPAWN:
                e = w.spawn(OTHERS[a[0]], [v * 0.25 for v in a[1:4]])
                e.face, e.now = a[4], f32(a[5] * f32(0.01))
                e.alive, e.baby, e.nophys = not a[6] & 1, bool(a[6] & 2), bool(a[6] & 4)
            elif what == HEALTH:
                m.health = a[0] * 0.25
            elif what == BORDER:
                w.border = tuple(float(v) for v in a[:4])
            elif what == COLOUR:
                m.colour = a[0]
            elif what == PLACE:
                m.pos = [v * 0.25 for v in a[:3]]
            elif what == RAW:
                m.raw = a[0]
            elif what == FORGET:
                m.target = 0
        m.tick(t)
        words = m.words()
        if each:
            each(t, words)
        for v in words:
            h = (h ^ v) * 0x100000001B3 & M64
        if t % CHUNK == 0:
            out.append(h)
    return out, m


def main():
    if len(sys.argv) == 3 and sys.argv[1] == "trace":
        play(SCENES[int(sys.argv[2])], lambda t, w: print(t, *("%x" % v for v in w)))
        return
    print(".set SCENES, %d\n.set TICKS, %d\n.set CHUNK, %d" % (len(SCENES), TICKS, CHUNK))
    print("; own seed, place, face, then rows of tick, what, seven numbers; tick 0 ends them\nLscenes:")
    for i, (name, seed, pos, face, ops) in enumerate(SCENES):
        print("; %d %s\n    .long %d, %d, %d, %d, %d, 0, 0, 0, 0" % (i, name, seed, *pos, face))
        for op in sorted(ops, key=lambda r: r[0]):
            print("    .long " + ", ".join(str(v) for v in (tuple(op) + (0,) * 7)[:9]))
        print("    .long 0, 0, 0, 0, 0, 0, 0, 0, 0")
    print(".p2align 3\nLhash:")
    for i, row in enumerate(SCENES):
        out, m = play(row)
        w = m.w_
        print("; %d: %d others, at %s" % (i, len(w.list) - 1, m.pos))
        for k in range(0, len(out), 4):
            print("    .quad " + ", ".join("0x%016x" % v for v in out[k:k + 4]))


if __name__ == "__main__":
    main()
