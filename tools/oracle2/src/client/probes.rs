//! Horizon's own spawn probes on the inputs of harness.py, their answers as binary records:
//! spawn_rules.bin, spawn_order.bin and spawn_chunk/<n>.txt (docs/oracle/spawn.md, 2 to 4).
use crate::{out::Out, world::Resources};
use horizon_core::random::{LegacyRandom, RandomSource};
use horizon_world::registry::BlockStateId;
use std::{collections::HashMap, sync::Mutex};

static ARGS: Mutex<Vec<String>> = Mutex::new(Vec::new());

/// The command line a probe sees.
pub fn args() -> std::vec::IntoIter<String> {
    ARGS.lock().unwrap().clone().into_iter()
}

/// Runs a probe with `list` behind the program's name; its output file is read and removed.
pub fn run(main: impl FnOnce(), list: &[&str]) -> String {
    let mut args = vec!["oracle2-client".to_owned()];
    args.extend(list.iter().map(|a| (*a).to_owned()));
    *ARGS.lock().unwrap() = args;
    main();
    let answer = list.last().unwrap();
    let text = std::fs::read_to_string(answer).unwrap();
    std::fs::remove_file(answer).unwrap();
    text
}

/// The steps a 48-bit generator took from `seed` when its next `nextInt(1000)` is `next`; None when
/// no count up to 16 or more than one fits.
fn draws(seed: i64, next: i32) -> Option<u32> {
    let mut found = (0..=16u32).filter(|k| {
        let mut r = LegacyRandom::new(seed);
        for _ in 0..*k {
            r.next_int();
        }
        r.next_int_bound(1000).unwrap() == next
    });
    let first = found.next()?;
    found.next().is_none().then_some(first)
}

fn rules(res: &Resources, root: &str, input: &str, dir: &str) {
    let text = std::fs::read_to_string(format!("{input}/rules.txt")).unwrap();
    let answer = run(
        || crate::spawn_rules_fixture::main().unwrap(),
        &[root, &format!("{input}/rules.txt"), &format!("{dir}/rules.tmp")],
    );
    let path = std::path::Path::new(root);
    let builtin = horizon_protocol::registry::Builtin::load(
        &horizon_protocol::registry::Builtin::find(path).unwrap(),
    )
    .unwrap();
    let entities = builtin.get("minecraft:entity_type").unwrap();
    let mut states: HashMap<String, BlockStateId> = HashMap::new();
    let mut out = Out::default();
    let (mut unclear, mut lines) = (0, 0);
    for (case, reply) in text.lines().zip(answer.lines()) {
        lines += 1;
        let kv: HashMap<&str, &str> = case.split_whitespace().filter_map(|t| t.split_once('=')).collect();
        let get = |k: &str, d: &'static str| kv.get(k).copied().unwrap_or(d).to_owned();
        let int = |k: &str, d: &'static str| get(k, d).parse::<i32>().unwrap();
        let (x, y, z) = (int("x", "8"), int("y", "64"), int("z", "8"));
        let seed: i64 = get("seed", "0").parse().unwrap();
        let words: Vec<&str> = reply.split_whitespace().skip(1).collect();
        let (mode, answer, steps) = match kv.get("mode").copied() {
            None => {
                let Some(steps) = draws(seed, words[2].parse().unwrap()) else {
                    unclear += 1;
                    continue;
                };
                (0, u32::from(words[0] == "true") | u32::from(words[1] == "true") << 1, steps)
            }
            Some("obstruction") => (1, u32::from(words[0] == "true") << 2, 0),
            Some("empty_spawn") => (
                2,
                u32::from(words[0] == "empty=true") << 3 | u32::from(words[1] == "signal=true") << 4,
                0,
            ),
            Some(other) => panic!("mode {other}"),
        };
        let index = |list: &[&str], of: &str| list.iter().position(|v| *v == of).unwrap() as u32;
        out.u32(entities.id(kv["type"]).unwrap() as u32);
        out.u32(mode);
        out.u32(index(
            &["natural", "chunk_generation", "spawner", "trial_spawner", "reinforcement", "patrol"],
            &get("reason", "natural"),
        ));
        out.u32(index(
            &["minecraft:overworld", "minecraft:the_nether", "minecraft:the_end"],
            &get("dim", "minecraft:overworld"),
        ));
        for v in [x, y, z, int("sky", "15"), int("light", "0"), int("darken", "0"), int("thunder", "0")] {
            out.i32(v);
        }
        out.u32(index(&["peaceful", "easy", "normal", "hard"], &get("difficulty", "normal")));
        out.i32(int("sea", "63"));
        out.i32(int("surface", "0"));
        out.f32(get("slime", "0.0").parse().unwrap());
        out.u32(u32::from(res.biomes.id(&get("biome", "minecraft:plains"))));
        out.i64(seed);
        out.i64(get("wseed", "0").parse().unwrap());
        let player: Option<Vec<&str>> = kv.get("player").map(|p| p.split(',').collect());
        out.u32(u32::from(player.is_some()));
        out.u32(u32::from(player.as_ref().is_some_and(|p| p[3] == "survival" || p[3] == "adventure")));
        for (i, base) in [x, y, z].into_iter().enumerate() {
            out.f64(player.as_ref().map_or(0.0, |p| f64::from(base) + p[i].parse::<f64>().unwrap()));
        }
        for offset in -1..=3 {
            let name = get(&format!("at{offset}"), "minecraft:air");
            let id = *states
                .entry(name)
                .or_insert_with_key(|n| res.state(n.trim_start_matches("minecraft:")));
            out.u32(id.0);
        }
        out.u32(u32::from(get("unobstructed", "1") == "0"));
        out.u32(answer);
        out.u32(steps);
        // The fields of the request end at 144.
        out.u64(0);
    }
    assert_eq!(lines, text.lines().count());
    println!("rules: {lines} cases, {unclear} left out because their draw count is not certain");
    out.save(dir, "spawn_rules.bin", 152);
}

fn order(input: &str, dir: &str) {
    let text = std::fs::read_to_string(format!("{input}/order.jsonl")).unwrap();
    let answer = run(
        crate::spawn_chunk_order_fixture::main,
        &[&format!("{input}/order.jsonl"), &format!("{dir}/order.tmp")],
    );
    let mut answer = answer.lines();
    let mut out = Out::default();
    for case in text.lines() {
        assert!(answer.next().unwrap().starts_with("== "));
        let case: serde_json::Value = serde_json::from_str(case).unwrap();
        for op in case["ops"].as_array().unwrap() {
            let int = |i: usize| op[i].as_i64().unwrap();
            match op[0].as_str().unwrap() {
                kind @ ("join" | "move") => {
                    out.u32(if kind == "join" { 1 } else { 2 });
                    (1..=4).for_each(|i| out.i32(int(i) as i32));
                }
                "leave" => {
                    out.u32(3);
                    out.i32(int(1) as i32);
                }
                _ => {
                    out.u32(4);
                    out.i64(int(1));
                    let mut next = 0;
                    for turn in 0..2 {
                        let (head, list) = answer.next().unwrap().split_once('|').unwrap();
                        let head: i32 = head.trim().parse().unwrap();
                        if turn == 0 {
                            out.i32(head);
                        } else {
                            next = head;
                        }
                        for pair in list.split_whitespace() {
                            let (x, z) = pair.split_once(':').unwrap();
                            out.i32(x.parse().unwrap());
                            out.i32(z.parse().unwrap());
                        }
                    }
                    out.i32(next);
                }
            }
        }
        out.u32(0);
    }
    out.save(dir, "spawn_order.bin", 4);
}

fn worlds(root: &str, input: &str, dir: &str) {
    let text = std::fs::read_to_string(format!("{input}/natural.txt")).unwrap();
    let answer = run(
        || crate::natural_spawn_fixture::main().unwrap(),
        &[root, &format!("{input}/natural.txt"), &format!("{dir}/natural.tmp")],
    );
    assert_eq!(text.lines().count(), answer.lines().count());
    std::fs::create_dir_all(format!("{dir}/spawn_chunk")).unwrap();
    for (n, (case, reply)) in text.lines().zip(answer.lines()).enumerate() {
        std::fs::write(format!("{dir}/spawn_chunk/{n}.txt"), format!("{case}\n{reply}\n")).unwrap();
    }
    println!("spawn_chunk: {} files", text.lines().count());
}

pub fn dump(res: &Resources, root: &str, dir: &str) {
    let input = std::env::var("ORACLE2_IN").expect("ORACLE2_IN");
    order(&input, dir);
    rules(res, root, &input, dir);
    worlds(root, &input, dir);
}

/// command_parse.jsonl (docs/oracle/command.md): Horizon's command parser on the lines of command.scn, as its own
/// probe prints it. With an empty folder in place of the resources every message is its key.
pub fn command(dir: &str) {
    const ASKED: &str = concat!(env!("CARGO_MANIFEST_DIR"), "/../../docs/oracle");
    let empty = format!("{dir}/empty");
    std::fs::create_dir(&empty).unwrap();
    let text = run(
        || crate::command_parse_fixture::main().unwrap(),
        &[&empty, &format!("{ASKED}/command.json"), &format!("{ASKED}/command.scn"), "4", &format!("{dir}/command.tmp")],
    );
    std::fs::remove_dir(&empty).unwrap();
    let asked = std::fs::read_to_string(format!("{ASKED}/command.scn")).unwrap();
    assert_eq!(text.lines().count(), asked.lines().count());
    println!("command: {} lines, {} parse", text.lines().count(), text.matches("\"ok\":true").count());
    std::fs::write(format!("{dir}/command_parse.jsonl"), text).unwrap();
}

/// spawners.txt (docs/oracle/spawners.md): spawners, trial spawners and vaults, as Horizon's own probe prints them.
/// A case it panics on is named and left out.
pub fn spawners(root: &str, dir: &str) {
    fn answers(root: &str, dir: &str, lines: &[&str], out: &mut String) {
        let (input, answer) = (format!("{dir}/spawners.in"), format!("{dir}/spawners.tmp"));
        std::fs::write(&input, lines.iter().map(|l| format!("{l}\n")).collect::<String>()).unwrap();
        let text = std::panic::catch_unwind(|| {
            run(|| crate::natural_spawn_fixture::main().unwrap(), &[root, &input, &answer])
        });
        std::fs::remove_file(&input).unwrap();
        match text {
            Ok(text) => {
                assert_eq!(text.lines().count(), lines.len());
                out.push_str(&text);
            }
            Err(_) if lines.len() == 1 => println!("spawners: left out {}", lines[0].split(' ').next().unwrap()),
            Err(_) => {
                let (a, b) = lines.split_at(lines.len() / 2);
                answers(root, dir, a, out);
                answers(root, dir, b, out);
            }
        }
    }
    let cases = format!("{}/../fixtures2/blocks/spawner_cases.txt", std::env::var("ORACLE2_IN").expect("ORACLE2_IN"));
    let cases = std::fs::read_to_string(cases).unwrap();
    let mut out = String::new();
    answers(root, dir, &cases.lines().collect::<Vec<_>>(), &mut out);
    println!("spawners.txt: {} of {} cases", out.lines().count(), cases.lines().count());
    std::fs::write(format!("{dir}/spawners.txt"), out).unwrap();
}
