# Mesher and block models

For the agent that writes `src/model.s`. The layouts are in `src/inc/contract.inc` (MQ, BQ). The mesher owns light, occlusion shade, face culling and the vertex buffers. The model module owns shapes, textures and variants.

## What the mesher calls
`_model_quads(w0 state, w1 x, w2 y, w3 z, MQ *out)`: fills `out` with the quads of that state at that world position. Called from worker threads, many at once, several thousand times per section. So: no locks, no allocation, no string lookups, and everything it points to stays valid and unchanged for the life of the process. x, y, z are only for picking weighted variants and for the `SF_OFFSET` jitter. `out` is not cleared before the call.

MQ (272 bytes):
| field | type | meaning |
|---|---|---|
| MQ_RUNS | u32 | number of runs, 0..16. 0 draws nothing |
| MQ_FLAGS | u32 | reserved, write 0 |
| MQ_OFF | i16[3] | added to every vertex, 1/256 block (the jitter of flowers and grass) |
| MQ_RUN0 | {const BQ *quads, u64 count}[16] | a plain model is one run, a multipart model one run per matching part |

BQ, one baked quad (48 bytes):
| field | type | meaning |
|---|---|---|
| BQ_POS | i16[4][3] | corners in 1/256 block from the block's lower north-west corner. May lie outside 0..256 |
| BQ_UV | u8[4][2] | 1/8 texel, 0..128, already rotated and uv-locked |
| BQ_FACE | u8 | FACE_*: the side the light and the occlusion come from |
| BQ_CULL | u8 | FACE_* of the neighbour that can hide the quad, or 255 |
| BQ_LAYER | u8 | RL_OPAQUE, RL_CUTOUT, RL_TRANS |
| BQ_TINT | u8 | TINT_*, 0 for none. New values may be added after TINT_SPRUCE |
| BQ_TILE | u16 | bits 14-15 texture array, low 14 bits layer. The mesher copies all 16 bits to MV_LAYER |
| BQ_FLAGS | u8 | BQF_*, and in bits 5-7 the FACE_* to shade with (MV_FACE) when BQF_SHADE is set |
| BQ_EMIT | u8 | the model's `light_emission`, 0..15: the least block light on the quad |

Flags: `BQF_SHADE` 1 = shaded by direction (`shade: true`), else the quad is drawn as FACE_UP. `BQF_AO` 2 = smooth light and occlusion (`ambientocclusion` true and the state emits no light), else flat light. `BQF_EDGE` 4 = the quad lies in the plane of the block's side BQ_FACE, so light is read from the neighbour, else from the block's own cell.

Corner order: counter-clockwise seen from outside, starting like the cube templates in `mesher.s` (`BF`), which follow Horizon's `bake.rs`. The mesher may start a quad one corner later so that the split follows the brighter diagonal. A plane seen from both sides is two quads.

## Switching it on
`_mesh_set_models(fn or NULL, w1 mode)`, main thread, before the first section is meshed:
- mode 0: built-in shapes only. This is the default. Other states of the 50 first blocks get the closest shape, other blocks a plain stone cube when they are `SF_SOLIDRENDER`, else nothing.
- mode 1: `fn` draws the states without a built-in shape.
- mode 2: `fn` draws every state except air and fluids.

`main.s` calls `_mesh_set_models(_model_quads, 2)` once the baker is ready. The switch is per state (byte `FS_RENDER` of `_st_fast`), so a single state can be moved over for a test: write `RID_MODEL` there.

## What the mesher does with a quad
1. Culling. Hidden when BQ_CULL is a face and `_st_hides(state, neighbour state, face)` says so: the neighbour's occlusion face covers this block's, or both are the same see-through block (glass, ice). Shapes come from `ST_OUTL`.
2. Light. BQF_AO: Horizon's smooth light for BQ_FACE, interpolated to each corner's place on that face. Otherwise one light value for the quad.
3. Vertex: position + MQ_OFF, BQ_UV as it is, in 1/8 texel (`MVF_FINE_UV`; the built-in shapes and fluids count whole texels, without that flag).
4. Tint. `BQ_TINT` becomes a colour here, not in the shader. A quad has one: its red, green and blue lie in `MV_TINT` of its vertices 0, 1 and 2 as stored (255 in vertex 3), so a vertex still has 16 bytes. The shader reads them at `id & ~3`. Fixed tints come from a table, biome tints from a 16x16 layer that `_mesh_set_tints`' function fills when the first block of a section asks for it (src/biomecol.s, see API.md).

Fluids stay with the mesher, also the water in waterlogged blocks (drawn as a full source for now). Block entities with `ST_RENDER` 2 have no quads here.

## Limits
Up to `MESH_MAXQ` quads per block and buffer (128). A model with more is cut off. `t_mesher.s` tests this path with a stand-in for `_model_quads`.
