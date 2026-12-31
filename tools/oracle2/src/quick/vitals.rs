//! Food, armour and fall damage, through Horizon's own functions. The worlds below only hand back the
//! inputs. Hits, effects and throws are in the client binary (src/client/vitals.rs).
use crate::out::Out;
use horizon_core::{
    geometry::Vec3,
    random::{RandomSource, XoroshiroRandom},
};
use horizon_world::{
    combat_rules::ArmorWorld,
    damage_reduction::{self, Bypass, DamageReductionWorld},
    food::{Difficulty, FoodData, FoodWorld},
    living_fall::{self, LivingFallWorld},
};
use std::convert::Infallible;

type R<T> = Result<T, Infallible>;

fn below(rng: &mut XoroshiroRandom, n: i32) -> i32 {
    rng.next_int_bound(n).unwrap()
}
fn pick(rng: &mut XoroshiroRandom, list: &[f32]) -> f32 {
    list[below(rng, list.len() as i32) as usize]
}

pub fn dump(dir: &str) {
    food(dir);
    armor(dir);
    fall(dir);
}

struct Eater {
    difficulty: Difficulty,
    health: f32,
}
impl FoodWorld for Eater {
    type Error = Infallible;
    type Level = ();
    fn level(&mut self, _: &mut FoodData) -> R<()> {
        Ok(())
    }
    fn difficulty(&mut self, _: (), _: &mut FoodData) -> R<Difficulty> {
        Ok(self.difficulty)
    }
    fn natural_regeneration(&mut self, _: (), _: &mut FoodData) -> R<bool> {
        Ok(true)
    }
    fn can_heal_naturally(&mut self, _: &mut FoodData) -> R<bool> {
        Ok(self.health > 0.0 && self.health < 20.0)
    }
    fn heal_naturally(&mut self, _: &mut FoodData, v: f32) -> R<()> {
        self.health = (self.health + v).min(20.0);
        Ok(())
    }
    fn health(&mut self, _: &mut FoodData) -> R<f32> {
        Ok(self.health)
    }
    fn hurt_starvation(&mut self, _: (), _: &mut FoodData, v: f32) -> R<()> {
        self.health = (self.health - v).max(0.0);
        Ok(())
    }
}

/// vit_food.bin, 32 bytes: 8 players of 2000 ticks whose health the food really heals and hurts.
fn food(dir: &str) {
    use Difficulty::{Easy, Hard, Normal, Peaceful};
    let mut out = Out::default();
    let players = [
        (20, 5.0, 1.0, Normal, 0.0),
        (20, 20.0, 1.0, Normal, 0.0),
        (18, 0.0, 10.0, Normal, 0.01),
        (20, 5.0, 20.0, Normal, 0.1),
        (0, 0.0, 20.0, Easy, 0.0),
        (0, 0.0, 20.0, Normal, 0.0),
        (0, 0.0, 20.0, Hard, 0.0),
        (6, 2.0, 15.0, Peaceful, 0.05),
    ];
    for (n, (food, saturation, health, difficulty, tired)) in players.into_iter().enumerate() {
        let mut f = FoodData { food, saturation, exhaustion: 0.0, timer: 0 };
        let mut w = Eater { difficulty, health };
        for tick in 1..=2000 {
            f.add_exhaustion(tired);
            f.tick(&mut w).unwrap();
            out.u32(n as u32);
            out.u32(tick);
            out.i32(f.food);
            out.f32(f.saturation);
            out.f32(f.exhaustion);
            out.i32(f.timer);
            out.f32(w.health);
            out.u32(0);
        }
    }
    out.save(dir, "vit_food.bin", 32);
}

#[derive(Clone, Copy, Default)]
struct Victim {
    armor: f64,
    toughness: f64,
    /// -1: no Resistance.
    amplifier: i32,
    protection: f32,
}
impl ArmorWorld for Victim {
    type Error = Infallible;
    type Weapon = ();
    type ServerLevel = ();
    fn weapon(&mut self) -> R<Option<()>> {
        Ok(None)
    }
    fn server_level(&mut self) -> R<Option<()>> {
        Ok(Some(()))
    }
    fn modify_armor_effectiveness(&mut self, _: (), _: (), v: f32) -> R<f32> {
        Ok(v)
    }
    fn invalid_armor_clamp(&mut self) -> Infallible {
        unreachable!()
    }
}
impl DamageReductionWorld for Victim {
    fn bypasses(&mut self, _: Bypass) -> R<bool> {
        Ok(false)
    }
    fn hurt_armor(&mut self, _: f32) -> R<()> {
        Ok(())
    }
    fn armor_value(&mut self) -> R<i32> {
        Ok(damage_reduction::armor_from_attribute(self.armor))
    }
    fn toughness_attribute(&mut self) -> R<f64> {
        Ok(self.toughness)
    }
    fn has_resistance(&mut self) -> R<bool> {
        Ok(self.amplifier >= 0)
    }
    fn resistance_amplifier(&mut self) -> R<i32> {
        Ok(self.amplifier)
    }
    fn victim_is_server_player(&self) -> bool {
        true
    }
    fn award_resisted(&mut self, _: i32) -> R<()> {
        Ok(())
    }
    fn attacker_is_server_player(&mut self) -> R<bool> {
        Ok(false)
    }
    fn award_dealt_resisted(&mut self, _: i32) -> R<()> {
        Ok(())
    }
    fn damage_protection(&mut self, _: ()) -> R<f32> {
        Ok(self.protection)
    }
}
/// vit_armor.bin, 32 bytes: every combination.
fn armor(dir: &str) {
    let mut out = Out::default();
    for damage in [0.5f32, 1.0, 3.0, 4.5, 7.0, 10.0, 19.0, 40.0, 100.0] {
        for armor in [0.0f32, 1.0, 7.0, 15.0, 20.0, 30.0] {
            for toughness in [0.0f32, 2.0, 8.0, 12.0] {
                for protection in [0.0f32, 4.0, 10.0, 16.0, 20.0, 32.0] {
                    for amplifier in [-1, 0, 1, 3, 4] {
                        let mut v =
                            Victim { armor: armor.into(), toughness: toughness.into(), amplifier, protection };
                        let after = damage_reduction::after_armor(&mut v, damage).unwrap();
                        [damage, armor, toughness, protection].iter().for_each(|x| out.f32(*x));
                        out.i32(amplifier);
                        out.f32(after);
                        out.f32(damage_reduction::after_magic(&mut v, after).unwrap().damage);
                        out.u32(0);
                    }
                }
            }
        }
    }
    out.save(dir, "vit_armor.bin", 32);
}

struct Faller {
    safe: f64,
    multiplier: f64,
    immune: bool,
}
impl LivingFallWorld for Faller {
    type Error = Infallible;
    type Sound = bool;
    fn impact_position(&self) -> Option<Vec3> {
        None
    }
    fn y(&self) -> f64 {
        0.0
    }
    fn reset_impulse(&mut self) -> R<()> {
        Ok(())
    }
    fn try_reset_impulse(&mut self) -> R<()> {
        Ok(())
    }
    fn immune_to_fall_damage(&mut self) -> R<bool> {
        Ok(self.immune)
    }
    fn propagate_fall_to_passengers(&mut self, _: f64, _: f32) -> R<()> {
        Ok(())
    }
    fn safe_fall_distance(&mut self) -> R<f64> {
        Ok(self.safe)
    }
    fn fall_damage_multiplier(&mut self) -> R<f64> {
        Ok(self.multiplier)
    }
    fn fall_sound(&mut self, big: bool) -> R<bool> {
        Ok(big)
    }
    fn play_fall_sound(&mut self, _: bool) -> R<()> {
        Ok(())
    }
    fn play_block_fall_sound(&mut self) -> R<()> {
        Ok(())
    }
    fn hurt(&mut self, _: f32) -> R<()> {
        Ok(())
    }
}

/// vit_fall.bin, 40 bytes.
fn fall(dir: &str) {
    let mut out = Out::default();
    let mut rng = XoroshiroRandom::new(9004);
    for i in 0..6000 {
        let distance = match i % 3 {
            0 => f64::from(below(&mut rng, 80)) * 0.5,
            1 => rng.next_double() * 60.0,
            // Around whole numbers, where the added 1e-6 decides.
            _ => f64::from(below(&mut rng, 40)) + (rng.next_double() - 0.5) * 4e-6,
        };
        let mut w = Faller {
            safe: [3.0, 3.0, 3.0, 6.0, 0.0, 4.5][below(&mut rng, 6) as usize],
            multiplier: [1.0, 1.0, 0.5, 0.0, 2.0][below(&mut rng, 5) as usize],
            immune: below(&mut rng, 16) == 0,
        };
        let block = pick(&mut rng, &[1.0, 1.0, 0.2, 0.5, 0.0, 2.0]);
        out.f64(distance);
        out.f64(w.safe);
        out.f64(w.multiplier);
        out.f32(block);
        out.u32(u32::from(w.immune));
        out.i32(living_fall::calculate_fall_damage(&mut w, distance, block).unwrap());
        out.u32(u32::from(living_fall::cause_living_fall_damage(&mut w, distance, block).unwrap()));
    }
    out.save(dir, "vit_fall.bin", 40);
}
