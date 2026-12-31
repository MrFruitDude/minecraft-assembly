# Elder guardian (src/elder.s, and hostile.s for what it shares with the guardian)

Ported from Horizon's `mobs/guardian.rs`, `mobs/trader.rs` (MoveTowardsRestriction), `game/mobs/creatures/mod.rs`
(elder_curse_player) and `entity_nbt.rs` (home).

## Ported
- Curse: once in 1200 ticks of age + id, mining fatigue III for 6000 ticks within 50 blocks, for a living player in survival
  or adventure who is not on its team. One as strong that lasts longer than 1199 ticks stays. The apparition always, the cry
  unless it is silent.
- Home: the block where it first thinks, 16 blocks around. Outside it swims back. Saved as `home_radius` and `home_pos`.
- In hostile.s: beam of 60 ticks with 2 more magic damage, also at targets nearer than 3 blocks, strolls every 400 ticks,
  its own voice in water and on land, never vanishes, spikes as the guardian.

## Simplified or missing
- One player: other LAN players are not cursed.
- The flop sound on land is missing, as for the guardian.
- `home_pos` is read as an int array only, not as a list of numbers.

## Exports
`_elder_init()`, `_elder_custom(EN*, AI*)`, `_elder_home_use / _cont / _start`, `_elder_write(EN*, NW*)`,
`_elder_read(EN*, const NV*)`. hostile.s has weak stand-ins for all but the first.

## Tests
`zsh build/t_elder/unit.sh src` (test/t_elder.s): curse, home, saving. In the game: `test/e2e_elder.py` (offscreen): the curse every
1200 ticks, within 50 blocks and through walls; the beam (8 on normal, 12 on hard, also when the player comes nearer than 3 blocks);
the spikes; saving; swimming home from 30 blocks away after the world is opened again.
Ported but not seen in a game run: the voice on land, the 400-tick stroll.
