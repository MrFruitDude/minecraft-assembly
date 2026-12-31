//! loot_blocks.bin, loot_fill.bin, loot_entities.bin, loot_xp.bin, mine_speed.bin: the layouts of docs/oracle/loot.md.
use crate::{data::Data, out::Out, world::Resources};
use horizon_core::{nbt::Tag, random::LegacyRandom};
use horizon_items::{
    items::{BlockLootRoll, ItemStack},
    mining::{DestroySpeedModifiers, destroy_progress, destroy_speed},
};
use horizon_protocol::registry::Builtin;
use horizon_world::{
    level::removal::{BreakExperience, break_experience},
    loot::{ContainerLootContext, EntityLootParams, LootDamage, LootData, LootEntity, LootPlace, LootStack, PackOverlay},
    registry::BlockStateId,
};
use serde_json::Value;
use std::{path::Path, sync::Arc};

/// FNV-1a 64.
pub fn h64(text: &str) -> u64 {
    text.bytes().fold(0xcbf2_9ce4_8422_2325, |h, b| (h ^ u64::from(b)).wrapping_mul(0x100_0000_01b3))
}

fn drop(out: &mut Out, item: u16, count: u32, damage: u32, components: usize, sum: u32) {
    out.u16(item);
    out.u16(count as u16);
    out.u16(damage as u16);
    out.u16(components as u16);
    out.u32(sum);
}
fn weight(id: &str, level: u32) -> u32 {
    (h64(id) as u32).wrapping_mul(level)
}

/// Drop of an item engine stack.
fn item_drop(out: &mut Out, data: &Data, s: &ItemStack) {
    let mut sum = 0u32;
    for (id, level) in s.enchantments().iter().chain(s.stored_enchantments()) {
        sum = sum.wrapping_add(weight(id, *level));
    }
    if let Some(potion) = s.data().and_then(|d| d.potion.as_ref()) {
        sum = sum.wrapping_add(h64(potion) as u32);
    }
    let components = match horizon_items::item_data::components_tag(0, s.data()) {
        Some(Tag::Compound(c)) => c.into_iter().filter(|(k, _)| k.to_string_lossy() != "minecraft:damage").count(),
        _ => 0,
    };
    drop(out, data.id(&s.item), s.count, s.damage, components, sum);
}
/// Drop of a table engine stack. A pending exploration map counts no component.
fn table_drop(out: &mut Out, data: &Data, s: &LootStack) {
    let mut sum = 0u32;
    for (id, level) in &s.enchantments {
        sum = sum.wrapping_add(weight(id, *level as u32));
    }
    if let Some(potion) = &s.potion {
        sum = sum.wrapping_add(h64(potion) as u32);
    }
    let components = usize::from(!s.enchantments.is_empty())
        + usize::from(s.potion.is_some())
        + usize::from(s.ominous_amplifier.is_some())
        + usize::from(!s.stew_effects.is_empty())
        + s.names.len()
        + s.components.len();
    drop(out, data.id(&s.item), s.count as u32, s.damage as u32, components, sum);
}

/// Table ids below `kind/`, sorted.
fn tables(root: &Path, kind: &str) -> Vec<String> {
    fn walk(dir: &Path, id: &str, all: &mut Vec<String>) {
        for entry in std::fs::read_dir(dir).unwrap() {
            let entry = entry.unwrap();
            let name = entry.file_name().into_string().unwrap();
            if entry.path().is_dir() {
                walk(&entry.path(), &format!("{id}/{name}"), all);
            } else if let Some(name) = name.strip_suffix(".json") {
                all.push(format!("{id}/{name}"));
            }
        }
    }
    let mut all = Vec::new();
    walk(&root.join("data/minecraft/loot_table").join(kind), &format!("minecraft:{kind}"), &mut all);
    all.sort();
    all
}

fn tool(name: &str, enchantment: Option<(&str, u32)>) -> ItemStack {
    let mut s = ItemStack::new(&format!("minecraft:{name}"), 1);
    if let Some((id, level)) = enchantment {
        s.data_mut().enchantments = vec![(Arc::from(id), level)];
    }
    s
}

fn blocks(data: &Data, res: &Resources, root: &Path, dir: &str) {
    let tools = [
        None,
        Some(tool("diamond_pickaxe", None)),
        Some(tool("diamond_pickaxe", Some(("minecraft:silk_touch", 1)))),
        Some(tool("diamond_pickaxe", Some(("minecraft:fortune", 1)))),
        Some(tool("diamond_pickaxe", Some(("minecraft:fortune", 3)))),
        Some(tool("shears", None)),
        None,
    ];
    // Location checks: the upper half stands above, the lower half below.
    let location = |c: &Value| {
        let half = c["predicate"]["block"]["state"]["half"].as_str()?;
        Some(match c["offsetY"].as_i64().unwrap_or(0) {
            1 => half == "upper",
            -1 => half == "lower",
            _ => false,
        })
    };
    let mut out = Out::default();
    let mut first = 0u32;
    while first < res.registry.len() as u32 {
        let name = res.registry.state(BlockStateId(first)).unwrap().name.clone();
        let count = (first..res.registry.len() as u32)
            .take_while(|i| res.registry.state(BlockStateId(*i)).unwrap().name == name)
            .count() as u32;
        let default = res.registry.default_state(&name).unwrap();
        if let Some(table) = res.items.block_loot_table(res.registry, default) {
            let path = table.trim_start_matches("minecraft:");
            let text = std::fs::read_to_string(root.join(format!("data/minecraft/loot_table/{path}.json")));
            let by_state = text.is_ok_and(|t| ["match_block", "block_state_property", "location_check"].iter().any(|k| t.contains(k)));
            let mut states = vec![default.0];
            if by_state {
                for k in 0..8 {
                    let s = first + k * count / 8;
                    if !states.contains(&s) {
                        states.push(s);
                    }
                }
            }
            for state in states {
                for (index, held) in tools.iter().enumerate() {
                    let seed = [1u32, 2, 12345][(state as usize + index) % 3];
                    let mut random = LegacyRandom::new(i64::from(seed));
                    let roll = BlockLootRoll {
                        location: Some(&location),
                        held: held.as_ref(),
                        explosion: (index == 6).then_some(4.0),
                        breaker: true,
                        ..Default::default()
                    };
                    let drops = res.items.block_drops(res.registry, BlockStateId(state), roll, &mut random, None);
                    let drops = res.items.split_stacks(drops);
                    out.u32(state);
                    out.u32(index as u32);
                    out.u32(seed);
                    out.u32(drops.len() as u32);
                    out.u64(random.state());
                    out.u64(h64(&table));
                    for i in 0..8 {
                        match drops.get(i) {
                            Some(s) => item_drop(&mut out, data, s),
                            None => out.fixed(&[], 12),
                        }
                    }
                }
            }
        }
        first += count;
    }
    out.save(dir, "loot_blocks.bin", 128);
}

fn fill(data: &Data, loot: &LootData, root: &Path, dir: &str) {
    let mut out = Out::default();
    let place = LootPlace {
        origin: Some([0.5, 64.5, 0.5]),
        biome: Some("minecraft:plains".into()),
        ..Default::default()
    };
    for table in tables(root, "chests") {
        for seed in 1..=8u32 {
            let mut random = LegacyRandom::new(i64::from(seed));
            let context = ContainerLootContext {
                biome: Some("minecraft:plains"),
                luck: 0.0,
                entity: None,
                place: Some(&place),
            };
            let items = loot.roll_container_with(&table, &mut random, context).unwrap();
            let mut slots = vec![None; 27];
            loot.place_container_loot(items, &mut slots, (0..27).collect(), &mut random);
            out.u64(h64(&table));
            out.u32(seed);
            out.u32(slots.iter().flatten().count() as u32);
            out.u64(random.state());
            for slot in &slots {
                match slot {
                    Some(s) => table_drop(&mut out, data, s),
                    None => out.fixed(&[], 12),
                }
            }
            out.fixed(&[], 60);
        }
    }
    out.save(dir, "loot_fill.bin", 408);
}

fn entities(data: &Data, loot: &LootData, res: &Resources, root: &Path, dir: &str) {
    let mut out = Out::default();
    let origin = Some([0.5, 64.5, 0.5]);
    for table in ["entities", "gameplay", "shearing"].iter().flat_map(|k| tables(root, k)) {
        let mut parts = table.trim_start_matches("minecraft:").split('/').skip(1);
        let kind = format!("minecraft:{}", parts.next().unwrap());
        // gameplay/ tables have no entity of their own: a player.
        let known = res.types.types.get(&kind).is_some();
        let mut this = LootEntity::new(if known { &kind } else { "minecraft:player" });
        this.position = origin;
        match kind.as_str() {
            "minecraft:sheep" => this.sheep = Some((parts.next().unwrap_or("white").to_owned(), false)),
            "minecraft:slime" | "minecraft:magma_cube" | "minecraft:sulfur_cube" => this.cube_size = Some(1),
            "minecraft:chicken" => this.chicken_variant = Some("minecraft:temperate".into()),
            _ => {}
        }
        for ctx in 0..4u32 {
            for seed in 1..=8u32 {
                let mut random = LegacyRandom::new(i64::from(seed));
                let killer = (ctx > 0).then(|| {
                    let mut e = LootEntity::new("minecraft:player");
                    e.position = origin;
                    e.equipment.push((
                        "mainhand".into(),
                        LootStack {
                            item: "minecraft:diamond_sword".into(),
                            count: 1,
                            enchantments: if ctx == 2 { vec![("minecraft:looting".into(), 3)] } else { vec![] },
                            damage: 0,
                            potion: None,
                            map: false,
                            exploration: None,
                            ominous_amplifier: None,
                            stew_effects: vec![],
                            names: vec![],
                            components: vec![],
                        },
                    ));
                    e
                });
                let mut this = this.clone();
                this.on_fire = ctx == 3;
                let params = EntityLootParams {
                    this,
                    damage: Some(LootDamage {
                        kind: if ctx > 0 { "minecraft:player_attack" } else { "minecraft:generic" }.into(),
                        source: killer.clone(),
                        direct: killer.clone(),
                        is_direct: Some(true),
                    }),
                    player: killer,
                    luck: 0.0,
                    origin,
                };
                let drops = loot.roll_entity(&table, &mut random, &params);
                out.u64(h64(&table));
                out.u32(ctx);
                out.u32(seed);
                out.u32(drops.len() as u32);
                out.u32(0);
                out.u64(random.state());
                for i in 0..8 {
                    match drops.get(i) {
                        Some(s) => table_drop(&mut out, data, s),
                        None => out.fixed(&[], 12),
                    }
                }
                out.u64(0);
            }
        }
    }
    out.save(dir, "loot_entities.bin", 136);
}

fn mining(res: &Resources, root: &Path, dir: &str) {
    let builtin = Builtin::load(&Builtin::find(root).expect("registries.json")).unwrap();
    let ids = builtin.get("minecraft:block").expect("block registry");
    let (mut xp, mut speed) = (Out::default(), Out::default());
    let tools = [
        "", "wooden_pickaxe", "stone_pickaxe", "iron_pickaxe", "diamond_pickaxe", "netherite_pickaxe",
        "golden_pickaxe", "diamond_axe", "diamond_shovel", "diamond_hoe", "shears", "diamond_sword",
    ]
    .map(|n| (!n.is_empty()).then(|| tool(n, None)));
    for id in 0..ids.names.len() as i32 {
        let name = ids.name(id).unwrap();
        let state = res.registry.default_state(name).unwrap();
        let facts = res.facts.get(state);
        if let Some(kind) = res.facts.experience.get(name) {
            let (k, min, max) = match *kind {
                BreakExperience::Uniform(min, max) => (0, min, max),
                BreakExperience::Constant(value) => (1, value, value),
                BreakExperience::Spawner => (2, 15, 43),
            };
            xp.u32(id as u32);
            xp.u32(k);
            xp.i32(min);
            xp.i32(max);
            xp.u32(break_experience(&mut LegacyRandom::new(7), Some(*kind)).unwrap_or(0));
            xp.u32(0);
        }
        for (index, held) in tools.iter().enumerate() {
            let held = held.as_ref();
            let tool_speed = res.items.mining_speed(held, name);
            let correct = res.items.has_correct_tool_for_drops(held, facts.requires_tool, name);
            let progress = destroy_progress(
                facts.hardness,
                correct,
                destroy_speed(tool_speed, &DestroySpeedModifiers::default()),
            );
            speed.u32(state.0);
            speed.u32(index as u32);
            speed.f32(tool_speed);
            speed.u32(u32::from(correct));
            speed.f32(progress);
            speed.u32(0);
        }
    }
    xp.save(dir, "loot_xp.bin", 24);
    speed.save(dir, "mine_speed.bin", 24);
}

pub fn dump(data: &Data, res: &Resources, root: &str, dir: &str) {
    let root = Path::new(root);
    let defaults = horizon_world::item_defaults::read(root).unwrap();
    let loot = LootData::load(root, &PackOverlay::NONE, &defaults).unwrap();
    blocks(data, res, root, dir);
    fill(data, &loot, root, dir);
    entities(data, &loot, res, root, dir);
    mining(res, root, dir);
}
