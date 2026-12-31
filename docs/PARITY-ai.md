# Mob AI: how a species uses path.s and aicore.s

Status: **ported and tested.** Layouts only grow in reserved space. The end of this file says what is proven, simplified and missing.

All constants and macros are in the first part of `src/aicore.s`. Pull them into your file with

```
.set AI_DEFS_ONLY, 1
.include "../aicore.s"      ; resolves through -I src/inc
```

(For the lead: this part can move to `src/inc/ai.inc` unchanged.)

Sources: Horizon `mobs/goals.rs`, `goals/stroll.rs`, `animal_panic.rs`, `hurt_by.rs`, `doors.rs`, `nav.rs`, `path.rs`, `control.rs`, `undead.rs` (bow), `witch.rs` (ranged), `world.rs`, `ai.rs::server_ai_step`.

Everything here is main thread only.

## The idea
- A **species** is one constant record `SP`: its goal list, its target list, navigation and control kinds, path costs and a few hooks.
- A **goal** is one constant record `GL`: function pointers and flags. Its parameters are constant data next to the list. Its private state is 104 bytes in the mob.
- `EN_AI` points to an `AI` record (`AI_SIZE` bytes) from a pool in aicore.s.
- **who** is a u64: an `EN*`, 1 for the local player, 0 for nobody. EN records are reused, so a who kept longer than one tick is stored as `WH` (who + network id). Read it back with `_ai_who(const WH*)`, which gives 0 when that entity is gone.

## A species in full
```
.section __DATA,__const          ; not __TEXT: it holds pointers
.p2align 3
_zombie_spec:
    .quad Lgoals, Ltargets
    .long SPF_MONSTER | SPF_OPENDOORS, NAV_GROUND, MV_GROUND, LK_DEFAULT
    .space SP_SIZE - 32           ; everything else 0 = default
Lgoals:                           ; registration order matters, copy Horizon's
    GOAL 2, _gl_melee, Lmelee
    GOAL 7, _gl_stroll, Lstroll
    GOAL 8, _gl_look_player, Llook
    GOAL 8, _gl_look_around
    GOALS_END
Ltargets:
    GOAL 1, _gl_hurt_by, Lhurt
    GOAL 2, _gl_nearest, Lplayer
    GOALS_END
Lmelee:  .double 1.0
         .long GMLF_ZOMBIE, 0
         .quad 0, 0
Lstroll: .double 1.0
         .long 0, GSTF_DRY
         .float 0.001
         .long 0
         .quad 0, 0
Llook:   .float 8.0, 0
         .quad 0, 0
Lhurt:   .quad 1, 0, 0, 0
Lplayer: .long GNTF_SEE | GNTF_PLAYER, 0
         .quad 0, 0, 0, 0, 0, 0, 0
```
The numbers above only show the format. Take yours from Horizon.

At spawn: `_ai_new(EN*, &_zombie_spec)`. Change instance values afterwards in `EN_AI` (`AI_SPEEDATTR`, `AI_FOLLOW`, `AI_EYE` of a baby, `AI_GROWTH`, a malus). Setting all parameter bytes to 0 gives vanilla's default where the constant's comment names one.

At most 32 goals and 12 targets. `_ai_new` returns NULL when the list is longer or the pool is empty.

Type lists (`TL`) hold numeric ids, which exist only after `_pack_open`. Reserve `.long 0` plus one u32 per name in `__DATA,__data` and fill it in your init with `_ai_types(TL*, const cstr *names)` (names end with 0).

## Writing a goal
```
GOALDEF _gl_creeper_swell, GF_MOVE, Luse, cont=0, start=Lstart, stop=Lstop, tick=Ltick
```
Every function gets `x0 EN*, x1 AI*, x2 state, x3 params` and may clobber caller-saved registers. `GL_USE`, `GL_CONT` and `GL_EVERY` return w0. State starts zeroed; `start` does not clear it.

- A goal never looks for its own slot. So a goal of yours can **wrap** a shared one: keep its state inside yours and call `[_gl_x + GL_USE]` with your own x2 and x3. `_gl_bow_or_melee` does this. State sizes are in the table below.
- `GF_EVERY` = requiresUpdateEveryTick. A goal without it ticks every other tick, so count with `reducedTickDelay`: `(n + 1) / 2`.
- `GL_EVERY` is for a goal whose answer changes while it runs.
- Random draws come from `EN_RNG`, in Horizon's order.

## Tick order
The species' tick (or the shared living tick) calls these. `EN_AGE` is already counted up, as in vanilla.
1. `_ai_begin(EN*)` at the start of the base tick: forgets the sight cache, drops references to entities that are gone, and drops the player as target when dead, spectating, hidden, in Peaceful, or creative (the phantom keeps a creative one). The iron golem and the zombified piglin then also forget who hit them; ending their anger is their module's part.
2. `_ai_step(EN*)` = serverAiStep, only when the mob has AI and is alive: `EN_NOACTION`++, target selector, goal selector, navigation, `SP_CUSTOM`, move, look and jump control. When `(EN_AGE + EN_ID)` is odd and `EN_AGE > 1`, the selectors only tick running goals that want every tick.
3. **Yours or the living tick's:** jump physics and the no-jump delay from `AIF_JUMPING`, then travel with `EN_MOVE` (strafe, up, forward) and `EN_SPEED`. aicore.s never moves a mob.
4. `_ai_body(EN*)` after travel: body rotation. It compares `EN_POS` with `EN_PREV`.

aicore.s writes: `EN_YAW`, `EN_PITCH`, `EN_HEADYAW`, `EN_BODYYAW`, `EN_SPEED`, `EN_MOVE`, `EN_TARGET`, `EN_NOACTION`, `EF2_AGGRESSIVE`, `EF2_NOGRAV` (flying), `EN_VEL` (leap, swimming control), and `EN_SWING` = 1 when an attack swing starts (your tick counts it on).

## What others must provide
- **main.s, every tick before the entities:** `PV_FLAGS` = `TIF_PRESENT | TIF_ALIVE | TIF_PLAYER` plus creative, spectator, hidden, sneaking, invisible, and `LVL_DIFFICULTY` of the level. Without present, alive and a difficulty above 0 no mob keeps the player as its target.
- **main.s, before the entities tick:** `_ai_player` (`PV`, the local player) and `_ai_world` (`AW`: bright outside, sea level, griefing). Defaults: no player, bright, sea level 63, griefing on. `PV_EYEY` is y plus the eye height as an f32 widened to f64 (`fcvt`); a plain double 1.62 turns heads differently in the last bit.
- **`_ent_hurt`:** after damage that counts, `_ai_on_hurt(EN*, w1 damage type, x2 attacker who)`. Panic and hurt-by live from it. It also zeroes `EN_NOACTION`. A hit at `EN_AGE` 0 is never answered, in Horizon either.
- **a species' `GBR_BREED`:** end the partner's love as well (`AI_INLOVE` 0, `AI_GROWTH` 6000). The goal only does it for its own mob.
- **every animal:** `SP_MALUS` with `PT_NEARFIRE` 16 and `PT_FIRE` -1 (Horizon `ai.rs`); water animals `PT_WATER` 0, or no place in water is ever picked.
- **`_ent_remove`:** `_ai_free(EN*)`. If it is forgotten, the pool takes the record back once the owner is removed or has another id.
- **whoever changes blocks:** `_nav_block_changed(LVL*, w1 x, w2 y, w3 z)` for changes of collision, so paths are searched again.
- Never write `EN_TARGET` yourself: `_ai_set_target`.

## Functions
Life cycle
- `_ai_init()` -> 0 or -1, once after `_pack_open` and `_jm_init`; calls `_path_init`
- `_ai_new(EN*, const SP*)` -> AI* or NULL. `_ai_free(EN*)`
- `_ai_begin(EN*)`, `_ai_step(EN*)`, `_ai_body(EN*)`
- `_ai_on_hurt(EN*, w1 damage type, x2 who)`
- `_ai_types(TL*, const cstr *names)`, `_ai_items(TL*, const cstr *names)`

Who
- `_ai_who(const WH*)` -> who. `_ai_remember(WH*, who)`
- `_ai_set_target(EN*, who)`. `_ai_target(EN*)` -> who, 0 when gone
- `_ai_info(who, TI*)` -> 1, or 0 when there is no such entity
- `_ai_sees(EN*, who)` -> 1: line of sight, remembered for the tick
- `_ai_in_reach(EN*, who)` -> 1: isWithinMeleeAttackRange
- `_ai_can_target(EN*, who, d0 range)` -> 1: TargetingConditions.forCombat with sight
- `_ai_nearest_player(EN*, d0 range, filter)` -> who. `_ai_nearest(EN*, d0 range, const TL*, filter)` -> EN* or 0

Controls
- `_ai_look_at(EN*, d0 x, d1 y, d2 z)`; `_ai_look_speed(EN*, d0-d2, s3 yaw speed, s4 max pitch)`; `_ai_turn_to(EN*, d0-d2, s3, s4)` turns the body at once
- `_ai_want(EN*, d0-d2, d3 speed)`; `_ai_strafe(EN*, s0 forward, s1 right)`; `_ai_jump(EN*)`; `_ai_set_speed(EN*, s0)`

Navigation
- `_nav_move_to(EN*, d0-d2, d3 speed)` -> 1; `_nav_move_who(EN*, who, w2 reach, d0 speed)` -> 1
- `_nav_create(EN*, w1 x, w2 y, w3 z, w4 reach)` -> PH* or NULL, in `AI_PEND`: one at a time
- `_nav_create_any(EN*, const i32 (*targets)[3], w2 n, w3 reach)` -> PH* or NULL
- `_nav_start(EN*, PH* or NULL, d0 speed)` -> 1; `_nav_stop(EN*)`; `_nav_done(EN*)` -> 1 when idle
- `_nav_stable(EN*, w1, w2, w3)` -> 1; `_nav_block_changed(LVL*, w1, w2, w3)`; `_nav_should(EN*, w1, w2, w3)` -> 1: would that change ask for a new path
- `_nav_maxfall(EN*)` -> blocks it dares to fall; `_nav_visits(EN*)` after a change of `AI_FOLLOW` or `AI_NPATHLEN`; `_nav_surface(EN*, w1, w2, w3)` -> y

Positions (`out` is f64[3], result 1 or 0)
- `_ai_rand_pos(EN*, w1 h, w2 v, out)`, `_ai_rand_land(EN*, w1, w2, out)`
- `_ai_rand_away(EN*, w1, w2, const f64 from[3], out)`, `_ai_rand_towards(EN*, w1, w2, const f64 to[3], out, d0 max angle)`
- `_ai_rand_fly(EN*, out)`, `_ai_rand_swim(EN*, w1, w2, out)`, `_ai_rand_air`, `_ai_rand_hover`, `_ai_rand_land_away`, `_ai_rand_land_towards`: arguments at each function in `src/aicore.s`
- `_ai_walk_value(EN*, w1, w2, w3)` -> s0; `_ai_sky(LVL*, w1, w2, w3)` -> 1 when it sees the sky; `_ai_brightness(LVL*, w1, w2, w3)` -> s0
- `_ai_clear(LVL*, const f64 from[3], const f64 to[3], w3 fluids block)` -> 1 when nothing is between

Selectors
- `_ai_goal_add(EN*, w1 0 goals or 1 targets, w2 priority, const GL*, params)` -> slot or -1
- `_ai_goal_remove(EN*, const GL*)`, `_ai_goals_clear(EN*)`, `_ai_goal_running(EN*, const GL*)` -> 1
- `_ai_stroll_now(EN*)`: RandomStrollGoal.trigger

path.s
- `_path_init()` -> 0 or -1
- `_path_state(w0 state)` -> PT_*; `_path_land(w0 state)` -> 1 when pathfindable by land
- `_path_type(LVL*, w1, w2, w3)` -> PT_* of a walking mob's cell, neighbours included
- `_path_find(const PQ*, PH *out)` -> 1 or 0

## Shared goals
| Goal | Parameters | State bytes |
|---|---|---|
| `_gl_float` | none | 0 |
| `_gl_panic` | `GP_SPEED`, `GPN_*` | 24 |
| `_gl_stroll` | `GP_SPEED`, `GST_*` | 32 |
| `_gl_look_player`, `_gl_interact` | `GLP_*` | 24 |
| `_gl_look_around` | none | 24 |
| `_gl_melee` | `GP_SPEED`, `GML_*` | 48 |
| `_gl_leap` | `GLE_YD` | 24 |
| `_gl_nearest` | `GNT_*` | 24 |
| `_gl_hurt_by` | `GHB_*` | 8 |
| `_gl_avoid` | `GP_SPEED` (walk), `GAV_*` | 40 |
| `_gl_flee_sun` | `GP_SPEED` | 24 |
| `_gl_restrict_sun` | none | 0 |
| `_gl_open_door`, `_gl_break_door` | `GOD_*`, `GBD_*` | 40 |
| `_gl_follow_parent` | `GP_SPEED` | 24 |
| `_gl_breed` | `GP_SPEED`, `GBR_*` | 24 |
| `_gl_tempt` | `GP_SPEED`, `GTM_*` | 72 |
| `_gl_move_block` (RemoveBlockGoal: next search 10 goal ticks after a find), `_gl_walk_block` (MoveToBlockGoal: 100 to 200 after any search, drawn first) | `GP_SPEED`, `GMB_*` | 40 |
| `_gl_eat_block` | `GEB_ATE` | 8 |
| `_gl_bow` | `GP_SPEED`, `GBO_*` | 24 |
| `_gl_bow_or_melee` | the same plus `GBO_MELEE` | 80 |
| `_gl_ranged` | `GP_SPEED`, `GRA_*` | 8 |

## Ported, simplified, missing
### Proven against Horizon (`build/fixtures2`)
- Path type of all 37,840 block states.
- 1,920 searches (48 terrains; walk, swim, fly, amphibious): nodes, order, length, distance, target and the random afterwards.
- `atan2_degrees`: 20,000 angles.
- Goals and controls without physics: a cow and a zombie, 16,000 ticks, every field and the random. Covers float, stroll (land), look at player, look around, melee, nearest target, navigation, controls, body rotation, both selectors.
- `host_trace.bin` with the real `hostile.s` and `entity.s` (`test/t_aitrace.s`): 4,120 ticks of zombie, skeleton without a bow, creeper and spider: position, velocity, rotations, health, fire, random. Swell, bow and events are not compared.

### Tested by hand-worked values from the Rust, not by a recording
Panic, hurt by and its alert, avoid, leap, restrict sun, doors, follow parent, breed, tempt, move to block, eat block, bow, ranged, interact, dropping a player no mob may target, swimming and flying places, the values of Horizon's own unit tests for recomputing, falling, body rotation, worn heads, home. Two of these are thinner:
- `_gl_flee_sun`: the conditions and the draws of a failed search. Finding shade is not tested here: the test level has one light value.
- `_gl_bow_or_melee`: only through `test/t_hostile.s` with the real modules.

### Simplified
- A path keeps 128 nodes; a longer one is cut and `PH_REACHED` is 0. A search ends at 65,536 nodes. At most 64 targets.
- Collision overlaps count above 1e-7 for shapes that are not full cubes; Horizon differs between 1e-7 and 2e-7. Moving pistons do not collide. A box over 1,024 blocks counts as stuck.
- Alerting others happens at once, not after the tick. A scan takes at most 500 entities.
- `PV_HEADTYPE` holds one entity type, but a piglin head hides from piglins and piglin brutes. A mob's own worn head does not hide it from other mobs.
- All wooden doors sound like oak. The pitch comes from aicore's own random. A broken door's other half is left to neighbour updates.
- 1,024 AI records at once.

### Missing
- Scoreboard teams, illager friends as allies. A rider's navigation steering its mount. Shapes that depend on who asks (scaffolding, powder snow for leather boots).
- An item's own attack range (spear) and the vehicle's width in `_ai_in_reach`.
- No interface for: cracks on a door being broken, the sheep's head going down (entity event 10).
- `AnimalPanic` (brain mobs: armadillo, camel, nautilus, allay), brains, `FollowMob`, `BreathAir`, `TryFindWater`, climbing on powder snow, `InteractWithDoor` (piglin).
- `_gl_strike` does nothing to the local player without `SP_HURT`.
- The vindicator's flags and extra draw for `_gl_break_door` are the species' job.

### Tests
```
python3 -I test/path_ref.py build/t_path && python3 -I test/ai_ref.py build/t_path
tools/t.sh path pack rng jmath
tools/t.sh aicore path pack ray rng jmath blocks
```
`test/t_aitrace.s` names its own command. The two Python files are a second port of the same Rust, used where a Horizon file is missing.
