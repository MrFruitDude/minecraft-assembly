# remote.s: playing on a server from the running game

`src/remote.s` is the counterpart of `survive.s` for a world that a server simulates. It ties `net.s`, `play.s` and `chunkwire.s` to the chunk store, `_lvl_main`, the entities, `_sv_inv`, `_sv_vit`, `_sv_menu` and the screens. Everything here is main thread. It reads and writes no file.

Ported from `reference/horizon/crates/horizon-client/src`: `game/network/remote/` (joining, chunks, tick order), `game/network/remote_*.rs`, `mining.rs`, `menu.rs`, `game/interface/names.rs`, `pose.rs`, the sizes of `mobs/living.rs`, `scoreboard.rs` of horizon-client-core; missing skylight as in horizon-world.

## Exports

| Call | Meaning |
|---|---|
| `_rm_init()` -> 0 | once, after `_blocks_init`, `_sv_init`, `_sb_init` and `_al_init` (the last fills the table of `_proj_atan2`, which play.s uses for "look at") |
| `_rm_connect(cstr address, cstr player name)` -> 0/-1 | host, host:port, [IPv6]:port or bare IPv6; 25565 without a port. Shows the connecting screen. -1: reason in `_rm_error`, nothing has changed. Refuses while chunks of a local world could not be saved |
| `_rm_leave()` | disconnects, frees the server's world, restores `_lvl_main`'s fields. Safe at any time |
| `_rm_cancel()` | for UA_CANCEL |
| `_rm_radius(w0 2..24)` | view distance from the options. Before the first connection too |
| `_rm_frame(PL*, w1 most packets)` -> n or -1 | every frame, before `_stream_update`. -1: the connection ended, `_rm_leave` has run and `_ui_lost` shows why |
| `_rm_tick(PL*)` -> 1/0 | 20 Hz, instead of `_player_tick`, `_sv_tick` and `_lvl_tick`. 0 while the world loads. PL_INPUT set by the caller |
| `_rm_mine(w0 left held, w1 left pressed, HT* or 0)` -> s0 crack 0..1 | once per tick after `_rm_tick`, also with 0, 0. Attacks an entity in front by itself |
| `_rm_use(HT* or 0)` -> 0 nothing, 1 placed, 2 used the block, 3 item in use, 4 entity | right button, `_sv_use`'s timing |
| `_rm_use_end()` | right button up |
| `_rm_attack(HT* or 0)` -> 1/0 | only for scripts, `_rm_mine` does it |
| `_rm_open_inventory()` -> MN* or 0, `_rm_close()` (UA_CLOSED), `_rm_click(slot, button, CK_*)` (UA_SLOT), `_rm_picked(slot, SK*)` (UA_PICK) | menus |
| `_rm_select(slot)`, `_rm_drop(w0 all)`, `_rm_swap()`, `_rm_pick(HT*)`, `_rm_chat(cstr)`, `_rm_respawn()` | as `_sv_*`. PL_SLOT set by the caller is noticed by the next tick |
| `_rm_name(const EN*)` -> x0 cstr or 0, w1 flags, x2 cstr or 0 | what the function given to `_entm_set_names` answers. Can be given to it as it is: `ADR x0, _rm_name` / `bl _entm_set_names`. See below |
| `_rm_boss_flags()` -> w0 | what any boss bar asks for: 1 dark sky, 2 music, 4 fog |
| `_rm_ends_click(w0 item, w1 PL_FLAGS)` -> 1/0 | see Game modes |
| `_rm_active` u32 | 0 no, 1 connecting, 2 configuring or loading, 3 playing |
| `_rm_error` char[512] | why the last connection ended, "" while it has not |
| `_rm_view` u32 | chunks drawn around the player (the smaller of option and server): for the fog |
| `_rm_swings` u32 | counts the own arm's swings, for the hand animation |

Eye and direction come from the PL, so no call takes them. `_rm_close` and `_rm_cancel` do nothing while remote.s itself changes screens, so UA_CLOSED and UA_CANCEL may be passed on unconditionally.

## Names, teams, scores, poses

`_rm_name` answers for players (name of the player list) and for every entity with a custom name (metadata 2), 0 for the own player and without a server. x0 is the finished text with section-sign codes: team prefix, name, suffix; the team's color fills what has no color of its own. w1: 1 a player, 2 always visible (metadata 3), 4 something rides it, 8 its team says that it shows. x2 is the line below the name (objective in the slot below_name, with its number format), 0 without one. The texts are good until the next call. A team's nametagVisibility, invisible entities, friendly invisibles and a spectator's sight are decided here; distance, crosshair, F1 and sneaking in entmodel.s.

- Teams, objectives and scores live in `src/score.s` (docs/PARITY-score.md); remote.s hands it packets 81, 101, 109, 110, 112, 113 and asks it for the texts. Past Horizon's limits (1024 objectives, 64 MiB) the connection ends with a message. They are forgotten at a login and on leaving. `_sb_me` is the player's name while on a server and gets its old value back on leaving. `_sb_save` writes nothing for a server: `_sb_reset` clears its owner flag before the first packet. The sidebar (`_sb_sidebar`) is drawn by tablist.s.
- Pose (metadata 6) sets EN_WIDTH, EN_HEIGHT and the eye: players and mannequins glide, swim and spin at 0.6, sneak at 1.5, sleep at 0.2; everything else sleeps at 0.2; goat jumping, camel sitting, warden digging as in `living.rs`. Standing up gives the type's size back.
- EF2_SNEAK, EF2_SPRINT, EF2_INVISIBLE and EF2_GLOWING come from play.s (shared flags); a mannequin has EF2_SNEAK from its pose. For players and mannequins `_rm_tick` moves the swim amount (EN_DATA0+16) by 0.09 a tick, sets bit 13 of EN_DATA0+36 and EF2_INWATER while they lie. entmodel.s lays a sleeper down by bits 20 to 22 of that word.
- Block events (packet 8) reach `_entm_block_event`: lids, bells, pots. Event 1 of an End gateway calls `_beam_gate_used` (beams.s).

### Riding: `src/ridewire.s`

As `remote_vehicles.rs`, `tick_entities.rs`, `boat_passengers.rs` and `horse.rs` of Horizon. Packet 110 gives the list of who sits on what (`_ride_list`), the seats come from vehicle.s and mount.s. `_ride_tick` moves a boat or a saddled horse this client drives and play.s sends its place, the oars and the jump; `_ride_seat` puts every rider into its seat once the entities have moved. When the server puts a driven vehicle somewhere else, it goes there and that is confirmed. `_veh_ride` is filled as in our own world: the mount's health and most health from its data and attributes, the jump bar while the key is held.

Simpler: only boats and horses are driven, not donkeys, mules, camels, pigs and striders with a stick, nautiluses and happy ghasts; carts are moved by the server alone; bubble columns do not carry a driven boat; a correction by the server is taken at once instead of over three ticks; nobody drives what itself rides something; a scale attribute does not move seats; camels do not sway; looking around does not turn with a cart.

### What hangs and what aims

As `remote_objects.rs`, `remote_mob_data.rs`, `guardian.rs` of Horizon; the words are in docs/PARITY-entmodel.md. Item frames: block, direction (held to 0..5), turn modulo 8, item (play.s puts metadata 9 into EN_STACK), invisible. Paintings: block, direction, the variant's name by its id in the server's `painting_variant`, kept as a copy because the registries go with a new configuration; the name with id 0 until one comes. Guardians: `_rm_tick` counts HD_B to 80, the elder's to 60, and looks the target's id up each tick, so a target that comes later is aimed at then, and one that leaves is let go at once. Whenever direction, variant or item of a frame or painting comes, `_hang_refit` (hanging.s) gives it its box at the wall and puts `EN_POS` in the middle, so the crosshair finds it: it can be used and hit, and the name of the item in a frame shows. `_hang_init` must have run.

### Small, angry, silent, sniffers

As `remote_mob_data.rs`, `lan/mod.rs` baby_index, `species.rs` can_be_a_baby; written into the words that entmodel.s and ambient.s read.

| Data | Kinds | Goes to |
|---|---|---|
| 4 silent | all | E_PF PF_SILENT |
| 16 small (piglin: 17) | the 44 kinds of can_be_a_baby; others stay grown | EF2_BABY and the size of Horizon's `Baby` table |
| 15 mob flags, 4 | mobs | EF2_AGGRESSIVE |
| 15 | armor stand | 1 small: EF2_BABY and size, 4 arms, 8 no plate: EN_DATA0+36 bits 13, 14; 16 marker: size 0 |
| 19 anger ends | bee | EN_DATA0+36 bit 12 while the game time is before it, asked every tick |
| 22 anger ends | wolf | EN_DATA0+36 = 1 or 0, the same way |
| 17 | enderman (creepy), creaking (active) | EN_DATA0+8 bit 5, EN_DATA0+36 bit 12 |
| 18 state | sniffer | EN_AGE + 1 at its start in EN_DATA0 +16 happy, +20 scents, +8 sniffs, +4 digs, +12 rises; 4 searches: EN_DATA0+36 bit 13. All others are cleared; the same state again changes nothing. While it digs it is 0.4 lower (by the state, no longer by the pose) |

An armor stand shows its name when CustomNameVisible says so, whatever its team or invisibility say (`ArmorStandRenderer.shouldShowName`).

### What the data of each kind draws

The table `kinds` at the end of remote.s, as `remote_mob_data.rs`, `remote_objects.rs`, `remote_projectiles.rs`, `mobs/sync.rs` entity_event and the client_tick of `mobs/`: one row per value (index, serializer, where it goes) and, where Horizon's client animates by itself, code per tick, per entity event and per pose. The words are those of docs/PARITY-entmodel.md. The server sends only what is not the default, so the defaults are written at the spawn. Names are looked up once; ids of the server's own registries by name each time, an unknown name is the first row.

| Kinds | From the server | Moved here every tick |
|---|---|---|
| sheep, pig, cow, chicken, cat, wolf, frog, mooshroom, rabbit, horse, llama, donkey, mule, fox, panda (both genes), axolotl, parrot, zombie nautilus | coat, wool, collar, markings, tame, sitting, chests | grazing, begging, shaking, lying down, hopping, rearing, tails, wings, a fox's pounce, a panda's rolling, playing dead |
| camel, goat, turtle, bat, polar bear, armadillo, bee, allay, squid, glow squid, snow golem, iron golem, copper golem | sitting since, horns, egg, hanging, standing, state, nectar, stinger, dancing, dark ticks, pumpkin, rust, flower | the poses that follow, a glow squid gets brighter |
| salmon, pufferfish, tropical fish | size, puff, shape and two dyes | |
| villager, zombie villager, wandering trader | type, profession, level | |
| slime, magma cube, sulfur cube, phantom | size, also of the box | squish |
| area effect cloud | radius, waiting, its particle | about one particle per square block a tick, `AreaEffectCloud.clientTick` |
| creeper, enderman, blaze, vex, ghast, zombies, skeletons, piglins (dancing), hoglins, witch, pillager, vindicator (cheering), evoker, illusioner, ravager, wither, shulker, creaking, warden, breeze, guardian | swell and charge, carried block, fire, charging, conversion, spells, stun, targets of the side heads, color and side and peek, tendrils, sonic boom | the counters and heads that follow; piglins shake where the dimension zombifies them |
| players, mannequins | skin layers, main hand, item in use, loaded crossbow, spectator | ticks of the use |
| armor stand | six poses, wobble | |
| boats, carts, cushion, end crystal, evoker fangs, TNT, falling block, orb, arrows, trident, wither skull, rocket | oars, hurt, shown block and its height, burning, fuse, base, value, critical, tipped, stuck, angle | oars, fuses, shaking |

Every living thing also gets EF2_INWATER from the block at its feet, the left-handed bit, and in its own words: using an item, frozen, riding, ridden. Body armor (equipment slot 6) lies in the chest slot, where entmodel.s looks; a saddle (slot 7) sets bit 8 of the kinds with own words.

## Game modes

The rules are gamemode.s's (docs/PARITY-gamemode.md); remote.s carries them to and from the server.

- Login and new world: `_gm_load(mode, the one before or -1)`. Game event 3: `_sv_set_mode`. The abilities packet comes after either and has the last word on flying.
- Entity events 24 to 28 for the own id are the operator's level; from 2 up `_gm_perm_fn` says 1.
- `_gm_remote_fn`: 0 asks for a mode (packet 5), 1 goes to a player (64), 2 looks through an entity (63). Both hooks are 0 without a server.
- SET_CAMERA calls `_gm_set_camera`. An entity that is not here changes nothing. While it is another's, play.s sends no movement; sneaking still goes out and the server ends it. An entity that leaves, a new life and a login end it as well.
- A spectator's clicks go through `_rm_mine` (look through what is in front, or stop) and `_rm_use` (looks into a chest): nothing is dug, placed or predicted. `_gm_click` is not needed on a server.
- Adventure: a server's items carry `can_break` and `can_place_on` themselves (see Items), so digging, placing, the outline and gamemode.s read the slot; `_gm_item_fn` stays 0. Predicates on the item's components are kept as data and not checked, as vanilla's block test does not.
- One hand a click: `_rm_ends_click(w0 item, w1 PL_FLAGS)` -> 1 when using the item ends the click, so that the other hand gets no turn (`use_ends_click` and `item_has_use` of Horizon): eggs, snowballs, pearls, buckets, a rocket while gliding and so on. `_rm_use` asks it after `_vit_use_start` has said no.

## Items

`src/itemwire.s` turns a server's components into the ones our own world saves, so that item.s, itemuse.s, mining.s and the screens read them without knowing of a server. One table names every component and the shape of its value in a small language; decoder and encoder read the same string.

| | |
|---|---|
| `_iw_item(SK*)` | a stack read by `_nb_slot`, `_nb_slot_delim` or `_nb_template` gets its components under their saved names. The bytes of the packet stay in front as `net` and are what goes back. Nothing happens to a stack of our own |
| `_iw_net(SK*)` -> 1/0 | the other way: one of our own stacks gets its `net`, so `_nw_slot`, `_nw_slot_delim` and `_nw_hashed` send its components. Changes the stack, so give it a copy |
| `_iw_dropped` u32 | components left out so far |

play.s asks for every slot and every piece of equipment, remote.s for what villagers sell and want. `_item_comp_set` drops `net` when our own code changes a stack. Follows `item_sync.rs`; exact component matchers in `can_break` are kept, where Horizon drops the whole component.

## Attributes and cooldowns

`src/attrwire.s` reads packet 135 for the own id, works each value out as `AttributeInstance.calculateValue` does (added, then the multiplied base, then the multiplied total, then the limits) and writes it over the numbers of a plain player where the module that needs it keeps them. Effects, armor and enchantments are in the server's values already, so ours are not added again.

| Words | Attributes |
|---|---|
| `_player_attr` f64[9], player.s | step height, gravity, jump strength, scale, sneaking speed, friction, air drag, movement efficiency on land and in water |
| `_vit_server` f64[11], vitals.s | movement speed (without the sprint, which player.s puts on top), attack speed and damage, most health and absorption, safe fall distance, luck, armor, toughness, knockback resistance |
| `_combat_server` f64[2], combat.s | reach for entities, reach for blocks. `_combat_block_reach(const PL*) -> d0` |
| `_mine_server` f32[3], mining.s | mining efficiency, digging under water, block break speed |

`_at_on_attributes` and `_at_on_respawn` (packet 85) are listeners of play.s; `_at_reset()` at a login and on leaving puts a plain player's numbers back.

Packet 23 calls `_iu_cooldown_set(cstr group, i32 ticks)` of itemuse.s; `_iu_cooldowns_clear()` at a login, a new world and a new life; `_iu_cooldown_tick()` once per `_rm_tick`. An item on cooldown does nothing to a block, its use packet still goes, then the other hand has its turn. main.s sets `_ui+UI_COOLDOWN = _iu_cooldown`, so the white cover is drawn, in our own worlds too.

Not as in Horizon: at most 32 cooldowns at once; a click on an entity with an item on cooldown ends the click there; bounciness, the fall damage multiplier (the server reckons the damage) and the scale of other entities are not read; the threshold for jumping in a fluid does not follow low eyes; very large players collide with at most 640 boxes.

## Gliding

player.s and glide.s do it (docs of theirs). `Lto_me` tells play.s about PF_GLIDE, which sends the start. Bit 7 of the own player's shared flags sets and clears it: the server ends a glide. A rocket that hangs on the own player (metadata 9) calls `_glide_boost` once a tick. A new body does not glide. Not taken from the own shared flags, unlike apply_packet.rs: sprinting (bit 3), fire, glowing. Not drawn: the rocket's place at the hand and its sparks.

Blocks that come back push the player out by `_player_height`, so also while it swims or glides.

## What is wired where

stream.s has `_stream_remote`, `_stream_put`, `_stream_forget`, `_stream_hold`, `_stream_remesh` and does not load, generate or save in a server's world. main.s calls everything above; client.s gives `_rm_name` to `_entm_set_names`.

## Online-mode servers

`auth.s` exports no token, so a server in online mode ends with net.s's message that asks to sign in. What it takes: `_auth_token() -> cstr or 0` (the Minecraft access token of an account in state AST_OWNER, in memory only) and `_auth_uuid() -> cstr or 0`. main.s then sets `_net_join_token` and `_net_join_uuid` before `_rm_connect` and uses the account's name. The gate is not touched by this. `_rm_connect` never reads a token anywhere else.

## Tested

`sh test/remote.sh OUTDIR [SOURCE]` builds all modules but main.s with `test/t_remote.s` (no window) and runs the nine offline scripts side by side, 13 s; `sh build/t_remote/build.sh` builds only, `build/t_remote/run`.

- `python3 -B test/remote_tags.py`, 1.3 s, no server: hand-made packets through play.s; names, teams, scores, riders, poses, look-at, the scoreboard limit, frames, paintings, guardians' targets, small, angry and silent mobs, sniffer states, armor stands, sounds by name and number. 385 of 385, among them the boxes of frames and paintings in every direction, found from all six sides, with and without a map, and the plain name of the item in a frame. Names are compared by the color and style each letter ends up with, because score.s writes no code before an empty prefix or suffix.
- `python3 -B test/remote_dims.py`, a small server of the test's own: nine dimension types, and an End from y 0 with an empty chunk, a chunk with stone and packets with biomes only; the locator bar (packet 142): a block ahead, a chunk, a direction and the player itself, by the colours on the bar, and all of it gone when the server configures again; 0 failures (the colours need `build/patches/locator-colour.patch`). With the lowest cell of the store instead of the dimension's the empty columns were plains.
- World Options of somebody else's server (`lan_screen.rs`), the packets only: `test/remote_dims.py` has the difficulty and its lock (`PM_DIFF`, `PM_DIFFLOCK`), `_play_difficulty`, `_play_difficulty_lock`, `_play_client_command(2)`, whose answer (packet 41) goes to `_rm_rules_fn`, and `_play_rules_set`, compared byte for byte. The screen does not call them yet; not tried on the real server.
- `python3 -B test/remote_maps.py`, no server, 9 of 9: maps (packet 53, `Lon_map`, kept by maps.s) against a second reading in Python: whole pictures, 200 rectangles over the edge and with colours missing, decorations with names, types nobody has, cut packets; no file is written. On a live server: `test/e2e_remote.py maps`, not run yet.
- `python3 -B test/remote_attrs.py`, no server, 19 of 19: all 24 attributes with up to six modifiers in any order, limits, another entity's packet, respawn and leaving; nine checks of cooldowns.
- `python3 -B test/remote_items.py wire`, no server: 36 items with every component to the wire and back, 36 of 36; 179,861 stacks with changed or cut bytes were read without a crash.
- `tools/mpserver/start.sh --seed 5 --distance 6 -- python3 -B test/e2e_remote.py [items attributes cooldowns riding border others]`: the game itself, offscreen, on a server. 2026-12-29: items, attributes and cooldowns without a failure, 98 s. Riding: seat in boat, cart and on a horse, 0.4 blocks a tick in a boat, 0.5396 on a horse, a full jump of 3.12, a step of one block, getting off: all where the server has them, and it put nothing back. With a cow as second passenger we sit 0.2 ahead and it 0.4 behind, as in Horizon's client; the test server is Horizon's and leaves both in the middle. Screens 19 of 19: the sign editor, the inventories of a horse and a donkey. `test/e2e_transfer.py`: a server that sends us on, 6 of 6. Border 7 of 7. Pictures looked at. Run of 05:29 with `riding mobs others`: 38 passed, 3 did not, all three the test's: two colours of the void were taken where two biomes blend, and one "moved wrongly" line of the server's log while a piston pushed, with both sides at the same place; corrected. A pig's saddle was not seen: `build/patches/pig-saddle.patch` for entmodel.s.
- `test/remote_items.py` against a server, 2026-12-29 04:00: 36 of 36 items (78 components) have the server's components. The bundle that failed before: a removed component of an item inside was written twice.
- `python3 -B test/remote_ride.py`, no server: who sits on what, seats, oars, a driven boat and horse, the mount's hearts; all passed.
- `python3 -B test/remote_mobs.py`, 2 s, no server: data, events and ticks of 71 kinds against numbers worked out by hand from Horizon's rules. 216 of 216, clouds and fishing hooks among them. Looked at (`build/t_remote/look5.py`): 40 entities of 37 kinds in five pictures; a fox stood hidden behind the panda.
- `tools/mpserver/start.sh --seed 5 --distance 8 -- python3 -B test/remote_live.py all`, 127.0.0.1, offline mode. Run of 2026-12-28 23:52, before score.s: everything passed but one check whose expectation was wrong (a viewer without a team does see names hidden for other teams); corrected since. Joined in 0.2 s, all 329 chunks there and no job left by the second look (about 2 s); the test's own "nothing changes for a second" came after 11.5 s the first time and 4.9 s the second. Slowest poll 6.2 ms. No missing or unmeshed chunk in radius 6, also after 600 blocks away and back. Breaking, placing, item counts, dropping, walking (0.00001 blocks apart), chat, chest, attack, death and respawn were compared with the server. Another player: position, sneaking, name, chat, a chest lid it opens. Left, joined again; every file of a local world had the same checksum before and after, and the world opened again.
- `python3 -B test/remote_modes.py`, 1.5 s, no server, 50 of 50: mode and mode before at login, new life and game event 3, abilities, operator levels, the camera on, off, unknown and gone, and 11 checks of adventure's item rules; gliding by the server's flag, a rocket's pull; which items end a click.
- The same script with `mobs` instead of `all` (`build/t_remote/live.sh`, about a minute), 2026-12-29 01:50, 75 of 75: small and angry mobs, 21 kinds with the data of the server, an axolotl in water, modes 0 to 3 from the server and asked for by an operator, refused without, flying as a spectator (within 0.0001 blocks), looking through a cow and a creeper by click and by `/spectate`, following it, ending it by sneaking and by its death, a chest, the way to another player, can_break and can_place_on, gliding with an elytra (start, 36 blocks, a rocket, landing; one tick apart from the server), an End gateway's event (packet written by the test, block and block entity by the server). Pictures looked at. Highest memory of server and client 449 MiB, folders 21 MiB.
- The whole run (`all`) on 2026-12-29 02:14, with game modes, gliding and the corrected boats: 151 checks passed, 2 failed. Joined again in 0.2 s, settled after 4.2 s, 329 chunks, slowest poll 6.0 ms, no holes near or after 600 blocks away and back. After leaving: every file of the local world unchanged, it opens again with its block, and mode, rights, camera and gliding are a new game's. An egg in the main hand and a snowball in the other: one click throws only the egg. The two failures were the test's: it compared our place with the server's while both went on, and the machine was busy (two ticks apart). It now asks whether the server's place lies on the way we went. With that, `mobs` passed 78 of 78 afterwards: the server's place was 0.0000 blocks off our way, gliding and behind a rocket. Highest memory 587 MiB, folders 48 MiB. Pictures looked at.
- Looked at offscreen, without a server: small and grown cow, zombie, bee and armor stand, angry bee and enderman, a sniffer that digs. An angry wolf's face and a creaking's eyes were turned away: only their words are checked.
- Looked at: join, other player, chest menu, names, crouching, swimming, lid shut and open.
- The plate behind names was reported as missing here before. It is there: enlarged, the ground behind each name is darker; against dark trees it is hardly seen.
- Why the first join took 7 s longer to become quiet is not explained: no job was open in any of the four looks before.
- Swimming, sleeping and gliding were seen on a mannequin only, sneaking and standing up on a real second player.

## Simplified

Biomes are the pack's of the same name (colours, fog, rain; the void too), only those the pack does not have go by a word of their name to one of 10 kinds, without the server's own colours; hex colors in names become the nearest of the 16; swinging for tool uses is not predicted. A packet with biomes only (`/fillbiome`) gives the columns new biomes and redraws them and the eight around; as with whole chunks the biome of a column is the one at its surface, an empty column takes the dimension's lowest section.

## Spears

With a spear in the main hand the left button sends `Action.STAB` (9) once the attack has its full strength, resets it, swings without a packet of its own and is heard (`Ljab`); held, it breaks nothing. Whom it hits is the server's to say. A charge that begins is heard, and entity event 2 (a charged spear hit something) is heard for everybody and jolts the player's own spear, once in ten ticks (`Lkinetic`). `remote_start_attack`, `remote_kinetic_hit`. Checked by `test/remote_dims.py spears` (a mock server, packets byte for byte) and `test/remote_mobs.py`; `test/e2e_remote.py spears` plays it on the local server (passed 2026-12-29). Missing: the jolt of somebody else's spear, and how a zombie or piglin holds a charged one on a server.

## How messages read, spawners and vaults

Chat types the server names without content (the game's own) are read from our data pack: `/say`, `/me`, `/msg` and team messages show as their type has it (`Lchattypes`). Checked by `test/remote_dims.py chats` with six types of the game and one of the server's.
Spawners, trial spawners and vaults turn and burn (`_trial_client_be`, `_trial_client_tick`, `_trial_client_event` of trial.s); checked by `test/e2e_trial_remote.py`.

## Uses that end, bundles, stations' buttons

- `Luse_tick`: another hotbar slot or another item in the hand ends a use without a word to the server (`LivingEntity.updatingUsingItem`). A bundle's use swings the arm, and ends when let go or with entity event 9, never by its 200 ticks here.
- `_rm_bundle(w0 slot, w1 index)`: the choice in a bundle goes to the server (`ServerboundSelectBundleItem`, `_play_bundle`).
- `_rm_station`: stonecutter and loom show and sound the choice through `_work_pick`; a loom's pattern it does not have is not sent.
Checked by `test/remote_dims.py bundles`.

## The arm in a use, and what finds nothing to use

- `Lswings`: a use that is over at once swings the arm (eggs, pearls, rods, armour put on), as `remote_use_swings` has it; bow, crossbow, trident, spyglass, goat horn, eye of ender, brush, shield and spears do not.
- `_iu_aims(const SK*)` (itemuse.s) and `_veh_aims(LVL*, PL*, SK*, eye, dir)` (vehicle.s): 0 when a bucket, a bottle or a boat finds nothing to use (`use_finds_no_target`). The packet still goes, the arm is still and the other hand has its turn. `remote.s` has weak stand-ins that say 1.
- `Lconsumed`: a bucket with a fish in it has the component food but nothing to consume it by, so it is emptied, not eaten. vitals.s ate it, in our own worlds as well: `build/patches/aims-vitals.patch`.
- The goat horn is heard at once (`_iu_horn`); a server's game events 6 and 9 are `_server_sound`, 4 is `_win_remote`; digging tells `_tut_dig`. Weak stand-ins in play.s until enchfx.s, credits.s and tutorial.s are in MODS.
Checked by `test/remote_dims.py throws aims` (a mock server; 44 cases, 40 of them fail with the code before). The reach of these rays is 4.5 and 5 blocks, not the server's attribute.

## Missing

- World border, cracks of others, notes and pistons: docs/PARITY-border.md.
- Screens: books in the hand are there (bookedit.inc; `test/e2e_bookedit.py` plays them on a server). The Code of Conduct (`_ui_conduct`) is asked for here and answers through `_rm_conduct`; until conduct.s is in MODS joining a server with rules ends with a message; nothing is accepted unseen.
- Movement: the mounts named under Riding.
- A guardian's head and body do not turn to its target by themselves (`client_aim`), only by the server's packets.
- Entity data of Horizon that is still dropped: profile and description of a mannequin. A cloud whose particle has more than 8 bytes of options (trail, vibration, item) shows the white one. An interaction with a negative height has none; Horizon turns its box downwards.
- Fishing hooks: here are the owner (EN_OWNER), what they hold and whether a fish bites (fish.inc), the hook staying at 0.8 of the height of what it holds, and entity event 31 with which another player's rod pulls us or the boat or mount we drive. Model and line are entmodel.s's (`_entm_lines`; the line needs `build/patches/fishline-main.patch`), the motion between two packets is fishing.s's: `_fish_client_tick(EN*)` once a tick while it holds nothing, `_fish_client_bite(EN*)` when a fish bites, `_fish_born(EN*)` at its spawn, so that a rod whose hook comes into sight already holding something is drawn cast. The hook glides to the server's place in three ticks, its own motion carries that place along (`_play_carry`), and one that rests on the ground stays there (`HookLerp`, `resting`). Tested offline with and without fishing.s, which is not in MODS yet. Not yet seen on a live server.
- Also the `minecraft:scale` of others, the owner's team of pets, spectators seeing invisible names.
- Of a server's items: an instrument written out on the item itself, registry entries without a name and text that is not UTF-8 are left out of what is read (`_iw_dropped` counts them); they still go back to the server unchanged.
- Online mode, see above.
