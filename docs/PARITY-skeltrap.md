# Skeleton trap, skeleton horse, mobs on mobs

`src/skeltrap.s`, `src/animal_land_skelhorse.s`, `src/mobride.s`, `src/inc/skelhorse.inc`; the 60 ticks of the riders are in `src/hostile.s`
(`_hostile_shield`). Ported from Horizon's `game/entities/passengers.rs`, `mobs/equine.rs`, `mobs/riders.rs` and
`game/entities/passengers/mob_seating.rs`.

## Ported

- **The trap:** a bolt may put down a horse (`lightning.s` rolls, `_bolt_trap_fn`), on the block's corner, turned by a draw of the level. After
  18,000 ticks it goes, unless it is persistent. With a living player who is no spectator less than 10 blocks away: a bolt that harms nobody, a
  rider, and three more horses with riders, pushed apart by the first horse's own random. Riders have a bow and an iron helmet unless they wear
  something, both enchanted anew. Nothing hurts the riders and the three new horses for 60 ticks, but `/kill` and a player in creative mode.
- **The horse:** its goals, rearing, grazing, tail, healing, jump strength, hurt and ambient sounds, drawing, saving.
- **Mobs on mobs:** the seats of 40 types with their babies, where a rearing horse slides its rider, whose body turns with whose, and how a rider
  steers: the mount's own goals to walk, jump and look rest, it walks to the rider's target, and one with a bow stops 8 blocks short.

## Missing

- A player on the horse: riding, saddle, feeding, taming, its inventory, and `RunAroundLikeCrazyGoal`. `mount_equine.s` is to bring them and then
  replaces the horse and the trap here.
- Bred foals follow no mother. The horse's swimming and step sounds are those of any animal.
- Camels, camel husks, happy ghasts and striders as mounts of mobs: their seats follow poses of their own. `mobride.s` leaves them alone.
- A rider without a target does not walk its mount about (`NavigationLoan`): the mount stands still.
- Jockeys that spawn: spiders, chickens and camel husks (`hostile.s`) come without their riders still.
- `_spawn_despawn` in `spawn.s` does not ask whether a mob is ridden. The trap's horses and riders are persistent, so it does not touch them.
- As in Horizon, a horse grazes with a mob on its back; the game does not let it.

## Tested

`sh test/skeltrap_run.sh OBJECTS` links every module of the game and runs `test/t_skeltrap.s` against numbers from `test/skeltrap_ref.py`, which
works them out from Horizon's formulas apart from the assembly. Horizon has recorded nothing for the trap. 0 failures with the modules of 29 December, 05:06.
OBJECTS must be as new as `animal_land.s`: with older ones the horse's record has another layout, and five checks fail.
20 repeats: no failure.

Not tested: planted errors, and the game itself.
