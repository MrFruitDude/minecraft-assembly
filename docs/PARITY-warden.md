# Warden (src/warden.s)

Ported from Horizon's `mobs/warden.rs`, `mobs/warden_brain.rs`, `entity_nbt.rs` (anger, Brain) and `game/blocks/sculk.rs`
(the vibration listener). Health, blow, speed, armor and follow range come from the player's own pack; its push (attack_knockback 1.5) is written in
the code, because the pack's entity record has no field for it. The pack's export says 1.5 too.

## Ported
- Anger: +35 for a noise, +10 for a first projectile, +100 for a hit, at most 150, one less a second; order angry / player /
  anger; levels 40 and 80; heartbeat delay 40..10 ticks. Suspects that are not loaded wait by UUID.
- Who can be a target: not creative, spectator, allied, invulnerable, armor stands, wardens, or outside the border.
- Hearing: 16 blocks, one tick to choose, one tick per block of way, wool and sneaking, 40 ticks deaf afterwards.
- Brain: emerge 134, dig 100 after 1200 calm ticks, roar 84, sniff, go and look, fight, idle.
- Blow with its 18 tick pause, sonic boom (34 ticks charge, 60 in all, 10 damage, through walls and armor), darkness every
  120 ticks within 20 blocks.
- Harmless to it while it emerges or digs, except /kill and the void. A blow knocks a shield out for 5 s (patch in vitals.s).
- Called by sculk shriekers (sculk.s calls `_warden_new`).
- Saved: `Brain` memories, `anger`, `listener`.

## Simplified or missing
- One player: other LAN players are neither suspects nor targets.
- Leashes do not keep it from digging (persistent and named: persistent ones stay; as Horizon a name alone does not).
- The follow range bonus of a called warden is not saved.
- The vibration particle is sent once; it does not follow a moving head and is not sent again after loading.
- Unknown keys inside `Brain` are not kept.
- A suspect whose chunk unloads is dropped at the next look, not moved to the waiting list.

## Exports
`_warden_init()`, `_warden_new(x0 EN* or 0, d0 follow range bonus) -> 1`, `_warden_tick`, `_warden_hurt`, `_warden_read`,
`_warden_write`, `_warden_disables(x0 EN*) -> 1 for a warden`, `_warden_anger(x0 EN*) -> w0`, `_warden_pool`.

## Tests
`zsh build/t_warden/unit.sh src` (test/t_warden.s): anger, targets, hits, hearing, durations, sniffing, touching, saving. Expected values are those
of Horizon's own tests or its constants. In the game (offscreen): emerge, dig, roar, blow, shield, boom, shrieker, save and reopen.
Again at any time: `test/e2e_warden.py`, about five seconds (not the roar and the darkness).
