# Overworld, Nether and End

State: the Nether and the End are open. Steps 1 to 5 and End portals for the player and for things (6a, 6b), gateways
(6c, `src/gateway.s`) and the marks of generated chunks (`PostProcessing`, `src/postgen.s`) are in the game. **There is no credits screen:** who leaves the End
through the exit portal is at home at once, the first time too. Horizon's sources are named without `reference/horizon/crates/`.

## Decisions

**1. One level is in memory: the one the player is in.** `_lvl_main` stays the only `LVL`. Changing dimension saves it, empties it
and fills it from the other dimension's folder. A chunk takes 290 KB, so a second world of the same size would double the largest
part of our memory. Horizon keeps a level for each dimension, but it too drops the chunks of one that nobody is in
(`horizon-client/src/game/world/levels.rs`).

**2. Every level is stored from y -64 to 319**, as for servers' worlds today (remote.s). Mesher, light, ray and save keep their
constants. The real limits get fields of their own. Cost: 98 KB of air per chunk in the Nether and the End.

**3. What Horizon keeps running without a player**, and what we do:

| Horizon (`ticket_levels.rs`) | Here |
|---|---|
| Forced chunks (`/forceload`) | we have no such command. Tickets of a saved world stay in its file, but do nothing |
| 300 ticks around the place where something came out of a portal, 3 chunks far | **not at first**, see "Things that cross without the player" |
| 40 ticks around a flying ender pearl | the same (step C1 below) |
| The dragon's arena, while a player watches | the player is there, nothing to do |

Game time, day time, weather, rules and score belong to the world and are not changed by a switch.

## New fields and functions

`LVL`, in the free bytes from 112 (parity.inc). dimension.s fills them from the pack's `dimension_type/*.json`, as remote.s does:

| Field | Overworld | Nether | End |
|---|---|---|---|
| `LVL_MINY`, `LVL_HEIGHT` (storage) | -64, 384 | -64, 384 | -64, 384 |
| `LVL_DMINY`, `LVL_DHEIGHT` (building, void) | -64, 384 | 0, 256 | 0, 256 |
| `LVL_LOGICAL` (portals) | 384 | 128 | 256 |
| `LVL_SCALE` f64 | 1 | 8 | 1 |
| `LVL_AMBIENT` f32 | 0 | 0.1 | 0.25 |
| `LVL_FLAGS` skylight, ceiling, water evaporates | 1, 0, 0 | 0, 1, 1 | 1, 0, 0 |

| Function | |
|---|---|
| `_dim_set(LVL*, w1 dim)` -> 0/-1 | fills the fields. -1: the pack has no such type |
| `_dim_go(const DT*)` -> 0/-1 | asks for a switch. It happens between two ticks, never inside one. The last one counts |
| `_dim_wanted()`, `_dim_forget()` | main loop: is one waiting; it does not happen |
| `_dim_change(i64 seed, PL*)` -> 0, -1, -2 | the level becomes the other one; -1 the old one is back; -2 neither opens |
| `_dim_arrive(PL*)` -> 1 nothing to do, 2 arrived just now, 0 not yet | once the chunk under the player is lit |
| `_dim_open(w0 dim)`, `_dim_ground(i64 seed, w1 new)`, `_dim_left()` | the parts opening and closing a world uses, too |
| `_dim_send(EN*, const DT*)` -> 0/-1 | an entity and who rides it leave for that very place in another dimension (portalent.s). After a 0 the EN* is gone. -1, and nothing happened: the player rides along, same or closed dimension, the dragon |
| `_save_dim(w0 dim)` -> 0/-1 | from here on `SP_DIM`, `SP_REGION`, `SP_ENTITIES`, `SP_ASM` and the new `SP_DIMDATA` mean that dimension. Only while no save runs |

`DT` says where to and, in `DT_KIND`, why: `DTK_PLACE` a command, `DTK_RESPAWN` and `DTK_HOME` a new life, `DTK_PORTAL` a Nether portal, whose exit
portal.s finds.

## The switch, in order

0. Is there such a dimension: its type, a generator, a folder that can be written? If not, nothing happens.
1. Close menus, end mining and using. (Who rides cannot use a portal, `Entity.canUsePortal`. A command takes the player off the mount.)
2. Save all of the old level **and the player, still with the old dimension and place**. Otherwise a crash later would leave new
   chests beside an old inventory. **If something cannot be saved, the switch is off**: streaming starts again, the player stays and is
   told. To be tested with a full disk: nothing may have been thrown away by then.
3. Leave the old level as closing a world does (main.s): `_stream_shutdown`, `_bg_leave`, what of `_sv_leave` belongs to the level and not
   to the player, `_ew_close`, `_ent_clear`, `_lvl_reset`, `_gen_free`. From here to 6 nothing may write the player's file.
4. `_save_dim`, `_dim_set`, `_gen_init` for the new one, `_ew_open`, `_stream_init`. If one of them fails: back, the same way.
5. Load around the destination. Find or build the exit. Put the player there.
6. Save the player's file, with `Dimension` and place.

What entsave.s and entworld.s need (told by their owner; read in the code, a switch is not tested yet):
- `_ew_save(1)` decides whether the switch happens. `_ew_close` saves once more and then **drops** what could not be written. Only after it
  `_save_dim`.
- `_ew_open` sets `_ew_rest` to 0, which belongs to the player: keep it across the switch.
- `_spawn_reset()` after `_ew_close`, which still reads what spawn.s remembers.
- The journal of a batch lies in the dimension that was left. When a **world** is opened, `_entsave_recover` finishes those of all three before
  anyone reads the list of arrivals; else an old journal would later put an old list over a newer one.

**A crash** before 6 leaves the player where they were, in a world that is complete. The new portal may exist already, which is harmless.

**Opening a world** whose player is in the Nether or the End needs the dimension before the folders, the entities and the generator.
So main.s has to read the player first and then do step 4. Until that is there **such a world does not open**
(`_save_load_level` says 0, `_save_elsewhere` why). A dimension of a data pack (`LVL_DIM` 3) stays closed.

**The files must not get mixed up.** Every dimension has an `r.0.0`. What save.s, entsave.s, entworld.s and worldgen.s remember by region or
chunk is forgotten in step 3. Test: different contents at the same places of all three, switched back and forth, every folder compared.

**The format of a chunk** follows the dimension in Horizon (`save.rs`, `LevelShape`): `yPos` 0 instead of -4, 16 sections instead of 24,
`PostProcessing` with 16 lists. We leave height maps out, for the next game to make again, so their base cannot be wrong.

## Portals

`src/portal.s` (`portal.inc`): `_port_tick` counts how long the player stands in a Nether portal and asks for the switch, `_port_centre` looks for
the exit in the saved chunks (`_save_find`), `_port_arrive` builds one if there is none and puts him into it. Compared with Horizon: 602 ways
and 1126 frames, every changed block and every bit of the arrival the same (`test/t_portal.s`, `docs/oracle/portal.md`). Two portals that are equally
near: the order is that of Java's hash set, but not of its tree bins (eight portal blocks of one section with the same hash).
Frames, lighting and the frame check are in blocktick.s and blockplace.s, eyes of ender in frames in blkgame.s, the generated gateways in feat_end.s.
The player's `PortalCooldown` is in the player's file, as in Horizon: whoever is saved in a portal stays there.

| Part | Rule and source |
|---|---|
| Waiting | 80 ticks, creative 0 (two game rules); outside of the portal the count goes down by 4 (`nether_portal.rs`) |
| Cooldown | player 10 ticks, boat and minecart 10, projectile 2, others 300. It starts again as long as one stands in the portal |
| Place | x and z times 8 or by 8, kept inside the world border (we have none: its default size) |
| Search | 16 blocks in the Nether, 128 in the overworld; nearest, then lowest (`horizon-world/src/level/portal_travel.rs`) |
| Building | `create_portal` there: 16 blocks around, else a platform between y 70 and the top |
| Pose | offset inside the frame, turned by 90 degrees if the axes differ, moved to a free place |
| Into the End | the player to 100.5 49 0.5, things to y 50, facing west; the 5x5 obsidian platform is built again for both, what stood there drops |
| Out of the End | the player to their own respawn point (an anchor keeps its charge), else the world's; things to the world's, on the highest full block or fluid that is not leaves |
| Gateway | exact exit or search for one, cooldown of the block, `game/world/end.rs` |

Horizon looks for the portal **blocks** (`portal_blocks`), not in `poi/`, so our portals are found there without such files. Vanilla itself
does use `poi/`; what it does with a portal of ours that has no record is to be found out.

The search in the overworld covers 19 x 19 chunks. It happens after everything is saved and before the first chunk is loaded, so the region
files hold all there is. Only chunks with the name of the block in them are decoded. The same reader can look at the bed or anchor before a
respawn, so that a missing one does not cost two switches (open).

## Things that cross without the player

An item or mob leaves its level and goes into the list of `data/horizon_portal_arrivals.dat`, in Horizon's format, so that Horizon can
finish the trip of a world that we saved and we of one that it saved. The other dimension is loaded for it, and it lands as soon as the chunks there
have their light, whether the player goes there or not (step B4b below).

**Nothing may be lost or doubled.** When it leaves, the list and the removal from `entities/` have to reach the disk together; when it
lands, the removal from the list and the entry in `entities/`. The journal of entsave.s can do that if the list is one more file in its
batch.
The calls: `_entsave_put_file(LVL*, path below the world, bytes, length)` inside `_ew_batch_fn(LVL*)`, which runs in every
batch. The list in memory is the truth. Entities a chunk is born with: `_ew_born(LVL*, cx, cz, const NV *list)`, once per chunk.

Killed at 50 random moments on the way there and back: nobody lost, nobody twice.

`src/portalent.s` does it, once a tick before the entities move (`_pe_tick`): who touches a portal on its way and may use one is taken out of the
level with its riders and put on the list; who waits for this dimension is let out. The exit is looked for at once, in memory and, where nothing is
loaded, in the saved chunks. Only if there is none does it wait for the ground around its target, to build one. Entries for the End, for a
dimension or an entity we do not have, stay in the file untouched. A file that cannot be read gets another name (`.corrupt`), as in Horizon.
Measured: 0.1 us a tick, 4 us with 400 animals; a search through 361 saved chunks 20 ms, once for each target and never two in one tick.

Known differences, besides the 15 seconds:
- A falling block that lands in the tick in which it reaches the portal stays a block here.
- TNT that came through a portal does not spare blocks of portals as Horizon's does (explode.s).
- An item does not join others in the tick in which it lands, but later, as items do.
- No room for a new portal: tried again after 300 ticks, whatever it is.
- Two exits equally near, one in memory and one only on the disk: the order may differ.
- **No credits screen** at the first way out of the End: one is at home at once. `seenCredits` is not touched, so Minecraft still shows them later.
- Riding through an End portal is not supported yet.
- The dragon's arena is not kept loaded: with a view distance under about 7 the dragon can fly out of the loaded chunks and waits there until
  they are loaded again. Horizon holds 9 chunks around the middle. To be done with the second area of stream.s.
- Without a respawn point Horizon tries random columns around the world's spawn (PlayerSpawnFinder); we take the spawn itself.
- Creaking hearts do not exist yet.

**Gateways and marks:** four gateways without an exit lead to the same block as in Horizon's
server, and all 36 chunks around the exits are the same block for block. Then the server ran our world and went the same ways. Differences: things
can use a gateway only when its exit is known; a far exit is a fresh start in the same dimension, with everything saved before.
`PostProcessing`: marks are kept with a chunk, handled once it is lit and its 3x3 is there, and saved again otherwise. Horizon keeps them only in
unfinished chunks, Minecraft also in finished ones; ours does as Minecraft.

**The credits' hook:** at the exit portal `_win_exit(PL*)` is asked: 1 = the poem and credits are shown now, and whoever shows them
calls `_port_home(PL*)` at their end. Without it he is at home at once.

## Respawn

| | |
|---|---|
| Bed | only in the overworld; elsewhere it explodes (blkgame.s has it) |
| Respawn anchor | only in the Nether, uses one charge (blkgame.s has the block; charge and place at respawn are to do) |
| No point, or it is gone | the world's spawn in the overworld, with the message |
| Dimension | from `VT_SPAWNDIM`. If it is another one, respawning is a switch |

## Commands

`/execute in` sets the dimension of the context. In one that is not in memory, commands that need a block or an entity answer "not loaded", as
Minecraft does for chunks that are not loaded. `/tp` across: a switch for the player, the list above for others.

## Still missing against Horizon

What a player notices, the most important first. Each has a reason or an owner.

1. **The other side does not run.** Horizon keeps a level per dimension; a portal or a pearl keeps the chunks behind it alive for a
   while. Here things that cross wait in a list until the player follows. Last step, with the memory measured.
2. **Everybody is in the host's dimension** in a hosted world, for the same reason (PARITY-serve.md, gap 3).
3. **No poem and no credits** when the End is left for the first time. The hook `_win_exit` is there; the bosses' agent writes the screens.
4. **The dragon's arena is not kept loaded.** With a view distance below about 7 the dragon flies out of what is loaded and waits
   there. Needs `_stream_area` (World generation).
5. **Things and mobs do not use a gateway whose exit nobody has found yet.** The player's first trip finds it.
6. **Nobody rides through an End portal or a gateway**: vehicle and rider go apart or stay.
7. **A new life** does not look for free ground in random columns around the world's spawn (PlayerSpawnFinder), and a bed or anchor
   that is gone costs two switches, because it is looked at only when its chunk is loaded.
8. `/forceload` does not exist yet, in any dimension. `/tp` of mobs and things to another dimension works (`_dim_send`, test/e2e_sendent.py), with
   three differences: what the player rides is refused where Horizon takes the player along; so is the dragon; and riders turn with their
   mount also when `facing` was given. While they wait, Horizon would read such an entry as "on top of that column": the exact place is
   a key of ours, `horizon_asm:exact`.
9. Small: a falling block that lands in a portal; TNT that has come through a portal spares portal blocks in Horizon; the order of two exits that are equally near; the tick in
   which item stacks merge after a trip.
10. Dimensions of data packs stay closed: the player's file with one says so, and the world does not open.

## A second loaded level (design, not built)

For points 1 and 2 above. **Horizon does it by swapping:** its tick code reads one level, the one in place; the others are parked, and each
that must run is swapped in for its tick (`levels.rs` `enter_level`). Our guests' seats work like that already, so I propose the same.

**When a level runs** (`levels_to_tick`; order Overworld, Nether, End, once each per tick): a player is in it; or it has forced chunks; or
somebody is about to arrive through a portal; or a ticket is alive: **portal, 300 ticks**, around the chunk of arrival (entities tick in
3x3 chunks, blocks in 5x5, 7x7 are loaded); **ender pearl, 40 ticks**, renewed while it flies (1, 3x3, 5x5). With none of these
it stands still, the overworld too while the player is elsewhere. So with one player nothing runs for good but what a machine keeps
sending through a portal, which is how chunk loaders work.

**Memory**, 0 until something crosses. A chunk is 296,576 bytes; light needs one ring more than is loaded.

| | chunks | MB |
|---|---|---|
| portal ticket | 9 x 9 | 24 |
| pearl | 7 x 7 | 15 |
| a guest alone elsewhere, view distance 4 / 8 / 10 | 13² / 21² / 25² | 50 / 131 / 185 |
| second generator, measured | | 1 to 2.5, and up to 58 more after 81 new chunks. Freed when the area is there |
| the modules' variables of a level, sizes from the objects | | 1.3 |

No meshes. Making 81 new chunks took 1.4 s in the overworld, 0.5 in the Nether and 0.1 in the End, on one thread; saved ones are only read. The swap:
copying 1 MB takes 0.022 ms here, so there and back is about 0.2 ms a tick, computed and not yet measured. The tick of such an area is unmeasured.

**Code.**
1. `_dim_enter(w0 dim)` exchanges what `_xxx_level` tables list ({address, bytes}, as for seats): world, stream, level, entity, entsave, entworld,
   spawn, redstone, beams, vehicle, postgen, raids, dragon and gateway. A checker like seat.py: a tick in one level may change nothing of the other.
2. Workers: light and mesh jobs hold pointers to chunks and may go on during a swap. **Generator and save.s have one dimension in globals:** their
   jobs must carry it. This is the risky part, because an error would write a chunk into the wrong folder.
3. In a level without the host: no player for mobs, no sounds, particles or meshes. Clock, weather, rules, scores and maps are shared.
4. `stream.s`: areas from tickets in place of the player's; saved tickets (`data/minecraft/chunk_tickets.dat`) read and written.
5. Main loop: the tick runs once for each level that must. Hosting: each guest is told of their own level only.

**Order,** each step of use by itself: A. load, save and drop a second level without ticking it, with a kill test for the folders. B. portal tickets: things
land at once and run for 15 s (point 1). C. pearls and gateways. D. guests elsewhere (point 2). E. the player's own trip becomes a swap
when the other side is loaded.

**Decided by the lead (29 December):** go for A, then B, then C. D only after guests can use items and blocks, and with its memory measured
first. No limit on the number of areas, as in Horizon; an area's memory goes as soon as its ticket ends. Conditions: the jobs of the generator and of
save.s carry their dimension and read no global after they were queued; every chunk write checks that its folder is the chunk's dimension, and the
test build refuses loudly; a kill test compares all three folders; with nobody crossing a world runs identically to before over some thousand
ticks, and frame time and memory do not change measurably. A stays behind a switch until its tests pass, one patch for each step.

**Step A1 (jobs and chunks carry their dimension; build/patches/level-a1.patch):** `CH_DIM` from the level when a chunk is made, `JB_DIM` from
the thread that submits a job; `_dim_here()` tells save.s which folder and which sections. A chunk that is not of that dimension is neither
saved nor loaded, and stops the test build. Nothing loads a second level yet. Still to be made per level before that: entsave.s (`open_lvl`,
paths made when the queue is written), finished jobs in stream.s, the generator (`GEN*`, World generation), structure.s (goes by `CH_DIM`),
the decorator of grow.s (`g_dw`, `g_wt`).

**Step A2a (no worker reads what a change of level exchanges; build/patches/level-a2a.patch):** `CH_LFLAGS`, a chunk's copy of its level's
flags, for light.s and mesher.s; `views` in stream.s, what is wanted in each dimension, which the loading jobs read instead of `st` and
`served`; finished jobs of another dimension wait in `later` until its level is in place; entsave.s knows the open level of each dimension,
its queue carries the dimension (`JB_LDIM`), a batch never mixes two, and `_entsave_reset` drops only its own. Test: `test/lvljobs.sh` and
"elsewhere" in t_stream.s. With one level nothing of it can be seen. 

**Step A2b (the exchange; build/patches/level-a2b.patch):** `_dim_enter` in dimension.s exchanges what the tables `_world_level`, `_lvl_level`,
`_stream_level`, `_pg_level`, `_ew_level`, `_entsave_level`, `_blk_level`, `_bg_level`, `_sculk_level`, `_rdr_level`, `_dragon_level`, `_ef_level` and
`_grow_level` list: 781 KB, 0.045 ms there and back. Shared by all levels: entity ids, the pools of AI and wardens (by EN*), who rides what (by id), the
entity saver's queue and its job, whose lists carry the dimension. Tests: `test/lvljobs.sh build/tobj lvlswap`, and `DIM_SWAP=n` in a test
build, which brings an empty level into place n times before each step of the main loop. Known: `_nav_block_changed` compares EN_LEVEL, which is the
same for all levels, so a block that changes here makes a mob of the other level at the same place look for its path again.

**Step A2c (a second level; build/patches/level-a2c.patch):** `_dim_load`, `_dim_area`, `_dim_pump`, `_dim_each`, `_dim_drop` in dimension.s. A level
without a player has areas only, no meshes, and none of the time budgets of a frame but its own 0.2 ms. Saving the world saves all levels: the
functions of stream.s and entworld.s do it for the others when they are called in the player's. `_stream_shutdown` drops the others first, so a change
of dimension and closing the world find the player's level alone, and when another one cannot be saved nothing has been closed yet. A batch of
entities holds those of one level: what another has queued waits for its own, or a crash could leave an animal both in its chunk and in the
entity file. Tests: `test/lvljobs.sh build/tobj lvlload`, `test/lvlkill.py`, and DIM_SECOND, DIM_SECX, DIM_SECZ, DIM_SECR in a test build.
Nothing in the game loads a second level yet. Missing: it does not tick (B); chunks that are not saved are not there, until the generator can work for
two levels.

**Going there without a loading screen** (for wormholes, `docs/WORMHOLES.md`). `_dim_look(dim, x, z, radius)` gives such a level a centre and a radius of its own, as if
a player stood there: it is loaded that far and gets its meshes, water too, from the ordinary jobs, in `_stream_pump`. `_dim_swap(dim, radius)` then makes it the
player's: the tables change places (0.035 ms, of 340 kB), `_dim_player` and the bits of who is loaded beside, the view distance; the level he leaves
stays with all it has and stops ticking. Nothing is saved, loaded or waited for, and jobs of both go on. Not while a generator is missing, a `_dim_go` waits, or for the End.
`_dim_look` with radius 0 gives a level up: what it has goes, saved in the background, then the level. Test: `test/lvljobs.sh build/tobj lvlload`, then
`test/lvlcross.py build/t_lvlload/run`: a hundred times there and back while both levels change, against a run that stayed.

**Step B1 (another level ticks; build/patches/level-b1.patch):** `_dim_tick` once per game tick after the player's own level, in the order Overworld,
Nether, End. No player is in it: nobody is seen, hurt or followed, nothing is heard. Raids (`_rdr_tick`) are missing there. Test: `lvljobs.sh OBJECTS dimtick`.

**Step B2 (it makes chunks; level-b2.patch):** `_dim_load` opens a generator of its own for the seed of `_dim_ground`. Test: `dimgen`, which compares
the blocks of 200 chunks with those another process made as the player's level.

**Step B3 (what keeps a level; level-b3.patch):** ticket.s, Horizon's `ticket_levels.rs`. Who comes out of a portal leaves a ticket of level 30 for 300 ticks on
the chunks of the portal, or on the one of arrival when the portal is new or it is the End's. Its chunk and the 8 around it tick entities and random
ticks, 5 x 5 scheduled ticks, block events and block entities, 7 x 7 are loaded, in the player's level as well, however far away. The time counts only
while the chunks are there. When the player leaves the dimension the tickets go into its `chunk_tickets.dat`; `_dim_pump` reads those files once the player
is there, or a world was opened, and loads the dimensions that have some. After the last ticket the chunks are saved and unloaded in the background, then
the level is dropped. A ticket for an ender pearl (level 31, 40 ticks) is there for as long as one flies (step C1 below). Missing: a ticket whose chunk cannot be read never ends (in Horizon it does); `/forceload`, whose tickets stay in the file.
Test: `ticket`, with the numbers of Horizon's `ticket_levels/tests.rs`.

**Step B4a (one save for all levels; level-b4a.patch):** `_ew_save` collects the entities of every level that is loaded and seals them as one batch with
one journal, together with the list of those on their way, so after a sudden end all dimensions are of the same moment. A batch with one dimension has
its journal in that dimension's folder as before; one with more has it in `data/horizon_asm_journal.bin`, and each part says which dimension it is of.
Opening a world finishes that one first, before any level is read (`_entsave_recover_all`). (In Horizon somebody on the way can be in two files after a
sudden end: `save_portal_arrivals`.) Test: `lvljobs`, and `lvlkill.py`, which ends the game at some time and at every single step of writing.

**Step B4b (who crosses lands at once; level-b4b.patch):** `_dim_pump` loads the dimension somebody is on the way to (`_pe_want`), one a frame; if that cannot
be, it tries again after 200 frames. `_pe_tick` runs in every level that ticks, before its entities move: it sends who stands in a portal and lands who
waits for that level. Whoever cannot land yet holds the chunks they need with a `TKK_WAIT`, two around the exit with light, in which nothing ticks. A level
that ticked before somebody left for it takes them at the end of the same tick (`_pe_late`). Then the portal's ticket runs, and after it the level is
dropped. Somebody of a kind we do not know, and who is on the way to a dimension we do not know, stays in the list and holds nothing. Who stands in a
portal where nothing ticks does not go. On the main thread loading takes about 1 ms (the first time for the End 18), dropping 5 to 13 in one frame, in which
the generator writes its unfinished chunks (`_gen_free`): that could move to a worker. Tests: `ticket`, `lvlkill.py` (both animals change places all the time while the game dies), `e2e_cross.py`.

**Step C1 (ender pearls; level-c1.patch):** a pearl whose thrower plays keeps its chunk going: after each move projectile.s calls `_pe_flew`, which places
the ticket anew after 39 ticks and in every new chunk. When the player changes dimension all levels are saved and loaded anew; the pearls' tickets are
remembered for that in memory (`keep` and `forget` in ticket.s), so a pearl in the Overworld flies on while its thrower is in the Nether. They are not
written to `chunk_tickets.dat`: after the game was closed the pearl waits in its chunk, as in Horizon for who owns the world. When it lands
(`_pe_pearl`), a thrower who is dead or asleep stays where they are. One in another dimension comes to the place where the pearl was a tick before,
looking the same way and without motion, and gets the 5 damage and the sound there (`_dim_hurt`). While others play in the world the host cannot change
dimension, so then the pearl fetches nobody. Tests: `ticket`, `e2e_pearl.py`.

**Step C2 (End gateways; level-c2.patch):** an item, mob, boat or cart that goes into a gateway whose exit is not loaded waits in it, alive, while the
chunks there are asked for (`TKK_WAIT`), and is moved with its riders when they are lit (`Lgatein`, `Lcross`, `Lgates` in portalent.s; the list is in
memory: a thing that is saved meanwhile goes in again). An ender pearl is taken out of the level and is on the list of arrivals for its own dimension, so it is in
`horizon_portal_arrivals.dat` with `horizon_asm:gate` (1, or 2 for an exact exit), which Horizon does not know; Horizon does not save who waits there. It lands without
motion and falls. Both leave a portal's ticket where they come out. The player no longer comes along with a pearl of theirs; it fetches them when it hits
the ground, also from another dimension. A pearl counts for their advancements as if they had been in the gateway themselves. **Open:** things, mobs
and the pearls of others need a gateway that has an exit. Only the player searches and builds one, and still comes along when their own pearl does so. What the player
got into while it waits stays until they leave it. Tests: `e2e_gateway.py`.

**Step A3 (chunks that share a slot; build/patches/level-a3.patch):** the map has 64 x 64 slots, and two places a multiple of 64 chunks apart use the
same ones. Until now the later area had to wait. Now the chunks of a slot form a chain (`CH_CHAIN`), and so do the records of stream.s (`R_NEXT`) and of
entworld.s (`SL_NEXT`). A lookup that hits the first costs what it did; the player's chunks are put first. The walks over all chunks follow the
chain: random ticks and weather (level.s), the generator's marks (postgen.s), block entities (survive.s), entities (entworld.s). Records are allocated
address space for 65,536 chunks of a level, used as far as needed. worldgen.s keeps its
unfinished chunks the same way, so areas may lie anywhere and there may be any number of them (`serve_areas`). Tests: `test/lvljobs.sh build/tobj chain` puts four chunks into each slot and asks through every one of
these; `t_stream` with T_GUESTS=1 has guests jump by 64 chunks while everybody builds and compares every chunk; `lvlload` does it with a second level and the disk.

## Who changes what

| File | Change | Owner |
|---|---|---|
| dimension.s (new), portal.s (new) | all of the above | me |
| save.s | `_save_dim`, `Dimension` in the player's file, sections only within the dimension's height, the search in region files | me |
| level.s, world.s, stream.s | no blocks outside the real limits; emptying a level completely | me |
| parity.inc | the new fields | me |
| main.s, survive.s | `_dim_step` in the loop, loading screen, respawn, the wait and picture of the portal, fog and light of the dimension | lead, my patch |
| worldgen.s | `_gen_init(seed, w1 dim)`; its file for unfinished chunks in the dimension's folder; 0 when it has no generator for it | world generation |
| Ground of the Nether and the End, endportal.s (exit portal, platform) | what portal.s calls | features 2 |
| Entities of a new chunk (crystals, piglins of a bastion) | save.s hands the list "entities" on, entworld.s takes it once | me, entity saving |
| entsave.s, entworld.s | folders by `_save_path` on every open; the list in the batch; `PortalCooldown` | entity saving |
| entity.s and the mobs | call `_portal_inside` for things in a portal; void damage from `LVL_DMINY` | their owners, my patch |
| gamecmd.s | `in`, `if dimension`, `tp` | its owner |
| spawn.s, sky.s, ambient.s, particle.s | forget what they remember of the old level | their owners, one reset call each |

**The queued run in Horizon's world copies the tree when it starts.** Until then I change nothing in `src/` for this and work in a copy.

**Stand-in for the generator** until Nether and End are there: netherrack from 0 to 32 and a bedrock roof at 127; an island of end stone.
Test builds only, so that nobody's world gets it: in a normal build a dimension without a generator cannot be entered.

## Order of work

1. Fields, `_save_dim`, `_dim_set`, saving and loading all three folders. Test: chunks of Horizon's Nether and End, read, saved, compared.
2. The switch with `/tp` and `/execute in`. Test: kill at each step; back and forth 100 times without growth.
3. Nether portals for the player. Test: search, building and pose against values recorded from Horizon.
4. Respawn per dimension.
5. Items and mobs through portals. Test: kill at each step, each thing exists exactly once.
6. End portal, exit, gateways.
7. The real game in a Horizon world: through a portal and back, then Horizon opens it.

## Decided by the lead

1. Things that cross wait until the player follows, for now. **Open gap to Horizon:** there the other side runs for 15 seconds. It comes
   back as the last step, with its memory measured.
2. The dragon, its crystals and the opening of the exit portal: src/boss.s, natural mob spawning. Blocks of the exit portal and the
   platform: src/endportal.s, features 2. The fight's saved data (Horizon: `dragon_fight` of the End) is kept by boss.s; which folder it lies in
   comes from `_save_path(SP_DIMDATA)`.
3. **One bit per dimension:** `DIMS_OPEN` in dimension.s, 1 the Nether, 2 the End, whatever `_gen_has` says. Test builds can ask with `DIM_OPEN` in
   the environment: 1 opens both, 0 closes both, without it they do as the others. A world whose player was saved in a closed dimension does not
   open, stays as it was, and the message names the dimension (`_save_elsewhere`).
   - The Nether opens alone. Passed in a build as players get it: there through a portal, on the real ground, saved, opened there, back, saved;
     then Horizon's server ran that world, found both portals, a chest with its content, an animal and the seed, and we opened what it saved.
   - The End is open, too. Passed in a build as players get it (nothing at run time opened it): in through an End portal, one dragon, saved in the
     middle of the fight, opened there, won, egg and first gateway, opened again without a new dragon, home through the exit portal to the
     world's spawn, saved. Then Horizon's server ran that world: portal, egg and gateway were there, and in a copy whose fight was set back to not won
     it took the next of our gateways; we opened what it saved. Killed 30 times with eleven pigs on the way through an End portal or landing: nobody
     lost, nobody twice. `test/e2e_end.py` does the first part in the test build.
4. **A chunk saved for the first time is written without a second disk barrier** (world generation's cost.patch). After a power cut it
   can be missing and is then made again; one that was saved before is never at risk.
