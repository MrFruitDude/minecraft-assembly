# entmodel.s: every entity as vanilla draws it

One call, `_entm_build`, draws **every** EN type: item, experience_orb, all mobs, players, arrows and other projectiles, falling_block, tnt, boats, minecarts, end crystals, armor stands. It looks the type up by itself; an unknown type gives 0 quads. Item frames, glow item frames and paintings are ENs too. Block entities (chests, signs, bells, skulls, banners, pots, conduits, books) have their own call, and so have the player's own hands in first person.

`src/entmodel.s` is joined from pieces in `build/t_entmodel/` (`python3 build/t_entmodel/join.py`). Tell the owner about a bug instead of editing it, or the next join loses the edit.

## Patches

| Patch | For | State |
|---|---|---|
| entmodel, hand, sign, tag | renderer, sections below | applied |
| glint, fire | the shine of enchanted things; `client.s`: flames before the eyes, glint options | applied |
| `build/patches/names.patch` | `client.s`: names in a world of our own, the name of what is under the crosshair, who sees invisible ones | applied |
| `build/patches/slot-data.patch` | `gui.s`: patterns, shield colours and sherds in slot pictures | applied |
| `build/patches/skin.patch` | skins and capes, `docs/PARITY-skin.md` | applied |
| `build/patches/piston.patch` | blocks that pistons move: `client.s`, one small export each in `redstone.s` and `stream.s` | applied |
| `build/patches/outline.patch` | the outline of what glows: two fields in `contract.inc`, five pipelines in `gfx.s`, `world.metal`, who glows and in which colour in `client.s` | applied |
| `build/patches/invisible.patch` | `entity.s`: the invisibility effect of a mob sets `EF2_INVISIBLE`, its end clears it. Without it only servers have invisible mobs | applied |
| `build/patches/mask.patch` | no water inside boats: two fields in `contract.inc`, a depth-only pipeline in `gfx.s`, `mask_fs` in `world.metal` | applied |
| `build/patches/glide.patch` | `remote.s` (`src/remote.s`, 1 instruction more): bit 15 of `ED_BITS` while another player glides | applied |

| `build/patches/swirl.patch` | the moving shell of charged creepers and withers: `FP_SWIRLQUADS` 300 and `FP_SWIRL` 304 in `contract.inc`, one additive pipeline in `gfx.s`, `swirl_fs` in `world.metal` | applied |
| `build/patches/spin-remote.patch` | `remote.s`: bit 28 of `ED_BITS` while Riptide spins another player; three checks in `test/remote_mobs.py` | applied |
| `build/patches/stand-use.patch` | `alive.s`: right clicks on armor stands | applied |
| `build/patches/rays.patch` | a dying dragon's rays and how it dissolves: `FP_RAYS` 536 and `FP_RAYQUADS` 412 in `contract.inc`, one pipeline in `gfx.s`, `rays_fs` and `EL_DISSOLVE` in `world.metal`; `remote.s`: a server's dragon, the target of a crystal's beam, who holds whose lead (packet 103); checks in `test/remote_mobs.py` | ready |
| `build/patches/display.patch`, `display-test.patch` | displays: `play.s`, `remote.s`, `main.s`; the packet test. `display` joins `MODS` | new |

With `patch -p1 <` at the project root, in any order. They change no layout.

## Renderer: `build/patches/entmodel.patch`

`patch -p1 < build/patches/entmodel.patch` at the project root. It touches only `src/gfx.s` and `src/shaders/world.metal`, and applies before or after `gui.patch`. The EV layout (32 bytes) and the pipeline state do not change; quads of mobs.s and the mining cracks look as before.

| Part | Change |
|---|---|
| gfx.s, new | `_gfx_skin_upload(w0 page, w1 x, w2 y, w3 w, w4 h, x5 rgba)`: writes one skin into a 2048 x 2048 x 2 RGBA8 array, made on first use (32 MiB) |
| gfx.s, new | `_gfx_set_tiles(w0 array 0..2, x1 rgba, w2 layers)`: model.s's tile arrays for items and blocks. Arrays 0 and 1 are 16 x 16, array 2 is 64 x 64 |
| gfx.s, entity stage | binds fragment textures 1 = skins, 2..4 = tile arrays; the atlas stands in for a missing one |
| world.metal | `EV_LAYER` bit 30: skin, low bits = page. Bit 29: tile id, array = id >> 14, layer = id & 0x3fff. Neither bit: the old atlas. u and v are 0..1 with either bit, 0..16 otherwise |
| world.metal | `EV_LIGHT`: bits 0-3 block, 4-7 sky, 8-11 white flash column, 12 red (hurt, dying). Bits 8-12 are 0 in old quads |

## First-person hands: `build/patches/hand.patch`

`patch -p1 < build/patches/hand.patch`, after `entmodel.patch` and `gui.patch`. It touches `gfx.s`, `contract.inc` and `gui.s` (one new export, `_gui_item_query`). Without hands the frame is byte for byte the one before.

**Draw split.** One pass, no second depth clear. After the last translucent draw and before the HUD, `_gfx_frame` sets the depth range to 0.9..1 (depth is reversed, 1 is near), so the hands are in front of the world but still sort among themselves. They have their own uniforms: the frame's, with FP_HANDVP as the matrix.

| New FP field | At | |
|---|---|---|
| FP_HANDVP | 320 | f32[16], from `_entm_hand_view` |
| FP_HAND | 384 | EV* |
| FP_HANDQUADS | 392 | u32, 0 = no hands this frame |
| FP_SIZE | 400 | was 320 |

**State.** `HS`, 176 bytes, zeroed once by `_hand_init`. This module keeps all of it: swing, equip heights, sway, the visible stacks. Only HS_FLAGS (u32 at 72) is written by the caller, every tick or frame: 1 main hand is the left one, 2 invisible, 4 hide both (spectator, F1, asleep, dead, not first person, looking through a spyglass), 8 rowing a boat.

| Call | When |
|---|---|
| `_hand_init(HS*, x1, x2 uuid as in EN_UUID)` | once per HS; the uuid picks the default skin |
| `_hand_tick(HS*, PL*, IV*, VT*, s0 delay)` | every tick, after clicks and `_vit_tick`. delay = `_combat_delay(_vit_attr(VT, 1))` |
| `_hand_swing(HS*, w1 hand, VT*)` -> 1 if it starts | every swing: attack, each tick a block is being broken, a use that swings. Haste, conduit power and mining fatigue are read from VT |
| `_hand_reset(HS*)` | with every reset of VT_ATKSTR **except** a hit on an entity: a swing at nothing, breaking given up |
| `_hand_used(HS*, w1 hand)` | a use that swung and changed the stack's count or item (or any in creative), or that started using the item |
| `_hand_swapped(HS*)` | the swap key |
| `_hand_clear(HS*)` | leaving the world: releases the two stacks |

**Every frame** in first person:

1. `_entm_bob(out, VT*, s0 walk before, s1 walk now, s2 bob before, s3 bob now, s4 partial, s5 hit direction)`: the bob matrix, for the world too: view-projection = projection x bob x view. It has the rotations and the hurt tilt which main.s leaves out. The walked distance must grow by 0.6 per block. With view bobbing off pass bob 0, 0.
2. `_entm_hand_view(FP + FP_HANDVP, bob, view, s0 aspect, s1 far, s2 degrees)`: 70 degrees whatever the FOV option and sprinting say; 60 with the eyes in water or lava.
3. `_entm_build_hand(FP*, EV *buf, w2 cap, HS*, EMC*, PL*, VT*, s0 partial)` -> quads, before `_entm_uploads`. FP_CAM must be set; the EMC has the light at the eyes. The quads are camera-relative in world axes. 512 quads are ample. Put them into FP_HAND and FP_HANDQUADS.

Once, after `_entm_set_models`: `_entm_set_query(_gui_item_query)`, for potion, dye and trim colours of held, worn and dropped items. Without it they have the default colour.

`_entm_hand_at(w0 hand, f32 out[16])` -> 1 and the matrix of the item in that hand, for particles.

## Signs, bells, lids: `build/patches/sign.patch`

`patch -p1 < build/patches/sign.patch`, before or after `hand.patch`. It touches `gfx.s` (the GUI atlas is also bound at fragment texture 5 of the entity stage) and `world.metal` (`EV_LAYER` bit 28: a texel of the GUI atlas, uv 0..1). Without it the text of signs is garbage; bells, lids and flames do not need it.

Beds, the boards and posts of signs and the frame of a bell are ordinary block models in this version: the section mesh draws them. Only the text and the bell itself are drawn here.

| Call | When |
|---|---|
| `_entm_build_be(x0 FP*, x1 buf, w2 cap, x3 BE*, s0 partial, x4 EMC*)` -> quads | every frame for **every** block entity near the camera, whatever its ST_RENDER. Text of a sign, a bell, a chest or shulker box with its lid, and the blocks of the next section. 0 for all others and beyond 64 blocks. Replaces `_entm_build_chest` |
| `_entm_block_event(const i32 pos[3], w1 block id, w2 a, w3 b)` -> 1 if it is ours | block events, main thread: bell (1, direction), chest and shulker box (1, number of players looking inside), decorated pot (1, 0 = something went in, 1 = it did not fit). In the single-player level: when hook 4, `_blk_event`, returns 1. On a server: packet BLOCK_EVENT |
| `_entm_be_tick(const PL* or 0)` | every game tick. The player is whom the enchanting table's book looks at, and the target 1 of a guardian |
| `_entm_be_clear()` | leaving a world. Forgets the player too |
| `_entm_be_open(const i32 pos[3], s0 partial)` -> s0 | how far a lid is open, 0..1 |

The light in the EMC is that of the block itself for signs and bells. Text goes through `text.s` into a buffer of its own (`_gui` is saved and put back), so call it on the main thread, and before `_gui_end`, which uploads new glyphs. Both halves of a double chest need their event, as vanilla sends them. 128 block entities can move at once.

## Skulls, banners, pots, conduits, books

All through `_entm_build_be`; nothing more to call. What they carry is read from the NBT that `blockent.s` keeps.

| Block | Drawn |
|---|---|
| skulls and heads, floor and wall | all seven kinds; dragon and piglin move while powered. A player's head has the skin of its `profile` |
| banners, floor and wall | sixteen colours, up to 16 patterns, the flag sways |
| decorated pot | sherds of the four sides, the wobble from the block event |
| conduit | shell; active: cage, wind, eye. The frame is looked for as `ConduitBlockEntity` does |
| enchanting table, lectern | the book: opens, turns its pages, faces the player; on a lectern still |
| copper golem statue | the four poses and the stages of oxidation |

Banners and pots in hands, on heads, dropped and in frames, and shields, show their patterns and sherds from the components of the stack. **For the level's owner:** placing one has to copy the components `banner_patterns` and `pot_decorations` into the block's NBT, or the placed block is plain.

## Item frames and paintings

ENs of the types `item_frame`, `glow_item_frame` and `painting`, through `_entm_build`. `src/hanging.s` fills their words in our own worlds, `remote.s` on a server:

| Word | At | |
|---|---|---|
| HG_POS | `EN_DATA0` + 0 | i32[3], the block it hangs in |
| HG_FACE | + 12 | u32 Direction: down up north south west east; a painting only 2..5 |
| HG_TURN | + 16 | frame: i32 rotation 0..7, from an odd save also -7..-1. The item is `EN_STACK`, invisible is `EF2_INVISIBLE` |
| HG_VARIANT | + 16 | painting: const char* "minecraft:kebab", 8 bytes; must stay valid |

On a server (`remote_objects.rs` in Horizon):

| From | Into |
|---|---|
| ADD_ENTITY position, each coordinate rounded down | HG_POS |
| ADD_ENTITY data | HG_FACE; painting: anything but 2, 4, 5 is 3 |
| metadata 8, direction | HG_FACE; a painting ignores 0 and 1 |
| frame: metadata 0, bit 0x20; 9, item; 10, int | EF2_INVISIBLE; EN_STACK; HG_TURN modulo 8, never negative |
| painting: metadata 9, holder; id = value - 1 in the server's registry `painting_variant` | HG_VARIANT, the name. Before it comes: the name with id 0 |

Size and picture of a variant are read from the player's own install by its name; a variant only the server knows is not drawn. The name of a named item shows over the frame one looks at (`Lname`): 0.75 above the middle of its box and 0.3 out from its wall, `docs/PARITY-hanging.md`.

## Guardian beam

`_entm_build` adds it to a guardian or elder guardian when all of this is set:

| Word | |
|---|---|
| HD_FLAGS bit 0 (`EN_DATA0` + 8) | it has a target |
| HD_B (`EN_DATA0` + 4) | ticks since then, up to 80, elder 60 |
| EN_TARGET | EN*, or 1 = the local player given to `_entm_be_tick` |

`hostile.s` sets them in the own world. On a server metadata 17 (int) is the target's id: 0 clears bit 0 and EN_TARGET; any other sets both, 1 for the own player. Each time HD_B = 0; then it grows by 1 a tick up to the limit. EN_TARGET is followed as a pointer: clear it when the target leaves.

It is as long as the target is far away, but the caller's own distance limit for the guardian still decides.

## Shine of enchanted things: `build/patches/glint.patch`

It touches `gfx.s` (one more uniform), `world.metal` (`glint()` in the entity shader) and `contract.inc` (`FP_GLINT`, u32 at 428, spare until now). `_entm_frame_end` writes FP_GLINT: bits 0-23 scroll ticks, 24-31 strength. 0 = off.

`_entm_set_glint(s0 glintSpeed, s1 glintStrength)`: the two options, 0..1, defaults 0.5 and 0.75. Whether a stack shines is w1 of the function given to `_entm_set_query`; `_gui_item_query` returns it already.

| | |
|---|---|
| `EV_LAYER` bit 24 | glint of an item, scale 0.5 |
| `EV_LAYER` bit 25 | glint of worn armour, scale 0.16 |
| `EV_LIGHT` bits 16-31, skins only | the picture's cell in its page: x 5 bits, y 5, log2 width - 4 3, log2 height - 4 3 |

The two glint pictures are loaded as the first skins of all, so they always lie at texels (0, 0) and (128, 0) of page 0, where the shader expects them.

It shines on items in hands, on the ground, in frames and on heads, on shields and tridents, and on worn armour (first layer, as `armor_glint_overlays`). Worn armour without components is skipped without a query.

## Flames before the eyes: `build/patches/fire.patch`

`_entm_build_fire(x0 const FP*, x1 EV *buf, w2 quads that fit)` -> 2 or 0. The quads go behind those of the hands, into the same list; FP_HANDVP must be set. The patch calls it in `client.s` while `VT_FIRE` > 0, also with the HUD off. The same patch passes the two glint options to `_entm_set_glint` once per frame.

## Name tags and shadows: `build/patches/tag.patch`

`patch -p1 < build/patches/tag.patch`, on top of hand.patch and sign.patch. It touches `gfx.s`, `world.metal` and `contract.inc` (`FP_SIZE` 400 -> 432, so rebuild everything):

| New | At | |
|---|---|---|
| FP_FLAT, FP_FLATQUADS | 400, 408 | shadows, names of sneaking players: after the entities, depth test, no depth write |
| FP_TAGS, FP_TAGQUADS | 416, 424 | names through walls: after water and clouds, before the hands, no depth test |
| `EV_LAYER` bit 27, bit 26 | | no alpha test; neither light nor fog |

`_entm_build` makes both itself, into buffers of this module. Three calls frame it, all on the main thread:

| Call | When |
|---|---|
| `_entm_set_names(fn)` | once, and again when a server takes over from the own world. NULL = no names |
| `_entm_frame(const EO*)` | every frame before the first `_entm_build`. Without it no tag and no shadow is made |
| `_entm_frame_end(FP*)` | after the last one, before `_gui_end` (new glyphs) and `_gfx_frame`. Sets the four FP fields |

EO, 24 bytes:

| At | Type | |
|---|---|---|
| 0 | u32 | 1 = option `entityShadows`; 2 = HUD hidden (F1) |
| 4 | u32 | opacity of the plate, 0..255: 63 while `backgroundForChatOnly` is on, else (int)(`textBackgroundOpacity` * 255) |
| 8 | EN* | the entity under the crosshair, 0 = none: a mob's name shows only there, unless CustomNameVisible |
| 16 | i32 | sky darken, `_al_darken(LVL*)` |
| 20 | f32 | ambient light of the dimension: overworld 0, nether 0.1, end 0.25 (`ambient_light` in data/minecraft/dimension_type) |

**The callback**: `fn(const EN*)` -> x0 cstr name or 0, w1 flags, x2 cstr line below the name or 0. It gets the caller's own EN, only for entities less than 64 blocks away and not behind the camera. The strings must live until the next call.

| w1 | |
|---|---|
| 1 | a player: always shown, `EF2_SNEAK` makes it faint and hides it from 32 blocks on |
| 2 | CustomNameVisible |
| 4 | something rides it: hides the name |
| 16 | it is under the crosshair: like EO_TARGET, for a caller who looks only when a name asks |
| 8 | its team has a nametagVisibility and that says yes: F1, riders and invisibility no longer matter. When it says no, return 0 |

**Teams.** `client.s` `Lname` (names.patch) is that function. On a server it takes the answer of `_rm_name`, which asks `score.s` already. In a world of our own it reads `CustomName` and `CustomNameVisible` with `_entsave_nbt` and asks `_sb_invisible`, `_sb_shows_name`, `_sb_below` and `_sb_name`. It looks for the mob under the crosshair at most once per frame, and only when a name needs it.

**Invisible, but seen**: `_entm_set_sees(fn)`, fn(const EN*) -> w0 1 when the viewer sees this invisible entity all the same: a spectator, or a team with seeFriendlyInvisibles. Asked only for invisible ones. Its body is then drawn at alpha 38 of 255 (`mobs/invisible_body.rs`), the other layers as on any invisible body, and its name shows. Without fn nobody sees them. Not for armor stands, as in Horizon.

The name comes with the team's prefix, suffix and colour as codes. The line below is the score, a space and the objective's name; it shows within 10 blocks. For a server: type player -> `_play_info(EN_UUID)`, `PI_NAME`, flag 1 (not `PI_DISP`, which is for the tab list, and not a custom name the server sets on a player). Others: metadata 2 (name) and 3 (visible), which `play.s` hands to `PCB_META`. The own player in third person has no name in vanilla: return 0.

The tag hangs 0.5 above `EN_HEIGHT`; for players at most 1.5 when `EF2_SNEAK`, 0.6 when swimming. Horizon goes by the pose alone: set `EN_HEIGHT` from metadata 6 for gliding (0.6), sleeping (0.2) and players who sneak in their own way.

Shadows need `_world_get_block` and `_world_get_light` of the shown level.

## Slot pictures: `build/patches/slot-data.patch`

`gui.s` drew banners, shields and pots without what they carry. The patch adds `banner_patterns` (up to 16, also written out with `asset_id`), `base_color` and `pot_decorations` (list or by name), as `item_render/special.rs` does. In hands, on the ground and in frames `entmodel.s` had them already.

## Skins and capes

`_entm_set_skins(x0 _skin_player, x1 _skin_head_item, x2 _skin_head_nbt)`: who looks how. With 0 everybody has the default skin of the UUID. `_skinui_init` calls it. It serves bodies, the own arm, heads worn, held, dropped and placed, and capes. See `docs/PARITY-skin.md`.

## Blocks that pistons move: `build/patches/piston.patch`

| Call | When |
|---|---|
| `_entm_set_pistons(x0 _blk_piston_nth, x1 _stream_pending, x2 _bc_tint)` | once |
| `_entm_build_pistons(x0 FP*, x1 buf, w2 cap, x3 LVL* shown, s0 partial)` -> quads | every frame, also when nothing moves |

As `moving_pistons.rs`: the block between its cells, head short or long, the extended base under a head that goes back; biome colour and light of the cell it comes from, each face from the cell it looks at, fixed shades. A block that has arrived is drawn until `_stream_pending(x, y, z)` says the mesh has it, up to 256 at once. A cell without any light, just left by a block, gets what its neighbours will give it until the light job is done.

Falling blocks use the same routine: fixed shades, the light above their feet, nothing in a cell that holds the same block.

## Glowing entities and the illusioner's images: `build/patches/outline.patch`

| Call | When |
|---|---|
| `_entm_set_glow(fn)`, fn(const EN*) -> w0 0xRRGGBB or -1 | once |
| `_entm_set_puff(fn)`, fn(const EN*) when the images of an illusioner jump | once |

`_entm_build` asks for every entity it draws in a frame of the world. What glows is copied into a list of its own in the outline's colour; an invisible body goes only there. `_entm_frame_end` hands the list over (`FP_GLOW`, `FP_GLOWQUADS`). `contract.inc` without `FP_GLOW`: the module assembles all the same and there is no outline.

The renderer draws the list without depth into a picture of the frame's size, takes the edge, blurs along x and y and lays it over world and hands, under the HUD (`entity_outline.wgsl`). The passes come before the frame's own, the pictures are given back while nothing glows.

`client.s` `Lglows`: the flag `EF2_GLOWING` or the effect; white, or the team's colour. Players of a server are on the board by name, all others by UUID.

An invisible illusioner is drawn four times at its images' places (`illusioner.rs`). They are stepped in the first frame of a tick, not in the tick: 16 illusioners at most, and one nobody draws makes no puff. Each image holds the bow, as in vanilla; Horizon draws held items once, where the illusioner really is.

## Charged creepers and withers: `build/patches/swirl.patch`

`Lswirl` draws the armour model a second time into a list of its own (2048 quads a frame), with the texture's offset in the vertex: a creeper's moves a hundredth a tick both ways, a wither's sideways by 3 cos(age / 50). `swirl_fs` repeats the picture inside its cell, halves the colour and adds it, without light, with the fog. Both sides of each face, on invisible bodies too. Without the patch the shell is still and half transparent, as it is outside the world's frame.

`LF_CULL` shared its bit with `LF_ALWAYS` until now, so saddles, eyes and the breeze's wind lost their back faces. It has its own (32).

## Resource packs

`_entm_reload()`: main thread, between two frames, after `_model_init` has read the new pack. Every picture read so far is forgotten, also those that wait for the GPU, and so is all that came from `_model_*`; what moves on the mobs stays. The next frames read what they need, and players' skins get places again. It writes over pages a frame in flight may still read, so that frame can show a wrong picture once. `_skinui_reload()` (skinui.s), after the GUI has made its picture anew: faces in lists need places again, heads with a picture of the game's own are read again.

Pictures may have any size. One that does not fit is halved until it does: at most 256 wide, 2048 high, and what is larger than a cell of 64 x 64 stops at 1536 of the 2048 cells, so that the small ones always find room (without a pack all pictures and 128 skins need 1236). New texels are means weighted by alpha; a picture without half clear texels gets none. The two pictures of the shine are always brought to 128 x 128, where the shader reads them. Simplified: a pack with 32 texels a block keeps its size until those cells are full, one with 64 or more mostly does not. Horizon shows every size.

## Elytra and gliding

An elytra in the chest slot is drawn as wings (`Lwings`, Horizon: `perspective.rs` `wings_geometry`) on players, mannequins, armor stands and every mob with a `WingsLayer`: zombie, husk, drowned, zombie villager, all skeletons, piglin, brute and zombified piglin, small ones with the small model. Not on the giant and the frostbite. They shine when the item does, show on somebody invisible, and take the colours of a player's cape when it has one that is not hidden; the cape itself is not drawn then.

A player's wings open and close by 0.3 of the way each tick (`mobs.rs` `ElytraAnimation`): at rest, crouching, or gliding by the direction of `EN_VEL`. The record that trails the cape (`CK`, 128 players) holds that as well as the ticks of gliding; it moves on once per tick when the player is drawn. Somebody seen for the first time has the wings where they belong, vanilla opens them from 0 in the first ticks.

Bit 15 of `EN_DATA0+36` means that a player glides. The body then lies along the look within 10 ticks and rolls into the turn (`mobs/render.rs`), the head looks up by 45 degrees, arms and legs swing less the faster it goes, and the cape does not lift. The wearer's module sets `EN_VEL` and the bit: `remote.s` with `glide.patch`; `player.s` has no gliding yet.

Per frame and could be kept: the search through the 128 records, `pow` and `acos` of one who glides.

Two mistakes of the capes went with it: they showed their picture at half its height (the model is made for 64 x 32), and over a chestplate they moved the armour drawn after them by 0.09 blocks.

## Trims and dyes

`minecraft:trim` on a worn piece draws the pattern's picture (`textures/trims/entity/...`) over the armour, its colours exchanged for the material's palette (`Ltrim`, `Lrecolor`; horizon-assets `palette.rs`, `armor_stands.rs` `trim_texture`). A material on its own armour takes the darker palette, as `trim_overrides` in the equipment files say. Small armour shows none. The shine lies on the trim instead of the armour then. Each pair of picture and palette is made when it is first worn and keeps a place in the entity textures, at most 256; further ones are not drawn.

`minecraft:dyed_color` colours leather armour, leather horse armor and the second layer of wolf armor, which shows only when dyed. Colours and trims come from the stack's components; `_entm_set_query` is asked for the shine only.

Per frame and could be kept with the stack: `Ltrim` and `Ldyed` read the components of each worn piece that has any, and search the made pictures by name.

Simplified: patterns and materials by their `minecraft:` names (picture and palette of the same name), not through the files of a data pack or written out in the item; the key palette is always `trim_base`.

## No water inside boats: `build/patches/mask.patch`

`BoatRenderer.submitTypeAdditions` (Horizon: `boats/mod.rs`, `water_mask_pipeline`). The model `boat#water_patch`, a box in the hull's opening, goes to a list of its own (`FP_MASK`, at most 512 quads, 6 a boat). The renderer draws it with the colour masked off and depth written, after everything opaque and before clouds and water, so the water behind it fails the depth test. Rafts have none, and neither has a boat with water over the top of its box (`Lboat_under`, from the blocks each frame; Horizon's test per tick, water only). Nothing to call: `_entm_frame` and `_entm_frame_end` do it. Particles that are drawn after the water are hidden in the hull too, as in Horizon.

## Work every frame that could be cached

For the optimisation pass, dearest first (by reading, not measured):

- Every entity is posed and written out in full each frame, also those outside the view: there is no frustum test in `_entm_build`. A test against the box plus 0.5 (Horizon's `entity_culling.rs`) saves most.
- Name tags: `text.s` lays the same text out each frame (once per line, both passes share it). Horizon keeps the glyph quads by text, colour and font.
- Text displays: split, measured and laid out anew each frame. Horizon keeps the quads (`CachedQuads`) until text, width or flags change; only the matrix and the light differ from frame to frame.
- Displays: `_disp_shown` works out the matrix (two quaternions, a slerp) each frame, also of those that stand still and are out of view.
- Signs: `_text_wrap`, `_text_line` and up to nine copies of each glyph, per line and frame. Text and light change rarely: keep the finished quads per sign, relative to the block.
- Shadows: `_world_get_block` for each block under the entity, `_world_get_light` for each full one. Within 16 blocks only. Could be kept per entity until it leaves its blocks or one changes.
- Banners, pots, skulls and signs: the NBT is parsed and each texture looked up by name again every frame. Keep the result per block entity until its NBT changes.
- Banners: the flag is posed once per layer of pattern; one pose would do for all.
- Paintings and frames never move: their quads are built each frame, and the item's layers in a frame are resolved each frame. Neither has a distance or occlusion test of its own.
- Names in a world of our own: `CustomName` is looked up, converted and freed again per named mob and frame, and `_sb_name` builds its text anew. `_sb_version` tells when teams or scores changed.
- Slots: `banner_patterns` parsed and each texture looked up by name per slot and frame.
- Shine: `_gui_item_query` for each enchanted piece worn, each frame. Keep a bit per stack.
- Guardian beam, conduit and book: sines and square roots per frame. Rare, so last.
- Outline: the glowing entities' quads are copied and coloured anew; ranges of the entity list with a colour each would do. The blurs run over the whole frame, not over the part that glows.
- Who glows: every entity asks for its effect every frame.
- Fire on the screen: one `_mat_inverse` of FP_HANDVP per frame while burning.
- `_strcmp` on the species' name in the flame, beam, name and shadow code, and on the item's name for shield and trident: a flag in the row would do.
- Moving pistons: each quad asks for its light and tint by itself, every frame; states are found by property name.
- `gfx.s` copies all lists into the frame's buffer; they could be built there.

## Flames and light

`_entm_build` adds the flames itself when `EN_FIRE` > 0 and the type is not fire immune, or when a blaze has its flag. A remote entity needs `EN_FIRE` set from bit 0 of its metadata flags. They face the yaw in the EMC and use the animated tiles `block/fire_0` and `fire_1`. For the fire over the screen of a burning player see `fire.patch` above.

Block light is 15, whatever the EMC says, for everything that burns and for allay, blaze, magma cube, vex, wither, fireballs, wither skulls, shulker bullets and a thrown eye of ender (`Lshine`, piece `p7t`). Horizon draws the eye with sky light 15 as well (`end.rs eye_geometry`); here the sky light is that of its place, which is the same under the open sky.

A glow squid has block light `trunc(clamp(1 - dark / 10, 0, 1) * 15)`, never less than the light around it; `dark` is the i32 at `EN_DATA0+4`, set by its own module after a hit. A squid from a server never goes dark: `remote.s` does not read that field.

A marker stand (width 0) takes the brightest cell of the box it would have without the tag (0.5 x 1.975, half for a small one), as `ArmorStandRenderer` does. It asks `_world_get_light` once per cell and frame.

## Armor stands: `src/stand.s`

A module of its own, because `entity.s` moves and hurts a stand as if it were alive. `_stand_init()` once after `_entsave_init`; it hangs itself into the type's functions.

- **Tags**, read when summoned or loaded and written when saved: `Small`, `ShowArms`, `NoBasePlate`, `Invisible`, `Marker`, `DisabledSlots`, `Pose` (six parts, degrees). Kept in `EF2_BABY`, `EF2_INVISIBLE`, bits 13 to 15 of `EN_DATA0+36`, `EN_EXTRA` (18 floats), `EN_EXTRA+72` and bit 0 of `EN_EXTRA+76`.
- **Size**: 0.5 x 1.975, half when small, nothing for a marker. A marker or a stand without gravity stays where it is.
- **Blows** (`ArmorStand.hurtServer`): the first wobbles, a second within 5 ticks breaks it; arrows, fire and explosions by their tags; creative at once; not in adventure. Drops the stand with its name and what it wears, without what has Curse of Vanishing.
- **Right click** (`interact_armor_stand`): `_stand_use(EN*, IV*, const PL*, d0 height of the click)` puts on what the hand holds, swaps one piece for another, or gives an empty hand what it points at; hands only with `ShowArms`, all three groups of `DisabledSlots`, one of a stack, a creative player keeps the item. The off hand has its turn when the main one is empty. `build/patches/stand-use.patch` calls it in `alive.s` after `_iu_mob`, which names it.
- **Missing**: enchantments that make immune, sculk vibrations, colours in the dropped name, the event for guests on LAN. The sound of putting armour on: Horizon has none here either. The off hand after a main hand whose item did nothing.

## Players: flags for the own body and for sleepers

`EN_DATA0+36` of a player: 18 the swing comes from outside (`ED_D6` a tick ago, `ED_D7` now, `ED_D1` what walking adds to the cape), 19 the swinging arm is not the main one, 20-22 asleep: 0 awake, 1 north, 2 south, 3 west, 4 east (where the bed's head points), 5 without a bed; 23 swings. Villagers do not use bits 20-22: `Lin_villager` asks `_em_villager_fn(EN*)`, which `vilbrain.s` sets to `_vbr_asleep` -> w0 0 awake or the way the bed faces (the same numbers), s0 its eyes when it stands. Who only has the using bits (2, 3) and the ticks gets the pose of the item in that hand: bow, crossbow, shield, trident, spyglass, horn, brush.

A Riptide spin holds the item like a fork in first person (`Litem_spin`): entmodel.s asks `_iu_state` of `itemuse.s`; without that module nobody spins.

Bit 28 (`DF_SPIN`): Riptide spins the body. It lies along the look and turns 75 degrees a tick, a sleeper is not laid down, somebody who glides keeps only the roll, and two boxes (`spin_attack#main`) turn 50 and 55 degrees a tick around it, on an invisible player too. `view.s` sets it from `_player_spin`, `remote.s` with `spin-remote.patch` from the server's living flags.

## What hangs on a player, names that do something

The first data word of a player (`EN_DATA0`): bits 0-6 the hidden model parts, 8-15 the arrows and 16-23 the bee stingers stuck in the body (128 of each are drawn), 24-26 the parrot on the left shoulder and 27-29 the one on the right: 0 none, else its variant and one. `view.s` fills it for the own body from `_view_stuck` and `_view_shoulders`, `remote.s` for others. The places come from a random source seeded with the entity's id.

`_entm_set_magic(fn)`: `fn(const EN*) -> x0` the custom name alone or 0. Asked once a frame for every entity that is drawn. Dinnerbone and Grumm hang upside down unless they sleep, the wool of `jeb_` runs through the sixteen colours.

Per frame and worth keeping between frames later: the places of the stuck arrows (random numbers and two arc tangents each), and the question for the name.

`EN_SWING`: plain 1, 2, 3 ... are ticks of a swing here. From a server it is `ticks | length << 8 | kind << 16 | hand << 18` (kind 2 a jab, hand 1 the off hand); it starts with ticks 255, so that the first tick makes 0. `_em_swing_ticks(const EN*) -> w0`: how long a swing of this one lasts, 6 or the jab of the spear in its main hand. `DF_STAB` (bit 29 of the flags): the player's own swing is a jab.

## What main.s must do

**Start**, main thread, after `_jm_init`, `_assets_open`, `_pack_open`, `_model_init` and `_gfx_init`:

1. `_entm_init()` -> 0, or -1 when the pack has no SEC_ENTMODELS (then every build returns 0).
2. `_entm_set_models(_model_item, _model_quads, _model_tint_rgb)`, the three addresses by `GOT`. Only if `_model_init` returned 0; without it items and blocks stay invisible.
3. For i = 0, 1, 2: `_model_tiles(u32 n[3])` once, `malloc(n[i] * 1024)` (i = 2: `* 16384`), `_model_tile_rgba(i, buf)`, `_gfx_set_tiles(i, buf, n[i])`, `free`. Skip an array with n = 0. Working code: `build/t_entmodel/lineup.s`.

**Every frame**, on the thread that builds the frame:

1. n = 0. `_ent_each(LVL*, fn, ctx)`; in fn, for each EN: skip the own player in first person, fill an EMC with the light at the entity's eyes, then
   `_entm_build(x0 FP*, x1 buf + n*128, w2 cap - n, x3 EN*, s0 partial tick, x4 EMC*)` -> w0 quads; n += w0.
2. For every block entity in sight `_entm_build_be`, see above. Or, for chests alone, `_entm_build_chest(x0 FP*, x1 buf, w2 cap, w3 state, x4 i32 pos[3], s0 openness 0..1, x5 EMC*)`, same counting. The section mesh must not draw those blocks too.
3. `_entm_uploads(_gfx_skin_upload)`: after the last build, before `_gfx_frame`, every frame. It sends the skins read since the last call; without it new entities have no texture.
4. `FP_ENT` = buf, `FP_ENTQUADS` = n. `_mobs_quads` (`_mobs_cap` quads) can be the buffer, and `Lcracks` can append after n as it does now. Do not also call `_mobs_build`, which resets both.

EMC, 20 bytes: f32 camera yaw 0, f32 camera pitch 4 (degrees, for orbs and thrown items that face the camera), f32 sky 8, f32 block 12 (0..15), u32 nether 16 (1 = the Nether's face shading). NULL means full light.

Slimes, orbs and other see-through parts blend with what is already drawn: add them last if you sort at all.

First group only (items and orbs): do all of the above and call `_entm_build` in fn just for `minecraft:item` and `minecraft:experience_orb`. Drop the check to turn on the mobs.

## Which words it reads

From the EN: TYPE, ID, UUID, POS and PREV, yaw, pitch, head and body yaw with their previous values, walk, swing, AGE, HURT, DEATH, FLAGS, POSE, EQUIP, STACK. Words of `itement.s`, `explode.s`, `projectile.s`, `passive.s` and `hostile.s` are read as those modules store them: item `EN_DATA0+16` bobOffs (0: from the id), orb `EN_DATA0` value, falling block `EN_DATA0` state, tnt `EN_DATA0` fuse. Nothing to convert.

For types without an owner yet the words are D0..D7 = `EN_DATA0` + 0..28, use ticks +32, flags +36:

| Type | Words |
|---|---|
| player | D0 hidden skin layers (bit 1 jacket, 2/3 sleeves, 4/5 trousers, 6 hat), D4 f32 swim amount |
| boat, raft | D0 hurt ticks, D1 direction, D4 f32 damage, D5/D6 f32 paddle times, flags A/B paddles rowing |
| minecart | D0, D1, D4 as boat, D2 display state, D3 offset, D5 fuse + 1. Snapping to the rail is the caller's |
| armor_stand | D0 ticks since hit + 1, flags A arms, B no plate, C pose in `EN_EXTRA` (18 f32, degrees) |
| end_crystal | flag A base |
| axolotl | f32 0..1: D1 plays dead, D2 in water, D3 on the ground, D4 moves. Baby: D5 = index in `Animation.states` of mobs/axolotl.rs, D6 = age at its start + 1 |
| others | header line of each pose function in entmodel.s |

Flag bits: 0 riding, 1 left-handed, 2 using, 3 using off hand, 4 charged, 5 shaking, 6 spectator, 7 sitting, 8 saddle, 9 tame, 10 chest, 11 sheared, 12 angry, 13 A, 14 B, 15 C, 16 upside down, 17 ridden, 24-27 arm pose (0 empty, 1 item, 2 block, 3 brush, 4 spyglass, 5 horn, 6 trident, 7 bow, 8 crossbow held, 9 crossbow charging).

Riding: only players' owners set bit 0. For every other living entity entmodel.s asks `_veh_of(id)` (`vehicle.s`), and on a server `_ride_list` (`ridewire.s`): legs still, humanoids sit. On something living its body stands as `anim.rs body_rot` and `riders.rs solve_body_rot` have it, from the steed's body and its own head. In a boat or cart it keeps the yaw it was given.

Breeze: `hostile.s` has its flags where the shot belongs and the shot in the last word (`EN_DATA0+28`); `remote.s` writes the shot to `EN_DATA0+8`. `Lin_breeze` tells them apart by `EF2_REMOTE`.

Shulker: for six ticks after its block changed it slides out of the one it left, `((ticks - partial) / 6)^2` of the way (`shulker.rs client_set_pos`, `render_offset`). No owner has to say so: `Lrot_shulker` compares its block with the one it was last drawn in, 256 places by network id. No slide for a passenger, at age 0, back into the block it is just coming from, or when it was not drawn for more than six ticks. Horizon slides only what a server moves; here a shulker of the own world does too, as in vanilla.

A mob that loads a crossbow (`HDF_CHARGING`): the ticks are the AI's `AI_USING`; for a server's mob entmodel.s counts them itself while it is drawn, so one that was out of sight starts from 0. Always 25 ticks: Quick Charge is not read.

## Exports

| Call | Does |
|---|---|
| `_entm_init()` | 0 / -1 |
| `_entm_set_models(item, quads, tint)` | functions of model.s |
| `_entm_build(...)`, `_entm_build_chest(...)` | quads, see above |
| `_entm_build_hand`, `_entm_hand_view`, `_entm_bob`, `_entm_hand_at`, `_entm_set_query`, `_hand_*` | first-person hands, see above |
| `_entm_build_be`, `_entm_block_event`, `_entm_be_tick`, `_entm_be_clear`, `_entm_be_open` | block entities, see above |
| `_entm_set_names`, `_entm_frame`, `_entm_frame_end` | name tags and shadows, see above |
| `_entm_set_glint(s0, s1)` | options glintSpeed, glintStrength |
| `_entm_build_fire(FP*, buf, w2 cap)` | flames in front of the eyes, see above |
| `_entm_set_skins`, `_entm_set_pistons`, `_entm_build_pistons` | see above |
| `_entm_reload()` | another resource pack, see above |
| `_entm_uploads(fn)` | textures handed to fn; frees the pixels |
| `_entm_pages()` | 2048 x 2048 pages in use |
| `_entm_part(cstr, f32 out[16])` | 1 and the part's last matrix, camera-relative; knows only the model drawn last |

## SEC_ENTMODELS (`tools/pack/entmodel.py`)

Little endian. Header 128 bytes: 'ENTM', version 1, then (count, offset) pairs at 8 models, 16 parts, 24 quads, 32 names, 40 animations, 48 channels, 56 keys, 64 strings.

| Record | Bytes | Fields |
|---|---|---|
| model | 16 | name, part count, first part, 0; sorted by name |
| part | 48 | f32[9] x y z xRot yRot zRot xs ys zs; u16 name; i16 parent; u32 first quad; u16 quads; u16 0 |
| quad | 96 | 4 x (x/16, y/16, z/16, u, v), normal, 0 |
| animation | 32 | name, f32 length, loop, first channel, channels |
| channel | 16 | u16 bone, u8 target, u8 0, first key, keys, 0 |
| key | 32 | f32 time, pre[3], post[3], interpolation |

## Tested

`sh build/t_entmodel/fix.sh` (`test/entpose_fix.py`, `test/t_entfix.s`): against Horizon itself, the files `tools/oracle2` wrote from its own code (`docs/oracle/entmodel.md`). 1815 of 1830 poses of 69 species (files of 2026-12-29, 07:50), walking, swinging, hurt, dying, riding, babies and every keyframe animation: every part's matrix, every corner of the body, the overlay; 208 of 216 items in hands. 0 failures, tolerance 0.0006 blocks; the worst 0.00046 is rounding at high ages (salmon). Four differences are taken out on purpose:

The same script: 18 rows of a sliding shulker (Horizon's own test value -3, -1, 0 and the formula by hand), a breeze's shot in both layouts, the light of an eye of ender and of a pearl. Nine deliberate mistakes in that code, each caught.

- A pufferfish bobs twice in Horizon (`render.rs pufferfish_bob` and `aquatic.rs rotations`), once here, as its own comment quotes vanilla.
- A left-handed vex that charges raises the arm its sword is in; Horizon draws the sword on the left and raises the right one.
- A crouching player's eighth of a block is not in the fixture (Horizon moves the position).
- The fixture's white column under a hurt creeper: red wins in the picture on both sides.

Left out: 15 drowned half way into swimming and what the elder guardian eases (both eased here, tested in `test.sh`), and 8 spyglasses at the eye (`_entm_hand_at` has that hand).

Pillagers and piglins that load a crossbow and baby piglins that hold a loaded one are among the poses. By Rust's formulas on top of Horizon's bodies: 5 more: three pillagers and a grown piglin loading, and the same piglin with a loaded one. By hand: a rider's body at five head angles, in our own world and on a server; loading counted without an AI. Six deliberate mistakes were each caught.

`sh build/t_entmodel/spin.sh` (`test/t_entspin.s`, `test/spin_ref.py`): both boxes of 11 spinning players (pitch, partial ticks, age 1234, sneaking, gliding, swimming, dying, asleep with and without a bed) against matrices from Horizon's formulas, largest difference 5.6e-5; the Python side reproduces the three points of Horizon's own fixture for a spinning sleeper. 0 failures.

`sh build/t_entmodel/cart.sh` (`test/t_entcart.s`): a minecart lies as `_veh_cart_pose` says, in four places. `block.sh` aims a beam at a player who lies. Both were lost once when entmodel.s was joined from older pieces; both tests fail on that version.

`sh build/t_entmodel/swirl.sh` (`test/t_entswirl.s`; `test/t_swirl.s` against `test/swirl_ref.py`): the shell's 36 quads and their offsets; 7168 pixels of the shader, 0 wrong, largest difference 0.49 of 255. In the private game charged creepers and a wither at 100 health by day and night, checked by eye.

`sh build/t_entmodel/glow.sh` (`test/t_entglow.s`): silhouettes at the places of the drawn quads in the asked colour, invisible bodies, two in a frame, more than fit; the illusioner's four images whole, their wobble, the jump, half way and back against the formulas (2e-5 blocks), one puff a jump, once a minute. 0 failures.

`sh build/t_entmodel/reload.sh` (`test/t_entreload.s`, `test/reload_ref.py`): the same quads after a reload, nothing twice, a player's skin once more; then every picture of the game replaced by a made up one of 1 x 1, 128 x 128, 100 x 37, 1024 x 1024, 64 x 2048, 2048 x 64 and 96 x 96: all 137 types keep a picture, no two places overlap, each texel is the mean worked out in Python (0.5 of 255). 0 failures. No real pack was tried.

`sh build/t_entmodel/wings.sh` (`test/t_entwings.s`, expected matrices from `test/wings_ref.py`, which works them out from Horizon's formulas): both wings of 17 wearers (players at rest, crouching and gliding in seven ways for up to 30 ticks, zombie, small zombie, skeleton, piglin, stand and small stand), head and leg of the players, largest difference 1.3e-4 (the table of sines); invisible, empty stack, and who has no wings. 0 failures. `t_entskin` checks the rows of the picture that cape and wings use and that a cape leaves the armour where it is. Seen in the game: stands and zombies from both sides. Not seen: another player who glides.

`sh build/t_entmodel/trim.sh` (`test/t_enttrim.s`, `test/trim_ref.py`): 16 worn pieces, their layers in order with picture, colour and shine; every texel of the pictures equals one worked out in Python from the player's jar. 0 wrong. Seen in the game on stands, a zombie and a skeleton.

`sh build/t_entmodel/mask.sh` (`test/t_entmask.s`): the box in the hull against one worked out by hand (1e-5 blocks) for two directions, land, floating, under water by both rules, rafts, a cart, more boats than fit. 0 failures. The renderer's half is in `t_outline`: a mask before the camera changes no pixel. In the game a boat and a boat with a chest were dry inside, with the old build beside it full of water.

`sh build/t_entmodel/outline.sh` (`test/t_outline.s`, `test/outline_ref.py`): overlapping silhouettes behind a wall, 96 x 64 and 160 x 96 pixels, every pixel against the shaders' formulas worked out in Python: 0 wrong, largest difference 0.85 of 255. Metal's validation is on and silent.

In the private game: pig, cow, armor stand, sword and zombie in white, red and gold, through a wall; an illusioner that is hurt, its images glowing; an invisible pig with only its outline.

`sh build/t_entmodel/piston.sh` (`test/t_entpiston.s`): stone, grass and heads pushed and pulled in different directions, bases, the first and second half of the way, levels, air, magma, blocks that have arrived, falling gravel; place, shade, tint and light of every quad. 0 failures. In the game (offscreen): a sticky piston with two blocks and one that looks up, tick by tick out and back; checked by eye.


`sh build/t_entmodel/names.sh [client.s]` (`test/t_name.s`): the name functions of `client.s` with the real `score.s`: text, flags, the four visibilities, friendly invisibles, spectators, armor stands, a server's players by name. `sh build/t_entmodel/slot.sh [gui.s]` (`test/t_slot.s`): which pictures lie over each other in a slot, how many, in which order and colour, and unknown patterns; 0 failures with the patch, 24 without. It writes `build/t_slot/slots.png`, checked by eye. Bodies seen though invisible: `test/t_entmodel.s`, number of quads and their alpha; not looked at in a picture.

`sh build/t_entmodel/block.sh` (`test/t_entblock.s` against `test/block_ref.py`, a second implementation, same author and source): 126 cases of skulls, banners, pots, conduits, books, statues, frames, paintings and beams, 2057 quads, 0 failures, worst difference 0.000015 blocks. Also 11 cases of what shines and with which bits, and the flames' place. Three deliberate errors in the code (flame offset, tick factor, size bits) were each caught.

Shine, in the picture: `sh build/t_entmodel/beline.sh 6 8` renders the same scene with and without it, `glint_px.py` compares the difference with Horizon's formula: all 1770 pixels of a plain item, 221 of a tile, 829 of armour and 157 of a skin match within 1.6 of 255, and 4319 pixels that must not shine do not. `be0.png` ... `be8.png` were checked by eye, except the latest `be1.png`.

None of this has run in the game yet: blocks, frames, paintings, beam, shine, flames on the screen.

`sh build/t_entmodel/tag.sh` (`test/t_enttag.s`): 5 tags (camera turned and tilted, sneaking, with a score) and 20 rules of when they show, the plate of 6 item frames, one for each way they can look; 11 shadows with every quad's place, texture and opacity (steps, darkness, darkened sky, ambient light, barriers, babies, slime and pufferfish sizes). 0 failures, within 0.0003 blocks of `test/tag_ref.py` (same author and source again). `sh build/t_entmodel/tagline.sh` renders `tag0.png` through the patched renderer; checked by eye. Not yet seen in the game.

`sh build/t_entmodel/test.sh`: 1488 poses of 62 species against `test/entm_ref.py`, a second implementation in Python written from Horizon's Rust formulas, plus hand-computed values for guardian, drowned and ghast. 0 failures, worst difference 0.00053 blocks. The reference is by the same author and from the same source, so it catches slips, not a misread formula. Real fixtures from Horizon do not exist yet: `docs/oracle/entmodel.md` lists what to export, and which species have no number at all.

`sh build/t_entmodel/line.sh 0 1 2 3 4 5 6` renders the line-up to `build/t_entmodel/line0.png` ... `line6.png` through the patched renderer. Checked by eye only. With `gui.patch` applied as well, page 0 is byte for byte the same.

`sh build/t_entmodel/hand.sh`: 440 hand poses (both hands, left- and right-handed, swing, equip, sway, ten items in use) against `test/hand_ref.py`: 0 failures, worst difference 6e-7. The bare arm in that reference reproduces three matrices of vanilla's own PoseStack that Horizon has in its tests; the item poses rest on Horizon's formulas alone. Swing animation against the values of Horizon's test; swing durations, equip heights and view bob against values worked out by hand. Not covered by a number: charged crossbow, hurt tilt, death tilt.

`sh build/t_entmodel/handline.sh` renders 16 hands to `build/t_entmodel/hands.png` with a pig touching the camera behind them; `line.sh 7` shows shields, skulls and banners from outside. Checked by eye.

`sh build/t_entmodel/be.sh` (`test/t_entbe.s`): 13 signs of all four kinds, colours, outline, line width, distance, the bell's swing in four directions, lids, flames, light, shaking and clothes of hostile mobs. 0 failures, within 0.0002 blocks of `test/be_ref.py` (second implementation, same author and source). `sh build/t_entmodel/beline.sh` renders them to `be0.png` and `be1.png`; checked by eye.

In the running game (`build/sv/run.sh`, seed 42): 22 kinds of mobs summoned, burning ones by day, blaze and magma cube by night; checked by eye. Not seen there yet, because they need the calls above: hands, signs, bells, lids.

`sh build/t_entmodel/stand.sh` (`test/t_stand.s`): tags read and written back, sizes, first and second blow, each kind of damage, drops, a marker that nothing moves or hurts; 39 right clicks worked out by hand (answer, arm, slot, hand), the off hand, a cooldown. 0 failures; three deliberate errors were each caught. `test.sh` has the light of glow squids (9 values), of burning ones and of markers. In the private game five summoned stands were checked by eye.

`sh build/t_entmodel/spear.sh` (`test/t_entspear.s` against `test/spear_ref.py`, which first reproduces the numbers of Horizon's own `spear.rs` tests): 477 poses through the eyes and 658 from outside, players and mobs, held, charging, jabbing, both arms, swings of the server's lengths. 0 failures, worst 2.4e-6. Seven deliberate mistakes were each caught.

`sh build/t_entmodel/crystal.sh` (`test/t_entcrystal.s` against `test/crystal_ref.py`; `test/t_rays.s` against `test/rays_ref.py`): every corner of seven beams, up to 79 blocks long, and of the rays at eight moments, worst 1.8e-4 blocks and 1.5e-5 of a page; the shader with Metal's validation on: 3906 pixels with a ray and 4864 of a dissolving picture, 0 wrong, largest difference 0.49 of 255. Seven mistakes in the code and four in the renderer were each caught.

`sh build/t_entmodel/rope.sh` (`test/t_entrope.s` against `test/rope_ref.py`): 114 leads, every corner, colour and light: 28 kinds of mobs and boats at a knot, a camel in 13 moments of sitting down and standing up, big and small, 26 at both ghasts, players in 11 ways with both hands. 0 failures, worst 9.5e-7 blocks; the table with 3000 leads that come and go. Eight deliberate mistakes were each caught. Not seen in the game: nothing ties a lead there. Same author and source as the code.

`sh build/t_entmodel/stuck.sh` (`test/t_entstuck.s` against `test/stuck_ref.py`, the boxes from the model export): 600 last arrows or stingers for five ids, both arm widths and counts from 1 to 255, 12 parrots (head, tail, wing), who shows them; Dinnerbone, Grumm, a villager asleep, `jeb_` with the colours of Horizon's test. 0 failures, worst 4.8e-6. Six deliberate mistakes were each caught.

`sh build/t_entmodel/carry.sh` (`test/t_entcarry.s` against `test/carry_ref.py`): the corners of the block in a big and a small sulfur cube, of its shell and of a skull in it, of blocks on an antenna, in an enderman's arms and on a snow golem, of a captain's banner with its eight patterns; which sides are drawn; the block's light and its flashing before it blows up; the state an item places; the cracks at every threshold; Toast. 0 failures, worst 4.8e-7. Eight deliberate mistakes were each caught.

`sh build/t_entmodel/cage.sh` (`test/t_entcage.s` against `test/cage_ref.py`): 9 kinds of things in both spawners at 4 turns, diamonds and stone in stacks of 1 to 64 in a vault and over an ominous spawner; every corner is where Horizon's matrix puts the corner of the same thing drawn as an entity. 0 failures, worst 3.1e-6. The table: same data, other data, unknown ids, 70 spawners in a frame, another level, a world that was left. `trial.s` and `entsave.s` are stand-ins there. Of seventeen deliberate mistakes sixteen were caught, the last changes nothing (a second `Pos` wins).

`sh build/t_entmodel/disp.sh` (`test/t_entdisp.s` against `test/entdisp_ref.py`): 16 block displays with random matrices, also mirrored: which sides show, the middle of each, its shade; 17 texts: from which side they show, every corner of the background and the letters; 17 kinds of special models the same as in the world; colours without a level; items in 10 contexts; alignment, splitting, opacity, order, range at six view scales, shadow, outline. 0 failures, worst corner 9.5e-07 blocks. 33 mistakes made on purpose, all noticed. `sh build/t_display/display.sh` (`test/t_display.s` against `test/display_ref.py`): `display.s` alone. `python3 -B test/remote_display.py`: what a server says, by packets, numbers worked out by hand.

`sh build/t_entmodel/flight.sh` (`test/t_entflight.s`): items (40 diamonds, stone), an orb, an arrow and a trident to the player and to a mob, against the same thing drawn at the place worked out by hand. 0 failures, worst corner 2.38e-7 blocks. 20 mistakes planted: 18 noticed, the other two change nothing that can be seen.

`sh build/t_entmodel/food.sh` (`test/t_entfood.s` against `test/entfood_ref.py`): 17 rows of food on campfires, 66 of items on shelves, 24 of brushed sand and gravel (every side, every step, the light) and 5 where nothing may show, 19 dropped things, 17 of moving wind with 20 faces cut in two. 0 failures, worst corner 3.05e-6 blocks. 28 mistakes made on purpose, all noticed. `sh build/t_entmodel/dance.sh` (`test/t_entdance.s`): 11 checks of dancing, admiring, celebrating and shaking heads, 0 failures.

The elder guardian of `test.sh` is drawn at up to 30 ticks before as well: how tail and spikes ease comes from `guardian.rs tail_and_spikes`, the eye from `look_at`.

Not tested: frame time, more than one page of the line-up at once.

## Blocks that mobs carry (p7w.s)

| What | From |
|---|---|
| Sulfur cube | the stack in the chest slot (body): a block instead of the core, white while the fuse flashes, as bright as the block itself; a skull is worn. `EN_DATA0+8` is the fuse and one. The shell's quads come last: it is translucent and writes depth, so before this change it hid the core |
| Copper golem | `EN_DATA0+28`, the state of the block on its antenna, 0 none. `_entm_stack_state(const SK*) -> w0 state` makes it from the item in the saddle slot, with its `block_state` component. `remote.s` does with `bodies.patch`; in a world of our own whoever writes the golem |
| Enderman, iron golem, snow golem, mooshroom | as before, but without the sides seen from behind, which lay in the same plane; what an enderman or an iron golem holds is never red |
| Wolf armor | cracks below 95, 69 and 32 percent, from `SK_DAMAGE` of the chest slot |
| Raid captain | the banner in the head slot like any item there. Horizon's `banner_matrix`, for captains alone, leaves out the half turn of `translateToHead`, so its banner hangs before the face; and it lets the flag sway, where an item's flag is still. Here it hangs behind the head as a plain banner does in Horizon |
| Rabbit | one named Toast has its own coat |

Per frame, could be kept: the item query for what is in a sulfur cube, the block state of its stack.

## Crystal beams, the dying dragon (p7x.s)

| What | From |
|---|---|
| Beam of a crystal | `EN_EXTRA+4` says there is one, `EN_EXTRA+8` the block it goes to (dragon.s, or a server's data 8). A tube of eight sides, dark and thin at one end |
| Beam that heals the dragon | `_drg_healer(EN*)` in a world of our own; on a server the nearest crystal in its box grown by 32, looked for every 10 ticks (Horizon: one tick in ten, at random) |
| Rays | `EN_DEATHTIME` 1..200: up to 60 pyramids, `FP_RAYS`, drawn additively at the end of the entities. `rays.patch` |
| Dissolving | the dragon's alpha against `dragon_exploding`, `LAY_DISSOLVE`; the eyes stay |

The beam's clock is the dragon's age, Horizon's the client's ticks. Its picture repeats every 32 blocks; our pictures lie in one page, so the tube is cut there. Within a piece the picture lies a little differently than on Horizon's undivided side. Sounds, flames and particles of a server's dragon are not there. Per frame, could be kept: the rays' turns (they depend on nothing but the tick).

## Leads (p7y.s)

`_entm_leash(EN*, w1 id of who holds it, 0 nobody, -1 the own player)`, told once when it changes; `_entm_leashed(EN*) -> w0`. The holder may come later, and nothing has to be told when one of them goes: a row belongs to the mob's UUID, 1024 rows, those whose mob is gone make room. `rays.patch` tells what a server says.

The lead goes from the mob (`getLeashOffset` of every species, the camel's while it sits down and stands up, boats and rafts) to a knot, another mob's or boat's 0.7 of the eyes, a player's hand (standing, sneaking, swimming, gliding, spinning, left and right, the own one through the eyes); four straight ones when a ghast or happy ghast holds a horse, camel, sniffer or boat. Horizon draws none to **other** players, vanilla does, and so do we.

Who ties, pulls, breaks and saves a lead: `lead.s`. The happy ghast that holds one by four leads shows its ropes over the harness, a baby its own (`RopesLayer`): in a world of our own by this table, on a server by flag A. Horizon keeps them four ticks longer than the lead. The old angles of the own view count as moved along with the mouse, so turning by a boat or a server does not lag by half a tick. A lead is not outlined when its mob glows.

## Spawners, vaults, ominous item spawners (p7z.s)

| What | From |
|---|---|
| The mob in a spawner or trial spawner | `_trial_shown(BE*)`: its `SpawnData` and how far it has turned. A real entity, made by `_entsave_summon` from the `entity` compound without `Pos`, `UUID` and `Passengers`, in a level of its own where nothing ticks. Its size, color, age and equipment as saved. 0.53125 high at most, tilted by 30 degrees, no short way round (`display_pose`). The block's own light; no shadow, name, outline or flames |
| The item in a vault | `_trial_vault_item(BE*)`, as an item on the ground looks, up to five copies, turning the short way round (`vault_geometry`) |
| `ominous_item_spawner` | the item in `EN_STACK`, grows for 50 ticks, 40 degrees a tick, full light. The age is trial.s's `EN_EXTRA+8` in a world of our own, `EN_AGE` on a server |

Up to 64 mobs a frame, kept by place and level as long as their data is the same (one `memcmp` a frame each); `_entm_be_clear` drops them. What cannot be made is not tried again until the data changes. Within 64 blocks from the middle of the block (Horizon: from its corner). Horizon shows mobs only; here, as in vanilla, a boat or an arrow turns there too. A dragon in a spawner shares the neck's memory with one in the world: with both in view the neck of the real one is stiff. The `equipment` table of a `SpawnData` is not put on.

## Text, block and item displays (p8a.s, `src/display.s`)

`display.s` knows what a display is: its tags in a save, its data from a server, how it glides and changes shape (`_disp_*`, listed at its top). `_entm_build` asks it with `_disp_shown` and draws. Ported from `text_displays.rs`, `text_display.rs`, `minecarts.rs`, `persist/display.rs`, `math.rs`.

- **Block**: `block_model_vertices` with model seed 42 (a place whose seed is 42 is given to `_model_quads`) plus the block's own light, the special models of `has_special_model` (chests and shulker boxes shut, a bell at rest, skulls, banners, pots, conduits, enchanting tables, statues; no words on signs, no book on lecterns). Biome colours without a level: foliage 48B518, dry foliage 5C3C32, lily pad 71C35C, grass from the middle of the packs' `colormap/grass.png`, water none. Minecarts, falling blocks and blocks in hands use the same colours now.
- **Item**: half a turn round, in the context asked for. `none` is the model as it is.
- **Text**: split at `line_width`, aligned, from behind nothing. Solid letters go to `FP_ENT`; the background, faint letters (opacity 26 to 254) and all of a see-through text go to `FP_FLAT` and `FP_TAGS`, after shadows and names, in the order in which the displays came. What is fainter than 0.1 is left out, as the shader would. A text lies 2^-16 of its distance nearer to the camera, in place of `TEXT_POLYGON_OFFSET`.
- Light: `brightness`, or the world's at the display. Outline: `glow_color_override` before the team's, none around texts. Shadow: `shadow_radius` up to 32, `shadow_strength`. Distance: `view_range` times 64 times the option entity distance times render distance / 8 (1 to 2.5).
- A mirrored matrix keeps Horizon's shading; the faces are not turned round.

`build/patches/display.patch` (`play.s`, `remote.s`, `main.s`) wires it, `build/patches/display-test.patch` gives `test/t_remote.s` the command `disp`.

Missing:

- End portals and gateways as blocks. Horizon shows them. The pass for portals (`beams.inc`, `portal_vs`) draws upright boxes only; a display may be turned and stretched, so it needs a matrix per portal in `gfx.s` and `world.metal`.
- See-through blocks (glass, ice) of several displays blend in the order of the entity list, not in that in which they came. It shows only where two of them overlap.
- An item model that a resource pack makes random: the first one. No item of the game has such a model.
- `width` and `height` are read, saved and handed out but cull nothing: nothing of an entity is culled here. `client.s` leaves out all entities beyond 128 blocks, whatever `view_range` says.
- At most 512 texts with something that blends, 16384 quads of them, 256 lines a text, 1024 quads a line.
- Selectors, scores and `nbt` in a text that comes from a save stay unresolved: `compres.s` wants a command's source.
- What rides a display sits where the display belongs, not where it glides just now. `_disp_seat` would tell.
- Guests in a world of our own see none: `serveent.s` does not send their data.
- `/data` that changes nothing but the item starts no new way from the old shape to the new.
- A display in a spawner is not drawn (Horizon: only mobs).

## Fishing hooks (p8b.s)

| What | From |
|---|---|
| The hook | `fishing_bobber`: half a block wide, turned to the camera, lit as the block it is in, `EN_OWNER` whose it is |
| The line | `_entm_lines(FP*, s0 the option fov in degrees, s1 width / height)` once a frame after the block outline: 16 black pieces for each hook, behind what `FP_LINES` holds already. From the rod's end: the own one through the eyes (swinging, left and right, both hands), the own one from outside, others' (standing, sneaking) |
| The rod | is cast while `_fish_of(id)` knows a hook, in the hand that holds it, in first person too |

`_entm_lines` needs `build/patches/fishline-main.patch` in `main.s`: without it the hooks are there, the lines not. The line is as thick as the block outline, `max(2, height / 480)` pixels (Horizon: `max(2.5, width / 1920 * 2.5)`, for both), and has no fog. Horizon draws a rod in the off hand uncast in first person, vanilla and we do not. The slots of the inventory show the rod uncast.

## Food on campfires, items on shelves, what brushing brings out (p8c.s)

| What | From |
|---|---|
| Suspicious sand and gravel | the saved `item`, out of the side `blkgame.s _bg_hitdir(BE*)` names, 0.075 further with every step of `dusted`, in the light of the block on that side (`brush.rs brushable_geometry`) |
| Campfire, soul campfire | `BE_ITEMS` 0 to 3, in the display context "fixed", turned with the block (`campfire.rs campfire_geometry`) |
| The 13 shelves | `BE_ITEMS` 0 to 2, left to right as seen from the front, context "on_shelf"; `align_items_to_bottom` from `BE_RAW` (`shelf.rs shelf_geometry`, `shelf_owner_yaw`). A compass on a shelf points from the block's middle |

Nothing is kept between frames: every such block near enough is made anew each frame, as other block entities are.

A decorated pot wobbles by the block event (1, 0 or 1). `blkgame.s` and `blocktick.s` send it, with its dust (`test/e2e_handuse.py` looks at it).

The wind of a breeze moves along u by 0.02 a tick, that of wind charges by 0.03 (`render.rs` `BREEZE_WIND_SCROLL`, `WIND_CHARGE_SCROLL`). Faces that cross the picture's edge are cut in two, as vanilla's repeating texture looks; Horizon bends them.

Dropped skulls, chests, banners, shields and other things drawn by code were measured as if they were empty: they lay too low, and stacks of them were laid out as flat items. `Litem_box` now measures them too.

## What is picked up flies to who takes it (p8d.s, `src/inc/take.inc`)

`entities/pickups.rs` and `interface/item_draw.rs pickup_item_geometry`: an item, orb, arrow or trident is drawn for three more ticks on its way to halfway up the taker's eyes, (age/3)² of the way, without shadow, name, flames or glow, up to 64 blocks away, and only in the dimension it was taken in.

- `_entm_take(const EN *taken, w1 taker's network id, 0 = the player at the screen, const SK *stack or 0, w3 how many, not used)`: in `_take_fn` after `_entm_init`. Before the record changes or goes; `stack` is what it held when its own is already changed. Nothing flies to a taker nobody knows.
- `_entm_flights(FP*, EV *buf, w2 quads that fit, x3 LVL* of the camera, s0 partial tick, x4 const EMC*) -> w0 quads`: every frame. `_entm_be_tick` ages them, `_entm_be_clear` forgets them.
- `take.inc`: the macros for whoever takes something. `TAKENBY item, mob, count, stack` with the sound, `TAKENME item, stack` for the player whose turn it is, `TAKEN` and `TAKEPOP` for one half each. They go through `_take_fn` and `_take_pop` (`itement.s _itement_pop`), so no test needs a stand-in.
- Callers: `itement.s` is live. The others are patches: `take-client` (draws them), `take-alive` (arrows and tridents, with their sound; a creative player now takes what does not fit), `take-land` (sulfur cube, fox, panda, piglin), `take-mobs` (mobs' gear, villagers, a raider taking the banner), `take-water` (allay, dolphin), `take-serve` (guests hear of mobs and arrows too; on a server the packet makes the flight and the sound).
- In the game (`test/e2e_pickup.py`, 0 failures, on a build with the patches): blocks, arrow, trident and orb by the player; fox, panda, villager, piglin, zombie, sulfur cube and dolphin with the right taker and count. A guest in a two-player run. Not tried in a game: the allay (module test only) and the raider with the banner.

## What only a server says

| What | From |
|---|---|
| A lit TNT that looks like another block | `EN_DATA0+8`, its state; 0 is TNT. In a world of our own `entsave.s` keeps `block_state` but does not write it there |
| A minecart's block 0 high | `EN_DATA0+12` = 0x80000000; 0 is "not told" |
| A cat on somebody who sleeps lies 0.15 higher | a sleeping player, also the own one, in the box two blocks around the cat (`cat_lying_on_sleeper`). Looked for at every draw of a cat that lies; once a tick would do |

Checked by `test/t_entrest.s` (`sh build/t_entmodel/rest.sh`); hooks and lines by `test/t_entfish.s` against `test/fishline_ref.py`, 13 cases, worst corner 1.6e-5 blocks, 28 of 29 planted mistakes found (the last changes nothing one can see).

## Simplified or missing

- What flies to its taker keeps the light of where it was taken; Horizon reads the light again along the way. At most 128 at a time. On a server, a pickup of something this client does not know makes no sound; Horizon plays it at the player's eyes. A guest is not told of what is taken in the very tick it appears; Horizon sends that too.
- Food on campfires, items on shelves and what sticks out of brushed sand are left out beyond 64 blocks from the block's middle, in Horizon from its corner.
- First person: a use by items that block but are no shield. An item whose components change its attack animation, its use or its delay (`swing_animation`, `kinetic_weapon`): spears are known by their names.
- Falling blocks do not know where they started: a sand or gravel block can turn a quarter when it lands.
- Outline: the key that lets spectators see all players glow (not bound by default). 4096 quads a frame. Flames have none; Horizon gives burning arrows and thrown items one around their flames.
- Conduits: particles. The enchanting table's book looks only at the own player, not at others.
- A painting has one light for all of it, not one per block. Variants only a server knows.
- Guardian: bubbles along the beam; its eye looks at the camera, not at the target.
- End portals, end gateways, beacon beams.
- Wings from an item's own `equippable` component, a skin's own elytra picture.
- Biome tint of block items. A quick-charged crossbow in a mob's hand is drawn at the pace of a plain one.
- Stuck arrows and stingers: a limb that a mod bends (Horizon's split limbs). Shoulder parrots: nobody lands there in a world of our own yet.
- A name in colours does not turn or colour its mob on a server. An animal skull on a walking mount moves its jaw with the wearer's steps, not the mount's.
- Horses rear and graze without easing.
- Signs: the outline of a character no font has; a spyglass does not carry the outline further than 16 blocks.
- Bells: the resonance with raiders, its particles and glow. Shulker boxes do not push what stands on them (that is the level's).
- Name tags: right-to-left text, the attributes name_tag_distance and below_name_distance, a mannequin's description, the name of an item in a frame.
- Shadows: the scale attribute. At most 4096 quads of shadows, 2048 of names a frame.
