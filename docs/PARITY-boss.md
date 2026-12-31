# Bosses and mobs built from blocks (`src/boss.s`)

Sources: `horizon-client/src/block_pattern.rs`, `mobs/wither.rs`, `game/mobs/wither.rs`, `game/mobs/golems.rs`,
`mobs/drops.rs`, `boss_overlay.rs`. Tests: `test/t_boss.s` (its head has the command).

## Calls

| Function | When |
|---|---|
| `_boss_init()` | after `_bg_init` and all other mob inits. Safe to call again |
| `_boss_tick(LVL*, const PL*, w2 view distance in chunks)` | each tick after the entities, own worlds only |
| `_boss_leave()` | the world closes |
| `_boss_bars(LVL*, const PL*, w2 view distance)` | with more than one player: the bars of one more, whose seat is in. After `_boss_tick`, every tick for each of them |
| `_boss_seat` | {address, bytes} of what is the player's, ended by 0: bars of withers and dragon, when a mob last hurt them |
| `_boss_bar_fn` | two pointers, 0 = this screen: +0 fn(x0 id, x1 name or 0 = as it was, s0 progress, w2 color, w3 overlay, w4 flags: 1 dark sky, 2 music, 4 fog), +8 fn(x0 id): it goes |
| `_boss_flags() -> w0` | 1 dark sky, 2 music, 4 fog, like `_rm_boss_flags` |
| `_boss_sky(w0 flags)` | once a tick: moves `_sky_boss` and `_sky_bossfog` |
| `_boss_can_wither(LVL*, x, y, z)`, `_boss_can_golem(..)` | for dispensers: may a skull or a pumpkin go there |
| `_boss_charge(EN*)` | `makeInvulnerable` |
| `_boss_interact(EN*, SK *held, w2 creative) -> w0` | right click on a mob, before the villagers' turn: shears on a snow golem |
| `_boss_shear(EN*, const SK *tool) -> w0` | the same without a player, for a dispenser |
| `_boss_player_died(LVL*, const f64 at[3])` | the player died: a rose when a wither did it |
| `_boss_head_type(w0 item) -> w0` | entity type + 1 whose sight a worn head halves, or 0 (for `PV_HEADTYPE`) |
| `_boss_hurt_by_fn` | pointer to `fn(EN*)` or 0: a living thing hurt the player (called from `VH_HIT` of `_vit_hooks`) |

It hooks itself in front of `FX_NOTIFY` of `_blk_fx` (wither skull or pumpkin placed) and `G_DEATHHOOK` of `_ent_g`, and
passes on what is not its own. The wither's tick, hurt and death go through `_ent_register`, its saving through
`_entsave_register_named`.

## The wither's bytes

`EN_DATA0`: +4 charging ticks, +8 yaw of the right and left head, +16 their pitch (entmodel.s reads these).
`EN_EXTRA`: +0 ticks to the next block breaking, +4 targets of the side heads (`EN_ID`, -1 the player), +12 age of their next
decision, +20 idle decisions, +28 is there a point to fly to, +32 that point, +56 ambient timer, +60 body yaw before the tick.

## State

| Part | State |
|---|---|
| Shape: 24 directions, `~` cells empty, soul sand or soul soil, no wither in Peaceful, blocks cleared with event 2001, neighbours told afterwards | ported. Tested for all 12 shapes with each skull last |
| Charge: 220 ticks, health 100 + 10 every 10 ticks, blast 7, sound for everyone | ported |
| Flight, main head, side heads (choice, sight, range, 40 to 59 ticks between shots, blue volleys on normal and hard) | ported |
| Block breaking 20 ticks after a hit, `#wither_immune`, mob griefing | ported |
| Hits: friends, `#wither_immune_to`, charge, armour at half health against arrows, tridents and wind charges | ported. The arrow test goes by damage type, not by the projectile |
| Nether star (12 000 ticks), 50 experience for a player's kill, wither rose | ported, planted or dropped |
| Boss bar, dark sky | ported. Range: the smaller of 10 chunks and the view distance |
| `Invul` saved | ported. A custom name reaches the bar within 20 ticks |
| Iron golem from blocks | ported, `PlayerCreated` saved |
| Snow golem | ported: built from blocks, snowballs at monsters, snow trail, melting (biome warmer than 1.0, or the Nether), harm by water, shears with the loot table, `Pumpkin` saved |
| Rose where a player died | ported: the last attacker is a wither that still lives, at most 100 ticks ago |
| Worn heads | skeleton, zombie, creeper and piglin head. `PV_HEADTYPE` holds one type, so the piglin head does not fool a piglin brute |

Simplified: at most 1024 candidates for a side head. One player. Scale is always 1. The bar goes when the wither dies, not 20
ticks later.

`summoned_entity` (advancements) goes to the player whose box meets the new mob's, grown by 5, for the wither by 50.

Game events for sculk sensors: `block_place` for each layer of a snow golem's trail, `shear` when the player takes its
pumpkin (blkgame.s posts a dispenser's). Tested (`t_boss.s`), and in the game with a sensor beside it (`test/e2e_bosshear.py`).

Missing: copper golem (no such species here yet),
dispensers (blkgame.s must ask `_boss_can_wither`, `_boss_can_golem` and `_boss_shear`).

## Seen in the real game

Built from soul sand with the last skull placed by hand: the blocks went, the wither charged from 100 to 300, the blast
opened the platform. It hunted an iron golem and a survival player. Saved while charging and opened again it went on and
exploded. Killed as the player it left an item and experience (that the item is a star: unit test), and the bar went. A cow with a mind
killed by it left a rose on grass. Cows its skulls and blasts killed left rose items. Its skulls took a survival player from
20 to 11.6 and gave Wither (black hearts, the icon). `/difficulty peaceful` removed it and its bar. An iron golem built with
a pumpkin placed by hand still had `PlayerCreated` 1 after ticking, saving and reopening.

A snow golem built with a pumpkin placed by hand left snow under itself, went for a husk 8 blocks away and pushed it back with
snowballs (no damage, as it should be); `Pumpkin` was in the save. Shears took its pumpkin off: item on the ground, snow head
shown. With every other mob
removed, a wither killed a survival player on the stone platform: the only item near was a rose where the player had died. A tamed,
standing wolf went for a husk that had hit its owner (20 to 12.1).
