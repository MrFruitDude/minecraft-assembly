# Fixtures wanted by play.s and chunkwire.s

`test/t_play.s` reads `play_packets2.bin` (372 of 372 records pass) and `play_chunks.bin` (16 of 16) and
`play_interp.bin` (320 of 320 ticks). Still wanted: packet 16. When this was asked for, `play_packets.bin` proved 79 of the 145 packets to the client, the recorded sessions 18 more to the
last byte only, and 48 had never been compared with bytes from Horizon.

Output: `build/fixtures2/play_packets2.bin`, `play_chunks.bin`, `play_interp.bin`. Little-endian, no header, unused bytes 0. All
bytes come from `horizon_protocol` encoders (`Clientbound::encode`), decoded back once as a check. No world file or player data is needed.

## play_packets2.bin: 4 random contents of each packet below

Same record idea as `play_packets.bin`, but larger, 8192 bytes:
`char name[32]; u8 state; u8 dir; i16 id; u16 body_len; u16 nints; u16 nfloats; u16 ntext; u32 0; i64 ints[256]; f64 floats[64]; char text[1024]; u8 body[4560]`.
Flattening rules as in `docs/FIXTURES2.md`, and for what is new here:
- enum with content: its number on the wire, then the content of the chosen variant only
- registry holder: the id, or -1 and the inline value. Holder set: 0 and the tag's name, or count + 1 and the ids
- text: plain strings only, as before. Raw bytes: their number into `ints`, the bytes not at all
- particle: its id, then its options in wire order. Entity data entry: index, serializer, then the value

Every enum variant and both sides of every option should occur at least once: use more than 4 records where 4 are too few.

| Group | Ids |
|---|---|
| HUD | 4, 10 (all 6 actions), 81, 101, 109 (3 methods, 3 number formats), 112 (5 methods), 113, 142 (3 operations, 4 targets) |
| Chat | 16, 24, 32 (cached and full), 34, 67 (with and without signature, all 3 filter kinds, inline chat type) |
| Players | 71, 72 (each of the 8 actions alone, then all), 73 |
| World | 7, 14, 37, 38, 41, 42, 49, 52, 84, 88, 92, 94, 95, 122, 130 |
| Entities | 57, 102, 139 |
| Items | 43, 53 (with and without a patch), 54, 60, 62, 65, 76 (all 5 recipe and all 11 slot displays), 77, 78, 134, 137 |
| Connection | 22, 25, 82, 83, 89, 123, 127, 133, 138, 140, 141, 143, 144 |
| Commands | 17: a tree with a redirect, a suggestion provider and every argument type that has properties |
| Debug | 27, 28, 29, 30, 31 |

For 49 and 102: one record per particle type that has options, and one per entity data serializer.

## play_chunks.bin: 64 chunk packets with their contents

Record: `u32 body_len; u32 sections; i32 cx; i32 cz; u32 sky_mask; u32 block_mask; u32 nblock_entities; u32 0;`
`u16 states[sections * 4096]; u16 biomes[sections * 64]; u8 sky[(sections + 2) * 2048]; u8 block[(sections + 2) * 2048]; u8 body[body_len]`, padded to 8.
Masks: bit i = light section i - 1 is in the packet, filled or empty. Order y, z, x; biomes per 4 x 4 x 4 cell.
Sections = 4. The number of different states in a section runs over 1, 2, 3, 4, 5, 16, 17, 32, 33, 128, 129, 256, 257 and 4096, of biomes over 1, 2, 3, 4, 5,
8, 9 and 64, so that every bit width occurs with its lowest and highest count. The registries' sizes: those of 26.4.1. Two records
have three block entities, two have no light at all.
The recorded sessions already show that natural chunks are right; this is for the widths they do not have.

## play_interp.bin: what a player sees of a moving entity

`StepInterpolation` and the head turn as `tick_entities.rs` runs them, for a zombie, a player, a boat and an arrow. 40 ticks
each, updates on ticks 0, 1, 3, 4, 9, 10, 11, 20 and 30: short moves, a move of several steps, a position sync, a teleport, rotations across the 180 degree line.
Record per tick: `u32 kind; u32 tick; u32 body_len; u32 packet id or -1; f64 pos[3]; f32 yaw, pitch, head_yaw, body_yaw; f32 walk_pos, walk_speed; u8 body[64]`.
