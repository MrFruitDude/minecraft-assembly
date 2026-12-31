#!/usr/bin/env python3
"""Expected quads for test/t_entblock.s: skulls, banners, decorated pots, conduits, books and golem statues as blocks,
computed from Horizon's formulas without looking at src/entmodel.s.

usage: python3 -I test/block_ref.py entity-models.json game.jar out.bin
Sources (reference/horizon/crates/horizon-client-render/src): block_entity_render.rs (classify, render_one,
render_banner, book_pose, DYES), block_entity_anim.rs (EnchantingBook, Conduit, Skull, PotWobble).
Geometry and texture sizes come from the player's own game, so the output belongs in build/ only.
Case: state[112], u32 bytes of NBT, quads, mode, ticks, i32 pos[3], u32 0, i64 time, u64 0, the NBT, padding to 8, then
per quad f32[4][3] places (camera at 0), f32[4][2] texels, u32 colour R first, u32 texture number. An empty state ends it.
"""
import json, math, re, struct, sys, zipfile
from math import cos, sin, pi, radians
models = json.load(open(sys.argv[1]))
jar = zipfile.ZipFile(sys.argv[2])
f32 = lambda x: struct.unpack("<f", struct.pack("<f", x))[0]
I = lambda: [[float(i == j) for j in range(4)] for i in range(4)]
def mul(*ms):
    r = I()
    for b in ms: r = [[sum(r[i][k]*b[k][j] for k in range(4)) for j in range(4)] for i in range(4)]
    return r
def T(x, y, z): m = I(); m[0][3], m[1][3], m[2][3] = x, y, z; return m
def S(x, y=None, z=None): m = I(); m[0][0], m[1][1], m[2][2] = x, x if y is None else y, x if z is None else z; return m
def axis(x, y, z, a):
    n = math.sqrt(x*x + y*y + z*z); x, y, z = x/n, y/n, z/n; c, s, t = cos(a), sin(a), 1 - cos(a)
    return [[t*x*x+c, t*x*y-s*z, t*x*z+s*y, 0], [t*x*y+s*z, t*y*y+c, t*y*z-s*x, 0], [t*x*z-s*y, t*y*z+s*x, t*z*z+c, 0], [0, 0, 0, 1]]
RX = lambda a: axis(1, 0, 0, a)
RY = lambda a: axis(0, 1, 0, a)
RZ = lambda a: axis(0, 0, 1, a)
YROT = dict(south=0, west=90, north=180, east=270)
OPP = dict(south="north", north="south", west="east", east="west")
CW = dict(north="east", east="south", south="west", west="north")
STEP = dict(north=(0, -1), south=(0, 1), west=(-1, 0), east=(1, 0))
src = open("reference/horizon/crates/horizon-client-render/src/block_entity_render.rs", encoding="utf-8", errors="replace").read()
DYES = [(a, int(b.replace("_", ""), 16)) for a, b in re.findall(r'\("(\w+)", 0x([0-9A-Fa-f_]+)\)', src[src.index("pub const DYES"):][:1200])]
assert len(DYES) == 16
DYE = dict(DYES)
L0, L1 = [(.2, 1, -.7), (-.2, 1, .7)]
norm = lambda v: (lambda n: [c/n for c in v])(math.sqrt(sum(c*c for c in v)))
L0, L1 = norm(L0), norm(L1)
EMC_YAW, EMC_PITCH, PARTIAL = 30.0, 20.0, .5
CAM = (.3, 2.1, -.4)
sizes = {}
def size(t):
    if t not in sizes: sizes[t] = struct.unpack(">II", jar.read("assets/minecraft/textures/entity/%s.png" % t)[16:24])
    return sizes[t]

class Case:
    def __init__(s, state, pos, nbt=b"", mode=0, ticks=0, time=0):
        s.state, s.pos, s.nbt, s.mode, s.ticks, s.time, s.quads, s.tex = state, pos, nbt, mode, ticks, time, [], {}
        s.base = T(*(p - c for p, c in zip(pos, CAM)))
        cases.append(s)
    def quad(s, at, uv, texture, color):
        """at relative to the camera; texture None: only its place is compared"""
        t = 255 if texture is None else s.tex.setdefault(texture, len(s.tex))
        s.quads.append((at, uv, color, t))
    def draw(s, model, texture, m, pose=None, tint=0xFFFFFF, only=None, cull=False, frame=None):
        t, (w, h) = s.tex.setdefault(texture, len(s.tex)), size(texture)
        def part(p, name, m):
            v = list(p["pose"])
            if pose: pose(name, v)
            m = mul(m, T(v[0]/16, v[1]/16, v[2]/16), RZ(v[5]), RY(v[4]), RX(v[3]), S(*v[6:9]))
            if only is None or name in ("root", only):
                for q, n in zip(p["polygons"], p["normals"]):
                    at = [[sum(m[i][k]*c for k, c in enumerate((x/16, y/16, z/16, 1))) for i in range(3)] for x, y, z, _, _ in q]
                    n = norm([sum(m[i][k]*n[k] for k in range(3)) for i in range(3)])
                    away = sum(a*b for a, b in zip(at[0], n)) > 0
                    if away and cull: continue
                    if away: n = [-c for c in n]
                    shade = min(1, .4 + .6*sum(max(0, sum(a*b for a, b in zip(l, n))) for l in (L0, L1)))
                    rgb = [round((tint >> k & 255)*shade) for k in (16, 8, 0)]
                    hh, top = (32, 32*frame) if frame is not None else (h, 0)
                    e, g = ([q[i][k] - q[0][k] for k in range(3)] for i in (1, 3))
                    # entmodel.s clamps texels to the picture. Only faces without any area lie outside it
                    flat = not any(e[i-2]*g[i-1] - e[i-1]*g[i-2] for i in range(3))
                    assert flat or all(0 <= c <= 1 for *_, u, v in q for c in (u, v)), (model, name)
                    lim = lambda c: min(1, max(0, c))
                    s.quads.append((at, [(lim(u)*w, lim(v)*hh + top) for *_, u, v in q], rgb[0] | rgb[1] << 8 | rgb[2] << 16 | 0xFF000000, t))
            for c in sorted(p["children"]): part(p["children"][c], c, m)
        part(models["minecraft:" + model], "root", m)
    def bytes(s):
        out = struct.pack("<112s4I3iIqQ", s.state.encode(), len(s.nbt), len(s.quads), s.mode, s.ticks, *s.pos, 0, s.time, 0) + s.nbt
        out += b"\0"*(-len(out) % 8)
        for at, uv, c, t in s.quads:
            out += struct.pack("<12f8fII", *(c for p in at for c in p), *(c for p in uv for c in p), c, t)
        return out + b"\0"*(-len(out) % 8)
cases = []

# ---- NBT payloads
def enc(v):
    if isinstance(v, str): b = v.encode(); return 8, struct.pack(">H", len(b)) + b
    if isinstance(v, dict): return 10, b"".join(bytes([enc(x)[0]]) + enc(k)[1] + enc(x)[1] for k, x in v.items()) + b"\0"
    if isinstance(v, list): return 9, bytes([enc(v[0])[0] if v else 0]) + struct.pack(">i", len(v)) + b"".join(enc(x)[1] for x in v)
    return 3, struct.pack(">i", v)
nbt = lambda d: enc(d)[1]

# ---- skulls
SKULLS = dict(skeleton=("skeleton_skull", "skeleton/skeleton"), wither_skeleton=("wither_skeleton_skull", "skeleton/wither_skeleton"),
              zombie=("zombie_head", "zombie/zombie"), creeper=("creeper_head", "creeper/creeper"), dragon=("dragon_skull", "enderdragon/dragon"),
              piglin=("piglin_head", "piglin/piglin"), player=("player_head", "player/slim/steve"))
def skull(kind, wall, turn, powered=False, ticks=0):
    noun = "skull" if "skeleton" in kind else "head"
    c = Case("minecraft:%s%s_%s[%s=%s,powered=%s]" % (kind, "_wall" if wall else "", noun, "facing" if wall else "rotation", turn, str(powered).lower()),
             (2, 1, 3), mode=1 if powered else 0, ticks=ticks)
    if wall:
        x, z = STEP[turn]; m = mul(T(.5 - x*.25, .25, .5 - z*.25), RY(radians(-YROT[OPP[turn]])))
    else: m = mul(T(.5, 0, .5), RY(radians(-turn*22.5)))
    t = ticks + PARTIAL if powered else 0
    def pose(name, p):
        if name == "jaw": p[3] = (sin(t*pi*.2) + 1)*.2
        if name == "left_ear": p[5] = -(cos(t*pi*.2*1.2) + 2.5)*.2
        if name == "right_ear": p[5] = (cos(t*pi*.2) + 2.5)*.2
    model, tex = SKULLS[kind]
    c.draw(model + "#main", tex, mul(c.base, m, S(-1, -1, 1)), pose if kind in ("dragon", "piglin") else None)
for i, k in enumerate(SKULLS): skull(k, 0, i*2 + 1); skull(k, 1, list(YROT)[i % 4])
for k in ("dragon", "piglin"): skull(k, 0, 4, True, 7); skull(k, 1, "west", True, 12)

# ---- banners
def banner(color, wall, turn, pos, time, layers, inline=False):
    pat = [dict(pattern=dict(asset_id="minecraft:" + p, translation_key="x") if inline else "minecraft:" + p, color=c) for p, c in layers]
    c = Case("minecraft:%s%s_banner[%s=%s]" % (color, "_wall" if wall else "", "facing" if wall else "rotation", turn), pos,
             nbt(dict(patterns=pat)) if pat else b"", time=time)
    a = YROT[turn] if wall else turn*22.5
    m = mul(c.base, T(.5, 0, .5), RY(radians(-a)), S(2/3, -2/3, -2/3))
    n = "wall_banner" if wall else "standing_banner"
    ph = ((pos[0]*7 + pos[1]*9 + pos[2]*13 + time) % 100 + PARTIAL)/100
    def pose(name, p):
        if name == "flag": p[3] = (-.0125 + .01*cos(2*pi*ph))*pi
    c.draw(n + "#main", "banner/banner_base", m)
    c.draw(n + "#flag", "banner/banner_base", m, pose)
    c.draw(n + "#flag", "banner/base", m, pose, DYE[color])
    for p, col in layers[:16]: c.draw(n + "#flag", "banner/" + p, m, pose, DYE[col])
banner("white", 0, 0, (2, 1, 3), 0, [])
banner("light_blue", 0, 5, (-3, 0, 2), 12345, [("creeper", "black"), ("border", "red")])
banner("light_gray", 1, "east", (1, 2, -4), 77, [("stripe_left", "yellow")])
banner("black", 1, "north", (4, 0, 4), 50, [("globe", "lime"), ("gradient_up", "white"), ("bricks", "purple")], True)
banner("red", 0, 13, (0, -1, 5), 99, [("circle", list(DYE)[i % 16]) for i in range(18)])

# ---- decorated pots
def pot(facing, sherds, mode=0, ticks=0):
    c = Case("minecraft:decorated_pot[facing=%s]" % facing, (2, 1, 3), nbt(dict(sherds=sherds)) if sherds else b"", mode=mode, ticks=ticks)
    around = lambda r, p: mul(T(*p), r, T(*(-x for x in p)))
    m = mul(c.base, around(RY(radians(180 - YROT[facing])), (.5, .5, .5)))
    p, foot = (ticks + PARTIAL)/(7 if mode == 2 else 10), (.5, 0, .5)
    if mode == 2 and p <= 1:
        d = p*2*pi
        m = mul(m, around(RX(1.5*(cos(d) + .5)*sin(d/2)*.015625), foot), around(RZ(sin(d)*.015625), foot))
    if mode == 3 and p <= 1: m = mul(m, around(RY(sin(p*3*pi)*.125*(1 - p)), foot))
    c.draw("decorated_pot_base#main", "decorated_pot/decorated_pot_base", m, cull=True)
    for side in ("back", "left", "right", "front"):
        i = sherds.get(side); i = i["id"] if isinstance(i, dict) else i
        t = "decorated_pot/" + (i[10:-14] + "_pottery_pattern" if i and i.endswith("_pottery_sherd") else "decorated_pot_side")
        c.draw("decorated_pot_sides#main", t, m, only=side, cull=True)
P = "minecraft:%s_pottery_sherd"
for f in YROT: pot(f, dict(back=P % "angler", left="minecraft:brick", right=P % "heart", front=P % "arms_up"))
pot("north", {})
pot("east", dict(front=dict(id=P % "skull")))
for mode, t in ((2, 2), (2, 7), (3, 4), (3, 10)): pot("south", {}, mode, t)

# ---- conduits: 4 no water, 5 a full frame, 6 a ring
def conduit(mode, ticks, time):
    c = Case("minecraft:conduit[waterlogged=%s]" % ("false" if mode == 4 else "true"), (2, 1, 3), mode=mode, ticks=ticks, time=time)
    rot = 0; active = False
    for i in range(1, ticks + 1):
        if (time + i) % 40 == 0: active = mode != 4
        rot += active
    turn = (rot + PARTIAL*active)*-.0375
    if not active: c.draw("conduit#shell", "conduit/base", mul(c.base, T(.5, .5, .5), RY(radians(turn)))); return
    hh = sin((ticks + PARTIAL)*.1)/2 + .5; hh = hh*hh + hh
    lift = T(.5, .3 + hh*.2, .5)
    c.draw("conduit#cage", "conduit/cage", mul(c.base, lift, axis(.5, 1, .5, turn)))
    phase = ticks//66 % 3
    tex = "conduit/wind_vertical" if phase == 1 else "conduit/wind"
    fr = (time + ticks)//3 % (size(tex)[1]//32)
    mid = mul(c.base, T(.5, .5, .5))
    c.draw("conduit#wind", tex, mul(mid, [I(), RX(pi/2), RZ(pi/2)][phase]), frame=fr)
    c.draw("conduit#wind", tex, mul(mid, S(.875), RX(pi), RZ(pi)), frame=fr)
    look = mul(RY(radians(180 - EMC_YAW)), RX(radians(-EMC_PITCH)))
    c.draw("conduit#eye", "conduit/open_eye" if mode == 5 else "conduit/closed_eye", mul(c.base, lift, S(.5), look, RZ(pi), RY(pi), S(4/3)))
conduit(4, 45, 10); conduit(5, 30, 20); conduit(6, 90, 1000); conduit(5, 140, 7)

# ---- books
def book(o, a, b):
    def pose(n, p):
        if n == "left_lid": p[4] = pi + o
        if n == "right_lid": p[4] = -o
        if n == "left_pages": p[4] = o; p[0] = sin(o)
        if n == "right_pages": p[4] = -o; p[0] = sin(o)
        if n == "flip_page1": p[4] = o - 2*o*a; p[0] = sin(o)
        if n == "flip_page2": p[4] = o - 2*o*b; p[0] = sin(o)
    return pose
BOOK = "enchantment/enchanting_table_book"
for f in YROT:
    c = Case("minecraft:lectern[facing=%s,has_book=true]" % f, (2, 1, 3))
    c.draw("book#main", BOOK, mul(c.base, T(.5, 1.0625, .5), RY(radians(-YROT[CW[f]])), RZ(radians(67.5)), T(0, -.125, 0)), book(1.5, .1, .9))
Case("minecraft:lectern[facing=north,has_book=false]", (2, 1, 3))
class Rand:                             # java.util.Random with state 0
    s = 0
    def bits(r): r.s = (r.s*0x5DEECE66D + 11) & (1 << 48) - 1; return r.s >> 17
    def below(r, n):
        if n & n - 1 == 0: return n*r.bits() >> 31
        while True:
            b = r.bits()
            if b - b % n + n - 1 < 1 << 31: return b % n
rand = Rand()
def wrap(a):
    while a >= pi: a -= 2*pi
    while a < -pi: a += 2*pi
    return a
def table(ticks, mode):                 # 7: the player stands at +1.7, 0.5, -0.8 from the middle, 8: nobody
    c = Case("minecraft:enchanting_table", (2, 1, 3), mode=mode, ticks=ticks)
    op = oop = rot = orot = trot = flip = oflip = ft = fa = 0.
    for _ in range(ticks):
        oop, orot = op, rot
        if mode == 7:
            trot = f32(math.atan2(-.8, 1.7)); op = f32(op + f32(.1))
            if op < .5 or rand.below(40) == 0:
                while True:
                    d = rand.below(4) - rand.below(4)
                    if d: ft += d; break
        else: trot += .02; op = f32(op - f32(.1))
        rot = wrap(rot); trot = wrap(trot); rot += wrap(trot - rot)*.4; op = min(1, max(0, op))
        oflip = flip; fa += (min(.2, max(-.2, (ft - flip)*.4)) - fa)*.9; flip += fa
    a = PARTIAL; fl = oflip + a*(flip - oflip); o = oop + a*(op - oop); t = ticks + a; y = orot + wrap(rot - orot)*a
    page = lambda k: min(1, max(0, ((fl + k) % 1)*1.6 - .3))
    m = mul(c.base, T(.5, .85 + sin(t*.1)*.01, .5), RY(-y), RZ(radians(80)))
    c.draw("book#main", BOOK, m, book((sin(t*.02)*.1 + 1.25)*o, page(.25), page(.75)))
table(3, 7); table(60, 7); table(25, 8)

# ---- copper golem statues
def statue(p):
    if p[0] == "root": p[1][1] = 0; p[1][5] = pi
for i, (age, pose) in enumerate((("", "standing"), ("exposed_", "running"), ("waxed_weathered_", "sitting"), ("oxidized_", "star"))):
    f = list(YROT)[i]
    c = Case("minecraft:%scopper_golem_statue[facing=%s,copper_golem_pose=%s]" % (age, f, pose), (2, 1, 3))
    tex = "copper_golem/copper_golem" + ["", "_exposed", "_weathered", "_oxidized"][i]
    c.draw("copper_golem%s#main" % ("" if i == 0 else "_" + pose), tex, mul(c.base, T(.5, 0, .5), RY(radians(-YROT[OPP[f]]))), lambda n, p: statue((n, p)))
# ---- item frames (9 plain, 10 glow) and paintings (11): frames.rs, paintings.rs, horizon-assets/src/bake.rs corners
DIRS = ("down", "up", "north", "south", "west", "east")
CORN = dict(down=("001", "000", "100", "101"), up=("010", "011", "111", "110"), north=("110", "100", "000", "010"),
            south=("011", "001", "101", "111"), west=("010", "000", "001", "011"), east=("111", "101", "100", "110"))
STEP3 = dict(down=(0, -1, 0), up=(0, 1, 0), north=(0, 0, -1), south=(0, 0, 1), west=(-1, 0, 0), east=(1, 0, 0))
load = lambda p: json.loads(jar.read(p))
plain = lambda n: n.split(":")[-1]
app = lambda m, p: [sum(m[i][k]*c for k, c in enumerate((*p, 1))) for i in range(3)]
turn3 = lambda m, n: [sum(m[i][k]*n[k] for k in range(3)) for i in range(3)]
def png(t): return struct.unpack(">II", jar.read("assets/minecraft/textures/%s.png" % t)[16:24])
def shade(n): return min(1, .4 + .6*sum(max(0, sum(a*b for a, b in zip(l, n))) for l in (L0, L1)))
def frame(glow, face, item=False, turn=0, mapped=False, hidden=False):
    c = Case("minecraft:%sitem_frame" % ("glow_" if glow else ""), (2, 1, 3), mode=10 if glow else 9, ticks=DIRS.index(face),
             time=turn & 255 | item << 8 | mapped << 9 | hidden << 10)
    mid = mul(c.base, T(.5, .5, .5))
    y = STEP3[face][1]
    r = mul(RX(radians(-90*y)), RY(pi)) if y else RY(radians(180 - YROT[face]))
    if not hidden:
        own = load("assets/minecraft/models/block/%sitem_frame%s.json" % ("glow_" if glow else "", "_map" if mapped else ""))
        shape = load("assets/minecraft/models/%s.json" % plain(own["parent"]))
        groups = {}
        for e in shape["elements"]:
            for d in DIRS:
                if d in e["faces"]: groups.setdefault(e["faces"][d]["texture"], []).append((e, d))
        for key, faces in groups.items():
            tex = plain(own["textures"][key[1:]]); w, h = png(tex)
            for e, d in faces:
                m = mul(mid, r, T(-.5, -.5, -.5))
                at = [app(m, [(e["to"] if b == "1" else e["from"])[i]/16 for i, b in enumerate(k)]) for k in CORN[d]]
                n = turn3(r, STEP3[d])
                if sum(a*b for a, b in zip(at[0], n)) > 0: continue
                u0, v0, u1, v1 = (x/16 for x in e["faces"][d]["uv"]); g = round(255*shade(n))
                c.quad(at, [(u*w, v*h) for u, v in ((u0, v0), (u0, v1), (u1, v1), (u1, v0))], tex, 0xFF000000 | g*0x10101)
    if item:                                    # stairs: they look different from every side
        d = stairs["display"]["fixed"]
        assert not any(d.get("rotation", [0])) and not any(d.get("translation", [0]))
        m = mul(mid, r, T(0, 0, .5 if hidden else .4375), RZ(radians(turn*45)), S(.5), S(*d["scale"]), T(-.5, -.5, -.5))
        for e in stairs["elements"]:
            for f in DIRS:
                if f in e["faces"]:
                    c.quad([app(m, [(e["to"] if b == "1" else e["from"])[i]/16 for i, b in enumerate(k)]) for k in CORN[f]], [(0, 0)]*4, None, 0)
stairs, up = {}, "block/oak_stairs"
while up:
    d = load("assets/minecraft/models/%s.json" % plain(up)); up = d.get("parent")
    stairs.setdefault("elements", d.get("elements")) if d.get("elements") else None
    stairs["display"] = {**d.get("display", {}), **stairs.get("display", {})}
for f in DIRS: frame(0, f); frame(1, f, True, DIRS.index(f))
frame(0, "north", True, 7); frame(0, "west", True, 2, hidden=True); frame(0, "south", True, -3); frame(1, "up", mapped=True)
def painting(name, face):
    v = load("data/minecraft/painting_variant/%s.json" % name); w, h = v["width"], v["height"]
    c = Case("minecraft:painting", (2, 1, 3), ("minecraft:" + name).encode() + b"\0", 11, DIRS.index(face))
    s = STEP3[face]; l = (s[2], 0, -s[0]); off = lambda n: .5 if n % 2 == 0 else 0
    o = [c.base[i][3] + .5 - s[i]*.46875 + l[i]*off(w) + (off(h) if i == 1 else 0) for i in range(3)]
    P = lambda x, y, z: [o[i] + l[i]*x*w/2 + (y*h/2 if i == 1 else 0) + s[i]*z/32 for i in range(3)]
    neg = lambda a: [-k for k in a]
    for tex, n, k, strip, at in (
            (plain(v["asset_id"]), s, 255, 1, (P(-1, -1, 1), P(1, -1, 1), P(1, 1, 1), P(-1, 1, 1))),
            ("back", neg(s), 204, 1, (P(1, -1, -1), P(-1, -1, -1), P(-1, 1, -1), P(1, 1, -1))),
            ("back", (0, 1, 0), 255, 1/16, (P(1, 1, -1), P(-1, 1, -1), P(-1, 1, 1), P(1, 1, 1))),
            ("back", (0, -1, 0), 127, 1/16, (P(1, -1, 1), P(-1, -1, 1), P(-1, -1, -1), P(1, -1, -1))),
            ("back", neg(l), 153, 1/16, (P(-1, -1, -1), P(-1, -1, 1), P(-1, 1, 1), P(-1, 1, -1))),
            ("back", l, 153, 1/16, (P(1, -1, 1), P(1, -1, -1), P(1, 1, -1), P(1, 1, 1)))):
        if sum(a*sum(p[i] for p in at) for i, a in enumerate(n)) >= 0: continue
        W, H = png("painting/" + tex)
        c.quad(at, [(u*W, t*H*strip) for u, t in ((0, 1), (1, 1), (1, 0), (0, 0))], "painting/" + tex, 0xFF000000 | k*0x10101)
for i, n in enumerate(sorted(x[32:-5] for x in jar.namelist() if x.startswith("data/minecraft/painting_variant/") and x.endswith(".json"))):
    painting(n, DIRS[2 + i % 4])
for f in DIRS[2:]: painting("pointer", f)
# ---- the guardian's beam (13): guardian.rs beam_geometry; the call and beam_target in creatures/mod.rs. The guardian
# itself is invisible. At half a tick: it stands between (2, 1.5, 2) and (2.5, 1.25, 2.25), its target went (1, .5, -1)
def beam(kind, eye, full, ticks, at, height, who):
    """who: 0 another entity 1.4 high, 1 the player, 2 the player sneaking, 3 the player lying (gliding, swimming)"""
    c = Case("minecraft:" + kind, at, mode=12, ticks=ticks, time=who)
    e = [a - b for a, b in zip((2.25, 1.375 + eye, 2.125), CAM)]
    g = [a - .5*d - b for a, d, b in zip((at[0], at[1] + height*.5, at[2]), (1, .5, -1), CAM)]
    v = [a - b for a, b in zip(g, e)]; n = math.sqrt(sum(a*a for a in v)); d = [a/n for a in v]; length = n + 1
    m = mul(T(*e), RY(pi/2 - math.atan2(d[2], d[0])), RX(math.acos(d[1])))
    t = ticks + PARTIAL; rot = t*.05*-1.5; cs = (t/full)**2
    color = 0xFF000000 | max(0, 128 - int(cs*64)) << 16 | min(255, 32 + int(cs*191)) << 8 | min(255, 64 + int(cs*191))
    p = lambda a, r, y: app(m, (cos(rot + a)*r, y, sin(rot + a)*r))
    lo = -1 + t*.5 % 1; hi = lo + length*2.5; k = math.floor(lo)
    tex = "guardian/guardian_beam"; w, h = size(tex)
    while k < hi:
        a, b = max(lo, k), min(hi, k + 1); y0, y1 = ((x - lo)/(hi - lo)*length for x in (a, b))
        for i, j in ((pi, 0), (pi/2, pi*1.5)):
            c.quad([p(i, .2, y1), p(i, .2, y0), p(j, .2, y0), p(j, .2, y1)],
                   [(.4999*w, (b - k)*h), (.4999*w, (a - k)*h), (0, (a - k)*h), (0, (b - k)*h)], tex, color)
        k += 1
    o = .5 if ticks % 2 == 0 else 0
    c.quad([p(pi*q/4, .282, length) for q in (3, 1, 7, 5)], [(w/2, (o+.5)*h), (w, (o+.5)*h), (w, o*h), (w/2, o*h)], tex, color)
beam("guardian", .425, 80, 0, (5, 1, 6), 1.4, 0); beam("guardian", .425, 80, 41, (-3, 4, 7), 1.8, 1)
beam("guardian", .425, 80, 79, (12, -3, -6), 1.5, 2); beam("elder_guardian", .99875, 60, 30, (2, 9, 1), 1.4, 0)
beam("elder_guardian", .99875, 60, 59, (-9, 0, 2), 1.8, 1); beam("guardian", .425, 80, 20, (4, 2, -5), .6, 3)
open(sys.argv[3], "wb").write(b"".join(c.bytes() for c in cases) + bytes(160))
print(len(cases), "cases,", sum(len(c.quads) for c in cases), "quads")
