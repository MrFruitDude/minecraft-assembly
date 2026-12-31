# Item frames and paintings: src/hanging.s

Ported from `reference/horizon/crates/horizon-client/src/`: `game/entities/{frames,paintings,melee,explosion,pick_entity}.rs`, `entities.rs` (bounds), `entity_nbt.rs`, `entity_nbt/hanging.rs`, `game/blocks/{level_access,piston_push}.rs`, `creative.rs`; and `crates/horizon-gameplay/src/paintings.rs`. Sizes of paintings, the tag `placeable`, sounds and items come from the pack.

## Exports

| Function | Who calls it |
|---|---|
| `_hang_init()` → 0 / −1 | main.s, after `_stand_init` |
| `_hang_use_on(LVL*, PL*, SK*, const HT*)` → 0 not ours, 1 hung up, 2 the click ends | survive.s, after `_veh_use_on` |
| `_hang_use(EN*, IV*, const PL*)` → −1 does not hang, 0 nothing, 1 click used up | alive.s `_al_interact`, after `_stand_use` |
| `_hang_strike(EN*, const PL*)` → 0 does not hang, 1 done, 2 refused: attack strength starts anew | survive.s `_sv_attack` |
| `_hang_hurt`, `_hang_tick`, `_hang_nbt_read`, `_hang_nbt_write` | registered by `_hang_init` |
| `_hang_signal(LVL*, x, y, z, facing)` → 0..8, −1 | `_blk_fx[FX_FRAME]`, set by `_hang_init` |
| `_hang_pick(const EN*, SK *out)` → 1 | survive.s `_sv_pick_entity` |
| `_hang_refit(EN*)` | after HG_POS, HG_FACE, EN_STACK or HG_VARIANT changed: box, position, yaw. Also right for a server's |
| `_hang_framed(const EN*)` → 1 for an item frame or a glow one, a server's too | client.s `Lname` |
| `_hang_survives(const EN*)` → 0, 1 | itself |
| `_hang_moved(EN*)` | gamecmd.s, after `/tp` moved it: the box goes along |
| `_hang_killed(EN*)` | gamecmd.s, before `/kill` removes it: nothing falls, the map forgets it |
| `_hang_lid(LVL*, const f64 box[6])` | **nobody yet**: the lid of a shulker box or a shulker that opens |
| `_hang_presets(w0 0 placeable, 1 the others, u32 out[], cap)` → n; `_hang_variant(const SK*, u32 size[2])` → name or 0 | **nobody yet**: creative inventory and tooltip |

It asks two weak functions of maps.s: `_maps_unframed(id, const i32 pos[3], entity id)`, the map's marker for this frame goes; `_maps_crowded(id)` → 1 when the map follows more than 256 markers and may not go into a frame.

Also new: entity.s `_ent_set_box(EN*, const f64[6])` and `_ent_box(const EN*, f64 out[6])`, a box that is not width and height over the feet (bit 17 of E_PF, words E_BOX). Box searches, the player's aim, projectiles and blasts use it. survive.s `_sv_pick_entity`: the middle button on an entity, also mobs (their egg), boats, carts, stands and knots.

## Rules worth knowing

| What | Rule |
|---|---|
| Holds on | no block box in it; behind it a legacy solid block, or a repeater or comparator (not for floor and ceiling). A frame minds frames that look the same way; a painting minds every painting; frames and paintings of one wall mind each other. Asked every 100 ticks. Not asked while a column is not loaded |
| Choice | of the placeable ones that fit, one of the largest, by the entity's random. `painting/variant` of the item decides instead and must fit |
| Turning | always 8 steps. Maps show 4 of them, in drawing only |
| Blow | first the item, then the frame. Creative: nothing falls. Fixed: nothing happens, a survival player's attack strength starts anew |
| Blast | takes frame and item at once, invulnerable or not. Fixed frames only go with a creative player's |
| Arrows | hit frames, never paintings, as in Horizon |
| `entity_drops` off | nothing falls, a painting does not even make its sound |
| Name | the custom name of the item in it, plain white, only over the frame one looks at and only with the HUD; an invisible frame too, on a server too. A `CustomName` of the frame itself never shows. `game/interface/names.rs` |
| Comparator | item turned n times: n + 1. Two frames on one side: nothing |

## Tests

`python3 -I test/hanging_ref.py`, then `ASFLAGS=-Wa,-defsym,REAL_ENTITY=1 tools/t.sh hanging entsave entity item entname pack rng nbt json jmath`: 252 boxes bit for bit, 160 walls of 60 placings each and the creative order against a Python port; the rest by hand from Horizon's source, with every sound, event, drop and message compared in order. 16 deliberate breaks were all found.

`E2E_BIN=… python3 test/e2e_hanging.py OUTDIR`, 7 seconds: the real game with the player's buttons, a comparator, an arrow, TNT, name tag, lead, spawn egg and shears as contents, the name over a frame, `/summon`, `/tp`, `/kill`, and two saves: a loaded frame is turned, another emptied, and both changes are there after the second reload. In about one run of seven the player picks up the glow frame that falls off the wall; the test allows for it.

Once by hand: End city at −1872 −1232 of seed 1234. The ship's frame is there, holds after its check, and pick block gives the elytra.

Beside Horizon's release (the same scene in both, 1708 x 960; its player hovered, so its picture was scaled by tan(38.5°)/tan(35°)): the name plates of a frame on the wall ahead and at the side, on the floor, a glow frame and an invisible one start and end at the same letters within one pixel, plate and text have the same colour in the first four; with the HUD hidden Horizon shows none.

## Not here

- The lid of a shulker box does not push anything in our game yet, so `_hang_lid` has no caller.
- The arm swings when a frame is hung up, as in the game itself; Horizon has no swing there.
- Frames do not mark their place on a map: Horizon does that only for guests of a shared world.
- Spawn protection is not asked (`skipAttackInteraction`): Horizon has it only as a dedicated server (`packets.rs`
  `spawn_protection_for`), which our game never is. The world border is asked.
