# Creaking and creaking heart (src/creaking.s)

Ported from Horizon's `mobs/creaking.rs`, `mobs/creaking_heart.rs`, `mobs/monster_brain.rs` (the creaking's part) and
`game/mobs/creaking.rs`. Health, blow, speed and follow range come from the player's own pack.

## Ported
- The heart: looks about once a second. Awake at night (12600 to 23400), dormant by day, uprooted without its two logs.
- It calls a creaking at night when monsters may spawn and a player who is no spectator is within 32 blocks.
- The link is an id and a UUID, saved with both, so either may be loaded first. The creaking goes by day, more than 34 blocks
  away, or when a player's eyes were inside it too often in a row. A named or persistent one stays by day.
- The comparator: 15 beside the heart, 0 from 32 blocks on.
- A hit: a creaking with a heart loses nothing. It sways, trails run between it and the heart, the sound wanders back, and resin
  clumps form on the pale oak logs around it.
- The end: a heart broken, replaced or blown up takes its creaking along (it falls apart, or twitches first). A heart broken by
  hand gives 20 to 24 XP.
- The gaze: it wakes when looked at within 12 blocks, stands still while a player looks, cannot be pushed then, and lets go of
  players in creative mode.
- Its brain: strolling, looking at players, chasing, its blow. It does not go through portals.
- Without a heart (`/summon`, spawn egg) it is an ordinary mob with 1 health.
- Hearts of generated trees get their record from `_sg_chunk` (structure.s), before the chunk's first save.

## Simplified or different
- One player: other LAN players neither hold it with their gaze nor are chased.
- TNT that a mob lit counts as that mob's hit. Horizon refuses it.
- While the creaking's chunk is not loaded, the heart counts as having one, and calls no second.
- The scale attribute is not considered, because our entities have no scale.
- A guest sees the three flags (may move, awake, falling apart) through serveent.s. That was assembled, not tried with a guest.

## What it needs elsewhere
`_creak_*` are weak in every file that calls them: without this module a heart only changes its state.
- `creaking-blocks.patch` (live): tick, freeing, saving, comparator, and who takes a heart away (sulfur.s, strblock.s, blkgame.s, blocktick.s).
- `creaking-serve.patch`: whose blast it is (explode.s; without it an explosion gives no XP) and the guest's row (serveent.s).
- `creaking-portalent.patch`: no portals.

## Exports
`_creak_init`, `_creak_be_tick`, `_creak_be_free`, `_creak_be_save`, `_creak_signal`, `_creak_gone`, `_creak_broken`,
`_creak_portal`, `_creak_data`, `_creaking_tick`, `_creaking_hurt`, `_creaking_read`, `_creaking_write`. The file's head says when each is called.

## Tests
- `zsh build/t_creaking/unit.sh src` (test/t_creaking.s, takes a seed): on the game's real modules, without a window. Expected values
  come from Horizon's source and constants. 40 different seeds ran without a failure, and eight deliberately wrong versions were all caught.
- `test/e2e_creaking.py`: the real game, including a generated pale garden.
