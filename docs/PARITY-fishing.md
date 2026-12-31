# fishing.s: the rod and its hook

Ported from `reference/horizon/crates/horizon-client/src/game/items/fishing.rs`, with the border of `projectiles.rs` and the vibrations of `using_item.rs`. Words of the hook: `src/inc/fish.inc` (`remote.s` reads them too). Main thread only.

## What it does

- **The click** (either hand): casts, or reels in when this player already has a hook. The throw draws its spread from the hook's own random. A cast counts as a use of the rod, reeling in does not. Lure takes 100 ticks a level off the wait, Luck of the Sea adds one a level; both come from the enchantment files.
- **Flight**: gravity 0.03 (f32), friction 0.92, stops at walls and on the ground, is thrown back by slime and the like, by the border and once by each breeze, catches what it flies into (margin from the hook's age, not who cast it nor who rides with them until it has left them).
- **Floating**: force towards the water's surface, open water (5 x 4 x 5 in layers of water and air, lily pads allowed), left after 10 ticks out of it.
- **The bite**: wait 100 to 600 ticks, slower under a roof, faster in rain, then the fish's trail for 20 to 80, then 20 to 40 ticks in which the hook is pulled under.
- **Reeling in**: the table `gameplay/fishing` with the luck of rod and player and the open water condition, one stack for each entry, an orb of 1 to 6 for each, the statistic for fish, the trigger `fishing_rod_hooked`. What hangs on the hook is pulled by a tenth of the way.
- **Wear**: 1 a catch, 2 from the ground (a resting hook is on it only every other tick, in Horizon too: without gravity it touches nothing in the next), 3 with an item, 5 with anything else on the hook, 0 with nothing.
- **The end of a hook**: 1200 ticks on the ground, more than 32 blocks from who cast it, no rod in either hand, death, spectator. The pack's entity type has neither the "saved" nor the "summonable" flag: it is not in the world's file and `/summon` refuses it.
- **On a server**: `_fish_client_tick` moves the hook between two packets, `_fish_client_bite` pulls it down.

## Calls

| Name | |
|---|---|
| `_fish_init()` | once, from `_iu_init` |
| `_fish_use(PL*, LVL*, SK *rod, w3 hand, VT*)` -> 1 | the click; the caller swings the arm |
| `_fish_of(w0 entity id of a player)` -> EN* or 0 | their hook, in our own world and on servers |
| `_fish_tick(EN*)` | registered with `entity.s` |
| `_fish_born(EN*)` | `remote.s`, at the spawn of a server's hook: `_fish_of` knows it from then on |
| `_fish_client_tick(EN*)`, `_fish_client_bite(EN*)` | for `remote.s`: once a tick while it holds nothing, and when a fish bites |
| `_srv_who` (`serve.s`) | in a guest's turn the click is theirs: their own hook, beside the host's |
| `_fish_event_fn` | fn(EN*, 31) or 0: a hook pulls a guest |

Asked from others: `_bd_bounds` (`border.s`), `_xpl_ray` (`explode.s`), `_loot_run`, `_combat_durability`, `_stat_used`, `_stat_broke`, `_ge_post`.

## How it is proven

`test/fishing_oracle.py` cuts Horizon's functions unchanged out of its source, compiles them with `fishing_oracle.rs` and writes `test/fixtures/fishing.bin`. `test/t_fishing.s` runs the same scenes and compares every tick bit for bit: place, motion, random, state, all counters, particles, sounds, landings. 400 casts, 200 catches, 519 scenes. The clicks (cast, wear, broken rod, distance, other hand, death, spectator, enchantments, sounds) are checked against numbers read from Horizon's source, not against its running code.

`build/gm/fish/mutants.py` puts 105 deliberate mistakes into `fishing.s`; all but one make the test fail. That one (`lured < 61` instead of `< 60`) changes nothing: the chance at 60 is the same on both sides.

In the game: `test/e2e_fishing.py` (seed 42, so every run catches the same): cast, float, four bites with their item, experience, wear, statistic and advancement, a cow on the hook, a selector, `/kill`, the rod put away, the other hand, the world closed with the hook out. Not tested there: rain, treasure and junk, sounds and particles, a server, another dimension, a broken rod.

## Not the same as Horizon, or not proven

- A hook that holds something still presses plates and tripwires (`blkgame.s`, `bg_touchent`); Horizon leaves that out.
- No powder snow particles for a hook that moves through it.
- Hooks of mods (Horizon's other liquids) do not apply.
- A hook in another dimension can still be reeled in, as in Horizon.
- Guests of an open world cast and reel in hooks of their own (unit test only, no guest in a game). The pull of a player on somebody's hook needs `_fish_event_fn` from the hosting code, which nobody sets yet.
