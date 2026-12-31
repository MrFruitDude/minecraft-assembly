//! Fixture for test/t_ent_bounce.s: how a mob and an item leave slime, a bed and a shelf mushroom, worked out by Horizon's own
//! movement_restitution.rs and entities.rs vertical_bounce_velocity.
//!   sed -n '/^const ITEM_GRAVITY/p;/^const ITEM_SLIME_BOUNCE/p;/^pub fn vertical_bounce_velocity/,/^}/p' \
//!     reference/horizon/crates/horizon-client/src/entities.rs > build/gm/oracle/item_bounce.rs
//! then build like climb_oracle.rs and run with the output file. Rows of {u32 kind 0 slime 1 bed 2 shelf mushroom 3 stone, u32 0;
//! f64 feet above the top of the block, speed before; f64 a mob's speed after its move and an item's after its tick}
#![allow(dead_code)]
use horizon_core::{geometry::Vec3, position::BlockPos};
mod registry {
    #[derive(Clone, Copy, Debug)]
    pub struct BlockStateId(pub u32);
}
#[path = "../reference/horizon/crates/horizon-world/src/movement_restitution.rs"]
mod movement_restitution;
include!("../build/gm/oracle/item_bounce.rs");
use movement_restitution::*;
use registry::BlockStateId;

const BLOCK: [f32; 4] = [1.0, 0.75, 0.75, 0.0];
struct Mob(Vec3);
type R<T> = Result<T, ()>;
impl RestitutionWorld for Mob {
    type Error = ();
    fn suppressing_bounce(&mut self) -> R<bool> { Ok(false) }
    fn entity_bounciness(&mut self) -> R<f64> { Ok(0.0) }
    fn velocity(&mut self) -> R<Vec3> { Ok(self.0) }
    fn effective_gravity(&mut self) -> R<f64> { Ok(0.08) }
    fn block_suppresses_bounce(&mut self, _: BlockStateId) -> R<bool> { Ok(false) }
    fn block_bounce_restitution(&mut self, b: BlockStateId) -> R<f32> { Ok(BLOCK[b.0 as usize]) }
    fn air_drag(&mut self) -> R<f32> { Ok(0.98) }
    fn movement_support_position(&mut self) -> R<BlockPos> { Ok(BlockPos::new(0, 0, 0)) }
    fn bounce_on(&mut self, _: BlockStateId, _: BlockPos, _: f64, v: Vec3) -> R<Vec3> { Ok(v) }
    fn bounce_event(&mut self) -> R<()> { Ok(()) }
    fn mark_position_for_sync(&mut self) {}
    fn set_velocity(&mut self, v: Vec3) -> R<()> { self.0 = v; Ok(()) }
}
fn main() {
    let mut out = vec![];
    let mut n = 0u32;
    for kind in 0..4u32 {
        for h in [0.0, 0.03125, 0.0625, 0.25, 0.4375] {
            for v in [-0.05, -0.0799, -0.0801, -0.1, -0.12, -0.3, -0.5123, -0.77, -1.3, -2.2, -3.9] {
                if v > -h || v == -h { continue }
                let mut m = Mob(Vec3::new(0.0, v, 0.0));
                restitute_movement(&mut m, RestitutionInput { block: BlockStateId(kind), collided_x: false, collided_z: false, vertical_collision: true,
                    collision_below: true, living: true, resolved_movement: Vec3::new(0.0, -h, 0.0), fall_distance: 0.0 }).unwrap();
                // ItemEntity.tick: gravity, the move, 0.98 of what is left
                let item = vertical_bounce_velocity(v - ITEM_GRAVITY, -h, ITEM_GRAVITY, true, BLOCK[kind as usize]) * f64::from(0.98f32);
                out.extend(kind.to_le_bytes()); out.extend(0u32.to_le_bytes());
                for x in [h, v, m.0.y, item] { out.extend(x.to_le_bytes()) }
                n += 1;
            }
        }
    }
    let mut all = n.to_le_bytes().to_vec(); all.extend([0; 4]); all.extend(out);
    std::fs::write(std::env::args().nth(1).unwrap(), all).unwrap();
    println!("{n} rows");
}
