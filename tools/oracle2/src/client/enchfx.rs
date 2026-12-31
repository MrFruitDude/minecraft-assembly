//! efx_values.bin, efx_infested.bin and efx_smash.bin (docs/oracle/enchfx.md): value effects of
//! enchantments, silverfish out of an infested body, and the mace's smash.
use crate::{data::Data, out::Out};
use horizon_client::{items::ItemStack, mobs::infested_silverfish};
use horizon_core::{geometry::Vec3, random::LegacyRandom};
use horizon_items::enchant::EffectContext;
use std::sync::Arc;

/// The mace's functions are private to the game: harness.py cuts them out unchanged.
mod mace {
    use horizon_core::geometry::Vec3;
    use horizon_items::enchant::EffectContext;
    include!(concat!(env!("ORACLE2_IN"), "/mace_cut.rs"));
}

fn enchanted(item: &str, enchantment: &str, level: u32) -> ItemStack {
    let mut s = ItemStack::new(&format!("minecraft:{item}"), 1);
    if level > 0 {
        s.data_mut().enchantments = vec![(Arc::from(format!("minecraft:{enchantment}")), level)];
    }
    s
}

fn smash_context<'a>() -> EffectContext<'a> {
    EffectContext { damage_type: Some("minecraft:mace_smash"), is_direct: true, ..Default::default() }
}

/// 16 bytes: kind, level, start, result.
fn values(data: &Data, dir: &str) {
    let victim = |this| EffectContext { this: Some(this), ..Default::default() };
    let player = EffectContext { direct_attacker: Some("minecraft:player"), ..Default::default() };
    let kinds: [(&str, &str, &str, u32, &[f32], EffectContext); 5] = [
        ("damage", "impaling", "trident", 5, &[0.0, 8.0], victim("minecraft:cod")),
        ("damage", "impaling", "trident", 5, &[0.0, 8.0], victim("minecraft:zombie")),
        ("smash_damage_per_fallen_block", "density", "mace", 5, &[0.0], smash_context()),
        ("armor_effectiveness", "breach", "mace", 4, &[1.0, 0.5, 0.2, 0.05], player),
        ("repair_with_xp", "mending", "iron_sword", 1, &[2.0, 6.0, 34.0, 4954.0, 16777218.0], EffectContext::default()),
    ];
    let mut out = Out::default();
    for (kind, (component, enchantment, item, levels, starts, ctx)) in kinds.iter().enumerate() {
        let component = format!("minecraft:{component}");
        let mut changed = false;
        for level in 1..=*levels {
            let stack = enchanted(item, enchantment, level);
            for start in *starts {
                let mut random = LegacyRandom::new(1);
                let result = data.enchantments.modify_value(Some(&stack), &component, ctx, &mut random, *start);
                changed |= result != *start;
                out.u32(kind as u32);
                out.u32(level);
                out.f32(*start);
                out.f32(result);
            }
        }
        println!("efx_values kind {kind}: {}", if changed { "changes the value" } else { "leaves the value alone" });
    }
    out.save(dir, "efx_values.bin", 16);
}

/// 72 bytes: seed, look, silverfish, 0, velocity[2][3], raw random state.
fn infested(dir: &str) {
    let looks = [[0.0, 0.0, 1.0], [0.6, -0.48, 0.64], [-0.8, 0.6, 0.0]];
    let mut out = Out::default();
    let mut found = [0; 3];
    for n in 0..1000u32 {
        // Spread out: the first float of every small seed is near 0.73, far above the 10% chance.
        let seed = n.wrapping_mul(2_654_435_761);
        for (i, look) in looks.iter().enumerate() {
            let mut random = LegacyRandom::new(i64::from(seed));
            let fish = infested_silverfish(&mut random, *look);
            found[fish.len()] += 1;
            out.u32(seed);
            out.u32(i as u32);
            out.u32(fish.len() as u32);
            out.u32(0);
            for k in 0..2 {
                out.v3(fish.get(k).map_or([0.0; 3], |v| [v.x, v.y, v.z]));
            }
            out.u64(random.state());
        }
    }
    println!("efx_infested: none, one, two silverfish: {found:?}");
    assert!(found.iter().all(|n| *n > 0));
    out.save(dir, "efx_infested.bin", 72);
}

/// 48 bytes: kind, level, index, 0, a, out[3].
fn smash(data: &Data, dir: &str) {
    let mut out = Out::default();
    let mut record = |kind: u32, level: u32, index: usize, a: f64, result: [f64; 3]| {
        out.u32(kind);
        out.u32(level);
        out.u32(index as u32);
        out.u32(0);
        out.f64(a);
        out.v3(result);
    };
    for level in 0..=5 {
        let stack = enchanted("mace", "density", level);
        for (i, fall) in [1.6, 3.0, 3.1, 5.0, 8.0, 8.5, 23.0, 100.25].into_iter().enumerate() {
            let ctx = EffectContext { direct_motion: Some((fall, false)), ..smash_context() };
            let mut random = LegacyRandom::new(1);
            let damage = mace::stack_smash_damage(&data.enchantments, &stack, fall, &ctx, &mut random);
            record(0, level, i, fall, [f64::from(damage), 0.0, 0.0]);
        }
    }
    let targets =
        [[0.0, 0.0, 0.0], [1.0, 0.0, 0.0], [-1.5, 0.5, 2.0], [0.0, 3.4, 0.0], [2.5, 0.0, 2.5], [0.0, 0.0, -3.5]];
    for heavy in [1, 2] {
        for resistance in [0.0, 0.5] {
            for (i, t) in targets.into_iter().enumerate() {
                let mut v = Vec3::new(0.1, -0.2, 0.3);
                let at = Vec3::new(0.5 + t[0], 64.0 + t[1], 0.5 + t[2]);
                mace::smash_push(Vec3::new(0.5, 64.0, 0.5), f64::from(heavy), at, &mut v, resistance);
                record(1, heavy, i, resistance, [v.x, v.y, v.z]);
            }
        }
    }
    out.save(dir, "efx_smash.bin", 48);
}

pub fn dump(data: &Data, dir: &str) {
    values(data, dir);
    infested(dir);
    smash(data, dir);
}
