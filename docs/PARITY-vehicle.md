# Vehicles, riding and cushions (src/vehicle.s, src/mount*.s, src/jockey.s, src/cushion.s)

Worlds of our own only. On a server remote.s owns the vehicles.

| | state |
|---|---|
| boats and rafts: put down, get in, row, get out, break, save | in the game |
| boats with a chest: open (sneaking, or the inventory key aboard), loot tables, contents fall out | in the game |
| mobs in boats: get in, sit, ride along, get out when it breaks | in the game |
| `RootVehicle`, `Passengers`: the player and mobs still sit there after loading; `/summon` with passengers | in the game |
| distance by boat in the statistics | in the game |
| minecarts (plain, chest, furnace, hopper, TNT) on all rails: put down, ride, push, bump, break, save | in the game |
| hoppers and carts: block hoppers fill and empty chest carts, hopper carts and chest boats; a hopper cart takes from above | in the game |
| distance by minecart in the statistics | in the game |
| a tame horse with a saddle: put the saddle on, get on and off, steer, jump with the bar, rear, falls, steps, save, saddle drops | in the game |
| taming by riding, feeding, temper, armour by hand, the horse's inventory, shearing equipment off | `mounts-2.patch`, played on this build: pass |
| pig and strider with a stick: steering, boost, the strider's own behaviour (lava, cold, breeding) | `mounts-2.patch`, played on this build: pass |
| donkey, mule: behaviour, breeding, chests, riding | `mounts-2.patch`, played on this build: pass |
| skeleton horse with the trap, zombie horse: behaviour, riding | `mounts-2.patch`, played on this build: pass |
| camel, camel husk: two seats, sitting, dash, behaviour | `mounts-2.patch`, played on this build: pass |
| llama, trader llama: strength, chests, carpets, spit, caravans, taming | `mounts-2.patch`, played on this build: pass; the puff of the spit only by a picture |
| leads: mobs, fences, boats, towing (lead.s is another agent's, the pull on mounts and boats is here) | `mounts-2.patch`, played on this build: pass |
| nautilus and happy ghast: riding only | `mounts-2.patch`, unit tests; the behaviour modules of the two are another agent's and not in the game yet |
| command block and spawner minecarts; comparators at detector rails | `mounts-2.patch`, played on this build: pass |
| riders that come along (jockey.s): skeleton trap, spider with a skeleton, strider with a piglin or a young one, chicken, camel husk, zombie nautilus; zombie horse with a zombie (mount_equine.s) | `mounts-2.patch`, played on this build: pass |
| cushions: put down, sit, get up, break, fall apart without support, fire, lava, blasts, lightning, save, pick | `mounts-2.patch`, played on this build: pass |
| cactus and fire wear down boats (carts had it already); water, rain and powder snow put a boat out | `mounts-2.patch`, played on this build: pass |
| what sculk hears: boats and carts put down, getting on and off, opening a chest cart or chest boat, saddles, armour, shears, splashes | `mounts-2.patch`, played on this build: pass |
| through portals with the player aboard: the vehicle's half (`src/inc/ridetrip.inc`); portal.s calls it, that half is the Dimensions agent's | `mounts-2.patch`, boat with a pig, chest boat, cart, horse and donkey sent off by a test hook, not by a real portal: pass |
| guests of a hosted world ride: boats, carts, mounts; the first player on it steers, the host sits in front of guests; their jump bar | `guest-ride.patch`, after mounts-2; called by the hosting agent's serve-e, who played riding against a protocol client: 34 checks, 0 failures; the jump: unit tests only |
| mobs on mobs saved with each other; the trader comes with two llamas, and they leave with it | `mounts-2.patch`, played on this build: pass |
| piglins get angry about a chest boat or cart that is opened or broken before their eyes | `mounts-2.patch`, played in a build with `piglin.s`, which is not in the game yet: pass (`e2e_mount.py OUTDIR angry`) |
| a second level loaded beside the first one: vehicles and riders of each (`_veh_level`); a wolf's armour in the slots of `_mount_slots` | `mounts-2.patch`, not played |
| items, TNT, falling blocks and armor stands stop at boats, shulkers and still happy ghasts | `mounts-2.patch`, unit test only |

## Wiring

`build/patches/vehicle-3.patch` holds the minecarts: vehicle.s with the new `src/inc/cart.inc`, survive, blockent and
entmodel. They only link together: apply it in one step.

`build/patches/mounts-1.patch` holds riding a horse: the new module `mount` (MODS, next to vehicle), vehicle.s, and small
hooks in entity, passive, entsave and entmodel. Every hook has a weak answer, so the game also links without `mount`.
The hearts and the jump bar appear with overlay.s, which reads `_veh_ride`.

- `_mount_ridden(EN*)`: 1 = a rider steers it: its keys are set, its AI has no turn. entity.s and passive.s ask it.
- `_mount_slots`, `_mount_saddle`: entsave.s, the saddle in a save. `_mount_draw`: entmodel.s, saddle, reins, rearing.
- `E_MOUNT` (1008) in the entity's record: MR_* of mount.s, freed with it.
- `_veh_crowd`: riders of one vehicle do not push each other, and do not count for cramming.
- entity.s: safe fall height and half damage of horses, llamas and camels, and the safe heights of fox, frog and goat.
- `_veh_after`: once a tick between `_ent_tick_all` and `_al_after`: mobs into their seats.
- `_veh_open_own`: the inventory key. `_veh_menu_valid`: whether the chest's menu may stay open.
- `_veh_nbt_write`, `_veh_nbt_read`: `RootVehicle` of the player.
- `_entsave_inside_fn`: three hooks that `_veh_init` sets (saved elsewhere, who rides it, seat it). `_stat_ride_fn`: the
  same for distances. Tests of entsave.s and stats.s link without vehicle.s.
- What a chest boat holds is a block entity's record (BE_NITEMS, BE_KIND, BE_ITEMS), for hoppers later.
- `_veh_init` at the end of `_al_init`, after `_entsave_init`. `_veh_reset` when a world is left.
- `_veh_ride_tick` in place of `_player_tick`: 1 = the player rides.
- `_veh_use_on(LVL*, PL*, SK*, const HT*)`: a stack used on a block: 1 a minecart stands on the rail, 2 it was no rail.
- `_veh_cart_new(LVL*, w1 type, d0-d2)` -> EN*: for dispensers. `_veh_container(LVL*, const double box[6])` -> BE* or 0: the
  hold of a cart or chest boat in that box; blockent.s asks through `_be_hold_fn`. `_be_cart_suck`: blockent.s, a hopper
  cart's turn.
- `_veh_cart_pose(EN*, s0 partial, float out[3])`: where on the rail a cart is drawn, its yaw and pitch (weak in entmodel.s).
- `_veh_busy`: hands at the oars. `_veh_look`: the camera's yaw while the boat turns the look.
- `_veh_use`, `_veh_interact`: the right button. `_combat_skip_fn`, `_player_boxes_fn`: hooks that `_veh_init` sets, so
  the tests of combat.s and player.s link without vehicle.s.
- `_veh_ride` (VR_* in vehicle.s) is what a HUD reads. For a boat health and jump are 0.
- `_veh_event(EN*, w1 GE_*, w2 1 player, 0 itself, 2 nobody)`: a game event where the vehicle or animal is.
- `_veh_solids(EN *mover, const double wanted[3], double *out, w3 cap)` -> count: boxes that stop an entity; entity.s asks. For a strider
  also the lava below it, half a block high.
- `_port_free(LVL*, f64 feet[3], s0 width, s1 height)`: portal.s, a free spot around a rider whose vehicle is gone.
- `_veh_rail_signal`: a comparator behind a detector rail (blkgame.s). `_cb_cart_*`: cmdblock.s, the cart's command.
- `_mount_menu`: the inventory key on a mount. `_veh_seat`: for serve.s, where the riders sit.
- `_jockey_goes`, `_jockey_drive` (jockey.s): what comes along at a spawn, and a rider that steers. It replaces skeltrap.s and
  animal_land_skelhorse.s.
- `_cush_*` (cushion.s): `_cush_use_on` is asked by `_veh_use_on`, `_cush_use` by `_veh_interact`, `_cush_strike` and `_cush_pick`
  by survive.s, `_cush_seat` and `_cush_up` by vehicle.s. Its hurt function is known to lightning.s, its type to explode.s and combat.s.
- `_veh_take()`, `_veh_give(LVL*, at, s0 yaw)`, `_veh_shift(at)`, `_veh_drop()`: what the player rides leaves the level with all its
  riders, comes back in another one, is moved inside of one (gateway), is forgotten. A file saved in between holds it.
- `_ghast_*` (mount_ghast.s): harness, seats, steering, when it stands still; animal_water_ghast.s asks.

## What it was tested with

- `python3 test/vehicle_ref.py`, then the line at the top of `test/t_vehicle.s`. The motion is compared bit by bit with a
  second version in Python over 300 ticks a scene. That second version was compared with recordings of the real Horizon
  (`build/fixtures2/veh_boat.bin`, `veh_cart.bin`; docs/FIXTURES2.md): 9 boat and 19 cart runs, every bit the same.
- From Horizon's own tests: its four bit patterns for `clamp_rider_yaw`; getting out onto a slab, a lower block and a
  fence, and staying on top of the boat. The crouching case is my own (its test uses a top slab, the stub pack has none).
- In the unit test only, not in the game: bubble columns, lava, pushing a cow, a teleport while riding.
- `test/e2e_vehicle.py`: the real test build with a player's keys, all checks pass: boat break save land chest mobs. Where
  mobs sit was compared with numbers worked out by hand (0.4 and -0.4 for two animals), not with a run of Horizon.
- Minecarts: 19 runs of 300 ticks, among them slopes, bends, powered rails on and off, walls, coming off the track, water, a
  load, a rider, and up to three carts that push each other, bit by bit against the real Horizon's recording, yaw too.
- In the real test build: ride pick hopper power tnt cartsave, all checks pass. The pictures were looked at.
- A ridden horse: 11 rides, about 2,500 ticks, bit by bit against `test/mount_ref.py` (`test/t_mount.s`): position, speed,
  seat, rearing, jump bar. Four of them also against the real Horizon (`veh_horse.bin`): every bit the same for 66 to 200
  ticks, up to the edge of the test's small level.
- The other mounts (`test/t_mount.s`, `t_naut.s`, `t_ghast.s`) only against a second version by the **same author**: this
  finds slips, not a misreading of Horizon. Recordings of the real one: `e2e_replay.py`.
- In the real test build, `test/e2e_mount.py`, all checks pass: horse out jump fall save. Pictures looked at. The hearts and
  the bar were seen in a trial build with overlay.s only.
- The way through a portal: `test/t_trip.s`, expected numbers by hand from Horizon's source, the saver of entities is a stand-in.
- `sh test/vehicle_all.sh`: all nine unit tests side by side.
- `test/e2e_replay.py` plays the real Horizon's other rides and 30 places to get off again in the game. Place, speed, seat and the rest the
  same in every bit for 200 ticks: a pig, a strider on lava and one on cold stone, a donkey, a camel, a skeleton horse in water, a llama (its
  random numbers held, as in the recording). Getting off a horse, a pig and a strider: 30 of 30.
- Cushions: `test/t_cushion.s` with stand-ins for the world. Where one may lie: 3,000 random places against `test/cushion_ref.py`,
  the same author's second version. Dyeing is not in cushion.s: it is the game's crafting recipe, as in Horizon.
- Not tested for horses: riding in water, foals, left-handed players, getting off where one can only lie, sounds.
- Not tested for minecarts: fire, cactus and lava, falls onto the ground at speed, minecarts in dispensers, a hopper cart
  under an entity's hold, sounds, damage by arrows, being picked up by a moving cart while leashed.
- Not tested: paddle, burn and splash sounds; ice; currents; cobweb and powder snow; a boat against another entity on
  the way; dying aboard; other dimensions.

## Simpler than Horizon

- The title of the chest is the boat's type name, never a custom name. 
- Minecarts: fire, cactus and lava act right after each cart's own move, not after all carts moved. When a cart takes both
  fire and soul fire in one tick, fire counts first. A cart thrown off by an activator rail uses its new yaw.
  Not there: the minecart_improvements experiment, powder snow, a burning arrow setting off TNT, swimming pose at exits.
- Mounts: the jump strength cannot be changed with `/attribute`. Bubble columns throw the rider off like water.  No game event when equipment changes in the animal's menu.
- Cushions: the lid of a shulker does not break one (nobody calls `_hang_lid` either); a moving piston counts as air; what one
  drops when lightning strikes it can burn; a player cannot sit on one where a mob sits (Horizon only asks for players).
- Seats ignore the scale attribute; teams do not keep mobs from pushing.
- A passenger's command tags in `/summon` are not read, only those of the vehicle.
- Getting out: no crawling pose, no world border, moving pistons are ignored.
- Guests (`guest-ride.patch`): no kick for a vehicle that floats, a climbable does not end a fall before a refused move, a guest's main hand counts as right.
  They cannot open a vehicle's chest or an animal's inventory yet: serve.s has to set `_veh_gone_fn` first, and `mm` in mountmenu.s needs a seat.
- The dropped item has no custom name; a boat from an item with a name or entity data starts plain.
- Not there: extra knockback, splash particles; a burning boat does not melt powder snow.
- A mob that rides without a target does not walk its mount about (Horizon lends it the mount's navigation; mobride.s).
- A hit on a vehicle posts no `entity_damage` event.
- The check whether the eyes are inside something looks at living things and vehicles only.
- Water is drawn inside the hull: the renderer has no water mask for boats (Horizon has one).
