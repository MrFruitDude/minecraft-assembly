# Leads (src/lead.s)

State: live. `test/e2e_lead.py` passed completely on 2026-12-29 (pull, hand, fences, knots, mobs, boats, refusals, shears, saving, the 100
ticks' wait); `test/t_lead.s` compares the pull bit for bit. Not tested: LAN guests, `/execute on leasher`, llamas
Worlds of our own only; on a server remote.s tells entmodel.s who holds what (packet 103).

Rules from Horizon: horizon-client/src/mobs/leash.rs, game/entities/leads.rs, game/entities/boat_leads.rs,
horizon-gameplay/src/leads.rs, mobs/caravan.rs, mobs/conversion.rs, game/blocks/dispenser.rs, game/entities/fireworks.rs,
game/items/use_hand.rs, game/mobs/creatures/mod.rs (interact_mob), game/world/persist.rs.

## Interface

`who` is an entity's network id, or -1 for the player. All on the main thread. EN* of a mob or a boat.

| Function | Meaning |
|---|---|
| `_lead_on(const EN*)` -> w0, w1 | 0 no lead, 1 the player holds it, 2 an entity, 3 a knot, 4 still waiting for its holder from the save. w1 the holder's id (2, 3), else 0. This is `leash.is_some()`; "is it leashed" is 1..3, "may it be leashed" 1..4 |
| `_lead_set(EN*, w1 who)` -> 1/0 | `setLeashedTo`: whatever held it before lets go without an item, and it gets off what it rides. No sound |
| `_lead_tie(EN*, const i32 block[3])` -> 1/0 | the same to a fence; makes the knot when the fence has none |
| `_lead_drop(EN*, w1 bits)` -> 1/0 | 1 the item falls at the mob, 2 with the sound of a torn lead, 4 also one that still waits. 0 when it had none |
| `_lead_move(EN *from, EN *to)` | a conversion: the lead goes over as it is, a waiting one too. Before `from` is removed |
| `_lead_can(const EN*)` -> 1/0 | `canBeLeashed` |
| `_lead_cut(EN*)` -> 1/0 | shears, a dispenser's too: its own lead and all that hang on it fall. The caller plays the snip and wears the shears |
| `_lead_let_go()` -> 1/0 | a rocket while gliding: everything on the player's lead falls |
| `_lead_shears(LVL*, const double box[6])` -> 1/0 | a dispenser's shears: the first in the box that wears or holds a lead, with sound and game event |
| `_lead_use(EN*, w1 sneaks)` -> 0, 1, 2 | the click on a mob, a boat or a knot: 1 done, 2 done without what the hand holds. Name tags and eggs go first inside of it (`_iu_mob`) |
| `_lead_fence(LVL*, const HT*)`, `_lead_fence_item(LVL*, const HT*, const SK*)` -> 1/0 | the click on a fence; the second only with a lead in that hand (LeadItem.useOn, also when sneaking) |
| `_lead_write(NW*, EN*)`, `_lead_read(EN*, const NV *compound)` | the key `leash`; reading takes the tag out of what entsave.s keeps |
| `_lead_keeps(EN*)` -> w9 | 1 when it may not despawn for its lead. Keeps every other register |
| `_lead_init()` | after entity.s and entsave.s; raiders.s calls it |
| `_lead_tick(EN*)` | `tickLeash`, at the end of the base tick of a mob or a boat |
| `_lead_gone(EN*)` | it leaves the world, saved or dead: forgets it. Drops nothing |

Leads are not `EF2_PERSIST`: a led mob does not despawn, but is not "persistent" either (`requires_custom_persistence`).

Without lead.s: `.include "leadweak.inc"` gives stand-ins for which nobody is on a lead.
Others give it: `_entm_leash` (the rope), `_veh_off(EN*)` (vehicle.s), and, not there yet, `_lead_ghast(EN *holder)` (happy ghast:
notifyLeashHolder), `_lead_pulled(EN*)` (a horse stops grazing, a camel gets up), `_lead_cube(EN*)` -> 1 (a sulfur cube with a block).

## Rules

- Rope: 6 blocks slack, torn beyond 12 (centre to centre); ghasts 10 and 16. The pull is `computeElasticInteraction`, one rope from
  the middle or four for horses, camels, sniffers and boats that hang on one of their own size (`supportQuadLeash`), with its
  torque and spin. A mob with a mind walks after its holder (PathfinderMob.whenLeashedTo) and has its home there.
- Refuse: everything hostile but hoglins and zoglins; villagers, wandering traders, turtles, pandas, bats, fish, ghasts; angry
  wolves and nautili; a camel husk and a zombie horse under the conditions of their classes. Every boat and raft says yes.
- Knot (`leash_knot`): block + (0.5, 0.375, 0.5), one per fence, made by the first lead, gone with the last, never saved. One that was
  summoned looks for its fence every 101 ticks.
- Click on a mob: name tag and egg, then sneaking (all that the player leads goes to this one), shears, letting go, putting on. On
  a knot: shears, tie what the player leads, else take back what hangs there. On a fence: tie.
- A lead falls as an item when it tears, when its mob or its holder dies, is let go (not in creative), when a rocket is used in
  flight, when the mob gets on a vehicle and when a boat breaks. It vanishes without one through a portal.
- Save: `leash` is the fence's three ints or `{UUID:[I;..]}`. After loading it waits for its holder; after 100 ticks without
  one the item falls, once.
- `/execute on leasher`.

## Deviations

- A blow at a knot takes it off with every lead (BlockAttachedEntity.hurtServer). Horizon has no code for it.
- A dispenser's shears look for leads in the whole block first and for wool then; vanilla goes entity by entity. Only two entities
  in the same block can tell.
- A knot whose last lead is taken goes in its own next tick, not at once: the caller may still hold its record. A blow and `/kill`
  take it at once.

## Rules of other files that ask for a lead, still to be written by their owners

`_lead_on` 1..3 is `isLeashed`, 1..4 `mayBeLeashed`.
- Pets do not go or teleport to their owner while `mayBeLeashed` (tame.rs `movement_blocked`); a parrot does not land on the
  shoulder (tame.rs 146); a led cat looks for beds from its holder (tame.rs 1700); FollowMobGoal does not steer (goals.rs 2957).
- Armadillo unrolls (armadillo.rs `can_stay_rolled_up`), rabbit's idle clock (rabbit.rs `base_tick`), sniffer does not sniff
  (animal_brain.rs `can_sniff`), nautilus and happy ghast do not renew their home, camel neither stands up to walk nor sits down.
- A led mob that dies drops its lead only under `entity_drops` (`_ie_nodrops`), whatever `block_drops` says. Scene `rules` of `e2e_lead.py`.
- A bee entering its hive drops the lead: `_lead_drop(EN, 1)`. A copper golem turning into a statue: with bit 1 only under
  `entity_drops`; it does not carry items while led (transport_items.rs).
- Llamas' caravans (caravan.rs) and the trader's two llamas: llamas are being written by Vehicles; cspawn.s has the hook `_csp_llama_fn`.
