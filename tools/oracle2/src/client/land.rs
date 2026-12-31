//! docs/oracle/animal_land.md: al_trace.bin and al_trace.txt.gz, the output of Horizon's own mob_ai_probe on
//! docs/oracle/animal_land.scn, and al_final.bin, the finalize of packs of four.
use crate::{out::Out, spawn::Level, world::Resources};
use horizon_client::{
    items::{ItemStack, Items},
    merchant::{ItemCost, MerchantOffer, Trader, update_special_prices},
    mobs::{
        Mob,
        finalize::{self, Attr, Ctx},
        spawn_rules::Reason,
        spawning::LocalDifficulty,
    },
};
use horizon_core::{
    geometry::Vec3,
    random::{LegacyRandom, RandomSource},
};
use std::{
    panic::{AssertUnwindSafe, catch_unwind},
    sync::Arc,
};

/// The probe's answer to `text`; None when it panics or refuses.
fn probe(text: &str, root: &str, dir: &str) -> Option<String> {
    let (input, answer) = (format!("{dir}/land.in"), format!("{dir}/land.tmp"));
    std::fs::write(&input, text).unwrap();
    let done = catch_unwind(AssertUnwindSafe(|| {
        crate::probes::run(|| crate::mob_ai_probe::main().unwrap(), &[root, &input, &answer])
    }));
    std::fs::remove_file(&input).unwrap();
    done.ok()
}

/// One line of a mob as a record of 128 bytes.
fn pack(out: &mut Out, scene: usize, line: &str) {
    let begin = out.0.len();
    let mut columns = line.split('\t');
    let head: Vec<&str> = columns.next().unwrap().split(' ').collect();
    out.u32(scene as u32);
    out.u32(head[0].parse().unwrap());
    out.u32(head[1].parse().unwrap());
    if head.get(2) == Some(&"removed") {
        out.u32(4);
        out.fixed(&[], 112);
        return;
    }
    let columns: Vec<(&str, &str)> = columns.map(|c| c.split_once(' ').unwrap()).collect();
    let find = |name: &str| columns.iter().find(|(n, _)| *n == name).map(|(_, v)| *v);
    let get = |name: &str| find(name).unwrap_or_else(|| panic!("no {name} in {line}"));
    let bits = |text: &str| u64::from_str_radix(text, 16).unwrap();
    // nav: "none" or "x,y,z next/nodes[ done]".
    let nav: Vec<&str> = get("nav").split(' ').collect();
    let path = nav.get(1).map(|p| p.split_once('/').unwrap());
    let (ground, target) = (get("g"), get("target"));
    out.u32(
        u32::from(&ground[..1] == "1")
            | u32::from(&ground[1..] == "1") << 1
            | u32::from(path.is_some() && nav.len() == 2) << 3
            | u32::from(get("in").rsplit(',').next() == Some("1")) << 4
            | u32::from(target == "player") << 5
            | u32::from(target.starts_with('e')) << 6,
    );
    for name in ["p", "v"] {
        let list: Vec<u64> = get(name).split(',').map(bits).collect();
        assert_eq!(list.len(), 3);
        list.iter().for_each(|v| out.u64(*v));
    }
    let turns: Vec<u64> = get("r").split(',').map(bits).collect();
    assert_eq!(turns.len(), 4);
    turns.iter().for_each(|v| out.u32(*v as u32));
    out.u32(bits(get("hp")) as u32);
    out.i32(find("age").map_or(0, |v| v.parse().unwrap()));
    out.u64(bits(get("rng")));
    match find("bee") {
        Some(bee) => bee.split(' ').take(4).for_each(|v| out.i32(v.parse().unwrap())),
        None => out.fixed(&[], 16),
    }
    let (next, nodes) = path.unwrap_or(("0", "0"));
    out.u32(next.parse().unwrap());
    out.u32(nodes.parse().unwrap());
    // The fields of the request end at 120.
    out.u64(0);
    assert_eq!(out.0.len() - begin, 128, "{line}");
}

/// The scenes of docs/oracle/`file`, each with its name.
fn scenes(file: &str) -> Vec<(String, String)> {
    let file = format!("{}/../../docs/oracle/{file}", env!("CARGO_MANIFEST_DIR"));
    let text = std::fs::read_to_string(file).unwrap();
    let mut scenes: Vec<(String, String)> = Vec::new();
    for line in text.lines().filter(|l| !l.is_empty() && !l.starts_with('#')) {
        if let Some(rest) = line.strip_prefix("scenario ") {
            scenes.push((rest.split(' ').next().unwrap().to_owned(), String::new()));
        }
        let scene = &mut scenes.last_mut().unwrap().1;
        scene.push_str(line);
        scene.push('\n');
    }
    scenes
}

/// docs/oracle/villager.scn: vil_trace.txt.gz, the probe's text. Scene by scene, packed at once: the plain text is
/// too large to keep twice. Joined gzip members read as one text.
pub fn village(root: &str, dir: &str) {
    let scenes = scenes("villager.scn");
    let plain = format!("{dir}/village.txt");
    let packed = std::fs::File::create(format!("{dir}/vil_trace.txt.gz")).unwrap();
    let (mut ran, mut lines) = (0, 0);
    for (n, (name, scene)) in scenes.iter().enumerate() {
        let Some(text) = probe(scene, root, dir) else {
            println!("vil_trace: scene {n} {name} does not run and is left out");
            continue;
        };
        assert!(text.starts_with(&format!("== {name}\n")), "{name}: {:.80}", text);
        ran += 1;
        lines += text.lines().count() - 1;
        std::fs::write(&plain, text).unwrap();
        let out = packed.try_clone().unwrap();
        let done = std::process::Command::new("gzip").args(["-n", "-9", "-c", &plain]).stdout(out).status();
        assert!(done.unwrap().success());
    }
    let _ = std::fs::remove_file(&plain);
    let _ = std::fs::remove_file(format!("{dir}/land.tmp"));
    println!("vil_trace: {ran} of {} scenes, {lines} lines", scenes.len());
}

/// docs/oracle/villager.md 2: vil_trade.bin, `Trader` and `update_special_prices` over many days.
pub fn trade(root: &str, dir: &str) {
    let root = std::path::Path::new(root);
    let defaults = horizon_world::item_defaults::read(root).unwrap();
    let items = Items::catalog(root, &horizon_world::loot::PackOverlay::NONE, &defaults).unwrap();
    let mut out = Out::default();
    for seed in 1..=64 {
        let mut r = LegacyRandom::new(seed);
        let mut below = |n: i32| (r.next_int_bound(n).unwrap(), r.state());
        let mut t = Trader::default();
        for (cost, max_uses, price_multiplier) in [(1, 12, 0.05), (4, 16, 0.2), (20, 3, 0.05), (64, 1, 0.2)] {
            t.offers.push(MerchantOffer {
                base_cost_a: ItemCost { stack: ItemStack::new("minecraft:emerald", cost) },
                cost_b: None,
                result: ItemStack::new("minecraft:bread", 1),
                uses: 0,
                max_uses,
                reward_exp: true,
                special_price_diff: 0,
                demand: 0,
                price_multiplier,
                xp: 1,
            });
        }
        let mut time = 0i64;
        for step in 0..200 {
            time += 1 + i64::from(below(if step % 10 == 9 { 40000 } else { 6000 }).0);
            for o in &mut t.offers {
                o.uses = o.max_uses.min(o.uses + below(o.max_uses + 1).0);
            }
            let should = t.should_restock(time, time / 24000);
            if should {
                t.restock(time);
            }
            let reputation = below(151).0 - 50;
            let (chance, mut state) = below(3);
            let mut hero = None;
            if chance == 0 {
                let (level, after) = below(5);
                (hero, state) = (Some(level), after);
            }
            update_special_prices(&mut t.offers, reputation, hero);
            [time, t.last_restock, t.check_day].iter().for_each(|v| out.i64(*v));
            [t.restocks_today, i32::from(should), reputation, hero.unwrap_or(-1)].iter().for_each(|v| out.i32(*v));
            for o in &t.offers {
                [o.uses, o.demand, o.special_price_diff, o.cost_a_count(&items) as i32].iter().for_each(|v| out.i32(*v));
            }
            out.u64(state);
        }
    }
    out.save(dir, "vil_trade.bin", 112);
}

fn trace(root: &str, dir: &str) {
    let scenes = scenes("animal_land.scn");
    let text: String = scenes.iter().map(|(_, scene)| scene.as_str()).collect();
    // All at once; when one does not run, each alone (every scene has a world and randoms of its own).
    let answer = probe(&text, root, dir).unwrap_or_else(|| {
        let mut all = String::new();
        for (n, (name, scene)) in scenes.iter().enumerate() {
            match probe(scene, root, dir) {
                Some(one) => all += &one,
                None => println!("al_trace: scene {n} {name} does not run and is left out"),
            }
        }
        all
    });
    let (mut out, mut scene, mut ran) = (Out::default(), 0, 0);
    for line in answer.lines() {
        if let Some(name) = line.strip_prefix("== ") {
            scene = scenes.iter().position(|(n, _)| n == name).unwrap();
            ran += 1;
        } else if line.split([' ', '\t']).nth(1).is_some_and(|w| w.parse::<u32>().is_ok()) {
            pack(&mut out, scene, line);
        }
    }
    println!("al_trace: {ran} of {} scenes, {} lines", scenes.len(), answer.lines().count());
    out.save(dir, "al_trace.bin", 128);
    let plain = format!("{dir}/al_trace.txt");
    std::fs::write(&plain, answer).unwrap();
    // -n: no name and no time, so that two dumps are equal.
    assert!(std::process::Command::new("gzip").args(["-n", "-9", "-f", &plain]).status().unwrap().success());
}

fn finals(res: &Resources, root: &str, dir: &str) {
    const ANIMALS: [&str; 14] = [
        "bee", "fox", "panda", "goat", "parrot", "turtle", "polar_bear", "mooshroom", "ocelot", "armadillo", "sniffer",
        "copper_golem", "sulfur_cube", "fox",
    ];
    let mut level = Level::load(res, root);
    let mut out = Out::default();
    for (index, species) in ANIMALS.iter().enumerate() {
        level.biome = if index == 13 { "minecraft:snowy_taiga" } else { "minecraft:plains" };
        let kind = Arc::new(res.types.types[&format!("minecraft:{species}")].clone());
        for seed in 1..=64u32 {
            let mut random = LegacyRandom::new(i64::from(seed));
            let mut group = None;
            for i in 0..4u32 {
                let mut m = Mob::new(1 + i, kind.clone(), Vec3::new(0.5, 64.0, 0.5), 0.0);
                m.random.set_seed(i64::from(seed + 1000 + i));
                group = Ctx {
                    level: &mut level,
                    random: &mut random,
                    difficulty: LocalDifficulty::new(2, 0, 0, 1.0),
                    created: Vec::new(),
                    jockey_rider: None,
                }
                .finalize(&mut m, Reason::Natural, group);
                out.u32(index as u32);
                out.u32(seed);
                out.u32(i);
                out.u32(
                    u32::from(m.extra.left_handed)
                        | u32::from(m.is_baby()) << 1
                        | u32::from(m.extra.screaming) << 2
                        | u32::from(m.extra.lost_horns[0]) << 3
                        | u32::from(m.extra.lost_horns[1]) << 4
                        | u32::from(finalize::item(&m, finalize::MAINHAND).is_some()) << 5,
                );
                [m.extra.variant, m.extra.variant2, m.extra.variant3].iter().for_each(|v| out.i32(i32::from(*v)));
                out.i32(m.extra.age);
                out.i32(m.extra.size);
                out.f32(m.health);
                out.f64(finalize::value(&m, Attr::MaxHealth));
                out.u64(random.state());
                out.u64(m.random.state());
            }
        }
    }
    out.save(dir, "al_final.bin", 64);
}

pub fn dump(res: &Resources, root: &str, dir: &str) {
    trace(root, dir);
    finals(res, root, dir);
}
