//! recipe_*.bin and furnace_ticks.bin.
use crate::{
    data::{Below, Data, stack},
    out::Out,
};
use horizon_client::{
    containers::{Furnace, FurnaceKind},
    crafting::{Crafter, CraftingRemainder, Ingredient, Recipe, Special},
    furnace::FurnaceCooking,
    items::ItemStack,
    menu::{Kind, Menu, place::PostPlace},
    stations::Smithing,
};
use horizon_core::random::XoroshiroRandom;

type Grid = Vec<Option<ItemStack>>;

/// Members of an ingredient in a stable order.
pub fn members(i: &Ingredient) -> Vec<String> {
    let mut all: Vec<String> = i.items.iter().cloned().collect();
    all.sort();
    all
}

/// One grid the recipe should accept, `None` when it cannot be placed in `size` x `size`.
pub fn grid_for(d: &Data, id: &str, size: usize, rng: &mut XoroshiroRandom) -> Option<Grid> {
    let place = d.recipes.placement(id)?;
    if place.impossible() {
        return None;
    }
    let mut grid: Grid = vec![None; size * size];
    let mut pick = |slot: i32| {
        (slot >= 0).then(|| {
            let all = members(&place.ingredients[slot as usize]);
            stack(&all[rng.below(all.len() as i32) as usize], 1, 0)
        })
    };
    if let Some((w, h)) = place.shaped {
        if w > size || h > size {
            return None;
        }
        let cells: Vec<_> = place.slots.iter().map(|s| pick(*s)).collect();
        let (ox, oy) = (
            rng.below((size - w + 1) as i32) as usize,
            rng.below((size - h + 1) as i32) as usize,
        );
        let mirror = rng.below(2) == 1;
        for y in 0..h {
            for x in 0..w {
                let from = if mirror { w - 1 - x } else { x };
                grid[(y + oy) * size + x + ox] = cells[y * w + from].clone();
            }
        }
    } else {
        // A transmuting recipe lists its most materials; two are enough.
        let n = place.slots.len().min(size * size);
        if n < place.slots.len() {
            return None;
        }
        let cells: Vec<_> = place.slots.iter().map(|s| pick(*s)).collect();
        let shift = rng.below((size * size) as i32) as usize;
        for (i, c) in cells.into_iter().enumerate() {
            grid[if n == 9 { i } else { (i + shift) % (size * size) }] = c;
        }
    }
    Some(grid)
}

/// rc_grid.bin, 200 bytes.
fn craft(d: &Data, out: &mut Out, grid: &Grid) {
    let found = d
        .recipes
        .find_with_dimensions(&d.context, Crafter::NOBODY, grid, 3, 3, 3, &|_| None);
    let rest = found.as_ref().map(|f| {
        d.recipes
            .remainders(&d.context, f.0, grid, 3, &|s| d.items.crafting_remainder(s))
    });
    out.i32(found.as_ref().map_or(-1, |f| d.recipe(f.0)));
    out.u32(found.as_ref().map_or(0, |f| u32::from(d.id(&f.1.item))));
    out.i32(found.as_ref().map_or(0, |f| f.1.count as i32));
    out.i32(found.as_ref().map_or(0, |f| f.1.damage as i32));
    grid.iter().for_each(|s| out.u32(s.as_ref().map_or(0, |s| u32::from(d.id(&s.item)))));
    grid.iter().for_each(|s| out.i32(s.as_ref().map_or(0, |s| s.count as i32)));
    grid.iter().for_each(|s| out.i32(s.as_ref().map_or(0, |s| s.damage as i32)));
    let rest: Vec<_> = (0..9).map(|i| rest.as_ref().and_then(|r| r.get(i).cloned().flatten())).collect();
    rest.iter().for_each(|s| out.u32(s.as_ref().map_or(0, |s| u32::from(d.id(&s.item)))));
    rest.iter().for_each(|s| out.i32(s.as_ref().map_or(0, |s| s.count as i32)));
    out.u32(0);
}

fn max_stack(d: &Data, s: &ItemStack) -> i32 {
    horizon_client::menu::item_max_stack(None, &d.items, s) as i32
}

/// rc_place.bin, 1024 bytes.
fn place(d: &Data, dir: &str, names: &[String], all: &[std::sync::Arc<str>]) {
    let mut out = Out::default();
    let mut rng = XoroshiroRandom::new(780);
    let env = d.env();
    let names: Vec<_> = names
        .iter()
        .filter(|n| d.recipes.placement(n).is_some_and(|p| !p.impossible()))
        .collect();
    let some = |rng: &mut XoroshiroRandom, item: &str| {
        let mut s = stack(item, 1, 0);
        s.count = 1 + rng.below(max_stack(d, &s)) as u32;
        s
    };
    for case in 0..1200 {
        let size = if case % 3 == 2 { 2 } else { 3 };
        let (name, own) = loop {
            let name = names[rng.below(names.len() as i32) as usize];
            if let Some(g) = grid_for(d, name, size, &mut rng) {
                break (name, g);
            }
        };
        let wanted = d.recipes.placement(name).unwrap().ingredients;
        let mut menu = Menu::new(if size == 3 { Kind::Crafting } else { Kind::Inventory });
        menu.creative = rng.below(4) == 0;
        menu.selected = rng.below(9) as usize;
        let mut order: Vec<usize> = (0..36).collect();
        for i in (1..36).rev() {
            order.swap(i, rng.below(i as i32 + 1) as usize);
        }
        for (n, slot) in order.into_iter().take(24).enumerate() {
            // Every fifth inventory holds one of the ingredients only, so many recipes end as a ghost.
            let item = if n < if case % 5 == 4 { 1 } else { 12 } {
                let m = members(&wanted[n % wanted.len()]);
                m[rng.below(m.len().min(4) as i32) as usize].clone()
            } else {
                all[rng.below(all.len() as i32) as usize].to_string()
            };
            menu.set_player_item(slot, Some(some(&mut rng, &item)));
        }
        for (i, cell) in own.into_iter().enumerate() {
            let s = match case % 4 {
                0 | 1 => None,
                2 => cell.map(|c| some(&mut rng, &c.item)),
                _ if rng.below(2) == 0 => {
                    let at = rng.below(all.len() as i32) as usize;
                    Some(some(&mut rng, &all[at]))
                }
                _ => None,
            };
            menu.set_slot(&env, 1 + i, s);
        }
        let max = rng.below(2) == 1;
        let state = |out: &mut Out, menu: &Menu| {
            (0..36).for_each(|i| out.u16(menu.player_item(i).map_or(0, |s| d.id(&s.item))));
            (0..36).for_each(|i| out.u8(menu.player_item(i).map_or(0, |s| s.count as u8)));
            let cell = |i: usize| if i < size * size { menu.slot(1 + i) } else { None };
            (0..9).for_each(|i| out.u16(cell(i).map_or(0, |s| d.id(&s.item))));
            (0..9).for_each(|i| out.u8(cell(i).map_or(0, |s| s.count as u8)));
        };
        let start = out.0.len();
        let mut before = Out::default();
        state(&mut before, &menu);
        let creative = menu.creative;
        let post = menu.place_recipe(&env, name, max, creative, None);
        out.i32(d.recipe(name));
        out.u32(size as u32);
        out.u32(u32::from(max));
        out.u32(u32::from(creative));
        out.u32(u32::from(matches!(post, PostPlace::Ghost)));
        out.u32(menu.selected as u32);
        out.u64(0);
        out.0.extend(before.0);
        state(&mut out, &menu);
        out.0.resize(start + 1024, 0);
    }
    out.save(dir, "rc_place.bin", 1024);
}

pub fn dump(d: &Data, dir: &str) {
    let mut rng = XoroshiroRandom::new(777);
    let all = d.all_items();
    let mut names: Vec<String> = d.recipes.crafting.iter().map(|(n, _)| n.clone()).collect();
    names.sort();

    let mut out = Out::default();
    for i in 0..9000 {
        // Every recipe comes up several times; the special ones get random members of their own.
        let mut grid = match grid_for(d, &names[i % names.len()], 3, &mut rng) {
            Some(grid) => grid,
            None => special_grid(d, &names[i % names.len()], &mut rng),
        };
        let used: Vec<usize> = (0..9).filter(|i| grid[*i].is_some()).collect();
        let at = used[rng.below(used.len() as i32) as usize];
        match (i / names.len()) % 4 {
            2 => grid[at] = None,
            3 => grid[at] = Some(stack(&all[rng.below(all.len() as i32) as usize], 1, 0)),
            _ => {}
        }
        for s in grid.iter_mut().flatten() {
            s.count = 1 + rng.below(max_stack(d, s).min(3)) as u32;
        }
        craft(d, &mut out, &grid);
    }
    // Repairs: two worn items, of one kind in three of four.
    let worn: Vec<_> = all
        .iter()
        .filter(|i| d.items.stack_max_damage(&stack(i, 1, 0)) > 0)
        .collect();
    for i in 0..1000 {
        let item = worn[i % worn.len()];
        let other = if i % 4 == 3 { worn[rng.below(worn.len() as i32) as usize] } else { item };
        let mut grid: Grid = vec![None; 9];
        let first = rng.below(9) as usize;
        let second = (first + 1 + rng.below(8) as usize) % 9;
        for (at, item) in [(first, item), (second, other)] {
            let max = d.items.stack_max_damage(&stack(item, 1, 0)) as i32;
            grid[at] = Some(stack(item, 1, rng.below(max) as u32));
        }
        craft(d, &mut out, &grid);
    }
    out.save(dir, "rc_grid.bin", 200);
    place(d, dir, &names, &all);

    let mut out = Out::default();
    let kinds = [
        (2, "minecraft:smelting"),
        (3, "minecraft:blasting"),
        (4, "minecraft:smoking"),
        (5, "minecraft:campfire_cooking"),
    ];
    for (ty, kind) in kinds {
        for item in &all {
            let c = d.recipes.cook(&d.context, kind, &stack(item, 1, 0));
            out.u32(ty);
            out.u32(u32::from(d.id(item)));
            out.u32(u32::from(c.is_some()));
            out.f32(c.map_or(0.0, |c| c.experience));
            out.u32(c.map_or(0, |c| c.time));
            out.i32(c.map_or(-1, |c| d.recipe(&c.id)));
            d.stack(&mut out, c.map(|c| &c.result));
            
        }
    }
    out.save(dir, "recipe_cook.bin", 32);

    let mut out = Out::default();
    for item in &all {
        let list = d.stations.stonecutter(&d.context, &stack(item, 1, 0));
        for (i, r) in list.iter().enumerate() {
            out.u32(u32::from(d.id(item)));
            out.u32(i as u32);
            out.u32(list.len() as u32);
            out.i32(d.recipe(&r.id));
            d.stack(&mut out, Some(&r.result));
        }
    }
    out.save(dir, "recipe_stonecut.bin", 24);

    let mut out = Out::default();
    let one = |v: &[String], n: i32| v.get(n as usize % v.len().max(1)).map(|i| stack(i, 1, 0));
    for r in &d.stations.smithing {
        let (t, b, a) = match r {
            Smithing::Transform { template, base, addition, .. } => (
                template.as_ref().map(members).unwrap_or_default(),
                members(base),
                addition.as_ref().map(members).unwrap_or_default(),
            ),
            Smithing::Trim { template, base, addition, .. } => {
                (members(template), members(base), members(addition))
            }
        };
        for case in 0..8 {
            let mut slots = [
                one(&t, rng.below(1000)),
                one(&b, rng.below(1000)),
                one(&a, rng.below(1000)),
            ];
            match case {
                5 => slots[rng.below(3) as usize] = None,
                6 => slots.swap(0, 2),
                7 => slots[1] = Some(stack(&all[rng.below(all.len() as i32) as usize], 1, 0)),
                _ => {}
            }
            // The worn base keeps its damage.
            if let Some(s) = &mut slots[1] {
                let max = d.items.stack_max_damage(s) as i32;
                if max > 0 && case % 2 == 1 {
                    s.damage = rng.below(max) as u32;
                }
            }
            let result = d.stations.smithing_recipe(
                &d.context,
                &d.enchantments,
                slots[0].as_ref(),
                slots[1].as_ref(),
                slots[2].as_ref(),
            );
            for s in &slots {
                d.stack(&mut out, s.as_ref());
            }
            d.stack(&mut out, result.as_ref().map(|r| &r.1));
            out.i32(result.as_ref().map_or(-1, |r| d.recipe(r.0)));
            out.u32(0);
        }
    }
    out.save(dir, "recipe_smith.bin", 40);

    let mut out = Out::default();
    for item in &all {
        let s = stack(item, 1, 0);
        out.u32(u32::from(d.id(item)));
        out.i32(d.providers.burn_time(&d.items, &s, false));
        out.i32(d.providers.burn_time(&d.items, &s, true));
        out.f32(d.providers.speed(&d.items, &s, false));
        out.f32(d.providers.speed(&d.items, &s, true));
        out.u32(0);
        d.stack(&mut out, d.items.crafting_remainder(&s).as_ref());
    }
    out.save(dir, "recipe_fuel.bin", 32);
    furnaces(d, dir);
}

/// be_furnace.bin, 64 bytes: 60 furnaces of 450 ticks each, one record after every tick.
fn furnaces(d: &Data, dir: &str) {
    let mut out = Out::default();
    let mut rng = XoroshiroRandom::new(778);
    let all = d.all_items();
    let fuels = ["coal", "stick", "lava_bucket", "bamboo", "dried_kelp_block", "blaze_rod"];
    let kinds = [
        (FurnaceKind::Furnace, "minecraft:smelting"),
        (FurnaceKind::BlastFurnace, "minecraft:blasting"),
        (FurnaceKind::Smoker, "minecraft:smoking"),
    ];
    for run in 0..60usize {
        let (kind, recipe) = kinds[run % 3];
        let cookable: Vec<_> = all
            .iter()
            .filter(|i| d.recipes.cook(&d.context, recipe, &stack(i, 1, 0)).is_some())
            .collect();
        let input = |rng: &mut XoroshiroRandom| {
            let mut s = stack(cookable[rng.below(cookable.len() as i32) as usize], 1, 0);
            s.count = 1 + rng.below(max_stack(d, &s).min(8)) as u32;
            s
        };
        let first = match run {
            // Wet sponges fill a bucket in the fuel slot.
            0 | 30 => stack("minecraft:wet_sponge", 2, 0),
            _ if run % 10 == 7 => stack("minecraft:dirt", 3, 0),
            _ => input(&mut rng),
        };
        let mut fuel = stack(&format!("minecraft:{}", fuels[(run / 3) % 6]), 1, 0);
        fuel.count = 1 + rng.below(max_stack(d, &fuel).min(8)) as u32;
        let result = d.recipes.cook(&d.context, recipe, &first).map(|c| c.result.clone());
        let output = match (run / 6) % 4 {
            0 => None,
            1 => result.map(|r| ItemStack { count: 1, ..r }),
            2 => result.map(|r| ItemStack { count: max_stack(d, &r) as u32 - 1, ..r }),
            _ => Some(stack("minecraft:gravel", 1, 0)).filter(|_| run % 2 == 0),
        };
        let mut f = Furnace {
            kind,
            items: [None, Some(fuel), output],
            lit_remaining: 0,
            lit_total: 0,
            cooking_timer: 0,
            cooking_total: 0,
            speed: 1.0,
            recipes_used: Default::default(),
        };
        f.set_input(&d.context, &d.recipes, &d.items, Some(first));
        let mut lit = false;
        let mut row = |tick: u16, f: &Furnace, lit: bool| {
            out.u16(run as u16);
            out.u16(tick);
            out.u16(run as u16 % 3);
            out.u16(u16::from(lit));
            f.items.iter().for_each(|s| out.u32(s.as_ref().map_or(0, |s| u32::from(d.id(&s.item)))));
            f.items.iter().for_each(|s| out.i32(s.as_ref().map_or(0, |s| s.count as i32)));
            out.i32(f.lit_remaining);
            out.i32(f.lit_total);
            out.i32(f.cooking_timer);
            out.i32(f.cooking_total);
            out.f32(f.speed);
            out.u32(f.recipes_used.values().sum());
            out.u64(0);
        };
        row(0, &f, false);
        for tick in 1..=450 {
            if tick == 130 && run % 2 == 1 {
                f.set_input(&d.context, &d.recipes, &d.items, Some(input(&mut rng)));
            }
            let changed = f.tick(
                &d.context, &d.recipes, &d.items, &d.providers, &mut Vec::new(),
                &|s| d.items.crafting_remainder(s),
            );
            lit = changed.unwrap_or(lit);
            row(tick, &f, lit);
        }
    }
    out.save(dir, "be_furnace.bin", 64);
}

/// Random members of a special recipe's ingredients, sometimes right, often not.
fn special_grid(d: &Data, name: &str, rng: &mut XoroshiroRandom) -> Grid {
    let recipe = d.recipes.recipe(name).unwrap();
    let lists: Vec<&Ingredient> = match recipe {
        Recipe::Special(s) => match s {
            Special::BannerDuplicate { banner, .. } => vec![banner, banner],
            Special::ShieldDecoration { banner, target, .. } => vec![banner, target],
            Special::BookCloning { source, material, .. } => vec![source, material],
            Special::FireworkRocket { shell, fuel, .. } => vec![shell, fuel, fuel],
            Special::FireworkStar { dye, fuel, trail, .. } => vec![dye, fuel, trail],
            Special::FireworkStarFade { dye, target, .. } => vec![dye, target],
            Special::MapExtending { map, material, .. } => {
                let mut v = vec![material; 9];
                v[4] = map;
                v
            }
            Special::DecoratedPot { back, left, right, front, .. } => vec![back, left, right, front],
            Special::Transmute { input, material, .. } => vec![input, material],
            _ => vec![],
        },
        _ => vec![],
    };
    let mut grid: Grid = vec![None; 9];
    let pot = matches!(recipe, Recipe::Special(Special::DecoratedPot { .. }));
    let shift = if lists.len() == 9 || pot { 0 } else { rng.below(9) as usize };
    for (i, list) in lists.iter().enumerate() {
        let m = members(list);
        // back, left, right, front sit at the middle of each side.
        let at = if pot { [1, 3, 5, 7][i] } else { (i + shift) % 9 };
        grid[at] = Some(stack(&m[rng.below(m.len() as i32) as usize], 1, 0));
    }
    if lists.is_empty() {
        grid[4] = Some(stack("minecraft:stone", 1, 0));
    }
    grid
}
