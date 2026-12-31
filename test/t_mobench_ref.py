#!/usr/bin/env python3
"""What test/t_mobench.s compares src/mobench.s with: the enchantment providers of the player's jar, read as JSON and
drawn with the reference of t_loot_ref.py (crates/horizon-items/src/enchant.rs, enchant_from_provider and select).

  python3 -I test/t_mobench_ref.py OUT      OUT goes below build/

Record, 96 bytes: u32 seed, item, f32 special multiplier, u32 provider (ME_* of mobench.s), n, 0;
{u32 enchantment, i32 level}[8]; u64 state the random is left in.
"""
import os
import struct
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import t_loot_ref as L  # noqa: E402

PROVIDERS = ["mob_spawn_equipment", "pillager_spawn_crossbow", "raid/pillager_post_wave_3", "raid/pillager_post_wave_5",
             "raid/vindicator", "raid/vindicator_post_wave_5", "enderman_loot_drop"]
ITEMS = ["bow", "crossbow", "iron_sword", "iron_shovel", "golden_sword", "trident", "stone_sword", "iron_axe",
         "leather_boots", "golden_leggings", "chainmail_chestplate", "iron_helmet", "diamond_boots", "diamond_axe",
         "turtle_helmet", "stick"]


def main():
    src = L.loot.JarSource(L.loot.DEFAULT_JAR)
    ref, out = L.Ref(src), []
    pool = None
    for which, name in enumerate(PROVIDERS):
        p = src.load("enchantment_provider", "minecraft:" + name)
        for k, item in enumerate(ITEMS):
            item = "minecraft:" + item
            for n in range(60 if which == 0 else 2):
                seed = (n * 7919 + k * 104729 + which * 31 + 1) * 0x9E37 & 0x7FFFFFFF
                special = L.F((n % 5) / 4)
                rng = L.Legacy(seed)
                ref.start(rng, {})
                if p["type"] == "minecraft:single":
                    got = [(L.full(p["enchantment"]), p["level"])]
                else:
                    pool = pool or ref.holders("enchantment", p["enchantments"])
                    top = p["min_cost"] + int(L.F(special * p["max_cost_span"]))
                    cost = p["min_cost"] + rng.bound(top - p["min_cost"] + 1)
                    got = ref.select(item, cost, pool)
                flat = [x for e, lv in got for x in (ref.ids.id("enchantment", e), lv)]
                out.append(struct.pack("<IIfIII", seed, ref.ids.id("item", item), special, which, len(got), 0)
                           + struct.pack("<16i", *flat, *[0] * (16 - len(flat))) + struct.pack("<Q", rng.s))
    with open(sys.argv[1], "wb") as f:
        f.write(b"".join(out))


if __name__ == "__main__":
    main()
