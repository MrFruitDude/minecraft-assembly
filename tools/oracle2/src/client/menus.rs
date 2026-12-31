//! menu_all.bin: random click sequences over the workstation menus, the whole menu after each click.
//! menu_clicks.bin: the layout docs/oracle/menu.md asks for (nine menus, states of 92 stacks).
use crate::{
    data::{Below, Data, stack},
    out::Out,
    recipes::grid_for,
};
use horizon_client::{
    items::ItemStack,
    menu::{Input, Kind, Menu},
};
use horizon_core::random::XoroshiroRandom;

const POOL: [&str; 34] = [
    "stone", "cobblestone", "oak_planks", "stick", "coal", "torch", "dirt", "iron_ingot",
    "gold_ingot", "diamond", "raw_iron", "beef", "bread", "apple", "arrow", "egg", "snowball",
    "ender_pearl", "bucket", "lava_bucket", "water_bucket", "iron_sword", "diamond_pickaxe", "bow",
    "shield", "iron_helmet", "iron_chestplate", "iron_leggings", "iron_boots", "elytra",
    "carved_pumpkin", "shulker_box", "lapis_lazuli", "blaze_powder",
];
/// (name of Horizon's menu, MK_* of parity.inc, rows, sequences)
const MENUS: [(&str, u32, u32, usize); 7] = [
    ("inventory", 0, 0, 10),
    ("stonecutter", 9, 0, 16),
    ("anvil", 10, 0, 12),
    ("enchanting", 11, 0, 8),
    ("brewing", 12, 0, 12),
    ("grindstone", 13, 0, 12),
    ("smithing", 14, 0, 12),
];
const STEPS: usize = 24;

struct Click(i32, i32, Option<Input>);

fn random_stack(d: &Data, rng: &mut XoroshiroRandom) -> ItemStack {
    let item = format!("minecraft:{}", POOL[rng.below(POOL.len() as i32) as usize]);
    let mut s = stack(&item, 1, 0);
    let max = horizon_client::menu::item_max_stack(None, &d.items, &s) as i32;
    s.count = match rng.below(3) {
        0 => max,
        _ => 1 + rng.below(max),
    } as u32;
    let wear = d.items.stack_max_damage(&s) as i32;
    if wear > 0 && rng.below(2) == 0 {
        s.damage = rng.below(wear) as u32;
    }
    s
}

/// One click, or a whole drag.
fn clicks(menu: &Menu, creative: bool, rng: &mut XoroshiroRandom) -> Vec<Click> {
    let n = menu.slot_count() as i32;
    let own = n - 36;
    // The menu's own slots are picked more often than their share.
    let slot = |rng: &mut XoroshiroRandom| match rng.below(5) {
        0 | 1 => rng.below(own.max(1)),
        _ => rng.below(n),
    };
    let s = slot(rng);
    match rng.below(20) {
        0..=6 => vec![Click(s, rng.below(2), Some(Input::Pickup))],
        7 => vec![Click(-999, rng.below(2), Some(Input::Pickup))],
        8..=11 => vec![Click(s, rng.below(2), Some(Input::QuickMove))],
        12 | 13 => {
            let b = rng.below(10);
            vec![Click(s, if b == 9 { 40 } else { b }, Some(Input::Swap))]
        }
        14 if creative => vec![Click(s, 2, Some(Input::Clone))],
        14 | 15 => vec![Click(s, rng.below(2), Some(Input::Throw))],
        16 => vec![Click(s, 0, Some(Input::PickupAll))],
        _ => {
            let ty = rng.below(if creative { 3 } else { 2 });
            let mut out = vec![Click(-999, ty << 2, Some(Input::QuickCraft))];
            for _ in 0..1 + rng.below(6) {
                out.push(Click(slot(rng), ty << 2 | 1, Some(Input::QuickCraft)));
            }
            out.push(Click(-999, ty << 2 | 2, Some(Input::QuickCraft)));
            out
        }
    }
}

pub fn dump(d: &Data, dir: &str) {
    let env = d.env();
    let mut rng = XoroshiroRandom::new(779);
    let mut out = Out::default();
    let mut names: Vec<&String> = d.recipes.crafting.iter().map(|(n, _)| n).collect();
    names.sort();
    let (mut case, mut errors) = (0u32, 0);
    for (name, mk, rows, count) in MENUS {
        for sequence in 0..count {
            let mut menu = Menu::new(Kind::parse(name).unwrap());
            menu.creative = sequence % 5 == 4;
            let creative = menu.creative;
            let n = menu.slot_count();
            for i in 0..n {
                // Results come from the menu itself.
                if menu.is_result(i) || rng.below(5) < 2 {
                    continue;
                }
                let s = random_stack(d, &mut rng);
                if menu.slot_holds(&env, i, &s) > 0 && i >= first_own(name) {
                    menu.set_slot(&env, i, Some(s));
                }
            }
            if let Some(size) = match name {
                "inventory" => Some(2),
                _ => None,
            } {
                let grid = loop {
                    let at = rng.below(names.len() as i32) as usize;
                    if let Some(g) = grid_for(d, names[at], size, &mut rng) {
                        break g;
                    }
                };
                for (i, mut s) in grid.into_iter().enumerate() {
                    if let Some(s) = &mut s {
                        let max = horizon_client::menu::item_max_stack(None, &d.items, s);
                        s.count = 1 + rng.below(max.min(12) as i32) as u32;
                    }
                    menu.set_slot(&env, 1 + i, s);
                }
            }
            if rng.below(3) == 0 {
                menu.carried = Some(random_stack(d, &mut rng));
            }
            menu.settle(&env);
            let mut step = 0;
            let mut row = |menu: &mut Menu, c: &Click, error: bool| {
                let start = out.0.len();
                out.u32(case);
                out.u32(step);
                out.u32(mk);
                out.u32(rows);
                out.i32(c.0);
                out.i32(c.1);
                out.i32(c.2.map_or(-1, |i| i as i32));
                out.u32(u32::from(creative) | u32::from(error) << 1);
                out.u32(n as u32);
                out.u32(menu.dropped.len() as u32);
                for i in 0..4 {
                    d.stack(&mut out, menu.dropped.get(i));
                }
                d.stack(&mut out, menu.carried.as_ref());
                for i in 0..10 {
                    out.i32(menu.data.get(i).copied().unwrap_or(0));
                }
                out.u64(0);
                for i in 0..90 {
                    d.stack(&mut out, if i < n { menu.slot(i) } else { None });
                }
                assert_eq!(out.0.len() - start, 848);
                menu.dropped.clear();
                menu.drops.clear();
                step += 1;
            };
            menu.dropped.clear();
            row(&mut menu, &Click(-1, 0, None), false);
            let mut done = 0;
            'run: while done < STEPS {
                let list = if name == "stonecutter" && rng.below(4) == 0 {
                    vec![Click(rng.below(6), 0, None)]
                } else {
                    clicks(&menu, creative, &mut rng)
                };
                for c in list {
                    let failed = match c.2 {
                        None => {
                            menu.button(&env, c.0);
                            false
                        }
                        Some(input) => menu.click(&env, c.0, c.1, input).is_err(),
                    };
                    row(&mut menu, &c, failed);
                    done += 1;
                    if failed {
                        errors += 1;
                        break 'run;
                    }
                }
            }
            case += 1;
        }
    }
    println!("menu: {case} sequences, {errors} ended by an exception");
    out.save(dir, "menu_all.bin", 848);
    requested(d, dir);
}

/// The first slot filled at random: a crafting grid is filled from a recipe instead.
fn first_own(name: &str) -> usize {
    match name {
        "inventory" => 5,
        _ => 0,
    }
}

/// The generator's usual items (docs/oracle/menu.md asks for the list of Horizon's own harness).
const COMMON: [&str; 57] = [
    "stone", "dirt", "cobblestone", "oak_planks", "stick", "coal", "iron_ingot", "diamond",
    "apple", "bread", "oak_log", "sand", "bucket", "water_bucket", "lava_bucket", "ender_pearl",
    "snowball", "egg", "white_wool", "iron_helmet", "diamond_chestplate", "leather_leggings",
    "iron_boots", "shield", "carved_pumpkin", "elytra", "turtle_helmet", "iron_sword",
    "diamond_pickaxe", "bow", "shulker_box", "red_shulker_box", "raw_iron", "potato", "beef",
    "chicken", "sticky_piston", "blaze_rod", "lava_bucket", "oak_sapling", "white_dye", "red_dye",
    "torch", "crafting_table", "furnace", "chest", "glass_bottle", "nether_wart", "blaze_powder",
    "redstone", "gunpowder", "sugar", "potion", "splash_potion", "lingering_potion",
    "fermented_spider_eye", "dragon_breath",
];
/// The component sets a stack may carry: codes 1, 2 and 3 of the record.
const COMPONENTS: [&str; 3] = [
    "\"minecraft:custom_name\":\"Bob\"",
    "\"minecraft:enchantments\":{\"minecraft:binding_curse\":1}",
    "\"minecraft:potion_contents\":{potion:\"minecraft:water\"}",
];

fn with_components(d: &Data, item: &str, code: usize) -> ItemStack {
    let text = format!("{{id:\"{item}\",count:1,components:{{{}}}}}", COMPONENTS[code - 1]);
    horizon_client::item_data::parse_stack_in(&text, &d.items.component_defaults).unwrap().unwrap()
}

/// 0 none besides damage, 1 to 3 of COMPONENTS, 65535 anything else.
fn code(d: &Data, s: &ItemStack) -> u16 {
    if s.extra.is_none() {
        return 0;
    }
    let mut bare = s.clone();
    (bare.count, bare.damage) = (1, 0);
    let text = |s: &ItemStack| horizon_client::item_data::canon_stack(Some(s));
    let own = text(&bare);
    if own == text(&stack(&s.item, 1, 0)) {
        return 0;
    }
    (1..=3).find(|c| own == text(&with_components(d, &s.item, *c))).map_or(65535, |c| c as u16)
}

fn requested_stack(d: &Data, all: &[std::sync::Arc<str>], rng: &mut XoroshiroRandom) -> ItemStack {
    let item = if rng.below(100) < 85 {
        format!("minecraft:{}", COMMON[rng.below(COMMON.len() as i32) as usize])
    } else {
        all[rng.below(all.len() as i32) as usize].to_string()
    };
    let worn = ["_helmet", "_chestplate", "_leggings", "_boots", "elytra", "carved_pumpkin", "shield"];
    let mut s = stack(&item, 1, 0);
    if rng.below(7) == 0 {
        let mut codes = vec![1];
        if worn.iter().any(|w| item.ends_with(w)) {
            codes.push(2);
        }
        if item.ends_with("potion") {
            codes.push(3);
        }
        s = with_components(d, &item, codes[rng.below(codes.len() as i32) as usize]);
    }
    let max = horizon_client::menu::item_max_stack(None, &d.items, &s) as i32;
    s.count = match rng.below(7) {
        0 | 1 => 1,
        2 => 2.min(max),
        3 | 4 => max,
        5 => (max - 1).max(1),
        _ => 1 + rng.below(max),
    } as u32;
    let wear = d.items.stack_max_damage(&s) as i32;
    if wear > 1 && rng.below(10) < 3 {
        s.damage = 1 + rng.below(wear - 1) as u32;
    }
    s
}

/// 16 clicks: single ones and whole or broken drags.
fn requested_clicks(n: i32, result: Option<i32>, rng: &mut XoroshiroRandom) -> Vec<[i32; 3]> {
    let slot = |rng: &mut XoroshiroRandom| match rng.below(100) {
        0..=7 => -999,
        8 => n,
        _ => {
            let at = rng.below(n + if result.is_some() { 2 } else { 0 });
            if at >= n { result.unwrap() } else { at }
        }
    };
    let mut out = Vec::new();
    while out.len() < 16 {
        let s = slot(rng);
        match rng.below(16) {
            0..=4 => out.push([s, rng.below(2), 0]),
            5..=7 => out.push([s, rng.below(2), 1]),
            8 | 9 => {
                let b = rng.below(10);
                out.push([s, if b == 9 { 40 } else { b }, 2]);
            }
            10 => out.push([s, 2, 3]),
            11 | 12 => out.push([s, rng.below(2), 4]),
            13 => out.push([s, 0, 6]),
            _ => {
                let kind = rng.below(3) << 2;
                out.push([-999, kind, 5]);
                for _ in 0..2 + rng.below(4) {
                    out.push([rng.below(n), kind | 1, 5]);
                }
                out.push(if rng.below(6) == 0 { [s, 0, 0] } else { [-999, kind | 2, 5] });
            }
        }
    }
    out.truncate(16);
    out
}

fn requested(d: &Data, dir: &str) {
    const RECORDS: usize = 420;
    const NAMES: [(&str, u32, u32); 14] = [
        ("inventory", 0, 0), ("crafting", 1, 0), ("chest1", 2, 1), ("chest2", 2, 2),
        ("chest3", 2, 3), ("chest4", 2, 4), ("chest5", 2, 5), ("chest6", 2, 6),
        ("furnace", 3, 0), ("blast_furnace", 4, 0), ("smoker", 5, 0), ("dispenser", 6, 0),
        ("hopper", 7, 0), ("shulker", 8, 0),
    ];
    let env = d.env();
    let mut rng = XoroshiroRandom::new(26);
    let all: Vec<_> = d
        .all_items()
        .into_iter()
        .filter(|i| !i.contains("bundle") && !i.ends_with("_spawn_egg"))
        .collect();
    let mut recipes: Vec<&String> = d.recipes.crafting.iter().map(|(n, _)| n).collect();
    recipes.sort();
    let mut out = Out::default();
    let mut refused = 0;
    let hook = std::panic::take_hook();
    std::panic::set_hook(Box::new(|_| ()));
    for record in 0..RECORDS {
        let (name, mk, rows) = NAMES[record % NAMES.len()];
        let mut menu = Menu::new(Kind::parse(name).unwrap());
        menu.creative = record / NAMES.len() % 4 == 3;
        menu.selected = rng.below(9) as usize;
        let n = menu.slot_count();
        let density = [25, 50, 95][rng.below(3) as usize];
        for i in 0..n {
            if menu.is_result(i) || rng.below(100) >= density {
                continue;
            }
            let s = requested_stack(d, &all, &mut rng);
            if menu.slot_holds(&env, i, &s) > 0 {
                menu.set_slot(&env, i, Some(s));
            }
        }
        if mk != 0 && rng.below(2) == 0 {
            menu.set_player_item(40, Some(requested_stack(d, &all, &mut rng)));
        }
        if mk < 2 && rng.below(3) > 0 {
            let size = 2 + mk as usize;
            let grid = loop {
                let at = rng.below(recipes.len() as i32) as usize;
                if let Some(g) = grid_for(d, recipes[at], size, &mut rng) {
                    break g;
                }
            };
            for (i, mut s) in grid.into_iter().enumerate() {
                if let Some(s) = &mut s {
                    let max = horizon_client::menu::item_max_stack(None, &d.items, s) as i32;
                    s.count = 1 + rng.below(max.min(5)) as u32;
                }
                menu.set_slot(&env, 1 + i, s);
            }
        }
        if rng.below(3) == 0 {
            menu.carried = Some(requested_stack(d, &all, &mut rng));
        }
        menu.settle(&env);
        let result = match mk {
            0 | 1 => Some(0),
            3..=5 => Some(2),
            _ => None,
        };
        let state = |menu: &Menu, out: &mut Out| {
            let mut put = |s: Option<&ItemStack>| match s.filter(|s| s.count > 0) {
                None => out.u64(0),
                Some(s) => {
                    out.u16(d.id(&s.item));
                    out.u16(s.count as u16);
                    out.u16(s.damage as u16);
                    out.u16(code(d, s));
                }
            };
            for i in 0..90 {
                put(if i < n { menu.slot(i) } else { None });
            }
            put(menu.carried.as_ref());
            put(if mk == 0 { None } else { menu.player_item(40) });
        };
        let (mut clicks, mut drops, mut states) = (Out::default(), Out::default(), Out::default());
        state(&menu, &mut states);
        for [slot, button, mode] in requested_clicks(n as i32, result, &mut rng) {
            menu.dropped.clear();
            menu.drops.clear();
            let before = menu.clone();
            let input = [
                Input::Pickup, Input::QuickMove, Input::Swap, Input::Clone, Input::Throw,
                Input::QuickCraft, Input::PickupAll,
            ][mode as usize];
            let fine = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| {
                menu.click(&env, slot, button, input).is_ok()
            }))
            .unwrap_or(false);
            if !fine {
                menu = before;
                refused += 1;
            }
            clicks.i16(slot as i16);
            clicks.i16(button as i16);
            clicks.i16(mode as i16);
            clicks.i16(if fine { 0 } else { -1 });
            drops.u32(menu.dropped.len() as u32);
            drops.u32(menu.dropped.iter().map(|s| s.count).sum());
            drops.u32(menu.dropped.first().map_or(0, |s| u32::from(d.id(&s.item))));
            drops.u32(0);
            state(&menu, &mut states);
        }
        out.u32(mk);
        out.u32(rows);
        out.u32(u32::from(menu.creative));
        out.u32(n as u32);
        out.u32(menu.selected as u32);
        out.fixed(&[], 12);
        out.fixed(&clicks.0, 128);
        out.fixed(&drops.0, 256);
        out.fixed(&states.0, 17 * 736);
    }
    std::panic::set_hook(hook);
    println!("menu: {RECORDS} requested records, {refused} clicks refused");
    out.save(dir, "menu_clicks.bin", 12928);
}
