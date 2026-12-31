# deathmsg.s: combat history and death messages

Port of `CombatTracker` as Horizon has it (`items/combat.rs`, `scoreboard.rs`, `climbing.rs`, `player_spawn.rs`). `vitals.s` reports every hit through `_vit_hooks`; without `_dm_init` the hooks are 0 and `vitals.s` works as before.

## Exports

| | |
|---|---|
| `_dm_init()` | once, after `_pack_open`: tags, damage types, blocks; fills `_vit_hooks` |
| `_dm_known()` -> w0 | 0 = no hit of this life on record. At a death that means a world opened with a dead player |
| `_dm_message(char *out, x1 cap, cstr player)` -> x0 length | the finished line. Ends the fight, so ask once per death |
| `_dm_parts(DP *out, cstr player)` | the same as key (char[128]), count (u32 at 128) and arguments (cstr[3] at 136) |
| `_dm_tag(NW *out)` | the line `_dm_message` has just made as a component, as in a packet, with hover and click. Call it right after |
| `_dm_say(cstr, w1 flags)` -> w0 1 | the line `_dm_message` has just made goes into the chat with its colors, hover and click (chatlink.s). 0 = there is no chatlink.s, use `_ui_chat` |
| `_dm_mob_hit(EN*, w1 type, s0 damage, x2 attacker)` | every hit on another mob (`_ent_hit_fn` of entity.s): keeps the fights of the player's tame wolves, cats and parrots |
| `_dm_say_fn` | fn(cstr): the owner is told how a pet died |
| `_dm_hit`, `_dm_tick`, `_dm_landed`, `_dm_reset` | what `vitals.s` calls. Nobody else has to |
| vitals.s: `_vit_hurt_by(VT*, w1 type, s0 amount, x2 attacker, x3 position, x4 EN *direct)` | new. `_vit_hurt` and `_vit_hurt_from` are unchanged and pass direct = 0 |

## Guests of an open world

`_dm_seat` (docs/seat.txt) names what belongs to one player: the fight and the named item they last hurt themselves with. `_dm_tick` runs in
each player's turn; the pets' clock counts only in the host's (`_srv_who` 0). In a guest's turn `_dm_message` and then `_dm_tag` give the
line and its component, both before the turn ends. Names of mobs in it are in the host's language. A guest's pet that is hit outside of
its owner's turn has no fight on record. `test/t_deathmsg.s` swaps two players through the table; without either entry it fails.

## Wiring: in the tree since 28 December (`build/patches/deathmsg.patch.applied`), nothing left to do

1. Makefile: `deathmsg` joins MODS.
2. main.s: `_dm_init` before `_sv_init`, `_dm_say_fn` = `_cl_told`, `_ent_hit_fn` = `_dm_mob_hit` (deathmsg2.patch). Names come from entname.s.
3. client.s `_cl_death`: the line from `_dm_message`, the same line in the chat; with `show_death_messages` off an empty line and no chat; for a saved death no line and no chat.
4. projectile.s and explode.s: hand over the arrow, crystal or minecart (`_vit_hurt_by`).
5. entsave.s: `_entsave_nbt(EN*, key, NV*)`, a tag an entity was loaded with.
6. test/stub_proj.s, test/stub_passive.s: the new name `_vit_hurt_by`.

The old `_cl_death` also asked `_gui_tr` for a key built on the stack. That one remembers the key's address, so a second death could show the text of the first. `_gui_trd` is for such keys.

Also in the tree: `creeper-causer.patch` (explode.s). `_ent_new` leaves `EN_OWNER` at -1, `_xpl_causer` took only 0 for "nobody's", so a creeper was never the cause of its own blast.

## Who hands over the attacker (every caller in the tree on 29 December)

| caller | attacker | direct entity |
|---|---|---|
| hostile.s `Lhurt_who` (5 places), alive.s `Lhurt_player` | yes | not needed, it is the attacker |
| projectile.s `Lt_hurt` | yes, 0 when the shooter is gone | the arrow or whatever flew |
| explode.s `Lhurt_player` | yes | the crystal or minecart |
| itement.s falling block | the block itself, as in vanilla | not needed |
| gamecmd.s `/damage` | `from`, else `by` | not needed: only counts without an attacker |
| gamecmd.s `/kill`, survive.s `_sv_hurt` | nobody, right | - |

## Different from Horizon

- A hit is recorded when it lands, with the fall distance and the ladder of that moment. Horizon records at the end of the tick.
- Only the three hits that can decide the message are kept, not the whole list. Same result, fixed memory.
- A falling block is named as the cause, as in vanilla. Horizon records none, which only shows as `.player` when a mob hurt the player shortly before.

## Missing

- Hover and click on a death line in the chat: `_dm_say` does it, `client.s` calls it once `build/patches/dialogs.patch` (or `death-links.patch`) is in.
- The packets for entering and leaving combat. Nautilus and zombie nautilus as pets: this port cannot tame them.
- `_dm_tag` shows for the player's own item the last named one they hurt themselves with, not one per hit.

## Tests

`tools/t.sh deathmsg vitals combat item pack rng jmath nbt json score netbuf`: 0 failures. It takes every expected line from the game's language file. Eight deliberate breaks of an earlier version of deathmsg.s made it fail each time. t_vitals, t_vithurt, t_combat and t_explode on the merged tree: 0 failures. t_explode covers a source with owner -1 (`Ltest_causer`).

Played offscreen in a private build of the shared tree, read from the log and on screenshots: zombie, skeleton, creeper, fall, fall from a ladder, fall after a zombie's hit, drowning, lava, void, `/kill`, `/damage` with `bad_respawn_point`, a zombie "Bob" with a sword "Biter", and `show_death_messages` off (empty line, no chat). The tester's `killer`, `dead1` and `dead2` with their arguments: the zombie is named; a world opened with a dead player shows no line.

Played on 29 December with deathmsg2.patch, from the log and screenshots: respawn anchor, anvil, wither effect, TNT minecart on a powered rail, drowned with a trident, blaze (burning), ghast's fireball, witch, a zombie "Gus" with an enchanted sword "Fork" (light blue and italic; the team's color ran on over the whole line there, since fixed: a name's style now ends with the name), `deathMessageVisibility never` (line on the death screen, none in chat), a tame wolf's death told to its owner, a wild one's not.

Played later on 29 December (`test/e2e_names.py`): end crystal ("was blown up by Player") and a bed in the Nether.
Seen by the agent for bosses: "Player blew up" for a crystal that `/damage … minecraft:generic` sets off. Not tried: a crystal set off by a
mob, its arrow or another blast.

Not played: wither and dragon, vines and the other climbable blocks, play on a server (remote.s has its own death screen).
