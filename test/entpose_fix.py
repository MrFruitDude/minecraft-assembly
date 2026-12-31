#!/usr/bin/env python3
"""Horizon's own poses (tools/oracle2, em_pose.bin, docs/FIXTURES2.md) as records for test/t_entfix.s.

usage: python3 -I test/entpose_fix.py em_pose.bin entity-models.json out.bin em_hand.bin
The header's inputs go into the words the owner modules use (docs/PARITY-entmodel.md); nothing is computed here but
a few interpolations the owners do themselves. The corners are the cubes of the player's own models under Horizon's
matrices, so the output belongs in build/ only.
Record: name[32], u32 fields, parts, corners, overlay, f32 partial, u32 case, u32 bits (1 rides, 2 the crossbow in the
main hand is loaded, 4 the body is drawn last, 8.. ticks a mob has been using it), f32[5] for _mount_draw, {u32 offset, u32 value}[], {name[32], f32[16]}[], f32[corners][3].
A part's name @0 or @1 is where what that hand holds is drawn. A name of 0 bytes ends it."""
import collections
import json
import math
import re
import struct
import sys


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
D, U, X = C["EN_DATA0"], C["EN_EXTRA"] + 40, C["EN_EXTRA"]
bits32 = lambda v: struct.unpack("<I", struct.pack("<f", v))[0]
cut = lambda b: b.split(b"\0")[0].decode()

# species whose words are passive.s's or hostile.s's; the others' are entmodel.s's own (spec1.s, spec2.s)
PASSIVE = set("pig cow sheep chicken wolf cat rabbit horse squid bat iron_golem villager salmon".split())
HOSTILE = set("zombie skeleton creeper spider enderman slime magma_cube blaze ghast witch phantom elder_guardian "
              "pillager vindicator piglin zombified_piglin hoglin silverfish drowned".split())
# the animations in the order of the words D1..
CLIPS = {
    "armadillo": "ROLL_OUT ROLL_UP PEEK", "frog": "JUMP CROAK TONGUE IDLE_WATER", "camel": "SIT SIT_POSE STANDUP IDLE DASH",
    "sniffer": "DIG LONGSNIFF STAND_UP HAPPY SNIFFSNIFF", "warden": "ATTACK SONIC_BOOM DIG EMERGE ROAR SNIFF",
    "breeze": "IDLE SHOOT SLIDE SLIDE_BACK INHALE JUMP", "creaking": "ATTACK INVULNERABLE DEATH",
    "copper_golem": "IDLE CHEST_INTERACTION_NOITEM_GET CHEST_INTERACTION_NOITEM_NOGET CHEST_INTERACTION_ITEM_DROP "
                    "CHEST_INTERACTION_ITEM_NODROP",
}
PREFIX = {"armadillo": "ARMADILLO_(?:BABY_)?", "frog": "FROG_", "camel": "CAMEL_(?:BABY_)?", "sniffer": "SNIFFER_",
          "warden": "WARDEN_", "breeze": "", "creaking": "CREAKING_", "copper_golem": "COPPER_GOLEM_"}
AXOLOTL = ["AXOLOTL_WALK_FLOOR", "BABY_AXOLOTL_SWIM", "WALK_FLOOR_UNDERWATER", "BABY_AXOLOTL_IDLE_FLOOR", "IDLE_UNDERWATER",
           "IDLE_FLOOR_UNDERWATER", "BABY_AXOLOTL_PLAY_DEAD"]


class Header:
    def __init__(self, b, o):
        self.name, self.key = cut(b[o:o + 32]), cut(b[o + 32:o + 80]).replace("minecraft:", "")
        self.a, self.n = struct.unpack_from("<fI", b, o + 80)
        d = struct.unpack_from("<6d", b, o + 88)
        self.pos, self.prev = d[:3], d[3:]
        self.yaws = struct.unpack_from("<6f", b, o + 136)
        self.limb, self.speed, self.pspeed, self.attack = struct.unpack_from("<4f", b, o + 160)
        self.age, self.id, self.hurt, self.death, self.swing = struct.unpack_from("<5i", b, o + 176)
        self.health, self.maxhp, self.height = struct.unpack_from("<3f", b, o + 196)
        self.bits = struct.unpack_from("<I", b, o + 208)[0]
        self.items = struct.unpack_from("<6I", b, o + 212)
        (self.variant, self.variant2, self.variant3, self.size, self.counter, self.counter2, self.flag,
         self.flag2) = struct.unpack_from("<8i", b, o + 236)
        self.over = struct.unpack_from("<I", b, o + 268)[0]
        self.now, self.old = struct.unpack_from("<24f", b, o + 272), struct.unpack_from("<24f", b, o + 368)
        self.clip = cut(b[o + 464:o + 512])
        self.more = int(self.now[23])
        self.ago = self.more >> 16

    def at(self, i):
        return self.old[i] + (self.now[i] - self.old[i]) * self.a


def shift(h):
    """What Horizon's matrices are too high by. A crouching player is drawn an eighth lower (perspective.rs
    player_model_positions does it outside of what the fixture records); a pufferfish bobs once, not twice (render.rs
    pufferfish_bob and aquatic.rs rotations both add it, PufferfishRenderer.setupRotations does once)."""
    if h.name == "player" and h.bits & 2:
        return 0.125
    if h.name == "pufferfish":
        return math.cos((h.age + h.a) * 0.05) * 0.08
    return 0.0


def turned(m, x, y, z, at):
    """at's place, m's axes turned by z, then y, then x"""
    (sx, cx), (sy, cy), (sz, cz) = ((math.sin(v), math.cos(v)) for v in (x, y, z))
    r = [[cz * cy, sz * cy, -sy], [cz * sy * sx - sz * cx, sz * sy * sx + cz * cx, cy * sx],
         [cz * sy * cx + sz * sx, sz * sy * cx - cz * sx, cy * cx]]
    out = []
    for c in r:
        out += [sum(m[4 * k + i] * c[k] for k in range(3)) for i in range(3)] + [0.0]
    return out + list(at[12:16])


def in_hands(b):
    """em_hand.bin -> (case, Header, matrix) of what the hands hold; nothing else is set there"""
    for i in range(len(b) // 128):
        name, left, item, *v = struct.unpack_from("<32sII22f", b, 128 * i)
        h = Header(bytes(512), 0)
        h.name, h.key, h.a, h.id, h.yaws = cut(name), cut(name) + "#main", 1.0, 1, tuple(v[:6])
        h.bits, h.health, h.maxhp = 0 if h.name == "player" else 8, 20.0, 20.0
        h.items = (0, item) if left & 1 else (item, 0)
        h.items += (0, 0, 0, 0)
        h.now = list(h.now)
        h.now[12], h.more = 20.0 if left & 2 else 0.0, 8 if left & 1 else 0
        yield 50000 + i, h, left, v[6:]


def crossbows(h, parts):
    """Most cases of the fixture neither load a crossbow nor have a loaded one. Such a case with its arms by anim.rs crossbow_charge
    and crossbow_hold (piglin.rs lays them over what the arms do already) or illager.rs ArmPose::CrossbowCharge ->
    (flag bits to add, record bits, parts) of each"""
    if h.name not in ("piglin", "pillager") or h.swing or h.attack or not h.items[0] or h.items[0] != XBOW or h.death or h.now[12] or h.more & 4:
        return
    age, body = h.age + h.a, parts["body"][1:]
    piglin = h.name == "piglin"
    left = piglin and bool(h.bits & 64)
    s = -1 if left else 1
    hold, pull = ("left", "right") if left else ("right", "left")
    wrap = lambda d: (d + 180) % 360 - 180
    lerp = lambda i: h.yaws[i + 3] + wrap(h.yaws[i] - h.yaws[i + 3]) * h.a
    hy, hx = math.radians(wrap(lerp(1) - lerp(0))), math.radians(h.yaws[5] + (h.yaws[2] - h.yaws[5]) * h.a)
    bob = (math.cos(age * 0.09) * 0.05 + 0.05) if piglin else 0.0
    z = {"right": bob, "left": -bob}
    ticks = h.id % 25 + 1
    k = min(ticks + h.a, 25) / 25
    first = -0.97079635
    poses = [(512, ticks << 8, {hold: (first, -0.8 * s), pull: (first + k * (-math.pi / 2 - first), (0.4 + 0.45 * k) * s)})]
    if piglin and not h.bits & 8:
        poses.append((0, 2, {hold: (-math.pi / 2 + hx + 0.1, -0.3 * s + hy), pull: (-1.5 + hx, 0.6 * s + hy)}))
    for flags, rec, arms in poses:
        new = []
        for side, (x, y) in arms.items():
            m = turned(body, x, y, z[side], parts[side + "_arm"][1:])
            new += [(side + "_arm", m)] + [(side + "_sleeve", m)] * (side + "_sleeve" in parts)
        yield flags, rec, new


def convert(h):
    """-> fields, record bits, mount floats, parts not to look at; or a string: why this case cannot be told to entmodel.s"""
    f, n, baby = {}, h.name, h.bits & 1

    def word(i, v):
        f[D + 4 * i] = v & 0xFFFFFFFF

    def wordf(i, *vs):
        for k, v in enumerate(vs):
            f[D + 4 * (i + k)] = bits32(v)

    def at(off, *vs):
        for k, v in enumerate(vs):
            f[off + 4 * k] = v & 0xFFFFFFFF if isinstance(v, int) else bits32(v)
    for name, v in (("EN_POS", h.pos), ("EN_PREV", h.prev)):
        for i in range(3):
            f[C[name] + 8 * i], f[C[name] + 8 * i + 4] = struct.unpack("<II", struct.pack("<d", v[i]))
    for i in range(3):
        f[C["EN_VEL"] + 8 * i], f[C["EN_VEL"] + 8 * i + 4] = struct.unpack("<II", struct.pack("<d", h.now[14 + i]))
    at(C["EN_ID"], h.id)
    at(C["EN_AGE"], h.age)
    at(C["EN_DEATHTIME"], h.death)
    at(C["EN_HURTTIME"], h.hurt)
    at(C["EN_SWING"], h.swing)
    for name, v in zip(("BODYYAW", "HEADYAW", "PITCH", "PBODYYAW", "PHEADYAW", "PPITCH"), h.yaws):
        at(C["EN_" + name], v)
    for name, v in (("LIMB", h.limb), ("LIMBSPD", h.speed), ("LIMBPSPD", h.pspeed), ("HEALTH", h.health), ("MAXHP", h.maxhp),
                    ("HEIGHT", h.height)):
        at(C["EN_" + name], v)
    fl = C["EF2_ALIVE"]
    for b, name in ((1, "BABY"), (2, "SNEAK"), (4, "SPRINT"), (8, "AGGRESSIVE"), (16, "INWATER"), (32, "GROUND")):
        fl |= C["EF2_" + name] if h.bits & b else 0
    for i, it in enumerate(h.items):
        if it:
            at(C["EN_EQUIP"] + C["SK_SIZE"] * i, it - 1, 1)
    left, rides = bool(h.bits & 64), bool(h.bits & 128)
    rec, mount, skip = int(rides), [0.0] * 5, set()
    if n == "vex":                                                          # it raises the arm that has the item, see PARITY-entmodel.md
        left = False
    own = 2 if left else 0                                                  # bits of entmodel.s's own flag word
    pb = (32 if left else 0) | (2 if h.bits & 1024 else 0) | (8 if h.bits & 256 else 0)
    hb = 4 if left else 0
    d0 = d1 = 0
    kind = 2 if h.key.startswith("cold_") else 1 if h.key.startswith("warm_") else 0
    if n == "player":
        f[C["EN_UUID"]] = 9                                                 # the wide model
        if h.bits & 8:
            if h.items[0] == 0 or h.items[0] != BOW:
                return "an aggressive player: only a skeleton's arms, no player is"
            fl &= ~C["EF2_AGGRESSIVE"]
        if h.now[12] > 0:
            own |= 4 | (8 if h.more & 8 else 0)
            word(8, int(h.now[12]))
        wordf(4, h.at(13))
        own |= (1 << 13 if h.more & 64 else 0) | (1 if rides else 0)
    elif n in ("zombie", "zombified_piglin", "skeleton", "spider", "blaze", "witch", "silverfish"):
        pass
    elif n == "drowned":
        if h.at(13) not in (0.0, 1.0):
            return "a drowned half way into swimming: entmodel.s eases that by itself"
    elif n == "creeper":
        d0, d1 = int(h.now[10]), int(h.old[10])
        word(6, 30)
    elif n in ("pig", "cow"):
        d0 = kind
    elif n == "sheep":
        at(X + 44, int(h.now[11]))
    elif n == "chicken":
        at(X + 44, h.now[8], h.old[8], h.now[9], h.old[9])
    elif n == "enderman":
        d0 = h.more & 1
        hb |= 32 if h.flag else 0
    elif n in ("slime", "magma_cube"):
        d0 = h.size
        wordf(3, h.now[0], h.old[0])
    elif n == "ghast":
        hb |= 1 if h.flag else 0
    elif n == "iron_golem":
        at(U, int(h.now[11]), h.counter)
    elif n == "ravager":
        word(1, h.counter)
        word(2, h.counter2)
        word(3, int(h.now[11]))
    elif n == "villager":
        at(U + 8, int(h.now[17]))
    elif n == "wolf":
        at(U + 4, h.flag2)
        at(U + 12, h.now[1], h.old[1], h.now[0], h.old[0])
    elif n in ("cat", "ocelot"):
        fl |= C["EF2_SNEAK"] if h.more & 16 else 0
        if n == "cat":
            pb |= 2
            at(U + 8, h.now[0], h.old[0], h.now[1], h.old[1], h.now[2], h.old[2])
    elif n == "horse":
        at(U + 32, int(h.now[3]))
        mount = [h.now[1], h.old[1], h.now[0], h.old[0], h.at(2)]
    elif n == "donkey":
        wordf(2, h.at(2))
        wordf(4, h.now[0], h.old[0], h.now[1], h.old[1])
        own |= (1 << 13 if h.now[3] > 0 else 0) | (1 << 10 if h.more & 2 else 0)
    elif n == "squid":
        at(U + 4, h.now[1], h.old[1], h.now[2], h.old[2], h.now[3], h.old[3])
    elif n == "salmon":
        d0 = ("salmon_small#main", "salmon#main", "salmon_large#main").index(h.key)
    elif n == "tropical_fish":
        word(0, "large" in h.key)
    elif n == "pufferfish":
        word(0, ("small", "medium", "big").index(h.key[11:-5]))
    elif n == "hoglin":
        word(3, int(h.now[11]))
    elif n == "vex":
        own |= 16 if h.flag else 0
    elif n == "phantom":
        d0 = h.size
    elif n == "elder_guardian":                                             # these it eases and aims by itself
        skip = {"eye", "tail0", "tail1", "tail2"} | {f"spike{i}" for i in range(12)}
    elif n == "strider":
        own |= 32 if h.flag else 0
    elif n == "turtle":
        own |= (1 << 13 if h.flag2 else 0) | (1 << 14 if h.flag else 0)
    elif n == "polar_bear":
        wordf(4, h.now[0] / 6, h.old[0] / 6)
    elif n == "parrot":
        word(1, 3 if h.bits & 256 else 0 if h.bits & 32 else 1)
        wordf(4, h.now[8], h.old[8], h.now[9], h.old[9])
    elif n == "rabbit":
        if h.clip:
            at(*((U + 28, h.ago + 2) if h.clip.endswith("HOP") else (U + 36, h.age - h.ago)))
    elif n == "fox":
        b = int(h.now[17])
        for bit, to in ((1, 7), (4, 13), (16, 12), (32, 14), (64, 15)):
            own |= 1 << to if b & bit else 0
        wordf(4, h.at(0) * 0.11 * math.pi, h.at(1), (h.age + h.a) * 0.67 * 3)
    elif n == "llama":
        own |= 1 << 10 if h.more & 2 else 0
    elif n == "camel":
        word(6, int(h.now[11]))
    elif n == "axolotl":
        if baby and not h.clip:
            return "a baby axolotl: which animation runs is not in the header"
        ease = lambda x: (1 - math.cos(x * math.pi)) / 2                    # axolotl.rs factor: the ticks go evenly
        back = lambda v: math.acos(1 - 2 * v) / math.pi
        wordf(1, *(ease(back(h.old[i]) + (back(h.now[i]) - back(h.old[i])) * h.a) for i in range(4)))
        if h.clip:
            word(5, AXOLOTL.index(h.clip.split(".")[1]))
            word(6, h.age - h.ago + 1)
    elif n == "bat":
        if not h.clip:
            return "a bat without an animation: there is none"
        at(U, 1 if h.more & 32 else 0)
        at(C["EN_AGE"], h.ago)                                              # both play from the entity's age 0 here
    elif n == "allay":
        wordf(4, h.now[0], h.old[0], h.now[1], h.old[1])
        own |= (1 << 13 if h.flag else 0) | (1 << 14 if h.now[21] % 55 < 15 else 0)
    elif n == "warden":
        wordf(0, h.at(0) / 10)
    elif n == "shulker":
        word(0, 16)
        word(1, h.variant3)
        wordf(4, h.now[0], h.old[0])
    elif n == "wither":
        word(1, h.counter)
        wordf(2, h.at(0), h.at(1), h.at(2), h.at(3))
    elif n == "sulfur_cube":
        rec |= 4
        word(1, h.size)
        wordf(4, h.now[0], h.old[0])
    elif n == "pillager":
        hb |= 512 if h.flag else 0
        rec |= int(h.now[12]) << 8
    elif n == "evoker":
        word(1, 2 if h.variant2 else 0)
    elif n == "illusioner":
        word(1, 2 if h.variant2 else 3 if h.bits & 8 else 0)
    elif n == "piglin":
        hb |= 512 if h.flag else 0
        rec |= int(h.now[12]) << 8
        rec |= 2 if h.more & 4 and h.items[0] == XBOW else 0
    if h.clip and n in CLIPS:
        clip = re.fullmatch(PREFIX[n] + "(.*)", h.clip.split(".")[1])[1]
        w = 1 + CLIPS[n].split().index(clip)
        word(7 if (n, w) == ("breeze", 2) else w, h.age - h.ago + 1)        # hostile.s: HD_RADIUS; its flags are in word 2
    if n in PASSIVE:
        word(0, 1 | d0 << 8)
        word(1, d1)
        word(2, pb)
    elif n in HOSTILE:
        word(0, d0)
        word(1, d1)
        word(2, hb)
    else:
        word(9, own)
    f[C["EN_FLAGS"]] = fl
    return f, rec, mount, skip


def main():
    global BOW, XBOW, GLASS
    b, models = open(sys.argv[1], "rb").read(), json.load(open(sys.argv[2]))
    o = case = used = 0
    heads = []
    while o < len(b):
        h = Header(b, o)
        parts = {}
        for i in range(h.n):
            q = o + 512 + 96 * i
            parts[cut(b[q:q + 28])] = struct.unpack_from("<I16f", b, q + 28)
        heads.append((case, h, parts))
        o += 512 + 96 * h.n
        case += 1
    BOW = next(h.items[0] for _, h, _ in heads if h.name == "illusioner" and h.items[0])
    XBOW = next(h.items[0] for _, h, _ in heads if h.name == "pillager" and h.items[0])
    names = json.load(open(sys.argv[2].replace("entity-models", "core")))["registries"]["minecraft:item"]
    GLASS = next(i for i, n in enumerate(names) if n.endswith(":spyglass")) + 1
    made = 0
    out, left_out = bytearray(), collections.Counter()
    for case, h, parts in heads:
        got = convert(h)
        if isinstance(got, str):
            left_out[got] += 1
            continue
        fields, rec, mount, skip = got
        model = models["minecraft:" + h.key]
        seen, corners = [], []

        def walk(part, name):
            flags, *m = parts[name[:28]]
            m[13] -= shift(h)
            if flags & 1 or not any(m[:3] + m[4:7] + m[8:11]):
                return
            if name not in skip:
                seen.append((name, m))
            for poly in [] if flags & 2 else part["polygons"]:
                for v in poly:
                    x, y, z = v[0] / 16, v[1] / 16, v[2] / 16
                    corners.extend(m[i] * x + m[4 + i] * y + m[8 + i] * z + m[12 + i] for i in range(3))
            for ch in sorted(part["children"]):
                walk(part["children"][ch], ch)
        # `root` is the model itself; an inner part of that name (allay, vex) has the name, and stands where the model does
        if "root" in model["children"]:
            for ch in sorted(model["children"]):
                walk(model["children"][ch], ch)
        else:
            walk(model, "root")
        seen = [s for s in seen if s[0] in PARTS_IN(model)]
        if skip:
            corners = []
        if h.name in ("slime", "sulfur_cube") or h.name == "cat" and h.bits & 1:
            seen = []                                                       # _entm_part knows the model drawn last
        out += struct.pack("<32sIIIIfII5f", h.name.encode(), len(fields), len(seen), len(corners) // 3, h.over, h.a, case, rec, *mount)
        for k, v in sorted(fields.items()):
            out += struct.pack("<II", k, v)
        for name, m in seen:
            out += struct.pack("<32s16f", name.encode(), *m)
        out += struct.pack(f"<{len(corners)}f", *corners)
        used += 1
        for k, (flags, bits, arms) in enumerate(crossbows(h, parts), 1):
            more = dict(fields)
            more[D + 8] |= flags
            out += struct.pack("<32sIIIIfII5f", h.name.encode(), len(more), len(arms), 0, h.over, h.a, case + 10000 * k, rec & 1 | bits,
                               *mount)
            for i, v in sorted(more.items()):
                out += struct.pack("<II", i, v)
            for name, m in arms:
                out += struct.pack("<32s16f", name.encode(), *m)
            made += 1
    held = 0
    for case, h, left, m in in_hands(open(sys.argv[4], "rb").read()):
        got = convert(h)
        if not isinstance(got, str) and left & 2 and h.items[left & 1] == GLASS:
            got = "a spyglass at the eye: _entm_hand_at has the hand"
        if isinstance(got, str):
            left_out[got] += 1
            continue
        fields, rec, mount, _ = got
        out += struct.pack("<32sIIIIfII5f", h.name.encode(), len(fields), 1, 0, 0, h.a, case, rec, *mount)
        for k, v in sorted(fields.items()):
            out += struct.pack("<II", k, v)
        out += struct.pack("<32s16f", b"@%d" % (left & 1), *m)
        held += 1
    out += bytes(80)
    open(sys.argv[3], "wb").write(out)
    print(f"{used} of {len(heads)} cases, {made} with a crossbow added, {held} held items, {len(out)} bytes")
    for why, k in left_out.items():
        print(f"  left out {k}: {why}")


def PARTS_IN(model):
    names = set()

    def go(p):
        for n, c in p["children"].items():
            names.add(n)
            go(c)
    go(model)
    return names


main()
