//! vit_hurt.bin, vit_effects.bin and vit_launch.bin (docs/oracle/vitals.md), on Horizon's own player body.
use crate::{out::Out, world::Resources};
use horizon_client::{
    effects::{EffectAction, EffectInstance, OmenTick, PlayerEffects},
    health::{Blocking, HealthEvent, TestLevel},
    items::ItemStack,
    mobs::undead::bow_power,
    motion::{MotionEvent, PlayerMotion},
    projectiles::{Projectile, ProjectileKind},
    world::HealthRules,
};
use horizon_core::{
    geometry::Vec3,
    random::{EntityRandom, LegacyRandom},
};
use horizon_world::{
    blocking_rules::{BlockingRules, DamageReduction, ItemDamageFunction},
    view_direction::view_vector,
};

fn player(res: &Resources) -> PlayerMotion {
    let mut p = PlayerMotion::new(&res.motion, Vec3::new(0.5, 100.0, 0.5)).unwrap();
    p.client_loaded = true;
    p.health.food.food = 17;
    p.random = EntityRandom::own(LegacyRandom::new(7));
    p
}
fn base(p: &mut PlayerMotion, name: &str, value: f64) {
    let key = p.attributes.key(name).unwrap();
    let handle = p.attributes.get_instance(Some(key)).unwrap().unwrap();
    p.attributes.edit(&handle, |a, o| a.set_base_value(value, o)).unwrap();
}

struct Fight {
    step: i32,
    sources: &'static [&'static str],
    amounts: &'static [f32],
    /// Armour points and toughness of the full set, and its protection points per source.
    armor: (f64, f64),
    protection: &'static [(&'static str, f32)],
    absorption: f32,
    shield: bool,
}

/// vit_hurt.bin, 48 bytes: 6 fights of 200 ticks.
fn hurt(res: &Resources, dir: &str) {
    let mut out = Out::default();
    let none = Fight {
        step: 1,
        sources: &["generic"],
        amounts: &[1.0, 3.0, 2.0, 5.0, 4.0],
        armor: (0.0, 0.0),
        protection: &[],
        absorption: 0.0,
        shield: false,
    };
    let fights = [
        Fight { ..none },
        Fight { step: 3, sources: &["mob_attack"], amounts: &[3.0, 7.0, 5.0], armor: (15.0, 0.0), ..none },
        Fight {
            step: 4,
            sources: &["in_fire", "lava", "fall"],
            amounts: &[1.0, 4.0, 9.0],
            armor: (20.0, 8.0),
            protection: &[("in_fire", 16.0), ("lava", 16.0), ("fall", 16.0)],
            ..none
        },
        Fight {
            step: 4,
            sources: &["explosion", "arrow", "magic"],
            amounts: &[12.0, 6.0, 6.0],
            armor: (20.0, 12.0),
            protection: &[("explosion", 8.0)],
            ..none
        },
        Fight {
            step: 5,
            sources: &["drown", "starve", "freeze", "out_of_world"],
            amounts: &[2.0, 1.0, 1.0, 4.0],
            armor: (7.0, 0.0),
            absorption: 8.0,
            ..none
        },
        Fight { step: 7, sources: &["mob_attack"], amounts: &[2.0, 3.0, 6.0, 9.0], shield: true, ..none },
    ];
    let health = &res.motion.health;
    for (n, f) in fights.iter().enumerate() {
        let mut test_level = TestLevel::new(0);
        let mut p = player(res);
        base(&mut p, "minecraft:armor", f.armor.0);
        base(&mut p, "minecraft:armor_toughness", f.armor.1);
        if f.absorption > 0.0 {
            base(&mut p, "minecraft:max_absorption", f.absorption.into());
            p.set_health(f.absorption, true).unwrap();
        }
        p.status.protection = f.protection.iter().map(|(id, v)| (format!("minecraft:{id}"), *v)).collect();
        let mut wear = [0i32; 4];
        let mut hits = 0;
        for tick in 1..=200i32 {
            p.health.advance_clock();
            let mut result = 0;
            if tick % f.step == 0 {
                let source = f.sources[hits % f.sources.len()];
                let amount = f.amounts[hits % f.amounts.len()];
                hits += 1;
                let id = health.damage.id(&format!("minecraft:{source}")).unwrap();
                let shield = f.shield.then(|| Blocking {
                    rules: BlockingRules {
                        delay_seconds: 0.25,
                        disable_scale: 1.0,
                        reductions: vec![DamageReduction {
                            horizontal_angle: 90.0,
                            types: None,
                            base: 0.0,
                            factor: 1.0,
                        }],
                        item_damage: ItemDamageFunction { threshold: 3.0, base: 1.0, factor: 1.0 },
                    },
                    bypassed: false,
                    pierce: false,
                    angle: 0.0,
                    weapon_knocks_back_even_with_zero_damage: false,
                });
                p.events.clear();
                let o = p
                    .hurt_caused_by(
                        &mut test_level.level(),
                        health,
                        HealthRules::default(),
                        id,
                        amount,
                        shield,
                        source == "mob_attack",
                        0,
                        false,
                    )
                    .unwrap();
                result = if o.hurt { 1 } else { 2 };
                wear[2] += o.shield_damage;
                for e in &p.events {
                    // Game::hurt_equipment: every worn piece loses max(1, damage / 4).
                    if let MotionEvent::Health(HealthEvent::ArmorHurt { amount, .. }) = e
                        && *amount > 0.0
                        && f.armor.0 > 0.0
                    {
                        wear.iter_mut().for_each(|w| *w += (*amount / 4.0).max(1.0) as i32);
                    }
                }
                if p.health.health() <= 0.0 {
                    p.health.dead = false;
                    p.set_health(20.0, false).unwrap();
                }
            }
            out.u32(n as u32);
            out.u32(tick as u32);
            out.u32(result);
            out.f32(p.health.health());
            out.f32(p.health.absorption());
            out.i32(p.health.hurt.cooldown);
            out.f32(p.health.hurt.last_hurt);
            out.i32(p.health.hurt.hurt_time);
            wear.iter().for_each(|w| out.i32(*w));
        }
    }
    out.save(dir, "vit_hurt.bin", 48);
}

/// `Game::apply_effect_status`: the effects' attribute modifiers and flags.
fn refresh(p: &mut PlayerMotion, e: &PlayerEffects, applied: &mut Vec<(&'static str, &'static str, f64, &'static str)>) {
    let modifiers = e.modifiers();
    if modifiers != *applied {
        for (attr, id, _, op) in applied.iter() {
            p.set_modifier_unclamped(attr, id, 0.0, op, false).unwrap();
        }
        for (attr, id, amount, op) in &modifiers {
            p.set_modifier_unclamped(attr, id, *amount, op, true).unwrap();
        }
        p.clamp_health_to_max().unwrap();
        *applied = modifiers;
    }
    p.status = e.status();
}

/// vit_effects.bin, 48 bytes: 6 players of 700 ticks. The steps around `PlayerEffects` are those of
/// `Game::{add_player_effect_by, tick_mob_effects, apply_effect_action}`.
fn effects(res: &Resources, dir: &str) {
    let mut out = Out::default();
    type Given = (i32, &'static str, i32, i32);
    let given: [&[Given]; 6] = [
        &[(0, "regeneration", 0, 600), (50, "regeneration", 2, 100), (80, "regeneration", 1, 400)],
        &[(0, "poison", 0, 500), (100, "poison", 1, 60)],
        &[(0, "wither", 1, 200)],
        &[(0, "hunger", 2, 600), (0, "saturation", 0, 1)],
        &[(0, "absorption", 1, 200), (100, "absorption", 0, 400), (300, "health_boost", 1, 100)],
        &[],
    ];
    let (health, rules) = (&res.motion.health, HealthRules::default());
    for (n, list) in given.iter().enumerate() {
        let mut test_level = TestLevel::new(0);
        let mut p = player(res);
        let mut e = PlayerEffects::default();
        let mut applied = Vec::new();
        let first = list.first().map_or("wither", |g| g.1);
        for tick in 0..700i32 {
            p.health.advance_clock();
            let mut now: Vec<Given> = list.iter().copied().filter(|g| g.0 == tick).collect();
            if n == 2 && tick % 30 == 0 {
                now.push((tick, "instant_health", 0, 1));
            }
            if n == 5 {
                now.push((tick, "wither", 0, 40));
            }
            for (_, id, amplifier, duration) in now {
                e.add(EffectInstance::new(id, duration, amplifier));
                refresh(&mut p, &e, &mut applied);
                if id == "absorption" {
                    let v = p.health.absorption().max(4.0 * (amplifier + 1) as f32);
                    p.set_health(v, true).unwrap();
                }
            }
            if p.health.dead_or_dying() {
                e.clear();
            }
            let empty = p.health.absorption() <= 0.0;
            let (actions, _) = e.tick_with(&mut |_, _, _, _| OmenTick::Continue, empty, &[]);
            for a in actions {
                let mut hit = |p: &mut PlayerMotion, id: &str, v: f32| {
                    let id = health.damage.id(id).unwrap();
                    p.hurt(&mut test_level.level(), health, rules, id, v).unwrap();
                };
                match a {
                    EffectAction::Heal(v) => {
                        let max = p.attribute("minecraft:max_health").unwrap() as f32;
                        let h = p.health.health();
                        if h > 0.0 {
                            p.set_health((h + v).min(max), false).unwrap();
                        }
                    }
                    EffectAction::Hurt(id, v) => hit(&mut p, id, v),
                    EffectAction::Poison if p.health.health() > 1.0 => hit(&mut p, "minecraft:magic", 1.0),
                    EffectAction::Poison | EffectAction::Freeze => {}
                    EffectAction::Exhaust(v) => p.cause_food_exhaustion(v),
                    EffectAction::Eat(nutrition, saturation) => {
                        let f = &mut p.health.food;
                        f.food = (f.food + nutrition).clamp(0, 20);
                        f.saturation =
                            (f.saturation + nutrition as f32 * saturation * 2.0).clamp(0.0, f.food as f32);
                    }
                }
            }
            refresh(&mut p, &e, &mut applied);
            p.events.clear();
            out.u32(n as u32);
            out.u32(tick as u32);
            out.f32(p.health.health());
            out.f32(p.health.absorption());
            out.f32(p.attribute("minecraft:max_health").unwrap() as f32);
            out.i32(p.health.food.food);
            out.f32(p.health.food.saturation);
            out.f32(p.health.food.exhaustion);
            let left = e.get(first).map_or((-1, 0), |i| (i.amplifier, i.duration));
            out.i32(left.0);
            out.i32(left.1);
            out.u64(0);
        }
    }
    out.save(dir, "vit_effects.bin", 48);
}

/// vit_launch.bin, 80 bytes. Arguments as in use_hand.rs, crossbow.rs, trident.rs, potions.rs and
/// creatures/mod.rs of Horizon's game.
fn launch(dir: &str) {
    let mut out = Out::default();
    let arrow = || ProjectileKind::Arrow { base_damage: 2.0, critical: false, effect: None };
    let (eye, motion) = (64.0 + f64::from(1.62f32), Vec3::new(0.1, -0.2, 0.05));
    for kind in 0..9u32 {
        for seed in 1..=8i64 {
            for yaw in [-170.0f32, -45.0, 0.0, 33.3, 90.0] {
                for pitch in [-90.0f32, -30.0, 0.0, 12.5, 90.0] {
                    for ground in [false, true] {
                        let below = if kind == 4 { 0.15f32 } else { 0.1 };
                        let at = Vec3::new(0.5, eye - f64::from(below), 0.5);
                        let (what, offset, speed) = match kind {
                            0 => (arrow(), 0.0, bow_power(3) * 3.0),
                            1 => (arrow(), 0.0, bow_power(10) * 3.0),
                            2 => (arrow(), 0.0, bow_power(20) * 3.0),
                            3 => (arrow(), 0.0, 3.15),
                            4 => (ProjectileKind::Snowball, 0.0, 1.6),
                            5 => (ProjectileKind::Trident { critical: false }, 0.0, 2.5),
                            6 => (ProjectileKind::Snowball, 0.0, 1.5),
                            7 => {
                                let potion = ItemStack::new("minecraft:splash_potion", 1);
                                (ProjectileKind::Potion(Box::new(potion), false), -20.0, 0.5)
                            }
                            _ => (ProjectileKind::ExperienceBottle, -20.0, 0.7),
                        };
                        let mut p = Projectile::new(what, at, None)
                            .with_entity_random(EntityRandom::own(LegacyRandom::new(seed)));
                        if matches!(kind, 3 | 4) {
                            // shot_direction of an unspread shot: the view vector in floats.
                            let v = view_vector(pitch, yaw);
                            p.shoot_own([v.x, v.y, v.z].map(|c| f64::from(c as f32)), speed, 1.0);
                        } else {
                            p.shoot_from_rotation(pitch, yaw, offset, speed, 1.0, motion, ground);
                        }
                        out.u32(kind);
                        out.u32(seed as u32);
                        out.f32(yaw);
                        out.f32(pitch);
                        out.u32(ground.into());
                        out.u32(0);
                        out.v3([p.position.x, p.position.y, p.position.z]);
                        out.v3([p.velocity.x, p.velocity.y, p.velocity.z]);
                        out.u64(p.random.0.state());
                    }
                }
            }
        }
    }
    out.save(dir, "vit_launch.bin", 80);
}

pub fn dump(res: &Resources, dir: &str) {
    hurt(res, dir);
    effects(res, dir);
    launch(dir);
}
