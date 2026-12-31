#!/usr/bin/env python3
"""A second reading of the trade rules for test/t_villager.s: walks the JSON of the player's jar the way
crates/horizon-client/src/merchant.rs does (offers_from_set, offer_from, apply_modifier) and writes what every trade
set gives to every villager type with a few world seeds, twice in a row from the same random sequence.

  python3 -I test/t_villager_ref.py OUT          OUT goes below build/

Record: char set[48], char type[32], i64 world seed, u32 which roll of the sequence, u32 offers, u64 random state
after it, second half; then per offer u32 first payment's item, count, bytes of components; second payment's item and
count; what it gives: item, count, bytes of components; most uses, experience, bits of the price multiplier, 0; then
the two component compounds as NBT, each filled up with zeros to 4 bytes.
"""
import hashlib
import os
import re
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, "../tools/pack"))
import loot  # noqa: E402
from t_loot_ref import F, M64, Ref, Stack, Xoro, full  # noqa: E402

TYPES = ["plains", "desert", "jungle", "savanna", "snow", "swamp", "taiga"]
SEEDS = [1, 42, -7046029254386353131]
SOURCE = os.path.join(HERE, "../reference/horizon/crates/horizon-client-render/src/block_entity_render.rs")


def dyes():
    text = open(SOURCE).read()
    text = text[re.search(r"\bDYES\b[^=]*=", text).end():]
    got = re.findall(r'\(\s*"\w+",\s*0x([0-9a-fA-F_]+)', text[:text.index("];")])
    assert len(got) == 16
    return [int(g.replace("_", ""), 16) & 0xFFFFFF for g in got]


def sequence(seed, name):
    """merchant.rs sequence_random; seed_from_hash is the MD5 of the name, big-endian halves"""
    a, b = struct.unpack(">2Q", hashlib.md5(name.encode()).digest())
    lo = (seed ^ 0x6A09E667F3BCC909) & M64
    x = Xoro(0)
    x.a, x.b = Xoro.mix(lo ^ a), Xoro.mix((lo + 0x9E3779B97F4A7C15 & M64) ^ b)
    return x


class I(int):
    """an NBT int"""


def nbt(v):
    """payload of a value: compounds sorted by key, everything big-endian"""
    if isinstance(v, dict):
        return b"".join(bytes([kind(v[k])]) + s16(k) + nbt(v[k]) for k in sorted(v, key=str.encode)) + b"\0"
    if isinstance(v, list):
        return bytes([kind(v[0])]) + struct.pack(">i", len(v)) + b"".join(map(nbt, v))
    return struct.pack(">i", v) if isinstance(v, I) else s16(v)


def s16(s):
    return struct.pack(">H", len(s)) + s.encode()


def kind(v):
    return 10 if isinstance(v, dict) else 9 if isinstance(v, list) else 3 if isinstance(v, I) else 8


def blob(comps):
    return b"\x0a\0\0" + nbt(comps) if comps else b""


class Trades:
    def __init__(self):
        self.ref = Ref(loot.JarSource(loot.DEFAULT_JAR))
        self.dyes = dyes()
        self.allench = sorted(self.ref.ench, key=str.encode)

    def int(self, v):
        if isinstance(v, dict):
            t = full(v["type"])
            if t == "minecraft:uniform":
                return self.ref.between(int(v["min"]), int(v["max"]))
            if t == "minecraft:add":
                return sum(self.int(x) for x in v["inputs"])
            if t == "minecraft:binomial":
                n, p = self.int(v["n"]), F(v["p"])
                return sum(self.rng.float() < p for _ in range(n))
            assert t == "minecraft:constant", t
            return v["value"]
        return int(v)

    def roll(self, name, kind, rng):
        self.rng = self.ref.rng = rng
        self.kind = "minecraft:" + kind
        s = self.ref.file("trade_set", name)
        left, out = list(self.ref.tags.members("villager_trade", s["trades"])), []
        amount = self.int(s["amount"])
        assert not s.get("allow_duplicates")
        while len(out) < amount and left:
            o = self.offer(self.ref.file("villager_trade", left.pop(rng.bound(len(left)))))
            if o:
                out.append(o)
        return out

    def offer(self, t):
        p = t.get("merchant_predicate")
        if p:
            want = p["predicate"]["minecraft:predicates"]["minecraft:villager/variant"]
            if self.kind not in (want if isinstance(want, list) else [want]):
                return None
        st = Stack(full(t["gives"]["id"]), t["gives"].get("count", 1))
        more, mods = 0, t.get("given_item_modifier", [])
        for m in mods if isinstance(mods, list) else [mods]:
            extra = self.modify(m, st)
            if extra is None:
                return None
            more += extra
        if "double_trade_price_enchantments" in t and st.item == "minecraft:enchanted_book":
            if set(st.ench) & set(self.ref.holders("enchantment", t["double_trade_price_enchantments"])):
                more *= 2
        a = self.cost(t["wants"], more)
        b = self.cost(t["additional_wants"], 0) if "additional_wants" in t else ("", 0, {})
        if a[1] < 1 or "additional_wants" in t and b[1] < 1:
            return None
        uses, xp = self.int(t.get("max_uses", 4)), self.int(t.get("xp", 1))
        comps = dict(st.comps)
        if st.ench:
            key = "stored_enchantments" if st.item == "minecraft:enchanted_book" else "enchantments"
            comps["minecraft:" + key] = {e: I(n) for e, n in st.ench.items()}
        return a, b, (st.item, st.count, comps), max(1, uses), max(0, xp), F(t.get("reputation_discount", 0))

    def cost(self, w, more):
        n = self.int(w.get("count", 1)) + more
        assert set(w) <= {"id", "count", "components"}
        return full(w["id"]), max(0, min(self.ref.facts[full(w["id"])]["max"], n)), w.get("components", {})

    def pool(self, o):
        return self.allench if o is None else self.ref.holders("enchantment", o)

    def modify(self, m, st):
        t = full(m["type"]).split(":")[1]
        if t == "enchant_with_levels":
            n = self.int(m["levels"])
            got = self.ref.select(st.item, n, self.pool(m.get("options")))
            self.ref.book(st)
            for e, lv in got:
                st.ench[e] = max(st.ench.get(e, 0), lv)
            return n if m.get("include_additional_cost_component") else 0
        if t == "enchant_randomly":
            assert st.item == "minecraft:book" or m.get("only_compatible") is False
            opts = self.pool(m.get("options"))
            e = opts[self.rng.bound(len(opts))]
            most = self.ref.ench[e]["max_level"]
            lv = 1 if most <= 1 else 1 + self.rng.bound(most)
            self.ref.book(st)
            st.ench[e] = lv
            return 2 + self.rng.bound(5 + lv * 10) + 3 * lv if m.get("include_additional_cost_component") else 0
        if t == "filtered":
            f = m["item_filter"]
            have = {"minecraft:enchantments": st.ench and st.item != "minecraft:enchanted_book",
                    "minecraft:stored_enchantments": st.ench and st.item == "minecraft:enchanted_book",
                    "minecraft:dyed_color": "minecraft:dyed_color" in st.comps, "minecraft:map_id": False}
            ok = f.get("items", st.item) == st.item and all(have[k] for k in f.get("predicates", {}))
            return 0 if ok or full(m.get("on_fail", {}).get("type", "x")) != "minecraft:discard" else None
        if t == "discard":
            return None
        if t == "set_potion":
            st.comps["minecraft:potion_contents"] = {"potion": full(m["id"])}
        elif t == "set_random_potion":
            opts = self.ref.tags.members("potion", m["options"])
            st.comps["minecraft:potion_contents"] = {"potion": opts[self.rng.bound(len(opts))]}
        elif t == "set_random_dyes":
            n = self.int(m["number_of_dyes"])
            if n > 0:
                got = [self.dyes[self.rng.bound(16)] for _ in range(n)]
                parts = [[c >> s & 255 for s in (16, 8, 0)] for c in got]
                mean = [sum(p[i] for p in parts) // n for i in range(3)]
                bright = F(F(sum(map(max, parts))) / F(n))
                c = 0
                for v in mean:
                    c = c << 8 | int(F(F(v * bright) / F(max(mean))))
                st.count, st.comps["minecraft:dyed_color"] = 1, I(c)
        elif t == "set_stew_effect":
            e = m["effects"][self.rng.bound(len(m["effects"]))]
            now = full(e["type"]).split(":")[1] in ("saturation", "instant_health", "instant_damage")
            n = self.int(e["duration"]) * (1 if now else 20)
            st.comps["minecraft:suspicious_stew_effects"] = [
                {"id": full(e["type"]), **({} if n == 160 else {"duration": I(n)})}]
        else:
            assert t == "exploration_map", t        # finds nothing: the stack stays as it is
        return 0


def main():
    t, out, n, kinds = Trades(), [], 0, set()

    def item(name):
        return t.ref.ids.id("item", name) if name else 0

    for name in sorted(t.ref.src.names("trade_set"), key=str.encode):
        name = name.split(":")[1]
        seq = t.ref.file("trade_set", name)["random_sequence"]
        for kind in TYPES:
            for seed in SEEDS:
                rng = sequence(seed, full(seq))
                for again in range(2):
                    got = t.roll(name, kind, rng)
                    out.append(struct.pack("<48s32sqII2Q", name.encode(), b"minecraft:" + kind.encode(), seed, again,
                                           len(got), *rng.state()))
                    for a, b, r, uses, xp, mult in got:
                        ca, cr = blob(a[2]), blob(r[2])
                        kinds |= set(r[2])
                        out.append(struct.pack("<10IfI", item(a[0]), a[1], len(ca), item(b[0]), b[1], item(r[0]), r[1],
                                               len(cr), uses, xp, mult, 0))
                        out += [c + bytes(-len(c) % 4) for c in (ca, cr)]
                        n += 1
    with open(sys.argv[1], "wb") as f:
        f.write(b"".join(out))
    print(n, "offers with", ", ".join(sorted(kinds)), file=sys.stderr)


if __name__ == "__main__":
    main()
