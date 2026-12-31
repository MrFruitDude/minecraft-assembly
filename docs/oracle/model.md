# Fixtures wanted by model.s

Output into `build/fixtures2/`. Little-endian, floats as raw bits, no header, fixed-size records. Source: the player's 26.4.1 jar and Horizon's registry. Nothing goes into the repo.

## mdl_quads.bin
Every quad of every distinct (model, x, y, z, uvlock) named by any block state variant or multipart part, baked with `bake_block_model(&library.resolve(model), BlockModelTransform::new(turns, uvlock))`, in the order it returns.
Record, 192 bytes: `char model[80]` (without `minecraft:`, NUL padded); `u32 rot` (x*16+y*4+z quarter turns); `u32 uvlock`; `u32 index`; `u32 count` (quads of this bake); `f32 pos[4][3]`; `f32 uv[4][2]`; `u8 cull` (Direction, 255 none); `u8 facing`; `i8 tint_index`; `u8 shade_direction` (override or facing); `u8 light_emission`; `u8 layer` (0 solid, 1 cutout, 2 translucent, from `face_transparency`); `u8 partial`; `u8 cubic` (bit 0 `cubic(false)`, bit 1 `cubic(true)`); 8 bytes 0.
A bake with no quads: one record with count 0.

## mdl_select.bin
For every block state id and each of the positions (0,0,0), (1,64,1), (-1,-60,5), (123,70,-456), (-30000000,319,29999999): the selected variants (`Selection` in `blockstate/choice.rs`, seed from `position_seed`).
Record, 32 bytes: `u32 state`; `u32 position index`; `u32 parts`; `u32 quads` (sum over the parts); `u64 hash`; `i16 offset[3]` (`offset_at` times 256, rounded to nearest, ties away from zero); `u16 0`.
hash: FNV-1a 64 over, for each part in order, the model name bytes (without `minecraft:`), one byte rot, one byte uvlock.

## mdl_particle.bin
Per state id, 80 bytes: the particle sprite's name without `minecraft:`, NUL padded.

## mdl_item.bin
For every item id, plain stack, no owner, no level, displays gui, ground, firstperson_righthand, thirdperson_lefthand: every resolved layer.
Record, 176 bytes: `u32 item`; `u32 display` (index in `DISPLAY_CONTEXTS`); `u32 layer`; `u32 layers`; `u32 kind` (0 model, 1 missing, 2 special); `u32 quads`; `f32 matrix[16]` (column-major, `layer_matrix`); `u32 tints[8]` (0xffffffff where unset); `u32 block_light`; `u64 hash` of the positions' and UVs' raw bits (FNV-1a 64; quad order as baked, for flat items only the first two quads of each sprite layer); 44 bytes 0.
