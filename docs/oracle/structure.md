# Oracle request: structures

For `structure.s`, `template.s`, `jigsaw.s`, `pieces.s`. Files go to `build/fixtures2/` (they derive from the player's data, never commit them). Little-endian, no header, fixed-size records unless stated, pad bytes 0, floats as raw bits. Disk is short: the sizes below are chosen to stay under 60 MB together. **Partial delivery helps: write each file as soon as it works, in the order given.**

Start from Horizon's own examples, which already use public functions only: `examples/probe/structure_pieces.rs` (starts and pieces), `probe/structure_start_nbt.rs` (saved form), `probe/structure_density_fixture.rs` (beardifier), `structure_blocks.rs` (blocks, `set_structures_only`).

- `dim`: 0 overworld, 1 nether, 2 end. `SEEDS` = 0, 1234, -99.
- Structure ids are indices into the sorted list of `data/minecraft/worldgen/structure/*.json` names (`StructureRegistry::structures`, a BTreeMap, so the same order); set ids likewise for `structure_set`.
- **How to choose starts.** Fixed chunks would miss the rare structures. For every structure id walk chunks outward from (0,0) ring by ring (Chebyshev distance, then x, then z ascending) with `worker.structure_starts(chunk)`, keep entries with `start.chunk == chunk`, and stop at 4 starts per id and seed, or at ring 400. Print to the log which ids were not found.

## 1. `sg_place.bin`, 24 bytes
i64 seed; u16 dim; u16 set; i32 x, z; u32 0. One record per chunk that `is_structure_chunk` accepts, for chunks -160..159 in x and z, seeds as above. If the function is not public, leave the file out and say so: files 3 and 4 cover it in part.

## 2. `sg_rings.bin`, 16 bytes
i64 seed; i32 x, z. All 128 ring positions of `minecraft:strongholds` in vanilla's order, per seed.

## 3. `sg_height.bin`, 32 bytes
i64 seed; u16 dim; u16 kind (0 WORLD_SURFACE_WG, 1 OCEAN_FLOOR_WG); i32 x, z; i32 height = `base_height`; u32 0[2]. 512 points per seed, dim and kind: x = (mix(2i) % 40001) - 20000, z = (mix(2i+1) % 40001) - 20000, `mix` as in `worldgen.md`.

## 4. `sg_starts.bin`, variable
One block per chosen start:
- 64 bytes: i64 seed; u16 dim; u16 structure; i32 cx, cz; u32 pieces; i32 box[6] (`bounding_box`: min xyz, max xyz); u32 0[3].
- then per piece 160 bytes: char type[32]; char template[80] (`PoolElement::Single` location, `list:a+b`, `feature:name`, `empty`; for legacy template pieces the template name; else empty; cut at 79); i32 box[6]; i32 rotation (0 none, 1 cw90, 2 180, 3 ccw90, -1 not a pool piece); i32 position[3]; i32 ground_level_delta; u32 junctions.
- then per junction of that piece 20 bytes: i32 source_x, source_ground_y, source_z, delta_y, dest_projection (0 rigid, 1 terrain matching).

## 5. `sg_nbt.txt`, text
The output of `structure_start_nbt.rs` (`nbt cx cz {...}`), each line prefixed with `seed dim structure `, for the first start of each id and seed.

## 6. `sg_refs.bin`, variable
For the start chunk of the first start of each id and seed and its 8 neighbours: 32 bytes i64 seed; u16 dim; u16 0; i32 cx, cz; u32 count; u32 0[2]; then `count` times 12 bytes u16 structure, u16 0, i32 cx, cz of the start, **in the order `structure_starts` returns them**. The order decides placement and the order of the beardifier's additions.

## 7. `sg_beard.bin`, 16416 bytes
i64 seed; i32 dim, cx, cz; i32 min[3]; f32 value[4096], index (x*16 + z)*16 + y. The beardifier alone (`sample_volume`, sizes 16,16,16, steps 1) for a chunk next to a start with terrain adaptation, min y = the start's box minimum y rounded down to 16. Two chunks per adapting id and seed.
And `sg_beardpt.bin`, 32 bytes: i64 seed; i32 dim; i32 x, y, z; f32 value; u32 0: 64 `sample_value` points in each of those volumes.

## 8. `sg_blocks.bin`, variable, with `sg_states.bin` (128 bytes: char name[128], as `wg_states.bin`)
For each start of file 4 (first per id and seed), every chunk its box touches, decorated with `set_structures_only(true)` as in `structure_blocks.rs`. **Differences only**: blocks that differ from the terrain-stage chunk.
- 32 bytes: i64 seed; u16 dim; u16 structure; i32 cx, cz; u32 count; u32 0[2].
- `count` times 8 bytes: u16 x&15 | (z&15)<<4; i16 y; u16 state (index into `sg_states.bin`); u16 0. Sorted by y, z, x.
Every chunk in its own fresh generator, with only that chunk decorated, as in the example. Some pieces settle their height when first placed, so the order matters; fresh state per chunk makes it independent.

## 9. `sg_be.txt`, text
For the same chunks: `seed dim cx cz be x y z <canonical nbt>` for every block entity and `seed dim cx cz ent <canonical nbt>` for every entity the pieces add, floats and doubles as bits like `structure_start_nbt.rs` does.

## Report
Counts per file, ids not found, and anything Horizon's public interface does not allow.
