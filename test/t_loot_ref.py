#!/usr/bin/env python3
"""A second, slow reading of the loot rules for test/t_loot.s: walks the JSON of the player's jar directly, the way
crates/horizon-world/src/loot.rs and crates/horizon-items/src/items.rs do, and writes what every table gives in
every context with a few seeds. It shares the tag reader and the ids with tools/pack/loot.py, nothing else.

  python3 -I test/t_loot_ref.py OUT              every table of the jar (OUT goes below build/)
  python3 -I test/t_loot_ref.py OUT HAND.json    the invented tables of a file for loot.py --json
  python3 -I test/t_loot_ref.py --fixtures OUT   Horizon's fixtures of docs/oracle/loot.md, if there are any, as records
  python3 -I test/t_loot_ref.py --mine OUT       mine_speed.bin of docs/oracle/loot.md, worked out from the item rules

Record: u32 table index, context, state, seed, entity type, stacks, xoroshiro 0/1, 0; u64 random state, second half;
then per stack u16 item, count, damage, number of components, u32 checksum (docs/oracle/loot.md, "Drop").
"""
import json
import math
import os
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "../tools/pack"))
import loot  # noqa: E402

M64 = (1 << 64) - 1
full = loot.full


def F(x):
    return struct.unpack("<f", struct.pack("<f", x))[0]


def i32(x):
    return (x + (1 << 31)) % (1 << 32) - (1 << 31)


def h64(s):
    h = 0xCBF29CE484222325
    for b in s.encode():
        h = (h ^ b) * 0x100000001B3 & M64
    return h


class Legacy:
    """java.util.Random"""
    def __init__(self, seed):
        self.s = (seed ^ 0x5DEECE66D) & (1 << 48) - 1

    def next(self, bits):
        self.s = (self.s * 0x5DEECE66D + 11) & (1 << 48) - 1
        v = self.s >> 48 - bits
        return v - (1 << bits) if bits == 32 and v >> 31 else v

    def bound(self, n):
        if n <= 0:
            return 0
        if n & n - 1 == 0:
            return n * self.next(31) >> 31
        while True:
            u = self.next(31)
            r = u % n
            if u - r + n - 1 < 1 << 31:
                return r

    def float(self):
        return self.next(24) / (1 << 24)

    def bool(self):
        return self.next(1) != 0

    def state(self):
        return self.s, 0


class Xoro:
    """crates/horizon-core/src/random.rs XoroshiroRandom"""
    def __init__(self, seed):
        lo = (seed ^ 0x6A09E667F3BCC909) & M64
        self.a, self.b = self.mix(lo), self.mix(lo + 0x9E3779B97F4A7C15 & M64)

    @staticmethod
    def mix(z):
        z = (z ^ z >> 30) * 0xBF58476D1CE4E5B9 & M64
        z = (z ^ z >> 27) * 0x94D049BB133111EB & M64
        return z ^ z >> 31

    @staticmethod
    def rot(v, n):
        return (v << n | v >> 64 - n) & M64

    def long(self):
        a, b = self.a, self.b
        out = self.rot(a + b & M64, 17) + a & M64
        b ^= a
        self.a, self.b = self.rot(a, 49) ^ b ^ b << 21 & M64, self.rot(b, 28)
        return out

    def bound(self, n):
        if n <= 0:
            return 0
        while True:
            m = (self.long() & 0xFFFFFFFF) * n
            if m & 0xFFFFFFFF >= (1 << 32) % n:
                return m >> 32

    def float(self):
        return (self.long() >> 40) / (1 << 24)

    def bool(self):
        return self.long() & 1 != 0

    def state(self):
        return self.a, self.b


class Thrown(Exception):
    """Where vanilla's roll ends in an exception. What came out before stays."""


class Stack:
    def __init__(self, item, count=1):
        self.item, self.count, self.damage, self.ench, self.comps, self.mapped = item, count, 0, {}, {}, False

    def n(self):
        return self.count if self.item and self.count > 0 else 0

    def become(self, other):
        self.__dict__.update(other.__dict__)


class Entity:
    def __init__(self, type, **k):
        self.type, self.main, self.vehicle = type, None, None
        self.fire = self.baby = self.captain = self.sheared = self.water = False
        self.living, self.cube, self.color, self.variant = True, 0, "white", 0
        self.__dict__.update(k)


class Ref:
    def __init__(self, src):
        self.src = src
        self.ids = loot.pack_ids(loot.DEFAULT_JAR)
        self.tags = loot.Tags(self.src)
        self.names = sorted(self.src.names("loot_table"), key=str.encode)
        self.tables = {n: self.src.load("loot_table", n) for n in self.names}
        self.facts = {i["name"]: i for i in self.ids.ctx.core["items"]}
        self.ench = {n: self.src.load("enchantment", n) for n in self.src.names("enchantment")}
        self.sets, self.files = {}, {}
        self.smelting = {}
        for name in self.src.names("recipe"):
            r = self.src.load("recipe", name)
            if full(r["type"]) == "minecraft:smelting":
                for i in self.tags.holders("item", r["ingredient"]):
                    self.smelting.setdefault(i, r["result"])

    def holders(self, reg, spec):
        key = reg, json.dumps(spec)
        if key not in self.sets:
            self.sets[key] = self.tags.holders(reg, spec)
        return self.sets[key]

    def file(self, folder, name):
        key = folder, full(name)
        if key not in self.files:
            self.files[key] = self.src.load(*key)
        return self.files[key]

    # ---- one roll
    def start(self, rng, ctx):
        self.rng, self.ctx, self.visited = rng, ctx, []

    def between(self, lo, hi):
        return lo if lo >= hi else self.rng.bound(hi - lo + 1) + lo

    def int(self, v):
        if not isinstance(v, dict):
            return int(v)
        t = full(v["type"])
        if t == "minecraft:uniform":
            lo = self.int(v["min"])
            return self.between(lo, self.int(v["max"]))
        if t == "minecraft:binomial":
            n, p = self.int(v["n"]), self.float(v["p"])
            return sum(self.rng.float() < p for _ in range(n))
        return self.int(v["value"])

    def float(self, v):
        if not isinstance(v, dict):
            return F(v)
        if full(v["type"]) == "minecraft:uniform":
            lo, hi = self.float(v["min"]), self.float(v["max"])
            return lo if lo >= hi else F(F(self.rng.float() * F(hi - lo)) + lo)
        return self.float(v["value"])

    def level(self, stack, name):
        return stack.ench.get(full(name), 0) if stack else 0

    def attacker_level(self, name):
        a = self.ctx.get("attacker")
        slots = self.ench[full(name)]["slots"]
        return self.level(a.main, name) if a and {"mainhand", "hand", "any"} & set(slots) else 0

    def enchants(self, pred, stack):
        for e in pred["minecraft:enchantments"]:
            lv = e.get("levels", {})
            lo, hi = (lv, lv) if isinstance(lv, int) else (lv.get("min", 1), lv.get("max", 255))
            if not any(lo <= self.level(stack, n) <= hi for n in self.holders("enchantment", e["enchantments"])):
                return False
        return True

    def entity(self, p, e):
        if e is None:
            return False
        for k, v in p.items():
            k = full(k).split(":")[1]
            if k == "entity_type":
                ok = e.type in self.holders("entity_type", v)
            elif k == "flags":
                ok = all({"is_on_fire": e.fire, "is_baby": e.baby}[f] == want for f, want in v.items())
            elif k == "equipment":
                ok = self.enchants(v["mainhand"]["predicates"], e.main)
            elif k == "vehicle":
                ok = self.entity(v, e.vehicle)
            elif k == "type_specific/cube_mob":
                s = v["size"]
                ok = e.cube == s if isinstance(s, int) else s.get("min", e.cube) <= e.cube <= s.get("max", e.cube)
                ok = ok and e.cube > 0
            elif k == "type_specific/raider":
                ok = e.captain == v["is_captain"]
            elif k == "type_specific/sheep":
                ok = e.type == "minecraft:sheep" and e.sheared == v["sheared"]
            elif k == "type_specific/fishing_hook":
                ok = e.water == v["in_open_water"]
            elif k == "components":
                (c, want), = v.items()
                if e.type != full(c.split("/")[0]):
                    ok = False          # the component is missing
                elif c.endswith("sheep/color"):
                    ok = e.color == want
                else:
                    ok = ["temperate", "warm", "cold", "red", "brown"].index(want.split(":")[-1]) % 3 == e.variant
            else:
                raise ValueError(k)
            if not ok:
                return False
        return True

    def block(self, spec, state):
        name, props = state or (None, {})
        return name in self.holders("block", spec["blocks"]) and \
            all(props.get(k) == v for k, v in spec.get("state", {}).items())

    def cond(self, c):
        if c is None:
            return True
        if isinstance(c, list):
            return all(self.cond(x) for x in c)
        if isinstance(c, str):
            return self.cond(self.file("predicate", c))
        t, ctx = full(c["type"]).split(":")[1], self.ctx
        if t == "all_of":
            return all(self.cond(x) for x in c["terms"])
        if t == "any_of":
            return any(self.cond(x) for x in c["terms"])
        if t == "inverted":
            return not self.cond(c["term"])
        if t == "survives_explosion":
            return not ctx.get("radius") or self.rng.float() <= F(1 / ctx["radius"])
        if t == "random_chance":
            p = self.float(c["chance"])
            return self.rng.float() < p
        if t == "table_bonus":
            ch = c["chances"]
            return self.rng.float() < F(ch[min(self.level(ctx.get("tool"), c["enchantment"]), len(ch) - 1)])
        if t == "match_block":
            return self.block(c, ctx.get("state"))
        if t == "match_tool":
            p, tool = c["predicate"], ctx.get("tool")
            return tool is not None and ("items" not in p or tool.item in self.holders("item", p["items"])) and \
                ("predicates" not in p or self.enchants(p["predicates"], tool))
        if t == "entity_properties":
            return self.entity(c.get("predicate", {}), ctx.get(c["entity"]))
        if t == "killed_by_player":
            return bool(ctx.get("player"))
        if t == "random_chance_with_enchanted_bonus":
            lv, p = self.attacker_level(c["enchantment"]), F(c["unenchanted_chance"])
            if lv > 0:
                e = c["enchanted_chance"]
                p = F(F(e["base"]) + F(F(e["per_level_above_first"]) * (lv - 1))) if isinstance(e, dict) else F(e)
            return self.rng.float() < p
        if t == "damage_source_properties":
            p = c["predicate"]
            return ctx.get("damage") is not None and \
                all((ctx["damage"] in self.holders("damage_type", "#" + g["id"].lstrip("#"))) == g["expected"]
                    for g in p.get("tags", [])) and \
                ("direct_entity" not in p or self.entity(p["direct_entity"], ctx.get("direct_attacker"))) and \
                ("source_entity" not in p or self.entity(p["source_entity"], ctx.get("attacker")))
        if t == "location_check":
            p = c["predicate"]
            if "biomes" in p:
                return ctx["biome"] in self.holders("worldgen/biome", p["biomes"])
            state, dy = ctx.get("state"), c.get("offsetY", 0)
            if state and dy and "half" in state[1]:
                state = state[0], dict(state[1], half="upper" if dy > 0 else "lower")
            return self.block(p["block"], state)
        raise ValueError(t)

    def modify(self, m, st):
        if m is None:
            return
        if isinstance(m, str):
            m = self.file("item_modifier", m)
        if isinstance(m, list):
            for f in m:
                self.modify(f, st)
        elif self.cond(m.get("condition")):
            self.run(full(m["type"]).split(":")[1], m, st)

    def run(self, t, f, st):
        rng, ctx = self.rng, self.ctx
        if t == "set_count":
            base = st.n() if f.get("add") else 0
            st.count = base + self.int(f["count"])
        elif t == "limit_count":
            lim = f["limit"]
            lim = lim if isinstance(lim, dict) else {"min": lim, "max": lim}
            st.count = max(min(st.n(), lim.get("max", 1 << 30)), lim.get("min", -1 << 30))
        elif t == "explosion_decay":
            if ctx.get("radius"):
                st.count = sum(rng.float() <= F(1 / ctx["radius"]) for _ in range(st.n()))
        elif t == "apply_bonus":
            lv, p, n = self.level(ctx.get("tool"), f["enchantment"]), f.get("parameters", {}), st.n()
            k = full(f["formula"]).split(":")[1]
            if k == "ore_drops" and lv > 0:
                n *= max(rng.bound(lv + 2) - 1, 0) + 1
            elif k == "uniform_bonus_count":
                n += rng.bound(p["bonusMultiplier"] * lv + 1)
            elif k == "binomial_with_bonus_count":
                n += sum(rng.float() < F(p["probability"]) for _ in range(lv + p["extra"]))
            st.count = n
        elif t == "enchanted_count_increase":
            lv = self.attacker_level(f["enchantment"])
            if lv:
                st.count = st.n() + math.floor(F(lv * self.float(f["count"])) + 0.5)
                if f.get("limit", 0) > 0 and st.n():
                    st.count = min(st.count, f["limit"])
        elif t == "furnace_smelt":
            if st.n() and st.item in self.smelting:
                r = self.smelting[st.item]
                r = r if isinstance(r, dict) else {"id": r}
                item = full(r["id"])
                st.become(Stack(item, min(st.count * r.get("count", 1), self.facts[item]["max"])))
        elif t == "set_damage":
            top = self.facts[st.item]["dmg"] if st.n() else 0
            if top:
                base = F(1 - F(st.damage / top)) if f.get("add") else 0.0
                left = min(max(F(self.float(f["damage"]) + base), 0.0), 1.0)
                st.damage = math.floor(F(F(1 - left) * top))
        elif t in ("set_potion", "set_name", "set_components"):
            if st.item:
                if t == "set_potion":
                    st.comps["potion_contents"] = full(f["id"])
                elif t == "set_name":
                    st.comps[f.get("target", "custom_name")] = f["name"]
                else:
                    st.comps.update({k.split(":")[-1]: v for k, v in f["components"].items()})
        elif t == "copy_state":
            if st.item and ctx.get("state") and ctx["state"][0] == full(f["block"]):
                st.comps["block_state"] = {p: ctx["state"][1][p] for p in f["properties"]}
        elif t == "copy_components":
            pass                        # no block entity in these contexts
        elif t == "set_stew_effect":
            if st.item == "minecraft:suspicious_stew" and f.get("effects"):
                e = f["effects"][rng.bound(len(f["effects"]))]
                st.comps.setdefault("stew", []).append((e["type"], self.int(e.get("duration", 0))))
        elif t == "set_instrument":
            opts = self.holders("instrument", f["options"])
            name = opts[rng.bound(len(opts))]
            if st.item and (st.item, full(name)) != ("minecraft:goat_horn", "minecraft:ponder_goat_horn"):
                st.comps["instrument"] = name
        elif t == "set_ominous_bottle_amplifier":
            n = max(0, min(4, self.int(f["amplifier"])))
            if st.item and n:
                st.comps["ominous"] = n
        elif t == "exploration_map":
            st.mapped = st.n() > 0
        elif t == "filtered":
            self.modify(f.get("on_pass" if st.mapped else "on_fail"), st)
        elif t == "discard":
            st.become(Stack(None, 0))
        elif t == "enchant_randomly":
            book = st.item == "minecraft:book"
            opts = self.holders("enchantment", f["options"]) if "options" in f else sorted(self.ench)
            if not book and f.get("only_compatible", True):
                opts = [e for e in opts if st.item in self.holders("item", self.ench[e]["supported_items"])]
            if opts and st.item:
                e = opts[rng.bound(len(opts))]
                lv = self.between(1, self.ench[e]["max_level"])
                self.book(st)
                st.ench[e] = max(st.ench.get(e, 0), lv)
        elif t == "enchant_with_levels":
            cost = self.int(f["levels"])
            opts = self.holders("enchantment", f["options"]) if "options" in f else sorted(self.ench)
            picks = self.select(st.item, cost, opts) if st.item else []
            self.book(st)
            for e, lv in picks:
                st.ench[e] = max(st.ench.get(e, 0), lv)
        elif t == "set_enchantments":
            if st.item == "minecraft:book":
                st.item = "minecraft:enchanted_book"
            for e, v in f["enchantments"].items():
                n = self.int(v) + (st.ench.get(full(e), 0) if f.get("add") else 0)
                st.ench[full(e)] = max(0, min(255, n))
        else:
            raise ValueError(t)

    @staticmethod
    def book(st):
        if st.item == "minecraft:book":
            st.become(Stack("minecraft:enchanted_book"))

    def pick(self, avail):
        at = self.rng.bound(sum(self.ench[e]["weight"] for e, _ in avail))
        for a in avail:
            at -= self.ench[a[0]]["weight"]
            if at < 0:
                return a

    def select(self, item, cost, opts):
        value, rng = self.facts[item].get("ench"), self.rng
        if not value:
            return []
        cost += 1 + rng.bound(value // 4 + 1)
        cost += rng.bound(value // 4 + 1)
        a = rng.float()
        span = F(F(F(a + rng.float()) - 1) * F(0.15))
        cost = max(1, math.floor(F(F(cost + F(cost * span)) + 0.5)))
        avail = []
        for e in opts:
            j = self.ench[e]
            if item != "minecraft:book" and not (
                    item in self.holders("item", j["supported_items"])
                    and item in self.holders("item", j.get("primary_items", j["supported_items"]))):
                continue
            for lv in range(j["max_level"], 0, -1):
                lo, hi = (j[k]["base"] + j[k]["per_level_above_first"] * (lv - 1) for k in ("min_cost", "max_cost"))
                if lo <= cost <= hi:
                    avail.append((e, lv))
                    break
        if not avail:
            return []
        out = [self.pick(avail)]
        while rng.bound(50) <= cost:
            last = out[-1][0]

            def fits(e):
                return e != last and e not in self.holders("enchantment", self.ench[last].get("exclusive_set", [])) \
                    and last not in self.holders("enchantment", self.ench[e].get("exclusive_set", []))
            avail = [a for a in avail if fits(a[0])]
            if not avail:
                break
            out.append(self.pick(avail))
            cost //= 2
        return out

    def weight(self, e):
        w = math.floor(F(F(e.get("weight", 1)) + F(e.get("quality", 0) * F(self.ctx.get("luck", 0)))))
        return max(0, min((1 << 31) - 1, w))        # Java's float to int stops at the largest int

    def expand(self, e, out):
        if not self.cond(e.get("condition")):
            return False
        t = full(e["type"]).split(":")[1]
        if t == "alternatives":
            return any(self.expand(k, out) for k in e["children"])
        if t == "sequence":
            return all(self.expand(k, out) for k in e["children"])
        if t == "group":
            for k in e["children"]:
                self.expand(k, out)
            return True
        if self.weight(e) > 0:
            if t == "tag" and e.get("expand"):
                out += [(e, i) for i in self.tags.members("item", e["items"])]
            else:
                out.append((e, None))
        return True

    def table(self, t, name, sink):
        if name and name in self.visited:
            return
        self.visited.append(name)
        for p in t.get("pools", []):
            if not self.cond(p.get("condition")):
                continue
            rolls = self.int(p["rolls"])
            rolls += math.floor(F(self.float(p.get("bonus_rolls", 0)) * F(self.ctx.get("luck", 0))))

            def done(st):
                self.modify(p.get("modifier"), st)
                self.modify(t.get("modifier"), st)
                sink(st)
            for _ in range(rolls):
                got = []
                for e in p["entries"]:
                    self.expand(e, got)
                total = i32(sum(self.weight(e) for e, _ in got))
                if not got or not total:
                    continue
                if len(got) > 1:
                    if total < 0:
                        raise Thrown
                    at = self.rng.bound(total)
                    for e, item in got:
                        at -= self.weight(e)
                        if at < 0:
                            break
                else:
                    e, item = got[0]
                self.create(e, item, done)
        self.visited.pop()

    def create(self, e, item, sink):
        def out(st):
            self.modify(e.get("modifier"), st)
            sink(st)
        t = full(e["type"]).split(":")[1]
        if t == "item":
            out(Stack(full(e["name"])))
        elif t == "tag":
            for i in [item] if item else self.tags.members("item", e["items"]):
                out(Stack(i))
        elif t == "loot_table":
            v = e["value"]
            if isinstance(v, str):
                self.table(self.tables[full(v)], full(v), out)
            else:
                self.table(v, None, out)

    def roll(self, name, rng, ctx):
        self.start(rng, ctx)
        out = []

        def split(st):
            left = st.n()
            if left == 0 and ctx.get("empties"):
                one = Stack(None)
                one.__dict__.update(st.__dict__)
                out.append(one)
            while left > 0:
                n = min(left, self.facts[st.item]["max"])
                left -= n
                one = Stack(None)
                one.__dict__.update(st.__dict__, count=n)
                out.append(one)
        try:
            self.table(self.tables[name], name, split)
        except Thrown:
            pass
        return out

    def fill(self, name, rng, ctx, slots=27):
        items = self.roll(name, rng, ctx)
        free = list(range(slots))
        self.shuffle(free)
        single, many = [s for s in items if s.count == 1], [s for s in items if s.count > 1]
        while slots - len(single) - len(many) > 0 and many:
            s = many.pop(self.between(0, len(many) - 1))
            n = self.between(1, s.count // 2)
            part = Stack(None)
            part.__dict__.update(s.__dict__, count=n)
            s.count -= n
            for x in (s, part):
                (many if x.count > 1 and rng.bool() else single).append(x)
        single += many
        self.shuffle(single)
        out = [None] * slots
        for s in single:
            if free:
                out[free.pop()] = s
        return out

    def shuffle(self, a):
        for i in range(len(a), 1, -1):
            j = self.rng.bound(i)
            a[i - 1], a[j] = a[j], a[i - 1]

    def drop(self, s):
        if s is None:
            return bytes(12)
        ench = {e: n for e, n in s.ench.items() if n > 0}
        comp = sum((h64(e) & 0xFFFFFFFF) * n for e, n in ench.items())
        if "potion_contents" in s.comps:
            comp += h64(s.comps["potion_contents"]) & 0xFFFFFFFF
        return struct.pack("<4HI", self.ids.id("item", s.item or "minecraft:air"), s.count & 0xFFFF, s.damage, len(s.comps) + bool(ench),
                           comp & 0xFFFFFFFF)


def tool(item, **ench):
    s = Stack("minecraft:" + item)
    s.ench = {"minecraft:" + k: v for k, v in ench.items()}
    return s


# The contexts of test/t_loot.s (its Lcontexts), by number
def context(k, this):
    base = {"biome": "minecraft:plains"}
    sword = Entity("minecraft:player", main=tool("diamond_sword", looting=3))
    plain = Entity("minecraft:player", main=tool("diamond_sword"))
    frog = Entity("minecraft:frog", variant=1)
    odd = dict(captain=True, sheared=True, baby=True, color="red", variant=2, cube=1)
    return dict(base, **[
        {},
        {"tool": tool("diamond_pickaxe")},
        {"tool": tool("diamond_pickaxe", silk_touch=1)},
        {"tool": tool("diamond_pickaxe", fortune=3)},
        {"tool": tool("shears")},
        {"radius": 4.0},
        {"this": Entity(this), "attacker": sword, "direct_attacker": sword, "player": True,
         "damage": "minecraft:player_attack"},
        {"this": Entity(this, fire=True), "attacker": plain, "direct_attacker": plain, "player": True,
         "damage": "minecraft:player_attack"},
        {"this": Entity(this, vehicle=Entity("minecraft:chicken"), **odd), "attacker": frog, "direct_attacker": frog,
         "damage": "minecraft:mob_attack"},
        {"this": Entity("minecraft:fishing_bobber", living=False, water=True), "luck": 2.5,
         "biome": "minecraft:jungle"},
        {"tool": tool("diamond_pickaxe", fortune=1)},
        {"this": Entity(this)},
        {"this": Entity(this), "attacker": plain, "direct_attacker": plain, "player": True,
         "damage": "minecraft:player_attack"},
    ][k])


MINE_TOOLS = [None, "wooden_pickaxe", "stone_pickaxe", "iron_pickaxe", "diamond_pickaxe", "netherite_pickaxe",
              "golden_pickaxe", "diamond_axe", "diamond_shovel", "diamond_hoe", "shears", "diamond_sword"]


def mine(out):
    """crates/horizon-items/src/mining.rs and items.rs over every block: on the ground, dry, no effects"""
    src = loot.JarSource(loot.DEFAULT_JAR)
    ids, tags = loot.pack_ids(loot.DEFAULT_JAR), loot.Tags(src)
    with open("build/pack/export/states.json") as f:
        states = json.load(f)
    facts, rec = {i["name"]: i for i in ids.ctx.core["items"]}, []
    for b in ids.ctx.core["blocks"]:
        st = states[b["default"]]
        for k, name in enumerate(MINE_TOOLS):
            t = facts["minecraft:" + name].get("tool") if name else None
            speed, correct = F(t["speed"]) if t else 1.0, False
            rules = [r for r in t["rules"] if b["name"] in tags.holders("block", r["blocks"])] if t else []
            speed = next((F(r["speed"]) for r in rules if r.get("speed") is not None), speed)
            correct = next((r["drops"] for r in rules if r.get("drops") is not None), False)
            hard, need = F(st["hard"]), st["f"] & 32      # SF_NEEDTOOL
            if hard == -1:
                p = 0.0
            elif hard == 0:
                p = math.inf
            else:
                p = F(F(speed / hard) / (30 if correct or not need else 100))
            # the file's own column is "drops with this"; the tool rule alone goes where Horizon's file has padding
            rec.append(struct.pack("<IIfIfI", b["default"], k, speed, correct or not need, p, 1 + correct))
    with open(out, "wb") as f:
        f.write(b"".join(rec))


def fixtures(out, where=None):
    """Horizon's own drops (tools/oracle2/src/client/loot.rs). rng there is the 48-bit state of the random. Left out:
    rolls of more than 8 stacks, which the files cut, and the mooshroom variants, which Horizon never matches.
    Bit 9 of the kind tells t_loot.s to add the facts the exporter assumes: a player breaks the block, cubes have
    size 1, damage without an attacker is generic. Bit 10: the file has the empty stacks of the splitter too."""
    where = where or os.environ.get("LOOT_FIXTURES", "build/fixtures2")
    src = loot.JarSource(loot.DEFAULT_JAR)
    ids = loot.pack_ids(loot.DEFAULT_JAR)
    names = sorted(src.names("loot_table"), key=str.encode)
    at = {h64(n): i for i, n in enumerate(names)}
    ents, rec = ids.ctx.regs["minecraft:entity_type"], []

    def rows(name, size):
        path = os.path.join(where, name)
        if not os.path.exists(path):
            print("SKIP fixture", path, file=sys.stderr)
            return
        with open(path, "rb") as f:
            data = f.read()
        yield from (data[i:i + size] for i in range(0, len(data), size))

    def put(table, kind, state, seed, n, rng, stacks, ent="minecraft:player"):
        rec.append(struct.pack("<IIiIIIII2Q", at[table], kind | 1 << 9, state, seed, ids.id("entity_type", ent), n, 0, 0, rng, 0))
        rec.append(stacks[:n * 12])
    for r in rows("loot_blocks.bin", 128):
        state, tool_, seed, n, rng, table = struct.unpack_from("<4I2Q", r)
        if n <= 8:
            put(table, [0, 1, 2, 10, 3, 4, 5][tool_], state, seed, n, rng, r[32:])
    for r in rows("loot_fill.bin", 408):
        table, seed, _, rng = struct.unpack_from("<Q2IQ", r)
        put(table, 1 << 8, -1, seed, 27, rng, r[24:])
    for r in rows("loot_entities.bin", 136):
        table, kind, seed, n, _, rng = struct.unpack_from("<Q4IQ", r)
        name = names[at[table]].split("/", 1)
        ent = "minecraft:" + name[1].split("/")[0]
        if n <= 8 and "mooshroom/variant" not in json.dumps(src.load("loot_table", names[at[table]])):
            put(table, [11, 12, 6, 7][kind] | 1 << 10, -1, seed, n, rng, r[32:], ent if ent in ents else "minecraft:player")
    with open(out, "wb") as f:
        f.write(b"".join(rec))


def main():
    if sys.argv[1] == "--mine":
        return mine(sys.argv[2])
    if sys.argv[1] == "--fixtures":
        return fixtures(sys.argv[2])
    hand = len(sys.argv) > 2
    src = loot.JarSource(loot.DEFAULT_JAR)
    if hand:
        with open(sys.argv[2]) as f:
            src = loot.OverlaySource(loot.DEFAULT_JAR, json.load(f))
    ref, out, count = Ref(src), [], 0
    blocks = {b["loot"]: b for b in ref.ids.ctx.core["blocks"] if "loot" in b}
    ents = set(ref.ids.ctx.regs["minecraft:entity_type"])

    def put(name, k, state, seed, ent, xoro, ctx, slots):
        rng = (Xoro if xoro else Legacy)(seed)
        got = ref.fill(name, rng, ctx) if slots else ref.roll(name, rng, ctx)
        out.append(struct.pack("<IIiIIIII2Q", ref.names.index(name) if slots else at, k | slots << 8, state, seed,
                               ref.ids.id("entity_type", ent), len(got), xoro, 0, *rng.state()))
        out.extend(map(ref.drop, got))
    for at, name in enumerate(ref.names):
        ent = "minecraft:" + name.split("/")[1] if name.startswith("minecraft:entities/") else "minecraft:player"
        ent = ent if ent in ents else "minecraft:player"
        for part in ("sheep", "chicken", "mooshroom"):
            if name.startswith(("minecraft:shearing/" + part, "minecraft:gameplay/" + part)):
                ent = "minecraft:" + part
        if hand:
            ent = "minecraft:sheep"
        states = [(-1, None)]
        if name in blocks:
            b = blocks[name]
            _, first, n, props = ref.ids.block(b["name"])
            states = [(s, (b["name"], {p: v[(s - first) // stride % len(v)] for p, v, stride in props}))
                      for s in sorted({b["default"]} | {first + i * n // 8 for i in range(8)})]
        for s, state in states:
            for k in range(13):
                for seed in range(40) if hand else (1, 12345) if name in blocks else (1, 2, 3, 77777):
                    ctx = context(k, ent)
                    ctx["state"] = state
                    put(name, k, s, seed, ent, int(seed % 10 == 3), ctx, 0)
                    count += 1
        if name.startswith("minecraft:chests/") or hand:
            for seed in range(1, 25):
                put(name, 0 if seed & 1 else 9, -1, seed, ent, int(seed > 16), context(0 if seed & 1 else 9, ent), 1)
                count += 1
    with open(sys.argv[1], "wb") as f:
        f.write(b"".join(out))
    print(count, "rolls", file=sys.stderr)


if __name__ == "__main__":
    main()
