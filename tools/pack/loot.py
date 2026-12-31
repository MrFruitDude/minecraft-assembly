#!/usr/bin/env python3
"""Compiles vanilla's loot tables into SEC_LOOTDATA, the bytecode that src/loot.s runs.

The format is described in docs/PARITY-loot.md. Three ways in:
  compile(ctx)                 the hook of tools/pack/build.py -> (data, spans)
  compile_loot(jar_path, ids)  -> (names, data, spans); ids=None makes ids up from the names
  command line                 --list, --dump TABLE, --bundle OUT, --json FILE, --pack-ids (see --help)

Anything a table uses that the interpreter does not know raises Unsupported: a table is either compiled
completely or not at all. Nothing written by this script may leave build/, it derives from the player's jar.
"""
import argparse
import json
import os
import struct
import sys
import zipfile

MAGIC, VERSION = 0x544F4F4C, 1
HEADER_WORDS = 24
DEFAULT_JAR = os.path.expanduser(
    "~/Library/Application Support/minecraft/versions/neoforge-26.4.1.4-beta/neoforge-26.4.1.4-beta.jar")

# Opcodes. The same numbers are in src/loot.s.
N_CONST, N_UNIFORM, N_BINOMIAL, N_FCONST, N_FUNIFORM = range(5)
(C_ALL, C_ANY, C_NOT, C_SURVIVES, C_CHANCE, C_TABLE_BONUS, C_BLOCK, C_TOOL_ITEM, C_TOOL_ENCH, C_ENTITY,
 C_LOC_BLOCK, C_BIOME, C_PLAYER, C_CHANCE_ENCH, C_DAMAGE) = range(15)
P_ALL, P_TYPE, P_FLAGS, P_MAINHAND, P_VEHICLE, P_SIZE, P_COLOR, P_VARIANT = range(8)
(F_COUNT, F_DECAY, F_ORE, F_UNIFORM_BONUS, F_BINOMIAL_BONUS, F_LIMIT, F_COPY_COMP, F_COPY_STATE, F_STEW, F_COMP,
 F_ENCH_RANDOM, F_ENCH_LEVELS, F_SET_ENCH, F_DAMAGE, F_MAP, F_FILTER_MAP, F_DISCARD, F_INSTRUMENT, F_OMINOUS,
 F_ENCH_COUNT, F_SMELT) = range(21)
E_EMPTY, E_ITEM, E_TAG, E_TABLE, E_INLINE, E_DYNAMIC, E_ALT, E_SEQ, E_GROUP = range(9)

I32_MIN, I32_MAX = -(1 << 31), (1 << 31) - 1
MAX_OPTIONS = 64        # loot.s keeps enchantment candidates on the stack
MAX_CANDIDATES = 1024
COLORS = ["white", "orange", "magenta", "light_blue", "yellow", "lime", "pink", "gray", "light_gray", "cyan",
          "purple", "blue", "brown", "green", "red", "black"]
# LE_FLAGS bits
LE_LIVING, LE_FIRE, LE_BABY, LE_CAPTAIN, LE_SHEARED, LE_OPENWATER = 1, 2, 4, 8, 16, 32
VARIANTS = {
    "minecraft:chicken/variant": ["minecraft:temperate", "minecraft:warm", "minecraft:cold"],
    "minecraft:frog/variant": ["minecraft:temperate", "minecraft:warm", "minecraft:cold"],
    "minecraft:mooshroom/variant": ["red", "brown"],
}
# The entity types that carry a variant or colour; on any other the component is missing and nothing matches.
CARRIERS = {"minecraft:sheep/color": "minecraft:sheep", "minecraft:chicken/variant": "minecraft:chicken",
            "minecraft:frog/variant": "minecraft:frog", "minecraft:mooshroom/variant": "minecraft:mooshroom"}
# The instrument a goat horn has by itself: crates/horizon-items/src/items.rs instrument_id
DEFAULT_INSTRUMENT = "minecraft:ponder_goat_horn"
INSTANT = {"minecraft:saturation", "minecraft:instant_health", "minecraft:instant_damage"}


class Unsupported(Exception):
    pass


def full(name):
    return name if ":" in name else "minecraft:" + name


def fbits(v):
    return struct.unpack("<I", struct.pack("<f", v))[0]


def only(o, *allowed):
    extra = set(o) - set(allowed)
    if extra:
        raise Unsupported(f"{o.get('type', '?')}: unknown field {sorted(extra)}")


# ---------------------------------------------------------------- where the JSON comes from
class JarSource:
    """data/minecraft of a client jar."""

    def __init__(self, path):
        self.zip = zipfile.ZipFile(path)
        self.files = set(self.zip.namelist())

    def names(self, folder):
        p = f"data/minecraft/{folder}/"
        return sorted("minecraft:" + n[len(p):-5] for n in self.files if n.startswith(p) and n.endswith(".json"))

    def has(self, folder, name):
        return f"data/minecraft/{folder}/{name.split(':', 1)[1]}.json" in self.files

    def load(self, folder, name):
        return json.loads(self.zip.read(f"data/minecraft/{folder}/{name.split(':', 1)[1]}.json"))

    def raw(self, entry):
        return self.zip.read(entry) if entry in self.files else None


class CtxSource(JarSource):
    """The same, read through the pack builder's context."""

    def __init__(self, ctx):
        self.ctx = ctx
        self.files = set(ctx.names("data/minecraft/")) | set(ctx.names("net/minecraft/world/level/block/"))

    def load(self, folder, name):
        return json.loads(self.ctx.read(f"data/minecraft/{folder}/{name.split(':', 1)[1]}.json"))

    def raw(self, entry):
        try:
            return self.ctx.read(entry)
        except KeyError:
            return None


class OverlaySource(JarSource):
    """Hand-made files for tests on top of the jar: {"loot_table/test/a": {...}, "tags/item/x": {...}}. Only the
    hand-made loot tables exist; tags, enchantments and recipes the files do not have come from the jar."""

    def __init__(self, path, files):
        super().__init__(path)
        self.own = files

    def names(self, folder):
        own = ["minecraft:" + k[len(folder) + 1:] for k in self.own if k.startswith(folder + "/")]
        return sorted(own if folder == "loot_table" else set(own) | set(super().names(folder)))

    def has(self, folder, name):
        return f"{folder}/{name.split(':', 1)[1]}" in self.own or super().has(folder, name)

    def load(self, folder, name):
        key = f"{folder}/{name.split(':', 1)[1]}"
        return self.own[key] if key in self.own else super().load(folder, name)


# ---------------------------------------------------------------- ids
class MadeUpIds:
    """Ids handed out in the order names are first asked for, for use without the data pack. Item 0 is air."""

    def __init__(self, block_props=None):
        self.maps = {}
        self.block_props = block_props or {}
        self.blocks = {}
        self.next_state = 0
        self.id("item", "minecraft:air")

    def id(self, reg, name):
        m = self.maps.setdefault(reg, {})
        return m.setdefault(name, len(m))

    def block(self, name):
        """-> (block id, first state, state count, [(property, [values], stride)])"""
        if name not in self.blocks:
            props, stride, count = [], 1, 1
            for k, v in self.block_props.get(name, {}).items():
                count *= len(v)
            stride = count
            for k, v in self.block_props.get(name, {}).items():
                stride //= len(v)
                props.append((k, list(v), stride))
            self.blocks[name] = (self.id("block", name), self.next_state, count, props)
            self.next_state += count
        return self.blocks[name]


class CtxIds:
    """The pack's ids. Blocks come from core.json, whose list order is the registry order; states are numbered
    block by block with the last property changing fastest (docs/PARITY-pack.md)."""

    def __init__(self, ctx):
        self.ctx = ctx
        self.blocks, first = {}, 0
        for i, b in enumerate(ctx.export("core.json")["blocks"]):
            count = 1
            for p in b.get("props", []):
                count *= len(p["values"])
            stride, props = count, []
            for p in b.get("props", []):
                stride //= len(p["values"])
                props.append((p["name"], [str(v) for v in p["values"]], stride))
            self.blocks[b["name"]] = (i, first, count, props)
            first += count

    def block(self, name):
        return self.blocks[name]

    def id(self, reg, name):
        if reg == "item":
            return self.ctx.item(name)
        if reg == "entity_type":
            return self.ctx.ent(name)
        return self.ctx.reg({"enchantment": "minecraft:enchantment", "biome": "minecraft:worldgen/biome",
                             "damage_type": "minecraft:damage_type"}[reg], name)


def pack_ids(jar_path, export="build/pack/export"):
    """The ids of the data pack, from the pack builder's own export."""
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import build
    with open(os.path.join(export, "core.json")) as f:
        ctx = build.Ctx(json.load(f), zipfile.ZipFile(jar_path))
    return CtxIds(ctx)


def guess_block_props(src):
    """Property values for MadeUpIds: whatever block state files and the tables themselves mention."""
    found = {}

    def add(block, prop, value):
        vals = found.setdefault(block, {}).setdefault(prop, [])
        if value not in vals:
            vals.append(value)

    def walk(o):
        if isinstance(o, dict):
            if isinstance(o.get("blocks"), str) and isinstance(o.get("state"), dict):
                for k, v in o["state"].items():
                    add(full(o["blocks"]), k, v)
            if o.get("type") == "minecraft:copy_state":
                for k in o["properties"]:
                    found.setdefault(full(o["block"]), {}).setdefault(k, [])
            for v in o.values():
                walk(v)
        elif isinstance(o, list):
            for v in o:
                walk(v)
    for n in src.names("loot_table"):
        walk(src.load("loot_table", n))
    for entry in sorted(src.files):
        if entry.startswith("assets/minecraft/blockstates/") and entry.endswith(".json"):
            block = "minecraft:" + entry[len("assets/minecraft/blockstates/"):-5]
            for key in json.loads(src.raw(entry)).get("variants", {}):
                for kv in filter(None, key.split(",")):
                    add(block, *kv.split("="))
    for props in found.values():
        for v in props.values():
            v.sort()
            v += ["(other)", "(more)"][:max(0, 2 - len(v))]
    return found


# ---------------------------------------------------------------- tags, in vanilla's order
class Tags:
    """crates/horizon-world/src/tag_layers.rs: file order, first position wins, #tags expanded in place."""

    def __init__(self, src):
        self.src, self.cache = src, {}

    def members(self, reg, name):
        name = full(name.lstrip("#"))
        if (reg, name) not in self.cache:
            self.cache[reg, name] = []      # a cycle adds nothing
            out, spec = {}, self.src.load("tags/" + reg, name)
            for e in spec.get("values", []):
                v = e if isinstance(e, str) else e["id"]
                if v.startswith("#"):
                    out.update(dict.fromkeys(self.members(reg, v)))
                else:
                    out[full(v)] = None
            for e in spec.get("remove", []):
                v = e if isinstance(e, str) else e["id"]
                for m in self.members(reg, v) if v.startswith("#") else [full(v)]:
                    out.pop(m, None)
            self.cache[reg, name] = list(out)
        return self.cache[reg, name]

    def holders(self, reg, spec):
        """A holder set: an id, a #tag, or a list of ids."""
        if isinstance(spec, str):
            return self.members(reg, spec) if spec.startswith("#") else [full(spec)]
        out = {}
        for s in spec:
            out.update(dict.fromkeys(self.holders(reg, s)))
        return list(out)


# ---------------------------------------------------------------- NBT payloads of constant components
def nbt_str(s):
    b = s.encode("utf-8")
    return struct.pack(">H", len(b)) + b


def nbt_payload(v):
    """JSON value -> (tag type, payload), the types crates/horizon-core/src/json_nbt.rs picks."""
    if isinstance(v, bool):
        return 1, struct.pack(">b", v)
    if isinstance(v, int) and I32_MIN <= v <= I32_MAX:
        return 3, struct.pack(">i", v)
    if isinstance(v, str):
        return 8, nbt_str(v)
    if isinstance(v, dict):
        out = b""
        for k in sorted(v, key=lambda s: s.encode()):
            t, p = nbt_payload(v[k])
            out += bytes([t]) + nbt_str(k) + p
        return 10, out + b"\0"
    raise Unsupported(f"component value {v!r}")


# ---------------------------------------------------------------- block experience, from the class files
class ClassFile:
    """Just enough of a .class reader to see which block class a field of Blocks is built with."""
    LEN = {}
    for _r, _n in (((0x10, 0x10), 2), ((0x11, 0x11), 3), ((0x12, 0x12), 2), ((0x13, 0x14), 3), ((0x15, 0x19), 2),
                   ((0x36, 0x3a), 2), ((0x84, 0x84), 3), ((0x99, 0xa8), 3), ((0xa9, 0xa9), 2), ((0xb2, 0xb8), 3),
                   ((0xb9, 0xba), 5), ((0xbb, 0xbb), 3), ((0xbc, 0xbc), 2), ((0xbd, 0xbd), 3), ((0xc0, 0xc1), 3),
                   ((0xc5, 0xc5), 4), ((0xc6, 0xc7), 3), ((0xc8, 0xc9), 5)):
        for _o in range(_r[0], _r[1] + 1):
            LEN[_o] = _n

    def __init__(self, data):
        self.d, self.cp, p = data, [None], 10
        n = struct.unpack_from(">H", data, 8)[0]
        while len(self.cp) < n:
            t = data[p]
            if t == 1:
                ln = struct.unpack_from(">H", data, p + 1)[0]
                self.cp.append((t, data[p + 3:p + 3 + ln].decode("utf-8", "replace")))
                p += 3 + ln
            elif t in (3, 4):
                self.cp.append((t, struct.unpack_from(">i", data, p + 1)[0]))
                p += 5
            elif t in (5, 6):
                self.cp += [(t, None), None]
                p += 9
            elif t in (7, 8, 16, 19, 20):
                self.cp.append((t, struct.unpack_from(">H", data, p + 1)[0]))
                p += 3
            elif t == 15:
                self.cp.append((t, data[p + 1], struct.unpack_from(">H", data, p + 2)[0]))
                p += 4
            else:
                self.cp.append((t, *struct.unpack_from(">HH", data, p + 1)))
                p += 5
        self.super = self.cls(struct.unpack_from(">H", data, p + 4)[0])
        p += 8 + 2 * struct.unpack_from(">H", data, p + 6)[0]
        self.fields, p = self.members(p)
        self.methods, p = self.members(p)
        self.boot = []
        for name, off, _ in self.attrs(p)[0]:
            if name == "BootstrapMethods":
                q = off + 2
                for _ in range(struct.unpack_from(">H", data, off)[0]):
                    k = struct.unpack_from(">H", data, q + 2)[0]
                    self.boot.append(struct.unpack_from(f">{k}H", data, q + 4))
                    q += 4 + 2 * k

    def cls(self, i):
        return self.cp[self.cp[i][1]][1] if i else None

    def ref(self, i):
        """-> (class, name, descriptor) of a field or method reference"""
        _, c, nt = self.cp[i]
        return self.cls(c), self.cp[self.cp[nt][1]][1], self.cp[self.cp[nt][2]][1]

    def attrs(self, p):
        out, n = [], struct.unpack_from(">H", self.d, p)[0]
        p += 2
        for _ in range(n):
            name, ln = struct.unpack_from(">HI", self.d, p)
            out.append((self.cp[name][1], p + 6, ln))
            p += 6 + ln
        return out, p

    def members(self, p):
        out, n = {}, struct.unpack_from(">H", self.d, p)[0]
        p += 2
        for _ in range(n):
            _, name, desc = struct.unpack_from(">HHH", self.d, p)
            at, p = self.attrs(p + 6)
            code = next((o for a, o, _ in at if a == "Code"), None)
            out[self.cp[name][1], self.cp[desc][1]] = code
        return out, p

    def ops(self, code):
        """(opcode, operand offset) of every instruction"""
        n = struct.unpack_from(">I", self.d, code + 4)[0]
        base = p = code + 8
        while p < base + n:
            op = self.d[p]
            yield op, p + 1
            if op in (0xaa, 0xab):
                q = p + 1 + (-(p + 1 - base) % 4)
                a, b = struct.unpack_from(">ii", self.d, q + 4)
                p = q + 12 + 4 * (b - a + 1) if op == 0xaa else q + 8 + 8 * a
            elif op == 0xc4:
                p += 6 if self.d[p + 1] == 0x84 else 4
            else:
                p += self.LEN.get(op, 1)

    def scan(self, code):
        """Block classes constructed in a method and the int providers it makes."""
        ints, made, ranges = [], [], []
        for op, a in self.ops(code):
            if 0x02 <= op <= 0x08:
                ints.append(op - 3)
            elif op == 0x10:
                ints.append(struct.unpack_from(">b", self.d, a)[0])
            elif op == 0x11:
                ints.append(struct.unpack_from(">h", self.d, a)[0])
            elif op == 0xbb:
                made.append(self.cls(struct.unpack_from(">H", self.d, a)[0]))
            elif op == 0xb8:
                c, m, _ = self.ref(struct.unpack_from(">H", self.d, a)[0])
                if c.endswith("/UniformInt") and m == "of":
                    ranges.append((ints[-2], ints[-1]))
                elif c.endswith("/ConstantInt") and m == "of":
                    ranges.append((ints[-1], ints[-1]))
        return made, ranges


BLOCK_PKG = "net/minecraft/world/level/block/"


def block_experience(src):
    """{block id: (kind, min, max)}: kind 0 draws min + bound(max - min + 1), 1 is constant, 2 is the spawner.
    The rules are BreakExperience::from_behaviour (crates/horizon-world/src/level/removal.rs); the ranges are
    the constants the player's own Blocks class passes to its blocks."""
    data = src.raw(BLOCK_PKG + "Blocks.class")
    if data is None:
        return {}
    blocks, cache, out = ClassFile(data), {}, {}

    def load(name):
        if name not in cache:
            raw = src.raw(name + ".class") if name and name.startswith(BLOCK_PKG) else None
            cache[name] = ClassFile(raw) if raw else None
        return cache[name]

    def chain(name):
        while load(name):
            yield name[len(BLOCK_PKG):], load(name)
            name = load(name).super

    pending = []
    init = blocks.methods["<clinit>", "()V"]
    for op, a in blocks.ops(init):
        idx = struct.unpack_from(">H", blocks.d, a)[0] if op in (0xba, 0xb3) else 0
        if op == 0xba:
            for arg in blocks.boot[blocks.cp[idx][1]]:
                if blocks.cp[arg][0] == 15:
                    kind, ref = blocks.cp[arg][1:]
                    c, m, d = blocks.ref(ref)
                    if kind == 8:
                        pending.append(([c], []))
                    elif (m, d) in blocks.methods and c == BLOCK_PKG + "Blocks":
                        pending.append(blocks.scan(blocks.methods[m, d]))
        elif op == 0xb3:
            name = "minecraft:" + blocks.ref(idx)[1].lower()
            for made, ranges in pending:
                made = [m for m in made if m.startswith(BLOCK_PKG) and load(m)
                        and any(c == "Block" for c, _ in chain(m))]
                if not made:
                    continue
                links = list(chain(made[0]))
                classes = [c for c, _ in links]
                if "SpawnerBlock" in classes:
                    out[name] = (2, 15, 43)
                elif "RedStoneOreBlock" in classes:
                    out[name] = (0, 1, 5)
                elif "SculkSensorBlock" in classes or "SculkShriekerBlock" in classes:
                    out[name] = (1, 5, 5)
                else:
                    own = []        # ranges a constructor on the way up passes on or sets itself
                    for _, cf in links:
                        own += [r for k, c in cf.methods.items() if k[0] == "<init>" and c for r in cf.scan(c)[1]]
                        if any(f[0] == "xpRange" for f in cf.fields):
                            got = ranges or own
                            if not got:
                                raise Unsupported(f"{name}: experience range not found")
                            lo, hi = got[0]
                            if hi > 0:
                                out[name] = (0 if hi > lo else 1, lo, hi)
                            break
                break
            pending = []
    return out


# ---------------------------------------------------------------- the compiler
class Compiler:
    def __init__(self, src, ids, table_names):
        self.src, self.ids, self.tags = src, ids, Tags(src)
        self.words = [0] * HEADER_WORDS
        self.cons = {}
        self.strings, self.string_at = bytearray(b"\0"), {b"\0": 0}
        self.tables = {n: i for i, n in enumerate(table_names)}
        self.enchantments = {}
        self.max_candidates = 1

    # ---- output
    def node(self, *words, share=True):
        w = tuple(x & 0xFFFFFFFF for x in words)
        if share and w in self.cons:
            return self.cons[w]
        at = len(self.words)
        self.words += w
        if share:
            self.cons[w] = at
        return at

    def list(self, items):
        items = list(items)
        return self.node(len(items), *items)

    def blob(self, b):
        if b not in self.string_at:
            self.string_at[b] = len(self.strings)
            self.strings += b
        return self.string_at[b]

    def text(self, s):
        return self.blob(s.encode("utf-8") + b"\0")

    def idlist(self, reg, spec, tag_reg=None):
        return self.list(self.ids.id(reg, n) for n in self.tags.holders(tag_reg or reg, spec))

    def ench(self, name):
        return self.ids.id("enchantment", full(name))

    # ---- number providers. Int and float context are different draws (nextInt against nextFloat).
    @staticmethod
    def whole(v):
        if isinstance(v, bool) or not isinstance(v, (int, float)) or v != int(v):
            raise Unsupported(f"int provider {v!r}")
        return int(v)

    def int_number(self, v):
        if not isinstance(v, dict):
            return self.node(N_CONST, self.whole(v), 0)
        t = full(v["type"])
        if t == "minecraft:constant":
            return self.node(N_CONST, self.whole(v["value"]), 0)
        if t == "minecraft:uniform":
            only(v, "type", "min", "max")
            return self.node(N_UNIFORM, self.whole(v["min"]), self.whole(v["max"]))
        if t == "minecraft:binomial":
            only(v, "type", "n", "p")
            return self.node(N_BINOMIAL, self.whole(v["n"]), fbits(v["p"]))
        raise Unsupported(t)

    def float_number(self, v):
        if not isinstance(v, dict):
            return self.node(N_FCONST, fbits(v), 0)
        t = full(v["type"])
        if t == "minecraft:constant":
            return self.node(N_FCONST, fbits(v["value"]), 0)
        if t == "minecraft:uniform":
            only(v, "type", "min", "max")
            return self.node(N_FUNIFORM, fbits(v["min"]), fbits(v["max"]))
        raise Unsupported(t + " as a float")

    # ---- predicates
    def block_condition(self, spec):
        only(spec, "type", "blocks", "state")
        out = []
        for name in self.tags.holders("block", spec["blocks"]):
            _, first, count, props = self.ids.block(name)
            tests = []
            for k, want in spec.get("state", {}).items():
                if not isinstance(want, str):
                    raise Unsupported(f"state range {want!r}")
                hit = [(stride, len(vals), vals.index(want)) for p, vals, stride in props if p == k and want in vals]
                if not hit:
                    raise Unsupported(f"{name} has no {k}={want}")
                tests += hit[0]
            out.append(self.node(C_BLOCK, first, count, len(tests) // 3, *tests))
        return out[0] if len(out) == 1 else self.node(C_ANY, len(out), *out)

    def ench_predicate(self, op, spec):
        only(spec, "minecraft:enchantments")
        parts = []
        for e in spec["minecraft:enchantments"]:
            only(e, "enchantments", "levels")
            lv = e.get("levels", {})
            lo, hi = (lv, lv) if isinstance(lv, int) else (lv.get("min", 1), lv.get("max", I32_MAX))
            parts.append(self.node(op, self.idlist("enchantment", e["enchantments"]), lo, hi))
        if not parts:
            raise Unsupported("empty enchantment predicate")
        return parts

    def entity_predicate(self, spec):
        parts = []
        for k, v in spec.items():
            k = full(k)
            if k == "minecraft:entity_type":
                parts.append(self.node(P_TYPE, self.idlist("entity_type", v)))
            elif k == "minecraft:flags":
                only(v, "is_on_fire", "is_baby")
                bits = {"is_on_fire": LE_FIRE, "is_baby": LE_BABY}
                parts.append(self.node(P_FLAGS, sum(bits[f] for f in v), sum(bits[f] for f in v if v[f])))
            elif k == "minecraft:equipment":
                only(v, "mainhand")
                only(v["mainhand"], "predicates")
                parts += self.ench_predicate(P_MAINHAND, v["mainhand"]["predicates"])
            elif k == "minecraft:vehicle":
                parts.append(self.node(P_VEHICLE, self.entity_predicate(v)))
            elif k == "minecraft:type_specific/cube_mob":
                only(v, "size")
                s = v["size"]
                lo, hi = (s, s) if isinstance(s, int) else (s.get("min", I32_MIN), s.get("max", I32_MAX))
                parts.append(self.node(P_SIZE, max(lo, 1), hi))     # LE_CUBE 0 is no cube at all
            elif k == "minecraft:type_specific/raider":
                only(v, "is_captain")
                if v["is_captain"] is not True:
                    raise Unsupported("is_captain false, LE_FLAGS cannot tell it from no raider")
                parts.append(self.node(P_FLAGS, LE_CAPTAIN, LE_CAPTAIN if v["is_captain"] else 0))
            elif k == "minecraft:type_specific/sheep":
                only(v, "sheared")
                parts.append(self.node(P_TYPE, self.idlist("entity_type", "minecraft:sheep")))
                parts.append(self.node(P_FLAGS, LE_SHEARED, LE_SHEARED if v["sheared"] else 0))
            elif k == "minecraft:type_specific/fishing_hook":
                only(v, "in_open_water")
                if v["in_open_water"] is not True:
                    raise Unsupported("in_open_water false, LE_FLAGS cannot tell it from no hook")
                parts.append(self.node(P_FLAGS, LE_OPENWATER, LE_OPENWATER if v["in_open_water"] else 0))
            elif k == "minecraft:components":
                for c, want in v.items():
                    c = full(c)
                    if c in CARRIERS:
                        parts.append(self.node(P_TYPE, self.idlist("entity_type", CARRIERS[c])))
                    if c == "minecraft:sheep/color":
                        parts.append(self.node(P_COLOR, COLORS.index(want)))
                    elif c in VARIANTS:
                        want = want if c == "minecraft:mooshroom/variant" else full(want)
                        parts.append(self.node(P_VARIANT, VARIANTS[c].index(want)))
                    else:
                        raise Unsupported(f"entity component {c}")
            else:
                raise Unsupported(f"entity predicate {k}")
        return parts[0] if len(parts) == 1 else self.node(P_ALL, len(parts), *parts)

    # ---- conditions
    def condition(self, c):
        """A condition node, or 0 for none."""
        if c is None:
            return 0
        if isinstance(c, str):
            return self.condition(self.src.load("predicate", full(c)))
        if isinstance(c, list):
            return self.node(C_ALL, len(c), *map(self.condition, c)) if c else 0
        t = full(c["type"])
        if t in ("minecraft:all_of", "minecraft:any_of"):
            only(c, "type", "terms")
            return self.node(C_ALL if t.endswith("all_of") else C_ANY, len(c["terms"]), *map(self.condition, c["terms"]))
        if t == "minecraft:inverted":
            only(c, "type", "term")
            return self.node(C_NOT, self.condition(c["term"]))
        if t == "minecraft:survives_explosion":
            only(c, "type")
            return self.node(C_SURVIVES)
        if t == "minecraft:random_chance":
            only(c, "type", "chance")
            return self.node(C_CHANCE, self.float_number(c["chance"]))
        if t == "minecraft:table_bonus":
            only(c, "type", "chances", "enchantment")
            return self.node(C_TABLE_BONUS, self.ench(c["enchantment"]), len(c["chances"]), *map(fbits, c["chances"]))
        if t == "minecraft:match_block":
            return self.block_condition(c)
        if t == "minecraft:match_tool":
            only(c, "type", "predicate")
            p, parts = c["predicate"], []
            only(p, "items", "predicates")
            if "items" in p:
                parts.append(self.node(C_TOOL_ITEM, self.idlist("item", p["items"])))
            if "predicates" in p:
                parts += self.ench_predicate(C_TOOL_ENCH, p["predicates"])
            if not parts:
                raise Unsupported("empty tool predicate")
            return parts[0] if len(parts) == 1 else self.node(C_ALL, len(parts), *parts)
        if t == "minecraft:entity_properties":
            only(c, "type", "entity", "predicate")
            who = {"this": 0, "attacker": 1, "direct_attacker": 2}
            if c["entity"] not in who:
                raise Unsupported(f"entity {c['entity']}")
            return self.node(C_ENTITY, who[c["entity"]], self.entity_predicate(c.get("predicate", {})))
        if t == "minecraft:location_check":
            only(c, "type", "predicate", "offsetX", "offsetY", "offsetZ")
            p = c["predicate"]
            off = [c.get("offset" + a, 0) for a in "XYZ"]
            if set(p) == {"block"}:
                return self.node(C_LOC_BLOCK, *off, self.block_condition(p["block"]))
            if set(p) == {"biomes"} and not any(off):
                return self.node(C_BIOME, self.idlist("biome", p["biomes"], "worldgen/biome"))
            raise Unsupported(f"location {sorted(p)} at {off}")
        if t == "minecraft:killed_by_player":
            only(c, "type")
            return self.node(C_PLAYER)
        if t == "minecraft:random_chance_with_enchanted_bonus":
            only(c, "type", "enchantment", "unenchanted_chance", "enchanted_chance")
            e = c["enchanted_chance"]
            if isinstance(e, dict):
                only(e, "type", "base", "per_level_above_first")
                if full(e["type"]) != "minecraft:linear":
                    raise Unsupported(e["type"])
                base, per = e["base"], e["per_level_above_first"]
            else:
                base, per = e, 0.0
            return self.node(C_CHANCE_ENCH, self.ench(c["enchantment"]), fbits(c["unenchanted_chance"]),
                             fbits(base), fbits(per))
        if t == "minecraft:damage_source_properties":
            only(c, "type", "predicate")
            p = c["predicate"]
            only(p, "tags", "direct_entity", "source_entity")
            tags = []
            for g in p.get("tags", []):
                tags += [self.idlist("damage_type", "#" + g["id"].lstrip("#")), int(g["expected"])]
            ent = [self.entity_predicate(p[k]) if k in p else 0 for k in ("direct_entity", "source_entity")]
            return self.node(C_DAMAGE, *ent, len(tags) // 2, *tags)
        raise Unsupported(t)

    # ---- item modifiers
    def modifiers(self, m):
        """A list node of functions, or 0 for none."""
        if m is None or m == []:
            return 0
        if isinstance(m, str):
            return self.modifiers(self.src.load("item_modifier", full(m)))
        return self.list(self.function(f) for f in (m if isinstance(m, list) else [m]))

    def constant_component(self, cond, key, value):
        t, payload = nbt_payload(value)
        return self.node(F_COMP, cond, self.text(key), t, self.blob(payload), len(payload))

    def function(self, f):
        t = full(f["type"])
        cond = self.condition(f.get("condition"))

        def fields(*names):
            only(f, "type", "condition", *names)
        if t == "minecraft:set_count":
            fields("count", "add")
            return self.node(F_COUNT, cond, self.int_number(f["count"]), int(f.get("add", False)))
        if t == "minecraft:explosion_decay":
            fields()
            return self.node(F_DECAY, cond)
        if t == "minecraft:apply_bonus":
            fields("enchantment", "formula", "parameters")
            e, formula, p = self.ench(f["enchantment"]), full(f["formula"]), f.get("parameters", {})
            if formula == "minecraft:ore_drops":
                return self.node(F_ORE, cond, e)
            if formula == "minecraft:uniform_bonus_count":
                return self.node(F_UNIFORM_BONUS, cond, e, p["bonusMultiplier"])
            if formula == "minecraft:binomial_with_bonus_count":
                return self.node(F_BINOMIAL_BONUS, cond, e, p["extra"], fbits(p["probability"]))
            raise Unsupported(formula)
        if t == "minecraft:limit_count":
            fields("limit")
            lim = f["limit"]
            if isinstance(lim, int):
                lim = {"min": lim, "max": lim}
            return self.node(F_LIMIT, cond, self.whole(lim.get("min", I32_MIN)), self.whole(lim.get("max", I32_MAX)))
        if t == "minecraft:copy_components":
            fields("source", "include")
            if f["source"] != "block_entity":
                raise Unsupported(f"copy_components from {f['source']}")
            keys = [self.text(full(k)) for k in f["include"]]
            return self.node(F_COPY_COMP, cond, len(keys), *keys)
        if t == "minecraft:copy_state":
            fields("block", "properties")
            _, first, count, props = self.ids.block(full(f["block"]))
            out = []
            for name, vals, stride in props:
                if name in f["properties"]:
                    out += [self.text(name), stride, len(vals), self.node(*[self.text(v) for v in vals])]
            if len(out) != 4 * len(f["properties"]):
                raise Unsupported(f"{f['block']} lacks one of {f['properties']}")
            return self.node(F_COPY_STATE, cond, first, count, len(out) // 4, *out)
        if t == "minecraft:set_stew_effect":
            fields("effects")
            out = []
            for e in f.get("effects", []):
                only(e, "type", "duration")
                out += [self.text(full(e["type"])), 1 if full(e["type"]) in INSTANT else 20,
                        self.int_number(e.get("duration", 0))]
            return self.node(F_STEW, cond, len(out) // 3, *out)
        if t == "minecraft:set_potion":
            fields("id")
            return self.constant_component(cond, "minecraft:potion_contents", {"potion": full(f["id"])})
        if t == "minecraft:set_name":
            fields("name", "target")
            target = f.get("target", "custom_name")
            return self.constant_component(cond, full(target), f["name"])
        if t == "minecraft:set_components":
            fields("components")
            comps = [self.constant_component(cond, full(k), v) for k, v in f["components"].items()]
            if len(comps) != 1:
                raise Unsupported("set_components with several components")
            return comps[0]
        if t == "minecraft:enchant_randomly":
            fields("options", "only_compatible")
            return self.node(F_ENCH_RANDOM, cond, self.options(f), int(f.get("only_compatible", True)))
        if t == "minecraft:enchant_with_levels":
            fields("options", "levels")
            return self.node(F_ENCH_LEVELS, cond, self.options(f), self.int_number(f["levels"]))
        if t == "minecraft:set_enchantments":
            fields("enchantments", "add")
            out = []
            for k, v in f["enchantments"].items():
                out += [self.ench(k), self.int_number(v)]
            return self.node(F_SET_ENCH, cond, int(f.get("add", False)), len(out) // 2, *out)
        if t == "minecraft:set_damage":
            fields("damage", "add")
            return self.node(F_DAMAGE, cond, self.float_number(f["damage"]), int(f.get("add", False)))
        if t == "minecraft:exploration_map":
            fields("destination", "decoration", "zoom", "search_radius", "skip_existing_chunks")
            return self.node(F_MAP, cond, self.text(f.get("destination", "#minecraft:on_treasure_maps")),
                             self.text(full(f.get("decoration", "mansion"))), f.get("zoom", 2),
                             f.get("search_radius", 50), int(f.get("skip_existing_chunks", True)))
        if t == "minecraft:filtered":
            fields("item_filter", "on_pass", "on_fail")
            if f["item_filter"] != {"predicates": {"minecraft:map_id": {}}}:
                raise Unsupported(f"item filter {f['item_filter']}")
            return self.node(F_FILTER_MAP, cond, self.modifiers(f.get("on_pass")), self.modifiers(f.get("on_fail")))
        if t == "minecraft:discard":
            fields()
            return self.node(F_DISCARD, cond)
        if t == "minecraft:set_instrument":
            fields("options")
            names = self.tags.holders("instrument", f["options"])
            return self.node(F_INSTRUMENT, cond, len(names), *map(self.text, names))
        if t == "minecraft:set_ominous_bottle_amplifier":
            fields("amplifier")
            return self.node(F_OMINOUS, cond, self.int_number(f["amplifier"]))
        if t == "minecraft:enchanted_count_increase":
            fields("enchantment", "count", "limit")
            return self.node(F_ENCH_COUNT, cond, self.ench(f["enchantment"]), self.float_number(f["count"]),
                             f.get("limit", 0))
        if t == "minecraft:furnace_smelt":
            fields()
            return self.node(F_SMELT, cond)
        raise Unsupported(t)

    def options(self, f):
        names = self.tags.holders("enchantment", f["options"]) if "options" in f else sorted(self.enchantments)
        if len(names) > MAX_OPTIONS:
            raise Unsupported(f"{len(names)} enchantment options")
        return self.list(map(self.ench, names))

    # ---- entries, pools, tables. Each returns its node; entries also the most candidates they can add.
    def entry(self, e):
        t = full(e["type"])
        head = [self.condition(e.get("condition")), self.modifiers(e.get("modifier")),
                self.whole(e.get("weight", 1)), self.whole(e.get("quality", 0))]

        def fields(*names):
            only(e, "type", "condition", "modifier", "weight", "quality", *names)
        if t == "minecraft:empty":
            fields()
            return self.node(E_EMPTY, *head), 1
        if t == "minecraft:item":
            fields("name")
            return self.node(E_ITEM, *head, self.ids.id("item", full(e["name"]))), 1
        if t == "minecraft:tag":
            fields("items", "expand")
            members = self.tags.members("item", e["items"])
            expand = e.get("expand", False)
            return (self.node(E_TAG, *head, self.list(self.ids.id("item", m) for m in members), int(expand)),
                    len(members) if expand else 1)
        if t == "minecraft:loot_table":
            fields("value")
            if isinstance(e["value"], str):
                return self.node(E_TABLE, *head, self.tables[full(e["value"])]), 1
            return self.node(E_INLINE, *head, self.table(e["value"], None)[0]), 1
        if t == "minecraft:dynamic":
            fields("name")
            if full(e["name"]) != "minecraft:sherds":
                raise Unsupported(f"dynamic {e['name']}")
            return self.node(E_DYNAMIC, *head, 0), 1
        if t in ("minecraft:alternatives", "minecraft:sequence", "minecraft:group"):
            only(e, "type", "condition", "children")
            kids = [self.entry(k) for k in e["children"]]
            op = {"alternatives": E_ALT, "sequence": E_SEQ, "group": E_GROUP}[t.split(":")[1]]
            return self.node(op, *head, len(kids), *[k[0] for k in kids]), sum(k[1] for k in kids)
        raise Unsupported(t)

    def pool(self, p):
        only(p, "rolls", "bonus_rolls", "condition", "modifier", "entries")
        entries = [self.entry(e) for e in p["entries"]]
        most = sum(e[1] for e in entries)
        if most > MAX_CANDIDATES:
            raise Unsupported(f"{most} candidates in one pool")
        self.max_candidates = max(self.max_candidates, most)
        bonus = self.float_number(p["bonus_rolls"]) if "bonus_rolls" in p else 0
        return self.node(self.condition(p.get("condition")), self.modifiers(p.get("modifier")),
                         self.int_number(p["rolls"]), bonus, len(entries), *[e[0] for e in entries])

    def table(self, t, name):
        only(t, "type", "pools", "modifier", "random_sequence")
        pools = [self.pool(p) for p in t.get("pools", [])]
        seq = t.get("random_sequence")
        words = [self.modifiers(t.get("modifier")), self.text(full(seq)) if seq else 0, len(pools), *pools]
        # Never shared: loot.s tells tables apart by their address.
        return self.node(*words, share=False), len(words)

    # ---- the shared data in front of the tables
    def enchantment_table(self):
        for name in self.src.names("enchantment"):
            self.enchantments[name] = self.src.load("enchantment", name)
        recs = {}
        for name, e in self.enchantments.items():
            exclusive = {full(x) for x in self.tags.holders("enchantment", e.get("exclusive_set", []))}
            exclusive = [x for x in sorted(exclusive) if x in self.enchantments]
            hand = any(s in ("mainhand", "hand", "any") for s in e["slots"])
            recs[self.ench(name)] = [
                self.text(name), e["weight"], e["max_level"],
                e["min_cost"]["base"], e["min_cost"]["per_level_above_first"],
                e["max_cost"]["base"], e["max_cost"]["per_level_above_first"],
                self.idlist("item", e["supported_items"]),
                self.idlist("item", e["primary_items"]) if "primary_items" in e else 0,
                self.list(map(self.ench, exclusive)), int(hand), 0]
        words, n = [], max(recs, default=-1) + 1
        for i in range(n):
            words += recs.get(i, [0] * 12)
        self.words[5], self.words[6] = self.node(*words, share=False), n

    def smelting_table(self):
        """What furnace_smelt turns an item into: the first smelting recipe by id that takes it."""
        out = {}
        for name in self.src.names("recipe"):
            r = self.src.load("recipe", name)
            if full(r["type"]) == "minecraft:smelting":
                for m in self.tags.holders("item", r["ingredient"]):
                    res = r["result"]
                    res = res if isinstance(res, dict) else {"id": res}
                    out.setdefault(self.ids.id("item", m), (self.ids.id("item", full(res["id"])), res.get("count", 1)))
        words = [w for k in sorted(out) for w in (k, *out[k])]
        self.words[7], self.words[8] = self.node(*words, share=False), len(out)

    def experience_table(self):
        rows = sorted((self.ids.block(n)[0], *v) for n, v in block_experience(self.src).items())
        self.words[9], self.words[10] = self.node(*[w for r in rows for w in r], share=False), len(rows)

    def finish(self):
        w = self.words
        w[0], w[1] = MAGIC, VERSION
        w[11] = self.max_candidates
        for i, n in ((12, "book"), (13, "enchanted_book"), (14, "suspicious_stew")):
            w[i] = self.ids.id("item", "minecraft:" + n)
        w[15], w[16] = self.ids.id("item", "minecraft:goat_horn"), self.text(DEFAULT_INSTRUMENT)
        w[2], w[3], w[4] = len(w), len(w) * 4, len(self.strings)
        self.strings += b"\0" * (-len(self.strings) % 4)
        return struct.pack(f"<{len(w)}I", *[x & 0xFFFFFFFF for x in w]) + bytes(self.strings)


def compile_tables(src, ids, names):
    c = Compiler(src, ids, names)
    c.enchantment_table()
    c.smelting_table()
    c.experience_table()
    spans, errors = [], []
    for n in names:
        try:
            at, length = c.table(src.load("loot_table", n), n)
            spans.append((at * 4, length * 4))
        except (Unsupported, KeyError, ValueError) as e:
            errors.append(f"{n}: {type(e).__name__} {e}")
    if errors:
        raise Unsupported(f"{len(errors)} tables:\n  " + "\n  ".join(errors[:20]))
    return c.finish(), spans


def compile_loot(jar_path, ids=None):
    """-> (names, data, spans): table names sorted by their bytes, SEC_LOOTDATA, and (offset, length) of each."""
    src = JarSource(jar_path)
    names = sorted(src.names("loot_table"), key=str.encode)
    data, spans = compile_tables(src, ids or MadeUpIds(block_props=guess_block_props(src)), names)
    return names, data, spans


def compile(ctx):       # noqa: A001, the name the pack builder looks for
    return compile_tables(CtxSource(ctx), CtxIds(ctx), list(ctx.loot_names))


# ---------------------------------------------------------------- command line
def write_bundle(path, names, data, spans):
    """One file for tests: "LOOTBNDL", u32 table count, string bytes, data bytes, 0, LT records, strings, data."""
    strings, recs = bytearray(b"\0"), b""
    for n, (off, ln) in zip(names, spans):
        recs += struct.pack("<4I", len(strings), off, ln, 0)
        strings += n.encode() + b"\0"
    strings += b"\0" * (-len(strings) % 16)
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    with open(path + ".tmp", "wb") as f:
        f.write(b"LOOTBNDL" + struct.pack("<4I", len(names), len(strings), len(data), 0) + b"\0" * 8)
        f.write(recs + strings + data)
    os.replace(path + ".tmp", path)


def main():
    ap = argparse.ArgumentParser(description="Compile loot tables. Output goes below build/ only.")
    ap.add_argument("--jar", default=DEFAULT_JAR)
    ap.add_argument("--json", help="compile the hand-made tables in this file ({\"loot_table/a\": ...}; ' counts as \") "
                                   "over the jar's tags, enchantments and recipes")
    ap.add_argument("--pack-ids", action="store_true", help="the ids of build/pack/export instead of made-up ones")
    ap.add_argument("--list", action="store_true", help="print every table name with its offset and size")
    ap.add_argument("--dump", metavar="TABLE", help="print the words of one table record")
    ap.add_argument("--xp", action="store_true", help="print the blocks that give experience")
    ap.add_argument("--bundle", metavar="OUT", help="write the file test/t_loot.s reads")
    a = ap.parse_args()
    ids = pack_ids(a.jar) if a.pack_ids else None
    if a.json:
        with open(a.json) as f:
            src = OverlaySource(a.jar, json.loads(f.read().replace("'", '"')))
        names = sorted(src.names("loot_table"), key=str.encode)
        data, spans = compile_tables(src, ids or MadeUpIds(block_props=guess_block_props(src)), names)
    else:
        names, data, spans = compile_loot(a.jar, ids)
    if a.list:
        for n, (off, ln) in zip(names, spans):
            print(f"{off:8d} {ln:5d}  {n}")
    if a.dump:
        off, ln = spans[names.index(full(a.dump))]
        print(*[f"{w:#x}" for w in struct.unpack_from(f"<{ln // 4}I", data, off)])
    if a.xp:
        for n, v in sorted(block_experience(JarSource(a.jar)).items()):
            print(n, *v)
    if a.bundle:
        write_bundle(a.bundle, names, data, spans)
    print(f"{len(names)} tables, {len(data)} bytes, at most {struct.unpack_from('<I', data, 44)[0]} candidates",
          file=sys.stderr)


if __name__ == "__main__":
    try:
        main()
    except Unsupported as e:
        sys.exit(f"unsupported: {e}")
