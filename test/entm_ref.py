#!/usr/bin/env python3
"""Expected poses for test/t_entmodel.s, computed from Horizon's formulas without looking at src/entmodel.s.

usage: python3 -I test/entm_ref.py entity-models.json out.bin
Sources (reference/horizon/crates/horizon-client/src/mobs): anim.rs (state, humanoid, quadruped, vanilla_setup),
render.rs (base_transform_at, part_matrix, species_scale), nether.rs, golem.rs, guardian.rs, piglin.rs, villager.rs,
witch.rs, cube.rs, enderman.rs, ravager.rs, tame.rs, equine.rs, aquatic.rs, body_anim.rs, vex.rs, phantom.rs; horizon-client-render/src/overlay.rs.
The geometry comes from the player's own game, so the output belongs in build/ only.
Record: name[32], u32 fields, u32 parts, u32 quads (positions follow), u32 overlay, f32 partial, i32 item or -1,
{u32 offset, u32 value}[fields], {name[32], f32[16] column-major}[parts], f32[quads][4][3]. A name of 0 bytes ends it.
"""
import json
import math
import random
import re
import struct
import sys

PI = math.pi
rad = math.radians
cos, sin = math.cos, math.sin


def consts():
    out = {}
    for f in ("src/inc/contract.inc", "src/inc/parity.inc"):
        for line in open(f):
            m = re.match(r"\.set\s+(\w+)\s*,\s*([^;]+)", line)
            if m:
                try:
                    out[m[1]] = eval(m[2].replace("/", "//"), {}, out)
                except Exception:
                    pass
    return out


C = consts()
D = C["EN_DATA0"]


def f32(x):
    return struct.unpack("<f", struct.pack("<f", x))[0]


def wrap(d):
    d = math.fmod(d, 360.0)
    return d - 360 if d >= 180 else d + 360 if d < -180 else d


def mul(a, b):
    return [[sum(a[i][k] * b[k][j] for k in range(4)) for j in range(4)] for i in range(4)]


def ident():
    return [[float(i == j) for j in range(4)] for i in range(4)]


def T(x, y, z):
    m = ident()
    m[0][3], m[1][3], m[2][3] = x, y, z
    return m


def S(x, y=None, z=None):
    m = ident()
    m[0][0], m[1][1], m[2][2] = x, x if y is None else y, x if z is None else z
    return m


def RX(a):
    m = ident()
    m[1][1], m[1][2], m[2][1], m[2][2] = cos(a), -sin(a), sin(a), cos(a)
    return m


def RY(a):
    m = ident()
    m[0][0], m[0][2], m[2][0], m[2][2] = cos(a), sin(a), -sin(a), cos(a)
    return m


def RZ(a):
    m = ident()
    m[0][0], m[0][1], m[1][0], m[1][1] = cos(a), -sin(a), sin(a), cos(a)
    return m


def chain(*ms):
    m = ident()
    for x in ms:
        m = mul(m, x)
    return m


X, Y, Z, XR, YR, ZR = range(6)


class Case:
    """The inputs of one entity, as an owner module leaves them in its EN."""

    def __init__(self, r, name):
        self.name, self.r, self.fields = name, r, []
        u = r.uniform
        self.a = f32(r.choice((0.0, 0.25, 0.5, 0.9375)))
        self.pos = [f32(u(-4, 4)) for _ in range(3)]
        self.id = r.randrange(1, 5000)
        self.age = r.randrange(0, 2000)
        self.body, self.pbody = f32(u(-180, 180)), 0
        self.pbody = f32(self.body + u(-20, 20))
        self.head = f32(self.body + u(-50, 50))
        self.phead = f32(self.head + u(-20, 20))
        self.pitch, self.ppitch = f32(u(-60, 60)), f32(u(-60, 60))
        self.limb, self.limbspd, self.plimbspd = f32(u(0, 60)), f32(u(0, 1)), f32(u(0, 1))
        self.baby = self.hurt = self.sneak = self.aggr = False
        self.death = self.swing = 0
        self.item = -1
        self.white = 0.0
        self.sprint = self.water = self.ground = False
        self.turn = self.rot2 = None                # rotation in place of the body's yaw, species_rotations

    def word(self, i, v):
        self.fields.append((D + 4 * i, v & 0xFFFFFFFF))

    def wordf(self, i, v):
        self.fields.append((D + 4 * i, struct.unpack("<I", struct.pack("<f", v))[0]))

    def at(self, off, v):
        self.fields.append((off, struct.unpack("<I", struct.pack("<f", v))[0]))

    def pack(self):
        fs = list(self.fields)

        def flt(n, v):
            fs.append((C[n], struct.unpack("<I", struct.pack("<f", v))[0]))
        for i, p in enumerate(self.pos):
            lo, hi = struct.unpack("<II", struct.pack("<d", p))
            for n in ("EN_POS", "EN_PREV"):
                fs += [(C[n] + 8 * i, lo), (C[n] + 8 * i + 4, hi)]
        fs += [(C["EN_ID"], self.id), (C["EN_AGE"], self.age), (C["EN_DEATHTIME"], self.death),
               (C["EN_HURTTIME"], 5 if self.hurt else 0), (C["EN_SWING"], self.swing)]
        extra = (C["EF2_SPRINT"] if self.sprint else 0) | (C["EF2_INWATER"] if self.water else 0)
        extra |= C["EF2_GROUND"] if self.ground else 0
        flags = extra | C["EF2_ALIVE"] | (C["EF2_BABY"] if self.baby else 0) | (C["EF2_SNEAK"] if self.sneak else 0)
        fs.append((C["EN_FLAGS"], flags | (C["EF2_AGGRESSIVE"] if self.aggr else 0)))
        for n, v in (("EN_BODYYAW", self.body), ("EN_PBODYYAW", self.pbody), ("EN_HEADYAW", self.head),
                     ("EN_PHEADYAW", self.phead), ("EN_PITCH", self.pitch), ("EN_PPITCH", self.ppitch),
                     ("EN_LIMB", self.limb), ("EN_LIMBSPD", self.limbspd), ("EN_LIMBPSPD", self.plimbspd),
                     ("EN_HEIGHT", 1.0), ("EN_HEALTH", 0.0 if self.death else 10.0)):
            flt(n, v)
        return fs


class State:
    def __init__(self, c):
        a = c.a
        self.body = c.pbody + wrap(c.body - c.pbody) * a
        head = c.phead + wrap(c.head - c.phead) * a
        walk = c.death == 0
        self.pos = (c.limb - c.limbspd * (1 - a)) * (3 if c.baby else 1) if walk else 0.0
        self.speed = min(c.plimbspd + (c.limbspd - c.plimbspd) * a, 1.0) if walk else 0.0
        self.age = c.age + a
        self.y = wrap(head - self.body)
        self.x = c.ppitch + (c.pitch - c.ppitch) * a
        self.swing = (c.swing - 1 + a) / 6 if c.swing else 0.0


class Poses(dict):
    def __init__(self, model):
        super().__init__()
        self.model, self.hidden, self.skipped = model, set(), set()

        def walk(p):
            for n in sorted(p["children"]):
                self.setdefault(n, list(p["children"][n]["pose"]))
                walk(p["children"][n])
        self.outer = "" if "root" in model["children"] else "root"     # an inner root has the name (allay, vex)
        self[self.outer] = list(model["pose"])
        walk(model)


def head(p, s):
    p["head"][XR], p["head"][YR] = rad(s.x), rad(s.y)


def quadruped(p, s, k=1.4, f=0.6662):
    head(p, s)
    legs(p, s, k * s.speed, f)


def legs(p, s, amp, f=0.6662):
    p["right_hind_leg"][XR] = p["left_front_leg"][XR] = cos(s.pos * f) * amp
    p["left_hind_leg"][XR] = p["right_front_leg"][XR] = cos(s.pos * f + PI) * amp


def bob(p, n, age, k):
    p[n][ZR] += k * (cos(age * 0.09) * 0.05 + 0.05)
    p[n][XR] += k * sin(age * 0.067) * 0.05


def humanoid(p, s, c, zombie=False, bow=False, held=False):
    head(p, s)
    ra, la, rl, ll, h, b = (p[n] for n in ("right_arm", "left_arm", "right_leg", "left_leg", "head", "body"))
    w = s.pos * 0.6662
    ra[XR], la[XR] = cos(w + PI) * s.speed, cos(w) * s.speed
    rl[XR], ll[XR] = cos(w) * 1.4 * s.speed, cos(w + PI) * 1.4 * s.speed
    rl[YR] = rl[ZR] = 0.005
    ll[YR] = ll[ZR] = -0.005
    if bow:
        ra[YR], la[YR] = -0.1 + h[YR], 0.1 + h[YR] + 0.4
        ra[XR] = la[XR] = -PI / 2 + h[XR]
    else:
        ra[YR] = la[YR] = 0.0
        if held:
            ra[XR] = ra[XR] * 0.5 - PI / 10
    sw = s.swing
    if sw > 0:
        by = sin(math.sqrt(sw) * PI * 2) * 0.2
        b[YR] = by
        k = 0.5 if c.baby else 1.0
        ra[Z], ra[X] = sin(by) * 5 * k, -cos(by) * 5 * k
        la[Z], la[X] = -sin(by) * 5 * k, cos(by) * 5 * k
        ra[YR] += by
        la[YR] += by
        la[XR] += by
        aa = sin((1 - (1 - sw) ** 4) * PI)
        ra[XR] -= aa * 1.2 + sin(sw * PI) * -(h[XR] - 0.7) * 0.75
        ra[YR] += by * 2
        ra[ZR] += sin(sw * PI) * -0.4
    if zombie:
        up = not c.baby or not held
        drop = -PI / (1.5 if c.aggr else 2.25) if up else 0.0
        ym = (1 if up else -1) * sin(sw * PI)
        xm = sin((1 - (1 - sw) ** 2) * PI)
        x, y = drop + ym * 1.2 - xm * 0.4, 0.1 - ym * 0.6
        ra[XR] = la[XR] = x
        ra[YR], la[YR] = (-y, y) if up else (y, -y)
        ra[ZR] = la[ZR] = 0.0
    if c.sneak:
        b[XR] = 0.5
        ra[XR] += 0.4
        la[XR] += 0.4
        for l in (rl, ll):
            l[Z] += 4.0
        h[Y] += 4.2
        for q in (b, ra, la):
            q[Y] += 3.2
    bob(p, "right_arm", s.age, 1)
    bob(p, "left_arm", s.age, -1)


# one function per species: sets words, returns (model, pose function, scale matrix, rotation function)
def common(c, dead=True):
    r = c.r
    c.hurt = r.random() < 0.3
    if dead and r.random() < 0.2:
        c.death = r.randrange(1, 20)


def player(c):
    common(c)
    c.sneak = c.r.random() < 0.4
    c.swing = c.r.choice((0, 0, 1, 3, 6))
    held = c.r.random() < 0.5
    c.item = 0 if held else -1
    lo, hi = c.r.randrange(1 << 32), c.r.randrange(1 << 32)
    c.fields += [(C["EN_UUID"], lo), (C["EN_UUID"] + 4, hi), (C["EN_UUID"] + 8, 0), (C["EN_UUID"] + 12, 0)]
    h = lo ^ hi                                     # UUID.hashCode, floorMod 18, 9 skins slim then 9 wide
    h = (h - (1 << 32) if h >> 31 else h) % 18
    slim = h < 9
    return ("player_slim#main" if slim else "player#main"), lambda p, s: humanoid(p, s, c, held=held), S(0.9375)


def zombie(c):
    common(c)
    c.baby, c.aggr = c.r.random() < 0.4, c.r.random() < 0.5
    c.swing = c.r.choice((0, 0, 2, 5))
    return "zombie_baby#main" if c.baby else "zombie#main", lambda p, s: humanoid(p, s, c, zombie=True), None


def skeleton(c):
    common(c)
    c.aggr = c.r.random() < 0.6
    c.item = 1 if c.aggr else -1                    # a bow
    return "skeleton#main", lambda p, s: humanoid(p, s, c, bow=c.aggr), None


def creeper(c):
    c.hurt = c.r.random() < 0.2
    old = c.r.randrange(0, 29)
    new = old + 1 if c.r.random() < 0.6 else old
    c.word(0, new)
    c.word(1, old)
    c.word(6, 30)
    g = (old + c.a * (new - old)) / 28
    c.white = 0.0 if int(g * 10) % 2 == 0 else min(max(g, 0.5), 1.0)
    wob = 1 + sin(g * 100) * g * 0.01
    s4 = min(max(g, 0), 1) ** 4
    xz, y = (1 + s4 * 0.4) * wob, (1 + s4 * 0.1) / wob

    def pose(p, s):
        head(p, s)
        p["left_hind_leg"][XR] = p["right_front_leg"][XR] = cos(s.pos * 0.6662) * 1.4 * s.speed
        p["right_hind_leg"][XR] = p["left_front_leg"][XR] = cos(s.pos * 0.6662 + PI) * 1.4 * s.speed
    return "creeper#main", pose, S(xz, y, xz)


def spider(c):
    common(c)

    def pose(p, s):
        head(p, s)
        w = s.pos * 0.6662
        for n, o in (("hind", 0), ("middle_hind", PI), ("middle_front", PI / 2), ("front", PI * 1.5)):
            sw, st = -(cos(w * 2 + o) * 0.4) * s.speed, abs(sin(w + o) * 0.4) * s.speed
            r, l = p[f"right_{n}_leg"], p[f"left_{n}_leg"]
            r[YR] += sw
            l[YR] -= sw
            r[ZR] += st
            l[ZR] -= st
    return "spider#main", pose, None


def animal(adult, baby):
    def f(c):
        common(c)
        c.baby = c.r.random() < 0.4
        return baby if c.baby else adult, quadruped, None
    return f


def sheep(c):
    common(c)
    c.baby = c.r.random() < 0.4
    t = c.r.choice((0, 0, 2, 20, 38, 40))
    c.at(C["EN_EXTRA"] + 44, 0.0)
    c.fields[-1] = (C["EN_EXTRA"] + 44, t)

    def pose(p, s):
        quadruped(p, s)
        k = 0 if t <= 0 else 1 if 4 <= t <= 36 else (t - c.a) / 4 if t < 4 else -((t - 40) - c.a) / 4
        ang = PI / 5 + 0.21991149 * sin((t - 4 - c.a) / 32 * 28.7) if 4 < t <= 36 else PI / 5 if t > 0 else rad(s.x)
        p["head"][Y] += k * 9 * (0.5 if c.baby else 1)
        p["head"][XR] = ang
    return "sheep_baby#main" if c.baby else "sheep#main", pose, None


def chicken(c):
    common(c)
    c.baby = c.r.random() < 0.4
    fl = [f32(c.r.uniform(0, 5)), f32(c.r.uniform(0, 5)), f32(c.r.random()), f32(c.r.random())]
    for i, v in enumerate(fl):                      # flap now, before, spread now, before
        c.at(C["EN_EXTRA"] + 44 + 4 * i, v)

    def pose(p, s):
        flap, spd = fl[1] + (fl[0] - fl[1]) * c.a, fl[3] + (fl[2] - fl[3]) * c.a
        ang = (sin(flap) + 1) * spd
        p["right_leg"][XR] = cos(s.pos * 0.6662) * 1.4 * s.speed
        p["left_leg"][XR] = cos(s.pos * 0.6662 + PI) * 1.4 * s.speed
        p["right_wing"][ZR], p["left_wing"][ZR] = ang, -ang
        if not c.baby:
            head(p, s)
    return "chicken_baby#main" if c.baby else "chicken#main", pose, None


def enderman(c):
    common(c)

    def pose(p, s):
        humanoid(p, s, c)
        for n in ("right_arm", "left_arm", "right_leg", "left_leg"):
            p[n][XR] = min(max(p[n][XR] * 0.5, -0.4), 0.4)
    return "enderman#main", pose, None


def cube(c, slime):
    common(c)
    size = c.r.choice((1, 2, 4))
    now, old = f32(c.r.uniform(-0.5, 1)), f32(c.r.uniform(-0.5, 1))
    c.word(0, size)
    c.wordf(3, now)
    c.wordf(4, old)
    q = old + (now - old) * c.a

    def pose(p, s):
        if not slime:
            for i in range(8):
                p[f"cube{i}"][Y] = -(4 - i) * max(q, 0) * 1.7
    k = q / (size * 0.5 + 1)
    w = 1 / (k + 1)
    m = S(w * size, size / w, w * size)
    return ("slime#main" if slime else "magma_cube#main"), pose, chain(S(0.999), T(0, 0.001, 0), m) if slime else m


def blaze(c):
    common(c)

    def pose(p, s):
        a = s.age * PI * -0.1
        for i in range(12):
            if i == 4:
                a = PI / 4 + s.age * PI * 0.03
            if i == 8:
                a = 0.47123894 + s.age * PI * -0.05
            r = (9, 7, 5)[i // 4]
            y = (-2 + cos((i * 2 + s.age) * 0.25), 2 + cos((i * 2 + s.age) * 0.25),
                 11 + cos((i * 1.5 + s.age) * 0.5))[i // 4]
            p[f"part{i}"][:3] = [cos(a) * r, y, sin(a) * r]
            a += PI / 2
        head(p, s)
    return "blaze#main", pose, None


def ghast(c):
    common(c)

    def pose(p, s):
        for i in range(9):
            p[f"tentacle{i}"][XR] = 0.2 * sin(s.age * 0.3 + i) + 0.4
    return "ghast#main", pose, None


def tri(x, per):
    return abs(math.fmod(x, per) - per / 2) / (per / 2) * 2 - 1


def golem(c):
    common(c)

    def pose(p, s):
        t = tri(s.pos, 13)
        p["right_arm"][XR], p["left_arm"][XR] = (-0.2 + 1.5 * t) * s.speed, (-0.2 - 1.5 * t) * s.speed
        head(p, s)
        for n, k in (("right_leg", -1.5), ("left_leg", 1.5)):
            p[n][XR], p[n][YR] = k * t * s.speed, 0
    return "iron_golem#main", pose, None


def villager(c):
    common(c)
    c.baby = c.r.random() < 0.4

    def pose(p, s):
        head(p, s)
        p["head"][ZR] = 0
        for n, o in (("right_leg", 0), ("left_leg", PI)):
            p[n][XR], p[n][YR] = cos(s.pos * 0.6662 + o) * 0.7 * s.speed, 0
    return "villager_baby#main" if c.baby else "villager#main", pose, None


def witch(c):
    common(c)

    def pose(p, s):
        head(p, s)
        for n, o in (("right_leg", 0), ("left_leg", PI)):
            p[n][XR] = cos(s.pos * 0.6662 + o) * 0.7 * s.speed
        k = 0.01 * (c.id % 10)
        p["nose"][XR], p["nose"][ZR] = rad(sin(s.age * k) * 4.5), rad(cos(s.age * k) * 2.5)
    return "witch#main", pose, None


def ravager(c):
    common(c)

    def pose(p, s):
        head(p, s)
        n = p["neck"]
        y = -sin(n[XR])
        n[X], n[Y], n[Z], n[XR] = 0, -7 - y, 5.5, 0
        p["mouth"][XR] = PI * 0.01
        legs(p, s, 0.4 * s.speed)
    return "ravager#main", pose, None


SPECIES = {
    "player": player, "zombie": zombie, "skeleton": skeleton, "creeper": creeper, "spider": spider,
    "pig": animal("pig#main", "pig_baby#main"), "cow": animal("cow#main", "cow_baby#main"), "sheep": sheep,
    "chicken": chicken, "enderman": enderman, "slime": lambda c: cube(c, True),
    "magma_cube": lambda c: cube(c, False), "blaze": blaze, "ghast": ghast, "iron_golem": golem,
    "villager": villager, "witch": witch, "ravager": ravager,
}


# ---- the rest, from tame.rs, equine.rs, aquatic.rs, body_anim.rs, piglin.rs, vex.rs, phantom.rs, shulker.rs
def lerp(t, a, b):
    return a + (b - a) * t


def pair(c, lo=0.0, hi=1.0):
    return f32(c.r.uniform(lo, hi)), f32(c.r.uniform(lo, hi))


def add(p, n, x=0, y=0, z=0):
    p[n][X] += x
    p[n][Y] += y
    p[n][Z] += z


U = C["EN_EXTRA"] + 40                              # passive.s P_U


def wolf(c):
    common(c)
    c.baby, mood = c.r.random() < 0.4, c.r.choice(("wild", "tame", "sit", "angry"))
    c.word(2, {"tame": 2, "sit": 2 | 8}.get(mood, 0))
    c.word(9, 100 if mood == "angry" else 0)
    sh, so = pair(c, 0, 2) if c.r.random() < 0.5 else (0.0, 0.0)
    be, bo = pair(c)
    for o, v in ((12, sh), (16, so), (20, be), (24, bo)):
        c.at(U + o, v)
    shake, roll = lerp(c.a, so, sh), lerp(c.a, bo, be) * 0.15 * PI

    def br(o):
        q = min(max((shake + o) / 1.8, 0), 1)
        return sin(q * PI) * sin(q * PI * 11) * 0.15 * PI

    def pose(p, s):
        p["tail"][YR] = 0 if mood == "angry" else cos(s.pos * 0.6662) * 1.4 * s.speed
        if mood == "sit":
            k = 0.5 if c.baby else 1
            add(p, "body", 0, 4 * k, -2 * k)
            p["body"][XR] = PI / 4
            add(p, "tail", 0, 9 * k, -2 * k)
            for sd, m in (("right", 1), ("left", -1)):
                add(p, sd + "_hind_leg", 0, 6.7 * k, -5 * k)
                p[sd + "_hind_leg"][XR] = PI * 1.5
                add(p, sd + "_front_leg", m * 0.01 * k, k)
                p[sd + "_front_leg"][XR] = 5.811947
            if c.baby:
                p["body"][XR] -= PI / 2
            else:
                p["upper_body"][Y] += 2
                p["upper_body"][XR], p["upper_body"][YR] = PI * 0.4, 0
        else:
            legs(p, s, 1.4 * s.speed)
        p["body"][ZR] = br(-0.16)
        if c.baby:
            p["head"][ZR], p["tail"][ZR] = roll + br(0), br(-0.2)
        else:
            p["real_head"][ZR], p["upper_body"][ZR], p["real_tail"][ZR] = roll + br(0), br(-0.08), br(-0.2)
        head(p, s)
        hp = 0.0 if c.death else 10.0
        p["tail"][XR] = 1.5393804 if mood == "angry" else PI / 5 if mood == "wild" else (0.55 - (40 - hp) / 40 * 0.4) * PI
    c.at(C["EN_MAXHP"], 40.0)
    return "wolf_baby#main" if c.baby else "wolf#main", pose, None


def cat(c, ocelot=False):
    common(c)
    c.baby, mode = c.r.random() < 0.4, c.r.choice(("walk", "crouch", "sprint") if ocelot else ("walk", "crouch", "sprint", "sit", "lie"))
    c.sneak, c.sprint = mode == "crouch", mode == "sprint"
    c.lie = 0
    li = lo = tl = to = rl = ro = 0.0
    if mode == "lie":
        (li, lo), (tl, to), (rl, ro) = pair(c), pair(c), pair(c)
    if not ocelot:
        c.word(2, 2 | (8 if mode == "sit" else 0))
        for i, v in enumerate((li, lo, tl, to, rl, ro)):
            c.at(U + 8 + 4 * i, v)
    lie, lt, relax = lerp(c.a, lo, li), lerp(c.a, to, tl), lerp(c.a, ro, rl)
    c.lie = lie

    def rot(t, a, b):
        return a + t * wrap(b - a)

    def pose(p, s):
        k, w = 0.5 if c.baby else 1, s.pos * 0.6662
        t1, t2 = p.get("tail1"), p.get("tail2")
        if mode == "crouch":
            add(p, "body", 0, k)
            add(p, "head", 0, 2 * k)
            add(p, "tail1", 0, k)
            add(p, "tail2", 0, -4 * k, 2 * k)
            t1[XR] = t2[XR] = PI / 2
        elif mode == "sprint":
            t2[Y] = t1[Y]
            t2[Z] += 2 * k
            t1[XR] = t2[XR] = PI / 2
        head(p, s)
        rh, lh, rf, lf, b, h = (p[n] for n in ("right_hind_leg", "left_hind_leg", "right_front_leg", "left_front_leg", "body", "head"))
        if mode != "sit":
            if not c.baby:
                b[XR] = PI / 2
            lh[XR] = cos(w) * s.speed
            if mode == "sprint":
                rh[XR], lf[XR], rf[XR] = cos(w + 0.3) * s.speed, cos(w + PI + 0.3) * s.speed, cos(w + PI) * s.speed
                t2[XR] = 1.7278761 + PI / 10 * cos(s.pos) * s.speed
            else:
                rh[XR] = lf[XR] = cos(w + PI) * s.speed
                rf[XR] = cos(w) * s.speed
                t2[XR] = 1.7278761 + (0.47123894 if mode == "crouch" else PI / 4) * cos(s.pos) * s.speed
        elif c.baby:
            b[XR] -= 0.43633232
            b[Y] += 1.25
            h[Z] += 0.75
            t1[XR] += 0.5454154
            add(p, "tail1", 0, 4, -0.9)
            lh[Z] -= 0.9
            rh[Z] -= 0.9
        else:
            b[XR] = PI / 4
            add(p, "body", 0, -4, 5)
            add(p, "head", 0, -3.3, 1)
            add(p, "tail1", 0, 8, -2)
            add(p, "tail2", 0, 2, -0.8)
            t1[XR], t2[XR] = 1.7278761, 2.670354
            for q in (lf, rf):
                q[XR] = -PI / 20
                q[Y] += 2
                q[Z] -= 2
            for q in (lh, rh):
                q[XR] = -PI / 2
                q[Y] += 3
                q[Z] -= 4
        if lie > 0 and c.baby:
            b[X] += 1
            h[XR], h[ZR] = rot(lie, h[XR], PI / 18), rot(lie, h[ZR], -PI * 5 / 12)
            add(p, "head", 1.5, 0.75, -0.5)
            rf[XR] = -PI / 4
            add(p, "right_front_leg", 3.5, -0.5)
            lf[XR] = -PI / 2
            add(p, "left_front_leg", 1.5, -1, -2)
            rh[XR], rh[YR], rh[ZR] = PI * 2 / 9, PI / 9, -PI / 9
            add(p, "right_hind_leg", 2.5, -0.25, 0.5)
            add(p, "left_hind_leg", 1.5, 0, -1)
            for i, v in ((XR, -PI / 6), (YR, 0), (ZR, -PI / 18)):
                t1[i] += rot(lt, t1[i], v)
            add(p, "tail1", 1, 0.5, -0.25)
        elif lie > 0:
            h[ZR], h[YR] = rot(lie, h[ZR], -1.2707963), rot(lie, h[YR], 1.2707963)
            lf[XR], rf[XR], rf[ZR] = -1.2707963, -0.47079635, -0.2
            rf[X] += 1
            lh[XR], rh[XR], rh[ZR] = -0.4, 0.5, -0.5
            add(p, "right_hind_leg", 0.8, 2)
            t1[XR], t2[XR] = rot(lt, t1[XR], 0.8), rot(lt, t2[XR], -0.4)
        if relax > 0:
            h[XR] = rot(relax, h[XR], -0.58177644)
    if lie > 0:
        c.rot2 = chain(T(0.4 * lie, 0.15 * lie, 0.1 * lie), RZ(rad(90 * lie)))
    n = "ocelot" if ocelot else "cat"
    return f"{n}_baby#main" if c.baby else f"{n}#main", pose, None


def equine(kind):
    donkey = kind in ("donkey", "mule")

    def f(c):
        common(c)
        c.baby, c.water = c.r.random() < 0.4, c.r.random() < 0.3
        c.wander = True
        en, eo = pair(c) if c.r.random() < 0.5 else (0.0, 0.0)
        sn, so = pair(c) if c.r.random() < 0.5 else (0.0, 0.0)
        mouth, tail = f32(c.r.random()), c.r.random() < 0.5
        c.wordf(2, mouth)
        for i, v in ((4, en), (5, eo), (6, sn), (7, so)):
            c.wordf(i, v)
        c.word(9, (1 << 13 if tail else 0) | 1 << 10 | 1 << 17)     # tail, chests, ridden: nothing hidden

        def pose(p, s):
            a, o, oy, oz, ox, to = ((PI / 12, 12, 0, 4, -PI / 3, 0) if not c.baby else (PI / 12, 4, 0, 0, -PI / 3, -PI / 2) if not donkey
                                    else (PI / 3, 1, 0, 0.5, 0, -PI / 4))
            cl, hx = rad(min(max(s.y, -20), 20)), rad(s.x)
            if s.speed > 0.2:
                hx += cos(s.pos * 0.8) * 0.15 * s.speed
            eat, st = lerp(c.a, eo, en), lerp(c.a, so, sn)
            i, big = 1 - st, 1 - max(st, eat)
            l1 = cos((0.2 if c.water else 1) * s.pos * 0.6662 + PI)
            lx = l1 * 0.8 * s.speed
            hp = p["head_parts"]
            hp[XR] = st * (PI / 12 + hx) + eat * (2.1816616 + sin(s.age) * 0.05) + big * (PI / 6 + hx + mouth * sin(s.age) * 0.05)
            hp[YR] = st * cl + big * cl
            if c.baby and donkey:
                hp[Y], hp[Z] = lerp(eat, hp[Y], -1.2), lerp(st, hp[Z], -3.6)
            else:
                d = (-2, 2) if c.baby else (-8, 7)
                hp[Y] += lerp(eat, lerp(st, 0, d[0]), d[1])
                hp[Z] = lerp(st, hp[Z], -4)
            p["body"][XR] = st * (-PI / 4) + i * p["body"][XR]
            lf, rf, lh, rh = (p[n] for n in ("left_front_leg", "right_front_leg", "left_hind_leg", "right_hind_leg"))
            lf[Y] -= o * st
            lf[Z] += oz * st
            rf[Y], rf[Z] = lf[Y], lf[Z]
            b = cos(s.age * 0.6 + PI)
            lh[XR], rh[XR] = a * st - l1 * 0.5 * s.speed * i, a * st + l1 * 0.5 * s.speed * i
            lf[XR], rf[XR] = (ox + b) * st + lx * i, (ox - b) * st - lx * i
            if c.baby and donkey:
                lh[Y] = lerp(st, lh[Y], -0.3)
                rh[Y] = lerp(st, lh[Y], -0.3)
            k, t = 0.5 if c.baby else 1, p["tail"]
            t[XR] = to + PI / 6 + s.speed * 0.75
            t[Y] += s.speed * k
            t[Z] += s.speed * 2 * k
            t[YR] = cos(s.age * 0.7) if tail else 0
            if c.baby and donkey:
                hx = rad(-30)
                hp[XR] = st * (PI / 12 + hx) + eat * (PI / 2 + sin(s.age) * 0.05) + big * (PI / 6 + hx + mouth * sin(s.age) * 0.05)
        return f"{kind}_baby#main" if c.baby else f"{kind}#main", pose, None
    return f


def squid(c):
    common(c)
    c.baby = c.r.random() < 0.4
    (tn, to), (xn, xo), (zn, zo) = pair(c, 0, 0.8), pair(c, -90, 0), pair(c, -180, 180)
    for i, v in enumerate((tn, to, xn, xo, zn, zo)):
        c.at(U + 4 + 4 * i, v)

    def pose(p, s):
        for i in range(8):
            p[f"tentacle{i}"][XR] = lerp(c.a, to, tn)
    c.turn = lambda s: chain(T(0, 0.25 if c.baby else 0.5, 0), RY(rad(180 - s.body)), RX(rad(lerp(c.a, xo, xn))),
                             RY(rad(lerp(c.a, zo, zn))), T(0, -0.6 if c.baby else -1.2, 0))
    return "squid_baby#main" if c.baby else "squid#main", pose, None


def fish(kind):
    def f(c):
        common(c)
        c.water = c.r.random() < 0.5
        dry = not c.water
        a, k = (1.3, 1.7) if kind == "salmon" and dry else (1, 1)
        big = c.r.randrange(2)
        if kind == "tropical_fish":
            c.word(0, big)
        if kind == "salmon":
            c.fields.append((D, 9 | 1 << 8))        # P_VAR 1: medium

        def turn(s):
            m = chain(RY(rad(180 - s.body)), RY(rad(a * 4.3 * sin(k * 0.6 * s.age))))
            return chain(m, T(0.1, 0.1, -0.1) if kind == "cod" else T(0.2, 0.1, 0), RZ(PI / 2)) if dry else m
        c.turn = turn

        def pose(p, s):
            if kind == "salmon":
                p["body_back"][YR] = -a * 0.25 * sin(k * 0.6 * s.age)
            else:
                p["tail_fin" if kind == "cod" else "tail"][YR] = -(1.5 if dry else 1) * 0.45 * sin(0.6 * s.age)
        return {"cod": "cod#main", "salmon": "salmon#main",
                "tropical_fish": ("tropical_fish_small#main", "tropical_fish_large#main")[big]}[kind], pose, None
    return f


def puffer(c):
    common(c)
    st = c.r.randrange(3)
    c.word(0, st)

    def pose(p, s):
        fin = 0.2 - 0.4 * sin(s.age * 0.2)
        n = "blue_fin" if "right_blue_fin" in p else "fin"
        p["right_" + n][ZR], p["left_" + n][ZR] = -fin, fin
    c.turn = lambda s: chain(T(0, cos(s.age * 0.05) * 0.08, 0), RY(rad(180 - s.body)))
    return ("pufferfish_small#main", "pufferfish_medium#main", "pufferfish_big#main")[st], pose, None


def dolphin(c):
    common(c)
    c.baby, go = c.r.random() < 0.4, c.r.random() < 0.6
    lo, hi = struct.unpack("<II", struct.pack("<d", 0.1 if go else 0.0))
    c.fields += [(C["EN_VEL"], lo), (C["EN_VEL"] + 4, hi)]

    def pose(p, s):
        p["body"][XR], p["body"][YR] = rad(s.x), rad(s.y)
        if go:
            w = cos(s.age * 0.3)
            p["body"][XR] += -0.05 - 0.05 * w
            p["tail"][XR], p["tail_fin"][XR] = -0.1 * w, -0.2 * w
    return "dolphin_baby#main" if c.baby else "dolphin#main", pose, None


def hoglin(c):
    common(c)
    c.baby = c.r.random() < 0.4
    t = c.r.choice((0, 0, 3, 7, 10))
    c.word(3, t)

    def pose(p, s):
        e = s.speed * sin(s.pos)
        p["right_ear"][ZR], p["left_ear"][ZR] = -PI * 2 / 9 - e, PI * 2 / 9 + e
        f = 1 - abs(10 - 2 * t) / 10
        p["head"][YR], p["head"][XR] = rad(s.y), 0.87266463 + (-PI / 9 - 0.87266463) * f
        if c.baby:
            p["head"][Y] += f * 2.5
        p["right_front_leg"][XR] = p["left_hind_leg"][XR] = cos(s.pos) * 1.2 * s.speed
        p["left_front_leg"][XR] = p["right_hind_leg"][XR] = cos(s.pos + PI) * 1.2 * s.speed
    return "hoglin_baby#main" if c.baby else "hoglin#main", pose, None


def zpiglin(c):
    m, pose, k = zombie(c)

    def f(p, s):
        pose(p, s)
        d, w, amp = rad(5 if c.baby else 30), s.age * 0.1 + s.pos * 0.5, 0.08 + s.speed * 0.4
        p["left_ear"][ZR], p["right_ear"][ZR] = -d - cos(w * 1.2) * amp, d + cos(w) * amp
    return "zombified_piglin_baby#main" if c.baby else "zombified_piglin#main", f, None


def vex(c):
    common(c)
    charge = c.r.random() < 0.5
    c.word(9, 1 << 4 if charge else 0)
    held = c.r.random() < 0.5
    c.item = 0 if held else -1

    def pose(p, s):
        head(p, s)
        b = cos(rad(s.age * 5.5)) * 0.1
        ra, la = p["right_arm"], p["left_arm"]
        ra[ZR], la[ZR] = PI / 5 + b, -(PI / 5 + b)
        p["body"][XR] = 0 if charge else PI / 20
        if charge:
            ra[XR], ra[YR], ra[ZR] = PI * 7 / 6 if held else -1.2217305, PI / 12, -0.47123888 - b
            if not held:
                la[XR], la[YR], la[ZR] = -1.2217305, -PI / 12, 0.47123888 + b
        w = 1.0995574 + rad(cos(rad(s.age * 45.836624)) * 16.2)
        l, r = p["left_wing"], p["right_wing"]
        l[YR], r[YR] = w, -w
        l[XR] = r[XR] = r[ZR] = 0.47123888
        l[ZR] = -0.47123888
    return "vex#main", pose, None


def phantom(c):
    common(c)
    size = c.r.randrange(0, 5)
    c.word(0, size)

    def pose(p, s):
        f = rad((c.id * 3 + s.age) * 7.448451)
        w, t = cos(f) * rad(16), -rad(5 + cos(f * 2) * 5)
        for n in ("base", "tip"):
            p[f"left_wing_{n}"][ZR], p[f"right_wing_{n}"][ZR], p[f"tail_{n}"][XR] = w, -w, t
    c.rot2 = RX(rad(c.ppitch + (c.pitch - c.ppitch) * c.a))
    return "phantom#main", pose, chain(S(1 + 0.15 * size), T(0, 1.3125, 0.1875))


def guardian(c):
    """elder_guardian: guardian.rs tail_and_spikes for some ticks in water, look_at with the camera at 0, 0, 0. The test
    draws it at the ticks before as well: how many, whether it swam until then, whether it does now."""
    common(c)
    n, was, now, c.water = c.r.randrange(0, 31), c.r.random() < 0.5, c.r.random() < 0.6, True
    tn = to = 0.0                                   # as entmodel.s meets one: Mob::new has other, unseen values
    sn = so = 0.0 if was else 1.0
    speed = 0.125
    for _ in range(n):
        to, so = tn, sn
        if now:
            speed = 4.0 if speed < 0.5 else speed + (0.5 - speed) * 0.1
        else:
            speed += (0.125 - speed) * 0.2
        tn += speed
        sn += (0.0 - sn) * 0.25 if now else (1.0 - sn) * 0.06
    c.word(2, now << 18)                            # HDF_MOVING
    c.fields.append((C["EN_EXTRA"] + 72, 1 << 31 | (was << 18) >> 8 | n))
    ey = 0.0 if 0.0 - (c.pos[1] + 0.5) > 0 else 1.0
    yaw, pitch = rad(c.head), rad(c.pitch)
    view = (-sin(yaw) * cos(pitch), cos(yaw) * cos(pitch))
    d = math.hypot(c.pos[0], c.pos[2])
    dot = view[0] * c.pos[2] / d - view[1] * c.pos[0] / d
    ex = math.copysign(math.sqrt(abs(dot)) * 2, dot)

    def pose(p, s):
        head(p, s)
        out = (1 - lerp(c.a, so, sn)) * 0.55
        xs, ys, zs = (0, 0, 8, -8, -8, 8, 8, -8, 0, 0, 8, -8), (-8,) * 4 + (0,) * 4 + (8,) * 4, (8, -8, 0, 0, -8, -8, 8, 8, 8, -8, 0, 0)
        for i in range(12):
            o = 1 + cos(s.age * 1.5 + i) * 0.01 - out
            p[f"spike{i}"][:3] = [xs[i] * o, 16 + ys[i] * o, zs[i] * o]
        p["eye"][X], p["eye"][Y] = ex, ey
        t = sin(lerp(c.a, to, tn)) * PI
        for i in range(3):
            p[f"tail{i}"][YR] = t * 0.05 * (i + 1)
    return "elder_guardian#main", pose, None


def strider(c):
    common(c)
    c.baby, ridden = c.r.random() < 0.4, c.r.random() < 0.3
    c.word(9, 1 << 17 if ridden else 0)

    def pose(p, s):
        k, q = min(s.speed, 0.25), s.pos * 1.5
        b, l, r = p["body"], p["left_leg"], p["right_leg"]
        b[XR], b[YR], b[ZR] = 0 if ridden else rad(s.x), 0 if ridden else rad(s.y), 0.1 * sin(q) * 4 * k
        l[XR], r[XR] = sin(q / 2) * 2 * k, sin(q / 2 + PI) * 2 * k
        l[ZR], r[ZR] = PI / 18 * cos(q / 2) * k, PI / 18 * cos(q / 2 + PI) * k
        flow = cos(q + PI) * k
        age = s.age

        def br(ns, ax):
            for n, a, w in zip(ns, (0.6, 1.2, 1.3), (0.1 * sin(age * 0.4), 0.1 * sin(age * 0.2), 0.05 * sin(age * -0.4))):
                p[n][ax] += flow * a + w
        up, base, leg = (1, 17.25, 20) if c.baby else (2, 2, 8)
        b[Y] = base - up * cos(q) * 2 * k
        l[Y], r[Y] = leg + 4 * sin(q / 2 + PI) * k, leg + 4 * sin(q / 2) * k
        if c.baby:
            br(("bristle2", "bristle1", "bristle0"), XR)
        else:
            for sd, m in (("right", -1), ("left", 1)):
                for n, v in (("bottom", 1.2217305), ("middle", 1.134464), ("top", 0.87266463)):
                    p[f"{sd}_{n}_bristle"][ZR] = m * v
                br([f"{sd}_{n}_bristle" for n in ("top", "middle", "bottom")], ZR)
    return "strider_baby#main" if c.baby else "strider#main", pose, None


def turtle(c):
    common(c)
    c.baby, land, lay, c.water = c.r.random() < 0.4, c.r.random() < 0.6, c.r.random() < 0.4, False
    c.ground = land
    c.word(9, (1 << 13 if lay else 0) | 1 << 14)    # carries an egg: nothing is hidden

    def pose(p, s):
        quadruped(p, s)
        if land:
            k = 2 if lay else 1
            fr, hi = cos((4 if lay else 1) * s.pos * 5) * 8 * s.speed * k, cos(s.pos * 5) * 3 * s.speed
            p["right_front_leg"][YR], p["left_front_leg"][YR] = -fr, fr
            p["right_hind_leg"][YR], p["left_hind_leg"][YR] = -hi, hi
        else:
            w = cos(s.pos * 0.6662 * 0.6) * 0.5 * s.speed
            p["right_hind_leg"][XR], p["left_hind_leg"][XR] = w, -w
            p["right_front_leg"][ZR], p["left_front_leg"][ZR] = -w, w
        if not c.baby:
            p["root"][Y] -= 1
    return "turtle_baby#main" if c.baby else "turtle#main", pose, None


def goat(c):
    common(c)
    c.baby, ram = c.r.random() < 0.4, c.r.choice((0.0, 0.5))
    c.wordf(4, ram)

    def pose(p, s):
        quadruped(p, s)
        if ram or c.baby:
            p["head"][XR] = ram or PI / 8
    return "goat_baby#main" if c.baby else "goat#main", pose, None


def bear(c):
    common(c)
    c.baby = c.r.random() < 0.4
    now, old = pair(c)
    c.wordf(4, now)
    c.wordf(5, old)

    def pose(p, s):
        quadruped(p, s)
        t, k = lerp(c.a, old, now) ** 2, 0.5 if c.baby else 1
        p["body"][XR] -= t * PI * 0.35
        p["body"][Y] += t * k * 2
        r, l = p["right_front_leg"], p["left_front_leg"]
        r[Y] -= t * k * 20
        r[Z] += t * k * 4
        r[XR] -= t * PI * 0.45
        l[Y], l[Z] = r[Y], r[Z]
        l[XR] -= t * PI * 0.45
        p["head"][Y] -= t * 24
        p["head"][Z] += t * 13
        p["head"][XR] += t * PI * 0.15
    return "polar_bear_baby#main" if c.baby else "polar_bear#main", pose, None


def worm(n, layers):
    def f(c):
        common(c)

        def pose(p, s):
            a, b = (0.05, 0.2) if layers else (0.01, 0.1)
            for i in range(n):
                w, d = s.age * 0.9 + i * 0.15 * PI, abs(i - 2)
                p[f"segment{i}"][YR], p[f"segment{i}"][X] = cos(w) * PI * a * (1 + d), sin(w) * PI * b * d
            if layers:
                sg = [p[f"segment{i}"] for i in range(n)]
                p["layer0"][YR] = sg[2][YR]
                for m, i in ((1, 4), (2, 1)):
                    p[f"layer{m}"][YR], p[f"layer{m}"][X] = sg[i][YR], sg[i][X]
        return ("silverfish#main" if layers else "endermite#main"), pose, None
    return f


def snowman(c):
    common(c)

    def pose(p, s):
        head(p, s)
        y = rad(s.y) * 0.25
        p["upper_body"][YR] = p["left_arm"][YR] = y
        p["right_arm"][YR] = y + PI
        p["left_arm"][X], p["left_arm"][Z] = cos(y) * 5, -sin(y) * 5
        p["right_arm"][X], p["right_arm"][Z] = -cos(y) * 5, sin(y) * 5
    return "snow_golem#main", pose, None


def parrot(c):
    common(c)
    mode = c.r.choice((0, 1, 3, 4))                 # stands, flies, sits, dances
    (fn, fo), (vn, vo) = pair(c, 0, 5), pair(c)
    c.word(1, mode)
    for i, v in ((4, fn), (5, fo), (6, vn), (7, vo)):
        c.wordf(i, v)
    ang = (sin(lerp(c.a, fo, fn)) + 1) * lerp(c.a, vo, vn)

    def pose(p, s):
        h, t, b, lw, rw, ll, rl = (p[n] for n in ("head", "tail", "body", "left_wing", "right_wing", "left_leg", "right_leg"))
        if mode == 1:
            ll[XR] += PI * 2 / 9
            rl[XR] += PI * 2 / 9
        if mode == 3:
            for q in (h, t, b, lw, rw, ll, rl):
                q[Y] += 1.9
            t[XR] += PI / 6
            lw[ZR], rw[ZR] = -0.0873, 0.0873
            ll[XR] += PI / 2
            rl[XR] += PI / 2
        if mode == 4:
            ll[ZR], rl[ZR] = -PI / 9, PI / 9
        head(p, s)
        if mode == 0:
            ll[XR] += cos(s.pos * 0.6662) * 1.4 * s.speed
            rl[XR] += cos(s.pos * 0.6662 + PI) * 1.4 * s.speed
        if mode < 2:
            for q in (h, t, b, lw, rw, ll, rl):
                q[Y] += ang * 0.3
            t[XR] += cos(s.pos * 0.6662) * 0.3 * s.speed
            lw[ZR], rw[ZR] = -0.0873 - ang, 0.0873 + ang
        if mode == 4:
            for q in (h, b, lw, rw, t):
                q[X] += cos(s.age)
                q[Y] += sin(s.age)
            h[XR], h[YR], h[ZR] = 0, 0, sin(s.age) * 0.4
            lw[ZR], rw[ZR] = -0.0873 - ang, 0.0873 + ang
    return "parrot#main", pose, None


def bee(c):
    common(c)
    c.baby, angry, c.ground = c.r.random() < 0.4, c.r.random() < 0.4, c.r.random() < 0.3
    now, old = pair(c) if c.r.random() < 0.4 else (0.0, 0.0)
    c.wordf(4, now)
    c.wordf(5, old)
    c.word(9, 1 << 12 if angry else 0)

    def pose(p, s):
        if not c.ground:
            l, r = p["left_wing"], p["right_wing"]
            r[YR], r[ZR] = 0, cos(rad(s.age * 120.32113)) * PI * 0.15
            l[XR], l[YR], l[ZR] = r[XR], 0, -r[ZR]
            for n in ("front_legs", "middle_legs", "back_legs"):
                p[n][XR] = PI / 4
            if not angry:
                w = cos(s.age * 0.18)
                p["bone"][XR] = 0.1 + w * PI * 0.025
                p["bone"][Y] -= w * 0.9
                p["front_legs"][XR], p["back_legs"][XR] = -w * PI * 0.1 + PI / 8, -w * PI * 0.05 + PI / 4
                if not c.baby:
                    p["left_antenna"][XR] = p["right_antenna"][XR] = w * PI * 0.03
        k = lerp(c.a, old, now)
        if k > 0:
            x = p["bone"][XR]
            d = 3.0915928 - x
            while d < -PI:
                d += 2 * PI
            while d >= PI:
                d -= 2 * PI
            p["bone"][XR] = x + k * d
    return "bee_baby#main" if c.baby else "bee#main", pose, None


SPECIES.update({
    "wolf": wolf, "cat": cat, "ocelot": lambda c: cat(c, True), "skeleton_horse": equine("skeleton_horse"),
    "donkey": equine("donkey"), "squid": squid, "cod": fish("cod"), "salmon": fish("salmon"),
    "tropical_fish": fish("tropical_fish"), "pufferfish": puffer, "dolphin": dolphin, "hoglin": hoglin,
    "zombified_piglin": zpiglin, "vex": vex, "phantom": phantom, "elder_guardian": guardian, "strider": strider,
    "turtle": turtle, "goat": goat, "polar_bear": bear, "silverfish": worm(7, True), "endermite": worm(4, False),
    "snow_golem": snowman, "parrot": parrot, "bee": bee,
})


# ---- keyframes.rs and horizon-mod-vocab/src/client/keyframe_animation.rs, and the species that use them
ANIMS = {}


def sample(keys, t):
    first = next((i for i, k in enumerate(keys) if t <= k[0]), len(keys))
    prev = max(first - 1, 0)
    nxt = min(prev + 1, len(keys) - 1)
    a = min(max((t - keys[prev][0]) / (keys[nxt][0] - keys[prev][0]), 0), 1) if nxt != prev else 0
    if keys[nxt][3] == "catmullrom":
        q = [keys[i][2] for i in (max(prev - 1, 0), prev, nxt, min(nxt + 1, len(keys) - 1))]
        return [0.5 * (2 * w + (y - x) * a + (2 * x - 5 * w + 4 * y - z) * a * a + (3 * w - x - 3 * y + z) * a ** 3)
                for x, w, y, z in zip(*q)]
    return [x + (y - x) * a for x, y in zip(keys[prev][2], keys[nxt][1])]


def play(p, name, millis, scale=1.0):
    an = ANIMS[name]
    t = f32(millis / 1000)
    if an["looping"] and an["length"] > 0:
        t = math.fmod(t, an["length"])
    for bone, channels in an["bones"].items():
        if bone in p:
            for ch in channels:
                at = {"position": 0, "rotation": 3, "scale": 6}[ch["target"]]
                for i, v in enumerate(sample(ch["keyframes"], t)):
                    p[bone][at + i] += v * scale


def run(p, s, name, start):
    if start is not None:
        play(p, name, int((s.age - start) * 50))


def stride(p, s, name, factor, scale, pos=None, speed=None):
    pos, speed = f32(s.pos if pos is None else pos), f32(s.speed if speed is None else speed)
    play(p, name, int(f32(f32(pos * 50) * factor)), min(speed * scale, 1.0))


def starts(c, words):
    """Some of the animations, started a while ago: each word is the age at the start + 1."""
    out = {}
    for w in words:
        out[w] = c.age - c.r.choice((0, 3, 11, 27, 60)) if c.r.random() < 0.4 else None
        c.word(w, 0 if out[w] is None else out[w] + 1)
    return out


def keyed(kind, words, before, baby=False, first=None):
    """A species with animations: `words` maps ED words to names, in the order they are applied."""
    def f(c):
        common(c)
        c.baby = baby and c.r.random() < 0.4
        c.water = c.r.random() < 0.5
        st = {}
        if first:
            st.update(first(c) or {})
        on = starts(c, words)
        low = c.baby

        def pose(p, s):
            before(c, p, s, st, on)
            for w, n in words.items():
                run(p, s, (n[1] if low else n[0]) if isinstance(n, tuple) else n, on[w])
        return f"{kind}_baby#main" if low else f"{kind}#main", pose, None
    return f


def breeze_first(c):
    c.word(2, c.r.choice((0, 4, 16)))                       # HDF_*: no animation


def clamp(v, a, b):
    return min(max(v, a), b)


def camel_first(c):
    n = c.r.choice((0, 0, 20, 55))
    c.word(6, n)
    return {"cool": n}


def camel_before(c, p, s, st, on):
    x, cool = clamp(s.x, -25, 45), max(st["cool"] - c.a, 0)
    if cool > 0:
        x = clamp(x + 45 * cool / 55, -25, 70)
    p["head"][YR], p["head"][XR] = rad(clamp(s.y, -30, 30)), rad(x)
    stride(p, s, "CamelBabyAnimation.CAMEL_BABY_WALK" if c.baby else "CamelAnimation.CAMEL_WALK", 2.0, 2.5)


def frog(c):
    common(c)
    c.water = c.r.random() < 0.5
    on = starts(c, (1, 2, 3, 4))

    def pose(p, s):
        run(p, s, "FrogAnimation.FROG_JUMP", on[1])
        run(p, s, "FrogAnimation.FROG_CROAK", on[2])
        run(p, s, "FrogAnimation.FROG_TONGUE", on[3])
        stride(p, s, *(("FrogAnimation.FROG_SWIM", 1.0, 2.5) if c.water else ("FrogAnimation.FROG_WALK", 1.5, 2.5)))
        run(p, s, "FrogAnimation.FROG_IDLE_WATER", on[4])
        if on[2] is None:
            p.hidden.add("croaking_body")
    return "frog#main", pose, None


def armadillo_first(c):
    st = {"shell": c.r.random() < 0.5}
    c.word(9, 1 << 13 if st["shell"] else 0)
    return st


def armadillo_before(c, p, s, st, on):
    if st["shell"]:
        p.skipped.add("body")
        p.hidden |= {"left_hind_leg", "right_hind_leg", "tail"}
    else:
        p.hidden.add("cube")
        p["head"][XR], p["head"][YR] = rad(clamp(s.x, -22.5, 25)), rad(clamp(s.y, -32.5, 32.5))
        stride(p, s, "BabyArmadilloAnimation.ARMADILLO_BABY_WALK" if c.baby else "ArmadilloAnimation.ARMADILLO_WALK", 16.5, 2.5)


def dillo(n):
    return "ArmadilloAnimation.ARMADILLO_" + n, "BabyArmadilloAnimation.ARMADILLO_BABY_" + n


def flag_a(c):
    a = c.r.random() < 0.5
    c.word(9, 1 << 13 if a else 0)
    return {"A": a}


def sniffer_before(c, p, s, st, on):
    head(p, s)
    stride(p, s, "SnifferAnimation.SNIFFER_SNIFF_SEARCH" if st["A"] else "SnifferAnimation.SNIFFER_WALK", 9.0, 100.0)


def creaking_before(c, p, s, st, on):
    head(p, s)
    if not st["A"]:
        stride(p, s, "CreakingAnimation.CREAKING_WALK", 1.0, 1.0)


def warden_first(c):
    v = f32(c.r.random())
    c.wordf(0, v)
    return {"tendril": v}


def warden_before(c, p, s, st, on):
    head(p, s)
    m, q = min(3 * s.speed, 0.5), s.pos * 0.8662
    lo, co, si = min(m, 0.35), cos(q), sin(q)
    h, b, la, ra = p["head"], p["body"], p["left_arm"], p["right_arm"]
    h[ZR] += 0.3 * si * m
    h[XR] += 1.2 * cos(q + PI / 2) * lo
    b[ZR], b[XR] = 0.1 * si * m, co * lo
    p["left_leg"][XR], p["right_leg"][XR] = co * m, cos(q + PI) * m
    la[XR], ra[XR] = -0.8 * co * m, -0.8 * si * m
    for arm, x in ((la, 13), (ra, -13)):
        arm[X], arm[Y], arm[Z], arm[YR], arm[ZR] = x, -13, 1, 0, 0
    wc, ws = cos(s.age * 0.1), sin(s.age * 0.1)
    h[ZR] += 0.06 * wc
    h[XR] += 0.06 * ws
    b[ZR] += 0.025 * ws
    b[XR] += 0.025 * wc
    t = st["tendril"] * cos(s.age * 2.25) * PI * 0.1
    p["left_tendril"][XR], p["right_tendril"][XR] = t, -t


def copper_first(c):
    c.item = c.r.choice((-1, 0))


def copper_before(c, p, s, st, on):
    head(p, s)
    n = "CopperGolemAnimation.COPPER_GOLEM_WALK"
    if c.item < 0:
        return stride(p, s, n, 2.0, 2.5)
    stride(p, s, n + "_ITEM", 2.0, 2.5)
    r, l = p["right_arm"], p["left_arm"]
    r[XR], r[YR], r[ZR] = min(r[XR], -0.8726646), min(r[YR], -0.1134464), min(r[ZR], -0.064577185)
    l[XR], l[YR], l[ZR] = min(l[XR], -0.8726646), max(l[YR], 0.1134464), max(l[ZR], 0.064577185)


def nautilus_before(c, p, s, st, on):
    p["body"][YR], p["body"][XR] = rad(clamp(s.y, -10, 10)), rad(clamp(s.x, -10, 10))
    stride(p, s, "NautilusAnimation.SWIMMING", 2.0, 3.0, s.pos + s.age / 5, s.speed + 0.2)


def bat(c):
    common(c)
    rest = c.r.random() < 0.4
    c.fields.append((U, 1 if rest else 0))

    def pose(p, s):
        if rest:
            p["head"][YR] = rad(s.y)
        run(p, s, "BatAnimation.BAT_RESTING" if rest else "BatAnimation.BAT_FLYING", 0)
    return "bat#main", pose, None


def rabbit(c):
    common(c)
    c.baby, mode = c.r.random() < 0.4, c.r.choice(("still", "hop", "tilt"))
    clock, rests = 0, 0
    if mode == "hop":
        clock = c.r.randrange(2, 12)
    if mode == "tilt":
        rests = c.age - c.r.randrange(0, 79) if c.age > 100 else 0
        mode = "tilt" if rests else "still"
    c.fields += [(U + 28, clock), (U + 36, rests)]

    def pose(p, s):
        if mode != "tilt":
            head(p, s)
        n = ("Baby" if c.baby else "") + "RabbitAnimation."
        if mode == "hop":
            run(p, s, n + "HOP", c.age - clock + 2)
        if mode == "tilt":
            run(p, s, n + "IDLE_HEAD_TILT", rests)
    return "rabbit_baby#main" if c.baby else "rabbit#main", pose, None


def axolotl(c):
    common(c)
    c.baby = c.r.random() < 0.4
    ground, water, dead, moving = (f32(c.r.choice((0.0, 1.0, c.r.random()))) for _ in range(4))
    kind, start = c.r.randrange(7), c.age - c.r.choice((0, 5, 23))
    c.word(5, kind)
    c.word(6, start + 1)
    for i, v in zip(AXO, (ground, water, dead, moving)):
        c.wordf(i, v)

    def grown(p, s):
        def a(n, i, v):
            p[n][i] += v

        def gills(top, side):
            a("top_gills", XR, top)
            a("left_gills", YR, side)
            a("right_gills", YR, -side)
        still = 1 - moving
        mirror = 1 - min(ground, moving)
        a("body", YR, rad(s.y))
        lh, lf = "left_hind_leg", "left_front_leg"

        def limbs(h, g, f):
            for n, v in ((lh, h), (lf, g)):
                for i in range(3):
                    a(n, XR + i, v[i] * f)
        f = min(moving, water)
        if f > 1e-5:
            si, co = sin(s.age * 0.33), cos(s.age * 0.33)
            a("body", XR, (rad(s.x) + 0.13 * si) * f)
            a("head", XR, -0.13 * si * 1.8 * f)
            a("body", Y, -0.45 * co * f)
            gills((-0.5 * si - 0.8) * f, (0.3 * si + 0.9) * f)
            a("tail", YR, 0.3 * cos(s.age * 0.33 * 0.9) * f)
            limbs((1.8849558, -0.4 * si, PI / 2), (1.8849558, -0.2 * co - 0.1, PI / 2), f)
        f = min(still, water)
        if f > 1e-5:
            si, co = sin(s.age * 0.075) * 0.15, cos(s.age * 0.075)
            bx = (-0.15 + 0.075 * co) * f
            a("body", XR, bx)
            a("body", Y, -si * f)
            a("head", XR, -bx)
            gills(0.2 * co * f, (-0.3 * co - 0.19) * f)
            limbs((PI * 0.75 - co * 0.11, 0.47123894, 1.7278761), (PI / 4 - co * 0.2, 2.042035, 0), f)
            a("tail", YR, 0.5 * co * f)
        f = min(moving, ground)
        if f > 1e-5:
            co, si = cos(s.age * 0.11), sin(s.age * 0.11)
            hy, fy = (co * co - 2 * co) / 5, 0.7 * co
            a("head", YR, 0.09 * co * f)
            a("tail", YR, 0.09 * co * f)
            g = (0.6 - 0.08 * (co * co + 2 * si)) * f
            gills(g, -g)
            limbs((0.9424779, 1.5 - hy, -0.1), (1.0995574, PI / 2 - fy, 0), f)
            a("right_hind_leg", XR, 0.9424779 * f)
            a("right_hind_leg", YR, (-1 - hy) * f)
            a("right_front_leg", XR, 1.0995574 * f)
            a("right_front_leg", YR, (-PI / 2 - fy) * f)
        f = min(still, ground)
        if f > 1e-5:
            si, co = sin(s.age * 0.09), cos(s.age * 0.09)
            m1, m2 = si * si - 2 * si, co * co - 3 * si
            a("head", XR, -0.09 * m1 * f)
            a("head", ZR, -0.2 * f)
            a("tail", YR, (-0.1 + 0.1 * m1) * f)
            g = (0.6 + 0.05 * m2) * f
            gills(g, -g)
            limbs((1.1, 1.0, 0), (0.8, 2.3, -0.5), f)
        if dead > 1e-5:
            limbs((1.4137167, 1.0995574, PI / 4), (PI / 4, 2.042035, 0), dead)
            a("body", XR, -0.15 * dead)
            a("body", ZR, 0.35 * dead)
        if mirror > 1e-5:
            for q in ("hind", "front"):
                l, r = p[f"left_{q}_leg"], p[f"right_{q}_leg"]
                r[XR] += l[XR] * mirror
                r[YR] -= l[YR] * mirror
                r[ZR] -= l[ZR] * mirror

    def small(p, s):
        b = "BabyAxolotlAnimation."
        if kind == 2:                       # walks under water: the model reads the other walk state
            return
        if kind == 0:
            stride(p, s, b + "AXOLOTL_WALK_FLOOR", 15.0, 30.0)
        n = {0: "WALK_FLOOR_UNDERWATER", 1: "BABY_AXOLOTL_SWIM", 3: "BABY_AXOLOTL_IDLE_FLOOR", 4: "IDLE_UNDERWATER",
             5: "IDLE_FLOOR_UNDERWATER", 6: "BABY_AXOLOTL_PLAY_DEAD"}[kind]
        run(p, s, b + n, start)
    return "axolotl_baby#main" if c.baby else "axolotl#main", small if c.baby else grown, None


AXO = (3, 2, 1, 4)                                  # D3 on the ground, D2 in water, D1 plays dead, D4 moves


def llama(c):
    common(c)
    c.baby, chest = c.r.random() < 0.4, c.r.random() < 0.5
    c.word(9, 1 << 10 if chest else 0)

    def pose(p, s):
        quadruped(p, s)
        if not chest or c.baby:
            p.hidden |= {"right_chest", "left_chest"}
    return "llama_baby#main" if c.baby else "llama#main", pose, None


def shulker(c):
    common(c)
    now, old = pair(c) if c.r.random() < 0.7 else (0.0, 0.0)
    face = c.r.randrange(6)
    c.word(0, 16)
    c.word(1, face)
    c.wordf(4, now)
    c.wordf(5, old)

    def pose(p, s):
        peek = lerp(c.a, old, now)
        b = (0.5 + peek) * PI
        lid = p["lid"]
        lid[Y] = 16 + sin(b) * 8 + (sin(s.age * 0.1) * 0.7 if b > PI else 0)
        lid[YR] = (sin(b) - 1) ** 4 * PI * 0.125 if peek > 0.3 else 0
        p["head"][XR], p["head"][YR] = rad(s.x), rad(s.y - 180)
    q = {0: ident(), 1: RX(PI), 2: RX(PI / 2)}.get(face) or mul(RX(PI / 2), RZ({3: PI, 4: -PI / 2, 5: PI / 2}[face]))
    c.rot2 = chain(RY(PI), T(0, 0.5, 0), q, T(0, -0.5, 0))
    return "shulker#main", pose, None


def allay(c):
    common(c)
    (hn, ho), (sn, so) = pair(c, 0, 5), pair(c, 0, 15)
    dance, spins = c.r.random() < 0.5, c.r.random() < 0.5
    for i, v in ((4, hn), (5, ho), (6, sn), (7, so)):
        c.wordf(i, v)
    c.word(9, (1 << 13 if dance else 0) | (1 << 14 if spins else 0))

    def pose(p, s):
        r, h = p["root"], p["head"]
        flap = cos(rad(s.age * 20) + s.pos) * PI * 0.15 + s.speed
        fly = min(s.speed / 0.3, 1)
        idle, hold, bob = 1 - fly, lerp(c.a, ho, hn) / 5, rad(s.age * 9)
        if dance:
            d, spin = cos(rad(s.age * 8) + s.speed), lerp(c.a, so, sn) / 15
            if spins:
                r[YR] = PI * 4 * spin
            r[ZR] = d * rad(16) * (1 - spin)
            h[YR], h[ZR] = d * rad(30) * (1 - spin), d * rad(14) * (1 - spin)
        else:
            head(p, s)
        rw, lw, ra, la = (p[n] for n in ("right_wing", "left_wing", "right_arm", "left_arm"))
        rw[XR] = lw[XR] = 0.43633232 * idle
        rw[YR], lw[YR] = flap - PI / 4, PI / 4 - flap
        p["body"][XR] = fly * PI / 4
        r[Y] += cos(bob) * 0.25 * idle
        ra[XR] = la[XR] = hold * (-PI / 3 + (-1.134464 + PI / 3) * fly)
        am = 0.43633232 - cos(bob + PI * 1.5) * PI * 0.075 * idle * (1 - hold)
        la[ZR], ra[ZR] = -am, am
        ra[YR], la[YR] = 0.27925268 * hold, -0.27925268 * hold
    return "allay#main", pose, None


def wither(c):
    common(c)
    ry, ly, rx, lx = (f32(c.r.uniform(-90, 90)) for _ in range(4))
    for i, v in enumerate((ry, ly, rx, lx)):
        c.wordf(2 + i, v)
    c.at(C["EN_MAXHP"], 12.0)

    def pose(p, s):
        for n, y, x in (("right_head", ry, rx), ("left_head", ly, lx)):
            p[n][YR], p[n][XR] = rad(y - s.body), rad(x)
        w = cos(s.age * 0.1)
        rib = (0.065 + 0.05 * w) * PI
        p["ribcage"][XR] = rib
        p["tail"][:4] = [-2, 6.9 + cos(rib) * 10, -0.5 + sin(rib) * 10, (0.265 + 0.1 * w) * PI]
        p["center_head"][XR], p["center_head"][YR] = rad(s.x), rad(s.y)
    return "wither#main", pose, S(2)


def fox(c):
    common(c)
    c.baby, mode = c.r.random() < 0.4, c.r.choice(("walk", "crouch", "sleep", "sit", "pounce", "face"))
    roll, cr, leg = f32(c.r.uniform(-0.3, 0.3)), f32(c.r.uniform(0, 5)), f32(c.r.uniform(0, 30))
    for i, v in ((4, roll), (5, cr), (6, leg)):
        c.wordf(i, v)
    c.word(9, {"walk": 0, "crouch": 1 << 13, "sleep": 1 << 14, "sit": 1 << 7, "pounce": 1 << 12, "face": 1 << 15}[mode])
    if mode in ("pounce", "face"):
        c.rot2 = RX(-rad(c.ppitch + (c.pitch - c.ppitch) * c.a))

    def pose(p, s):
        h, b, t = p["head"], p["body"], p["tail"]
        rh, lh, rf, lf = (p[n] for n in ("right_hind_leg", "left_hind_leg", "right_front_leg", "left_front_leg"))
        k = 0.5 if c.baby else 1
        h[ZR] = roll
        if c.baby:
            stride(p, s, "FoxBabyAnimation.FOX_BABY_WALK", 1.0, 2.5)
        else:
            legs(p, s, 1.4 * s.speed)
        if mode == "crouch":
            w = cos(s.age) * 0.05
            b[XR] += 0.10471976
            h[Y] += cr * k
            b[YR] = rh[ZR] = lh[ZR] = w
            rf[ZR] = lf[ZR] = w / 2
            b[Y] += cr / 6 if c.baby else cr
        if mode == "sleep":
            p.hidden |= {"right_hind_leg", "left_hind_leg", "right_front_leg", "left_front_leg"}
            b[ZR] = -PI / 2
            if c.baby:
                b[XR], t[XR] = -PI / 18, -2.1816616
                add(p, "body", -1.5, 1.5, -1.5)
                add(p, "tail", -0.7, 0.9, 0.6)
                add(p, "head", -2, 2.8, -4)
            else:
                t[XR] = -PI * 5 / 6
                add(p, "body", 0, 5)
                add(p, "head", 2, 2.99)
        if mode == "sit" and c.baby:
            b[XR], t[XR] = -0.959931, 0.95993114
            add(p, "body", 0, 1.5, -2.25)
            add(p, "tail", 0, -0.6, -1)
            add(p, "head", 0, -0.75)
            rf[XR] = lf[XR] = -PI / 12
            for n, m in (("right", 1), ("left", -1)):
                add(p, n + "_front_leg", m * 0.01, 0, -1.5)
                add(p, n + "_hind_leg", m * 0.01, 0, -3.75)
        elif mode == "sit":
            b[XR], t[XR] = PI / 6, PI / 4
            add(p, "body", 0, -7, 3)
            add(p, "head", 0, -6.5, 2.75)
            rf[XR] = lf[XR] = -PI / 12
            rh[XR] = lh[XR] = -PI * 5 / 12
            add(p, "right_hind_leg", 0, 4, -0.25)
            add(p, "left_hind_leg", 0, 4, -0.25)
            add(p, "tail", 0, 0, -1)
        if mode == "pounce" and not c.baby:
            b[Y] -= cr / 2
            h[Y] -= cr / 2
        if mode in ("walk", "sit", "pounce"):
            head(p, s)
        if mode == "sleep":
            h[XR], h[YR], h[ZR] = 0, -PI * 2 / 3, cos(s.age * 0.027) / 22
        if mode == "face":
            for q, o in ((rh, 0), (lh, PI), (rf, PI), (lf, 0)):
                q[XR] = cos(leg * 0.4662 + o) * 0.1
    return "fox_baby#main" if c.baby else "fox#main", pose, None


def panda(c):
    common(c)
    c.baby = c.r.random() < 0.4
    sad, sneeze, eats, scared = (c.r.random() < 0.3 for _ in range(4))
    tick = c.r.randrange(0, 25)
    amt = {n: 0.0 for n in ("sit", "back", "roll")}
    if c.r.random() < 0.8:
        amt[c.r.choice(list(amt))] = f32(c.r.random())
    count = c.r.randrange(1, 32) if amt["roll"] or c.r.random() < 0.2 else 0
    c.word(1, tick)
    c.word(7, count)
    for i, n in ((4, "sit"), (5, "back"), (6, "roll")):
        c.wordf(i, amt[n])
    c.word(9, sad << 13 | sneeze << 14 | eats << 15 | scared << 12)
    sit, back, roll = amt["sit"], amt["back"], amt["roll"]

    def turn(a, frm, to):
        d = to - frm
        while d < -PI:
            d += 2 * PI
        while d >= PI:
            d -= 2 * PI
        return frm + a * d

    def pose(p, s):
        quadruped(p, s)
        h, b = p["head"], p["body"]
        rh, lh, rf, lf = (p[n] for n in ("right_hind_leg", "left_hind_leg", "right_front_leg", "left_front_leg"))
        h[ZR] = 0
        if sad:
            h[YR] = h[ZR] = 0.35 * sin(0.6 * s.age)
            rf[XR], lf[XR] = -0.75 * sin(0.3 * s.age), 0.75 * sin(0.3 * s.age)
        if sneeze and tick < 20:
            h[XR] = -PI / 4 * min(tick / 14, 1)
        if sit > 0:
            if c.baby:
                b[XR], b[Z] = turn(sit, b[XR], PI / 18), lerp(sit, b[Z], -1.5)
                h[Z], h[Y] = lerp(sit, h[Z], -11.5), lerp(sit, h[Y], 17.5)
                for q, z in ((rf, -5), (lf, -5), (rh, 3), (lh, 3)):
                    q[Z] = lerp(sit, q[Z], z)
            else:
                b[XR], h[XR] = turn(sit, b[XR], 1.7407963), turn(sit, h[XR], PI / 2)
            rf[ZR], lf[ZR], rh[ZR], lh[ZR] = -0.27079642, 0.27079642, 0.5707964, -0.5707964
            if eats:
                w = 0.2 * sin(s.age * 0.6)
                h[XR], rf[XR], lf[XR] = PI / 2 + w, -0.4 - w, -0.4 - w
            if scared:
                h[XR], rf[XR], lf[XR] = 2.1707964, -0.9, -0.9
        if back > 0:
            w, v = sin(s.age * 0.15), sin(s.age * 0.25)
            rh[XR], lh[XR], rf[XR], lf[XR] = -0.6 * w, 0.6 * w, 0.3 * v, -0.3 * v
            h[XR] = turn(back, h[XR], PI / 2)
        if roll > 0:
            w = 0.5 * sin(s.age * 0.5)
            h[XR] = turn(roll, h[XR], 2.0561945)
            rh[XR], lh[XR], rf[XR], lf[XR] = -w, w, w, -w
    m, y = ident(), 0.3 if c.baby else 0.8
    if count:
        q, step = count // 8, count % 8
        base = 90 * q
        this = base + 90 * step / 7
        a = lerp(c.a, this, this + 90 / 7) if step < 7 else this
        lift = [(y + 0.2) * a / 90, y + 0.2 + (y - 0.2) * (a - 90) / 90, y + y * (270 - a) / 90, y * (360 - a) / 90][q]
        m = chain(m, T(0, lift, 0), RX(-rad(a)))
    x = c.ppitch + (c.pitch - c.ppitch) * c.a
    if sit > 0:
        m = chain(m, T(0, 0.8 * sit, 0), RX(rad(x + 90 * sit)), T(0, -sit, 0))
        if scared:
            m = mul(m, RY(rad(cos((c.age + c.a) * 1.25) * PI * 0.05)))
            if c.baby:
                m = mul(m, T(0, 0.8, 0.55))
    if back > 0:
        m = chain(m, T(0, (0.5 if c.baby else 1.3) * back, 0), RX(rad(x + 180 * back)))
    c.rot2 = m
    return "panda_baby#main" if c.baby else "panda#main", pose, None


def illager(kind):
    def f(c):
        common(c)
        arm = c.r.choice((0, 2, 3, 4, 6, 7))
        c.word(1, arm)

        def pose(p, s):
            head(p, s)
            p.hidden.add("hat")
            hy, hx, w = rad(s.y), rad(s.x), s.pos * 0.6662
            r, l = p["right_arm"], p["left_arm"]
            r[3:6], l[3:6] = [cos(w + PI) * s.speed, 0, 0], [cos(w) * s.speed, 0, 0]
            p["right_leg"][3:6], p["left_leg"][3:6] = [cos(w) * 0.7 * s.speed, 0, 0], [cos(w + PI) * 0.7 * s.speed, 0, 0]
            if arm == 4:
                r[YR], l[YR], r[XR], l[XR] = -0.3 + hy, 0.6 + hy, -PI / 2 + hx + 0.1, -1.5 + hx
            if arm in (2, 6):
                v = cos(s.age * 0.6662) * (0.25 if arm == 2 else 0.05)
                r[:6] = [-5, r[Y], 0, v, 0, PI * 0.75 if arm == 2 else 2.670354]
                l[:6] = [5, l[Y], 0, v, 0, -PI * 0.75]
            if arm == 3:
                r[YR], r[XR], l[XR], l[YR], l[ZR] = hy - 0.1, hx - PI / 2, hx - 0.9424779, hy - 0.4, PI / 2
            p.hidden |= {"left_arm", "right_arm"} if arm == 0 else {"arms"}
        return f"{kind}#main", pose, None
    return f


CG = "CopperGolemAnimation.COPPER_GOLEM_"
SPECIES.update({
    "bat": bat, "rabbit": rabbit, "frog": frog, "axolotl": axolotl, "llama": llama, "shulker": shulker, "allay": allay,
    "wither": wither, "fox": fox, "panda": panda, "evoker": illager("evoker"),
    "camel": keyed("camel", {i + 1: ("CamelAnimation.CAMEL_" + n, "CamelBabyAnimation.CAMEL_BABY_" + n)
                             for i, n in enumerate(("SIT", "SIT_POSE", "STANDUP", "IDLE", "DASH"))}, camel_before, True, camel_first),
    "armadillo": keyed("armadillo", {1: dillo("ROLL_OUT"), 2: dillo("ROLL_UP"), 3: dillo("PEEK")}, armadillo_before, True,
                       armadillo_first),
    "sniffer": keyed("sniffer", {i + 1: "SnifferAnimation.SNIFFER_" + n for i, n in
                                 enumerate(("DIG", "LONGSNIFF", "STAND_UP", "HAPPY", "SNIFFSNIFF"))}, sniffer_before, True, flag_a),
    "warden": keyed("warden", {i + 1: "WardenAnimation.WARDEN_" + n for i, n in
                               enumerate(("ATTACK", "SONIC_BOOM", "DIG", "EMERGE", "ROAR", "SNIFF"))}, warden_before, False, warden_first),
    "breeze": keyed("breeze", dict(zip((1, 7, 3, 4, 5, 6), ("BreezeAnimation." + n for n in    # hostile.s: the shot is the last word
                                   ("IDLE", "SHOOT", "SLIDE", "SLIDE_BACK", "INHALE", "JUMP")))), lambda *a: None, False, breeze_first),
    "creaking": keyed("creaking", {i + 1: "CreakingAnimation.CREAKING_" + n for i, n in
                                   enumerate(("ATTACK", "INVULNERABLE", "DEATH"))}, creaking_before, False, flag_a),
    "copper_golem": keyed("copper_golem", {1: CG + "IDLE", 2: CG + "CHEST_INTERACTION_NOITEM_GET",
                                           3: CG + "CHEST_INTERACTION_NOITEM_NOGET", 4: CG + "CHEST_INTERACTION_ITEM_DROP",
                                           5: CG + "CHEST_INTERACTION_ITEM_NODROP"}, copper_before, False, copper_first),
    "nautilus": keyed("nautilus", {}, nautilus_before, True),
})


def main():
    models = json.load(open(sys.argv[1]))
    ANIMS.update(json.load(open(sys.argv[1].replace("entity-models", "mob-data")))["animations"])
    out, n = bytearray(), 0
    for name, f in SPECIES.items():
        for i in range(24):
            r = random.Random(f"{name}{i}")
            c = Case(r, name)
            key, pose, scale = f(c)
            s = State(c)
            model = models["minecraft:" + key]
            p = Poses(model)
            pose(p, s)
            # AvatarRenderer.getRenderOffset (game/interface/perspective.rs): a sneaking player is drawn lower
            drop = 0.125 if name == "player" and c.sneak else 0.0
            base = chain(T(c.pos[0], c.pos[1] - drop, c.pos[2]), c.turn(s) if c.turn else RY(rad(180 - s.body)))
            if c.death:
                k = min(math.sqrt((c.death + c.a - 1) / 20 * 1.6), 1)
                base = mul(base, RZ(k * rad(180 if name in ("spider", "silverfish", "endermite") else 90)))
            if name == "iron_golem" and s.speed >= 0.01:
                base = mul(base, RZ(rad(6.5 * (abs(math.fmod(s.pos + 6, 13) - 6.5) - 3.25) / 3.25)))
            base = chain(base, c.rot2 or ident(), S(-1, -1, 1), scale or ident(), T(0, -1.501, 0))
            parts, quads = [], []

            def walk(part, pname, m):
                if pname in p.hidden:
                    return
                q = p[pname]
                if not any(q[6:9]):                 # scale 0: nothing to see, not drawn
                    return
                m = chain(m, T(q[0] / 16, q[1] / 16, q[2] / 16), RZ(q[5]), RY(q[4]), RX(q[3]), S(*q[6:9]))
                parts.append((pname, m))
                for poly in [] if pname in p.skipped else part["polygons"]:
                    for v in poly:
                        x = [v[0] / 16, v[1] / 16, v[2] / 16, 1]
                        quads.extend(sum(m[i][k] * x[k] for k in range(4)) for i in range(3))
                for ch in sorted(part["children"]):
                    walk(part["children"][ch], ch, m)
            walk(model, p.outer, base)
            parts = [q for q in parts if q[0]]      # the outer part has no name then
            if name == "slime" or name == "cat" and c.baby:
                parts = []                          # a shell or a collar is drawn after the body
            over = 16 if c.hurt or c.death else min(int(c.white * 15), 15)
            fs = c.pack()
            out += struct.pack("<32sIIIIfi", name.encode(), len(fs), len(parts), len(quads) // 12, over, c.a, c.item)
            for o, v in fs:
                out += struct.pack("<II", o, v & 0xFFFFFFFF)
            for pn, m in parts:
                out += struct.pack("<32s16f", pn.encode(), *(m[r][c2] for c2 in range(4) for r in range(4)))
            out += struct.pack(f"<{len(quads)}f", *quads)
            n += 1
    out += bytes(56)
    open(sys.argv[2], "wb").write(out)
    print(n, "cases", len(out), "bytes")


main()
