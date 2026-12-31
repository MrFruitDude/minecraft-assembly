# Enchantments, the mace, horns and the potions of 1.21 (src/enchfx.s, src/mace.s, src/potfx.s)

Sources: horizon-client/src/game/items/ (enchant_effects, mace, consume, using_item, potions), interface/wind.rs,
entities/explosion.rs, motion/environment.rs, mobs/living_attributes.rs, horizon-items/src/enchant.rs.
Rows 5, 8, 12 to 16, 18, 29 (the arrow) and 31 of docs/PARITY-gaps.md. Tests: test/t_enchfx.s, t_mace.s, t_potfx.s
and test/e2e_enchfx.py in the game.

A module that calls these three includes src/inc/enchweak.inc: without them, in a test, everything stays as it was.

## Ported
| What | Functions | Called from |
|---|---|---|
| Mending: a random damaged piece held or worn takes the experience, two points of wear for each | `_mend_xp` | itement.s, when an orb is picked up |
| Thorns on the player's armor: 15 % a level, 1 to 5 damage, 2 points of wear | `_thorns_hit`, `_thorns_run` | vitals.s, dragon.s |
| Suspicious stew: its effects, 160 ticks unless it says so | `_stew_eat` | vitals.s |
| Frost Walker: the disk of ice when the player comes onto another block, no damage from magma and campfires | `_frost_tick`, `_frost_immune`, `_frost_enter` | glide.s, vitals.s |
| Impaling, also on a thrown trident; the slowness of Bane of Arthropods | `_ench_impaling`, `_bane_slow` | combat.s, projectile.s |
| Mace: the smash, its damage by the fall and Density, no fall damage after it, the push around it, sounds, dust, Breach, Wind Burst | `_mace_type`, `_mace_bonus`, `_mace_hit`, `_mace_after`, `_breach_cut`, `_breach_armor` | combat.s, entity.s, vitals.s |
| An own wind charge takes the fall back; the blocks of a wind burst in Horizon's order | `_wind_player`, `_wind_sort` | explode.s |
| Goat horn: the eight calls and inline ones, how long it is held, the cooldown, others hear it, the call goes with the player | `_horn_ticks`, `_horn_play`, `_horn_follow` | itemuse.s, vitals.s, glide.s |
| The sound that tells a shooter that their arrow hurt a player | `_arrow_told`, `_server_sound` | projectile.s, play.s |
| Oozing, Weaving, Wind Charged when their bearer dies, Infested when they are hurt; mobs and the player | `_potfx_mob_gone`, `_potfx_mob_hurt`, `_potfx_player_*` | entity.s, vitals.s |
| Blast Protection takes 0.15 a level and piece off a blast's push, for the player and mobs; a sulfur cube resists as the block in it does. It only lowered the damage before | `_blast_resist`, `_blast_resist_mob` | explode.s |
| Fire Protection and `burning_time` shorten how long a mob burns: fire, lava, the sun, Fire Aspect, burning arrows, a blaze's fireball, a burning mob's blow, the spear. The arrow, the fireball, the blow and the spear ask it for the player too | `_fire_for` | entity.s, combat.s, hostile.s, projectile.s, spear.s |
| Respiration on a mob's helmet | `_mob_breath` | entity.s |
| `/attribute` on the player's `attack_knockback`, `burning_time`, `oxygen_bonus`, `explosion_knockback_resistance` and `camera_distance`, on a mob's `burning_time`, `oxygen_bonus` and `explosion_knockback_resistance` | `_fx_attr`, `_player_oxygen`, `_fx_camera` | vitals.s (`_vit_attr` 13 to 17), combat.s, view.s, gamecmd.s |

Nothing to do for the other two attributes of row 31: Horizon takes `sweeping_damage_ratio` from the weapon's enchantment
alone (`mace.rs`), as combat.s does, and `tempt_range` is a constant there (`mobs/goals.rs`). On a mob the levels of
Fire Protection come off the base (`mobs.rs` `burning_time`), on the player they are a share of it.

Compared with recordings of Horizon, bit for bit (docs/FIXTURES2.md): Impaling (20), damage of a smash with Density and its
push (72), Breach (16), and Infested (3,000 blows, 366 silverfish, with the state of the random). The five rows for Mending in
efx_values.bin are not read by a test. The other numbers in the tests were worked out by hand or in Python from the Rust source.

## Seen in the game
test/e2e_enchfx.py plays all of this in a flat world without a window (`python3 -B test/e2e_enchfx.py OUTDIR [PART ...]`, about 8 s):
Mending, Thorns, a stew, Frost Walker, Impaling on a guardian, a smash, Wind Burst, Breach, an own wind charge, a horn, the
four potions on mobs and at the player's death, the attributes, burning mobs, Bane of Arthropods. Unit tests alone cover the
sulfur cube, the arrow's sound and Respiration on a mob. How long a mob burns was tried with fire, lava, a burning arrow and Fire
Aspect; the sun, a blaze's fireball, a burning mob's blow and the spear ask the same `_fire_for` but were not tried with Fire
Protection.

## Simplified
- `/attribute`'s `add_multiplied_base` on `burning_time` multiplies with Fire Protection; in Horizon the two are added first.
- A mob's effects at its death run in its own tick, not after all mobs have ticked.
- The player's height at death is 1.8, 1.5 or 0.6, by the pose.
- Of the entities around, at most 1024 count against `max_entity_cramming` for Oozing.
- A goat horn in an inline form is played, but does not wear or carry a description.

## Missing
- `burning_time` for a mob that lightning strikes, for one the dragon's fight sets on fire for 20 ticks, and for the nautilus.
- A smash or a Wind Burst does not push the other players of a LAN game. Guests of a LAN game cannot use items yet, so
  the horn and the arrow's sound reach them only from the host.
- A mob's own smash with a mace. Horizon has it for mobs that hold one.
- The attributes above from a server's own `update_attributes`, and from an item's `attribute_modifiers` component.
- `/attribute` on a mob's `attack_knockback`: each species has its own number in its module.
- The spear's second push does not ask for `attack_knockback` (spear.s, `Lstab`).
- An invisible armor stand still takes part in a blast.
- `spawn_extra_particles_on_fall` is not sent: nothing in Horizon handles it.
