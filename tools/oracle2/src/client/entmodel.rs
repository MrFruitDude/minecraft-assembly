//! em_pose.bin and em_hand.bin (docs/oracle/entmodel.md): a mob with given inputs, posed by the calls
//! the renderer makes for its body (`anim::state`, `anim::setup`, `base_transform`, `part_matrix`).
use crate::{data::Data, out::Out, world::Resources};
use glam::DVec3;
use horizon_client::{
    items::ItemStack,
    mobs::{
        Anim, EntityModelDocument, LIMBS, Mob, MobType, Part, Species,
        anim::{self, Poses},
        render,
    },
    overlay,
};
use horizon_core::{geometry::Vec3, use_animation::UseAnimation};
use std::{path::Path, sync::Arc};

const SPECIES: [&str; 69] = [
    "player", "zombie", "skeleton", "creeper", "spider", "pig", "cow", "sheep", "chicken", "enderman", "slime",
    "magma_cube", "blaze", "ghast", "iron_golem", "witch", "ravager", "villager", "wolf", "cat", "ocelot", "horse",
    "donkey", "squid", "cod", "salmon", "tropical_fish", "pufferfish", "dolphin", "hoglin", "zombified_piglin", "vex",
    "phantom", "elder_guardian", "strider", "turtle", "goat", "polar_bear", "silverfish", "endermite", "snow_golem",
    "parrot", "bee", "rabbit", "fox", "panda", "llama", "camel", "axolotl", "frog", "armadillo", "sniffer", "bat",
    "allay", "warden", "breeze", "creaking", "copper_golem", "nautilus", "happy_ghast", "shulker", "wither",
    "sulfur_cube", "pillager", "vindicator", "evoker", "illusioner", "piglin", "drowned",
];
const CASES: usize = 24;
/// Horizon's own animation slots; the header's other slots hold more inputs (docs/FIXTURES2.md).
const OWN: usize = 8;

/// SplitMix64, seeded by a name and a number.
struct Rng(u64);
impl Rng {
    fn new(name: &str, n: usize) -> Self {
        let h = name.bytes().fold(0xcbf2_9ce4_8422_2325u64, |h, b| (h ^ u64::from(b)).wrapping_mul(0x100_0000_01b3));
        Self(h ^ (n as u64).wrapping_mul(0x9E37_79B9_7F4A_7C15))
    }
    fn next(&mut self) -> u64 {
        self.0 = self.0.wrapping_add(0x9E37_79B9_7F4A_7C15);
        let mut z = self.0;
        z = (z ^ (z >> 30)).wrapping_mul(0xBF58_476D_1CE4_E5B9);
        z = (z ^ (z >> 27)).wrapping_mul(0x94D0_49BB_1331_11EB);
        z ^ (z >> 31)
    }
    /// 0..n
    fn int(&mut self, n: i32) -> i32 {
        ((self.next() >> 33) % n as u64) as i32
    }
    fn chance(&mut self) -> bool {
        self.int(2) == 1
    }
    fn f(&mut self, lo: f32, hi: f32) -> f32 {
        lo + (hi - lo) * ((self.next() >> 40) as f32 / 16_777_216.0)
    }
    fn pick<T: Copy>(&mut self, of: &[T]) -> T {
        of[self.int(of.len() as i32) as usize]
    }
}

/// The player's type as `load_player_type` makes it, on the zombie's facts (the species is the same).
fn player(res: &Resources, root: &str) -> Arc<MobType> {
    let models = EntityModelDocument::load(Path::new(root)).unwrap();
    let load = |key: &str| Arc::new(models.model(&format!("minecraft:{key}")).unwrap());
    let mut kind = res.types.types["minecraft:zombie"].clone();
    kind.id = "minecraft:player".into();
    kind.species = Species::Zombie;
    (kind.width, kind.height, kind.eye_height) = (0.6, 1.8, 1.62);
    kind.max_health = 20.0;
    kind.anim = Anim::Humanoid { zombie_arms: false };
    kind.model = load("player#main");
    kind.layers = Default::default();
    kind.layers.insert("player_slim#main".into(), load("player_slim#main"));
    Arc::new(kind)
}

struct Kinds<'a> {
    res: &'a Resources,
    player: Arc<MobType>,
}
impl Kinds<'_> {
    fn get(&self, name: &str) -> Option<Arc<MobType>> {
        if name == "player" {
            return Some(self.player.clone());
        }
        self.res.types.types.get(&format!("minecraft:{name}")).map(|k| Arc::new(k.clone()))
    }
}

/// What the header holds beside the mob: `v` and `vo` with the slots past Horizon's own.
struct Case {
    m: Mob,
    alpha: f32,
    now: [f32; 24],
    old: [f32; 24],
    keyframe: &'static str,
}

fn hold(m: &mut Mob, slot: usize, item: &str) {
    m.extra.set_slot_id(slot, Some(Arc::from(format!("minecraft:{item}"))));
}

/// Loaded with one arrow: a piglin's pose reads the stack, not the flag.
fn loaded_crossbow() -> ItemStack {
    let mut stack = ItemStack::new("minecraft:crossbow", 1);
    stack.data_mut().charged = vec![ItemStack::new("minecraft:arrow", 1)];
    stack
}

fn use_of(item: &str) -> UseAnimation {
    match item {
        "bow" => UseAnimation::Bow,
        "crossbow" => UseAnimation::Crossbow,
        "shield" => UseAnimation::Block,
        "trident" => UseAnimation::Trident,
        "spyglass" => UseAnimation::Spyglass,
        "goat_horn" => UseAnimation::TootHorn,
        "brush" => UseAnimation::Brush,
        _ => UseAnimation::None,
    }
}

/// The inputs every species has.
fn common(kinds: &Kinds, name: &str, n: usize, tag: &str) -> Option<(Case, Rng)> {
    let mut r = Rng::new(&format!("{name}{tag}"), n);
    let kind = kinds.get(name)?;
    let at = Vec3::new(f64::from(r.f(-4.0, 4.0)), f64::from(r.f(-4.0, 4.0)), f64::from(r.f(-4.0, 4.0)));
    let body = r.f(-180.0, 180.0);
    let mut m = Mob::new(1 + r.int(5000) as u32, kind, at, body);
    m.previous = Vec3::new(
        at.x + f64::from(r.f(-0.4, 0.4)),
        at.y + f64::from(r.f(-0.4, 0.4)),
        at.z + f64::from(r.f(-0.4, 0.4)),
    );
    (m.yaw, m.previous_yaw) = (body, body);
    m.body_yaw = body;
    m.previous_body_yaw = body + r.f(-20.0, 20.0);
    m.head_yaw = if n % 4 == 3 { r.f(-180.0, 180.0) } else { body + r.f(-75.0, 75.0) };
    m.previous_head_yaw = m.head_yaw + r.f(-20.0, 20.0);
    m.head_pitch = r.f(-90.0, 90.0);
    m.previous_head_pitch = (m.head_pitch + r.f(-20.0, 20.0)).clamp(-90.0, 90.0);
    m.limb_position = r.f(0.0, 60.0);
    m.limb_speed = r.f(0.0, 1.0);
    m.previous_limb_speed = r.f(0.0, 1.0);
    m.age = r.int(5000) as u32;
    m.on_ground = r.chance();
    m.fluids.in_water = false;
    m.velocity = Vec3::ZERO;
    m.health = m.kind.max_health;
    m.hurt_time = 0;
    m.death_time = 0;
    let alpha = match n % 3 {
        0 => 0.0,
        1 => 0.5,
        _ => r.f(0.0, 1.0),
    };
    Some((Case { m, alpha, now: [0.0; 24], old: [0.0; 24], keyframe: "" }, r))
}

/// `v[i]` now and a tick ago.
fn slot(m: &mut Mob, r: &mut Rng, i: usize, lo: f32, hi: f32) {
    m.anim.v[i] = r.f(lo, hi);
    m.anim.vo[i] = r.f(lo, hi);
}

fn random_case(kinds: &Kinds, name: &'static str, n: usize) -> Option<Case> {
    let (mut c, mut r) = common(kinds, name, n, "")?;
    let r = &mut r;
    let mut bits = 0u32;
    let m = &mut c.m;
    if n % 4 == 1 {
        m.hurt_time = 1 + r.int(10);
    }
    if n % 8 == 5 {
        m.health = 0.0;
        m.death_time = 1 + r.int(19);
    } else {
        m.health = (m.kind.max_health * r.f(0.05, 1.0)).max(1.0);
    }
    if n % 3 == 2 && name != "player" {
        m.extra.age = -24000;
    }
    if n % 2 == 0 {
        // A swing of six ticks.
        let t = r.int(6);
        m.ai.swing_time = t;
        m.ai.swinging = true;
        m.anim.attack_anim = t as f32 / 6.0;
        m.anim.attack_anim_o = (t - 1).max(0) as f32 / 6.0;
    }
    // Drawn for everybody, so that the later draws stay as they were; a player is never aggressive.
    m.ai.aggressive = r.chance() && name != "player";
    if n % 6 == 4 {
        m.extra.passenger = true;
    }
    m.extra.left_handed = n % 7 == 6;
    let e = &mut m.extra;
    match name {
        "player" => {
            (e.crouching, e.sprinting) = (n % 5 == 1, n % 5 == 2);
            if n % 3 != 0 {
                let item = r.pick(&["bow", "crossbow", "shield", "trident", "spyglass", "goat_horn", "brush", "stick", "stone"]);
                let off = n % 6 == 5;
                e.use_animation = use_of(item);
                if e.use_animation != UseAnimation::None {
                    e.using_item = 1 + r.int(30);
                    e.using_off_hand = off;
                    e.ints[5] = 25;
                }
                hold(m, usize::from(off), item);
            }
            if n % 6 == 3 {
                let s = &mut m.extra.swim;
                (s.old, s.amount) = (r.f(0.0, 1.0), r.f(0.0, 1.0));
                (s.visually, s.in_water) = (true, r.chance());
                m.fluids.in_water = s.in_water;
            }
        }
        "zombie" | "zombified_piglin" if r.chance() => hold(m, 0, "iron_sword"),
        "drowned" => {
            if r.chance() {
                hold(m, 0, "trident");
            }
            if r.chance() {
                let s = &mut m.extra.swim;
                (s.old, s.amount) = (r.f(0.0, 1.0), r.f(0.0, 1.0));
                (s.visually, s.in_water) = (true, true);
                m.fluids.in_water = true;
            }
        }
        "skeleton" if n % 3 != 0 => hold(m, 0, "bow"),
        "creeper" if r.chance() => {
            m.previous_swell = r.int(29);
            m.swell = m.previous_swell + 1;
        }
        "sheep" => e.anim_ticks = (r.int(60) - 19).max(0),
        "chicken" | "parrot" => {
            let a = &mut m.anim;
            (a.flap, a.flap_o) = (r.f(0.0, 20.0), r.f(0.0, 20.0));
            (a.flap_speed, a.flap_speed_o) = (r.f(0.0, 1.0), r.f(0.0, 1.0));
            m.extra.sitting_pose = name == "parrot" && n % 4 == 2;
        }
        "enderman" => {
            e.flag = r.chance();
            if r.chance() {
                e.carried = Some(kinds.res.state("grass_block"));
                bits |= 1;
            }
        }
        "slime" | "magma_cube" | "sulfur_cube" => {
            e.size = r.pick(&[1, 2, 4]);
            slot(m, r, 0, -0.5, 1.0);
        }
        "ghast" | "strider" => e.flag = r.chance(),
        "iron_golem" => match n % 3 {
            0 => e.anim_ticks = 1 + r.int(10),
            1 => e.counter = 1 + r.int(400),
            _ => {}
        },
        "ravager" => match n % 4 {
            0 => e.anim_ticks = 1 + r.int(10),
            1 => e.counter = 1 + r.int(40),
            2 => e.counter2 = 1 + r.int(20),
            _ => {}
        },
        "witch" if r.chance() => hold(m, 0, "potion"),
        "villager" => e.ints[0] = (r.int(80) - 40).max(0),
        "wolf" => {
            (e.tame, e.sitting_pose, e.flag2) = (r.chance(), n % 4 == 2, r.chance());
            e.sitting = e.sitting_pose;
            slot(m, r, 0, 0.0, 1.0);
            slot(m, r, 1, 0.0, 2.0);
        }
        "cat" | "ocelot" => {
            (e.sitting_pose, e.sprinting) = (name == "cat" && n % 4 == 2, n % 4 == 1);
            e.sitting = e.sitting_pose;
            if n % 4 == 3 {
                e.pose = horizon_client::mobs::sync::CROUCHING;
            }
            if name == "cat" && n % 4 == 0 {
                (0..3).for_each(|i| slot(m, r, i, 0.0, 1.0));
            }
        }
        "horse" | "donkey" => {
            (0..3).for_each(|i| {
                if r.chance() {
                    slot(m, r, i, 0.0, 1.0)
                }
            });
            m.anim.v[3] = (r.int(12) - 4).max(0) as f32;
            m.anim.vo[3] = (m.anim.v[3] - 1.0).max(0.0);
            m.fluids.in_water = n % 5 == 3;
            if name == "donkey" && r.chance() {
                m.extra.chested = true;
                bits |= 2;
            }
        }
        "llama" if r.chance() => {
            e.chested = true;
            bits |= 2;
        }
        "squid" => {
            slot(m, r, 1, 0.0, 0.785);
            slot(m, r, 2, -90.0, 0.0);
            slot(m, r, 3, 0.0, 360.0);
            m.fluids.in_water = true;
        }
        "cod" | "salmon" | "tropical_fish" | "pufferfish" | "dolphin" => {
            m.fluids.in_water = r.chance();
            match name {
                "salmon" => m.extra.variant = r.int(3) as u8,
                "tropical_fish" => m.extra.variant = r.int(12) as u8,
                "pufferfish" => m.extra.size = r.int(3),
                "dolphin" if r.chance() => m.velocity = Vec3::new(0.125, 0.0, -0.25),
                _ => {}
            }
        }
        "pig" | "cow" | "frog" => {
            e.variant = r.int(3) as u8;
            m.fluids.in_water = name == "frog" && r.chance();
        }
        "hoglin" => e.anim_ticks = (r.int(16) - 5).max(0),
        "vex" => {
            e.flag = r.chance();
            if r.chance() {
                hold(m, 0, "iron_sword");
            }
        }
        "phantom" => e.size = r.int(6),
        "elder_guardian" => {
            slot(m, r, 0, 0.0, 30.0);
            slot(m, r, 2, 0.0, 1.0);
            m.anim.v[3] = r.f(-2.0, 2.0);
            m.anim.v[4] = r.int(2) as f32;
        }
        "turtle" => {
            (e.flag, e.flag2) = (r.chance(), r.chance());
            m.fluids.in_water = r.chance();
        }
        "polar_bear" => slot(m, r, 0, 0.0, 6.0),
        "fox" => {
            e.ints[0] = r.pick(&[0, 1, 4, 4 | 16, 32, 64, 8, 0]);
            slot(m, r, 0, 0.0, 1.0);
            slot(m, r, 1, 0.0, 5.0);
        }
        "camel" => e.anim_ticks = (r.int(80) - 25).max(0),
        "bat" => {
            e.bat_flags = r.int(2) as i8;
            bits |= 32 * e.bat_flags as u32;
            // One of the two always runs in the game.
            let ago = (r.int(40) as u32).min(m.age);
            m.anim.states[e.bat_flags as usize].start((m.age - ago) as f32);
            c.keyframe = names(name, false)[e.bat_flags as usize];
            bits |= ago << 16;
        }
        "allay" => {
            e.flag = r.chance();
            e.ints[4] = r.int(55);
            slot(m, r, 0, 0.0, 5.0);
            slot(m, r, 1, 0.0, 15.0);
        }
        "warden" => {
            slot(m, r, 0, 0.0, 10.0);
            slot(m, r, 1, 0.0, 10.0);
        }
        "copper_golem" if r.chance() => hold(m, 0, "stick"),
        "shulker" => {
            e.variant3 = r.int(6) as u8;
            slot(m, r, 0, 0.0, 1.0);
        }
        "wither" => {
            e.counter = (r.int(440) - 220).max(0);
            (0..4).for_each(|i| slot(m, r, i, -90.0, 90.0));
        }
        "pillager" | "illusioner" | "piglin" | "vindicator" => {
            let item = match name {
                "vindicator" => "iron_axe",
                "illusioner" => "bow",
                "piglin" if r.chance() => "golden_sword",
                _ => "crossbow",
            };
            if n % 4 != 3 {
                hold(m, 0, item);
            }
            if item == "crossbow" && n % 3 == 1 {
                m.extra.using_item = 1 + r.int(25);
                m.extra.use_animation = UseAnimation::Crossbow;
                m.extra.ints[5] = 25;
            }
            // Only who holds the crossbow loads it.
            m.extra.flag = item == "crossbow" && n % 3 == 1 && n % 4 != 3;
            m.extra.charged = item == "crossbow" && n % 3 == 2;
            if m.extra.charged && n % 4 != 3 {
                m.extra.set_main_hand_stack(Some(loaded_crossbow()));
            }
            if name == "illusioner" {
                m.extra.variant2 = r.int(2) as u8;
            }
        }
        "evoker" => e.variant2 = r.int(2) as u8,
        "axolotl" => {
            let (water, ground, moving) = (r.chance(), r.chance(), r.chance());
            m.extra.axolotl.playing_dead = n % 4 == 1;
            let (baby, ticks) = (m.is_baby(), 1 + r.int(12));
            for t in 0..ticks {
                let age = m.age as f32 - (ticks - 1 - t) as f32;
                m.extra.axolotl.tick(baby, water, ground, moving, age);
            }
            // The young one's animation that runs, and since when, as in the keyframe cases.
            let mut running = m.extra.axolotl.states.iter().enumerate().filter_map(|(i, s)| Some((i, s.started?)));
            if let Some((i, start)) = running.next().filter(|_| baby) {
                c.keyframe = names(name, true)[i];
                bits |= ((m.age as f32 - start) as u32) << 16;
            }
            assert!(running.next().is_none(), "more than one animation runs");
        }
        _ => {}
    }
    finish(&mut c, bits);
    Some(c)
}

/// Fills the header's 24 slots from the mob.
fn finish(c: &mut Case, bits: u32) {
    let m = &c.m;
    c.now[..OWN].copy_from_slice(&m.anim.v);
    c.old[..OWN].copy_from_slice(&m.anim.vo);
    let e = &m.extra;
    if m.species() == Species::Axolotl {
        for i in 0..4 {
            (c.now[i], c.old[i]) = (e.axolotl.factor(i, 1.0), e.axolotl.factor(i, 0.0));
        }
    }
    let mut put = |i: usize, now: f32, old: f32| (c.now[i], c.old[i]) = (now, old);
    put(8, m.anim.flap, m.anim.flap_o);
    put(9, m.anim.flap_speed, m.anim.flap_speed_o);
    put(10, m.swell as f32, m.previous_swell as f32);
    put(11, e.anim_ticks as f32, 0.0);
    put(12, e.using_item as f32, e.use_animation as u8 as f32);
    put(13, e.swim.amount, e.swim.old);
    put(14, m.velocity.x as f32, 0.0);
    put(15, m.velocity.y as f32, 0.0);
    put(16, m.velocity.z as f32, 0.0);
    (0..6).for_each(|i| put(17 + i, e.ints[i] as f32, 0.0));
    let bits = bits
        | u32::from(e.charged) * 4
        | u32::from(e.using_off_hand) * 8
        | u32::from(e.pose == horizon_client::mobs::sync::CROUCHING) * 16
        | u32::from(e.swim.visually) * 64
        | u32::from(e.swim.in_water) * 128;
    put(23, bits as f32, 0.0);
}

fn names(name: &str, baby: bool) -> &'static [&'static str] {
    match (name, baby) {
        ("bat", _) => &["BatAnimation.BAT_FLYING", "BatAnimation.BAT_RESTING"],
        ("armadillo", false) => &[
            "ArmadilloAnimation.ARMADILLO_ROLL_OUT",
            "ArmadilloAnimation.ARMADILLO_ROLL_UP",
            "ArmadilloAnimation.ARMADILLO_PEEK",
        ],
        ("armadillo", true) => &[
            "BabyArmadilloAnimation.ARMADILLO_BABY_ROLL_OUT",
            "BabyArmadilloAnimation.ARMADILLO_BABY_ROLL_UP",
            "BabyArmadilloAnimation.ARMADILLO_BABY_PEEK",
        ],
        ("frog", _) => &[
            "FrogAnimation.FROG_JUMP",
            "FrogAnimation.FROG_CROAK",
            "FrogAnimation.FROG_TONGUE",
            "FrogAnimation.FROG_IDLE_WATER",
        ],
        ("rabbit", false) => &["RabbitAnimation.HOP", "RabbitAnimation.IDLE_HEAD_TILT"],
        ("rabbit", true) => &["BabyRabbitAnimation.HOP", "BabyRabbitAnimation.IDLE_HEAD_TILT"],
        ("camel", false) => &[
            "CamelAnimation.CAMEL_SIT",
            "CamelAnimation.CAMEL_SIT_POSE",
            "CamelAnimation.CAMEL_STANDUP",
            "CamelAnimation.CAMEL_IDLE",
            "CamelAnimation.CAMEL_DASH",
        ],
        ("camel", true) => &[
            "CamelBabyAnimation.CAMEL_BABY_SIT",
            "CamelBabyAnimation.CAMEL_BABY_SIT_POSE",
            "CamelBabyAnimation.CAMEL_BABY_STANDUP",
            "CamelBabyAnimation.CAMEL_BABY_IDLE",
            "CamelBabyAnimation.CAMEL_BABY_DASH",
        ],
        ("sniffer", _) => &[
            "SnifferAnimation.SNIFFER_HAPPY",
            "SnifferAnimation.SNIFFER_SNIFFSNIFF",
            "SnifferAnimation.SNIFFER_LONGSNIFF",
            "SnifferAnimation.SNIFFER_DIG",
            "SnifferAnimation.SNIFFER_STAND_UP",
        ],
        ("warden", _) => &[
            "WardenAnimation.WARDEN_ROAR",
            "WardenAnimation.WARDEN_SNIFF",
            "WardenAnimation.WARDEN_EMERGE",
            "WardenAnimation.WARDEN_DIG",
            "WardenAnimation.WARDEN_ATTACK",
            "WardenAnimation.WARDEN_SONIC_BOOM",
        ],
        ("breeze", _) => &[
            "BreezeAnimation.IDLE",
            "BreezeAnimation.SHOOT",
            "BreezeAnimation.SLIDE",
            "BreezeAnimation.SLIDE_BACK",
            "BreezeAnimation.INHALE",
            "BreezeAnimation.JUMP",
        ],
        ("creaking", _) => &[
            "CreakingAnimation.CREAKING_ATTACK",
            "CreakingAnimation.CREAKING_INVULNERABLE",
            "CreakingAnimation.CREAKING_DEATH",
        ],
        ("copper_golem", _) => &[
            "CopperGolemAnimation.COPPER_GOLEM_IDLE",
            "CopperGolemAnimation.COPPER_GOLEM_CHEST_INTERACTION_NOITEM_GET",
            "CopperGolemAnimation.COPPER_GOLEM_CHEST_INTERACTION_NOITEM_NOGET",
            "CopperGolemAnimation.COPPER_GOLEM_CHEST_INTERACTION_ITEM_DROP",
            "CopperGolemAnimation.COPPER_GOLEM_CHEST_INTERACTION_ITEM_NODROP",
        ],
        ("axolotl", true) => &[
            "BabyAxolotlAnimation.AXOLOTL_WALK_FLOOR",
            "BabyAxolotlAnimation.BABY_AXOLOTL_SWIM",
            "BabyAxolotlAnimation.WALK_FLOOR_UNDERWATER",
            "BabyAxolotlAnimation.BABY_AXOLOTL_IDLE_FLOOR",
            "BabyAxolotlAnimation.IDLE_UNDERWATER",
            "BabyAxolotlAnimation.IDLE_FLOOR_UNDERWATER",
            "BabyAxolotlAnimation.BABY_AXOLOTL_PLAY_DEAD",
        ],
        _ => &[],
    }
}

/// Each keyframe animation of a species, started 0, 7 and 33 ticks ago.
fn keyframe_cases(kinds: &Kinds, name: &'static str) -> Vec<Case> {
    let mut out = Vec::new();
    for baby in [false, true] {
        for (i, key) in names(name, baby).iter().copied().enumerate() {
            if baby && names(name, false).first() == names(name, true).first() {
                continue;
            }
            for ago in [0u32, 7, 33] {
                let n = out.len();
                let (mut c, _) = common(kinds, name, n, "#keyframes").unwrap();
                let m = &mut c.m;
                m.age += 33;
                if baby {
                    m.extra.age = -24000;
                    assert!(m.is_baby(), "{name} has no baby");
                }
                let start = (m.age - ago) as f32;
                let mut bits = ago << 16;
                if name == "axolotl" {
                    m.extra.axolotl.states[i].start(start);
                } else {
                    m.anim.states[i].start(start);
                }
                if name == "bat" {
                    m.extra.bat_flags = i as i8;
                    bits |= 32 * i as u32;
                }
                c.keyframe = key;
                finish(&mut c, bits);
                out.push(c);
            }
        }
    }
    out
}

/// The names of the parts, parents first, without the pieces Horizon splits limbs into for mods.
fn parts<'a>(part: &'a Part, out: &mut Vec<&'a str>) {
    let split = LIMBS.iter().any(|l| [l.half, l.half_overlay, l.filler, l.filler_overlay].contains(&&*part.name));
    if !split && !out.contains(&&*part.name) {
        out.push(&part.name);
    }
    part.children.iter().for_each(|p| parts(p, out));
}

fn write(data: &Data, res: &Resources, name: &str, c: &Case, out: &mut Out) {
    let (m, alpha) = (&c.m, c.alpha);
    let (key, _) = render::body(m);
    let model = m.kind.layer(&key).unwrap_or(&m.kind.model);
    let state = anim::state(m, alpha);
    let mut poses = Poses::new(model);
    anim::setup(m, &state, &mut poses, &res.data.animations);
    let base = render::base_transform(m, alpha, DVec3::ZERO);
    let mut list = Vec::new();
    parts(model, &mut list);

    let start = out.0.len();
    out.fixed(name.as_bytes(), 32);
    let full = if key == "main" { format!("{name}#main") } else { key.to_string() };
    out.fixed(full.as_bytes(), 48);
    out.f32(alpha);
    out.u32(list.len() as u32);
    for p in [m.position, m.previous] {
        out.v3([p.x, p.y, p.z]);
    }
    for v in [m.body_yaw, m.head_yaw, m.head_pitch, m.previous_body_yaw, m.previous_head_yaw, m.previous_head_pitch] {
        out.f32(v);
    }
    for v in [m.limb_position, m.limb_speed, m.previous_limb_speed, state.swing] {
        out.f32(v);
    }
    for v in [m.age as i32, m.id as i32, m.hurt_time, m.death_time, m.ai.swing_time] {
        out.i32(v);
    }
    for v in [m.health, m.kind.max_health, m.height()] {
        out.f32(v);
    }
    let e = &m.extra;
    out.u32(
        [
            m.is_baby(),
            e.crouching,
            e.sprinting,
            m.ai.aggressive,
            m.fluids.in_water,
            m.on_ground,
            m.main_arm_left(),
            e.passenger,
            e.sitting_pose,
            e.flag && matches!(name, "enderman" | "vex" | "ghast"),
            e.tame,
        ]
        .iter()
        .enumerate()
        .map(|(i, b)| u32::from(*b) << i)
        .sum(),
    );
    for slot in 0..6 {
        out.u32(e.slot_stack(slot).map_or(0, |s| u32::from(data.id(&s.item)) + 1));
    }
    for v in [
        i32::from(e.variant),
        i32::from(e.variant2),
        i32::from(e.variant3),
        e.size,
        e.counter,
        e.counter2,
        i32::from(e.flag),
        i32::from(e.flag2),
    ] {
        out.i32(v);
    }
    let white = if name == "creeper" {
        let swelling = (m.previous_swell as f32 + alpha * (m.swell - m.previous_swell) as f32) / (m.max_swell - 2) as f32;
        overlay::white_column(overlay::creeper_progress(swelling)).min(15)
    } else {
        0
    };
    out.u32(if render::red_overlay(m) { 16 } else { white });
    c.now.iter().chain(&c.old).for_each(|v| out.f32(*v));
    // An animation's name can be longer than the 48 bytes: its end tells it apart.
    let k = c.keyframe.as_bytes();
    out.fixed(&k[k.len().saturating_sub(48)..], 48);
    assert_eq!(out.0.len() - start, 512);

    for part in list {
        let t = render::part_matrix(model, base, &poses, part, 0.0).unwrap();
        out.fixed(part.as_bytes(), 28);
        out.u32(u32::from(poses.is_hidden_named(part)) | u32::from(poses.skips_named(part)) << 1);
        let t = t.to_cols_array();
        assert!(t.iter().all(|v| v.is_finite()), "{name}: {part} is not finite");
        t.iter().for_each(|v| out.f32(*v));
    }
}

fn hands(data: &Data, res: &Resources, kinds: &Kinds, dir: &str) {
    const HELD: [(&str, &[&str]); 12] = [
        ("player", &["bow", "crossbow", "shield", "trident", "spyglass", "goat_horn", "brush", "stick"]),
        ("zombie", &["iron_sword"]),
        ("skeleton", &["bow", "iron_sword"]),
        ("pillager", &["crossbow"]),
        ("vindicator", &["iron_axe"]),
        ("piglin", &["golden_sword", "crossbow"]),
        ("vex", &["iron_sword"]),
        ("fox", &["stick"]),
        ("witch", &["potion", "stick"]),
        ("copper_golem", &["stick"]),
        ("allay", &["stick"]),
        ("villager", &["stick"]),
    ];
    let mut out = Out::default();
    let mut count = 0;
    for (name, items) in HELD {
        for item in items {
            for (left, using) in [(false, false), (true, false), (false, true), (true, true)] {
                let animation = use_of(item);
                if using && (name != "player" || animation == UseAnimation::None) {
                    continue;
                }
                for n in 0..4 {
                    let (mut c, _) = common(kinds, name, n, item).unwrap();
                    let m = &mut c.m;
                    // Whatever the record has no room for is at rest.
                    (m.position, m.previous, m.id, m.age) = (Vec3::ZERO, Vec3::ZERO, 1, 0);
                    (m.limb_position, m.limb_speed, m.previous_limb_speed) = (0.0, 0.0, 0.0);
                    m.ai.aggressive = name != "player";
                    hold(m, usize::from(left), item);
                    // Piglin::extract_admiration: gold in the off hand is admired.
                    m.extra.piglin_loved_offhand = name == "piglin" && left && *item == "golden_sword";
                    if using {
                        m.extra.using_item = 20;
                        m.extra.using_off_hand = left;
                        m.extra.use_animation = animation;
                        m.extra.ints[5] = 25;
                    }
                    let t = if using && *item == "spyglass" {
                        render::held_to_eye_matrix(m, 1.0, DVec3::ZERO, &res.data, left)
                    } else {
                        render::held_item_transform(m, 1.0, DVec3::ZERO, &res.data, left)
                    };
                    let Some(t) = t else { continue };
                    out.fixed(name.as_bytes(), 32);
                    out.u32(u32::from(left) | u32::from(using) << 1);
                    out.u32(u32::from(data.id(&format!("minecraft:{item}"))) + 1);
                    for v in [m.body_yaw, m.head_yaw, m.head_pitch, m.previous_body_yaw, m.previous_head_yaw, m.previous_head_pitch] {
                        out.f32(v);
                    }
                    t.to_cols_array().iter().for_each(|v| out.f32(*v));
                    count += 1;
                }
            }
        }
    }
    assert!(count > 0);
    out.save(dir, "em_hand.bin", 128);
}

pub fn dump(data: &Data, res: &Resources, root: &str, dir: &str) {
    let kinds = Kinds { res, player: player(res, root) };
    let mut out = Out::default();
    let (mut cases, mut frames) = (0, 0);
    for name in SPECIES {
        if kinds.get(name).is_none() {
            println!("em_pose: no type {name}");
            continue;
        }
        for n in 0..CASES {
            write(data, res, name, &random_case(&kinds, name, n).unwrap(), &mut out);
            cases += 1;
        }
        for c in keyframe_cases(&kinds, name) {
            assert!(res.data.animations.contains_key(c.keyframe), "no animation {}", c.keyframe);
            write(data, res, name, &c, &mut out);
            frames += 1;
        }
    }
    println!("em_pose: {cases} cases and {frames} keyframe cases");
    out.save(dir, "em_pose.bin", 32);
    hands(data, res, &kinds, dir);
}
