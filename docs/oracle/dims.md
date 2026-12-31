# Oracle request: ground and decoration of the Nether and the End

For the Nether and End in the game (`docs/PARITY-netherend.md`). Until now their finished terrain is compared on 3 and 2 chunks only, and no decorated chunk of theirs. Files go to `build/fixtures2/`. Little-endian, no header, pad bytes 0, never commit them. **Everything here can come from the program that already writes `wg_blocks.bin` and `fc_chunks.bin`: only the chunk list is new.** All files together about 26 MB. Deliver in this order.

No structures, no blender. `dim`: 1 nether, 2 end. The dimension's own height (0/256), as in `docs/oracle/worldgen.md`.

Chunks:
- **List L**: the 23 entries `[dim, seed, cx, cz]` of `test/dim_chunks.json`. They hold every biome, every block the features place, the obsidian spikes, the arrival platform and two gateways.
- **Grid G**: seeds 42 and 1234; nether cx, cz in {-27, -18, -9, 0, 9, 18, 27} (49 chunks), end cx, cz in {-130, -65, 0, 65, 130} (25 chunks).

## 1. `dm_chunks.bin`, variable: decorated chunks of list L
Format and rules of `fc_chunks.bin`, case A (`docs/oracle/features.md` 5): a fresh 3x3 of terrain, decorate only the centre; the difference from the terrain. States index `dm_states.bin` (128 bytes each, as `wg_states.bin`).

## 2. `dm_ground.bin`, 131104 bytes: the finished terrain of L and G
i64 seed; i32 dim, cx, cz, min_y, height, 0; u16 state[65536], index `(y - min_y)*256 + (z&15)*16 + (x&15)`. Stage 3 of `wg_blocks.bin`: the fused path, with surface, carvers, lava and bedrock. States index `dm_states.bin`.

## 3. `dm_biomes.bin`, 3104 bytes: the biomes of L and G
As `wg_biomes.bin` with its names in `dm_biome_names.bin` (64 bytes each).

## 4. `dm_podium.bin`, 32 bytes: the place of the exit portal
Optional, after the rest. For L's chunk (0,0) of the end and both seeds, decorated 3x3 around it: i64 seed; i32 active; i32 found (1 when `podium_level` found one); i32 x, y, z of the portal's place `ensure_exit_portal` returns; i32 blocks changed.

## Report
Chunks per file, features that stopped with an error, anything left out and why.
