//! spawn_difficulty.bin (docs/oracle/spawn.md, 5) and host_final.bin (docs/oracle/hostile.md, 1).
use crate::{out::Out, world::Resources};
use horizon_client::{
    enchant::Enchantments,
    mobs::{
        Mob, finalize::{self, Attr, Ctx, FinalizeLevel, SpawnData, SpawnRegistries},
        gear, raider,
        spawn_rules::Reason,
        spawning::LocalDifficulty,
    },
};
use horizon_core::{
    geometry::{Aabb, Vec3},
    random::{LegacyRandom, RandomSource},
};
use std::{path::Path, sync::Arc};

const SPECIES: [&str; 26] = [
    "zombie", "husk", "drowned", "zombie_villager", "zombified_piglin", "skeleton", "stray", "bogged", "parched",
    "wither_skeleton", "creeper", "spider", "cave_spider", "enderman", "witch", "silverfish", "phantom", "slime",
    "magma_cube", "pillager", "vindicator", "piglin", "hoglin", "blaze", "ghast", "guardian",
];

/// The level of Horizon's own finalize tests: one biome, nothing created.
pub struct Level<'a> {
    registries: SpawnRegistries,
    enchantments: Enchantments,
    res: &'a Resources,
    pub biome: &'static str,
}
impl<'a> Level<'a> {
    pub fn load(res: &'a Resources, root: &str) -> Self {
        let root = Path::new(root);
        let defaults = horizon_world::item_defaults::read(root).unwrap();
        Self {
            registries: SpawnRegistries::load(root),
            enchantments: Enchantments::load(root, &defaults).unwrap(),
            res,
            biome: "minecraft:plains",
        }
    }
}
impl FinalizeLevel for Level<'_> {
    fn biome(&self, _: [i32; 3]) -> String {
        self.biome.into()
    }
    /// Plains answers no to every tag, as in the published host_final.bin.
    fn biome_tag(&self, tag: &str, _: [i32; 3]) -> bool {
        self.biome != "minecraft:plains" && self.registries.biome_has(tag, self.biome).unwrap()
    }
    fn structures_with_piece_at(&self, _: [i32; 3]) -> Vec<String> {
        Vec::new()
    }
    fn moon_phase(&self, _: [i32; 3]) -> usize {
        0
    }
    fn spawning_monsters(&self) -> bool {
        true
    }
    fn no_collision(&self, _: Aabb) -> bool {
        true
    }
    fn free_chicken(&self, _: Aabb) -> Option<u32> {
        None
    }
    fn ride_chicken(&mut self, _: u32, _: u32) {}
    fn game_time(&self) -> i64 {
        0
    }
    fn halloween(&self) -> bool {
        false
    }
    fn create(&mut self, _: &str, _: Reason) -> Option<Mob> {
        None
    }
    fn spawn_data(&self) -> SpawnData<'_> {
        SpawnData {
            registries: &self.registries,
            enchantments: &self.enchantments,
            items: &self.res.items,
            camel_husk_size: (1.0, 1.0),
        }
    }
}

/// zlib's crc32.
pub fn crc32(text: &str) -> u32 {
    !text.bytes().fold(!0u32, |crc, b| {
        (0..8).fold(crc ^ u32::from(b), |c, _| (c >> 1) ^ (0xedb8_8320 & (c & 1).wrapping_neg()))
    })
}

/// aw_final.bin (docs/oracle/animal_water.md, 2): four animals in a row that share the context's random and the group.
#[cfg(feature = "water")]
pub fn packs(res: &Resources, root: &str, dir: &str) {
    const ANIMALS: [&str; 13] = [
        "tropical_fish", "pufferfish", "glow_squid", "cod", "salmon", "axolotl", "dolphin", "frog", "tadpole",
        "nautilus", "zombie_nautilus", "happy_ghast", "allay",
    ];
    let mut level = Level::load(res, root);
    let mut out = Out::default();
    for (index, species) in ANIMALS.iter().enumerate() {
        let kind = Arc::new(res.types.types.get(&format!("minecraft:{species}")).unwrap().clone());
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
                        | u32::from(m.extra.lone) << 1
                        | u32::from(m.extra.leader.is_some()) << 2,
                );
                [m.extra.variant, m.extra.variant2, m.extra.variant3].iter().for_each(|v| out.i32(i32::from(*v)));
                out.i32(m.extra.age);
                let bonus = finalize::modifier_amount(&m, Attr::FollowRange, "minecraft:random_spawn_bonus");
                out.f64(bonus.unwrap_or_else(|| finalize::base_value(&m, Attr::FollowRange)));
                out.u64(random.state());
            }
        }
    }
    out.save(dir, "aw_final.bin", 48);
}

pub fn finals(res: &Resources, root: &str, dir: &str, first: u32, list: &[&str], file: &str) {
    let mut level = Level::load(res, root);
    let mut out = Out::default();
    let difficulties = [
        LocalDifficulty::new(2, 0, 0, 1.0),
        LocalDifficulty::new(3, 0, 0, 1.0),
        LocalDifficulty::new(3, 1_512_000, 3_600_000, 1.0),
    ];
    for (index, species) in (first..).zip(list) {
        let kind = Arc::new(res.types.types.get(&format!("minecraft:{species}")).unwrap().clone());
        for seed in 1..=64u32 {
            for (d, difficulty) in difficulties.iter().enumerate() {
                for (r, reason) in [Reason::Natural, Reason::SpawnItemUse].into_iter().enumerate() {
                    let mut random = LegacyRandom::new(i64::from(seed));
                    let mut m = Mob::new(1, kind.clone(), Vec3::new(0.5, 64.0, 0.5), 0.0);
                    m.random.set_seed(i64::from(seed) + 1000);
                    Ctx {
                        level: &mut level,
                        random: &mut random,
                        difficulty: *difficulty,
                        created: Vec::new(),
                        jockey_rider: None,
                    }
                    .finalize(&mut m, reason, None);
                    let leader = raider::is_raider(m.species()) && raider::state(&m).is_some_and(|s| s.patrol_leader);
                    out.u32(index);
                    out.u32(seed);
                    out.u32(d as u32);
                    out.u32(r as u32);
                    out.u32(
                        u32::from(m.is_baby())
                            | u32::from(m.extra.left_handed) << 1
                            | u32::from(m.extra.can_break_doors) << 2
                            | u32::from(m.can_pick_up_loot()) << 3
                            | u32::from(leader) << 4,
                    );
                    out.i32(i32::from(m.extra.size));
                    for slot in 0..6 {
                        out.u32(finalize::item(&m, slot).map_or(0, |i| crc32(&i)));
                    }
                    for a in [Attr::FollowRange, Attr::KnockbackResistance, Attr::SpawnReinforcements, Attr::MaxHealth] {
                        out.f64(finalize::value(&m, a));
                    }
                    out.f32(m.health);
                    out.u32(gear::gear(&m).map_or(0, |g| g.slots.iter().map(|s| s.len() as u32).sum()));
                    out.u64(random.state());
                    out.u64(m.random.state());
                    let effect = m.extra.effects.iter().find(|e| e.duration == -1);
                    out.u32(effect.map_or(0, |e| crc32(&e.id.to_string())));
                    out.u32(0);
                    out.u64(0);
                }
            }
        }
    }
    out.save(dir, file, 120);
}

fn difficulty(dir: &str) {
    let mut out = Out::default();
    for time in [0i64, 71999, 72000, 400_000, 1_512_000, 9_000_000] {
        for inhabited in [0i64, 1, 1_800_000, 3_600_000, 7_200_000] {
            for moon in [0.0f32, 0.25, 0.5, 0.75, 1.0] {
                for base in 0..4u8 {
                    let d = LocalDifficulty::new(base, time, inhabited, moon);
                    out.i64(time);
                    out.i64(inhabited);
                    out.f32(moon);
                    out.u32(u32::from(base));
                    out.f32(d.effective);
                    out.f32(d.special());
                }
            }
        }
    }
    out.save(dir, "spawn_difficulty.bin", 32);
}

pub fn dump(res: &Resources, root: &str, dir: &str) {
    difficulty(dir);
    finals(res, root, dir, 0, &SPECIES, "host_final.bin");
}
