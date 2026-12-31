#!/usr/bin/env python3
"""Second implementation of Horizon's block model baking, to check src/model.s against.

Written from reference/horizon (horizon-assets bake.rs, bake/transform.rs, resolve.rs, blockstate/*;
horizon-client-render models/catalog.rs, sprites.rs), not from model.s. Reads the player's jar and
the data pack, writes records in the layouts of docs/oracle/model.md to build/t_model/.

  uv run --no-project --with pillow --with numpy python3 -I test/model_ref.py blocks|items|tiles JAR PACK OUTDIR
The three parts are independent: run them at the same time.
"""
import functools, io, json, math, struct, sys, zipfile
import numpy as np
from PIL import Image

F = np.float32
np.seterr(all="ignore")
D = ["down", "up", "north", "south", "west", "east"]
VEC = [(0, -1, 0), (0, 1, 0), (0, 0, -1), (0, 0, 1), (-1, 0, 0), (1, 0, 0)]
PI, HALF, TAU = F(math.pi), F(math.pi / 2), F(math.tau)
ZERO, ONE, H = F(0), F(1), F(0.5)


def strip(n):
    return n[10:] if n.startswith("minecraft:") else n


def sin_cos(a):
    s = F(math.sin(float(a)))
    c = np.sqrt(ONE - s * s)
    sh = a + HALF
    p = sh - F(int(sh / TAU)) * TAU
    if p < 0:
        p = p + TAU
    return s, (-c if p >= PI else c)


# ---- 3x4 matrices as in transform.rs; translations are kept
I34 = [[ONE, ZERO, ZERO, ZERO], [ZERO, ONE, ZERO, ZERO], [ZERO, ZERO, ONE, ZERO]]


class Aff:
    def __init__(s, rows, ident=False):
        s.r, s.i = rows, ident

    def pos(s, v):
        return [r[0] * v[0] + (r[1] * v[1] + (r[2] * v[2] + r[3])) for r in s.r]

    def mul(s, b):
        if s.i:
            return b
        if b.i:
            return s
        out = []
        for r in s.r:
            row = []
            for c in range(4):
                t = r[2] * b.r[2][c]
                if c == 3:
                    t = t + r[3]
                row.append(r[0] * b.r[0][c] + (r[1] * b.r[1][c] + t))
            out.append(row)
        return Aff(out)

    def inv(s):
        (a, b, c, x), (d, e, f, y), (g, h, i, z) = s.r
        k = ONE / ((a * e - d * b) * i + (g * b - a * h) * f + (d * h - g * e) * c)
        return Aff([
            [(e * i - h * f) * k, (h * c - b * i) * k, (b * f - e * c) * k, ZERO],
            [(f * g - i * d) * k, (i * a - c * g) * k, (c * d - f * a) * k, ZERO],
            [(d * h - g * e) * k, (g * b - a * h) * k, (a * e - d * b) * k, ZERO]])


def basis(d):
    if d == 3:
        return Aff(I34, True)
    ax, an = {0: (0, HALF), 1: (0, -HALF), 5: (1, HALF), 4: (1, -HALF), 2: (1, PI)}[d]
    s, c = sin_cos(an * H)
    q = [ZERO, ZERO, ZERO, c]
    q[ax] = s
    x, y, z, w = q
    xx, yy, zz, ww = x * x, y * y, z * z, w * w
    t = lambda p: p + p
    xy, xz, yz, xw, yw, zw = t(x * y), t(x * z), t(y * z), t(x * w), t(y * w), t(z * w)
    return Aff([[ww + xx - zz - yy, -zw + xy, yw + xz, ZERO], [xy + zw, yy - zz + ww - xx, yz - xw, ZERO],
                [xz - yw, yz + xw, zz - yy - xx + ww, ZERO]])


def nearest(v):
    best, res = np.finfo(F).tiny, 2
    for d, dot in enumerate([-v[1], v[1], -v[2], v[2], -v[0], v[0]]):
        if dot > best:
            best, res = dot, d
    return res


BASES = [basis(d) for d in range(6)]
INVS = [b if b.i else b.inv() for b in BASES]
ORI = []
for idx in range(64):
    rows = [[1, 0, 0], [0, 1, 0], [0, 0, 1]]
    for ax, n in enumerate((idx // 16, idx // 4 % 4, idx % 4)):
        for _ in range(n):
            a, b = (ax + 1) % 3, (ax + 2) % 3
            rows[a], rows[b] = rows[b], [-v for v in rows[a]]
    m = Aff([[F(v) for v in r] + [ZERO] for r in rows], rows == [[1, 0, 0], [0, 1, 0], [0, 0, 1]])
    uvm = []
    for d in range(6):
        if m.i:
            uvm.append(m.inv())
        else:
            tr = m.mul(BASES[d])
            uvm.append(INVS[nearest([r[2] for r in tr.r])].mul(tr).inv())
    ORI.append((m, uvm))

SEL = [[(0, 0, 1), (0, 0, 0), (1, 0, 0), (1, 0, 1)], [(0, 1, 0), (0, 1, 1), (1, 1, 1), (1, 1, 0)],
       [(1, 1, 0), (1, 0, 0), (0, 0, 0), (0, 1, 0)], [(0, 1, 1), (0, 0, 1), (1, 0, 1), (1, 1, 1)],
       [(0, 1, 0), (0, 0, 0), (0, 0, 1), (0, 1, 1)], [(1, 1, 1), (1, 0, 1), (1, 0, 0), (1, 1, 0)]]


def corners(lo, hi, d):
    return [[(hi if s[i] else lo)[i] for i in range(3)] for s in SEL[d]]


def facing(p):
    a = [p[1][i] - p[0][i] for i in range(3)]
    b = [p[2][i] - p[0][i] for i in range(3)]
    n = [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]
    k = ONE / np.sqrt(n[0] * n[0] + (n[1] * n[1] + n[2] * n[2]))
    n = [v * k for v in n]
    if not all(np.isfinite(v) for v in n):
        return None
    best, res = ZERO, None
    for d, dot in enumerate([-n[1], n[1], -n[2], n[2], -n[0], n[0]]):
        if dot >= 0 and dot > best:
            best, res = dot, d
    return res


def rotation(r):
    o = [F(v) * F(0.0625) for v in r["origin"]]
    deg = PI / F(180)
    ident = False
    if "axis" in r or "angle" in r:
        an = F(r["angle"])
        if an == 0:
            return o, None
        s, c = sin_cos(an * deg)
        m = {"x": [[ONE, ZERO, ZERO], [ZERO, c, -s], [ZERO, s, c]], "y": [[c, ZERO, s], [ZERO, ONE, ZERO], [-s, ZERO, c]],
             "z": [[c, -s, ZERO], [s, c, ZERO], [ZERO, ZERO, ONE]]}[r["axis"].lower()]
    else:
        (sx, cx), (sy, cy), (sz, cz) = [sin_cos(F(r.get(k, 0)) * deg) for k in "xyz"]
        a, b = cz * sy, sz * sy
        m = [[cz * cy, -sz * cx + a * sx, -sz * -sx + a * cx], [sz * cy, cz * cx + b * sx, cz * -sx + b * cx],
             [-sy, cy * sx, cy * cx]]
    if r.get("rescale", False):
        k = [ONE / max(abs(m[i][ax]) for i in range(3)) for ax in range(3)]
        m = [[m[i][ax] * k[ax] for ax in range(3)] for i in range(3)]
    return o, m


class Lib:
    MISSING = {"textures": {"particle": "#missingno", "missingno": "missingno"},
               "elements": [{"from": [0, 0, 0], "to": [16, 16, 16],
                             "faces": {d: {"uv": [0, 0, 16, 16], "texture": "#missingno", "cullface": d} for d in D}}]}

    def __init__(s, z):
        s.z, s.names, s.m, s.r, s.sp = z, set(z.namelist()), {}, {}, {}

    def js(s, path):
        ns, _, p = path.rpartition(":")
        return json.loads(s.z.read(p)) if p in s.names else None

    def raw(s, n):
        if n not in s.m:
            if n == "builtin/missing":
                s.m[n] = s.MISSING
            elif n == "builtin/generated":
                s.m[n] = {"gui_light": "front", "textures": {"particle": "#layer0"}}
            else:
                s.m[n] = s.js(f"assets/minecraft/models/{n}.json") or s.MISSING
        return s.m[n]

    def resolve(s, n):
        if n in s.r:
            return s.r[n]
        chain, cur = [], n
        while cur is not None:
            m = s.raw(cur)
            chain.append(m)
            cur = strip(m["parent"]) if m.get("parent") else None
        tex = {}
        for m in reversed(chain):
            tex.update(m.get("textures", {}))
        el = next((m["elements"] for m in chain if "elements" in m), [])
        ao = next((m["ambientocclusion"] for m in chain if "ambientocclusion" in m), True)

        def look(slot):
            seen = set()
            slot = slot.lstrip("#")
            while slot in tex and slot not in seen:
                seen.add(slot)
                v = tex[slot]
                if isinstance(v, dict):
                    return strip(v["sprite"]), bool(v.get("force_translucent", False))
                if not v.startswith("#"):
                    return strip(v), False
                slot = v[1:]
            return "missingno", False
        s.r[n] = (el, ao, look)
        return s.r[n]

    def alpha(s, n):
        """alpha of a sprite's whole image, None if it is in no atlas"""
        path = f"assets/minecraft/textures/{n}.png"
        if n.startswith("trims/items/"):        # paletted_permutations: palettes are opaque
            for perm in s.perms():
                if n.endswith("_" + perm):
                    path = f"assets/minecraft/textures/{n[:-len(perm) - 1]}.png"
                    break
        elif not n.startswith(("block/", "item/", "entity/conduit/")) and n not in (
                "entity/bell/bell_body", "entity/enchantment/enchanting_table_book"):
            return None
        if path not in s.names:
            return None
        return np.array(Image.open(io.BytesIO(s.z.read(path))).convert("RGBA"))[:, :, 3]

    def perms(s):
        for src in s.js("assets/minecraft/atlases/items.json")["sources"]:
            if strip(src["type"]) == "paletted_permutations":
                return sorted(src["permutations"], key=len, reverse=True)

    def sprite(s, n):
        """(side, w, h, non-opaque mask over all frames, translucent)"""
        if n in s.sp:
            return s.sp[n]
        path = f"assets/minecraft/textures/{n}.png"
        a = s.alpha(n)
        if a is None:
            r = (16, 16, 16, np.zeros((16, 16), bool), False)
        else:
            ih, iw = a.shape
            mc = s.js(path + ".mcmeta") or {}
            an = mc.get("animation")
            w, h = iw, ih
            if an is not None:
                side = min(iw, ih)
                w, h = an.get("width", iw if "height" in an else side), an.get("height", ih if "width" in an else side)
            fr = a.reshape(ih // h, h, iw // w, w).transpose(0, 2, 1, 3).reshape(-1, h, w)
            r = (max(w, h), w, h, (fr != 255).any(0), bool(((fr != 0) & (fr != 255)).any()))
        s.sp[n] = r
        return r

    def layer(s, n, force, uv):
        side, w, h, holes, tr = s.sprite(n)
        if force or tr:
            return 2
        if not holes.any():
            return 0
        rg = []
        for ax, ext in ((0, w), (1, h)):
            lo, hi = min(p[ax] for p in uv), max(p[ax] for p in uv)
            cl = lambda v: min(int(max(v, 0)), side)
            a, b = cl(np.floor(lo * F(side))), cl(np.ceil(hi * F(side)))
            rg.append(slice(0, 0) if a >= b else slice(a * ext // side, (b - 1) * ext // side + 1))
        return 1 if holes[rg[1], rg[0]].any() else 0


def bake(lib, name, rot, lock):
    keep = name == "\0flat"
    el, ao, look = lib.resolve(name)
    m, uvm = ORI[rot]
    out = []
    for e in el:
        fr, to = [F(v) for v in e["from"]], [F(v) for v in e["to"]]
        flat = [fr[i] == to[i] for i in range(3)]
        org = mat = None
        if "rotation" in e:
            org, mat = rotation(e["rotation"])
        for d in range(6):
            f = e["faces"].get(D[d])
            if f is None or not keep and any(flat[i] for i in ((0, 2), (0, 1), (1, 2))[d // 2]):
                continue
            p = [[c / F(16) for c in v] for v in corners(fr, to, d)]
            if org:
                for v in p:
                    q = [v[i] - org[i] for i in range(3)]
                    if mat:
                        q = [r[0] * q[0] + (r[1] * q[1] + (r[2] * q[2] + ZERO)) for r in mat]
                    v[:] = [q[i] + org[i] for i in range(3)]
            if not m.i:
                p = [[c + H for c in m.pos([c - H for c in v])] for v in p]
            S = F(16)
            b = [F(v) for v in f["uv"]] if "uv" in f else [
                [fr[0], S - to[2], to[0], S - fr[2]], [fr[0], fr[2], to[0], to[2]],
                [S - to[0], S - to[1], S - fr[0], S - fr[1]], [fr[0], S - to[1], to[0], S - fr[1]],
                [fr[2], S - to[1], to[2], S - fr[1]], [S - to[2], S - to[1], S - fr[2], S - fr[1]]][d]
            uv = []
            for i in range(4):
                c = (i + f.get("rotation", 0) % 360 // 90) % 4
                t = [b[0 if c < 2 else 2] / S, b[1 if c in (0, 3) else 3] / S]
                if lock and not all(uvm[d].r[i][j] == I34[i][j] for i in range(3) for j in range(4)):
                    r = uvm[d].pos([t[0] - H, t[1] - H, ZERO])
                    t = [r[0] + H, r[1] + H]
                uv.append([ZERO + v for v in t])
            n = facing(p)
            if not org and n is not None:
                want = corners([min(v[i] for v in p) for i in range(3)], [max(v[i] for v in p) for i in range(3)], n)
                for i in range(4):
                    j = next(j for j in range(i, 4) if p[j] == want[i])
                    p[i], p[j] = p[j], p[i]
                    uv[i], uv[j] = uv[j], uv[i]
            n = 1 if n is None else n
            cull = f.get("cullface")
            cull = nearest(m.pos([F(v) for v in VEC[D.index(cull)]])) if cull in D else 255
            sp, force = look(f["texture"])
            sh = e.get("shade_direction_override")
            lo = [min(v[i] for v in p) for i in range(3)]
            hi = [max(v[i] for v in p) for i in range(3)]
            ax = (1, 2, 0)[n // 2]
            o1, o2 = [i for i in range(3) if i != ax]
            part = lo[o1] >= F(1e-4) or lo[o2] >= F(1e-4) or hi[o1] <= F(0.9999) or hi[o2] <= F(0.9999)
            fl = lo[ax] == hi[ax]
            edge = fl and (hi[ax] > F(0.9999) if n & 1 else lo[ax] < F(1e-4))
            out.append((p, uv, cull, n, f.get("tintindex", -1), n if sh is None else D.index(sh),
                        min(max(f["light_emission"], 0), 15) if "light_emission" in f else e.get("light_emission", 0),
                        lib.layer(sp, force, uv), int(part), int(edge) | int(fl) << 1, sp))
    return out


# ---- data pack (src/inc/parity.inc)
class Pack:
    def __init__(s, path):
        d = open(path, "rb").read()
        sec = [struct.unpack_from("<QQ", d, 16 + 16 * i) for i in range(32)]
        get = lambda i: d[sec[i][0]:sec[i][0] + sec[i][1]]
        st = get(0)
        txt = lambda o: st[o:st.index(b"\0", o)].decode()
        pv = np.frombuffer(get(4), "<u4")
        props, pd = [], get(3)
        for o in range(0, len(pd), 16):
            n, k, sr, v0 = struct.unpack_from("<IHHI", pd, o)
            props.append((txt(n), sr, [txt(int(x)) for x in pv[v0:v0 + k]]))
        s.blocks, bd = [], get(2)
        for o in range(0, len(bd), 64):
            n, first, cnt, _, p0, np_ = struct.unpack_from("<IIIIIH", bd, o)
            s.blocks.append((strip(txt(n)), first, cnt, props[p0:p0 + np_]))
        sd = get(1)
        it = get(7)
        s.items = [strip(txt(struct.unpack_from("<I", it, o)[0])) for o in range(0, len(it), 64)]
        s.flags = [struct.unpack_from("<I", sd, o + 4)[0] for o in range(0, len(sd), 48)]
        s.render = [sd[o + 38] for o in range(0, len(sd), 48)]


def value(v):
    return v if isinstance(v, str) else json.dumps(v)


def cond(w, props, st):
    if len(w) == 1:
        k, v = next(iter(w.items()))
        if k in ("OR", "AND") and isinstance(v, list):
            return (any if k == "OR" else all)([cond(c, props, st) for c in v])
    ok = True
    for k, v in w.items():
        assert k in props, (k, props)
        hit = False
        for t in value(v).split("|"):
            neg = t.startswith("!")
            t = t[neg:]
            assert t in props[k]
            hit |= (st[k] == t) != neg
        ok &= hit
    return ok


def turns(v):
    return tuple(v.get(k, 0) % 360 // 90 for k in "xyz")


def choices(c):
    lst = c if isinstance(c, list) else [c]
    ends, t = [], 0
    for v in lst:
        t += v.get("weight", 1)
        x, y, z = turns(v)
        ends.append((t, strip(v["model"]), x * 16 + y * 4 + z, int(v.get("uvlock", False))))
    return isinstance(c, list), t, ends


NONE = (False, 1, [(1, "builtin/missing", 0, 0)])


def bind(lib, name, props, count):
    """per state: ('v', choice) or ('m', [choices], first choice)"""
    j = lib.js(f"assets/minecraft/blockstates/{name}.json")
    out = [None] * count
    states = []
    for i in range(count):
        states.append({n: vals[i // sr % len(vals)] for n, sr, vals in props})
    pv = {n: vals for n, _, vals in props}
    for key, c in (j or {}).get("variants", {}).items():
        want = dict(kv.split("=") for kv in key.split(",") if kv)
        if any(k not in pv or v not in pv[k] for k, v in want.items()):
            continue
        for i, s in enumerate(states):
            if all(s[k] == v for k, v in want.items()):
                old, out[i] = out[i], ("v", choices(c))
                if old:
                    break
    mp = (j or {}).get("multipart")
    if mp:
        parts = [(p.get("when"), choices(p["apply"])) for p in mp]
        for i, s in enumerate(states):
            if out[i] is None:
                out[i] = ("m", [c for w, c in parts if w is None or cond(w, pv, s)], parts[0][1])
    return [o or ("v", NONE) for o in out]


# ---- java.util.Random and Mth.getSeed
M48 = (1 << 48) - 1
sgn = lambda v, b: (v & ((1 << b) - 1)) - ((v & (1 << (b - 1))) << 1)


class Rnd:
    def __init__(s, seed):
        s.s = (seed ^ 0x5DEECE66D) & M48

    def bits(s, n):
        s.s = (s.s * 0x5DEECE66D + 11) & M48
        return sgn(s.s >> (48 - n), 32)

    def below(s, b):
        if b & (b - 1) == 0:
            return b * s.bits(31) >> 31
        while True:
            u = s.bits(31)
            if u - u % b + b - 1 < 1 << 31:
                return u % b

    def long(s):
        return sgn((s.bits(32) << 32) + s.bits(32), 64)


def seed(x, y, z):
    m = sgn(x * 3129871, 32) ^ sgn(z * 116129781, 64) ^ y
    return sgn(m * m * 42317861 + m * 11, 64) >> 16


def pick(c, r):
    w, total, e = c
    if not w:
        return e[0]
    i = r.below(total)
    return next(v for v in e if v[0] > i)


POS = [(0, 0, 0), (1, 64, 1), (-1, -60, 5), (123, 70, -456), (-30000000, 319, 29999999)]


def offset(name, flags, x, z):
    if not flags & 16384:
        return 0, 0, 0
    h = 0.125 if name in ("pointed_dripstone", "sulfur_spike", "icicle") else 0.25
    v = {"small_dripleaf": 0.1, "short_grass": 0.2, "fern": 0.2, "short_dry_grass": 0.2, "tall_dry_grass": 0.2}.get(name, 0)
    s = seed(x, 0, z)
    n = [float(F(s >> k & 15) / F(15)) for k in (0, 4, 8)]
    v = [min(max((n[0] - 0.5) * 0.5, -h), h), (n[1] - 1) * float(F(v)), min(max((n[2] - 0.5) * 0.5, -h), h)]
    return tuple(int(math.copysign(math.floor(abs(a * 256) + 0.5), a)) for a in v)


def fnv(b):
    h = 0xCBF29CE484222325
    for c in b:
        h = (h ^ c) * 0x100000001B3 & (1 << 64) - 1
    return h


RGB_FOLIAGE = ("oak_leaves", "jungle_leaves", "acacia_leaves", "dark_oak_leaves", "mangrove_leaves", "vine")


def tint(name, st, i):
    """TINT_* of tint index i (mesher.rs tint table), numbers as in docs/PARITY-model.md"""
    if name in ("pink_petals", "wildflowers"):
        return 1 if i == 1 else 0
    if i != 0:
        return 0
    if name in ("large_fern", "tall_grass", "fern", "short_grass", "potted_fern", "bush", "grass_block", "sugar_cane"):
        return 1
    if name in RGB_FOLIAGE:
        return 2
    if name == "redstone_wire":
        return 16 + int(st["power"])
    if name in ("melon_stem", "pumpkin_stem"):
        return 32 + int(st["age"])
    return {"water_cauldron": 3, "birch_leaves": 4, "spruce_leaves": 5, "leaf_litter": 6, "attached_melon_stem": 7,
            "attached_pumpkin_stem": 7, "lily_pad": 8}.get(name, 0)


def fixed(v, k, lo, hi):
    a = float(F(v) * F(k))
    return min(max(int(math.copysign(math.floor(abs(a) + 0.5), a)), lo), hi)


def mesh_bytes(quads, name, st):
    """what the mesher's record must say: BQ_POS, BQ_UV, face, cull, layer, tint, emission, shade direction"""
    out = b""
    for p, uv, cull, face, ti, shade, emit, layer, _, _, _ in quads:
        out += struct.pack("<12h", *[fixed(c, 256, -32768, 32767) for v in p for c in v])
        out += bytes(fixed(c, 128, 0, 255) for v in uv for c in v)
        out += bytes([face, cull, layer, tint(name, st, ti), emit, shade])
    return out


# ---- items (item_model.rs, item_bake.rs, math.rs)
CTX = ["thirdperson_lefthand", "thirdperson_righthand", "firstperson_lefthand", "firstperson_righthand", "head", "gui",
       "ground", "fixed", "on_shelf"]


def ident4():
    return [[ONE if i == j else ZERO for i in range(4)] for j in range(4)]


def mul(m, r):
    out = []
    for c in range(4):
        col = []
        for k in range(3):
            t = m[2][k] * r[c][2]
            if c == 3:
                t = t + m[3][k]
            col.append(m[0][k] * r[c][0] + (m[1][k] * r[c][1] + t))
        out.append(col + [r[c][3]])
    return out


def quat(q):
    x, y, z, w = q
    w2, x2, y2, z2 = w * w, x * x, y * y, z * z
    t = lambda p: p + p
    zw, xy, xz, yw, yz, xw = t(z * w), t(x * y), t(x * z), t(y * w), t(y * z), t(x * w)
    return [[w2 + x2 - z2 - y2, xy + zw, xz - yw], [-zw + xy, y2 - z2 + w2 - x2, yz + xw],
            [yw + xz, yz - xw, z2 - y2 - x2 + w2]]


def transform(v):
    m = ident4()
    m[3][:3] = [F(c) for c in v["translation"]]

    def norm(q):
        x, y, z, w = [F(c) for c in q]
        k = ONE / np.sqrt(x * x + (y * y + (z * z + w * w)))
        return x * k, y * k, z * k, w * k
    a = quat(norm(v["left_rotation"]))
    a = [[c * F(s) for c in col] for col, s in zip(a, v["scale"])]
    b = quat(norm(v["right_rotation"]))
    for c in range(3):
        m[c][:3] = [a[0][k] * b[c][0] + a[1][k] * b[c][1] + a[2][k] * b[c][2] for k in range(3)]
    return m


def display_matrix(t, left):
    mid = ident4()
    mid[3][:3] = [F(-0.5)] * 3
    if t is None:
        return mid
    rot = [F(v) for v in t.get("rotation", (0, 0, 0))]
    tr = [min(max(F(v) * F(0.0625), F(-5)), F(5)) for v in t.get("translation", (0, 0, 0))]
    sc = [min(max(F(v), F(-4)), F(4)) for v in t.get("scale", (1, 1, 1))]
    if left:
        tr[0], rot[1], rot[2] = -tr[0], -rot[1], -rot[2]
    rad = PI / F(180)
    (sx, cx), (sy, cy), (sz, cz) = [sin_cos(a * rad * H) for a in rot]
    a, b, c, d = cy * cz, sy * sz, sy * cz, cy * sz
    r = quat((sx * a + cx * b, cx * c - sx * d, cx * d + sx * c, cx * a - sx * b))
    m = ident4()
    for i in range(3):
        m[i][:3] = [v * sc[i] for v in r[i]]
    m[3][:3] = tr
    return mul(m, mid)


def flat_face(lib, fr, to, uv, d, sp, force, layer):
    f = {"texture": "#x", "uv": uv, "tintindex": layer}
    lib.r["\0flat"] = ([{"from": fr, "to": to, "faces": {D[d]: f}}], True, lambda _: (sp, force))
    # an extruded side is flat on one axis: keep it, bake_flat_face has no such rule
    return bake(lib, "\0flat", 0, 0)[0]


def extrude(lib, sp, force, layer):
    a = lib.alpha(sp)
    if a is None:
        w = h = 16
        frames = [np.zeros((16, 16), bool)]
    else:
        _, w, h, _, _ = lib.sprite(sp)
        frames = list(a.reshape(a.shape[0] // h, h, a.shape[1] // w, w).transpose(0, 2, 1, 3).reshape(-1, h, w) == 0)
    out = [flat_face(lib, [0, 0, 7.51], [16, 16, 8.49], [0, 0, 16, 16], 3, sp, force, layer),
           flat_face(lib, [0, 0, 7.51], [16, 16, 8.49], [16, 0, 0, 16], 2, sp, force, layer)]
    runs = set()
    for hole in frames:
        pad = np.pad(hole, 1, constant_values=True)
        for side, nb in enumerate((pad[:-2, 1:-1], pad[2:, 1:-1], pad[1:-1, :-2], pad[1:-1, 2:])):
            edge = ~hole & nb
            if side > 1:
                edge = edge.T
            for line, row in enumerate(edge):
                i = 0
                while i < len(row):
                    if row[i]:
                        j = i
                        while j + 1 < len(row) and row[j + 1]:
                            j += 1
                        runs.add((side, i, line, j, line) if side < 2 else (side, line, i, line, j))
                        i = j
                    i += 1
    xs, ys = F(16) / F(w), F(16) / F(h)
    off = F(0.001) * F(layer)
    c, z0, z1 = F(0.01), F(7.5) - off, F(8.5) + off
    for side, *r in sorted(runs):
        sx, sy, ex, ey = [F(v) for v in r]
        u0, u1, v0, v1 = sx + c, ex + ONE - c, sy + c, ey + ONE - c
        if side > 1:
            v0, v1 = v1, v0
        if side == 0:
            ex += ONE
        elif side == 1:
            ex, sy, ey = ex + ONE, sy + ONE, ey + ONE
        elif side == 2:
            ey += ONE
        else:
            sx, ex, ey = sx + ONE, ex + ONE, ey + ONE
        kx, ky = [(0, 1), (0, -1), (1, 0), (-1, 0)][side]
        sx, ex = sx * xs - F(kx) * off, ex * xs - F(kx) * off
        sy, ey = F(16) - (sy * ys - F(ky) * off), F(16) - (ey * ys - F(ky) * off)
        fr, to = [((sx, sy), (ex, sy)), ((sx, ey), (ex, ey)), ((sx, sy), (sx, ey)), ((ex, sy), (ex, ey))][side]
        out.append(flat_face(lib, [*fr, z0], [*to, z1], [u0 * xs, v0 * ys, u1 * xs, v1 * ys], (1, 0, 5, 4)[side], sp, force,
                             layer))
    return out


class Items:
    def __init__(s, lib):
        s.lib, s.m = lib, {}
        im = Image.open(io.BytesIO(lib.z.read("assets/minecraft/textures/colormap/grass.png"))).convert("RGB")
        s.grass = [tuple(int(c) for c in p) for p in np.array(im).reshape(-1, 3)]

    def model(s, n):
        """(quads, side lit, particle, transforms, flat layers)"""
        n = strip(n)
        if n in s.m:
            return s.m[n]
        lib = s.lib
        chain, cur, gen, seen = [], n, False, False
        while cur is not None:
            m = lib.raw(cur)
            chain.append(m)
            if cur == "builtin/generated" and not seen:
                gen = True
            seen |= "elements" in m
            cur = strip(m["parent"]) if m.get("parent") else None
        look = lib.resolve(n)[2]
        slots = set().union(*(m.get("textures", {}) for m in chain))
        flat = 0
        if gen:
            q = []
            while flat < 5 and f"layer{flat}" in slots:
                sp, force = look(f"layer{flat}")
                q += extrude(lib, sp, force, flat)
                flat += 1
        else:
            b = bake(lib, n, 0, 0)
            q = [x for c in (255, 2, 3, 5, 4, 1, 0) for x in b if x[2] == c]
        tr = []
        for i, c in enumerate(CTX):
            t = None
            for m in chain:
                d = m.get("display", {})
                k = c if c in d else CTX[i + 1] if i in (0, 2) and CTX[i + 1] in d else None
                if k:
                    t = d[k]
                    break
            tr.append(display_matrix(t, i in (0, 2)))
        tr.append(display_matrix(None, False))
        light = next((m["gui_light"] for m in chain if "gui_light" in m), "side") == "side"
        s.m[n] = (q, light, look("particle")[0], tr, flat)
        return s.m[n]

    def tint(s, t, q):
        k = strip(t["type"])
        col = lambda v: v if isinstance(v, int) else functools.reduce(
            lambda a, c: a << 8 | (math.floor(F(c) * F(255)) & 255), v, 255)
        if k == "constant":
            return col(t["value"]) | 0xFF000000
        if k == "grass":
            a, b = float(F(t["temperature"])), float(F(t["downfall"]))
            i = int((1 - b * a) * 255) << 8 | int((1 - a) * 255)
            p = s.grass[i]
            return 0xFF000000 | p[0] << 16 | p[1] << 8 | p[2]
        if k in ("dye", "firework", "potion") and q.get("color"):
            return q["color"] | 0xFF000000
        v = col(t["default"])
        return v if k in ("dye", "firework") else v | 0xFF000000

    def eval(s, n, par, q, disp, out, names):
        k = strip(n["type"])
        if "transformation" in n:
            par = mul(par, transform(n["transformation"]))
        go = lambda m: s.eval(m, par, q, disp, out, names) if m else out.append((1, "builtin/missing", par, [], ""))
        if k == "model":
            out.append((0, n["model"], par, [s.tint(t, q) for t in n.get("tints", [])], ""))
        elif k == "composite":
            for m in n["models"]:
                go(m)
        elif k == "condition":
            p = strip(n["property"])
            if p == "bundle/has_selected_item":
                v = "selitem" in q
            else:
                v = p in q.get("flags", ())
            go(n["on_true"] if v else n["on_false"])
        elif k == "select":
            p = strip(n["property"])
            v = {"display_context": CTX[disp] if disp < 9 else "none", "trim_material": q.get("trim"),
                 "block_state": q.get("bstate"), "local_time": q.get("date"), "context_dimension": q.get("dim"),
                 "charge_type": q.get("charge", "none")}[p]
            for c in n["cases"]:
                w = c["when"] if isinstance(c["when"], list) else [c["when"]]
                if v is not None and any(strip(x) == strip(v) for x in w):
                    return go(c["model"])
            go(n.get("fallback"))
        elif k == "range_dispatch":
            p = strip(n["property"])
            v = F(q.get(p, 0))
            if p == "use_cycle":
                v = F(math.fmod(v, F(n.get("period", 1))))
            if p == "use_duration" and n.get("remaining"):
                v = F(q.get("use_cycle", 0))
            v = v * F(n.get("scale", 1))
            best = n.get("fallback")
            for e in sorted(n["entries"], key=lambda e: e["threshold"]):
                if F(e["threshold"]) > v:
                    break
                best = e["model"]
            go(best)
        elif k == "special":
            out.append((2, n["base"], par, [], strip(n["model"]["type"])))
        elif k == "bundle/selected_item":
            if "selitem" in q:
                s.item(q["selitem"], disp, {}, out, names)
        else:
            assert k == "empty", k

    def item(s, name, disp, q, out, names):
        j = s.lib.js(f"assets/minecraft/items/{name}.json")
        if name == "air":
            return
        if j is None:
            out.append((1, "builtin/missing", ident4(), [], ""))
        else:
            s.eval(j["model"], ident4(), q, disp, out, names)


# what t_model.s asks, in its order (t_iq there)
ASK = [({}, (0, 3, 5, 6, 9)),
       ({"flags": ("using_item",), "crossbow/pull": 0.6, "use_duration": 18, "use_cycle": 7, "dim": "overworld"}, (5, 2)),
       ({"flags": ("broken", "fishing_rod/cast", "has_component"), "charge": "arrow", "trim": "minecraft:gold", "color": 0x3366CC,
         "compass": 0.3, "time": 0.4, "dim": "the_nether"}, (5, 1)),
       ({"charge": "rocket", "trim": "amethyst", "date": "12-25", "bstate": "3", "selitem": "apple", "compass": 0.99,
         "time": 0.99, "dim": "the_end", "use_cycle": 3}, (5, 8))]


def items(lib, names):
    it, rec, n = Items(lib), bytearray(), 0
    hashes = {}
    for qi, (q, disps) in enumerate(ASK):
        for i, name in enumerate(names):
            for disp in disps:
                out = []
                it.item(name, disp, q, out, names)
                if not out:
                    rec += struct.pack("<6I", i, disp, 0, 0, 0, 0) + bytes(116) + struct.pack("<I", qi) + bytes(32)
                for li, (kind, mod, par, tints, sp) in enumerate(out):
                    quads, light, part, tr, flat = it.model(mod)
                    if strip(mod) not in hashes:
                        raw = lambda qs: b"".join(np.array(x[0], "<f4").tobytes() + np.array(x[1], "<f4").tobytes() for x in qs)
                        two = quads
                        # tools/oracle2 models.rs: without the sides when all lies in the middle sixteenth. The
                        # sides of a second sprite layer stick out by 0.001 (side_faces), so those count in full.
                        if all(F(7.5 / 16) <= v[2] <= F(8.5 / 16) for x in quads for v in x[0]):
                            two = [x for x in quads if x[3] in (2, 3)]
                        full = raw(quads) + b"".join(bytes([x[2], x[3], x[4] & 255, x[5], x[7]]) + x[-1].encode() for x in quads)
                        hashes[strip(mod)] = fnv(raw(two)), fnv(full)
                    h, full = hashes[strip(mod)] if kind < 2 else (0, 0)
                    t = [v & 0xFFFFFFFF for v in (tints + [0xFFFFFFFF] * 8)[:8]]
                    rec += struct.pack("<6I", i, disp, li, len(out), kind, len(quads) if kind < 2 else 0)
                    rec += np.array(mul(tr[disp], par), "<f4").tobytes() + struct.pack("<8I", *t)
                    rec += struct.pack("<IQQIII", light, h, full, qi, fnv(part.encode()) & 0xFFFFFFFF, fnv(sp.encode()) & 0xFFFFFFFF)
                    rec += bytes(24)
                    n += 1
    return rec, n


TICKS = [0, 1, 2, 3, 5, 7, 40, 41, 100, 333, 1000, 24000]


def tiles(lib, out):
    """ref_tile.bin: name[80], u64 image hash, u32 flags, mip rule, f32 bias, u16 w, h; ref_anim.bin: per tick u64
    updates, u64 sum of hash(name, image)"""
    src = lambda a: lib.js(f"assets/minecraft/atlases/{a}.json")["sources"]
    names, pal = set(), {}
    for a in ("blocks", "items"):
        for q in src(a):
            t = strip(q["type"])
            if t == "directory":
                pre = f"assets/minecraft/textures/{q['source']}/"
                names |= {q["prefix"] + n[len(pre):-4] for n in lib.names if n.startswith(pre) and n.endswith(".png")}
            elif t == "single":
                names.add(strip(q.get("sprite", q["resource"])))
            else:
                assert t == "paletted_permutations"
                rgb = lambda n: np.array(Image.open(io.BytesIO(lib.z.read(
                    f"assets/minecraft/textures/{n}.png"))).convert("RGBA"))
                key = [tuple(int(c) for c in px) for px in rgb("palettes/" + strip(q["palette_key"])).reshape(-1, 4)]
                for tex in q["textures"]:
                    base = rgb(strip(tex))
                    for perm, pn in q["permutations"].items():
                        to = [tuple(int(c) for c in px) for px in rgb("palettes/" + strip(pn)).reshape(-1, 4)]
                        look = {k[:3]: v for k, v in zip(key, to) if k[3]}
                        img = base.copy()
                        for y, x in np.ndindex(*base.shape[:2]):
                            px = tuple(int(c) for c in base[y, x])
                            v = look.get(px[:3]) if px[3] else None
                            if v:
                                img[y, x] = (*v[:3], px[3] * v[3] // 255)
                        pal[f"{strip(tex)}_{perm}"] = img
    names |= set(pal)
    rec, anims = bytearray(), []
    for n in sorted(names):
        path = f"assets/minecraft/textures/{n}.png"
        a = pal[n] if n in pal else np.array(Image.open(io.BytesIO(lib.z.read(path))).convert("RGBA"))
        mc = lib.js(path + ".mcmeta") or {}
        ih, iw = a.shape[:2]
        w, h, an = iw, ih, mc.get("animation")
        if an is not None:
            side = min(iw, ih)
            w, h = an.get("width", iw if "height" in an else side), an.get("height", ih if "width" in an else side)
        fr = a.reshape(ih // h, h, iw // w, w, 4).transpose(0, 2, 1, 3, 4).reshape(-1, h, w, 4)
        side = 16 if w == h == 16 else 64
        up = fr[:, np.arange(side) * h // side][:, :, np.arange(side) * w // side].astype(np.int64)
        seq = []
        if an is not None:
            ft = an.get("frametime", 1)
            for f in an.get("frames", range(len(fr))):
                i, t = (f["index"], f.get("time", ft)) if isinstance(f, dict) else (f, ft)
                if 0 <= i < len(fr) and t > 0:
                    seq.append((i, t))
        al = fr[..., 3]
        fl = int((al == 255).all()) | int(((al != 0) & (al != 255)).any()) << 1 | int(len(seq) > 1) << 2
        tx = mc.get("texture", {})
        mip = ["auto", "mean", "cutout", "strict_cutout", "dark_cutout"].index(tx.get("mipmap_strategy", "auto"))
        first = up[seq[0][0] if len(seq) > 1 else 0]
        rec += n.encode().ljust(80, b"\0") + struct.pack("<QIIfHH", fnv(first.astype(np.uint8).tobytes()), fl, mip,
                                                         tx.get("alpha_cutoff_bias", 0), w, h) + bytes(8)
        if len(seq) > 1:
            anims.append((n, up, seq, bool(an.get("interpolate", False))))
    res = bytearray()
    for tick in TICKS:
        cnt = tot = 0
        for n, up, seq, lerp in anims:
            t = tick % sum(d for _, d in seq)
            i = 0
            while t >= seq[i][1]:
                t -= seq[i][1]
                i += 1
            f, d = seq[i]
            if not (lerp or tick == 0 or (t == 0 and f != seq[i - 1][0])):
                continue
            nx = seq[(i + 1) % len(seq)][0]
            m = int(F(t) / F(d) * F(1000)) if lerp and nx != f else 0
            img = (up[f] * (1000 - m) + up[nx] * m + 500) // 1000 if m else up[f]
            cnt += 1
            tot += fnv(n.encode() + img.astype(np.uint8).tobytes())
        res += struct.pack("<QQ", cnt, tot & (1 << 64) - 1)
    open(f"{out}/ref_tile.bin", "wb").write(rec)
    open(f"{out}/ref_anim.bin", "wb").write(res)
    print(f"{len(names)} sprites, {len(anims)} animated")


def main(what, jar, pack, out):
    lib, pk = Lib(zipfile.ZipFile(jar)), Pack(pack)
    if what == "tiles":
        return tiles(lib, out)
    if what == "items":
        rec, n = items(lib, pk.items)
        open(f"{out}/ref_item.bin", "wb").write(rec)
        print(f"{len(pk.items)} items, {n} layers")
        return
    bakes, sel, part, mesh, memo = {}, bytearray(), bytearray(), bytearray(), {}
    get = lambda k: bakes.setdefault(k, None) or bakes.__setitem__(k, bake(lib, *k)) or bakes[k]
    for name, first, cnt, props in pk.blocks:
        for i, b in enumerate(bind(lib, name, props, cnt)):
            sid = first + i
            rb = not pk.render[sid]     # invisible or a block entity: nothing for the mesher
            st = {n: vals[i // sr % len(vals)] for n, sr, vals in props}
            for c in ([b[1]] if b[0] == "v" else b[1]):
                for v in c[2]:
                    get(v[1:])
            for pi, (x, y, z) in enumerate(POS):
                r = Rnd(seed(x, y, z))
                if b[0] == "v":
                    got = [pick(b[1], r)]
                else:
                    s2, got = r.long(), []
                    for c in b[1]:
                        got.append(pick(c, Rnd(s2)))
                if rb:
                    tk = (tint(name, st, 0), tint(name, st, 1))
                    raw = b""
                    for v in got:
                        if (v[1:], tk) not in memo:
                            memo[v[1:], tk] = mesh_bytes(get(v[1:]), name, st)
                        raw += memo[v[1:], tk]
                    mesh += struct.pack("<Q", fnv(raw))
                else:
                    mesh += struct.pack("<Q", fnv(b""))
                n = sum(len(get(v[1:])) for v in got)
                h = fnv(b"".join(v[1].encode() + bytes([v[2], v[3]]) for v in got))
                sel += struct.pack("<IIIIQhhhH", sid, pi, len(got), n, h, *offset(name, pk.flags[sid], x, z), 0)
            pn = lib.resolve((b[1] if b[0] == "v" else b[2])[2][0][1])[2]("particle")[0]
            if lib.sprite(pn) and f"assets/minecraft/textures/{pn}.png" not in lib.names:
                pn = "missingno"
            part += pn.encode().ljust(80, b"\0")
    q = bytearray()
    nq = 0
    for (n, rot, lock), quads in bakes.items():
        head = lambda i: n.encode().ljust(80, b"\0") + struct.pack("<IIII", rot, lock, i, len(quads))
        if not quads:
            q += head(0).ljust(192, b"\0")
        for i, (p, uv, *b, sp) in enumerate(quads):
            q += head(i) + np.array(p, "<f4").tobytes() + np.array(uv, "<f4").tobytes() + struct.pack("<BBbBBBBBQ", *b, fnv(sp.encode()))
            nq += 1
    for n, d in (("quads", q), ("select", sel), ("particle", part), ("mesh", mesh)):
        open(f"{out}/ref_{n}.bin", "wb").write(d)
    print(f"{len(bakes)} bakes, {nq} quads, {len(part)//80} states")


main(*sys.argv[1:])
