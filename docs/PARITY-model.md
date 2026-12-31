# Block and item models (`src/model.s`)

Reads block states, models, item definitions and textures from the player's jar at start, bakes them and keeps the result in memory only. Ported from `horizon-assets/src` (blockstate, bind, choice, model, resolve, bake, animation, item_model, item_bake, math) and `horizon-client-render/src` (models/catalog.rs, sprites.rs, mesher.rs tint table).

Status is at the end. The constants below are defined inside `model.s` behind `.ifndef`, so the lead can move them to `parity.inc` unchanged.

## Start
| Function | Meaning |
|---|---|
| `_model_init(void)` -> 0 or -1 | Main thread, once, after `_pack_open`. Finds the jar with `_assets_open`, maps it, bakes everything |
| `_model_init_zip(const u8 *zip, u64 len)` -> 0 or -1 | The same from any archive in memory (tests) |

Everything else is MT after init, takes no lock and allocates nothing.

## Blocks
`_model_quads(w0 state, w1 x, w2 y, w3 z, MQ *out)` as the mesher wants it (`PARITY-mesh.md`): up to 16 runs of baked quads. Weighted variants are chosen by position like Horizon; `MQ_OFF` is the plant jitter. Returns the run count in x0.

MQ, 272 bytes: `MQ_RUNS` 0 u32, `MQ_FLAGS` 4 u32 = 0, `MQ_OFF` 8 i16[3] in 1/256 block, `MQ_RUN0` 16 {const BQ *quads, u64 count}[16].

BQ, 48 bytes:
| Field | Offset | |
|---|---|---|
| BQ_POS | 0 | i16[4][3], 1/256 block |
| BQ_UV | 24 | u8[4][2], 1/8 texel of a 16-texel tile, 0..128 = the whole tile, whatever its real size |
| BQ_FACE | 32 | FACE_* the quad faces (light, occlusion) |
| BQ_CULL | 33 | FACE_* or 255 |
| BQ_LAYER | 34 | RL_OPAQUE, RL_CUTOUT, RL_TRANS |
| BQ_TINT | 35 | TINT_*, see below |
| BQ_TILE | 36 | u16 tile id, see Tiles |
| BQ_FLAGS | 38 | BQF_*, and the shade direction in bits 5..7 |
| BQ_EMIT | 39 | 0..15 |
| | 40 | 8 bytes, 0 |

Flags: `BQF_SHADE` 1 (clear when the quad is shaded like a top face), `BQF_AO` 2, `BQF_EDGE` 4 as in PARITY-mesh.md. `BQF_PARTIAL` 8: the quad does not cover its whole face (Horizon's `QuadShape::partial`). `BQF_FLAT` 16: it lies in one plane parallel to BQ_FACE; a state with a full collision shape reads light from the neighbour for these too (`cubic(true)`).
**Shade direction**: `flags >> 5` is the FACE_* to shade with. It differs from BQ_FACE for 353 elements in 26.4 (plants: up; 16 elements: north). Use it instead of BQ_FACE for the directional shade.

Tints after `TINT_SPRUCE` (5). A quad only gets a tint when its model gives it a tint index the block has a colour for.
| Value | Name | Colour |
|---|---|---|
| 1, 2, 3 | grass, foliage, water | from the biome |
| 4, 5 | birch, spruce | fixed |
| 6 | `TINT_DRYFOLIAGE` | from the biome |
| 7 | `TINT_STEM_ATT` | attached melon and pumpkin stems |
| 8 | `TINT_LILYPAD` | fixed |
| 16..31 | `TINT_REDSTONE` + power | fixed |
| 32..39 | `TINT_STEM` + age | fixed |
`_model_tint_rgb(w0 tint)` -> 0xRRGGBB for fixed tints, -1 for biome tints, 0xffffff for 0. Tall plants take the grass colour of their own cell.

`_model_particle(w0 state)` -> tile id for break particles. grass_block particles are not tinted (Horizon).

## Tiles
A tile id is a u16: bits 15..14 = array, bits 13..0 = layer.
| Array | Side | Contents |
|---|---|---|
| 0 | 16 | `block` atlas, 16x16. Layer 0 is the missing texture |
| 1 | 16 | `item` atlas, 16x16, with the generated trim overlays |
| 2 | 64 | every other size of both atlases |
Two 16-texel arrays because block and item sprites together are about 2,100 and a Metal array holds 2,048 layers. **Other sizes**: each frame is stretched to 64x64 by nearest texel, each axis on its own, so UVs stay 0..1 and nearest filtering shows the original texels. That is lossless for the 32x32, 32x16, 64x32 and 64x64 textures of 26.4. In the shader: `id >> 14` picks the array, `id & 0x3fff` the layer.

| Function | |
|---|---|
| `_model_tiles(u32 counts[3])` -> total | layers per array (counts may be NULL) |
| `_model_tile_rgba(w0 array, u8 *out)` | all layers of an array, RGBA8, first frame of animated ones |
| `_model_tile_find(cstr)` -> id or -1 | `block/water_still` or `minecraft:item/apple`. Slow, for init |
| `_model_tile_info(w0 id)` -> const TI* | name, transparency, mipmap rule |
| `_model_animate(w0 tick, fn, ctx)` -> updates | calls `fn(ctx, w1 id, const u8 *rgba, w3 side)` for every tile whose image changes at this tick. One thread at a time (it mixes frames in one static buffer). Call it once per game tick; tick 0 draws all |

TI, 32 bytes: `TI_NAME` 0 cstr without `minecraft:`, `TI_FLAGS` 8 u32 (1 opaque, 2 has partly transparent texels, 4 animated), `TI_MIP` 12 u32 (0 auto, 1 mean, 2 cutout, 3 strict_cutout, 4 dark_cutout), `TI_BIAS` 16 f32 alpha_cutoff_bias, `TI_W` 20 u16, `TI_H` 22 u16 real frame size.

## Items
`_model_item(w0 item, w1 display, const IQ *q or NULL, IL *out, w4 cap)` -> layers. NULL q = a plain stack with no level known (`context_dimension` then has no value). Displays: 0 third person left, 1 third person right, 2 first person left, 3 first person right, 4 head, 5 gui, 6 ground, 7 fixed, 8 on_shelf, 9 none.

IL, 160 bytes, one layer:
| Field | Offset | |
|---|---|---|
| IL_QUADS | 0 | const QD* |
| IL_COUNT | 8 | u32 |
| IL_KIND | 12 | u32 0 model, 1 missing model, 2 special (block entity renderer) |
| IL_MAT | 16 | f32[16] column-major: display transform times the definition's own. Apply to QD_POS |
| IL_TINTS | 80 | u32[8] ARGB by QD_TINT, white when unset |
| IL_LIGHT | 112 | u8 1 = `gui_light: side` |
| IL_NFLAT | 113 | u8 sprite layers of a flat item, 0 = not flat |
| IL_PARTICLE | 114 | u16 tile |
| IL_FLAT | 116 | u16[5] tile of each sprite layer: enough for a 2D icon |
| IL_SPECIAL | 128 | cstr type (`chest`, `banner`, ...) or 0 |
| IL_SPARG | 136 | cstr its `texture`, `kind` or `color`, or 0 |
| IL_SPARG2 | 144 | cstr its `pose`, or 0 |

QD, 96 bytes, exact floats: `QD_POS` 0 f32[4][3] in blocks, `QD_UV` 48 f32[4][2] 0..1, `QD_TILE` 80 u16, `QD_CULL` 82 u8, `QD_FACE` 83 u8, `QD_TINT` 84 i8 (-1 none), `QD_SHADE` 85 u8, `QD_FLAGS` 86 u8 (BQF_*), `QD_LAYER` 87 u8, `QD_EMIT` 88 u8. Flat items: front, back, then the thin sides.

IQ, 96 bytes, what a definition can ask about the stack and its holder (0 = plain):
| Field | Offset | |
|---|---|---|
| IQ_FLAGS | 0 | u32: 1 using_item, 2 broken, 4 fishing_rod/cast, 8 has the component asked for (lodestone tracker), 16 damaged, 32 selected, 64 carried, 128 view_entity |
| IQ_CHARGE | 4 | u32 0 none, 1 arrow, 2 rocket |
| IQ_PULL, IQ_USETICKS, IQ_USECYCLE | 8, 12, 16 | f32: crossbow pull; ticks used so far; use ticks left. `use_cycle` takes its `period` from the definition itself, and `use_duration` with `remaining` also reads IQ_USECYCLE |
| IQ_COMPASS, IQ_TIME | 20, 24 | f32 needle and clock, 0..1 |
| IQ_DIM | 28 | u32 as LVL_DIM |
| IQ_TRIM | 32 | cstr trim material (`minecraft:gold`) or 0 |
| IQ_BSTATE | 40 | cstr value of the asked block_state property or 0 |
| IQ_COLOR | 48 | u32 ARGB for dye, potion and firework tints, 0 = the default. Team, custom model data and constant tints ignore it |
| IQ_SELITEM | 52 | u32 bundle's selected item id, 0 = none |
| IQ_DATE | 56 | u32 month * 100 + day, for the Christmas chests |
| IQ_DAMAGE, IQ_COUNT | 60, 64 | f32 damage and count, as the definition's property wants them |

**Special layers** (`IL_KIND` 2: chests, shulker boxes, banners, shields, skulls and others, 62 items in 26.4): IL_COUNT is 0 and IL_QUADS NULL. The block entity renderer draws them from IL_SPECIAL and its arguments with IL_MAT; light and particle come from their base model.
Air has no layers. A bundle's `selected_item` is looked up one level deep, as a plain stack. At most 8 tints per layer.

## Tests
`sh tools/t.sh model assets pack font`, about 2 s. Needs the player's jar and `build/pack`; prints SKIP for what is missing.

`_model_bake(cstr model, w1 rot (x*16+y*4+z quarter turns), w2 uvlock, QD *out, w4 cap)` -> quads or -1 is for tests. It works only while the sources are kept: set the byte `_model_keep` to 1 before init.

`test/model_ref.py` is a second implementation, written from the Rust sources and not from `model.s`, with numpy's 32-bit floats. It writes `build/t_model/ref_*.bin` (never the repo):
`uv run --no-project --with pillow --with numpy python3 -I test/model_ref.py blocks|items|tiles JAR PACK build/t_model` (three parts, run side by side, about 11 s).
`test/model_sheet.py build/t_model blocks|0|1|2|3` draws contact sheets from what the test dumped.
The Horizon recordings asked for in `docs/oracle/model.md` are read from `build/fixtures2/mdl_{quads,select,particle,item}.bin`.

## What the mesher and shader must change
`PARITY-mesh.md` and this file differ in two places; `build/mig/src/mesher.s` follows the former.
1. **Three arrays.** `BQ_TILE` is not a plain layer. The mesher already carries all 16 bits to `MV_LAYER`; `world.metal` samples one array with it. It must pick the array by `layer >> 14` and use `layer & 0x3fff`. Block states use arrays 0 and 2, never 1. Array 2: signs, hanging signs, shelves, the straw bed, dried ghast and shelf mushrooms (31,336 of 487,562 quads over all states).
2. **Shade direction.** Where `BQF_SHADE` is set, `MV_FACE` must be `BQ_FLAGS >> 5`, not `BQ_FACE` (mesher.s, `Four vertices without light`). Light and occlusion stay with `BQ_FACE`.
After a failed `_model_init` every state has zero quads: call `_mesh_set_models` only when it returned 0.

## Status
**Equal to Horizon's recordings** (`build/fixtures2/mdl_*.bin`, written by `tools/oracle2`):

| File | Compared |
|---|---|
| mdl_quads | a sample of 1,163 bakes, 11,783 quads: positions and UVs bit for bit, all other fields |
| mdl_select | 40,972 lookups over all 37,840 states (one position for a state that looks the same at all five): chosen variants, quad count, jitter |
| mdl_particle | all 37,840 states. 218 have another name for the same picture: Horizon keeps still pictures with equal texels and mipmap settings on one layer and the recording names the first. The test accepts that only when both are still and their texels, size, flags and mipmap settings are equal |
| mdl_item | every item as a plain stack, `gui` and one of three other displays, 3,404 layers: kind, quad count, matrix (as numbers), tints, light, geometry bits. Of sprite items with one layer only the fronts and backs are in the hash; the ten items with two sprite layers are hashed with their thin sides |

Not in the recordings, so only equal to `model_ref.py`: the rest of the bakes, tile images and animation, item queries other than a plain stack, the other displays, the sides of one-layer sprites. A misreading of the Rust source shared by both would not show there. The table below is against `model_ref.py`.

| Checked | Result |
|---|---|
| Init, everything, fastest of five | about 70 ms |
| Bakes | 8,095 with 81,908 quads: positions and UVs bit for bit, all other fields equal |
| `_model_quads` | 37,840 states at 5 positions, 2,438,290 quads equal, jitter equal |
| `_model_particle` | 37,840 states equal |
| `_model_item` | 1,686 items, 18,756 layers over 4 queries and several displays equal |
| Tiles | 2,231 sprites: image, flags, mipmap rule, size equal |
| Animation | 56 tiles at 12 ticks, 519 images equal |
| Broken and odd input | 37 state lookups and 20 items, hand-written: absent, cut or refused files, cycles, missing models, no matching case. Each gives what the Rust source says (missing cube or no quads). A non-archive or cut archive: -1, then no quads, layers, tiles or updates |
| Threads | 64 parallel jobs, 5,406 states and items each, same answers |
| Fixed tints | 16 values worked out from the formulas in mesher.rs |
| By eye | 127 states and all 1,686 items: nothing wrong seen, no item on the missing model |

| Largest state | 59 quads (`MESH_MAXQ` is 128) |

**Values from Horizon's own tests, hard-coded in `t_model.s`**:
- item_bake.rs: a sprite with 3 of 4 opaque texels bakes to 8 quads, one with 1 or 4 to 6; a cyclic model is six quads of the missing sprite; an unknown sprite leaves the quads and gives the missing particle.
- resolve.rs: `ground` display 0.125 up at half size; twenty aliases and twenty parents deep; emission 6 from the element and 11 from the face.
- math.rs: `{angle, axis}` quarter turn about z.
- sprites.rs: frames at ticks 0, 7, 8, 10 to 14 and 29 of an uneven clip; blends of 0, 250 and 750 thousandths at ticks 0, 1, 3, 4, 5, 8; the same clip without blending.

**Simplified**
- `_model_quads` rounds: positions and jitter to 1/256 block (12,686 of 81,908 quads move, by at most 0.0020 block), UVs to 1/8 texel (32 quads, at most 0.019 texel). The mesher rounds UVs on to whole texels: 3,612 quads, up to half a texel. `_model_bake` and `_model_item` keep the exact floats. The comparison of `_model_quads` rounds both sides, so it does not show this.
- Frame mixing is rounded to nearest on the CPU; Horizon does it on the GPU.
- Tiles of other sizes are stretched to 64x64. No mipmaps are made here; TI has the rule.
- The Mat4 identity and translation shortcuts are left out: only the sign of a zero differs.
- Compass and clock wobble, pull, trim and the like are the caller's, through IQ.
- `custom_model_data`, `main_hand`, `extended_view`, `keybind`, `component`, `cooldown`, `bundle/fullness` always answer false, none or 0.

**Missing**
- NeoForge model loaders, `fluid_container` and registered types; `filter` and `unstitch` atlas sources (this jar's `blocks` and `items` atlases have none). Resource packs: docs/PARITY-respack.md.
- Item transforms given as 16 numbers whose last row is not 0 0 0 1 are untested and may differ. The NeoForge root `transform` of a model is not read.
- Enchantment foil, `oversized_in_gui`, `swap_animation_scale`, `hand_animation_on_swap` are not exported.
- An item's model is assumed to have the item's own name (true for the default component; a stack's `item_model` is not read).

**Limits**: 32 parents, 64 texture references, 64 values per property, 16 runs per state, 4,096 quads per model, 2,048 layers per array.
