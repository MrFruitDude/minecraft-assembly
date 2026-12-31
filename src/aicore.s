; What every mob's AI is made of: controls, navigation, line of sight, goal selectors and the shared
; goals. docs/PARITY-ai.md is the manual. Ported from reference/horizon crates/horizon-client/src/mobs:
; goals.rs, goals/stroll.rs, animal_panic.rs, hurt_by.rs, doors.rs, nav.rs, control.rs, undead.rs
; (BowAttack, SkeletonWeapon), witch.rs (RangedAttack), world.rs (sight), ai.rs (server_ai_step).
;
; Another file gets only the constants and macros of the first part with
;     .set AI_DEFS_ONLY, 1
;     .include "../aicore.s"
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"

.ifndef AI_INC
.set AI_INC, 1
; Published layouts: fields are only ever added in reserved space, never moved.

; ---------------------------------------------------------------- WH: a reference to someone
; "who" is a u64: EN*, 1 = the local player, 0 = nobody. Stored longer than a tick it needs the id.
.set WH_WHO, 0
.set WH_ID, 8           ; i32 EN_ID when it was stored
.set WH_SIZE, 16

; TI: what _ai_info tells about a who
.set TI_POS, 0          ; f64[3]
.set TI_BOX, 24         ; f64[6]
.set TI_EYEY, 72        ; f64 absolute eye height
.set TI_VEL, 80         ; f64[3]
.set TI_HEALTH, 104     ; f32
.set TI_FLAGS, 108      ; u32 TIF_*
.set TI_WHO, 112        ; u64
.set TI_YAW, 120        ; f32 head yaw, pitch
.set TI_PITCH, 124
.set TI_SIZE, 128
.set TIF_ALIVE, 1
.set TIF_PLAYER, 2
.set TIF_CREATIVE, 4
.set TIF_SPECTATOR, 8
.set TIF_HIDDEN, 16     ; canBeSeenAsEnemy is false
.set TIF_SNEAK, 32
.set TIF_INVISIBLE, 64
.set TIF_BABY, 128
.set TIF_PRESENT, 256   ; PV only: there is a local player in PV_LEVEL

; PV: _ai_player, the local player as mobs see it. main.s fills it before the entities tick.
.set PV_FLAGS, 0        ; u32 TIF_*
.set PV_HEALTH, 4       ; f32
.set PV_POS, 8          ; f64[3]
.set PV_BOX, 32         ; f64[6]
.set PV_EYEY, 80        ; f64
.set PV_VEL, 88         ; f64[3]
.set PV_YAW, 112        ; f32
.set PV_PITCH, 116
.set PV_MAIN, 120       ; u32 item id in the main hand, off hand
.set PV_OFF, 124
.set PV_VIS, 128        ; f64 getVisibilityPercent without the head item, 0 = 1.0
.set PV_LEVEL, 136      ; LVL*
.set PV_ID, 144         ; i32 network id
.set PV_VEHICLE, 148    ; i32 network id of what it rides, 0 = nothing
.set PV_HEADTYPE, 152   ; u32 entity type id + 1 whose head it wears, 0 = none
.set PV_SIZE, 192

; AW: _ai_world, set before a level's entities tick
.set AW_FLAGS, 0        ; u32 AWF_*
.set AW_SEA, 4          ; i32 sea level
.set AW_AMBIENT, 8      ; f32 ambient light: 0 overworld, 0.1 nether
.set AW_DARKEN, 12      ; i32 sky darken 0..11
.set AW_SIZE, 32
.set AWF_BRIGHT, 1      ; Level.isBrightOutside
.set AWF_GRIEF, 2       ; mob griefing allowed
.set AWF_UNIANGER, 4    ; universal anger

; ---------------------------------------------------------------- goals
; GL: a goal, constant data. Functions get x0 EN*, x1 AI*, x2 state, x3 params.
.set GL_USE, 0          ; -> w0. can it start
.set GL_CONT, 8         ; -> w0. 0 = the same as GL_USE
.set GL_START, 16       ; 0 = nothing, also for stop and tick
.set GL_STOP, 24
.set GL_TICK, 32
.set GL_EVERY, 40       ; -> w0, asked instead of GF_EVERY. 0 = use the flag
.set GL_FLAGS, 48       ; u32 GF_*
.set GL_NAME, 56        ; cstr
.set GL_SIZE, 64
.set GF_MOVE, 1
.set GF_LOOK, 2
.set GF_JUMP, 4
.set GF_TARGET, 8
.set GF_EVERY, 16       ; requiresUpdateEveryTick
.set GF_NOINT, 32       ; not interruptable

; GE: one entry of a species' goal list
.set GE_PRIO, 0         ; i32
.set GE_GOAL, 8         ; const GL*, 0 ends the list
.set GE_PARAMS, 16
.set GE_SIZE, 24
.macro GOAL prio, goal, params=0
    .quad \prio, \goal, \params
.endm
.macro GOALS_END
    .quad 0, 0, 0
.endm
; name, flags, use, cont, start, stop, tick, every
.macro GOALDEF sym, flags, use, cont=0, start=0, stop=0, tick=0, every=0
    .section __TEXT,__cstring,cstring_literals
Lgln\@: .asciz "\sym"
    .section __DATA,__const
    .p2align 3
    .globl \sym
\sym: .quad \use, \cont, \start, \stop, \tick, \every, \flags, Lgln\@
    .text
.endm

; GS: a registered goal
.set GS_GOAL, 0
.set GS_PARAMS, 8
.set GS_PRIO, 16        ; i32
.set GS_RUN, 20         ; u32
.set GS_STATE, 24       ; the goal's own state, zeroed when it is registered
.set GS_STATELEN, 104
.set GS_SIZE, 128
.set AI_MAXGOALS, 32
.set AI_MAXTARGETS, 12

; TL: a list of ids (entity types, items). u32 count, then u32 ids. _ai_types fills it.

; SP: a species, constant data
.set SP_GOALS, 0        ; GE list
.set SP_TARGETS, 8      ; GE list or 0
.set SP_FLAGS, 16       ; u32 SPF_*
.set SP_NAV, 20         ; u32 NAV_*
.set SP_MOVE, 24        ; u32 MV_*
.set SP_LOOK, 28        ; u32 LK_*
.set SP_MP, 32          ; f32[4] MV_FLY: max turn. MV_SWIM: max turn x, max turn y, in water, outside
.set SP_LOOKMAX, 48     ; f32 LK_SWIM: max yaw from the body
.set SP_HEADX, 52       ; f32 getMaxHeadXRot, 0 = 40
.set SP_HEADY, 56       ; f32 getMaxHeadYRot, 0 = 75
.set SP_HEADSPD, 60     ; f32 getHeadRotSpeed, 0 = 10
.set SP_FLYSPEED, 64    ; f32 flying speed attribute
.set SP_PATHLEN, 68     ; f32 required path length, 0 = 16
.set SP_VISITMUL, 72    ; f32 max visited nodes multiplier, 0 = 1
.set SP_MALUS, 80       ; {i32 PT_*, f32 cost}..., ends with type -1. 0 = the defaults
.set SP_HURT, 88        ; fn(EN*, who) -> 1: doHurtTarget. 0 = _ent_hurt with ET_ATTACK
.set SP_WALKVAL, 96     ; fn(EN*, w1 x, w2 y, w3 z) -> s0: getWalkTargetValue. 0 = by SPF_ANIMAL/MONSTER
.set SP_CUSTOM, 104     ; fn(EN*, AI*): customServerAiStep, after navigation, before the controls
.set SP_MOVEFN, 112     ; fn(EN*, AI*): replaces the move control
.set SP_LOOKFN, 120     ; fn(EN*, AI*): replaces the look control
.set SP_STABLE, 128     ; fn(EN*, w1 x, w2 y, w3 z) -> 1: isStableDestination. 0 = by navigation
.set SP_SPARES, 136     ; fn(EN*, who) -> 1: must never be its target (canAttack is false)
.set SP_INIT, 144       ; fn(EN*, AI*): end of _ai_new
.set SP_SIZE, 192
.set SPF_FLOAT, 1       ; navigation: can float
.set SPF_OPENDOORS, 2
.set SPF_NOPASSDOORS, 4
.set SPF_OVERFENCES, 8
.set SPF_LAVAWALK, 16   ; strider
.set SPF_HCOST, 32      ; warden: steps cost their horizontal distance
.set SPF_BREACH, 64     ; NAV_WATER: may breach (dolphin)
.set SPF_SHALLOW, 128   ; NAV_AMPHI: prefers shallow water (frog)
.set SPF_ANIMAL, 256    ; walk target value: grass, then light
.set SPF_MONSTER, 512   ; walk target value: dark
.set SPF_SWIMGRAV, 1024 ; MV_SWIM applyGravity
.set SPF_HOVERS, 2048   ; MV_FLY hoversInPlace
.set SPF_HOMEPATH, 4096 ; creaking: paths stay within 32 blocks of AI_HOME

.set NAV_GROUND, 0
.set NAV_CLIMB, 1       ; WallClimberNavigation
.set NAV_WATER, 2
.set NAV_FLY, 3
.set NAV_AMPHI, 4
.set MV_GROUND, 0
.set MV_FLY, 1
.set MV_SWIM, 2         ; SmoothSwimmingMoveControl
.set MV_NONE, 3         ; goals or SP_CUSTOM drive the mob
.set LK_DEFAULT, 0
.set LK_SWIM, 1         ; SmoothSwimmingLookControl
.set LK_FIXED, 2        ; never resets the pitch
.set MOP_WAIT, 0
.set MOP_MOVE, 1
.set MOP_STRAFE, 2
.set MOP_JUMP, 3

; ---------------------------------------------------------------- paths
.set PT_BLOCKED, 0      ; PathType ordinals (crates/horizon-mod-vocab/src/entity/mobs.rs)
.set PT_OPEN, 1
.set PT_WALKABLE, 2
.set PT_WALKDOOR, 3
.set PT_TRAPDOOR, 4
.set PT_POWDERSNOW, 5
.set PT_ONPOWDERSNOW, 6
.set PT_FENCE, 7
.set PT_LAVA, 8
.set PT_WATER, 9
.set PT_WATERBORDER, 10
.set PT_RAIL, 11
.set PT_NORAIL, 12      ; UNPASSABLE_RAIL
.set PT_NEARFIRE, 13    ; FIRE_IN_NEIGHBOR
.set PT_FIRE, 14
.set PT_NEARDAMAGE, 15  ; DAMAGING_IN_NEIGHBOR
.set PT_DAMAGE, 16
.set PT_DOOROPEN, 17
.set PT_DOORWOOD, 18    ; closed, opens by hand
.set PT_DOORIRON, 19    ; closed, does not
.set PT_BREACH, 20
.set PT_LEAVES, 21
.set PT_HONEY, 22
.set PT_COCOA, 23
.set PT_CAUTIOUS, 24    ; DAMAGE_CAUTIOUS
.set PT_ONTRAPDOOR, 25
.set PT_BIGDANGER, 26   ; BIG_MOBS_CLOSE_TO_DANGER
.set PT_COUNT, 27

; PH: a path
.set PH_HAS, 0          ; u32 0 = no path
.set PH_LEN, 4          ; u32 nodes
.set PH_NEXT, 8         ; u32 next node. done when PH_NEXT >= PH_LEN
.set PH_REACHED, 12     ; u32 the last node is the target (within reach)
.set PH_TARGET, 16      ; i32[3]
.set PH_DIST, 28        ; f32 from the end to the target
.set PH_NODES, 32       ; {i32 x, y, z, u32 PT_*}[PH_MAX]
.set PH_MAX, 128        ; a longer path keeps its first PH_MAX nodes
.set PH_SIZE, 2080

; PQ: a question to _path_find
.set PQ_LEVEL, 0
.set PQ_RNG, 8          ; LR*, only drawn from by NAV_FLY
.set PQ_MALUS, 16       ; const f32[PT_COUNT]
.set PQ_TARGETS, 24     ; const i32[3]*
.set PQ_NTARGETS, 32    ; u32
.set PQ_KIND, 36        ; u32 NAV_*
.set PQ_FLAGS, 40       ; u32 PQF_*
.set PQ_REACH, 44       ; i32 Manhattan distance that counts as there
.set PQ_MAXLEN, 48      ; f32
.set PQ_MAXVISIT, 52    ; i32
.set PQ_WIDTH, 56       ; f32
.set PQ_HEIGHT, 60      ; f32
.set PQ_STEP, 64        ; f32 max up step
.set PQ_MAXFALL, 68     ; i32
.set PQ_POS, 72         ; f64[3]
.set PQ_HOME, 96        ; i32[3]
.set PQ_SEA, 108        ; i32
.set PQ_SIZE, 128
.set PQF_GROUND, 1
.set PQF_INWATER, 2
.set PQF_FLOAT, 4
.set PQF_OPENDOORS, 8
.set PQF_PASSDOORS, 16
.set PQF_OVERFENCES, 32
.set PQF_LAVAWALK, 64
.set PQF_HOME, 128
.set PQF_HCOST, 256
.set PQF_BREACH, 512
.set PQF_SHALLOW, 1024

; ---------------------------------------------------------------- AI: the state behind EN_AI
.set AI_EN, 0           ; EN* it belongs to, 0 = free
.set AI_ID, 8           ; i32 that EN's id
.set AI_FLAGS, 12       ; u32 AIF_*
.set AI_SPEC, 16        ; const SP*
.set AI_NAVF, 24        ; u32 SPF_* navigation bits, a copy the mob may change
.set AI_NKIND, 28       ; u32 NAV_*, may change (drowned)
.set AI_MKIND, 32       ; u32 MV_*
.set AI_LKIND, 36       ; u32 LK_*
.set AI_GOALDIS, 40     ; u32 GF_* no goal may use now
.set AI_TGTDIS, 44
.set AI_SPEEDATTR, 48   ; f64 movement speed attribute, modifiers included. From ET_SPEED
.set AI_FLYATTR, 56     ; f64
.set AI_FOLLOW, 64      ; f64 follow range. From ET_FOLLOW
.set AI_EYE, 72         ; f32 eye height above the feet. From ET_EYE
.set AI_STEP, 76        ; f32 max up step. From ET_STEP
.set AI_HEADX, 80       ; f32
.set AI_HEADY, 84
.set AI_HEADSPD, 88
.set AI_GROWTH, 92      ; i32 AgeableMob age: below 0 = baby, above 0 = cannot breed yet
.set AI_INLOVE, 96      ; i32 ticks of love left
.set AI_USING, 100      ; i32 ticks the held item has been in use, 0 = not
.set AI_USEHAND, 104    ; u32 0 main, 1 off
.set AI_LASTDMG, 108    ; i32 damage type id of the last hit, -1 none
.set AI_LASTDMGAGE, 112 ; i32 EN_AGE then
.set AI_HURTBYAGE, 116  ; i32 EN_AGE when AI_HURTBY was set
.set AI_HURTBY, 120     ; WH getLastHurtByMob
.set AI_TGT, 136        ; WH the target. EN_TARGET mirrors its WH_WHO
.set AI_HOME, 152       ; i32[3]
.set AI_HOMER, 164      ; i32 radius, -1 = no home
; move control
.set AI_MW, 168         ; f64[3] wanted position
.set AI_MSPD, 192       ; f64 speed modifier
.set AI_MFWD, 200       ; f32 strafe
.set AI_MRIGHT, 204
.set AI_MOP, 208        ; u32 MOP_*
; look control
.set AI_LYSPD, 212      ; f32
.set AI_LW, 216         ; f64[3]
.set AI_LXMAX, 240      ; f32
.set AI_LCOOL, 244      ; i32
; body rotation
.set AI_BSTABLE, 248    ; i32
.set AI_BHEAD, 252      ; f32
; navigation
.set AI_NTICK, 256      ; i64
.set AI_NSTUCKT, 264    ; i64 tick of the last stuck check
.set AI_NSTUCKP, 272    ; f64[3]
.set AI_NTONODE, 296    ; i32[3] node the timeout runs for
.set AI_NREACH, 308     ; i32
.set AI_NTOTIMER, 312   ; i64
.set AI_NTOLAST, 320    ; i64 game time
.set AI_NTOLIMIT, 328   ; f64
.set AI_NSPD, 336       ; f64 speed modifier
.set AI_NRECOMP, 344    ; i64 game time of the last recomputation
.set AI_NTARGET, 352    ; i32[3]
.set AI_NVISIT, 364     ; i32 max visited nodes
.set AI_NCLIMB, 368     ; i32[3]
.set AI_NVISITMUL, 380  ; f32
.set AI_NPATHLEN, 384   ; f32 required path length
.set AI_NWAYPT, 388     ; f32 max distance to waypoint
; line of sight, forgotten every tick
.set AI_NSEEN, 392      ; u32
.set AI_SEENBITS, 396   ; u32
.set AI_SEEN, 400       ; u64 who[16]
.set AI_MAXSEEN, 16
.set AI_MALUS, 528      ; f32[32] by PT_*
; selectors
.set AI_NGOALS, 656     ; u32
.set AI_NTARGETS, 660
.set AI_GOALLOCK, 664   ; i8[4] slot that holds MOVE, LOOK, JUMP, TARGET, -1 = none
.set AI_TGTLOCK, 668
.set AI_USER, 672       ; 128 bytes for the species' own use, zeroed by _ai_new
.set AI_PLAYERHIT, 800  ; i32 EN_AGE + 1 when the player last hurt it (setLastHurtByPlayer), 0 = never. The kill counts for
                        ; the player while EN_AGE + 1 - this is below 100, also when a mob or a fall has the last blow
.set AI_RSV, 804
.set AI_GOALS, 1024     ; GS[AI_MAXGOALS]
.set AI_TARGETS, 5120   ; GS[AI_MAXTARGETS]
.set AI_PATH, 6656      ; PH being followed
.set AI_PEND, 8736      ; PH found by canUse, taken by start
.set AI_SIZE, 10880
.set AIF_JUMP, 1        ; JumpControl: asked for this tick
.set AIF_JUMPING, 2     ; LivingEntity.jumping: the travel code reads it
.set AIF_PANIC, 4
.set AIF_BLIND, 8       ; sees nobody (stunned ravager)
.set AIF_AVOIDSUN, 16
.set AIF_SURFACE, 32    ; navigation may aim below the surface
.set AIF_STUCK, 64
.set AIF_DELAYED, 128   ; a recomputation waits
.set AIF_MOBRIDER, 256  ; a mob rides it: the body does not follow the head
.set AIF_SEATED, 512    ; it rides something: ground navigation works in the air
.set AIF_CLIMBTO, 1024
.set AIF_HASTARGET, 2048 ; AI_NTARGET is set
.set AIF_NOLOOK, 4096   ; the look control waits (angry bee)
.set AIF_FROZEN, 8192   ; navigation and controls wait (watched creaking)
.set AIF_TAME, 16384
.set AIF_SITTING, 32768
.set AIF_NAVWAIT, 65536   ; the navigation alone waits (a bee at its flower)
.set AIF_NOBODY, 131072   ; the body does not turn after the head (an armadillo in its shell)

; ---------------------------------------------------------------- goal parameters
; every fn is optional (0). "filter" is fn(EN* self, who) -> w0
.set GP_SPEED, 0        ; f64, first in every goal that moves
; _gl_panic
.set GPN_WATER, 8       ; i32 always look for water this far. 0 = 5, only while burning
.set GPN_TAG, 12        ; u32 damage tag index + 1. 0 = minecraft:panic_causes
; _gl_stroll
.set GST_INTERVAL, 8    ; i32, 0 = 120
.set GST_FLAGS, 12      ; u32 GSTF_*
.set GST_PROB, 16       ; f32 GSTF_DRY: chance of any position, usually 0.001
.set GST_POSFN, 24      ; fn(EN*, f64 out[3]) -> w0
.set GST_GATE, 32       ; fn(EN*) -> w0
.set GSTF_DRY, 1        ; WaterAvoidingRandomStrollGoal
.set GSTF_FLY, 2        ; WaterAvoidingRandomFlyingGoal
.set GSTF_SWIM, 4       ; RandomSwimmingGoal
.set GSTF_NOIDLE, 8     ; checkNoActionTime is false
; _gl_look_player, _gl_interact
.set GLP_RANGE, 0       ; f32
.set GLP_PROB, 4        ; f32, 0 = 0.02
.set GLP_FLAGS, 8       ; u32 1 only horizontal, 2 mobs instead of players
.set GLP_TYPES, 16      ; const TL*, mobs of these types. 0 = any
; _gl_melee
.set GML_FLAGS, 8       ; u32 GMLF_*
.set GML_INTERVAL, 12   ; i32, 0 = 20
.set GML_BABY, 16       ; i32 for a baby, 0 = the same
.set GML_STRIKE, 24     ; fn(EN*, who, const TI*, i32 *untilAttack): replaces checkAndPerformAttack
.set GMLF_FOLLOW, 1     ; followingTargetEvenIfNotSeen
.set GMLF_ZOMBIE, 2     ; raised arms
.set GMLF_NOSWING, 4
; _gl_leap
.set GLE_YD, 0          ; f32
; _gl_nearest
.set GNT_FLAGS, 0       ; u32 GNTF_*
.set GNT_INTERVAL, 4    ; i32 randomInterval, 0 = 10, -1 = every time
.set GNT_TYPES, 8       ; const TL*
.set GNT_FILTER, 16     ; filter on each candidate
.set GNT_GATE, 24       ; fn(EN*) -> w0 before anything else
.set GNT_WHEN, 32       ; fn(EN*) -> w0 after the interval's draw
.set GNT_BEYOND, 40     ; f64 squared distance a target must exceed, 0 = none
.set GNT_SCALE, 48      ; f64 of the follow range, 0 = 1
.set GNT_MEMORY, 56     ; i32 unseen memory ticks, 0 = 60
.set GNTF_SEE, 1        ; mustSee
.set GNTF_PLAYER, 2     ; players
.set GNTF_MOBS, 4       ; mobs (GNT_TYPES, or every type the filter takes)
; _gl_hurt_by
.set GHB_FLAGS, 0       ; u32 1 alert others of its type
.set GHB_IGNORE, 8      ; const TL* attackers it ignores
.set GHB_EXCEPT, 16     ; const TL* types it does not alert
.set GHB_ALERTIF, 24    ; filter on who is alerted
; _gl_avoid
.set GAV_SPRINT, 8      ; f64
.set GAV_DIST, 16       ; f32
.set GAV_FLAGS, 20      ; u32 1 = players, else GAV_TYPES
.set GAV_TYPES, 24      ; const TL*
.set GAV_FILTER, 32     ; filter
.set GAV_WHEN, 40       ; fn(EN*) -> w0
; _gl_open_door
.set GOD_CLOSE, 0       ; u32 close it behind
; _gl_break_door
.set GBD_TIME, 0        ; i32, at least 240
.set GBD_VALID, 8       ; fn(EN*) -> w0: difficulty allows it. 0 = hard only
; _gl_breed
.set GBR_MATE, 8        ; fn(EN*, EN* other) -> w0. 0 = same type
.set GBR_BREED, 16      ; fn(EN*, EN* partner): spawn the child
; _gl_tempt
.set GTM_ITEMS, 8       ; const TL* item ids
.set GTM_SCARE, 16      ; u32 a moving player scares it
.set GTM_STOP, 24       ; f64, 0 = 2.5
; _gl_move_block
.set GMB_RANGE, 8       ; i32
.set GMB_VRANGE, 12     ; i32
.set GMB_VALID, 16      ; fn(EN*, w1 x, w2 y, w3 z) -> w0
.set GMB_THERE, 24      ; fn(EN*, w1 x, w2 y, w3 z): each tick while it stands there
.set GMB_NEAR, 32       ; f64 accepted distance, 0 = 1
.set GMB_GATE, 40       ; fn(EN*) -> w0
; _gl_eat_block
.set GEB_ATE, 0         ; fn(EN*): Mob.ate
; _gl_bow, _gl_bow_or_melee
.set GBO_INTERVAL, 8    ; i32
.set GBO_HARD, 12       ; i32 on hard, 0 = the same
.set GBO_RADIUS, 16     ; f32
.set GBO_SHOOT, 24      ; fn(EN*, who, s0 power)
.set GBO_MELEE, 32      ; const melee params, for _gl_bow_or_melee
; _gl_ranged
.set GRA_MIN, 8         ; i32
.set GRA_MAX, 12        ; i32
.set GRA_RADIUS, 16     ; f32
.set GRA_FLAGS, 20      ; u32 1 = keeps moving in range
.set GRA_FIRE, 24       ; fn(EN*, who, s0 power)
.endif

; ================================================================ code
.ifndef AI_DEFS_ONLY
.set AI_POOL, 1024      ; AI records
; PB records of path.s (_path_rec), see there
.set PB_TYPE, 0
.set PB_FLAGS, 1
.set PB_MORE, 3
.set PB_TOP, 4
.set PBF_LAND, 1
.set PBF_WATER, 2
.set PBF_FWATER, 8
.set PBF_FLAVA, 16
.set PBF_AIR, 32
.set PBM_COLL, 2
.set PBM_CAULDRON, 8
; ai_blk: what the goals want to know about a block, u8 by block id
.set BB_DOORFENCE, 1    ; name ends with _door or fence
.set BB_HANDDOOR, 2     ; a door a hand opens
.set BB_GRASS, 4        ; grass_block
.set BB_EDIBLE, 8       ; #edible_for_sheep
.set BB_LAVA, 16        ; minecraft:lava
.set BB_DOOR, 32        ; #doors, iron too
.set BB_MAX, 4096

.zerofill __DATA,__bss,ai_pool,AI_POOL*AI_SIZE,4
.zerofill __DATA,__bss,ai_own,AI_POOL*8,3       ; EN* of each record, 0 = free
.zerofill __DATA,__bss,ai_tasin,257*8,3
.zerofill __DATA,__bss,ai_tcos,257*8,3
.zerofill __DATA,__bss,ai_blk,BB_MAX,3
.zerofill __DATA,__bss,ai_g,256,4
.zerofill __DATA,__bss,_ai_player,PV_SIZE,4
.globl _ai_player
; ai_g
.set AG_HI, 0           ; u32 records ever used
.set AG_CUR, 4          ; u32 where the search for a free one starts
.set AG_PANIC, 8        ; i32 tags: #panic_causes, #no_anger, entities' #no_anger_from_wind_charge
.set AG_NOANGER, 12
.set AG_NOWIND, 16
.set AG_TDOORS, 20      ; #doors, #edible_for_sheep
.set AG_TEDIBLE, 24
.set AG_MOBATTACK, 28   ; damage types
.set AG_WIND, 32
.set AG_CREEPER, 36     ; entity types
.set AG_GHAST, 40
.set AG_GOLEM, 44
.set AG_BOW, 48         ; item
.set AG_SOPEN, 52       ; sounds
.set AG_SCLOSE, 56
.set AG_DIRT, 60        ; states
.set AG_GRASS, 64
.set AG_SHAPES, 72      ; SH*, boxes, ET*
.set AG_BOXES, 80
.set AG_ET, 88
.set AG_PHANTOM, 68     ; entity types again
.set AG_ZPIGLIN, 128
.set AG_LR, 96          ; LR for sounds, where vanilla takes the level's

.section __DATA,__data
.p2align 3
.globl _ai_world
_ai_world:
    .long AWF_BRIGHT | AWF_GRIEF, 63
    .float 0
    .long 0
    .space AW_SIZE - 16

.section __TEXT,__const
.p2align 3
; jmath/fdlibm.rs: k_sin.c, k_cos.c and e_rem_pio2.c coefficients
ai_ks:  .quad 0xbfc5555555555549, 0x3f8111111110f8a6, 0xbf2a01a019c161d5
        .quad 0x3ec71de357b1fe7d, 0xbe5ae5e68a2b9ceb, 0x3de5d93a5acfd57c
ai_kc:  .quad 0x3fa555555555554c, 0xbf56c16c16c15177, 0x3efa01a019cb1590
        .quad 0xbe927e4f809c52ad, 0x3e21ee9ebdb4b1c4, 0xbda8fae9be8838d4
ai_rp:  .quad 0x3fe45f306dc9c883, 0x3ff921fb54400000, 0x3dd0b4611a626331
        .quad 0x3dd0b4611a600000, 0x3ba3198a2e037073, 0x3ba3198a2e000000
        .quad 0x397b839a252049c1
; geometry/trig.rs fdlibm_asin: PS0..PS5, QS1..QS4, PIO2_HI, PIO2_LO, PIO4_HI
ai_as:  .double 1.66666666666666657415e-01, -3.25565818622400915405e-01, 2.01212532134862925881e-01
        .double -4.00555345006794114027e-02, 7.91534994289814532176e-04, 3.47933107596021167570e-05
        .double -2.40339491173441421878e+00, 2.02094576023350569471e+00, -6.88283971605453293030e-01
        .double 7.70381505559019352791e-02
        .double 1.57079632679489655800e+00, 6.12323399573676603587e-17, 7.85398163397448278999e-01
; geometry/trig.rs atan2
ai_at:  .quad 4805340802404319232, 6910469410427058090, 0x3fc5555555555555
        .quad 0x3ff921fb54442d18, 0x400921fb54442d18, 0x404ca5dc00000000        ; pi/2, pi, RAD_TO_DEG widened
; control.rs
ai_c:   .quad 0x3e90c6f7c0000000    ; 2.5000003e-7f widened (checked by t_aicore)
        .quad 0x3ee4f8b580000000    ; 1.0e-5f widened
.set C_ARRIVED, 0
.set C_EPS, 8
.p2align 2
ai_npio2: ; high words of n pi/2, n = 1..32
    .long 0x3ff921fb, 0x400921fb, 0x4012d97c, 0x401921fb, 0x401f6a7a, 0x4022d97c, 0x4025fdbb, 0x402921fb
    .long 0x402c463a, 0x402f6a7a, 0x4031475c, 0x4032d97c, 0x40346b9c, 0x4035fdbb, 0x40378fdb, 0x403921fb
    .long 0x403ab41b, 0x403c463a, 0x403dd85a, 0x403f6a7a, 0x40407e4c, 0x4041475c, 0x4042106c, 0x4042d97c
    .long 0x4043a28c, 0x40446b9c, 0x404534ac, 0x4045fdbb, 0x4046c6cb, 0x40478fdb, 0x404858eb, 0x404921fb
ai_f:   .long 0x3c8efa35            ; DEG_TO_RAD
.p2align 3

; ---------------------------------------------------------------- mathematics

; k_sin with fused multiply-adds. d0 x, d1 y, w9 reduced -> d0. Clobbers d2-d5, d16, d17, x10
ai_ksin:
    ADR x10, ai_ks
    fmul d2, d0, d0                     ; z
    fmul d3, d2, d0                     ; v
    ldp d16, d17, [x10, #32]
    fmadd d4, d2, d17, d16
    ldp d16, d17, [x10, #16]
    fmadd d4, d2, d4, d17
    fmadd d4, d2, d4, d16
    ldp d16, d17, [x10]
    fmadd d4, d2, d4, d17               ; r
    cbnz w9, 1f
    fmadd d5, d2, d4, d16
    fmadd d0, d3, d5, d0
    ret
1:  fmov d5, #0.5
    fmul d5, d5, d1
    fmsub d5, d3, d4, d5
    fmsub d5, d2, d5, d1
    fmadd d5, d3, d16, d5
    fadd d0, d0, d5
    ret

; k_cos with fused multiply-adds. d0 x, d1 y, w8 high word of the argument -> d0. Clobbers the same + d6, d7
ai_kcos:
    ADR x10, ai_kc
    fmul d2, d0, d0                     ; z
    ldp d16, d17, [x10, #32]
    fmadd d4, d2, d17, d16
    ldp d16, d17, [x10, #16]
    fmadd d4, d2, d4, d17
    fmadd d4, d2, d4, d16
    ldp d16, d17, [x10]
    fmadd d4, d2, d4, d17
    fmadd d4, d2, d4, d16               ; p
    fmul d5, d0, d1                     ; x y
    fmul d6, d2, d2                     ; z z
    fmov d16, #0.5
    fmov d17, #1.0
    MOV32 w10, 0x3fd33333
    cmp w8, w10
    b.gt 1f
    fmsub d7, d6, d4, d5
    fmadd d7, d16, d2, d7
    fsub d0, d17, d7
    ret
1:  fmov d3, #0.28125
    MOV32 w10, 0x3fe90000
    cmp w8, w10
    b.gt 2f
    sub w10, w8, #0x200, lsl #12
    lsl x10, x10, #32
    fmov d3, x10
2:  fnmsub d7, d16, d2, d3              ; z/2 - qx
    fsub d17, d17, d3                   ; 1 - qx
    fnmsub d5, d6, d4, d5               ; z r - x y
    fsub d7, d7, d5
    fsub d0, d17, d7
    ret

; rem_pio2 with fused multiply-adds. d0 x -> w11 n, d0 y0, d1 y1. Clobbers d2-d7, d16-d19, x10, x12-x14
ai_rempio2:
    fmov x12, d0
    asr x12, x12, #32                   ; hx
    and w8, w12, #0x7fffffff            ; ix, stays for ai_kcos
    ADR x10, ai_rp
    MOV32 w13, 0x4002d97c
    cmp w8, w13
    b.ge 3f
    MOV32 w13, 0x3ff921fb
    ldp d2, d3, [x10, #8]               ; PIO2_1, PIO2_1T
    ldp d4, d5, [x10, #24]              ; PIO2_2, PIO2_2T
    fabs d6, d0                         ; the negative side is the mirror image
    fsub d6, d6, d2
    fneg d7, d3
    cmp w8, w13
    b.ne 1f
    fsub d6, d6, d4
    fneg d7, d5
1:  fadd d2, d6, d7
    fsub d1, d6, d2
    fadd d1, d1, d7
    fmov d0, d2
    mov w11, #1
    b 8f
3:  fabs d2, d0                         ; t
    ldp d3, d4, [x10]                   ; INVPIO2, PIO2_1
    fmov d5, #0.5
    fmadd d5, d2, d3, d5
    frintz d5, d5                       ; fnum
    fcvtzs w11, d5
    fmsub d6, d5, d4, d2                ; r
    ldr d7, [x10, #16]
    fmul d7, d5, d7                     ; w
    fsub d0, d6, d7                     ; y0
    cmp w11, #32
    b.gt 4f
    ADR x13, ai_npio2
    add x13, x13, w11, uxtw #2
    ldur w13, [x13, #-4]
    cmp w8, w13
    b.ne 7f                             ; cannot have lost bits
4:
    lsr w13, w8, #20
    fmov x14, d0
    ubfx x14, x14, #52, #11
    sub w14, w13, w14
    cmp w14, #16
    b.le 7f
    fmov d16, d6
    ldp d17, d18, [x10, #24]
    fmul d19, d5, d17
    fsub d6, d16, d19
    fsub d16, d16, d6
    fsub d16, d19, d16
    fmadd d7, d5, d18, d16
    fsub d0, d6, d7
    fmov x14, d0
    ubfx x14, x14, #52, #11
    sub w14, w13, w14
    cmp w14, #49
    b.le 7f
    fmov d16, d6
    ldp d17, d18, [x10, #40]
    fmul d19, d5, d17
    fsub d6, d16, d19
    fsub d16, d16, d6
    fsub d16, d19, d16
    fmadd d7, d5, d18, d16
    fsub d0, d6, d7
7:  fsub d1, d6, d0
    fsub d1, d1, d7
8:  tbz w12, #31, 9f
    neg w11, w11
    fneg d0, d0
    fneg d1, d1
9:  ret

; ai_sin(d0) -> d0, ai_cos(d0) -> d0: jmath::sin and cos on arm64 (fdlibm.rs sin_fma, cos_fma)
ai_sin:
    mov w15, #0
    b 1f
ai_cos:
    mov w15, #1
1:  fmov x8, d0
    ubfx x8, x8, #32, #31               ; ix
    movi d1, #0
    MOV32 w9, 0x3e400000
    cmp w8, w9
    b.lt 6f
    MOV32 w9, 0x3fe921fb
    cmp w8, w9
    b.gt 2f
    mov w9, #0
    cbz w15, ai_ksin
    b ai_kcos
2:  MOV32 w9, 0x413921fb
    cmp w8, w9
    b.gt 7f
    stp x29, x30, [sp, #-16]!
    bl ai_rempio2
    add w11, w11, w15                   ; cos(x) = sin(x + pi/2)
    mov w9, #1
    tbnz w11, #0, 3f
    bl ai_ksin
    b 4f
3:  bl ai_kcos
4:  fneg d1, d0
    tst w11, #2
    fcsel d0, d1, d0, ne
    ldp x29, x30, [sp], #16
    ret
6:  fmov d1, #1.0
    cmp w15, #0
    fcsel d0, d0, d1, eq
    ret
7:  cbnz w15, 8f                        ; far outside anything an AI asks
    b _sin
8:  b _cos

; asin of 0..1 (fdlibm_asin). d0 -> d0. Clobbers d1-d7, d16-d19, x9, x10
ai_asin:
    ADR x10, ai_as
    fmov x9, d0
    lsr x9, x9, #32
    lsr w8, w9, #20
    cbz x9, 9f
    mov w1, #0x3ff
    cmp w8, w1
    b.eq 5f
    fmov d1, d0
    mov w1, #0x3fe
    cmp w8, w1
    b.ge 1f
    fmul d2, d1, d1                     ; t
    b 2f
1:  fmov d3, #1.0
    fsub d3, d3, d1
    fmov d4, #0.5
    fmul d2, d3, d4
2:  ldp d16, d17, [x10, #32]            ; PS4, PS5
    fmul d3, d2, d17
    fadd d3, d3, d16
    ldp d16, d17, [x10, #16]            ; PS2, PS3
    fmul d3, d3, d2
    fadd d3, d3, d17
    fmul d3, d3, d2
    fadd d3, d3, d16
    ldp d16, d17, [x10]
    fmul d3, d3, d2
    fadd d3, d3, d17
    fmul d3, d3, d2
    fadd d3, d3, d16
    fmul d3, d3, d2                     ; p
    ldp d16, d17, [x10, #64]            ; QS3, QS4
    fmul d4, d2, d17
    fadd d4, d4, d16
    ldp d16, d17, [x10, #48]            ; QS1, QS2
    fmul d4, d4, d2
    fadd d4, d4, d17
    fmul d4, d4, d2
    fadd d4, d4, d16
    fmul d4, d4, d2
    fmov d5, #1.0
    fadd d4, d4, d5                     ; q
    fdiv d5, d3, d4                     ; p/q
    b.ge 3f                             ; flags of the exponent test still stand
    fmul d5, d1, d5
    fadd d0, d1, d5
    ret
3:  fsqrt d6, d2                        ; s
    ldp d16, d17, [x10, #80]            ; PIO2_HI, PIO2_LO
    ldr d18, [x10, #96]
    MOV32 w1, 0x3fef3333
    cmp w9, w1
    b.lt 4f
    fmul d5, d6, d5
    fadd d5, d6, d5
    fadd d5, d5, d5
    fsub d5, d5, d17
    fsub d0, d16, d5
    ret
4:  fmov x1, d6
    and x1, x1, #0xffffffff00000000
    fmov d7, x1                         ; w
    fmul d19, d7, d7
    fsub d19, d2, d19
    fadd d4, d6, d7
    fdiv d19, d19, d4                   ; c
    fadd d4, d6, d6
    fmul d4, d4, d5
    fadd d19, d19, d19
    fsub d19, d17, d19
    fsub d4, d4, d19                    ; p
    fadd d7, d7, d7
    fsub d7, d18, d7                    ; q
    fsub d4, d4, d7
    fsub d0, d18, d4
    ret
5:  ldp d16, d17, [x10, #80]
    fmul d1, d0, d16
    fmul d2, d0, d17
    fadd d0, d1, d2
9:  ret

; the tables of trig::atan2
ai_tables:
    ENTER
    ADR x19, ai_tasin
    ADR x20, ai_tcos
    mov w21, #0
1:  scvtf d0, w21, #8
    bl ai_asin
    str d0, [x19, w21, uxtw #3]
    bl ai_cos
    str d0, [x20, w21, uxtw #3]
    add w21, w21, #1
    cmp w21, #257
    b.lo 1b
    LEAVE

; ai_atan2(d0 y, d1 x) -> d0: Mth.atan2. Clobbers d2-d7, d16-d18, x8-x12
ai_atan2:
    fmul d2, d1, d1
    fmul d3, d0, d0
    fadd d2, d2, d3                     ; d2
    fcmp d2, d2
    b.vs 9f
    fcmp d0, #0.0
    cset w8, mi
    fabs d3, d0
    fcsel d0, d3, d0, mi
    fcmp d1, #0.0
    cset w9, mi
    fabs d3, d1
    fcsel d1, d3, d1, mi
    fcmp d0, d1
    cset w10, gt
    fcsel d3, d0, d1, gt                ; the longer one is x
    fcsel d0, d1, d0, gt
    fmov d1, d3
    ADR x11, ai_at
    fmov d4, #0.5
    fmul d4, d4, d2                     ; half
    fmov x12, d2
    ldr x13, [x11, #8]
    sub x12, x13, x12, asr #1
    fmov d5, x12                        ; r
    fmov d6, #1.5
    fmul d7, d4, d5
    fmul d7, d7, d5
    fsub d7, d6, d7
    fmul d5, d5, d7
    fmul d1, d1, d5
    fmul d0, d0, d5
    ldr d6, [x11]
    fadd d7, d6, d0                     ; yp
    fmov x12, d7
    sxtw x12, w12
    fsub d7, d7, d6                     ; s_phi
    ADR x13, ai_tcos
    ldr d16, [x13, x12, lsl #3]
    ADR x13, ai_tasin
    ldr d17, [x13, x12, lsl #3]
    fmul d16, d0, d16
    fmul d18, d1, d7
    fsub d16, d16, d18                  ; sd
    fmul d18, d16, d16
    fmov d7, #6.0
    fadd d18, d7, d18
    fmul d18, d18, d16
    ldr d7, [x11, #16]
    fmul d18, d18, d7
    fadd d0, d17, d18
    ldp d6, d7, [x11, #24]
    cbz w10, 1f
    fsub d0, d6, d0
1:  cbz w9, 2f
    fsub d0, d7, d0
2:  cbz w8, 3f
    fneg d0, d0
3:  ret
9:  fmov d0, d2
    ret

; ai_deg(d0 y, d1 x) -> s0: trig::atan2_degrees
ai_deg:
    stp x29, x30, [sp, #-16]!
    bl ai_atan2
    ADR x11, ai_at
    ldr d1, [x11, #40]
    fmul d0, d0, d1
    fcvt s0, d0
    ldp x29, x30, [sp], #16
    ret

; ai_fmod360(s0) -> s0: the float remainder. Clobbers d16, d17, x9
ai_fmod360:
    fcvt d16, s0
    mov w9, #360
    scvtf d17, w9
    fdiv d18, d16, d17
    frintz d18, d18
    fmul d18, d18, d17
    fsub d16, d16, d18
    fcvt s0, d16
    ret

; ai_wrap(s0) -> s0: Mth.wrapDegrees. Clobbers d16-d18, x9
ai_wrap:
    fcvt d16, s0
    mov w9, #360
    scvtf d17, w9
    fdiv d18, d16, d17
    frintz d18, d18
    fmul d18, d18, d17
    fsub d16, d16, d18
    mov w9, #180
    scvtf d18, w9
    fcmp d16, d18
    b.lt 1f
    fsub d16, d16, d17
1:  fneg d18, d18
    fcmp d16, d18
    b.pl 2f
    fadd d16, d16, d17
2:  fcvt s0, d16
    ret

; ai_turn(s0 from, s1 to, s2 most) -> s0 = wrap(to - from) within +-most. Keeps s1, s2, s3
ai_turn:
    mov x10, x30
    fsub s0, s1, s0
    bl ai_wrap
    fneg s16, s2
    fmax s0, s0, s16
    fmin s0, s0, s2
    ret x10

; ai_rotlerp(s0 from, s1 to, s2 most) -> s0 in 0..360 (MoveControl.rotlerp)
ai_rotlerp:
    mov x11, x30
    fmov s3, s0
    bl ai_turn
    fadd s0, s3, s0
    mov w9, #360
    scvtf s16, w9
    fcmp s0, #0.0
    b.pl 1f
    fadd s0, s0, s16
    ret x11
1:  fcmp s0, s16
    b.le 2f
    fsub s0, s0, s16
2:  ret x11

; ai_towards(s0 from, s1 to, s2 most) -> s0 (Control.rotateTowards)
ai_towards:
    mov x11, x30
    fmov s3, s0
    bl ai_turn
    fadd s0, s3, s0
    ret x11

; ai_ifneeded(s0 base, s1 target, s2 most) -> s0 (Mth.rotateIfNecessary)
ai_ifneeded:
    mov x11, x30
    bl ai_turn
    fsub s0, s1, s0
    ret x11

; ---------------------------------------------------------------- blocks

; ai_get(EN*, w1 x, w2 y, w3 z) -> w0 state
ai_get:
    ldr x0, [x0, #EN_LEVEL]
    b _lvl_get
; ai_pb(EN*, w1 x, w2 y, w3 z) -> x0 PB*
ai_pb:
    stp x29, x30, [sp, #-16]!
    ldr x0, [x0, #EN_LEVEL]
    bl _lvl_get
    ldp x29, x30, [sp], #16
    b _path_rec
; ai_stf(EN*, w1 x, w2 y, w3 z) -> w0 ST_FLAGS
ai_stf:
    stp x29, x30, [sp, #-16]!
    ldr x0, [x0, #EN_LEVEL]
    bl _lvl_get
    bl _st_rec
    cbz x0, 1f
    ldr w0, [x0, #ST_FLAGS]
1:  ldp x29, x30, [sp], #16
    ret
; ai_bb(EN*, w1 x, w2 y, w3 z) -> w0 BB_*
ai_bb:
    stp x29, x30, [sp, #-16]!
    ldr x0, [x0, #EN_LEVEL]
    bl _lvl_get
    ldp x29, x30, [sp], #16
; ai_bbst(w0 state) -> w0 BB_*
ai_bbst:
    stp x29, x30, [sp, #-16]!
    bl _st_rec
    cbz x0, 1f
    ldrh w1, [x0, #ST_BLOCK]
    ADR x2, ai_blk
    ldrb w0, [x2, w1, uxtw]
1:  ldp x29, x30, [sp], #16
    ret
; ai_feet(EN*) -> w1, w2, w3: the block its position is in. Keeps x0
ai_feet:
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    ret
; ai_eye(EN*) -> d0, d1, d2. Clobbers x9
ai_eye:
    ldr x9, [x0, #EN_AI]
    ldp d0, d1, [x0, #EN_POS]
    ldr s2, [x9, #AI_EYE]
    fcvt d2, s2
    fadd d1, d1, d2
    ldr d2, [x0, #EN_POS+16]
    ret

; ---------------------------------------------------------------- controls (control.rs)

; _ai_look_at(EN*, d0 x, d1 y, d2 z): Mob.lookAt with the mob's own head speed
FN _ai_look_at
    ldr x9, [x0, #EN_AI]
    ldr s3, [x9, #AI_HEADSPD]
    ldr s4, [x9, #AI_HEADX]
; _ai_look_speed(EN*, d0, d1, d2, s3 yaw speed, s4 max pitch): LookControl.setLookAt
FN _ai_look_speed
    ldr x9, [x0, #EN_AI]
    stp d0, d1, [x9, #AI_LW]
    str d2, [x9, #AI_LW+16]
    str s3, [x9, #AI_LYSPD]
    str s4, [x9, #AI_LXMAX]
    mov w10, #2
    str w10, [x9, #AI_LCOOL]
    ret

; _ai_want(EN*, d0 x, d1 y, d2 z, d3 speed): MoveControl.setWantedPosition
FN _ai_want
    ldr x9, [x0, #EN_AI]
    stp d0, d1, [x9, #AI_MW]
    stp d2, d3, [x9, #AI_MW+16]
    ldr w10, [x9, #AI_MOP]
    cmp w10, #MOP_JUMP
    b.eq 1f
    mov w10, #MOP_MOVE
    str w10, [x9, #AI_MOP]
1:  ret

; _ai_strafe(EN*, s0 forward, s1 right): MoveControl.strafe
FN _ai_strafe
    ldr x9, [x0, #EN_AI]
    mov w10, #MOP_STRAFE
    str w10, [x9, #AI_MOP]
    stp s0, s1, [x9, #AI_MFWD]
    fmov d0, #0.25
    str d0, [x9, #AI_MSPD]
    ret

; _ai_jump(EN*): JumpControl.jump
FN _ai_jump
    ldr x9, [x0, #EN_AI]
    ldr w10, [x9, #AI_FLAGS]
    orr w10, w10, #AIF_JUMP
    str w10, [x9, #AI_FLAGS]
    ret

; _ai_set_speed(EN*, s0): Mob.setSpeed, the forward input too
FN _ai_set_speed
    str s0, [x0, #EN_SPEED]
    str s0, [x0, #EN_MOVE+8]
    ret

; ai_angles(EN*, d0 x, d1 y, d2 z) -> w0 bit 0: s8 pitch is known, bit 1: s9 yaw is known.
; Own registers: the caller saves d8, d9
ai_angles:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    ldr x9, [x0, #EN_AI]
    ldp d3, d4, [x0, #EN_POS]
    ldr d5, [x0, #EN_POS+16]
    ldr s6, [x9, #AI_EYE]
    fcvt d6, s6
    fadd d4, d4, d6
    fsub d0, d0, d3                     ; xd
    fsub d1, d1, d4                     ; yd, from the eye
    fsub d2, d2, d5                     ; zd
    stp d0, d2, [sp, #16]
    fmul d3, d0, d0
    fmul d4, d2, d2
    fadd d3, d3, d4
    fsqrt d3, d3                        ; sd
    ADR x10, ai_c
    ldr d5, [x10, #C_EPS]
    mov w0, #0
    fabs d6, d1
    fcmp d6, d5
    b.gt 1f
    fcmp d3, d5
    b.le 2f
1:  mov w0, #1
2:  fabs d6, d2
    fcmp d6, d5
    b.gt 3f
    fabs d6, d0
    fcmp d6, d5
    b.le 4f
3:  orr w0, w0, #2
4:  str w0, [sp, #32]
    fmov d0, d1
    fmov d1, d3
    bl ai_deg
    fneg s8, s0
    ldp d1, d0, [sp, #16]
    bl ai_deg
    mov w9, #90
    scvtf s1, w9
    fsub s9, s0, s1
    ldr w0, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

; _ai_turn_to(EN*, d0 x, d1 y, d2 z, s3 max yaw, s4 max pitch): Mob.lookAt(entity, ..), the body at once
FN _ai_turn_to
    ENTER
    mov x19, x0
    fmov s10, s3
    fmov s11, s4
    bl ai_angles
    ldr s0, [x19, #EN_PITCH]
    fmov s1, s8
    fmov s2, s11
    bl ai_towards
    str s0, [x19, #EN_PITCH]
    ldr s0, [x19, #EN_YAW]
    fmov s1, s9
    fmov s2, s10
    bl ai_towards
    str s0, [x19, #EN_YAW]
    LEAVE

; mc_delta: x19 EN, x20 AI -> d8, d9, d10 = wanted - position, d11 = its square; flags: mi = arrived.
; Clobbers d0-d5, x9
FN _ai_mc_delta
mc_delta:
    ldp d0, d1, [x20, #AI_MW]
    ldr d2, [x20, #AI_MW+16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fsub d8, d0, d3
    fsub d9, d1, d4
    fsub d10, d2, d5
    fmul d0, d8, d8
    fmul d1, d9, d9
    fadd d0, d0, d1
    fmul d1, d10, d10
    fadd d11, d0, d1
    ADR x9, ai_c
    ldr d0, [x9, #C_ARRIVED]
    fcmp d11, d0
    ret

; mc_yaw: x19, d8, d10 -> s12 the yaw towards the wanted position; turns EN_YAW at most s13
FN _ai_mc_yaw
mc_yaw:
    stp x29, x30, [sp, #-16]!
    fmov d0, d10
    fmov d1, d8
    bl ai_deg
    mov w9, #90
    scvtf s1, w9
    fsub s12, s0, s1
    ldr s0, [x19, #EN_YAW]
    fmov s1, s12
    fmov s2, s13
    bl ai_rotlerp
    str s0, [x19, #EN_YAW]
    ldp x29, x30, [sp], #16
    ret

; mc_move(EN*, AI*): MoveControl.tick by AI_MKIND. _ai_move for a SP_MOVEFN that only sometimes steps in
FN _ai_move
mc_move:
    ENTER
    mov x19, x0
    mov x20, x1
    ldr w0, [x20, #AI_MKIND]
    ldr w1, [x20, #AI_MOP]
    ldr x21, [x20, #AI_SPEC]
    cmp w0, #MV_FLY
    b.eq mc_fly
    cmp w0, #MV_SWIM
    b.eq mc_swim
    cmp w0, #MV_NONE
    b.eq 99f
    cmp w1, #MOP_MOVE
    b.eq 10f
    cmp w1, #MOP_STRAFE
    b.eq 20f
    cmp w1, #MOP_JUMP
    b.eq 30f
    str wzr, [x19, #EN_MOVE+8]
    b 99f
10: str wzr, [x20, #AI_MOP]
    bl mc_delta
    b.pl 11f
    str wzr, [x19, #EN_MOVE+8]
    b 99f
11: mov w9, #90
    scvtf s13, w9
    bl mc_yaw
    ldr d0, [x20, #AI_MSPD]
    ldr d1, [x20, #AI_SPEEDATTR]
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #12, 111f       ; a cat or an ocelot that sprints: LivingEntity.SPEED_MODIFIER_SPRINTING
    MOV64 x9, 0x3ff4ccccd0000000        ; 1.0 + 0.3f
    fmov d2, x9
    fmul d1, d1, d2
111:
    fmul d0, d0, d1
    fcvt s0, d0
    str s0, [x19, #EN_SPEED]
    str s0, [x19, #EN_MOVE+8]
    ; a step up, or it stands inside a block that is not a door or fence
    ldr s0, [x20, #AI_STEP]
    fcvt d0, s0
    fcmp d9, d0
    b.le 12f
    fmul d0, d8, d8
    fmul d1, d10, d10
    fadd d0, d0, d1
    ldr s1, [x19, #EN_WIDTH]
    fmov s2, #1.0
    fmax s1, s1, s2
    fcvt d1, s1
    fcmp d0, d1
    b.mi 13f
12: mov x0, x19
    bl ai_feet
    mov w22, w2
    bl ai_get
    mov w23, w0
    bl _path_rec
    ldr s0, [x0, #PB_TOP]
    fcmp s0, #0.0
    b.le 99f
    fcvt d0, s0
    scvtf d1, w22
    fadd d0, d0, d1
    ldr d1, [x19, #EN_POS+8]
    fcmp d1, d0
    b.pl 99f
    mov w0, w23
    bl ai_bbst
    tbnz w0, #0, 99f                    ; BB_DOORFENCE
13: ldr w0, [x20, #AI_FLAGS]
    orr w0, w0, #AIF_JUMP
    str w0, [x20, #AI_FLAGS]
    mov w0, #MOP_JUMP
    str w0, [x20, #AI_MOP]
    b 99f

20: ; strafe
    ldr d0, [x20, #AI_MSPD]
    ldr d1, [x20, #AI_SPEEDATTR]
    fcvt s0, d0
    fcvt s1, d1
    fmul s8, s0, s1                     ; speed
    ldp s9, s10, [x20, #AI_MFWD]        ; xa, za
    fmul s0, s9, s9
    fmul s1, s10, s10
    fadd s0, s0, s1
    fsqrt s0, s0
    fmov s1, #1.0
    fcmp s0, s1
    fcsel s0, s1, s0, mi
    fdiv s0, s8, s0
    fmul s9, s9, s0
    fmul s10, s10, s0
    ldr s0, [x19, #EN_YAW]
    ADR x9, ai_f
    ldr s1, [x9]
    fmul s0, s0, s1
    fcvt d14, s0
    fmov d0, d14
    bl _jm_sin
    fmov s11, s0
    fmov d0, d14
    bl _jm_cos
    fmul s1, s9, s0
    fmul s2, s10, s11
    fsub s1, s1, s2                     ; dx
    fmul s2, s10, s0
    fmul s3, s9, s11
    fadd s2, s2, s3                     ; dz
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fcvt d1, s1
    fcvt d2, s2
    fadd d1, d3, d1
    fadd d2, d5, d2
    fcvtms w1, d1
    fcvtms w2, d4
    fcvtms w3, d2
    ldr x0, [x19, #EN_LEVEL]
    bl _path_type
    cmp w0, #PT_WALKABLE
    b.eq 21f
    fmov s0, #1.0
    str s0, [x20, #AI_MFWD]
    str wzr, [x20, #AI_MRIGHT]
21: str s8, [x19, #EN_SPEED]
    ldp s0, s1, [x20, #AI_MFWD]
    str s0, [x19, #EN_MOVE+8]
    str s1, [x19, #EN_MOVE]
    str wzr, [x20, #AI_MOP]
    b 99f

30: ; in the air after a jump
    ldr d0, [x20, #AI_MSPD]
    ldr d1, [x20, #AI_SPEEDATTR]
    fmul d0, d0, d1
    fcvt s0, d0
    str s0, [x19, #EN_SPEED]
    str s0, [x19, #EN_MOVE+8]
    ldr w0, [x19, #EN_FLAGS]
    mov w1, #(EF2_GROUND | EF2_INWATER | EF2_INLAVA)
    tst w0, w1
    b.eq 99f
    str wzr, [x20, #AI_MOP]
99: LEAVE

mc_fly: ; FlyingMoveControl, inside mc_move's frame
    cmp w1, #MOP_MOVE
    b.eq 1f
    ldr w0, [x21, #SP_FLAGS]
    mov w1, #SPF_HOVERS
    tst w0, w1
    b.ne 5f
    ldr w0, [x19, #EN_FLAGS]
    and w0, w0, #~EF2_NOGRAV
    str w0, [x19, #EN_FLAGS]
5:  stp wzr, wzr, [x19, #EN_MOVE+4]
    b 99b
1:  str wzr, [x20, #AI_MOP]
    ldr w0, [x19, #EN_FLAGS]
    orr w0, w0, #EF2_NOGRAV
    str w0, [x19, #EN_FLAGS]
    bl mc_delta
    b.mi 5b
    mov w9, #90
    scvtf s13, w9
    bl mc_yaw
    ldr d0, [x20, #AI_MSPD]
    ldr d1, [x20, #AI_SPEEDATTR]
    ldr d2, [x20, #AI_FLYATTR]
    ldr w0, [x19, #EN_FLAGS]
    tst w0, #EF2_GROUND
    fcsel d1, d1, d2, ne
    fmul d0, d0, d1
    fcvt s14, d0
    str s14, [x19, #EN_SPEED]
    str s14, [x19, #EN_MOVE+8]
    fmul d0, d8, d8
    fmul d1, d10, d10
    fadd d0, d0, d1
    fsqrt d1, d0                        ; sd
    ADR x9, ai_c
    ldr d2, [x9, #C_EPS]
    fabs d3, d9
    fcmp d3, d2
    b.gt 2f
    fcmp d1, d2
    b.le 99b
2:  fmov d0, d9
    bl ai_deg
    fneg s1, s0
    ldr s0, [x19, #EN_PITCH]
    ldr s2, [x21, #SP_MP]
    bl ai_rotlerp
    bl ai_fmod360
    mov w9, #90
    scvtf s1, w9
    fneg s2, s1
    fmax s0, s0, s2
    fmin s0, s0, s1
    str s0, [x19, #EN_PITCH]
    fneg s0, s14
    fcmp d9, #0.0
    fcsel s0, s14, s0, gt
    str s0, [x19, #EN_MOVE+4]
    b 99b

mc_swim: ; SmoothSwimmingMoveControl
    ldr w22, [x19, #EN_FLAGS]
    ldr w0, [x21, #SP_FLAGS]
    mov w2, #SPF_SWIMGRAV
    tst w0, w2
    b.eq 1f
    tst w22, #EF2_INWATER
    b.eq 1f
    ldr d0, [x19, #EN_VEL+8]
    adrp x9, Lswimup@PAGE
    ldr d1, [x9, Lswimup@PAGEOFF]
    fadd d0, d0, d1
    str d0, [x19, #EN_VEL+8]
1:  cmp w1, #MOP_MOVE
    b.ne 8f
    mov x0, x20
    bl ai_navdone
    cbnz w0, 8f
    bl mc_delta
    b.pl 2f
    str wzr, [x19, #EN_MOVE+8]
    b 99b
2:  ldr s13, [x21, #SP_MP+4]
    bl mc_yaw
    ldr s0, [x19, #EN_YAW]
    str s0, [x19, #EN_BODYYAW]
    str s0, [x19, #EN_HEADYAW]
    ldr d0, [x20, #AI_MSPD]
    ldr d1, [x20, #AI_SPEEDATTR]
    fmul d0, d0, d1
    fcvt s14, d0                        ; speed
    tst w22, #EF2_INWATER
    b.eq 5f
    ldr s0, [x21, #SP_MP+8]
    fmul s0, s14, s0
    str s0, [x19, #EN_SPEED]
    fmul d0, d8, d8
    fmul d1, d10, d10
    fadd d0, d0, d1
    fsqrt d1, d0
    ADR x9, ai_c
    ldr d2, [x9, #C_EPS]
    fabs d3, d9
    fcmp d3, d2
    b.gt 3f
    fcmp d1, d2
    b.le 4f
3:  fmov d0, d9
    bl ai_deg
    fneg s0, s0
    bl ai_wrap
    ldr s2, [x21, #SP_MP]
    fneg s3, s2
    fmax s0, s0, s3
    fmin s1, s0, s2
    ldr s0, [x19, #EN_PITCH]
    fmov s2, #5.0
    bl ai_towards
    str s0, [x19, #EN_PITCH]
4:  ldr s0, [x19, #EN_PITCH]
    ADR x9, ai_f
    ldr s1, [x9]
    fmul s0, s0, s1
    fcvt d15, s0
    fmov d0, d15
    bl _jm_cos
    fmul s0, s0, s14
    str s0, [x19, #EN_MOVE+8]
    fmov d0, d15
    bl _jm_sin
    fneg s0, s0
    fmul s0, s0, s14
    str s0, [x19, #EN_MOVE+4]
    b 99b
5:  ldr s0, [x19, #EN_YAW]              ; on land: slower while it turns
    fsub s0, s0, s12
    bl ai_wrap
    fabs s0, s0
    fmov s1, #10.0
    fsub s0, s0, s1
    mov w9, #50
    scvtf s1, w9
    fdiv s0, s0, s1
    movi d1, #0
    fmov s2, #1.0
    fmax s0, s0, s1
    fmin s0, s0, s2
    fsub s0, s2, s0
    ldr s1, [x21, #SP_MP+12]
    fmul s1, s14, s1
    fmul s0, s1, s0
    str s0, [x19, #EN_SPEED]
    str s0, [x19, #EN_MOVE+8]
    b 99b
8:  str wzr, [x19, #EN_SPEED]
    stp wzr, wzr, [x19, #EN_MOVE]
    str wzr, [x19, #EN_MOVE+8]
    b 99b

.section __TEXT,__const
.p2align 3
Lswimup: .double 0.005
.text

; ai_navdone(AI*) -> w0 1 when it follows no path
ai_navdone:
    ldr w1, [x0, #AI_PATH+PH_HAS]
    cbz w1, 1f
    ldr w1, [x0, #AI_PATH+PH_LEN]
    ldr w2, [x0, #AI_PATH+PH_NEXT]
    cmp w2, w1
    cset w0, hs
    ret
1:  mov w0, #1
    ret

; mc_look(EN*, AI*): LookControl.tick, SmoothSwimmingLookControl.tick. _ai_look for a SP_LOOKFN
FN _ai_look
mc_look:
    ENTER
    mov x19, x0
    mov x20, x1
    ldr w21, [x20, #AI_LKIND]
    ldr w22, [x20, #AI_LCOOL]
    ldp d0, d1, [x20, #AI_LW]
    ldr d2, [x20, #AI_LW+16]
    bl ai_angles
    mov w23, w0
    mov x0, x20
    bl ai_navdone
    mov w24, w0
    cmp w21, #LK_SWIM
    b.eq 10f
    cmp w21, #LK_FIXED
    b.eq 1f
    str wzr, [x19, #EN_PITCH]
1:  cmp w22, #0
    b.le 4f
    sub w22, w22, #1
    str w22, [x20, #AI_LCOOL]
    tbz w23, #1, 2f
    ldr s0, [x19, #EN_HEADYAW]
    fmov s1, s9
    ldr s2, [x20, #AI_LYSPD]
    bl ai_towards
    str s0, [x19, #EN_HEADYAW]
2:  tbz w23, #0, 5f
    ldr s0, [x19, #EN_PITCH]
    fmov s1, s8
    ldr s2, [x20, #AI_LXMAX]
    bl ai_towards
    str s0, [x19, #EN_PITCH]
    b 5f
4:  ldr s0, [x19, #EN_HEADYAW]
    ldr s1, [x19, #EN_BODYYAW]
    fmov s2, #10.0
    bl ai_towards
    str s0, [x19, #EN_HEADYAW]
5:  cbnz w24, 99f
    ldr s0, [x19, #EN_HEADYAW]
    ldr s1, [x19, #EN_BODYYAW]
    ldr s2, [x20, #AI_HEADY]
    bl ai_ifneeded
    str s0, [x19, #EN_HEADYAW]
    b 99f

10: cmp w22, #0
    b.le 13f
    sub w22, w22, #1
    str w22, [x20, #AI_LCOOL]
    tbz w23, #1, 11f
    ldr s0, [x19, #EN_HEADYAW]
    fmov s1, #20.0
    fadd s1, s9, s1
    ldr s2, [x20, #AI_LYSPD]
    bl ai_towards
    str s0, [x19, #EN_HEADYAW]
11: tbz w23, #0, 15f
    ldr s0, [x19, #EN_PITCH]
    fmov s1, #10.0
    fadd s1, s8, s1
    ldr s2, [x20, #AI_LXMAX]
    bl ai_towards
    str s0, [x19, #EN_PITCH]
    b 15f
13: cbz w24, 14f
    ldr s0, [x19, #EN_PITCH]
    movi d1, #0
    fmov s2, #5.0
    bl ai_towards
    str s0, [x19, #EN_PITCH]
14: ldr s0, [x19, #EN_HEADYAW]
    ldr s1, [x19, #EN_BODYYAW]
    ldr s2, [x20, #AI_LYSPD]
    bl ai_towards
    str s0, [x19, #EN_HEADYAW]
15: ldr s0, [x19, #EN_HEADYAW]
    ldr s4, [x19, #EN_BODYYAW]
    fsub s0, s0, s4
    bl ai_wrap
    ldr x9, [x20, #AI_SPEC]
    ldr s1, [x9, #SP_LOOKMAX]
    fneg s2, s1
    fmov s3, #4.0
    fcmp s0, s2
    b.pl 16f
    fsub s4, s4, s3
    b 17f
16: fcmp s0, s1
    b.le 99f
    fadd s4, s4, s3
17: str s4, [x19, #EN_BODYYAW]
99: LEAVE

; _ai_body(EN*): BodyRotationControl.clientTick
FN _ai_body
    ldr x9, [x0, #EN_AI]
    cbz x9, 9f
    ldr w10, [x9, #AI_FLAGS]
    tbnz w10, #17, 9f                   ; AIF_NOBODY
    ENTER
    mov x19, x0
    mov x20, x9
    ldp d0, d1, [x19, #EN_POS]
    ldr d1, [x19, #EN_POS+16]
    ldr d2, [x19, #EN_PREV]
    ldr d3, [x19, #EN_PREV+16]
    fsub d0, d0, d2
    fsub d1, d1, d3
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    ADR x9, ai_c
    ldr d1, [x9, #C_ARRIVED]
    ldr s8, [x20, #AI_HEADY]
    fcmp d0, d1
    b.le 1f
    ldr s1, [x19, #EN_YAW]
    str s1, [x19, #EN_BODYYAW]
    ldr s0, [x19, #EN_HEADYAW]
    fmov s2, s8
    bl ai_ifneeded
    str s0, [x19, #EN_HEADYAW]
    str s0, [x20, #AI_BHEAD]
    str wzr, [x20, #AI_BSTABLE]
    b 99f
1:  ldr w0, [x20, #AI_FLAGS]
    mov w1, #AIF_MOBRIDER
    tst w0, w1
    b.ne 99f
    ldr s1, [x19, #EN_HEADYAW]
    ldr s0, [x20, #AI_BHEAD]
    fsub s0, s1, s0
    fabs s0, s0
    fmov s2, #15.0
    fcmp s0, s2
    b.le 2f
    str wzr, [x20, #AI_BSTABLE]
    str s1, [x20, #AI_BHEAD]
    fmov s2, s8
    b 3f
2:  ldr w0, [x20, #AI_BSTABLE]
    add w0, w0, #1
    str w0, [x20, #AI_BSTABLE]
    subs w0, w0, #10
    b.le 99f
    scvtf s2, w0
    fmov s3, #10.0
    fdiv s2, s2, s3
    fmov s3, #1.0
    fmin s2, s2, s3
    fsub s2, s3, s2
    fmul s2, s8, s2
3:  ldr s0, [x19, #EN_BODYYAW]
    bl ai_ifneeded
    str s0, [x19, #EN_BODYYAW]
99: LEAVE
9:  ret

; ---------------------------------------------------------------- navigation (nav.rs)
; Inside: x19 = EN*, x20 = AI*, set up by each entry. Riders that steer their mount
; (navigation_redirect) are not ported.

; nv_canupdate: x19, x20 -> w0: PathNavigation.canUpdatePath. Clobbers w1-w3
nv_canupdate:
    ldr w1, [x20, #AI_NKIND]
    ldr w2, [x19, #EN_FLAGS]
    cmp w1, #NAV_FLY
    b.hs 1f                             ; flying, amphibious: always
    cmp w1, #NAV_WATER
    b.eq 2f
    ldr w3, [x20, #AI_FLAGS]
    tst w3, #AIF_SEATED
    b.ne 1f
    tst w2, #EF2_GROUND
    b.ne 1f
    b 3f
2:  ldr w3, [x20, #AI_NAVF]
    tst w3, #SPF_BREACH
    b.ne 1f
3:  tst w2, #(EF2_INWATER | EF2_INLAVA)
    cset w0, ne
    ret
1:  mov w0, #1
    ret

; nv_temp: x19, x20 -> d0, d1, d2: getTempMobPos
nv_temp:
    ldr w0, [x20, #AI_NKIND]
    cmp w0, #NAV_FLY
    b.eq 9f
    cmp w0, #NAV_WATER
    b.hs 8f
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x21, x22, [sp, #16]
    str x23, [sp, #32]
    ldr w0, [x19, #EN_FLAGS]
    tst w0, #EF2_INWATER
    b.eq 3f
    ldr w0, [x20, #AI_NAVF]
    tst w0, #SPF_FLOAT
    b.eq 3f
    ; the surface of the water it swims in, at most 16 up
    mov x0, x19
    bl ai_feet
    mov w21, w2
    mov w22, w2
    mov w23, #0
1:  mov x0, x19
    bl ai_feet
    mov w2, w22
    bl ai_pb
    ldrb w0, [x0, #PB_FLAGS]
    tst w0, #PBF_FWATER
    b.eq 2f
    add w22, w22, #1
    add w23, w23, #1
    cmp w23, #16
    b.le 1b
    mov w22, w21
2:  scvtf d1, w22
    b 4f
3:  ldr d1, [x19, #EN_POS+8]
    fmov d0, #0.5
    fadd d1, d1, d0
    frintm d1, d1
4:  ldr d0, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr x23, [sp, #32]
    ldp x21, x22, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
8:  ldp d0, d1, [x19, #EN_POS]
    ldr s2, [x19, #EN_HEIGHT]
    fcvt d2, s2
    fmov d3, #0.5
    fmul d2, d2, d3
    fadd d1, d1, d2
    ldr d2, [x19, #EN_POS+16]
    ret
9:  ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ret

; nv_surface: x19; w1 x, w2 y, w3 z -> the same: GroundPathNavigation.findSurfacePosition.
; Exported for the test as _nav_surface(EN*, w1, w2, w3) -> w0 y (x and z never change)
FN _nav_surface
    ENTER
    mov x19, x0
    mov w21, w1
    mov w22, w2
    mov w23, w3
    ldr x24, [x19, #EN_LEVEL]
    ldp w25, w26, [x24]
    add w26, w26, w25
    sub w26, w26, #1                    ; top block
    mov w2, w22
    bl 70f
    cbz w0, 5f
    mov w9, #-0x80000000
    cmp w22, w9
    sub w0, w22, #1
    csel w0, w22, w0, eq
    cmp w0, w26
    csel w27, w0, w26, lt
1:  cmp w27, w25
    b.lt 2f
    mov w2, w27
    bl 70f
    cbz w0, 15f
    sub w27, w27, #1
    b 1b
15: add w0, w27, #1
    b 99f
2:  add w0, w22, #1
    cmp w0, w25
    csel w27, w0, w25, gt
3:  cmp w27, w26
    b.gt 4f
    mov w2, w27
    bl 70f
    cbz w0, 4f
    add w27, w27, #1
    b 3b
4:  mov w22, w27
5:  mov w2, w22
    bl 80f
    cbz w0, 9f
    add w22, w22, #1
6:  cmp w22, w26
    b.gt 9f
    mov w2, w22
    bl 80f
    cbz w0, 9f
    add w22, w22, #1
    b 6b
9:  mov w0, w22
99: LEAVE
70: ; w2 y -> w0 1 when air or outside
    cmp w2, w25
    b.lt 71f
    cmp w2, w26
    b.gt 71f
    mov x28, x30
    mov x0, x19
    mov w1, w21
    mov w3, w23
    bl ai_pb
    ldrb w0, [x0, #PB_FLAGS]
    ubfx w0, w0, #5, #1
    ret x28
71: mov w0, #1
    ret
80: ; w2 y -> w0 1 when solid and inside
    cmp w2, w25
    b.lt 81f
    cmp w2, w26
    b.gt 81f
    mov x28, x30
    mov x0, x19
    mov w1, w21
    mov w3, w23
    bl ai_stf
    ubfx w0, w0, #12, #1                ; SF_LEGACYSOLID
    ret x28
81: mov w0, #0
    ret

; _nav_maxfall(EN*) -> w0: Mob.getMaxFallDistance, Creeper.getMaxFallDistance
FN _nav_maxfall
    ldr x9, [x0, #EN_AI]
    ldr x1, [x9, #AI_TGT+WH_WHO]
    cbz x1, 1f
    ldr s0, [x0, #EN_HEALTH]
    ldr w2, [x0, #EN_TYPE]
    ADR x3, ai_g
    ldr w3, [x3, #AG_CREEPER]
    cmp w2, w3
    b.eq 2f
    ldr s1, [x0, #EN_MAXHP]
    adrp x3, Lc033@PAGE
    ldr s2, [x3, Lc033@PAGEOFF]
    fmul s1, s1, s2
    fsub s0, s0, s1
    fcvtzs w1, s0
    ldr x3, [x0, #EN_LEVEL]
    ldr w3, [x3, #LVL_DIFFICULTY]
    mov w4, #3
    sub w3, w4, w3
    sub w1, w1, w3, lsl #2
    cmp w1, #0
    csel w1, w1, wzr, gt
    scvtf s0, w1
    b 3f
2:  fmov s1, #1.0
    fsub s0, s0, s1
3:  fmov s1, #3.0
    fadd s0, s0, s1
    fcvtms w0, s0
    ret
1:  mov w0, #3
    ret
.section __TEXT,__const
.p2align 2
Lc033: .float 0.33
.text

; nv_maxlen: x20 -> s0: getMaxPathLength
nv_maxlen:
    ldr d0, [x20, #AI_FOLLOW]
    fcvt s0, d0
    ldr s1, [x20, #AI_NPATHLEN]
    fmax s0, s0, s1
    ret

; _nav_visits(EN*): updatePathfinderMaxVisitedNodes, after a change of AI_FOLLOW or AI_NPATHLEN
FN _nav_visits
    stp x29, x30, [sp, #-32]!
    str x20, [sp, #16]
    ldr x20, [x0, #EN_AI]
    bl nv_maxlen
    fmov s1, #16.0
    fmul s0, s0, s1
    fcvtms w1, s0
    str w1, [x20, #AI_NVISIT]
    ldr x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; nv_reset: x20: resetStuckTimeout. Clobbers w1
nv_reset:
    str xzr, [x20, #AI_NTONODE]
    str wzr, [x20, #AI_NTONODE+8]
    str xzr, [x20, #AI_NTOTIMER]
    str xzr, [x20, #AI_NTOLIMIT]
    ldr w1, [x20, #AI_FLAGS]
    and w1, w1, #~AIF_STUCK
    str w1, [x20, #AI_FLAGS]
    ret

; nv_raw(x0 targets, w1 n, w2 reach): x19, x20 -> w0: 0 none, 1 the current path still does,
; 2 a new one in AI_PEND. createPath(Set, ..)
nv_raw:
    ENTER PQ_SIZE
    mov x21, x0
    mov w22, w1
    mov w23, w2
    cbz w22, 90f
    ldr x24, [x19, #EN_LEVEL]
    ldr w0, [x24, #LVL_MINY]
    scvtf d0, w0
    ldr d1, [x19, #EN_POS+8]
    fcmp d1, d0
    b.mi 90f
    bl nv_canupdate
    cbz w0, 90f
    mov x0, x20
    bl ai_navdone
    cbnz w0, 3f
    ldr w0, [x20, #AI_FLAGS]
    tst w0, #AIF_HASTARGET
    b.eq 3f
    ldr x1, [x20, #AI_NTARGET]
    ldr w2, [x20, #AI_NTARGET+8]
    mov x3, x21
    mov w4, w22
1:  ldr x5, [x3], #8
    ldr w6, [x3], #4
    cmp x5, x1
    ccmp w6, w2, #0, eq
    b.eq 80f
    subs w4, w4, #1
    b.ne 1b
3:  str x24, [sp, #PQ_LEVEL]
    add x0, x19, #EN_RNG
    str x0, [sp, #PQ_RNG]
    add x0, x20, #AI_MALUS
    stp x0, x21, [sp, #PQ_MALUS]
    ldr w0, [x20, #AI_NKIND]
    stp w22, w0, [sp, #PQ_NTARGETS]
    ; flags
    ldr w1, [x20, #AI_NAVF]
    ldr w2, [x19, #EN_FLAGS]
    mov w3, #0
.macro PQFLAG src, bit, to
    tst \src, #\bit
    orr w4, w3, #\to
    csel w3, w4, w3, ne
.endm
    PQFLAG w2, EF2_GROUND, PQF_GROUND
    PQFLAG w2, EF2_INWATER, PQF_INWATER
    PQFLAG w1, SPF_FLOAT, PQF_FLOAT
    PQFLAG w1, SPF_OPENDOORS, PQF_OPENDOORS
    PQFLAG w1, SPF_OVERFENCES, PQF_OVERFENCES
    PQFLAG w1, SPF_LAVAWALK, PQF_LAVAWALK
    PQFLAG w1, SPF_HCOST, PQF_HCOST
    PQFLAG w1, SPF_BREACH, PQF_BREACH
    PQFLAG w1, SPF_SHALLOW, PQF_SHALLOW
    tst w1, #SPF_NOPASSDOORS
    orr w4, w3, #PQF_PASSDOORS
    csel w3, w4, w3, eq
    tst w1, #SPF_HOMEPATH
    b.eq 4f
    ldr w5, [x20, #AI_HOMER]
    cmn w5, #1
    orr w4, w3, #PQF_HOME
    csel w3, w4, w3, ne
4:  stp w3, w23, [sp, #PQ_FLAGS]
    bl nv_maxlen
    str s0, [sp, #PQ_MAXLEN]
    ldr w0, [x20, #AI_NVISIT]
    scvtf s0, w0
    ldr s1, [x20, #AI_NVISITMUL]
    fmul s0, s0, s1
    fcvtzs w0, s0
    str w0, [sp, #PQ_MAXVISIT]
    ldp s0, s1, [x19, #EN_WIDTH]
    stp s0, s1, [sp, #PQ_WIDTH]
    ldr s0, [x20, #AI_STEP]
    str s0, [sp, #PQ_STEP]
    mov x0, x19
    bl _nav_maxfall
    str w0, [sp, #PQ_MAXFALL]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    stp d0, d1, [sp, #PQ_POS]
    str d2, [sp, #PQ_POS+16]
    ldr x0, [x20, #AI_HOME]
    ldr w1, [x20, #AI_HOME+8]
    str x0, [sp, #PQ_HOME]
    ADR x2, _ai_world
    ldr w2, [x2, #AW_SEA]
    stp w1, w2, [sp, #PQ_HOME+8]
    mov x0, sp
    mov w1, #AI_PEND
    add x1, x20, x1
    mov x25, x1
    bl _path_find
    cbz w0, 99f
    ldr x0, [x25, #PH_TARGET]
    ldr w1, [x25, #PH_TARGET+8]
    str x0, [x20, #AI_NTARGET]
    str w1, [x20, #AI_NTARGET+8]
    str w23, [x20, #AI_NREACH]
    ldr w0, [x20, #AI_FLAGS]
    orr w0, w0, #AIF_HASTARGET
    str w0, [x20, #AI_FLAGS]
    bl nv_reset
    mov w0, #2
    b 99f
80: mov w0, #1
    b 99f
90: mov w0, #0
    str wzr, [x20, #AI_PEND+PH_HAS]
99: LEAVE

; nv_to(w0 x, w1 y, w2 z, w3 reach): x19, x20 -> w0 as nv_raw: createPath(BlockPos, reach)
nv_to:
    ENTER 16
    stp w0, w1, [sp]
    str w2, [sp, #8]
    mov w21, w3
    ldr w4, [x20, #AI_NKIND]
    cmp w4, #NAV_WATER
    b.hs 2f
    mov w1, w0
    ldr x0, [x19, #EN_LEVEL]
    bl _lvl_loaded
    cbz w0, 90f
    ldr w4, [x20, #AI_NKIND]
    cmp w4, #NAV_CLIMB
    b.ne 1f
    ldr x0, [sp]
    ldr w1, [sp, #8]
    bl nv_climbto
1:  ldr w0, [x20, #AI_FLAGS]
    tst w0, #AIF_SURFACE
    b.ne 2f
    mov x0, x19
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    bl _nav_surface
    str w0, [sp, #4]
2:  mov x0, sp
    mov w1, #1
    mov w2, w21
    bl nv_raw
    b 99f
90: str wzr, [x20, #AI_PEND+PH_HAS]
    mov w0, #0
99: LEAVE

; nv_climbto(x0 x and y, w1 z): x20
nv_climbto:
    str x0, [x20, #AI_NCLIMB]
    str w1, [x20, #AI_NCLIMB+8]
    ldr w0, [x20, #AI_FLAGS]
    orr w0, w0, #AIF_CLIMBTO
    str w0, [x20, #AI_FLAGS]
    ret

; nv_block(d0, d1, d2) -> w0, w1, w2 the block it is in
nv_block:
    fcvtms w0, d0
    fcvtms w1, d1
    fcvtms w2, d2
    ret

; nv_pend(w0 of nv_raw): x20 -> x0 PH* in AI_PEND or 0: the caller's own copy of the path
nv_pend:
    cbz w0, 9f
    mov w1, #AI_PEND
    add x1, x20, x1
    cmp w0, #2
    b.eq 8f
    mov w2, #AI_PATH
    add x2, x20, x2
    ldr w3, [x2, #PH_LEN]
    add w3, w3, #PH_NODES/16
    mov x4, x1
1:  ldr q0, [x2], #16
    str q0, [x4], #16
    subs w3, w3, #1
    b.ne 1b
8:  mov x0, x1
    ret
9:  mov x0, #0
    ret

.macro NVENTER
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    ldr x20, [x0, #EN_AI]
.endm
.macro NVLEAVE
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
.endm

; _nav_create(EN*, w1 x, w2 y, w3 z, w4 reach) -> PH* in AI_PEND or NULL
FN _nav_create
    NVENTER
    mov w0, w1
    mov w1, w2
    mov w2, w3
    mov w3, w4
    bl nv_to
    bl nv_pend
    NVLEAVE

; _nav_create_any(EN*, const i32 (*targets)[3], w2 n, w3 reach) -> PH* in AI_PEND or NULL
FN _nav_create_any
    NVENTER
    mov x0, x1
    mov w1, w2
    mov w2, w3
    bl nv_raw
    bl nv_pend
    NVLEAVE

; nv_apply(w0 0 none, 1 keep, 2 take x1, x1 PH*, d0 speed): x19, x20 -> w0: PathNavigation.moveTo(Path)
nv_apply:
    ENTER
    fmov d8, d0
    mov w21, #AI_PATH
    add x21, x20, x21
    mov w22, #0                         ; replaced
    cbz w0, 80f
    cmp w0, #1
    b.eq 4f
    ; the same nodes: the current one goes on
    ldr w2, [x21, #PH_HAS]
    cbz w2, 2f
    ldr w2, [x21, #PH_LEN]
    ldr w3, [x1, #PH_LEN]
    cmp w2, w3
    b.ne 2f
    add x4, x21, #PH_NODES
    add x5, x1, #PH_NODES
1:  cbz w2, 4f
    ldp x6, x7, [x4], #16
    ldp x8, x9, [x5], #16
    sub w2, w2, #1
    cmp x6, x8
    ccmp x7, x9, #0, eq
    b.eq 1b
2:  ldr w3, [x1, #PH_LEN]
    add w3, w3, #PH_NODES/16
    mov x4, x21
3:  ldr q0, [x1], #16
    str q0, [x4], #16
    subs w3, w3, #1
    b.ne 3b
    mov w22, #1
4:  mov x0, x20
    bl ai_navdone
    cbnz w0, 81f
    bl nv_trim
    ldr w0, [x21, #PH_LEN]
    cbz w0, 81f
    str d8, [x20, #AI_NSPD]
    cbz w22, 5f
    bl nv_temp
    bl nv_mark
5:  mov w0, #1
    b 99f
80: str wzr, [x21, #PH_HAS]
81: mov w0, #0
99: LEAVE

; nv_mark(d0, d1, d2): the stuck check starts here
nv_mark:
    ldr x0, [x20, #AI_NTICK]
    str x0, [x20, #AI_NSTUCKT]
    stp d0, d1, [x20, #AI_NSTUCKP]
    str d2, [x20, #AI_NSTUCKP+16]
    ret

; nv_trim: x19, x20: trimPath: cauldrons, then the sun
nv_trim:
    ENTER
    mov w21, #AI_PATH
    add x21, x20, x21
    add x22, x21, #PH_NODES
    ldr w23, [x21, #PH_LEN]
    mov w24, #0
1:  cmp w24, w23
    b.hs 3f
    add x25, x22, w24, uxtw #4
    ldp w1, w2, [x25]
    ldr w3, [x25, #8]
    mov x0, x19
    bl ai_pb
    ldrb w0, [x0, #PB_MORE]
    add w24, w24, #1
    tst w0, #PBM_CAULDRON
    b.eq 1b
    ldr w2, [x25, #4]
    add w4, w2, #1
    str w4, [x25, #4]
    cmp w24, w23
    b.hs 3f
    ldr w5, [x25, #20]
    cmp w2, w5
    b.lt 1b
    str w4, [x25, #20]
    b 1b
3:  ldr w0, [x20, #AI_FLAGS]
    tst w0, #AIF_AVOIDSUN
    b.eq 9f
    ldr w0, [x20, #AI_NKIND]
    cmp w0, #NAV_WATER
    b.hs 9f
    mov x0, x19
    bl ai_feet
    fmov d3, #0.5
    fadd d1, d1, d3
    fcvtms w2, d1
    ldr x0, [x19, #EN_LEVEL]
    bl _ai_sky
    cbnz w0, 9f
    mov w24, #0
4:  cmp w24, w23
    b.hs 9f
    add x25, x22, w24, uxtw #4
    ldp w1, w2, [x25]
    ldr w3, [x25, #8]
    ldr x0, [x19, #EN_LEVEL]
    bl _ai_sky
    cbnz w0, 5f
    add w24, w24, #1
    b 4b
5:  str w24, [x21, #PH_LEN]
9:  LEAVE

; _nav_start(EN*, PH* or NULL, d0 speed) -> w0 1: PathNavigation.moveTo(Path, speed)
FN _nav_start
    NVENTER
    cmp x1, #0
    mov w2, #2
    csel w0, w2, wzr, ne
    bl nv_apply
    NVLEAVE

; _nav_move_to(EN*, d0, d1, d2, d3 speed) -> w0 1
FN _nav_move_to
    NVENTER
    str d8, [sp, #-16]!
    fmov d8, d3
    bl nv_block
    mov w3, #1
    bl nv_to
    mov w1, #AI_PEND
    add x1, x20, x1
    fmov d0, d8
    bl nv_apply
    ldr d8, [sp], #16
    NVLEAVE

; _nav_move_who(EN*, who, w2 reach, d0 speed) -> w0 1: moveTo(Entity, reach, speed)
FN _nav_move_who
    ENTER TI_SIZE
    mov x19, x0
    ldr x20, [x0, #EN_AI]
    mov w21, w2
    fmov d8, d0
    mov x0, x1
    mov x1, sp
    bl _ai_info
    cbz w0, 99f
    ldp d0, d1, [sp, #TI_POS]
    ldr d2, [sp, #TI_POS+16]
    bl nv_block
    stp w0, w1, [sp]
    str w2, [sp, #8]
    mov w3, w21
    bl nv_to
    cbnz w0, 1f
    ldr w1, [x20, #AI_NKIND]
    cmp w1, #NAV_CLIMB
    b.ne 99f
    ldr x0, [sp]                        ; a spider climbs straight at it
    ldr w1, [sp, #8]
    bl nv_climbto
    str d8, [x20, #AI_NSPD]
    mov w0, #1
    b 99f
1:  mov w1, #AI_PEND
    add x1, x20, x1
    fmov d0, d8
    bl nv_apply
99: LEAVE

; _nav_stop(EN*)
FN _nav_stop
    ldr x1, [x0, #EN_AI]
    str wzr, [x1, #AI_PATH+PH_HAS]
    ret

; _nav_done(EN*) -> w0 1 when it follows no path
FN _nav_done
    ldr x0, [x0, #EN_AI]
    b ai_navdone

; nv_recompute(x0 time): x19, x20: recomputePath
nv_recompute:
    stp x29, x30, [sp, #-32]!
    str x21, [sp, #16]
    mov x21, x0
    ldr x1, [x20, #AI_NRECOMP]
    sub x1, x0, x1
    cmp x1, #20
    b.le 1f
    bl nv_canupdate
    cbz w0, 1f
    ldr w0, [x20, #AI_FLAGS]
    tst w0, #AIF_HASTARGET
    b.eq 9f
    str wzr, [x20, #AI_PATH+PH_HAS]
    ldr w0, [x20, #AI_NTARGET]
    ldr w1, [x20, #AI_NTARGET+4]
    ldr w2, [x20, #AI_NTARGET+8]
    ldr w3, [x20, #AI_NREACH]
    bl nv_to
    cbz w0, 3f
    mov w1, #AI_PEND
    add x1, x20, x1
    mov w4, #AI_PATH
    add x4, x20, x4
    ldr w3, [x1, #PH_LEN]
    add w3, w3, #PH_NODES/16
2:  ldr q0, [x1], #16
    str q0, [x4], #16
    subs w3, w3, #1
    b.ne 2b
3:  str x21, [x20, #AI_NRECOMP]
    ldr w0, [x20, #AI_FLAGS]
    and w0, w0, #~AIF_DELAYED
    str w0, [x20, #AI_FLAGS]
    b 9f
1:  ldr w0, [x20, #AI_FLAGS]
    orr w0, w0, #AIF_DELAYED
    str w0, [x20, #AI_FLAGS]
9:  ldr x21, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _nav_should(EN*, w1 x, w2 y, w3 z) -> w0 1: shouldRecomputePath after a change of that block
FN _nav_should
    ldr x9, [x0, #EN_AI]
    ldr w4, [x9, #AI_FLAGS]
    tst w4, #AIF_DELAYED
    b.ne 8f
    mov w5, #AI_PATH
    add x5, x9, x5
    ldp w4, w6, [x5, #PH_HAS]
    cbz w4, 8f
    ldr w7, [x5, #PH_NEXT]
    subs w7, w6, w7                     ; nodes left
    b.le 8f
    add x5, x5, #PH_NODES
    sub w6, w6, #1
    add x5, x5, w6, uxtw #4
    ldp w4, w6, [x5]
    ldr w5, [x5, #8]
    scvtf d0, w4
    scvtf d1, w6
    scvtf d2, w5
    ldp d3, d4, [x0, #EN_POS]
    ldr d5, [x0, #EN_POS+16]
    fmov d6, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    fmul d0, d0, d6
    fmul d1, d1, d6
    fmul d2, d2, d6
    scvtf d3, w1
    scvtf d4, w2
    scvtf d5, w3
    fadd d3, d3, d6
    fadd d4, d4, d6
    fadd d5, d5, d6
    fsub d0, d3, d0
    fsub d1, d4, d1
    fsub d2, d5, d2
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    scvtf d1, w7
    fmul d1, d1, d1
    fcmp d0, d1
    cset w0, mi
    ret
8:  mov w0, #0
    ret

; _nav_block_changed(LVL*, w1 x, w2 y, w3 z): the paths that a changed block may touch are searched again
FN _nav_block_changed
    ENTER
    mov x21, x0
    mov w22, w1
    mov w23, w2
    mov w24, w3
    ADR x25, ai_own
    ADR x0, ai_g
    ldr w26, [x0, #AG_HI]
1:  cbz w26, 9f
    sub w26, w26, #1
    ldr x19, [x25], #8
    cbz x19, 1b
    ldr x0, [x19, #EN_LEVEL]
    cmp x0, x21
    b.ne 1b
    ldr x20, [x19, #EN_AI]
    cbz x20, 1b
    ldr w0, [x19, #EN_ID]
    ldr w1, [x20, #AI_ID]
    cmp w0, w1
    b.ne 1b
    mov x0, x19
    mov w1, w22
    mov w2, w23
    mov w3, w24
    bl _nav_should
    cbz w0, 1b
    ldr x0, [x21, #LVL_TIME]
    bl nv_recompute
    b 1b
9:  LEAVE

; nv_nodepos(w0 index): x19, x21 PH* -> d0, d1, d2: Path.getEntityPosAtNode
nv_nodepos:
    add x9, x21, #PH_NODES
    add x9, x9, w0, uxtw #4
    ldp w1, w2, [x9]
    ldr w3, [x9, #8]
    ldr s3, [x19, #EN_WIDTH]
    fmov s4, #1.0
    fadd s3, s3, s4
    fcvtzs w4, s3
    scvtf d3, w4
    fmov d4, #0.5
    fmul d3, d3, d4
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fadd d0, d0, d3
    fadd d2, d2, d3
    ret

; nv_advance(d8, d9, d10 the mob): x20, x21: advancePath
nv_advance:
    ldr w0, [x21, #PH_NEXT]
    add w0, w0, #1
    str w0, [x21, #PH_NEXT]
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    b nv_mark

; nv_dist2(d0-d2, d3-d5) -> d0 squared distance
nv_dist2:
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
; nv_len2(d0-d2) -> d0
nv_len2:
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    ret

; nv_tick(EN*, AI*): PathNavigation.tick
nv_tick:
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov w21, #AI_PATH
    add x21, x20, x21
    ldr x0, [x20, #AI_NTICK]
    add x0, x0, #1
    str x0, [x20, #AI_NTICK]
    ldr w0, [x20, #AI_FLAGS]
    tst w0, #AIF_DELAYED
    b.eq 1f
    ldr x0, [x19, #EN_LEVEL]
    ldr x0, [x0, #LVL_TIME]
    bl nv_recompute
1:  mov x0, x20
    bl ai_navdone
    cbz w0, 10f
    ; idle: a spider goes on straight to where it wanted
    ldr w0, [x20, #AI_NKIND]
    cmp w0, #NAV_CLIMB
    b.ne 99f
    ldr w0, [x20, #AI_FLAGS]
    tst w0, #AIF_CLIMBTO
    b.eq 99f
    ldr w22, [x20, #AI_NCLIMB]
    ldr w23, [x20, #AI_NCLIMB+4]
    ldr w24, [x20, #AI_NCLIMB+8]
    mov w1, w23
    bl 60f
    b.mi 3f
    ldr d0, [x19, #EN_POS+8]
    scvtf d1, w23
    fcmp d0, d1
    b.ls 2f
    fcvtms w1, d0
    bl 60f
    b.mi 3f
2:  mov x0, x19
    scvtf d0, w22
    scvtf d1, w23
    scvtf d2, w24
    ldr d3, [x20, #AI_NSPD]
    bl _ai_want
    b 99f
3:  ldr w0, [x20, #AI_FLAGS]
    and w0, w0, #~AIF_CLIMBTO
    str w0, [x20, #AI_FLAGS]
    b 99f
60: ; w1 y -> flags mi: the centre of (w22, y, w24) is nearer than its width
    fmov d6, #0.5
    scvtf d0, w22
    scvtf d1, w1
    scvtf d2, w24
    fadd d0, d0, d6
    fadd d1, d1, d6
    fadd d2, d2, d6
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    mov x9, x30
    bl nv_dist2
    ldr s1, [x19, #EN_WIDTH]
    fcvt d1, s1
    fmul d1, d1, d1
    fcmp d0, d1
    ret x9

10: bl nv_temp
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    bl nv_canupdate
    cbz w0, 11f
    bl nv_follow
    b 20f
11: ; in the air: only past a node it falls by
    ldr w0, [x21, #PH_NEXT]
    bl nv_nodepos
    frintm d3, d0
    frintm d5, d2
    ldr w0, [x20, #AI_NKIND]
    cmp w0, #NAV_FLY
    b.eq 12f
    fcmp d9, d1
    b.le 20f
    ldr w0, [x19, #EN_FLAGS]
    tst w0, #EF2_GROUND
    b.ne 20f
    frintm d0, d8
    fcmp d0, d3
    b.ne 20f
    frintm d0, d10
    fcmp d0, d5
    b.ne 20f
    b 13f
12: ldp d0, d4, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    frintm d0, d0
    frintm d4, d4
    frintm d2, d2
    frintm d1, d1
    fcmp d0, d3
    b.ne 20f
    fcmp d4, d1
    b.ne 20f
    fcmp d2, d5
    b.ne 20f
13: bl nv_advance
20: mov x0, x20
    bl ai_navdone
    cbnz w0, 99f
    ldr w0, [x21, #PH_NEXT]
    bl nv_nodepos
    ldr w0, [x20, #AI_NKIND]
    cmp w0, #NAV_WATER
    b.hs 22f
    ; the height it stands at there
    stp d0, d1, [sp]
    str d2, [sp, #16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    sub w2, w2, #1
    mov w22, w2
    mov x0, x19
    bl ai_pb
    ldrb w1, [x0, #PB_FLAGS]
    ldr s3, [x0, #PB_TOP]
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    tst w1, #PBF_AIR
    b.ne 22f
    fcvt d3, s3
    scvtf d1, w22
    fadd d1, d1, d3
22: ldr d3, [x20, #AI_NSPD]
    mov x0, x19
    bl _ai_want
99: LEAVE

; nv_follow: x19, x20, x21, d8-d10 temp position: followThePath with doStuckDetection
nv_follow:
    ENTER
    ldr s0, [x19, #EN_WIDTH]
    fmov s1, #0.5
    fmul s2, s0, s1                     ; width / 2
    fmov s3, #0.75
    fcmp s0, s3
    b.gt 1f
    fsub s2, s3, s2
1:  str s2, [x20, #AI_NWAYPT]
    fcvt d2, s2
    ldr w0, [x20, #AI_NKIND]
    fmov d3, #1.0
    fmov d4, #0.5
    cmp w0, #NAV_WATER
    fcsel d3, d4, d3, eq                ; vertical
    ldr w0, [x21, #PH_NEXT]
    add x22, x21, #PH_NODES
    add x22, x22, w0, uxtw #4           ; next node
    ldp w1, w2, [x22]
    ldr w3, [x22, #8]
    scvtf d11, w1
    scvtf d12, w2
    scvtf d13, w3
    fadd d11, d11, d4
    fadd d13, d13, d4                   ; its middle
    ldp d0, d1, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fabd d0, d0, d11
    fabd d5, d5, d13
    fabd d1, d1, d12
    fcmp d0, d2
    b.pl 2f
    fcmp d5, d2
    b.pl 2f
    fcmp d1, d3
    b.mi 5f
2:  ; Navigation::can_cut_corner, then shouldTargetNextNodeInDirection
    ldr w0, [x22, #12]
    cmp w0, #PT_NEARFIRE
    b.eq 6f
    cmp w0, #PT_NEARDAMAGE
    b.eq 6f
    cmp w0, #PT_WALKDOOR
    b.eq 6f
    ldr w0, [x21, #PH_NEXT]
    ldr w1, [x21, #PH_LEN]
    add w2, w0, #1
    cmp w2, w1
    b.hs 6f
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    fmov d3, d11
    fmov d4, d12
    fmov d5, d13
    bl nv_dist2
    fmov d1, #4.0
    fcmp d0, d1
    b.ge 6f
    bl nv_direct
    cbnz w0, 5f
    ; past the corner: the next node lies behind the way to this one
    fsub d11, d11, d8
    fsub d12, d12, d9
    fsub d13, d13, d10
    ldp w1, w2, [x22, #16]
    ldr w3, [x22, #24]
    scvtf d3, w1
    scvtf d4, w2
    scvtf d5, w3
    fmov d6, #0.5
    fadd d3, d3, d6
    fadd d5, d5, d6
    fsub d3, d3, d8
    fsub d4, d4, d9
    fsub d5, d5, d10
    fmov d0, d11
    fmov d1, d12
    fmov d2, d13
    bl nv_len2
    fmov d7, d0                         ; cs
    fmov d0, d3
    fmov d1, d4
    fmov d2, d5
    bl nv_len2                          ; ns
    fcmp d0, d7
    b.mi 3f
    fmov d1, #0.5
    fcmp d7, d1
    b.pl 6f
3:  fsqrt d7, d7
    fsqrt d16, d0
    adrp x9, Lnormeps@PAGE
    ldr d17, [x9, Lnormeps@PAGEOFF]
    fcmp d7, d17                        ; Vec3.normalize gives zero for a tiny vector
    b.mi 6f
    fcmp d16, d17
    b.mi 6f
    fdiv d11, d11, d7
    fdiv d12, d12, d7
    fdiv d13, d13, d7
    fdiv d3, d3, d16
    fdiv d4, d4, d16
    fdiv d5, d5, d16
    fmul d0, d11, d3
    fmul d1, d12, d4
    fmul d2, d13, d5
    fadd d0, d0, d1
    fadd d0, d0, d2
    fcmp d0, #0.0
    b.pl 6f
5:  bl nv_advance
6:  ; doStuckDetection
    ldr s14, [x19, #EN_SPEED]
    ldr x0, [x20, #AI_NTICK]
    ldr x1, [x20, #AI_NSTUCKT]
    sub x1, x0, x1
    cmp x1, #100
    b.le 20f
    fmov s1, #1.0
    fmul s2, s14, s14
    fcmp s14, s1
    fcsel s2, s14, s2, ge
    mov w1, #100
    scvtf s1, w1
    fmul s2, s2, s1
    fmov s1, #0.25
    fmul s2, s2, s1
    fcvt d6, s2
    fmul d6, d6, d6
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    ldp d3, d4, [x20, #AI_NSTUCKP]
    ldr d5, [x20, #AI_NSTUCKP+16]
    bl nv_dist2
    ldr w1, [x20, #AI_FLAGS]
    and w1, w1, #~AIF_STUCK
    fcmp d0, d6
    b.pl 11f
    orr w1, w1, #AIF_STUCK
    str wzr, [x21, #PH_HAS]
11: str w1, [x20, #AI_FLAGS]
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl nv_mark
20: mov x0, x20
    bl ai_navdone
    cbnz w0, 99f
    ldr w0, [x21, #PH_NEXT]
    add x22, x21, #PH_NODES
    add x22, x22, w0, uxtw #4
    ldr x23, [x22]
    ldr w24, [x22, #8]
    ldr x25, [x19, #EN_LEVEL]
    ldr x25, [x25, #LVL_TIME]
    add x9, x20, #AI_NTONODE
    ldr x1, [x9]
    ldr w2, [x9, #8]
    cmp x1, x23
    ccmp w2, w24, #0, eq
    b.ne 21f
    ldr x1, [x20, #AI_NTOTIMER]
    ldr x2, [x20, #AI_NTOLAST]
    sub x2, x25, x2
    add x1, x1, x2
    str x1, [x20, #AI_NTOTIMER]
    b 23f
21: str x23, [x9]
    str w24, [x9, #8]
    scvtf d3, w23
    asr x1, x23, #32
    scvtf d4, w1
    scvtf d5, w24
    fmov d6, #0.5
    fadd d3, d3, d6
    fadd d5, d5, d6
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl nv_dist2
    fsqrt d0, d0
    movi d1, #0
    fcmp s14, #0.0
    b.le 22f
    fcvt d1, s14
    fdiv d1, d0, d1
    fmov d2, #20.0
    fmul d1, d1, d2
22: str d1, [x20, #AI_NTOLIMIT]
23: ldr d0, [x20, #AI_NTOLIMIT]
    fcmp d0, #0.0
    b.le 24f
    fmov d1, #3.0
    fmul d0, d0, d1
    ldr x1, [x20, #AI_NTOTIMER]
    scvtf d1, x1
    fcmp d1, d0
    b.le 24f
    bl nv_reset
    str wzr, [x21, #PH_HAS]
24: str x25, [x20, #AI_NTOLAST]
99: LEAVE
.section __TEXT,__const
.p2align 3
Lnormeps: .quad 0x3ee4f8b580000000      ; Vec3.normalize's 1.0E-5F
.text

; nv_direct: x19-x21, d8-d10 -> w0: canMoveDirectly to the next node
nv_direct:
    ldr w0, [x20, #AI_NKIND]
    mov w5, #0
    cmp w0, #NAV_WATER
    b.lo 9f
    b.eq 1f
    mov w5, #1
    cmp w0, #NAV_FLY
    b.eq 1f
    mov w5, #0
    ldr w1, [x19, #EN_FLAGS]
    tst w1, #(EF2_INWATER | EF2_INLAVA)
    b.eq 9f
1:  stp x29, x30, [sp, #-64]!
    ldr w0, [x21, #PH_NEXT]
    bl nv_nodepos
    ldr s3, [x19, #EN_HEIGHT]
    fcvt d3, s3
    fmov d4, #0.5
    fmul d3, d3, d4
    fadd d1, d1, d3
    stp d8, d9, [sp, #16]
    stp d10, d0, [sp, #32]
    stp d1, d2, [sp, #48]
    ldr x0, [x19, #EN_LEVEL]
    add x1, sp, #16
    add x2, sp, #40
    mov w3, w5
    bl _ai_clear
    ldp x29, x30, [sp], #64
    ret
9:  mov w0, #0
    ret

; _nav_stable(EN*, w1 x, w2 y, w3 z) -> w0 1: isStableDestination
FN _nav_stable
    ldr x9, [x0, #EN_AI]
    ldr x10, [x9, #AI_SPEC]
    ldr x10, [x10, #SP_STABLE]
    cbz x10, 1f
    br x10
1:  stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp w1, w2, [sp, #32]
    str w3, [sp, #40]
    mov x19, x0
    mov x20, x9
    ldr w4, [x20, #AI_NAVF]
    tst w4, #SPF_LAVAWALK
    b.eq 2f
    bl ai_bb
    tst w0, #BB_LAVA
    b.ne 8f
2:  ldp w1, w2, [sp, #32]
    ldr w3, [sp, #40]
    mov x0, x19
    ldr w4, [x20, #AI_NKIND]
    cmp w4, #NAV_WATER
    b.lo 3f
    b.eq 4f
    cmp w4, #NAV_FLY
    b.eq 5f
    sub w2, w2, #1                      ; amphibious: anything below
    bl ai_stf
    tst w0, #SF_AIR
    cset w0, eq
    b 9f
3:  sub w2, w2, #1
    bl ai_stf
    ubfx w0, w0, #3, #1                 ; SF_SOLIDRENDER
    b 9f
4:  bl ai_stf
    tst w0, #SF_SOLIDRENDER
    cset w0, eq
    b 9f
5:  bl ai_get
    bl _st_rec
    ldrb w0, [x0, #ST_STURDY]
    ubfx w0, w0, #1, #1                 ; the top face
    b 9f
8:  mov w0, #1
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
; ---------------------------------------------------------------- set-up and the pool

; w0 = id or index of a name, kept at ai_g + \at
.macro IDOF fn, name, at
    CSTR x0, "\name"
    bl \fn
    str w0, [x19, #\at]
.endm
.macro TAGOF reg, name, at
    mov w0, #\reg
    CSTR x1, "minecraft:\name"
    bl _tag_find
    str w0, [x19, #\at]
.endm

; _ai_init() -> w0 0, or -1 without a pack. Once, after _pack_open and _jm_init. Calls _path_init
FN _ai_init
    ENTER 16
    bl _path_init
    cbnz w0, 90f
    bl ai_tables
    ADR x19, ai_g
    IDOF _ent_find, "minecraft:creeper", AG_CREEPER
    IDOF _ent_find, "minecraft:ghast", AG_GHAST
    IDOF _ent_find, "minecraft:iron_golem", AG_GOLEM
    IDOF _ent_find, "minecraft:phantom", AG_PHANTOM
    IDOF _ent_find, "minecraft:zombified_piglin", AG_ZPIGLIN
    IDOF _item_find, "minecraft:bow", AG_BOW
    IDOF _snd_find, "minecraft:block.wooden_door.open", AG_SOPEN
    IDOF _snd_find, "minecraft:block.wooden_door.close", AG_SCLOSE
    IDOF _st_find, "minecraft:dirt", AG_DIRT
    IDOF _st_find, "minecraft:grass_block", AG_GRASS
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:mob_attack"
    bl _reg_find
    str w0, [x19, #AG_MOBATTACK]
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:wind_charge"
    bl _reg_find
    str w0, [x19, #AG_WIND]
    TAGOF 5, panic_causes, AG_PANIC
    TAGOF 5, no_anger, AG_NOANGER
    TAGOF 2, no_anger_from_wind_charge, AG_NOWIND
    TAGOF 0, doors, AG_TDOORS
    TAGOF 0, edible_for_sheep, AG_TEDIBLE
    mov w0, #SEC_SHAPES
    mov x1, #0
    bl _pack_sec
    str x0, [x19, #AG_SHAPES]
    mov w0, #SEC_BOXES
    mov x1, #0
    bl _pack_sec
    str x0, [x19, #AG_BOXES]
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    str x0, [x19, #AG_ET]
    mov x1, #0x5a1d
    add x0, x19, #AG_LR
    bl _lr_seed
    ; what the goals ask about blocks
    mov w0, #SEC_BLOCKS
    mov x1, sp
    bl _pack_sec
    cbz x0, 90f
    mov x20, x0
    ldr x21, [sp]
    add x21, x21, x20
    mov w22, #0
    ADR x24, ai_blk
1:  cmp x20, x21
    b.hs 8f
    cmp w22, #BB_MAX
    b.hs 8f
    mov w23, #0
    ldr w0, [x20, #BK_NAME]
    bl _pack_str
    mov x25, x0
    CSTR x1, "_door"
    bl ai_ends
    cbnz w0, 2f
    mov x0, x25
    CSTR x1, "fence"
    bl ai_ends
2:  orr w23, w23, w0                    ; BB_DOORFENCE
    mov x0, x25
    CSTR x1, "minecraft:grass_block"
    bl _strcmp
    cbnz w0, 3f
    orr w23, w23, #BB_GRASS
3:  mov x0, x25
    CSTR x1, "minecraft:lava"
    bl _strcmp
    cbnz w0, 4f
    orr w23, w23, #BB_LAVA
4:  ldr w0, [x19, #AG_TDOORS]
    mov w1, w22
    bl _tag_has
    cbz w0, 5f
    orr w23, w23, #BB_DOOR
    mov x0, x25
    CSTR x1, "minecraft:iron_door"
    bl _strcmp
    cbz w0, 5f
    orr w23, w23, #BB_HANDDOOR
5:  ldr w0, [x19, #AG_TEDIBLE]
    mov w1, w22
    bl _tag_has
    cbz w0, 6f
    orr w23, w23, #BB_EDIBLE
6:  strb w23, [x24, w22, uxtw]
    add x20, x20, #BK_SIZE
    add w22, w22, #1
    b 1b
8:  mov w0, #0
    b 99f
90: mov w0, #-1
99: LEAVE

; ai_ends(cstr, cstr end) -> w0 1
ai_ends:
    ENTER
    mov x19, x0
    mov x20, x1
    bl _strlen
    mov x21, x0
    mov x0, x20
    bl _strlen
    subs x21, x21, x0
    mov w0, #0
    b.lo 9f
    add x0, x19, x21
    mov x1, x20
    bl _strcmp
    cmp w0, #0
    cset w0, eq
9:  LEAVE

; _ai_new(EN*, const SP*) -> AI*, or NULL when the pool is empty or a goal list too long
FN _ai_new
    ENTER
    mov x19, x0
    mov x21, x1
    bl _ai_free
    str xzr, [x19, #EN_AI]
    ADR x22, ai_g
    ldp w23, w24, [x22, #AG_HI]
    ADR x25, ai_own
    mov w26, #AI_POOL
1:  cbz w26, 90f
    sub w26, w26, #1
    cmp w24, #AI_POOL
    csel w24, w24, wzr, lo
    mov w0, #AI_SIZE
    ADR x20, ai_pool
    umaddl x20, w24, w0, x20
    ldr x1, [x25, w24, uxtw #3]
    cbz x1, 2f
    ldr x2, [x1, #EN_AI]                ; one that nobody gave back
    cmp x2, x20
    b.ne 2f
    ldr w2, [x1, #EN_ID]
    ldr w3, [x20, #AI_ID]
    cmp w2, w3
    b.ne 2f
    ldr w2, [x1, #EN_FLAGS]
    mov w3, #EF2_REMOVED
    tst w2, w3
    b.ne 2f
    add w24, w24, #1
    b 1b
2:  str x19, [x25, w24, uxtw #3]
    add w24, w24, #1
    cmp w23, w24
    csel w23, w23, w24, hs
    stp w23, w24, [x22, #AG_HI]
    mov x0, x20
    mov w1, #AI_SIZE
    bl _bzero
    str x19, [x20, #AI_EN]
    ldr w0, [x19, #EN_ID]
    str w0, [x20, #AI_ID]
    str x21, [x20, #AI_SPEC]
    ldp w0, w1, [x21, #SP_FLAGS]
    stp w0, w1, [x20, #AI_NAVF]
    ldp w0, w1, [x21, #SP_MOVE]
    stp w0, w1, [x20, #AI_MKIND]
    ; attributes of its type
    ldr w0, [x19, #EN_TYPE]
    bl ai_et
    ldr s0, [x0, #ET_SPEED]
    fcvt d0, s0
    ldr s1, [x21, #SP_FLYSPEED]
    fcvt d1, s1
    mov x9, x0
    mov x0, x19
    mov w1, #0                      ; what /attribute did before it had an AI
    bl _gc_attr_mob
    stp d0, d1, [x20, #AI_SPEEDATTR]
    ldr s0, [x9, #ET_FOLLOW]
    fcvt d0, s0
    mov w1, #11
    bl _gc_attr_mob
    mov x0, x9
    str d0, [x20, #AI_FOLLOW]
    ldr s0, [x0, #ET_EYE]
    ldr s1, [x0, #ET_STEP]
    stp s0, s1, [x20, #AI_EYE]
.macro SPDEF from, dflt, to
    ldr s0, [x21, #\from]
    mov w0, #\dflt
    scvtf s1, w0
    fcmp s0, #0.0
    fcsel s0, s1, s0, eq
    str s0, [x20, #\to]
.endm
    SPDEF SP_HEADX, 40, AI_HEADX
    SPDEF SP_HEADY, 75, AI_HEADY
    SPDEF SP_HEADSPD, 10, AI_HEADSPD
    SPDEF SP_VISITMUL, 1, AI_NVISITMUL
    SPDEF SP_PATHLEN, 16, AI_NPATHLEN
    fmov s0, #0.5
    str s0, [x20, #AI_NWAYPT]
    mov w0, #-1
    str w0, [x20, #AI_LASTDMG]
    str w0, [x20, #AI_HOMER]
    str w0, [x20, #AI_GOALLOCK]
    str w0, [x20, #AI_TGTLOCK]
    ; path costs
    ADR x1, _path_malus
    add x2, x20, #AI_MALUS
    mov w3, #PT_COUNT
3:  ldr w0, [x1], #4
    str w0, [x2], #4
    subs w3, w3, #1
    b.ne 3b
    ldr x1, [x21, #SP_MALUS]
    cbz x1, 5f
    add x2, x20, #AI_MALUS
4:  ldp w3, w4, [x1], #8
    cmp w3, #PT_COUNT
    b.hs 5f
    str w4, [x2, w3, uxtw #2]
    b 4b
5:  str x20, [x19, #EN_AI]
    mov x0, x19
    bl _nav_visits
    mov w27, #0
6:  add x0, x21, w27, uxtw #3           ; SP_GOALS, SP_TARGETS
    ldr x28, [x0]
    cbz x28, 8f
7:  ldr x3, [x28, #GE_GOAL]
    cbz x3, 8f
    ldr w2, [x28, #GE_PRIO]
    ldr x4, [x28, #GE_PARAMS]
    mov w1, w27
    mov x0, x19
    bl _ai_goal_add
    tbnz w0, #31, 89f
    add x28, x28, #GE_SIZE
    b 7b
8:  add w27, w27, #1
    cmp w27, #2
    b.lo 6b
    ldr x9, [x21, #SP_INIT]
    cbz x9, 81f
    mov x0, x19
    mov x1, x20
    blr x9
81: mov x0, x20
    b 99f
89: mov x0, x19
    bl _ai_free
90: mov x0, #0
99: LEAVE

; ai_et(w0 entity type) -> x0 ET*
ai_et:
    ADR x1, ai_g
    ldr x1, [x1, #AG_ET]
    add x0, x1, x0, lsl #6
    ret

; _ai_free(EN*): gives its AI back and clears EN_AI. Nothing without one
FN _ai_free
    ldr x1, [x0, #EN_AI]
    cbz x1, 9f
    ldr x2, [x1, #AI_EN]
    cmp x2, x0
    b.ne 8f
    str xzr, [x1, #AI_EN]
    str wzr, [x1, #AI_NGOALS]           ; a selector that is running stops here
    str wzr, [x1, #AI_NTARGETS]
    ADR x2, ai_pool
    sub x2, x1, x2
    mov x3, #AI_SIZE
    udiv x2, x2, x3
    ADR x3, ai_own
    str xzr, [x3, x2, lsl #3]
8:  str xzr, [x0, #EN_AI]
9:  ret

; ---------------------------------------------------------------- who

; _ai_remember(WH*, who)
FN _ai_remember
    mov w2, #0
    cmp x1, #1
    b.ls 1f
    ldr w2, [x1, #EN_ID]
1:  str x1, [x0, #WH_WHO]
    str w2, [x0, #WH_ID]
    ret

; _ai_who(const WH*) -> who, 0 when it is gone
FN _ai_who
    ldr x1, [x0, #WH_WHO]
    ldr w2, [x0, #WH_ID]
    mov x0, x1
    cmp x1, #1
    b.lo 9f
    b.ne 1f
    ADR x1, _ai_player
    ldr w1, [x1, #PV_FLAGS]
    tst w1, #TIF_PRESENT
    csel x0, x0, xzr, ne
    ret
1:  ldr w3, [x1, #EN_ID]
    ldr w4, [x1, #EN_FLAGS]
    mov w5, #EF2_REMOVED
    tst w4, w5
    ccmp w3, w2, #0, eq
    csel x0, x0, xzr, eq
9:  ret

; _ai_target(EN*) -> who, 0 when gone
FN _ai_target
    ldr x0, [x0, #EN_AI]
    add x0, x0, #AI_TGT
    b _ai_who

; _ai_set_target(EN*, who): Mob.setTarget
FN _ai_set_target
    str x1, [x0, #EN_TARGET]
    ldr x0, [x0, #EN_AI]
    cbz x0, 9f
    add x0, x0, #AI_TGT
    b _ai_remember
9:  ret

; _ai_info(who, TI*) -> w0 1, or 0 when there is no such entity
FN _ai_info
    cbz x0, 9f
    cmp x0, #1
    b.eq 5f
    ldr w2, [x0, #EN_FLAGS]
    mov w3, #EF2_REMOVED
    tst w2, w3
    b.ne 9f
    str x0, [x1, #TI_WHO]
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    stp d0, d1, [x1, #TI_POS]
    str d2, [x1, #TI_POS+16]
    ldp s3, s4, [x0, #EN_WIDTH]
    fmov s5, #0.5
    fmul s3, s3, s5
    fcvt d3, s3
    fcvt d4, s4
    fsub d5, d0, d3
    fsub d6, d2, d3
    fadd d7, d0, d3
    fadd d16, d1, d4
    fadd d17, d2, d3
    stp d5, d1, [x1, #TI_BOX]
    stp d6, d7, [x1, #TI_BOX+16]
    stp d16, d17, [x1, #TI_BOX+32]
    ; the eyes: its own when it has an AI, else those of its type
    ldr x3, [x0, #EN_AI]
    cbz x3, 1f
    ldr s3, [x3, #AI_EYE]
    b 2f
1:  ldr w3, [x0, #EN_TYPE]
    ADR x4, ai_g
    ldr x4, [x4, #AG_ET]
    add x3, x4, x3, lsl #6
    ldr s3, [x3, #ET_EYE]
2:  fcvt d3, s3
    fadd d3, d1, d3
    str d3, [x1, #TI_EYEY]
    ldp d0, d1, [x0, #EN_VEL]
    ldr d2, [x0, #EN_VEL+16]
    stp d0, d1, [x1, #TI_VEL]
    str d2, [x1, #TI_VEL+16]
    ldr w3, [x0, #EN_HEALTH]
    str w3, [x1, #TI_HEALTH]
    ldr w3, [x0, #EN_HEADYAW]
    ldr w4, [x0, #EN_PITCH]
    stp w3, w4, [x1, #TI_YAW]
    and w3, w2, #EF2_ALIVE              ; TIF_ALIVE is bit 0 too
    ubfx w4, w2, #7, #1
    orr w3, w3, w4, lsl #7              ; baby
    ubfx w4, w2, #11, #1
    orr w3, w3, w4, lsl #5              ; sneaking
    ubfx w4, w2, #13, #1
    orr w3, w3, w4, lsl #6              ; invisible
    str w3, [x1, #TI_FLAGS]
    mov w0, #1
    ret
5:  ADR x2, _ai_player
    ldr w3, [x2, #PV_FLAGS]
    tst w3, #TIF_PRESENT
    b.eq 9f
    str x0, [x1, #TI_WHO]
    orr w3, w3, #TIF_PLAYER
    ldr w4, [x2, #PV_HEALTH]
    stp w4, w3, [x1, #TI_HEALTH]
    add x4, x2, #PV_POS                 ; position, box, eye height
    ldp q0, q1, [x4]
    ldp q2, q3, [x4, #32]
    ldr q4, [x4, #64]
    stp q0, q1, [x1]
    stp q2, q3, [x1, #32]
    str q4, [x1, #64]
    ldp d0, d1, [x2, #PV_VEL]
    ldr d2, [x2, #PV_VEL+16]
    stp d0, d1, [x1, #TI_VEL]
    str d2, [x1, #TI_VEL+16]
    ldr x3, [x2, #PV_YAW]
    str x3, [x1, #TI_YAW]
    mov w0, #1
    ret
9:  mov w0, #0
    ret

; ai_here(EN*, who) -> w0 1: in the same level. Clobbers x2, x3
ai_here:
    ldr x2, [x0, #EN_LEVEL]
    cmp x1, #1
    b.eq 1f
    ldr x3, [x1, #EN_LEVEL]
    b 2f
1:  ADR x3, _ai_player
    ldr x3, [x3, #PV_LEVEL]
    cbz x3, 3f                          ; nobody said which: this one
2:  cmp x2, x3
    cset w0, eq
    ret
3:  mov w0, #1
    ret

; ai_tgt(EN*, TI*) -> x0 its target with TI filled, or 0. Mob.target_info
ai_tgt:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov x20, x1
    bl _ai_target
    mov x21, x0
    cbz x0, 9f
    mov x1, x0
    mov x0, x19
    bl ai_here
    cbz w0, 8f
    mov x0, x21
    mov x1, x20
    bl _ai_info
    cbnz w0, 9f
8:  mov x21, #0
9:  mov x0, x21
    ldr x21, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; ai_dist2(EN*, const f64[3]) -> d0: Entity.distanceToSqr. Clobbers d1-d5
ai_dist2:
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    ldp d3, d4, [x1]
    ldr d5, [x1, #16]
    b nv_dist2

; ai_intl(const TL*, w1 id) -> w0 1 when the list holds it
ai_intl:
    ldr w2, [x0], #4
1:  cbz w2, 9f
    ldr w3, [x0], #4
    sub w2, w2, #1
    cmp w3, w1
    b.ne 1b
    mov w0, #1
    ret
9:  mov w0, #0
    ret

; _ai_types(TL*, const cstr *names), _ai_items: ids of the names up to a 0. Unknown names are left out
FN _ai_types
    ADR x2, _ent_find
    b 1f
FN _ai_items
    ADR x2, _item_find
1:  ENTER
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, #0
2:  ldr x0, [x20], #8
    cbz x0, 3f
    blr x21
    tbnz w0, #31, 2b
    add w22, w22, #1
    str w0, [x19, w22, uxtw #2]
    b 2b
3:  str w22, [x19]
    LEAVE

; ---------------------------------------------------------------- the level as mobs see it

; _ai_sky(LVL*, w1 x, w2 y, w3 z) -> w0 1: Level.canSeeSky
FN _ai_sky
    ldr w4, [x0, #LVL_FLAGS]
    tbz w4, #0, 9f
    stp x29, x30, [sp, #-16]!
    bl _lvl_light
    ubfx w0, w0, #4, #4
    cmp w0, #15
    cset w0, eq
    ldp x29, x30, [sp], #16
    ret
9:  mov w0, #0
    ret

; _ai_brightness(LVL*, w1 x, w2 y, w3 z) -> s0: getLightLevelDependentMagicValue
; (horizon-client-render screen_effects.rs lightmap_brightness)
FN _ai_brightness
    stp x29, x30, [sp, #-16]!
    bl _lvl_light
    ADR x1, _ai_world
    ldr s4, [x1, #AW_AMBIENT]
    ldr w2, [x1, #AW_DARKEN]
    ubfx w3, w0, #4, #4
    and w0, w0, #15
    sub w3, w3, w2
    cmp w3, w0
    csel w0, w3, w0, gt
    cmp w0, #0
    csel w0, w0, wzr, gt
    scvtf s0, w0
    fmov s1, #15.0
    fdiv s0, s0, s1                     ; v
    fmov s1, #3.0
    fmul s1, s1, s0
    fmov s2, #4.0
    fsub s1, s2, s1
    fdiv s0, s0, s1                     ; curved
    fmov s1, #1.0
    fsub s1, s1, s0
    fmul s1, s1, s4
    fadd s0, s0, s1
    ldp x29, x30, [sp], #16
    ret

; _ai_walk_value(EN*, w1 x, w2 y, w3 z) -> s0: getWalkTargetValue
FN _ai_walk_value
    ldr x4, [x0, #EN_AI]
    ldr x4, [x4, #AI_SPEC]
    ldr x5, [x4, #SP_WALKVAL]
    cbz x5, 1f
    br x5
1:  ldr w4, [x4, #SP_FLAGS]
    tst w4, #(SPF_ANIMAL | SPF_MONSTER)
    b.ne 2f
    movi d0, #0
    ret
2:  stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x4, [sp, #16]
    stp w1, w2, [sp, #32]
    str w3, [sp, #40]
    tst w4, #SPF_ANIMAL
    b.eq 3f
    sub w2, w2, #1
    bl ai_bb
    tst w0, #BB_GRASS
    fmov s0, #10.0
    b.ne 9f
3:  ldr x0, [sp, #16]
    ldr x0, [x0, #EN_LEVEL]
    ldp w1, w2, [sp, #32]
    ldr w3, [sp, #40]
    bl _ai_brightness
    fmov s1, #0.5
    fsub s0, s0, s1
    ldr w4, [sp, #24]
    tst w4, #SPF_ANIMAL
    b.ne 9f
    fneg s0, s0
9:  ldp x29, x30, [sp], #48
    ret

; _ai_clear(LVL*, const f64 from[3], const f64 to[3], w3 1 = fluids block) -> w0 1 when nothing is between.
; Level.clip with collision shapes; Horizon world.rs clear_between_for, geometry VoxelShape::clip.
; Context shapes (scaffolding, powder snow) are the plain ones.
.set CC_LVL, 0
.set CC_FROM, 8
.set CC_TO, 16
.set CC_FLU, 24
.set CC_NUDGE, 32       ; f64[3] from + 0.001 (to - from)
.set CC_SHORT, 56       ; 1: too short to hit a shape
.set CC_SIZE, 64
FN _ai_clear
    stp x29, x30, [sp, #-(16 + CC_SIZE)]!
    mov x29, sp
    stp x0, x1, [sp, #16 + CC_LVL]
    str x2, [sp, #16 + CC_TO]
    str w3, [sp, #16 + CC_FLU]
    ldp d0, d1, [x1]
    ldr d2, [x1, #16]
    ldp d3, d4, [x2]
    ldr d5, [x2, #16]
    fsub d3, d3, d0
    fsub d4, d4, d1
    fsub d5, d5, d2
    adrp x9, Lclrc@PAGE
    add x9, x9, Lclrc@PAGEOFF
    ldp d6, d7, [x9]
    fmul d16, d3, d6
    fmul d17, d4, d6
    fmul d18, d5, d6
    fadd d16, d0, d16
    fadd d17, d1, d17
    fadd d18, d2, d18
    stp d16, d17, [sp, #16 + CC_NUDGE]
    str d18, [sp, #16 + CC_NUDGE + 16]
    fmul d3, d3, d3
    fmul d4, d4, d4
    fmul d5, d5, d5
    fadd d3, d3, d4
    fadd d3, d3, d5
    fcmp d3, d7
    cset w9, mi
    str w9, [sp, #16 + CC_SHORT]
    mov x0, x1
    mov x1, x2
    ADR x2, ai_clearcb
    add x3, sp, #16
    bl _ray_traverse
    cmp x0, #0
    cset w0, eq
    ldp x29, x30, [sp], #(16 + CC_SIZE)
    ret
.section __TEXT,__const
.p2align 3
Lclrc: .double 0.001, 1.0e-7
.text
; (ctx, w1 x, w2 y, w3 z) -> x0 1 when the ray stops here
ai_clearcb:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x0, [sp, #16]
    stp w1, w2, [sp, #24]
    str w3, [sp, #32]
    ldr x0, [x0, #CC_LVL]
    bl _lvl_get
    cbz w0, 8f                          ; state 0 is air
    str w0, [sp, #36]
    bl _path_rec
    ldrb w2, [x0, #PB_FLAGS]
    ldrb w3, [x0, #PB_MORE]
    ldr x0, [sp, #16]
    ldr w4, [x0, #CC_FLU]
    cbz w4, 1f
    tst w2, #(PBF_FWATER | PBF_FLAVA)
    b.ne 7f
1:  tst w3, #PBM_COLL
    b.eq 8f
    ldr w4, [x0, #CC_SHORT]
    cbnz w4, 8f
    ldr w0, [sp, #36]
    bl _st_rec
    ldrh w4, [x0, #ST_COLL]
    ldr x0, [sp, #16]
    ldp w1, w2, [sp, #24]
    ldr w3, [sp, #32]
    ldp x29, x30, [sp], #48
    b ai_shapehit
7:  mov x0, #1
    b 9f
8:  mov x0, #0
9:  ldp x29, x30, [sp], #48
    ret
; (ctx, w1 x, w2 y, w3 z, w4 shape) -> x0 1 when the ray starts in the shape or meets one of its boxes
ai_shapehit:
    ENTER 80
    mov x19, x0
    mov w0, w4
    scvtf d8, w1
    scvtf d9, w2
    scvtf d10, w3
    ADR x20, ai_g
    ldp x1, x2, [x20, #AG_SHAPES]
    add x1, x1, w0, uxtw #3
    ldp w0, w21, [x1]
    mov w1, #48
    umaddl x22, w0, w1, x2              ; boxes
    ldp d11, d12, [x19, #CC_NUDGE]
    ldr d13, [x19, #CC_NUDGE + 16]
    fsub d11, d11, d8
    fsub d12, d12, d9
    fsub d13, d13, d10
    mov w23, w21
    mov x24, x22
2:  cbz w23, 4f                         ; does it start inside?
    sub w23, w23, #1
    ldp d0, d1, [x24]
    ldp d2, d3, [x24, #16]
    ldp d4, d5, [x24, #32]
    add x24, x24, #48
    fcmp d11, d0
    b.lt 2b
    fcmp d12, d1
    b.lt 2b
    fcmp d13, d2
    b.lt 2b
    fcmp d11, d3
    b.pl 2b
    fcmp d12, d4
    b.pl 2b
    fcmp d13, d5
    b.pl 2b
    b 5f
4:  cbz w21, 6f
    sub w21, w21, #1
    ldp d0, d1, [x22]
    ldp d2, d3, [x22, #16]
    ldp d4, d5, [x22, #32]
    add x22, x22, #48
    fadd d0, d0, d8
    fadd d1, d1, d9
    fadd d2, d2, d10
    fadd d3, d3, d8
    fadd d4, d4, d9
    fadd d5, d5, d10
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d4, d5, [sp, #32]
    mov x0, sp
    ldp x1, x2, [x19, #CC_FROM]
    add x3, sp, #48
    bl _aabb_clip
    tbnz w0, #31, 4b
5:  mov x0, #1
    b 9f
6:  mov x0, #0
9:  LEAVE

; _ai_sees(EN*, who) -> w0 1: Sensing.hasLineOfSight, remembered until the next _ai_begin
FN _ai_sees
    ENTER TI_SIZE + 48
    mov x19, x0
    mov x21, x1
    ldr x20, [x0, #EN_AI]
    cbz x20, 80f
    ldr w22, [x20, #AI_NSEEN]
    ldr w23, [x20, #AI_NSEEN + 4]
    add x24, x20, #AI_SEEN
    mov w1, #0
1:  cmp w1, w22
    b.hs 2f
    ldr x2, [x24, w1, uxtw #3]
    cmp x2, x21
    b.eq 3f
    add w1, w1, #1
    b 1b
3:  lsr w0, w23, w1
    and w0, w0, #1
    b 99f
2:  mov w25, #0
    ldr w0, [x20, #AI_FLAGS]
    tst w0, #AIF_BLIND
    b.ne 7f
    cbz x21, 7f
    mov x0, x19
    mov x1, x21
    bl ai_here
    cbz w0, 7f
    mov x0, x21
    mov x1, sp
    bl _ai_info
    cbz w0, 7f
    mov x0, x19
    bl ai_eye
    ldr d3, [sp, #TI_POS]
    ldr d4, [sp, #TI_EYEY]
    ldr d5, [sp, #TI_POS+16]
    add x1, sp, #TI_SIZE
    stp d0, d1, [x1]
    stp d2, d3, [x1, #16]
    stp d4, d5, [x1, #32]
    bl nv_dist2
    mov w0, #16384
    scvtf d1, w0
    fcmp d0, d1
    b.gt 7f
    ldr x0, [x19, #EN_LEVEL]
    add x1, sp, #TI_SIZE
    add x2, sp, #TI_SIZE + 24
    mov w3, #0
    bl _ai_clear
    mov w25, w0
7:  mov w0, w25
    cmp w22, #AI_MAXSEEN
    b.hs 99f
    str x21, [x24, w22, uxtw #3]
    lsl w1, w25, w22
    orr w23, w23, w1
    add w22, w22, #1
    str w22, [x20, #AI_NSEEN]
    str w23, [x20, #AI_NSEEN + 4]
    b 99f
80: mov w0, #0
99: LEAVE

; ai_reaches(EN*, const TI*) -> w0 1: isWithinMeleeAttackRange. The box grows by sqrt(2.04) - 0.6 sideways.
; Its vehicle's box and an item's attack_range (spears) are not looked at
ai_reaches:
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    ldp s3, s4, [x0, #EN_WIDTH]
    fmov s5, #0.5
    fmul s3, s3, s5
    fcvt d3, s3
    fcvt d4, s4
    adrp x2, Lreach@PAGE
    ldr d5, [x2, Lreach@PAGEOFF]
    fsub d16, d0, d3
    fadd d17, d0, d3
    fsub d18, d2, d3
    fadd d19, d2, d3
    fsub d16, d16, d5
    fadd d17, d17, d5
    fsub d18, d18, d5
    fadd d19, d19, d5
    fadd d4, d1, d4
    ldp d20, d21, [x1, #TI_BOX]
    ldp d22, d23, [x1, #TI_BOX+16]
    ldp d24, d25, [x1, #TI_BOX+32]
    mov w0, #0
    fcmp d16, d23
    b.pl 9f
    fcmp d17, d20
    b.le 9f
    fcmp d1, d24
    b.pl 9f
    fcmp d4, d21
    b.le 9f
    fcmp d18, d25
    b.pl 9f
    fcmp d19, d22
    b.le 9f
    mov w0, #1
9:  ret
.section __TEXT,__const
.p2align 3
Lreach: .quad 0x3fea81510ccccccd        ; f64(sqrt(2.04f)) - 0.6
.text

; _ai_in_reach(EN*, who) -> w0 1
FN _ai_in_reach
    ENTER TI_SIZE
    mov x19, x0
    mov x0, x1
    mov x1, sp
    bl _ai_info
    cbz w0, 9f
    mov x0, x19
    mov x1, sp
    bl ai_reaches
9:  LEAVE

; ---------------------------------------------------------------- targeting

; ai_spares(EN*, who) -> w0 1: canAttack is false (goals.rs spares_target, refuses_attack_type)
ai_spares:
    ldr x2, [x0, #EN_AI]
    cmp x1, #1
    b.ne 2f
    ldr x3, [x0, #EN_LEVEL]
    ldr w3, [x3, #LVL_DIFFICULTY]
    cbz w3, 8f                          ; peaceful
    ldr w3, [x2, #AI_FLAGS]
    mov w4, #AIF_TAME
    tst w3, w4
    b.eq 3f
    ldr w3, [x0, #EN_OWNER]             ; a pet never attacks its owner
    ADR x4, _ai_player
    ldr w4, [x4, #PV_ID]
    cmp w3, w4
    b.eq 8f
    b 3f
2:  ldr w3, [x1, #EN_TYPE]
    ADR x4, ai_g
    ldr w5, [x4, #AG_GHAST]
    cmp w3, w5
    b.eq 8f
    ldr w5, [x4, #AG_CREEPER]
    cmp w3, w5
    b.ne 3f
    ldr w3, [x0, #EN_TYPE]
    ldr w5, [x4, #AG_GOLEM]
    cmp w3, w5
    b.eq 8f
3:  ldr x3, [x2, #AI_SPEC]
    ldr x3, [x3, #SP_SPARES]
    cbz x3, 9f
    br x3
8:  mov w0, #1
    ret
9:  mov w0, #0
    ret

; ai_pvis(EN*) -> d0: getVisibilityPercent of the player for this mob. Keeps x0
ai_pvis:
    ADR x1, _ai_player
    ldr d0, [x1, #PV_VIS]
    fmov d1, #1.0
    fcmp d0, #0.0
    fcsel d0, d1, d0, eq
    ldr w2, [x1, #PV_HEADTYPE]
    ldr w3, [x0, #EN_TYPE]
    add w3, w3, #1
    cmp w2, w3
    b.ne 1f
    fmov d1, #0.5
    fmul d0, d0, d1
1:  ret

; ai_inrange(EN*, d0 range) -> w0 1: the player is alive, no spectator, not hidden, within the range times
; its visibility (at least 2) and in sight: TargetingConditions.forNonCombat
FN _ai_sees_player
ai_inrange:
    ENTER
    mov x19, x0
    fmov d8, d0
    ADR x20, _ai_player
    ldr w0, [x20, #PV_FLAGS]
    mov w1, #(TIF_PRESENT | TIF_ALIVE | TIF_SPECTATOR | TIF_HIDDEN)
    and w0, w0, w1
    cmp w0, #(TIF_PRESENT | TIF_ALIVE)
    b.ne 8f
    mov x0, x19
    mov x1, #1
    bl ai_here
    cbz w0, 9f
    mov x0, x19
    bl ai_pvis
    fmul d0, d8, d0
    fmov d1, #2.0
    fmaxnm d8, d0, d1
    fmul d8, d8, d8
    add x1, x20, #PV_POS
    bl ai_dist2
    fcmp d0, d8
    b.gt 8f
    mov x0, x19
    mov x1, #1
    bl _ai_sees
    b 9f
8:  mov w0, #0
9:  LEAVE

; ai_reach2(EN* target, d0 range) -> d0: the squared range from which a mob sees it (visibility.rs reach_sqr).
; What it wears on its head is left out. Keeps x0
ai_reach2:
    fmov d1, #1.0
    ldr w1, [x0, #EN_FLAGS]
    mov w2, #EF2_INVISIBLE
    tst w1, w2
    b.eq 3f
    add x1, x0, #EN_EQUIP + 2*SK_SIZE   ; feet, legs, chest, head
    mov w2, #4
    mov w3, #0
1:  ldr w4, [x1, #SK_ITEM]
    ldr w5, [x1, #SK_COUNT]
    cmp w4, #0
    ccmp w5, #0, #4, ne
    cinc w3, w3, gt
    add x1, x1, #SK_SIZE
    subs w2, w2, #1
    b.ne 1b
    scvtf s1, w3
    fmov s2, #0.25
    fmul s1, s1, s2
    adrp x1, Lvis@PAGE
    add x1, x1, Lvis@PAGEOFF
    ldr s2, [x1, #8]
    fmaxnm s1, s1, s2
    fcvt d1, s1
    ldr d2, [x1]
    fmul d1, d2, d1
3:  fmul d0, d0, d1
    fmov d1, #2.0
    fmaxnm d0, d0, d1
    fmul d0, d0, d0
    ret
.section __TEXT,__const
.p2align 3
Lvis: .double 0.7
      .float 0.1, 0
.text

; _ai_can_target(EN*, who, d0 range) -> w0 1: TargetingConditions.forCombat, sight included
FN _ai_can_target
    ENTER
    mov x19, x0
    mov x20, x1
    fmov d8, d0
    cbz x1, 8f
    bl ai_spares
    cbnz w0, 8f
    mov x0, x19
    cmp x20, #1
    b.ne 1f
    ADR x1, _ai_player
    ldr w1, [x1, #PV_FLAGS]
    tst w1, #TIF_CREATIVE
    b.ne 8f
    fmov d0, d8
    bl ai_inrange
    b 9f
1:  cmp x19, x20
    b.eq 8f
    ldr w1, [x20, #EN_FLAGS]
    mov w2, #(EF2_ALIVE | EF2_REMOVED)
    and w1, w1, w2
    cmp w1, #EF2_ALIVE
    b.ne 8f
    mov x0, x20
    fmov d0, d8
    bl ai_reach2
    fmov d9, d0
    mov x0, x19
    add x1, x20, #EN_POS
    bl ai_dist2
    fcmp d0, d9
    b.gt 8f
    mov x0, x19
    mov x1, x20
    bl _ai_sees
    b 9f
8:  mov w0, #0
9:  LEAVE

; _ai_nearest_player(EN*, d0 range, filter or 0) -> who: the player as a target
FN _ai_nearest_player
    ENTER
    mov x19, x0
    mov x20, x1
    mov x1, #1
    bl _ai_can_target
    cbz w0, 9f
    cbz x20, 1f
    mov x0, x19
    mov x1, #1
    blr x20
    cbz w0, 9f
1:  mov x0, #1
    LEAVE
9:  mov x0, #0
    LEAVE

; ai_scan(EN*, const f64 box[6], const TL* or 0, pred, ctx, w5 1 = the later of two as near wins,
;         d0-d2 point) -> EN*: the mob or thing nearest to the point of all that are alive, not itself, of a listed
; type and that pred(EN* self, EN* it, ctx) takes. Only nearer ones are asked, in join order (world/nearby.rs)
.set SCAN_CAP, 500
ai_scan:
    ENTER SCAN_CAP*8
    mov x19, x0
    mov x20, x2
    mov x21, x3
    mov x22, x4
    mov w28, w5
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    ldr x0, [x19, #EN_LEVEL]
    mov x2, sp
    mov w3, #SCAN_CAP
    bl _ent_in_box
    mov w23, w0
    mov x24, sp
    mov x25, #0                         ; best
    mov x0, #0x7ff0000000000000
    fmov d11, x0
1:  cbz w23, 9f
    sub w23, w23, #1
    ldr x26, [x24], #8
    cmp x26, x19
    b.eq 1b
    ldr w1, [x26, #EN_FLAGS]
    mov w2, #(EF2_ALIVE | EF2_REMOVED)
    and w1, w1, w2
    cmp w1, #EF2_ALIVE
    b.ne 1b
    cbz x20, 2f
    mov x0, x20
    ldr w1, [x26, #EN_TYPE]
    bl ai_intl
    cbz w0, 1b
2:  ldp d0, d1, [x26, #EN_POS]
    ldr d2, [x26, #EN_POS+16]
    fmov d3, d8
    fmov d4, d9
    fmov d5, d10
    bl nv_dist2
    fmov d12, d0
    fcmp d0, d11
    b.mi 3f
    b.ne 1b
    cbz w28, 1b
3:  mov x0, x19
    mov x1, x26
    mov x2, x22
    blr x21
    cbz w0, 1b
    mov x25, x26
    fmov d11, d12
    b 1b
9:  mov x0, x25
    LEAVE

; ai_cube(d0-d2 point, d3 range, x0 f64 box[6]): a box that touches everything whose position is in range
ai_cube:
    fmov d4, #1.0
    fadd d4, d3, d4
    fsub d5, d0, d4
    fsub d6, d1, d4
    fsub d7, d2, d4
    fadd d16, d0, d4
    fadd d17, d1, d4
    fadd d18, d2, d4
    stp d5, d6, [x0]
    stp d7, d16, [x0, #16]
    stp d17, d18, [x0, #32]
    ret

; NC: what the predicates below need
.set NC_PT, 0           ; f64[3] the point
.set NC_RANGE, 24       ; f64
.set NC_FILTER, 32
.set NC_BEYOND, 40      ; f64 squared, 0 none
.set NC_BOX, 48         ; f64[6]
.set NC_SIZE, 96

; ai_within(EN* it x1, ctx x2) -> flags le when every coordinate is within the range of the point
ai_within:
    ldp d0, d1, [x1, #EN_POS]
    ldr d2, [x1, #EN_POS+16]
    ldp d3, d4, [x2, #NC_PT]
    ldp d5, d6, [x2, #NC_PT+16]
    fabd d0, d0, d3
    fabd d1, d1, d4
    fabd d2, d2, d5
    fmaxnm d0, d0, d1
    fmaxnm d0, d0, d2
    fcmp d0, d6
    ret

; the candidates of a target goal. pred(self, it, NC*) -> w0
ai_isprey:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x19, x0
    mov x20, x1
    mov x21, x2
    bl ai_within
    b.hi 8f
    ldr x9, [x21, #NC_FILTER]
    cbz x9, 1f
    mov x0, x19
    mov x1, x20
    blr x9
    cbz w0, 9f
1:  ldr d0, [x21, #NC_BEYOND]
    fcmp d0, #0.0
    b.eq 2f
    mov x0, x19
    add x1, x20, #EN_POS
    bl ai_dist2
    ldr d1, [x21, #NC_BEYOND]
    fcmp d0, d1
    b.le 8f
2:  mov x0, x19
    mov x1, x20
    ldr d0, [x21, #NC_RANGE]
    bl _ai_can_target
    b 9f
8:  mov w0, #0
9:  ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; ai_hunt(EN*, d0 range, const TL*, filter, d1 beyond squared) -> EN*: nearest to its eyes
ai_hunt:
    ENTER NC_SIZE
    mov x19, x0
    mov x20, x1
    str d0, [sp, #NC_RANGE]
    str x2, [sp, #NC_FILTER]
    str d1, [sp, #NC_BEYOND]
    bl ai_eye
    stp d0, d1, [sp, #NC_PT]
    str d2, [sp, #NC_PT+16]
    ldr d3, [sp, #NC_RANGE]
    add x0, sp, #NC_BOX
    bl ai_cube
    mov x0, x19
    add x1, sp, #NC_BOX
    mov x2, x20
    ADR x3, ai_isprey
    mov x4, sp
    mov w5, #0
    ldp d0, d1, [sp, #NC_PT]
    ldr d2, [sp, #NC_PT+16]
    bl ai_scan
    LEAVE

; _ai_nearest(EN*, d0 range, const TL* or 0, filter or 0) -> EN* or 0: the nearest one it may target
FN _ai_nearest
    movi d1, #0
    b ai_hunt

; ---------------------------------------------------------------- the step

; _ai_begin(EN*): Sensing.tick, Mob.asValidTarget (ai.rs drop_invalid_player_target: no dead, spectating or
; hidden player, none in Peaceful, a creative one only for the phantom) and LivingEntity.baseTick's part
; about attackers (hurt_by.rs base_tick)
FN _ai_begin
    ldr x1, [x0, #EN_AI]
    cbz x1, 9f
    ENTER TI_SIZE
    mov x19, x0
    mov x20, x1
    str xzr, [x20, #AI_NSEEN]           ; and the bits
    ldr x0, [x20, #AI_TGT+WH_WHO]
    cbz x0, 1f
    add x0, x20, #AI_TGT
    bl _ai_who
    cbz x0, 5f                          ; its target is gone
    cmp x0, #1
    b.ne 1f
    ADR x1, _ai_player
    ldr w1, [x1, #PV_FLAGS]
    tbz w1, #0, 5f                      ; TIF_ALIVE
    tst w1, #(TIF_SPECTATOR | TIF_HIDDEN)
    b.ne 4f
    ldr x2, [x19, #EN_LEVEL]
    ldr w2, [x2, #LVL_DIFFICULTY]
    cbz w2, 4f
    tst w1, #TIF_CREATIVE
    b.eq 1f
    ADR x2, ai_g
    ldr w2, [x2, #AG_PHANTOM]
    ldr w3, [x19, #EN_TYPE]
    cmp w3, w2
    b.eq 1f
4:  ADR x2, ai_g                        ; these two also forget who hit them. Their anger is their module's
    ldr w3, [x19, #EN_TYPE]
    ldr w4, [x2, #AG_GOLEM]
    ldr w5, [x2, #AG_ZPIGLIN]
    cmp w3, w4
    ccmp w3, w5, #4, ne
    b.ne 5f
    str xzr, [x20, #AI_HURTBY+WH_WHO]
    str wzr, [x20, #AI_HURTBY+WH_ID]
5:  mov x0, x19
    mov x1, #0
    bl _ai_set_target
1:  ldr x0, [x20, #AI_HURTBY+WH_WHO]
    cbz x0, 8f
    add x0, x20, #AI_HURTBY
    bl _ai_who
    cbz x0, 8f
    mov x1, sp
    bl _ai_info
    cbz w0, 8f
    ldr w0, [sp, #TI_FLAGS]
    ldr w1, [x19, #EN_AGE]
    tbz w0, #0, 2f
    ldr w2, [x20, #AI_HURTBYAGE]
    sub w2, w1, w2
    cmp w2, #100
    b.le 8f
2:  str w1, [x20, #AI_HURTBYAGE]
    str xzr, [x20, #AI_HURTBY+WH_WHO]
    str wzr, [x20, #AI_HURTBY+WH_ID]
8:  LEAVE
9:  ret

; _ai_on_hurt(EN*, w1 damage type, who): lastDamageSource and setLastHurtByMob (hurt_by.rs resolve), and
; somebody is near again (ai.rs after_hurt)
FN _ai_on_hurt
    str wzr, [x0, #EN_NOACTION]
    ldr x3, [x0, #EN_AI]
    cbz x3, 9f
    ENTER
    mov x19, x0
    mov x20, x3
    mov w21, w1
    mov x22, x2
    ldr w23, [x19, #EN_AGE]
    str w21, [x20, #AI_LASTDMG]
    str w23, [x20, #AI_LASTDMGAGE]
    cbz x22, 8f
    ; hurt_by.rs resolve: the player's hit counts for the kill whatever the tags below say
    cmp x22, #1
    b.eq 2f
    ldr x9, [x22, #EN_AI]               ; an arrow of the player has no mind, a tamed wolf has
    cbnz x9, 3f
    ldr w9, [x22, #EN_OWNER]
    mov w10, #0x7fffffff                ; _xpl_player_id: the owner is the player
    cmp w9, w10
    b.ne 3f
2:  add w9, w23, #1
    str w9, [x20, #AI_PLAYERHIT]
3:  ADR x24, ai_g
    ldr w0, [x24, #AG_NOANGER]
    bl _tag_has
    cbnz w0, 8f
    ldr w0, [x24, #AG_WIND]
    cmp w0, w21
    b.ne 1f
    ldr w0, [x24, #AG_NOWIND]
    ldr w1, [x19, #EN_TYPE]
    bl _tag_has
    cbnz w0, 8f
1:  add x0, x20, #AI_HURTBY
    mov x1, x22
    bl _ai_remember
    str w23, [x20, #AI_HURTBYAGE]
8:  LEAVE
9:  ret

; _ai_step(EN*): Mob.serverAiStep. A mount that its rider steers must not come here
FN _ai_step
    ldr x1, [x0, #EN_AI]
    cbz x1, 9f
    ENTER
    mov x19, x0
    mov x20, x1
    ldr w0, [x19, #EN_NOACTION]
    add w0, w0, #1
    str w0, [x19, #EN_NOACTION]
    ldr w0, [x19, #EN_AGE]
    ldrsw x1, [x19, #EN_AGE]
    ldrsw x2, [x19, #EN_ID]
    add x1, x1, x2
    and w21, w1, #1
    cmp w0, #1
    csel w21, w21, wzr, gt              ; 1 = only goals that want every tick
    mov w22, #1
1:  mov w0, w22                         ; targets, then goals
    mov w1, w21
    bl sel_run
    ldr x0, [x19, #EN_AI]
    cmp x0, x20
    b.ne 8f                             ; a goal took its AI away
    subs w22, w22, #1
    b.hs 1b
    ldr w23, [x20, #AI_FLAGS]
    mov w0, #AIF_FROZEN
    ands w23, w23, w0
    b.ne 2f
    ldr w9, [x20, #AI_FLAGS]
    tbnz w9, #16, 2f                    ; AIF_NAVWAIT
    mov x0, x19
    mov x1, x20
    bl nv_tick
2:  ldr x9, [x20, #AI_SPEC]
    ldr x9, [x9, #SP_CUSTOM]
    cbz x9, 3f
    mov x0, x19
    mov x1, x20
    blr x9
    ldr x0, [x19, #EN_AI]
    cmp x0, x20
    b.ne 8f
3:  cbz w23, 4f
    ldr w0, [x20, #AI_FLAGS]
    and w0, w0, #~AIF_JUMPING
    str w0, [x20, #AI_FLAGS]
    b 8f
4:  ldr x9, [x20, #AI_SPEC]
    ldr x9, [x9, #SP_MOVEFN]
    mov x0, x19
    mov x1, x20
    cbz x9, 5f
    blr x9
    b 6f
5:  bl mc_move
6:  ldr w0, [x20, #AI_FLAGS]
    mov w1, #AIF_NOLOOK
    tst w0, w1
    b.ne 7f
    ldr x9, [x20, #AI_SPEC]
    ldr x9, [x9, #SP_LOOKFN]
    mov x0, x19
    mov x1, x20
    cbz x9, 61f
    blr x9
    b 7f
61: bl mc_look
7:  ldr w0, [x20, #AI_FLAGS]            ; JumpControl.tick
    ubfx w1, w0, #0, #1
    and w0, w0, #~(AIF_JUMP | AIF_JUMPING)
    orr w0, w0, w1, lsl #1
    str w0, [x20, #AI_FLAGS]
8:  LEAVE
9:  ret

; ---------------------------------------------------------------- goal selectors
; Inside: x19 EN*, x20 AI*, x21 first GS, x22 &count, x23 &locks, x24 which

; sel_open(w0 0 goals, 1 targets): sets x21-x24
sel_open:
    mov w24, w0
    add x21, x20, #AI_GOALS
    mov w1, #AI_TARGETS
    add x1, x20, x1
    cmp w0, #0
    csel x21, x21, x1, eq
    add x22, x20, #AI_NGOALS
    add x22, x22, w0, uxtw #2
    add x23, x20, #AI_GOALLOCK
    add x23, x23, w0, uxtw #2
    ret

; sel_call(x25 GS*, x9 function or 0) -> w0 (0 without a function)
sel_call:
    cbz x9, 1f
    mov x0, x19
    mov x1, x20
    add x2, x25, #GS_STATE
    ldr x3, [x25, #GS_PARAMS]
    br x9
1:  mov w0, #0
    ret

; sel_stop(x25 GS*)
sel_stop:
    ldr w0, [x25, #GS_RUN]
    cbz w0, 9f
    str wzr, [x25, #GS_RUN]
    ldr x9, [x25, #GS_GOAL]
    ldr x9, [x9, #GL_STOP]
    b sel_call
9:  ret

; sel_run(w0 which, w1 1 = only every-tick goals): GoalSelector.tick or tickRunningGoals(false)
sel_run:
    ENTER
    mov w28, w1
    bl sel_open
    cbnz w28, 70f
    add x0, x20, #AI_GOALDIS
    ldr w27, [x0, w24, uxtw #2]         ; disabled flags
    mov w26, #0
1:  ldr w0, [x22]                       ; stop what may not go on
    cmp w26, w0
    b.hs 3f
    add x25, x21, x26, lsl #7
    add w26, w26, #1
    ldr w0, [x25, #GS_RUN]
    cbz w0, 1b
    ldr x9, [x25, #GS_GOAL]
    ldr w0, [x9, #GL_FLAGS]
    and w0, w0, #15
    tst w0, w27
    b.ne 2f
    ldp x10, x9, [x9, #GL_USE]
    cmp x9, #0
    csel x9, x10, x9, eq
    bl sel_call
    cbnz w0, 1b
2:  bl sel_stop
    b 1b
3:  mov w1, #0                          ; locks of goals that no longer run
4:  ldrsb w0, [x23, w1, uxtw]
    tbnz w0, #31, 5f
    add x2, x21, x0, lsl #7
    ldr w2, [x2, #GS_RUN]
    cbnz w2, 5f
    mov w2, #-1
    strb w2, [x23, w1, uxtw]
5:  add w1, w1, #1
    cmp w1, #4
    b.lo 4b
    mov w26, #0
10: ldr w0, [x22]
    cmp w26, w0
    b.hs 70f
    add x25, x21, x26, lsl #7
    add w26, w26, #1
    ldr w0, [x25, #GS_RUN]
    cbnz w0, 10b
    ldr x9, [x25, #GS_GOAL]
    ldr w10, [x9, #GL_FLAGS]
    and w10, w10, #15
    tst w10, w27
    b.ne 10b
    ldr w11, [x25, #GS_PRIO]
    mov w1, #0
11: lsr w0, w10, w1                     ; can it take every flag it wants?
    tbz w0, #0, 12f
    ldrsb w0, [x23, w1, uxtw]
    tbnz w0, #31, 12f
    add x2, x21, x0, lsl #7
    ldr x3, [x2, #GS_GOAL]
    ldr w3, [x3, #GL_FLAGS]
    tst w3, #GF_NOINT
    b.ne 10b
    ldr w3, [x2, #GS_PRIO]
    cmp w11, w3
    b.ge 10b
12: add w1, w1, #1
    cmp w1, #4
    b.lo 11b
    ldr x9, [x9, #GL_USE]
    bl sel_call
    cbz w0, 10b
    mov w0, #0
    str w0, [x29, #160]                 ; a spare word of the frame
13: ldr x9, [x25, #GS_GOAL]
    ldr w10, [x9, #GL_FLAGS]
    ldr w1, [x29, #160]
    lsr w0, w10, w1
    tbz w0, #0, 15f
    ldrsb w0, [x23, w1, uxtw]
    tbnz w0, #31, 14f
    str x25, [x29, #168]
    add x25, x21, x0, lsl #7
    bl sel_stop
    ldr x25, [x29, #168]
    ldr w1, [x29, #160]
14: sub w0, w26, #1
    strb w0, [x23, w1, uxtw]
15: add w1, w1, #1
    str w1, [x29, #160]
    cmp w1, #4
    b.lo 13b
    ldr w0, [x22]
    cmp w0, w26
    b.lo 70f                            ; a stop function emptied the list
    mov w0, #1
    str w0, [x25, #GS_RUN]
    ldr x9, [x25, #GS_GOAL]
    ldr x9, [x9, #GL_START]
    bl sel_call
    b 10b
70: mov w26, #0
71: ldr w0, [x22]
    cmp w26, w0
    b.hs 99f
    add x25, x21, x26, lsl #7
    add w26, w26, #1
    ldr w0, [x25, #GS_RUN]
    cbz w0, 71b
    cbz w28, 73f
    ldr x10, [x25, #GS_GOAL]
    ldr x9, [x10, #GL_EVERY]
    cbz x9, 72f
    bl sel_call
    cbz w0, 71b
    b 73f
72: ldr w0, [x10, #GL_FLAGS]
    tst w0, #GF_EVERY
    b.eq 71b
73: ldr x9, [x25, #GS_GOAL]
    ldr x9, [x9, #GL_TICK]
    bl sel_call
    b 71b
99: LEAVE

; _ai_goal_add(EN*, w1 0 goals or 1 targets, w2 priority, const GL*, params) -> w0 slot or -1
FN _ai_goal_add
    ldr x9, [x0, #EN_AI]
    cbz x9, 9f
    cmp w1, #0
    mov w10, #AI_MAXGOALS
    mov w11, #AI_MAXTARGETS
    csel w10, w10, w11, eq
    mov w11, #AI_GOALS
    mov w12, #AI_TARGETS
    csel w11, w11, w12, eq
    add x12, x9, #AI_NGOALS
    ldr w13, [x12, w1, uxtw #2]
    cmp w13, w10
    b.hs 9f
    add w14, w13, #1
    str w14, [x12, w1, uxtw #2]
    add x11, x9, x11
    add x11, x11, x13, lsl #7
    stp x3, x4, [x11, #GS_GOAL]
    stp w2, wzr, [x11, #GS_PRIO]
    add x12, x11, #GS_STATE
    stp xzr, xzr, [x12]
    stp xzr, xzr, [x12, #16]
    stp xzr, xzr, [x12, #32]
    stp xzr, xzr, [x12, #48]
    stp xzr, xzr, [x12, #64]
    stp xzr, xzr, [x12, #80]
    str xzr, [x12, #96]
    mov w0, w13
    ret
9:  mov w0, #-1
    ret

; _ai_goal_remove(EN*, const GL*): stops it and takes it out of both lists. Not from inside a goal
FN _ai_goal_remove
    ENTER
    mov x19, x0
    ldr x20, [x0, #EN_AI]
    cbz x20, 99f
    mov x27, x1
    mov w28, #0
1:  mov w0, w28
    bl sel_open
    mov w26, #0
2:  ldr w0, [x22]
    cmp w26, w0
    b.hs 8f
    add x25, x21, x26, lsl #7
    ldr x1, [x25, #GS_GOAL]
    cmp x1, x27
    add w26, w26, #1
    b.ne 2b
    sub w26, w26, #1
    bl sel_stop
    ldr w2, [x22]
    sub w2, w2, #1
    str w2, [x22]
    sub w2, w2, w26
    lsl x2, x2, #7
    mov x0, x25
    add x1, x25, #GS_SIZE
    bl _memmove
    mov w1, #0
3:  ldrsb w0, [x23, w1, uxtw]
    cmp w0, w26
    b.lt 5f
    sub w0, w0, #1
    mov w2, #-1
    csel w0, w2, w0, eq
    strb w0, [x23, w1, uxtw]
5:  add w1, w1, #1
    cmp w1, #4
    b.lo 3b
    b 2b
8:  add w28, w28, #1
    cmp w28, #2
    b.lo 1b
99: LEAVE

; _ai_goals_clear(EN*): GoalSelector.stop_all and clear of both lists
FN _ai_goals_clear
    ENTER
    mov x19, x0
    ldr x20, [x0, #EN_AI]
    cbz x20, 99f
    mov w28, #0
1:  mov w0, w28
    bl sel_open
    mov w26, #0
2:  ldr w0, [x22]
    cmp w26, w0
    b.hs 3f
    add x25, x21, x26, lsl #7
    add w26, w26, #1
    bl sel_stop
    b 2b
3:  str wzr, [x22]
    mov w0, #-1
    str w0, [x23]
    add w28, w28, #1
    cmp w28, #2
    b.lo 1b
99: LEAVE

; _ai_goal_running(EN*, const GL*) -> w0 1
FN _ai_goal_running
    ldr x9, [x0, #EN_AI]
    mov w0, #0
    cbz x9, 9f
    add x10, x9, #AI_GOALS
    ldr w11, [x9, #AI_NGOALS]
    mov w14, #0
1:  cbz w11, 3f
    ldr x12, [x10, #GS_GOAL]
    ldr w13, [x10, #GS_RUN]
    add x10, x10, #GS_SIZE
    sub w11, w11, #1
    cmp x12, x1
    b.ne 1b
    cbz w13, 1b
    mov w0, #1
9:  ret
3:  cbnz w14, 9b
    mov w14, #1
    mov w10, #AI_TARGETS
    add x10, x9, x10
    ldr w11, [x9, #AI_NTARGETS]
    b 1b

; ---------------------------------------------------------------- random positions (goals.rs)

.macro RBOUND n                         ; x19 = EN*: w0 = nextInt(n)
    add x0, x19, #EN_RNG
    mov w1, #\n
    bl _lr_bound
.endm
.macro RFLOAT                           ; s0 = nextFloat()
    add x0, x19, #EN_RNG
    bl _lr_float
.endm
.macro RDOUBLE                          ; d0 = nextDouble()
    add x0, x19, #EN_RNG
    bl _lr_double
.endm

; RP: one search for a position
.set RP_GEN, 0          ; u32 0 in a box, 1 within an angle of a direction
.set RP_CHECK, 4        ; u32 RPC_*
.set RP_H, 8            ; i32
.set RP_V, 12
.set RP_FLY, 16         ; i32 added to y
.set RP_HMAX, 20        ; i32 hover heights
.set RP_HMIN, 24
.set RP_MIN, 32         ; f64 distances
.set RP_MAX, 40
.set RP_XD, 48          ; f64 direction
.set RP_ZD, 56
.set RP_RAD, 64         ; f64
.set RP_OUT, 72
.set RP_SCORE, 80        ; fn(EN*, w1 x, w2 y, w3 z) -> d0, 0 = _ai_walk_value
.set RP_SIZE, 96
.set RPC_ANY, 0         ; DefaultRandomPos
.set RPC_LAND, 1        ; LandRandomPos
.set RPC_AIR, 2         ; AirAndWaterRandomPos
.set RPC_HOVER, 3       ; HoverRandomPos
.set RPC_DRYAIR, 4      ; AirRandomPos: AirAndWaterRandomPos out of water

.section __TEXT,__const
.p2align 3
Lrpc:   .quad 0x3ff921fb60000000        ; pi / 2 as f32
        .quad 0x3ff6a09e60000000        ; sqrt 2 as f32
        .quad 0x3ff921fb54442d18        ; pi / 2
.text

; rp_solid(w0 x, w1 y, w2 z) -> w0 1 when solid; w1 state's PBF_*. x19
rp_solid:
    stp x29, x30, [sp, #-32]!
    ldr x3, [x19, #EN_LEVEL]
    mov w4, w2
    mov w2, w1
    mov w1, w0
    mov w5, w4
    mov x0, x3
    mov w3, w5
    bl _lvl_get
    str w0, [sp, #16]
    bl _path_rec
    ldrb w1, [x0, #PB_FLAGS]
    str w1, [sp, #20]
    ldr w0, [sp, #16]
    bl _st_rec
    ldr w0, [x0, #ST_FLAGS]
    ubfx w0, w0, #12, #1                ; SF_LEGACYSOLID
    ldr w1, [sp, #20]
    ldp x29, x30, [sp], #32
    ret

; ai_pick(RP*): x19, x20 -> w0 1 with RP_OUT written: RandomPos.generateRandomPos, ten tries, the best walk
; value wins and the first of equals
ai_pick:
    ENTER 32
    mov x21, x0
    mov w22, #10
    mov w23, #0                         ; found
    mov x0, #0xfff0000000000000
    fmov d8, x0                         ; best value
    ; an animal cannot do better than grass: later tries only draw
    mov x0, #0x7ff0000000000000
    fmov d9, x0
    ldr w0, [x21, #RP_CHECK]
    cmp w0, #RPC_HOVER
    b.eq 1f
    ldr x0, [x20, #AI_SPEC]
    ldr x1, [x0, #SP_WALKVAL]
    cbnz x1, 1f
    ldr w0, [x0, #SP_FLAGS]
    tst w0, #SPF_ANIMAL
    b.eq 1f
    ADR x0, _ai_world
    ldr s0, [x0, #AW_AMBIENT]
    fmov s1, #1.0
    fcmp s0, s1
    b.hi 1f
    fmov d9, #10.0
1:  ldr x28, [x19, #EN_LEVEL]
    ldr w0, [x21, #RP_H]
    scvtf d10, w0                       ; h, for homes
    ldr w0, [x21, #RP_GEN]
    cbz w0, 2f
    ldr d10, [x21, #RP_MAX]
    ldp d1, d0, [x21, #RP_XD]
    bl ai_atan2
    ADR x9, Lrpc
    ldr d1, [x9]
    fsub d11, d0, d1                    ; centre
2:  ; ---- a try
    ldr w0, [x21, #RP_GEN]
    cbnz w0, 3f
    ldp w24, w25, [x21, #RP_H]
    add x0, x19, #EN_RNG
    lsl w1, w24, #1
    add w1, w1, #1
    bl _lr_bound
    sub w26, w0, w24
    add x0, x19, #EN_RNG
    lsl w1, w25, #1
    add w1, w1, #1
    bl _lr_bound
    sub w27, w0, w25
    add x0, x19, #EN_RNG
    lsl w1, w24, #1
    add w1, w1, #1
    bl _lr_bound
    sub w0, w0, w24
    scvtf d12, w26
    scvtf d13, w0
    b 5f
3:  RFLOAT
    fmov s1, #2.0
    fmul s0, s1, s0
    fmov s1, #1.0
    fsub s0, s0, s1
    fcvt d0, s0
    ldr d1, [x21, #RP_RAD]
    fmul d0, d0, d1
    fadd d14, d11, d0                   ; angle
    RDOUBLE
    fsqrt d0, d0
    ldp d1, d2, [x21, #RP_MIN]
    fsub d3, d2, d1
    fmul d0, d0, d3
    fadd d0, d1, d0
    ADR x9, Lrpc
    ldr d1, [x9, #8]
    fmul d15, d0, d1                    ; distance
    fmov d0, d14
    bl ai_sin
    fneg d1, d15
    fmul d12, d1, d0
    fmov d0, d14
    bl ai_cos
    fmul d13, d15, d0
    ldr d2, [x21, #RP_MAX]
    fabs d0, d12
    fcmp d0, d2
    b.gt 80f
    fabs d0, d13
    fcmp d0, d2
    b.gt 80f
    ldp w25, w24, [x21, #RP_V]
    add x0, x19, #EN_RNG
    lsl w1, w25, #1
    add w1, w1, #1
    bl _lr_bound
    sub w0, w0, w25
    add w27, w0, w24
    frintm d12, d12
    frintm d13, d13
5:  ; generateRandomPosTowardDirection: with a home it leans back towards it
    ldr w0, [x20, #AI_HOMER]
    cmn w0, #1
    b.eq 6f
    fmov d0, #1.0
    fcmp d10, d0
    b.le 6f
.macro LEAN reg, axis
    RDOUBLE
    fmul d0, d0, d10
    fmov d1, #0.5
    fmul d0, d0, d1
    ldr d1, [x19, #EN_POS + \axis*8]
    ldr w0, [x20, #AI_HOME + \axis*4]
    scvtf d2, w0
    fneg d3, d0
    fcmp d1, d2
    fcsel d0, d3, d0, gt
    fadd \reg, \reg, d0
.endm
    LEAN d12, 0
    LEAN d13, 2
6:  ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fadd d0, d12, d0
    scvtf d3, w27
    fadd d1, d3, d1
    fadd d2, d13, d2
    fcvtms w24, d0
    fcvtms w25, d1
    fcvtms w26, d2
    ; ---- is it any good
    fcmp d8, d9
    b.ge 80f
    ldp w0, w27, [x28]                  ; LVL_MINY, height
    add w27, w27, w0                    ; top
    cmp w25, w0
    b.lt 80f
    cmp w25, w27
    b.ge 80f
    bl rp_restricted
    cbnz w0, 80f
    ldr w0, [x21, #RP_CHECK]
    cmp w0, #RPC_AIR
    b.eq 20f
    cmp w0, #RPC_DRYAIR
    b.eq 20f
    mov x0, x19
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl _nav_stable
    cbz w0, 80f
    ldr w0, [x21, #RP_CHECK]
    cmp w0, #RPC_ANY
    b.eq 30f
    cmp w0, #RPC_HOVER
    b.eq 25f
20: ; moveUpOutOfSolid
    mov w0, w24
    mov w1, w25
    mov w2, w26
    bl rp_solid
    cbz w0, 23f
21: add w25, w25, #1
    mov w0, w24
    mov w1, w25
    mov w2, w26
    bl rp_solid
    cmp w25, w27
    b.ge 23f
    cbnz w0, 21b
23: ldr w0, [x21, #RP_CHECK]
    cmp w0, #RPC_AIR
    b.eq 30f
    tst w1, #PBF_FWATER
    b.ne 80f
    b 30f
25: ; a random height over the ground it is in (moveUpToAboveSolid)
    ldp w1, w2, [x21, #RP_HMAX]
    sub w1, w1, w2
    add w1, w1, #1
    add x0, x19, #EN_RNG
    bl _lr_bound
    ldr w2, [x21, #RP_HMIN]
    add w2, w0, w2
    str w2, [sp]                        ; above
    mov w0, w24
    mov w1, w25
    mov w2, w26
    bl rp_solid
    cbz w0, 29f
26: add w25, w25, #1
    cmp w25, w27
    b.ge 27f
    mov w0, w24
    mov w1, w25
    mov w2, w26
    bl rp_solid
    cbnz w0, 26b
27: str w25, [sp, #4]                   ; first free
28: cmp w25, w27
    b.ge 281f
    ldp w0, w1, [sp]
    sub w1, w25, w1
    cmp w1, w0
    b.ge 281f
    add w25, w25, #1
    mov w0, w24
    mov w1, w25
    mov w2, w26
    bl rp_solid
    cbz w0, 28b
    sub w25, w25, #1
281: mov w0, w24
    mov w1, w25
    mov w2, w26
    bl rp_solid
29: tst w1, #PBF_FWATER
    b.ne 80f
30: mov x0, x28
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl _path_type
    add x1, x20, #AI_MALUS
    ldr s0, [x1, w0, uxtw #2]
    fcmp s0, #0.0
    b.ne 80f
    mov x0, x19
    mov w1, w24
    mov w2, w25
    mov w3, w26
    ldr x9, [x21, #RP_SCORE]
    cbz x9, 31f
    blr x9
    b 32f
31: bl _ai_walk_value
    fcvt d0, s0
32: fcmp d0, d8
    b.le 80f
    fmov d8, d0
    mov w23, #1
    stp w24, w25, [sp, #16]
    str w26, [sp, #24]
80: subs w22, w22, #1
    b.ne 2b
    cbz w23, 99f
    ldp w0, w1, [sp, #16]
    ldr w2, [sp, #24]
    scvtf d0, w0
    scvtf d1, w1
    scvtf d2, w2
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    ldr x3, [x21, #RP_OUT]
    stp d0, d1, [x3]
    str d2, [x3, #16]
99: mov w0, w23
    LEAVE

; rp_restricted: x19, x20, d10 h, w24-w26 -> w0 1: GoalUtils.isRestricted: it is near its home, the place is not
rp_restricted:
    ldr w0, [x20, #AI_HOMER]
    cmn w0, #1
    b.eq 9f
    ldp w1, w2, [x20, #AI_HOME]
    ldr w3, [x20, #AI_HOME+8]
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d6, #0.5
    fadd d0, d0, d6
    fadd d1, d1, d6
    fadd d2, d2, d6
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    mov x9, x30
    bl nv_dist2
    mov x30, x9
    scvtf d1, w0
    fadd d1, d1, d10
    fmov d2, #1.0
    fadd d1, d1, d2
    fmul d1, d1, d1
    fcmp d0, d1
    b.pl 9f
    mov w1, w24
    mov w2, w25
    mov w3, w26
    mov x9, x30
    bl ai_athome
    eor w0, w0, #1
    ret x9
9:  mov w0, #0
    ret

; ai_athome(x20, w1 x, w2 y, w3 z) -> w0 1: Mob.isWithinHome, also without a home. Clobbers d0-d5, w4-w7
ai_athome:
    ldr w4, [x20, #AI_HOMER]
    cmn w4, #1
    b.eq 1f
    ldp w5, w6, [x20, #AI_HOME]
    ldr w7, [x20, #AI_HOME+8]
    scvtf d0, w5
    scvtf d1, w6
    scvtf d2, w7
    scvtf d3, w1
    scvtf d4, w2
    scvtf d5, w3
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    mul w4, w4, w4
    scvtf d1, w4
    fcmp d0, d1
    cset w0, mi
    ret
1:  mov w0, #1
    ret

.macro RPBEGIN gen, check
    ENTER RP_SIZE
    mov x19, x0
    ldr x20, [x0, #EN_AI]
    mov w9, #\gen
    mov w10, #\check
    stp w9, w10, [sp, #RP_GEN]
    stp w1, w2, [sp, #RP_H]
    str wzr, [sp, #RP_FLY]
    str xzr, [sp, #RP_SCORE]
    scvtf d4, w1
    movi d5, #0
    stp d5, d4, [sp, #RP_MIN]
.endm
.macro RPEND
    mov x0, sp
    bl ai_pick
    LEAVE
.endm

; _ai_rand_pos(EN*, w1 h, w2 v, f64 out[3]) -> w0 1: DefaultRandomPos.getPos
FN _ai_rand_pos
    RPBEGIN 0, RPC_ANY
    str x3, [sp, #RP_OUT]
    RPEND
; _ai_rand_land(EN*, w1 h, w2 v, f64 out[3]) -> w0 1: LandRandomPos.getPos
FN _ai_rand_land
    RPBEGIN 0, RPC_LAND
    str x3, [sp, #RP_OUT]
    RPEND
; _ai_rand_land_by(EN*, w1 h, w2 v, f64 out[3], fn(EN*, w1 x, w2 y, w3 z) -> d0) -> w0 1: the same, and fn says how
; good a block is. It keeps x19-x28
FN _ai_rand_land_by
    RPBEGIN 0, RPC_LAND
    str x3, [sp, #RP_OUT]
    str x4, [sp, #RP_SCORE]
    RPEND
; _ai_rand_away(EN*, w1 h, w2 v, const f64 from[3], f64 out[3]) -> w0 1: DefaultRandomPos.getPosAway
FN _ai_rand_away
    RPBEGIN 1, RPC_ANY
    str x4, [sp, #RP_OUT]
    ldr d0, [x3]
    ldr d1, [x3, #16]
    ldr d2, [x19, #EN_POS]
    ldr d3, [x19, #EN_POS+16]
    fsub d0, d2, d0
    fsub d1, d3, d1
    ADR x9, Lrpc
    ldr d2, [x9, #16]
    stp d0, d1, [sp, #RP_XD]
    str d2, [sp, #RP_RAD]
    RPEND
; _ai_rand_towards(EN*, w1 h, w2 v, const f64 to[3], f64 out[3], d0 max angle) -> w0 1: DefaultRandomPos.getPosTowards
FN _ai_rand_towards
    RPBEGIN 1, RPC_ANY
    str d0, [sp, #RP_RAD]
    b 1f
; _ai_rand_land_towards(EN*, w1 h, w2 v, const f64 to[3], f64 out[3]) -> w0 1: LandRandomPos.getPosTowards
FN _ai_rand_land_towards
    RPBEGIN 1, RPC_LAND
    ADR x9, Lrpc
    ldr d0, [x9]
    str d0, [sp, #RP_RAD]
1:  str x4, [sp, #RP_OUT]
    ldr d0, [x3]
    ldr d1, [x3, #16]
    ldr d2, [x19, #EN_POS]
    ldr d3, [x19, #EN_POS+16]
    fsub d0, d0, d2
    fsub d1, d1, d3
    stp d0, d1, [sp, #RP_XD]
    RPEND
; _ai_rand_land_between(EN*, w1 any, w2 v, const f64 from[3], f64 out[3], d0 least, d1 most horizontal distance) -> w0 1:
; LandRandomPos.getPosAway with a distance to keep: the spears' retreat
FN _ai_rand_land_between
    RPBEGIN 1, RPC_LAND
    stp d0, d1, [sp, #RP_MIN]
    b Laway_go
; _ai_rand_land_away(EN*, w1 h, w2 v, const f64 from[3], f64 out[3]) -> w0 1: LandRandomPos.getPosAway
FN _ai_rand_land_away
    RPBEGIN 1, RPC_LAND
Laway_go:
    str x4, [sp, #RP_OUT]
    ADR x9, Lrpc
    ldr d0, [x9]
    str d0, [sp, #RP_RAD]
    ldr d0, [x3]
    ldr d1, [x3, #16]
    ldr d2, [x19, #EN_POS]
    ldr d3, [x19, #EN_POS+16]
    fsub d8, d2, d0
    fsub d9, d3, d1
    fcmp d8, #0.0
    b.ne 1f
    fcmp d9, #0.0
    b.ne 1f
    RDOUBLE
    fmov d1, #0.5
    fsub d8, d0, d1
    RDOUBLE
    fmov d1, #0.5
    fsub d9, d0, d1
1:  stp d8, d9, [sp, #RP_XD]
    RPEND
; _ai_rand_air(EN*, w1 h, w2 v, w3 fly height, f64 out[3], d0 xd, d1 zd) -> w0 1: AirAndWaterRandomPos.getPos
FN _ai_rand_air
    RPBEGIN 1, RPC_AIR
    str w3, [sp, #RP_FLY]
    str x4, [sp, #RP_OUT]
    stp d0, d1, [sp, #RP_XD]
    ADR x9, Lrpc
    ldr d0, [x9]
    str d0, [sp, #RP_RAD]
    RPEND
; _ai_rand_air_towards(EN*, w1 h, w2 v, w3 fly height, const f64 to[3], f64 out[3], d0 max angle) -> w0 1:
; AirRandomPos.getPosTowards
FN _ai_rand_air_towards
    RPBEGIN 1, RPC_DRYAIR
    str w3, [sp, #RP_FLY]
    str d0, [sp, #RP_RAD]
    str x5, [sp, #RP_OUT]
    ldr d0, [x4]
    ldr d1, [x4, #16]
    ldr d2, [x19, #EN_POS]
    ldr d3, [x19, #EN_POS+16]
    fsub d0, d0, d2
    fsub d1, d1, d3
    stp d0, d1, [sp, #RP_XD]
    RPEND
; _ai_rand_hover(EN*, w1 h, w2 v, w3 most, w4 least, f64 out[3], d0 xd, d1 zd) -> w0 1: HoverRandomPos.getPos
FN _ai_rand_hover
    RPBEGIN 1, RPC_HOVER
    stp w3, w4, [sp, #RP_HMAX]
    str x5, [sp, #RP_OUT]
    stp d0, d1, [sp, #RP_XD]
    ADR x9, Lrpc
    ldr d0, [x9]
    str d0, [sp, #RP_RAD]
    RPEND

; ai_view(EN*) -> d0 x, d1 z: getViewVector(0), last tick's pitch and head yaw
ai_view:
    ENTER
    ADR x9, ai_f
    ldr s2, [x9]
    ldr s0, [x0, #EN_PPITCH]
    ldr s1, [x0, #EN_PHEADYAW]
    fmul s0, s0, s2
    fcvt d8, s0
    fneg s1, s1
    fmul s1, s1, s2
    fcvt d9, s1
    fmov d0, d8
    bl _jm_cos
    fmov s10, s0
    fmov d0, d9
    bl _jm_sin
    fmul s0, s0, s10
    fcvt d11, s0
    fmov d0, d9
    bl _jm_cos
    fmul s0, s0, s10
    fcvt d1, s0
    fmov d0, d11
    LEAVE

; _ai_rand_fly(EN*, f64 out[3]) -> w0 1: WaterAvoidingRandomFlyingGoal.getPosition
FN _ai_rand_fly
    ENTER
    mov x19, x0
    mov x21, x1
    bl ai_view
    fmov d8, d0
    fmov d9, d1
    mov x0, x19
    mov w1, #8
    mov w2, #7
    mov w3, #3
    mov w4, #1
    mov x5, x21
    bl _ai_rand_hover
    cbnz w0, 9f
    mov x0, x19
    mov w1, #8
    mov w2, #4
    mov w3, #-2
    mov x4, x21
    fmov d0, d8
    fmov d1, d9
    bl _ai_rand_air
9:  LEAVE

; _ai_rand_swim(EN*, w1 h, w2 v, f64 out[3]) -> w0 1: BehaviorUtils.getRandomSwimmablePos: up to ten more
; searches until the place is water
FN _ai_rand_swim
    ENTER
    mov x19, x0
    mov w21, w1
    mov w22, w2
    mov x23, x3
    mov w24, #0
1:  mov x0, x19
    mov w1, w21
    mov w2, w22
    mov x3, x23
    bl _ai_rand_pos
    cbz w0, 9f
    ldp d0, d1, [x23]
    ldr d2, [x23, #16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    mov x0, x19
    bl ai_pb
    ldrb w0, [x0, #PB_FLAGS]
    tst w0, #PBF_WATER
    b.ne 8f
    cmp w24, #10
    b.hs 8f
    add w24, w24, #1
    b 1b
8:  mov w0, #1
9:  LEAVE
; ================================================================ shared goals
; Functions get x0 EN*, x1 AI*, x2 state, x3 params. All pointers of a goal are set, so a goal that wraps
; one of these can call every one of them.
.set ENT_DEFS_ONLY, 1
.include "../entity.s"                  ; E_WATERH, how deep it stands in water

gl_ret:
    ret
gl_yes:
    mov w0, #1
    ret

.macro GBEGIN locals=0
    ENTER \locals
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
.endm
; w0 = Goal.reducedTickDelay(\r)
.macro REDUCED r
    add \r, \r, #1
    asr \r, \r, #1
.endm

; while it follows a path
gl_moving:
    mov x0, x1
    stp x29, x30, [sp, #-16]!
    bl ai_navdone
    eor w0, w0, #1
    ldp x29, x30, [sp], #16
    ret

; gl_go(x19, x21 f64[3], x22 GP_SPEED)
gl_go:
    mov x0, x19
    ldp d0, d1, [x21]
    ldr d2, [x21, #16]
    ldr d3, [x22, #GP_SPEED]
    b _nav_move_to

; start of a goal that walks to the f64[3] at the start of its state
gl_walk:
    ldp d0, d1, [x2]
    ldr d2, [x2, #16]
    ldr d3, [x3, #GP_SPEED]
    b _nav_move_to

; gl_aggr(x19, w1 0 or 1): Mob.setAggressive
gl_aggr:
    ldr w0, [x19, #EN_FLAGS]
    bfi w0, w1, #10, #1                 ; EF2_AGGRESSIVE
    str w0, [x19, #EN_FLAGS]
    ret

; gl_swing(x0 EN*): LivingEntity.swing: only from rest or past the middle of the last one
gl_swing:
    ldr w1, [x0, #EN_SWING]
    cbz w1, 1f
    cmp w1, #4
    b.lt 2f
1:  mov w1, #1
    str w1, [x0, #EN_SWING]
2:  ret

; gl_strike(x0 EN*, x1 who) -> w0 1: Mob.doHurtTarget: SP_HURT, else its attack damage as mob_attack.
; The player has no health record here: a species that fights the player needs SP_HURT
gl_strike:
    ldr x2, [x0, #EN_AI]
    ldr x2, [x2, #AI_SPEC]
    ldr x2, [x2, #SP_HURT]
    cbz x2, 1f
    br x2
1:  cmp x1, #1
    b.ls 9f
    ldr w3, [x0, #EN_TYPE]
    ADR x4, ai_g
    ldr x5, [x4, #AG_ET]
    add x5, x5, x3, lsl #6
    ldr s0, [x5, #ET_ATTACK]
    mov x2, x0
    mov x0, x1
    ldr w1, [x4, #AG_MOBATTACK]
    b _ent_hurt
9:  mov w0, #0
    ret

.include "attrweak.inc"
; ---------------------------------------------------------------- _gl_float
GOALDEF _gl_float, GF_JUMP | GF_EVERY, Lfl_use, Lfl_use, gl_ret, gl_ret, Lfl_tick
Lfl_use:
    ldr w2, [x0, #EN_FLAGS]
    tst w2, #EF2_INLAVA
    b.ne 1f
    ldr s0, [x1, #AI_EYE]               ; getFluidJumpThreshold
    adrp x3, Lflc@PAGE
    add x3, x3, Lflc@PAGEOFF
    ldr d1, [x3]
    fcvt d0, s0
    movi d2, #0
    fcmp d0, d1
    fcsel d1, d2, d1, mi
    ldr d0, [x0, #E_WATERH]
    fcmp d0, d1
    cset w0, gt
    ret
1:  mov w0, #1
    ret
Lfl_tick:
    GBEGIN
    RFLOAT
    adrp x3, Lflc@PAGE
    add x3, x3, Lflc@PAGEOFF
    ldr s1, [x3, #8]
    fcmp s0, s1
    b.pl 9f
    mov x0, x19
    bl _ai_jump
9:  LEAVE
.section __TEXT,__const
.p2align 3
Lflc:   .double 0.4
        .float 0.8, 0.02, 0.05, 0.3
        .double 0.4, 0.2, 1.0e-7
        .double 0.010000000000000002
.set K_08, 8
.set K_002, 12
.set K_005, 16
.set K_03, 20
.set K_D04, 24
.set K_D02, 32
.set K_1E7, 40
.set K_MOVED, 48
.text
.macro KF s, at
    adrp x9, Lflc@PAGE
    add x9, x9, Lflc@PAGEOFF
    ldr \s, [x9, #\at]
.endm

; ---------------------------------------------------------------- _gl_panic
; State: f64[3] where to
GOALDEF _gl_panic, GF_MOVE, Lpa_use, gl_moving, Lpa_start, Lpa_stop, gl_ret
Lpa_use:
    GBEGIN 16
    ldr w1, [x20, #AI_LASTDMG]          ; should_panic
    tbnz w1, #31, 8f
    ldr w0, [x19, #EN_AGE]
    ldr w2, [x20, #AI_LASTDMGAGE]
    sub w0, w0, w2
    cmp w0, #40
    b.gt 8f
    ldr w0, [x22, #GPN_TAG]
    ADR x2, ai_g
    ldr w2, [x2, #AG_PANIC]
    subs w0, w0, #1
    csel w0, w2, w0, lo
    bl _tag_has
    cbz w0, 9f
    ldr w0, [x22, #GPN_WATER]
    cbnz w0, 1f
    ldr w1, [x19, #EN_FIRE]
    cmp w1, #0
    b.le 2f
    mov w0, #5
1:  mov x1, sp
    bl ai_water
    cbz w0, 2f
    ldp w0, w1, [sp]
    ldr w2, [sp, #8]
    scvtf d0, w0
    scvtf d1, w1
    scvtf d2, w2
    stp d0, d1, [x21]
    str d2, [x21, #16]
    mov w0, #1
    b 9f
2:  mov x0, x19
    mov w1, #5
    mov w2, #4
    mov x3, x21
    bl _ai_rand_pos
    b 9f
8:  mov w0, #0
9:  LEAVE
Lpa_start:
    ldr w4, [x1, #AI_FLAGS]
    orr w4, w4, #AIF_PANIC
    str w4, [x1, #AI_FLAGS]
    b gl_walk
Lpa_stop:
    ldr w4, [x1, #AI_FLAGS]
    and w4, w4, #~AIF_PANIC
    str w4, [x1, #AI_FLAGS]
    ret

; ai_water(x19, w0 range, i32 out[3]) -> w0 1: PanicGoal.lookForWater: by Manhattan distance, then x, y, +z
; before -z, one block up and down. Nothing while it stands in a block
ai_water:
    ENTER
    mov w20, w0
    mov x21, x1
    mov x0, x19
    bl ai_feet
    mov w22, w1
    mov w23, w2
    mov w24, w3
    bl ai_pb
    ldr s0, [x0, #PB_TOP]
    fcmp s0, #0.0
    b.ne 8f
    mov w25, #0                         ; distance
1:  neg w26, w20                        ; dx
2:  mov w27, #-1                        ; dy
3:  cmp w26, #0
    cneg w0, w26, mi
    sub w28, w25, w0
    cmp w27, #0
    cneg w0, w27, mi
    subs w28, w28, w0                   ; |dz|
    b.mi 6f
    cmp w28, w20
    b.gt 6f
    add w3, w24, w28
    bl 7f
    cbnz w0, 5f
    cbz w28, 6f
    neg w28, w28
    add w3, w24, w28
    bl 7f
    cbnz w0, 5f
6:  add w27, w27, #1
    cmp w27, #1
    b.le 3b
    add w26, w26, #1
    cmp w26, w20
    b.le 2b
    add w25, w25, #1
    lsl w0, w20, #1
    add w0, w0, #1
    cmp w25, w0
    b.le 1b
8:  mov w0, #0
    b 9f
5:  add w0, w22, w26
    add w1, w23, w27
    add w2, w24, w28
    stp w0, w1, [x21]
    str w2, [x21, #8]
    mov w0, #1
9:  LEAVE
7:  stp x29, x30, [sp, #-16]!           ; w3 z -> w0 != 0: water
    mov x0, x19
    add w1, w22, w26
    add w2, w23, w27
    bl ai_pb
    ldrb w0, [x0, #PB_FLAGS]
    and w0, w0, #PBF_FWATER
    ldp x29, x30, [sp], #16
    ret

; ---------------------------------------------------------------- _gl_stroll
; State: f64[3] where to, u32 forced
GOALDEF _gl_stroll, GF_MOVE, Lst_use, Lst_cont, gl_walk, Lst_stop, gl_ret
Lst_use:
    GBEGIN
    ldr w0, [x20, #AI_FLAGS]
    tst w0, #AIF_MOBRIDER
    b.ne 8f
    ldr x9, [x22, #GST_GATE]
    cbz x9, 1f
    mov x0, x19
    blr x9
    cbz w0, 9f
1:  ldr w23, [x22, #GST_FLAGS]
    ldr w0, [x21, #24]
    cbnz w0, 2f
    tst w23, #GSTF_NOIDLE
    b.ne 11f
    ldr w0, [x19, #EN_NOACTION]
    cmp w0, #100
    b.ge 8f
11: ldr w1, [x22, #GST_INTERVAL]
    mov w2, #120
    cmp w1, #0
    csel w1, w2, w1, eq
    REDUCED w1
    add x0, x19, #EN_RNG
    bl _lr_bound
    cbnz w0, 8f
2:  ldr x9, [x22, #GST_POSFN]
    mov x0, x19
    mov x1, x21
    cbz x9, 3f
    blr x9
    b 7f
3:  tst w23, #GSTF_FLY
    b.eq 4f
    bl _ai_rand_fly
    b 7f
4:  mov w1, #10
    mov w2, #7
    mov x3, x21
    tst w23, #GSTF_SWIM
    b.eq 5f
    bl _ai_rand_swim
    b 7f
5:  tst w23, #GSTF_DRY
    b.eq 61f
    ldr w0, [x19, #EN_FLAGS]
    tst w0, #EF2_INWATER
    b.eq 6f
    mov x0, x19
    mov w1, #15
    bl _ai_rand_land
    cbnz w0, 7f
    b 60f
6:  RFLOAT
    ldr s1, [x22, #GST_PROB]
    fcmp s0, s1
    b.mi 60f
    mov x0, x19
    mov w1, #10
    mov w2, #7
    mov x3, x21
    bl _ai_rand_land
    b 7f
60: mov w1, #10
    mov w2, #7
    mov x3, x21
61: mov x0, x19
    bl _ai_rand_pos
7:  cbz w0, 9f
    str wzr, [x21, #24]
    b 9f
8:  mov w0, #0
9:  LEAVE
Lst_cont:
    ldr w0, [x1, #AI_FLAGS]
    tst w0, #AIF_MOBRIDER
    b.eq gl_moving
    mov w0, #0
    ret
Lst_stop:
    b _nav_stop

; _ai_stroll_now(EN*): RandomStrollGoal.trigger: its next look for a place skips the draw
FN _ai_stroll_now
    ldr x1, [x0, #EN_AI]
    cbz x1, 9f
    ldr w2, [x1, #AI_NGOALS]
    add x1, x1, #AI_GOALS
    ADR x3, Lst_use
    mov w5, #1
1:  cbz w2, 9f
    sub w2, w2, #1
    ldr x4, [x1, #GS_GOAL]
    ldr x4, [x4, #GL_USE]
    cmp x4, x3
    b.ne 2f
    str w5, [x1, #GS_STATE + 24]
2:  add x1, x1, #GS_SIZE
    b 1b
9:  ret

; ---------------------------------------------------------------- _gl_look_player, _gl_interact
; State: WH whom, i32 ticks left at 16
GOALDEF _gl_look_player, GF_LOOK, Llp_use, Llp_cont, Llp_start, Llp_stop, Llp_tick
GOALDEF _gl_interact, GF_LOOK | GF_MOVE, Llp_use, Llp_cont, Llp_start, Llp_stop, Llp_tick
Llp_use:
    GBEGIN NC_SIZE
    RFLOAT
    ldr s1, [x22, #GLP_PROB]
    fcmp s1, #0.0
    b.ne 1f
    KF s1, K_002
1:  fcmp s0, s1
    b.pl 8f
    stp xzr, xzr, [x21]
    ldr s0, [x22, #GLP_RANGE]
    fcvt d8, s0
    ldr w0, [x22, #GLP_FLAGS]
    tst w0, #2
    b.ne 3f
    ADR x1, _ai_player                  ; not one that rides it
    ldr w1, [x1, #PV_VEHICLE]
    cbz w1, 2f
    ldr w0, [x19, #EN_ID]
    cmp w0, w1
    b.eq 8f
2:  mov x0, x19
    fmov d0, d8
    bl ai_inrange
    cbz w0, 9f
    mov x1, #1
    b 5f
3:  ; the mob nearest to its eyes, in its box grown by (range, 3, range)
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldp s3, s4, [x19, #EN_WIDTH]
    fmov s5, #0.5
    fmul s3, s3, s5
    fcvt d3, s3
    fcvt d4, s4
    fadd d3, d3, d8
    fmov d5, #3.0
    fsub d6, d0, d3
    fsub d7, d1, d5
    fsub d16, d2, d3
    fadd d17, d0, d3
    fadd d18, d1, d4
    fadd d18, d18, d5
    fadd d19, d2, d3
    stp d6, d7, [sp, #NC_BOX]
    stp d16, d17, [sp, #NC_BOX+16]
    stp d18, d19, [sp, #NC_BOX+32]
    fmov d0, #2.0
    fmaxnm d0, d8, d0
    fmul d0, d0, d0
    str d0, [sp, #NC_RANGE]
    mov x0, x19
    bl ai_eye
    mov x0, x19
    add x1, sp, #NC_BOX
    ldr x2, [x22, #GLP_TYPES]
    ADR x3, ai_seen_near
    mov x4, sp
    mov w5, #0
    bl ai_scan
    mov x1, x0
    cbz x0, 9f
5:  mov x0, x21
    bl _ai_remember
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE
; pred: within the squared NC_RANGE of its feet and in sight
ai_seen_near:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    ldr d6, [x2, #NC_RANGE]
    add x1, x1, #EN_POS
    bl ai_dist2
    fcmp d0, d6
    b.gt 8f
    ldp x0, x1, [sp, #16]
    bl _ai_sees
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #32
    ret
; x19, x21 state, TI at x23 -> w0 1 when the one it looks at is there and alive
llp_who:
    stp x29, x30, [sp, #-16]!
    mov x0, x21
    bl _ai_who
    cbz x0, 9f
    mov x1, x23
    bl _ai_info
    cbz w0, 9f
    ldr w0, [x23, #TI_FLAGS]
    and w0, w0, #TIF_ALIVE
9:  ldp x29, x30, [sp], #16
    ret
Llp_cont:
    GBEGIN TI_SIZE
    mov x23, sp
    bl llp_who
    cbz w0, 9f
    mov x0, x19
    mov x1, sp
    bl ai_dist2
    ldr s1, [x22, #GLP_RANGE]
    fmul s1, s1, s1
    fcvt d1, s1
    fcmp d0, d1
    mov w0, #0
    b.gt 9f
    ldr w0, [x21, #16]
    cmp w0, #0
    cset w0, gt
9:  LEAVE
Llp_start:
    GBEGIN
    RBOUND 40
    add w0, w0, #40
    REDUCED w0
    str w0, [x21, #16]
    LEAVE
Llp_stop:
    stp xzr, xzr, [x2]
    ret
Llp_tick:
    GBEGIN TI_SIZE
    mov x23, sp
    bl llp_who
    cbz w0, 9f
    ldr d3, [sp, #TI_EYEY]
    ldr w0, [x22, #GLP_FLAGS]
    tbz w0, #0, 1f
    mov x0, x19
    bl ai_eye
    fmov d3, d1
1:  mov x0, x19
    ldr d0, [sp, #TI_POS]
    fmov d1, d3
    ldr d2, [sp, #TI_POS+16]
    bl _ai_look_at
    ldr w0, [x21, #16]
    sub w0, w0, #1
    str w0, [x21, #16]
9:  LEAVE

; ---------------------------------------------------------------- _gl_look_around
; State: f64 x, z relative; i32 ticks left at 16
GOALDEF _gl_look_around, GF_MOVE | GF_LOOK | GF_EVERY, Lla_use, Lla_cont, Lla_start, gl_ret, Lla_tick
Lla_use:
    GBEGIN
    RFLOAT
    KF s1, K_002
    fcmp s0, s1
    cset w0, mi
    LEAVE
Lla_cont:
    ldr w0, [x2, #16]
    cmp w0, #0
    cset w0, ge
    ret
Lla_start:
    GBEGIN
    RDOUBLE
    MOV64 x1, 0x401921fb54442d18        ; 2 pi
    fmov d1, x1
    fmul d8, d1, d0
    fmov d0, d8
    bl ai_cos
    str d0, [x21]
    fmov d0, d8
    bl ai_sin
    str d0, [x21, #8]
    RBOUND 20
    add w0, w0, #20
    str w0, [x21, #16]
    LEAVE
Lla_tick:
    GBEGIN
    ldr w0, [x21, #16]
    sub w0, w0, #1
    str w0, [x21, #16]
    mov x0, x19
    bl ai_eye
    ldp d3, d4, [x21]
    fadd d0, d0, d3
    fadd d2, d2, d4
    bl _ai_look_at
    LEAVE

; ---------------------------------------------------------------- _gl_melee
.set ML_PATH, 0         ; f64[3] where the target was when the path was made
.set ML_RECALC, 24      ; i32
.set ML_UNTIL, 28       ; i32
.set ML_CHECK, 32       ; i64 game time of the last canUse
.set ML_RAISE, 40       ; i32
GOALDEF _gl_melee, GF_MOVE | GF_LOOK | GF_EVERY, Lml_use, Lml_cont, Lml_start, Lml_stop, Lml_tick
Lml_use:
    GBEGIN TI_SIZE
    ldr x0, [x19, #EN_LEVEL]
    ldr x0, [x0, #LVL_TIME]
    ldr x1, [x21, #ML_CHECK]
    sub x1, x0, x1
    cmp x1, #20
    b.lt 8f
    str x0, [x21, #ML_CHECK]
    mov x0, x19
    mov x1, sp
    bl ai_tgt
    cbz x0, 8f
    ldr w0, [sp, #TI_FLAGS]
    tbz w0, #0, 8f
    ldp d0, d1, [sp, #TI_POS]
    ldr d2, [sp, #TI_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    mov w4, #0
    mov x0, x19
    bl _nav_create
    cbnz x0, 7f
    mov w1, #AI_PEND                    ; start takes no path then
    str wzr, [x20, x1]
    mov x0, x19
    mov x1, sp
    bl ai_reaches
    b 9f
7:  mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE
Lml_cont:
    GBEGIN TI_SIZE
    mov x1, sp
    bl ai_tgt
    cbz x0, 9f
    ldr w1, [sp, #TI_FLAGS]
    mov w0, #0
    tbz w1, #0, 9f
    ldr w2, [x22, #GML_FLAGS]
    tst w2, #GMLF_FOLLOW
    b.ne 1f
    mov x0, x20
    bl ai_navdone
    eor w0, w0, #1
    b 9f
1:  tbz w1, #1, 2f
    tst w1, #(TIF_CREATIVE | TIF_SPECTATOR | TIF_HIDDEN)
    b.ne 9f
2:  ldp d0, d1, [sp, #TI_POS]
    ldr d2, [sp, #TI_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    bl ai_athome
9:  LEAVE
Lml_start:
    GBEGIN
    mov w1, #AI_PEND
    add x1, x20, x1
    ldr w2, [x1, #PH_HAS]
    cmp w2, #0
    csel x1, x1, xzr, ne
    ldr d0, [x22, #GP_SPEED]
    bl _nav_start
    mov w1, #1
    bl gl_aggr
    str xzr, [x21, #ML_RECALC]
    str wzr, [x21, #ML_RAISE]
    LEAVE
Lml_stop:
    GBEGIN TI_SIZE
    mov x1, sp
    bl ai_tgt
    cbz x0, 1f
    ldr w1, [sp, #TI_FLAGS]
    tbz w1, #1, 1f
    mov w2, #(TIF_CREATIVE | TIF_HIDDEN)
    tst w1, w2
    b.eq 1f
    mov x0, x19
    mov x1, #0
    bl _ai_set_target
1:  mov w1, #0
    bl gl_aggr
    mov x0, x19
    bl _nav_stop
    LEAVE
Lml_tick:
    GBEGIN TI_SIZE
    mov x1, sp
    bl ai_tgt
    cbz x0, 99f
    mov x23, x0
    ldr w24, [x22, #GML_FLAGS]
    mov x0, x19
    ldr d0, [sp, #TI_POS]
    ldr d1, [sp, #TI_EYEY]
    ldr d2, [sp, #TI_POS+16]
    fmov s3, #30.0
    fmov s4, #30.0
    bl _ai_look_speed
    ldr w25, [x21, #ML_RECALC]
    subs w25, w25, #1
    csel w25, w25, wzr, gt
    str w25, [x21, #ML_RECALC]
    tst w24, #GMLF_FOLLOW
    b.ne 1f
    mov x0, x19
    mov x1, x23
    bl _ai_sees
    cbz w0, 5f
1:  cbnz w25, 5f
    ldp d3, d4, [x21, #ML_PATH]
    ldr d5, [x21, #ML_PATH+16]
    ldp d0, d1, [sp, #TI_POS]
    ldr d2, [sp, #TI_POS+16]
    fcmp d3, #0.0
    b.ne 2f
    fcmp d4, #0.0
    b.ne 2f
    fcmp d5, #0.0
    b.eq 3f
2:  bl nv_dist2
    fmov d1, #1.0
    fcmp d0, d1
    b.ge 3f
    RFLOAT
    KF s1, K_005
    fcmp s0, s1
    b.pl 5f
3:  ldp d0, d1, [sp, #TI_POS]
    ldr d2, [sp, #TI_POS+16]
    stp d0, d1, [x21, #ML_PATH]
    str d2, [x21, #ML_PATH+16]
    RBOUND 7
    add w25, w0, #4
    mov x0, x19
    mov x1, sp
    bl ai_dist2
    mov w0, #1024
    scvtf d1, w0
    mov w0, #256
    scvtf d2, w0
    fcmp d0, d1
    b.gt 31f
    fcmp d0, d2
    b.le 32f
    add w25, w25, #5
    b 32f
31: add w25, w25, #10
32: mov x0, x19
    mov x1, x23
    mov w2, #0
    ldr d0, [x22, #GP_SPEED]
    bl _nav_move_who
    cbnz w0, 4f
    add w25, w25, #15
4:  str w25, [x21, #ML_RECALC]
5:  ldr w25, [x21, #ML_UNTIL]
    subs w25, w25, #1
    csel w25, w25, wzr, gt
    str w25, [x21, #ML_UNTIL]
    ldr x9, [x22, #GML_STRIKE]
    cbz x9, 6f
    mov x0, x19
    mov x1, x23
    mov x2, sp
    add x3, x21, #ML_UNTIL
    blr x9
    b 7f
6:  cbnz w25, 7f                        ; checkAndPerformAttack
    mov x0, x19
    mov x1, sp
    bl ai_reaches
    cbz w0, 7f
    mov x0, x19
    mov x1, x23
    bl _ai_sees
    cbz w0, 7f
    ldp w0, w1, [x22, #GML_INTERVAL]
    ldr w2, [x19, #EN_FLAGS]
    cmp w1, #0
    csel w1, w0, w1, eq
    tst w2, #EF2_BABY
    csel w0, w1, w0, ne
    mov w1, #20
    cmp w0, #0
    csel w0, w1, w0, eq
    str w0, [x21, #ML_UNTIL]
    tst w24, #GMLF_NOSWING
    b.ne 61f
    mov x0, x19
    bl gl_swing
61: mov x0, x19
    mov x1, x23
    bl gl_strike
7:  tst w24, #GMLF_ZOMBIE
    b.eq 99f
    ldr w0, [x21, #ML_RAISE]
    add w0, w0, #1
    str w0, [x21, #ML_RAISE]
    ldr w2, [x21, #ML_UNTIL]
    cmp w0, #5
    ccmp w2, #10, #8, ge                ; else "less" is made false below
    cset w1, lt
    cmp w0, #5
    csel w1, w1, wzr, ge
    bl gl_aggr
99: LEAVE

; ---------------------------------------------------------------- _gl_leap
; State: f64[3] the target's place
GOALDEF _gl_leap, GF_JUMP | GF_MOVE, Lle_use, Lle_cont, Lle_start, gl_ret, gl_ret
Lle_use:
    GBEGIN TI_SIZE
    mov x1, sp
    bl ai_tgt
    cbz x0, 9f
    mov x0, x19
    mov x1, sp
    bl ai_dist2
    mov w0, #0
    fmov d1, #4.0
    fcmp d0, d1
    b.lt 9f
    fmov d1, #16.0
    fcmp d0, d1
    b.hi 9f
    ldr w1, [x19, #EN_FLAGS]
    tst w1, #EF2_GROUND
    b.eq 9f
    ldp d0, d1, [sp, #TI_POS]
    ldr d2, [sp, #TI_POS+16]
    stp d0, d1, [x21]
    str d2, [x21, #16]
    RBOUND 3
    cmp w0, #0
    cset w0, eq
9:  LEAVE
Lle_cont:
    ldr w0, [x0, #EN_FLAGS]
    tst w0, #EF2_GROUND
    cset w0, eq
    ret
Lle_start:
    ldr d0, [x2]
    ldr d2, [x2, #16]
    ldr d3, [x0, #EN_POS]
    ldr d5, [x0, #EN_POS+16]
    fsub d0, d0, d3
    fsub d2, d2, d5
    fmul d3, d0, d0
    fmul d5, d2, d2
    fadd d3, d3, d5
    KF d4, K_1E7
    fcmp d3, d4
    b.le 1f
    fsqrt d3, d3
    fdiv d0, d0, d3
    fdiv d2, d2, d3
    ldp d3, d4, [x9, #K_D04]            ; 0.4, 0.2
    fmul d0, d0, d3
    fmul d2, d2, d3
    ldr d5, [x0, #EN_VEL]
    ldr d6, [x0, #EN_VEL+16]
    fmul d5, d5, d4
    fmul d6, d6, d4
    fadd d0, d0, d5
    fadd d2, d2, d6
1:  ldr s1, [x3, #GLE_YD]
    fcvt d1, s1
    stp d0, d1, [x0, #EN_VEL]
    str d2, [x0, #EN_VEL+16]
    ret

; ---------------------------------------------------------------- targets
; gl_keep(x19, x20, x23 i32 *unseen, w24 unseen memory, w25 must see, d8 scale of the follow range) -> w0:
; TargetGoal.canContinueToUse. Teams and allies are not known here
gl_keep:
    ENTER TI_SIZE
    mov x0, x19
    mov x1, sp
    bl ai_tgt
    cbz x0, 9f
    mov x21, x0
    ldr w0, [sp, #TI_FLAGS]
    tbz w0, #0, 8f
    tst w0, #TIF_HIDDEN
    b.ne 8f
    tst w0, #TIF_CREATIVE
    b.ne 8f
    mov x0, x19
    mov x1, x21
    bl ai_spares
    cbnz w0, 8f
    mov x0, x19
    mov x1, sp
    bl ai_dist2
    ldr d1, [x20, #AI_FOLLOW]
    fmul d1, d1, d8
    fmul d1, d1, d1
    fcmp d0, d1
    b.gt 8f
    cbz w25, 7f
    mov x0, x19
    mov x1, x21
    bl _ai_sees
    cbz w0, 1f
    str wzr, [x23]
    b 7f
1:  ldr w0, [x23]
    add w0, w0, #1
    str w0, [x23]
    REDUCED w24
    cmp w0, w24
    b.gt 8f
7:  mov x0, x19
    mov x1, x21
    bl _ai_set_target
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE

gl_notarget:
    mov x1, #0
    b _ai_set_target

; _gl_nearest. State: WH found, i32 unseen at 16
GOALDEF _gl_nearest, GF_TARGET, Lnt_use, Lnt_cont, Lnt_start, gl_notarget, gl_ret
.macro NTSCALE d
    ldr \d, [x22, #GNT_SCALE]
    fmov d1, #1.0
    fcmp \d, #0.0
    fcsel \d, d1, \d, eq
.endm
Lnt_use:
    GBEGIN TI_SIZE
    ldr x9, [x22, #GNT_GATE]
    cbz x9, 1f
    mov x0, x19
    blr x9
    cbz w0, 9f
1:  ldp w23, w1, [x22, #GNT_FLAGS]
    mov w0, #10
    cmp w1, #0
    csel w1, w0, w1, eq
    b.lt 2f
    REDUCED w1
    add x0, x19, #EN_RNG
    bl _lr_bound
    cbnz w0, 8f
2:  stp xzr, xzr, [x21]
    ldr x24, [x22, #GNT_WHEN]
    tst w23, #GNTF_MOBS
    b.eq 3f
    cbz x24, 3f
    mov x0, x19
    blr x24
    cbz w0, 9f
    mov x24, #0
3:  NTSCALE d8
    ldr d0, [x20, #AI_FOLLOW]
    fmul d8, d0, d8
    mov x25, #0
    tst w23, #GNTF_MOBS
    b.eq 4f
    mov x0, x19
    fmov d0, d8
    ldp x1, x2, [x22, #GNT_TYPES]
    ldr d1, [x22, #GNT_BEYOND]
    bl ai_hunt
    mov x25, x0
4:  tst w23, #GNTF_PLAYER
    b.eq 7f
    cbz x25, 5f
    ; the player only when nearer to its eyes
    mov x0, #1
    mov x1, sp
    bl _ai_info
    cbz w0, 7f
    mov x0, x19
    bl ai_eye
    ldp d3, d4, [sp, #TI_POS]
    ldr d5, [sp, #TI_POS+16]
    bl nv_dist2
    fmov d9, d0
    mov x0, x19
    bl ai_eye
    ldp d3, d4, [x25, #EN_POS]
    ldr d5, [x25, #EN_POS+16]
    bl nv_dist2
    fcmp d9, d0
    b.pl 7f
5:  ldr d9, [x22, #GNT_BEYOND]
    fcmp d9, #0.0
    b.eq 6f
    ADR x1, _ai_player
    add x1, x1, #PV_POS
    mov x0, x19
    bl ai_dist2
    fcmp d0, d9
    b.le 7f
6:  mov x0, x19
    fmov d0, d8
    mov x1, x24
    bl _ai_nearest_player
    cmp x0, #0
    csel x25, x0, x25, ne
7:  cbz x25, 8f
    mov x0, x21
    mov x1, x25
    bl _ai_remember
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE
Lnt_cont:
    GBEGIN
    NTSCALE d8
    add x23, x21, #16
    ldr w24, [x22, #GNT_MEMORY]
    mov w0, #60
    cmp w24, #0
    csel w24, w0, w24, eq
    ldr w25, [x22, #GNT_FLAGS]
    and w25, w25, #GNTF_SEE
    bl gl_keep
    LEAVE
Lnt_start:
    GBEGIN
    mov x0, x21
    bl _ai_who
    mov x1, x0
    mov x0, x19
    bl _ai_set_target
    str wzr, [x21, #16]
    LEAVE

; _gl_hurt_by. State: i32 AI_HURTBYAGE it has answered, i32 unseen
GOALDEF _gl_hurt_by, GF_TARGET, Lhb_use, Lhb_cont, Lhb_start, gl_notarget, gl_ret
Lhb_use:
    GBEGIN TI_SIZE
    add x0, x20, #AI_HURTBY
    bl _ai_who
    cbz x0, 9f
    mov x23, x0
    ldr w0, [x20, #AI_HURTBYAGE]
    ldr w1, [x21]
    cmp w0, w1
    b.eq 8f
    cmp x23, #1
    b.ne 1f
    ADR x0, _ai_world
    ldr w0, [x0, #AW_FLAGS]
    tst w0, #AWF_UNIANGER
    b.ne 8f
    b 2f
1:  ldr x0, [x22, #GHB_IGNORE]
    cbz x0, 2f
    ldr w1, [x23, #EN_TYPE]
    bl ai_intl
    cbnz w0, 8f
2:  mov x0, x19
    mov x1, x23
    bl ai_here
    cbz w0, 9f
    mov x0, x23
    mov x1, sp
    bl _ai_info
    cbz w0, 9f
    ldr w0, [sp, #TI_FLAGS]
    tbz w0, #0, 8f
    tst w0, #TIF_HIDDEN
    b.ne 8f
    tst w0, #TIF_CREATIVE
    b.ne 8f
    mov x0, x19
    mov x1, x23
    bl ai_spares
    cbnz w0, 8f
    ldp d0, d1, [sp, #TI_POS]
    ldr d2, [sp, #TI_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    bl ai_athome
    b 9f
8:  mov w0, #0
9:  LEAVE
Lhb_cont:
    GBEGIN
    fmov d8, #1.0
    add x23, x21, #4
    mov w24, #300
    mov w25, #1
    bl gl_keep
    LEAVE
Lhb_start:
    GBEGIN SCAN_CAP*8 + 48
    add x0, x20, #AI_HURTBY
    bl _ai_who
    mov x23, x0
    mov x1, x0
    mov x0, x19
    bl _ai_set_target
    ldr w0, [x20, #AI_HURTBYAGE]
    stp w0, wzr, [x21]
    ldr w0, [x22, #GHB_FLAGS]
    tbz w0, #0, 9f
    cbz x23, 9f
    ; alertOthers: its kind around it that has no target yet
    ldr x0, [x22, #GHB_EXCEPT]
    cbz x0, 1f
    ldr w1, [x19, #EN_TYPE]
    bl ai_intl
    cbnz w0, 9f
1:  ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldr d8, [x20, #AI_FOLLOW]
    fmov d3, #1.0
    fadd d8, d8, d3
    fmov d9, #11.0
    fadd d3, d8, d3                     ; by position below: the box only has to be big enough
    fmov d4, #12.0
    fsub d5, d0, d3
    fsub d6, d1, d4
    fsub d7, d2, d3
    fadd d16, d0, d3
    fadd d17, d1, d4
    fadd d18, d2, d3
    mov w0, #SCAN_CAP*8
    add x1, sp, x0
    stp d5, d6, [x1]
    stp d7, d16, [x1, #16]
    stp d17, d18, [x1, #32]
    ldr x0, [x19, #EN_LEVEL]
    mov x2, sp
    mov w3, #SCAN_CAP
    bl _ent_in_box
    mov w24, w0
    mov x25, sp
2:  cbz w24, 9f
    sub w24, w24, #1
    ldr x26, [x25], #8
    cmp x26, x19
    b.eq 2b
    cmp x26, x23
    b.eq 2b
    ldr w0, [x26, #EN_TYPE]
    ldr w1, [x19, #EN_TYPE]
    cmp w0, w1
    b.ne 2b
    ldr w1, [x26, #EN_FLAGS]
    mov w2, #(EF2_ALIVE | EF2_REMOVED)
    and w1, w1, w2
    cmp w1, #EF2_ALIVE
    b.ne 2b
    ldr x27, [x26, #EN_AI]
    cbz x27, 2b
    ldr x0, [x26, #EN_TARGET]
    cbnz x0, 2b
    ldp d0, d1, [x26, #EN_POS]
    ldr d2, [x26, #EN_POS+16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fabd d0, d0, d3
    fabd d1, d1, d4
    fabd d2, d2, d5
    fcmp d0, d8
    b.hi 2b
    fcmp d1, d9
    b.hi 2b
    fcmp d2, d8
    b.hi 2b
    ldr x9, [x22, #GHB_ALERTIF]
    cbz x9, 3f
    mov x0, x19
    mov x1, x26
    blr x9
    cbz w0, 2b
3:  ; a pet only calls pets of the same owner, and none tamed by the player who hit it
    ldr w0, [x20, #AI_FLAGS]
    ldr w1, [x27, #AI_FLAGS]
    mov w4, #AIF_TAME
    ldr w2, [x19, #EN_OWNER]
    ldr w3, [x26, #EN_OWNER]
    tst w0, w4
    csinv w2, w2, wzr, ne               ; wild: nobody's
    tst w1, w4
    csinv w3, w3, wzr, ne
    cmp w2, w3
    b.ne 2b
    cmp x23, #1
    b.ne 4f
    tst w1, w4
    b.eq 4f
    ADR x5, _ai_player
    ldr w5, [x5, #PV_ID]
    cmp w3, w5
    b.eq 2b
4:  mov x0, x26
    mov x1, x23
    bl _ai_set_target
    b 2b
9:  LEAVE

; ---------------------------------------------------------------- _gl_avoid
; State: f64[3] where it was, WH who
GOALDEF _gl_avoid, GF_MOVE, Lav_use, gl_moving, gl_pend, gl_ret, Lav_tick
Lav_use:
    GBEGIN NC_SIZE + 32
    ldr x9, [x22, #GAV_WHEN]
    cbz x9, 1f
    blr x9
    cbz w0, 9f
1:  ldr s0, [x22, #GAV_DIST]
    fcvt d8, s0                         ; farthest
    ldr w0, [x22, #GAV_FLAGS]
    tbz w0, #0, 3f
    ; the player
    ADR x23, _ai_player
    ldr x9, [x22, #GAV_FILTER]
    cbz x9, 2f
    mov x0, x19
    mov x1, #1
    blr x9
    cbz w0, 9f
2:  ldr d0, [x23, #PV_POS+8]
    ldr d1, [x19, #EN_POS+8]
    fabd d0, d0, d1
    fmov d1, #3.0
    fadd d1, d8, d1
    fcmp d0, d1
    b.hi 8f
    mov x0, x19
    mov x1, #1
    fmov d0, d8
    bl _ai_can_target
    cbz w0, 9f
    mov x1, #1
    ldp d9, d10, [x23, #PV_POS]
    ldr d11, [x23, #PV_POS+16]
    b 5f
3:  str d8, [sp, #NC_RANGE]
    ldr x9, [x22, #GAV_FILTER]
    str x9, [sp, #NC_FILTER]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    stp d0, d1, [sp, #NC_PT]
    str d2, [sp, #NC_PT+16]
    fmov d3, d8
    add x0, sp, #NC_BOX
    bl ai_cube
    mov x0, x19
    add x1, sp, #NC_BOX
    ldr x2, [x22, #GAV_TYPES]
    ADR x3, ai_isfoe
    mov x4, sp
    mov w5, #0
    ldp d0, d1, [sp, #NC_PT]
    ldr d2, [sp, #NC_PT+16]
    bl ai_scan
    cbz x0, 9f
    mov x1, x0
    ldp d9, d10, [x0, #EN_POS]
    ldr d11, [x0, #EN_POS+16]
5:  add x0, x21, #24
    bl _ai_remember
    stp d9, d10, [sp, #NC_SIZE]
    str d11, [sp, #NC_SIZE+16]
    mov x0, x19
    mov w1, #16
    mov w2, #7
    add x3, sp, #NC_SIZE
    mov x4, sp
    bl _ai_rand_away
    cbz w0, 9f
    ldp d3, d4, [sp]
    ldr d5, [sp, #16]
    fmov d0, d9
    fmov d1, d10
    fmov d2, d11
    bl nv_dist2
    fmov d12, d0
    mov x0, x19
    add x1, sp, #NC_SIZE
    bl ai_dist2
    fcmp d12, d0
    b.mi 8f
    stp d9, d10, [x21]
    str d11, [x21, #16]
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    mov w4, #0
    mov x0, x19
    bl _nav_create
    cmp x0, #0
    cset w0, ne
    b 9f
8:  mov w0, #0
9:  LEAVE
; pred: one it flees from
ai_isfoe:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov x20, x1
    mov x21, x2
    bl ai_within
    b.hi 8f
    ldr x9, [x21, #NC_FILTER]
    cbz x9, 1f
    mov x0, x19
    mov x1, x20
    blr x9
    cbz w0, 9f
1:  mov x0, x19
    add x1, x20, #EN_POS
    bl ai_dist2
    ldr d1, [x21, #NC_RANGE]
    fmul d1, d1, d1
    fcmp d0, d1
    b.gt 8f
    mov x0, x19
    mov x1, x20
    bl _ai_sees
    b 9f
8:  mov w0, #0
9:  ldr x21, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
; start: takes the path that canUse found
gl_pend:
    mov w2, #AI_PEND
    add x1, x1, x2
    ldr d0, [x3, #GP_SPEED]
    b _nav_start
Lav_tick:
    GBEGIN
    mov x1, x21
    ldr w0, [x22, #GAV_FLAGS]
    tbz w0, #0, 1f
    ADR x2, _ai_player
    ldr w0, [x2, #PV_FLAGS]
    tst w0, #TIF_PRESENT
    b.eq 1f
    add x1, x2, #PV_POS
1:  mov x0, x19
    bl ai_dist2
    mov w0, #49
    scvtf d1, w0
    fcmp d0, d1
    ldp d2, d3, [x22, #GP_SPEED]
    fcsel d2, d3, d2, mi
    str d2, [x20, #AI_NSPD]
    LEAVE

; ---------------------------------------------------------------- the sun
; _gl_flee_sun. State: f64[3] where to
GOALDEF _gl_flee_sun, GF_MOVE, Lfs_use, gl_moving, gl_walk, gl_ret, gl_ret
; w0 = 1 when it wears something on its head
.macro HASHEAD en
    ldr w1, [\en, #EN_EQUIP + 5*SK_SIZE + SK_ITEM]
    ldr w2, [\en, #EN_EQUIP + 5*SK_SIZE + SK_COUNT]
    cmp w1, #0
    ccmp w2, #0, #4, ne
    cset w0, gt
.endm
.macro BRIGHTOUT
    ADR x1, _ai_world
    ldr w0, [x1, #AW_FLAGS]
    and w0, w0, #AWF_BRIGHT
.endm
Lfs_use:
    GBEGIN
    ldr x0, [x19, #EN_TARGET]
    cbnz x0, 8f
    BRIGHTOUT
    cbz w0, 9f
    ldr w0, [x19, #EN_FIRE]
    cmp w0, #0
    b.le 8f
    HASHEAD x19
    cbnz w0, 8f
    mov x0, x19
    bl ai_feet
    mov w23, w1
    mov w24, w2
    mov w25, w3
    ldr x0, [x19, #EN_LEVEL]
    bl _ai_sky
    cbz w0, 9f
    mov w26, #10                        ; getHidePos
1:  RBOUND 20
    sub w0, w0, #10
    add w27, w23, w0
    RBOUND 6
    sub w0, w0, #3
    add w28, w24, w0
    RBOUND 20
    sub w0, w0, #10
    add w0, w25, w0
    str w0, [x29, #160]
    mov w3, w0
    mov w1, w27
    mov w2, w28
    ldr x0, [x19, #EN_LEVEL]
    bl _ai_sky
    cbnz w0, 2f
    mov x0, x19
    mov w1, w27
    mov w2, w28
    ldr w3, [x29, #160]
    bl _ai_walk_value
    fcmp s0, #0.0
    b.pl 2f
    ldr w3, [x29, #160]
    scvtf d0, w27
    scvtf d1, w28
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    stp d0, d1, [x21]
    str d2, [x21, #16]
    mov w0, #1
    b 9f
2:  subs w26, w26, #1
    b.ne 1b
8:  mov w0, #0
9:  LEAVE

GOALDEF _gl_restrict_sun, 0, Lrs_use, Lrs_use, Lrs_start, Lrs_stop, gl_ret
Lrs_use:
    HASHEAD x0
    cbnz w0, 1f
    BRIGHTOUT
    ret
1:  mov w0, #0
    ret
Lrs_start:
    ldr w0, [x1, #AI_FLAGS]
    orr w0, w0, #AIF_AVOIDSUN
    str w0, [x1, #AI_FLAGS]
    ret
Lrs_stop:
    ldr w0, [x1, #AI_FLAGS]
    and w0, w0, #~AIF_AVOIDSUN
    str w0, [x1, #AI_FLAGS]
    ret

; ---------------------------------------------------------------- doors (doors.rs)
.set DR_POS, 0          ; i32[3]
.set DR_HAS, 12         ; u32
.set DR_TIME, 16        ; i32
.set DOOR_BREAK_TIME, 240

; dr_use(x19, x20, x21) -> w0 1: DoorInteractGoal.canUse: it bumped into something and a door that a hand opens
; is on its path within 1.5 blocks, or at its own head
dr_use:
    ENTER
    ldr w0, [x20, #AI_NKIND]
    cmp w0, #NAV_CLIMB
    b.ls 1f
    cmp w0, #NAV_AMPHI
    b.ne 8f
1:  ldr w0, [x19, #EN_FLAGS]
    tst w0, #EF2_HCOLLIDE
    b.eq 8f
    mov x0, x20
    bl ai_navdone
    cbnz w0, 8f
    mov w22, #AI_PATH
    add x22, x20, x22
    ldp w0, w1, [x22, #PH_LEN]
    add w1, w1, #2
    cmp w1, w0
    csel w23, w1, w0, lo                ; nodes to look at
    add x22, x22, #PH_NODES
2:  cbz w23, 3f
    sub w23, w23, #1
    ldp w1, w2, [x22]
    ldr w3, [x22, #8]
    add x22, x22, #16
    add w2, w2, #1
    stp w1, w2, [x21, #DR_POS]
    str w3, [x21, #DR_POS+8]
    ldr d0, [x19, #EN_POS]
    ldr d1, [x19, #EN_POS+16]
    scvtf d2, w1
    scvtf d3, w3
    fsub d0, d0, d2
    fsub d1, d1, d3
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    fmov d1, #2.25
    fcmp d0, d1
    b.hi 2b
    bl 7f
    cbz w0, 2b
    b 9f
3:  mov x0, x19
    bl ai_feet
    add w2, w2, #1
    stp w1, w2, [x21, #DR_POS]
    str w3, [x21, #DR_POS+8]
    bl 7f
    b 9f
8:  mov w0, #0
9:  LEAVE
7:  mov x24, x30
    mov x0, x19
    ldp w1, w2, [x21, #DR_POS]
    ldr w3, [x21, #DR_POS+8]
    bl ai_bb
    ubfx w0, w0, #1, #1                 ; BB_HANDDOOR
    str w0, [x21, #DR_HAS]
    ret x24

; dr_open(x19, x21) -> w0 1: DoorInteractGoal.isOpen
dr_open:
    stp x29, x30, [sp, #-32]!
    ldr w0, [x21, #DR_HAS]
    cbz w0, 9f
    mov x0, x19
    ldp w1, w2, [x21, #DR_POS]
    ldr w3, [x21, #DR_POS+8]
    bl ai_get
    str w0, [sp, #16]
    bl ai_bbst
    tst w0, #BB_DOOR
    b.ne 1f
    str wzr, [x21, #DR_HAS]
    mov w0, #0
    b 9f
1:  ldr w0, [sp, #16]
    bl ai_isopen
9:  ldp x29, x30, [sp], #32
    ret
; ai_isopen(w0 state) -> w0 1: open=true
ai_isopen:
    stp x29, x30, [sp, #-16]!
    CSTR x1, "open"
    bl _st_get_str
    cbz x0, 1f
    CSTR x1, "true"
    bl _strcmp
    cmp w0, #0
    cset w0, eq
1:  ldp x29, x30, [sp], #16
    ret

; dr_set(x19, x21, w0 0 or 1): DoorBlock.setOpen (level/interact.rs set_door_open): flags 10, the wooden sound
dr_set:
    ENTER
    mov w22, w0
    ldr w0, [x21, #DR_HAS]
    cbz w0, 9f
    mov x0, x19
    ldp w1, w2, [x21, #DR_POS]
    ldr w3, [x21, #DR_POS+8]
    bl ai_get
    mov w23, w0
    bl ai_bbst
    tst w0, #BB_DOOR
    b.eq 9f
    mov w0, w23
    bl ai_isopen
    cmp w0, w22
    b.eq 9f
    CSTR x3, "false"
    CSTR x2, "true"
    cmp w22, #0
    csel x2, x2, x3, ne
    CSTR x1, "open"
    mov w0, w23
    bl _st_with
    mov w4, w0
    ldr x0, [x19, #EN_LEVEL]
    ldp w1, w2, [x21, #DR_POS]
    ldr w3, [x21, #DR_POS+8]
    mov w5, #10
    bl _lvl_set
    ADR x24, ai_g
    add x0, x24, #AG_LR
    bl _lr_float
    adrp x9, Ldrc@PAGE
    add x9, x9, Ldrc@PAGEOFF
    ldp s1, s2, [x9]
    fmul s0, s0, s1
    fadd s4, s0, s2
    fmov s3, #1.0
    ldp w1, w2, [x24, #AG_SOPEN]
    cmp w22, #0
    csel w1, w1, w2, ne
    ldp w2, w3, [x21, #DR_POS]
    ldr w4, [x21, #DR_POS+8]
    scvtf d0, w2
    scvtf d1, w3
    scvtf d2, w4
    fmov d5, #0.5
    fadd d0, d0, d5
    fadd d1, d1, d5
    fadd d2, d2, d5
    ldr x0, [x19, #EN_LEVEL]
    bl _lvl_sound
9:  LEAVE
.section __TEXT,__const
.p2align 2
Ldrc: .float 0.1, 0.9
.text

; dr_near(x19, x21) -> w0 1: the door's middle is less than 2 blocks from its feet
dr_near:
    ldp w1, w2, [x21, #DR_POS]
    ldr w3, [x21, #DR_POS+8]
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d6, #0.5
    fadd d0, d0, d6
    fadd d1, d1, d6
    fadd d2, d2, d6
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    mov x9, x30
    bl nv_dist2
    fmov d1, #4.0
    fcmp d0, d1
    cset w0, mi
    ret x9

; _gl_open_door: AbstractIllager.RaiderOpenDoorGoal: it never goes on, so the door shuts again when it stops
GOALDEF _gl_open_door, GF_EVERY, Lod_use, Lod_cont, Lod_start, Lod_stop, gl_ret
Lod_use:
    GBEGIN
    bl dr_use
    LEAVE
Lod_cont:
    mov w0, #0
    ret
Lod_start:
    GBEGIN
    mov w0, #1
    bl dr_set
    LEAVE
Lod_stop:
    GBEGIN
    mov w0, #0
    bl dr_set
    LEAVE

; _gl_break_door: 240 ticks, then the door is gone. The cracks on the door are not shown: there is no
; interface for a mob's breaking progress
GOALDEF _gl_break_door, GF_EVERY, Lbd_use, Lbd_cont, Lbd_start, gl_ret, Lbd_tick
; x19, x22 -> w0 1: GBD_VALID, or hard
bd_valid:
    ldr x9, [x22, #GBD_VALID]
    cbz x9, 1f
    mov x0, x19
    br x9
1:  ldr x0, [x19, #EN_LEVEL]
    ldr w0, [x0, #LVL_DIFFICULTY]
    cmp w0, #3
    cset w0, eq
    ret
; x22 -> w0 max(240, GBD_TIME)
bd_time:
    ldr w0, [x22, #GBD_TIME]
    mov w1, #DOOR_BREAK_TIME
    cmp w0, w1
    csel w0, w0, w1, gt
    ret
Lbd_use:
    GBEGIN
    bl dr_use
    cbz w0, 9f
    ADR x0, _ai_world
    ldr w0, [x0, #AW_FLAGS]
    tst w0, #AWF_GRIEF
    b.eq 8f
    bl bd_valid
    cbz w0, 9f
    bl dr_open
    eor w0, w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE
Lbd_cont:
    GBEGIN
    bl bd_time
    ldr w1, [x21, #DR_TIME]
    cmp w1, w0
    b.gt 8f
    bl dr_open
    cbnz w0, 8f
    bl dr_near
    cbz w0, 9f
    bl bd_valid
    b 9f
8:  mov w0, #0
9:  LEAVE
Lbd_start:
    str wzr, [x2, #DR_TIME]
    ret
Lbd_tick:
    GBEGIN
    RBOUND 20
    cbnz w0, 1f
    mov w1, #1019
    bl 7f
    ldr w0, [x19, #EN_SWING]
    cbnz w0, 1f
    mov x0, x19
    bl gl_swing
1:  ldr w23, [x21, #DR_TIME]
    add w23, w23, #1
    str w23, [x21, #DR_TIME]
    bl bd_time
    cmp w0, w23
    b.ne 9f
    bl bd_valid
    cbz w0, 9f
    ldr x0, [x19, #EN_LEVEL]
    ldp w1, w2, [x21, #DR_POS]
    ldr w3, [x21, #DR_POS+8]
    mov w4, #0
    mov w5, #3
    bl _lvl_set
    mov w1, #1021
    bl 7f
    mov x0, x19
    ldp w1, w2, [x21, #DR_POS]
    ldr w3, [x21, #DR_POS+8]
    bl ai_get
    mov w5, w0
    mov w1, #2001
    bl 71f
9:  LEAVE
7:  mov w5, #0
71: ldr x0, [x19, #EN_LEVEL]
    ldp w2, w3, [x21, #DR_POS]
    ldr w4, [x21, #DR_POS+8]
    b _lvl_event

; ---------------------------------------------------------------- families
; _gl_follow_parent. State: WH parent, i32 recalc at 16
GOALDEF _gl_follow_parent, 0, Lfp_use, Lfp_cont, Lfp_start, Lfp_stop, Lfp_tick
Lfp_use:
    GBEGIN 48
    ldr w0, [x20, #AI_GROWTH]
    tbz w0, #31, 8f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fmov d3, #9.0
    fmov d4, #5.0
    fsub d5, d0, d3
    fsub d6, d1, d4
    fsub d7, d2, d3
    fadd d16, d0, d3
    fadd d17, d1, d4
    fadd d18, d2, d3
    stp d5, d6, [sp]
    stp d7, d16, [sp, #16]
    stp d17, d18, [sp, #32]
    mov x0, x19
    mov x1, sp
    mov x2, #0
    ADR x3, ai_isparent
    mov w5, #1
    bl ai_scan
    cbz x0, 9f
    mov x23, x0
    add x1, x0, #EN_POS
    mov x0, x19
    bl ai_dist2
    fmov d1, #9.0
    fcmp d0, d1
    b.lt 8f
    mov x0, x21
    mov x1, x23
    bl _ai_remember
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE
ai_isparent:
    ldr w2, [x0, #EN_TYPE]
    ldr w3, [x1, #EN_TYPE]
    cmp w2, w3
    b.ne 8f
    ldr w2, [x1, #EN_FLAGS]
    tst w2, #EF2_BABY
    b.ne 8f
    ldp d0, d1, [x1, #EN_POS]
    ldr d2, [x1, #EN_POS+16]
    ldp d3, d4, [x0, #EN_POS]
    ldr d5, [x0, #EN_POS+16]
    fabd d0, d0, d3
    fabd d1, d1, d4
    fabd d2, d2, d5
    fmov d3, #8.0
    fmov d4, #4.0
    fcmp d0, d3
    b.hi 8f
    fcmp d1, d4
    b.hi 8f
    fcmp d2, d3
    b.hi 8f
    mov w0, #1
    ret
8:  mov w0, #0
    ret
Lfp_cont:
    GBEGIN TI_SIZE
    ldr w0, [x20, #AI_GROWTH]
    tbz w0, #31, 8f
    mov x23, sp
    bl llp_who
    cbz w0, 9f
    mov x0, x19
    mov x1, sp
    bl ai_dist2
    fmov d1, #9.0
    fcmp d0, d1
    b.lt 8f
    mov w0, #256
    scvtf d1, w0
    fcmp d0, d1
    cset w0, ls
    b 9f
8:  mov w0, #0
9:  LEAVE
Lfp_start:
    str wzr, [x2, #16]
    ret
Lfp_stop:
    stp xzr, xzr, [x2]
    ret
Lfp_tick:
    GBEGIN
    ldr w0, [x21, #16]
    subs w0, w0, #1
    str w0, [x21, #16]
    b.gt 9f
    mov w0, #5                          ; reduced(10)
    str w0, [x21, #16]
    mov x0, x21
    bl _ai_who
    cbz x0, 9f
    mov x1, x0
    mov x0, x19
    mov w2, #1
    ldr d0, [x22, #GP_SPEED]
    bl _nav_move_who
9:  LEAVE

; _gl_breed. State: WH partner, i32 ticks together at 16
GOALDEF _gl_breed, GF_MOVE | GF_LOOK, Lbr_use, Lbr_cont, gl_ret, Lbr_stop, Lbr_tick
Lbr_use:
    GBEGIN NC_SIZE
    ldr w0, [x20, #AI_INLOVE]
    cmp w0, #0
    b.le 8f
    fmov d3, #8.0
    str d3, [sp, #NC_RANGE]
    ldr x9, [x22, #GBR_MATE]
    str x9, [sp, #NC_FILTER]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    stp d0, d1, [sp, #NC_PT]
    str d2, [sp, #NC_PT+16]
    add x0, sp, #NC_BOX
    bl ai_cube
    mov x0, x19
    add x1, sp, #NC_BOX
    mov x2, #0
    ADR x3, ai_ismate
    mov x4, sp
    mov w5, #0
    ldp d0, d1, [sp, #NC_PT]
    ldr d2, [sp, #NC_PT+16]
    bl ai_scan
    mov x1, x0
    cbz x0, 9f
    mov x0, x21
    bl _ai_remember
    mov w0, #1
    b 9f
8:  mov w0, #0
9:  LEAVE
ai_ismate:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    bl ai_within
    b.hi 8f
    bl ai_inlove
    cbz w0, 9f
    ldr w3, [x1, #EN_FLAGS]
    tst w3, #EF2_BABY
    b.ne 8f
    ldr x0, [sp, #16]
    ldr x9, [x2, #NC_FILTER]
    cbz x9, 1f
    blr x9
    cbz w0, 9f
    b 2f
1:  ldr w3, [x0, #EN_TYPE]
    ldr w4, [x1, #EN_TYPE]
    cmp w3, w4
    b.ne 8f
2:  ldp x0, x1, [sp, #16]
    add x1, x1, #EN_POS
    bl ai_dist2
    mov w0, #64
    scvtf d1, w0
    fcmp d0, d1
    cset w0, ls
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #32
    ret
; (x1 EN*) -> w0 1: in love and not panicking. Keeps x1, x2
ai_inlove:
    ldr x3, [x1, #EN_AI]
    mov w0, #0
    cbz x3, 9f
    ldr w4, [x3, #AI_INLOVE]
    ldr w5, [x3, #AI_FLAGS]
    tst w5, #AIF_PANIC
    ccmp w4, #0, #4, eq
    cset w0, gt
9:  ret
Lbr_cont:
    GBEGIN TI_SIZE
    mov x23, sp
    bl llp_who
    cbz w0, 9f
    ldr x1, [sp, #TI_WHO]
    bl ai_inlove
    ldr w1, [x21, #16]
    cmp w1, #60
    csel w0, w0, wzr, lt
9:  LEAVE
Lbr_stop:
    stp xzr, xzr, [x2]
    str wzr, [x2, #16]
    ret
Lbr_tick:
    GBEGIN TI_SIZE
    mov x0, x21
    bl _ai_who
    cbz x0, 9f
    mov x23, x0
    mov x1, sp
    bl _ai_info
    cbz w0, 9f
    mov x0, x19
    ldr d0, [sp, #TI_POS]
    ldr d1, [sp, #TI_EYEY]
    ldr d2, [sp, #TI_POS+16]
    fmov s3, #10.0
    ldr s4, [x20, #AI_HEADX]
    bl _ai_look_speed
    mov x0, x19
    mov x1, x23
    mov w2, #1
    ldr d0, [x22, #GP_SPEED]
    bl _nav_move_who
    ldr w0, [x21, #16]
    add w0, w0, #1
    str w0, [x21, #16]
    cmp w0, #30                         ; reduced(60)
    b.lt 9f
    mov x0, x19
    mov x1, sp
    bl ai_dist2
    fmov d1, #9.0
    fcmp d0, d1
    b.pl 9f
    ldr x9, [x22, #GBR_BREED]
    cbz x9, 1f
    mov x0, x19
    mov x1, x23
    blr x9
    ldr x0, [x19, #EN_AI]
    cmp x0, x20
    b.ne 9f
1:  str wzr, [x20, #AI_INLOVE]
    mov w0, #6000
    str w0, [x20, #AI_GROWTH]
9:  LEAVE

; _gl_tempt
.set TP_POS, 0          ; f64[3] where the player was
.set TP_ROT, 24         ; f64 pitch, yaw
.set TP_HAS, 40         ; u32 follows the player
.set TP_CALM, 44        ; i32
GOALDEF _gl_tempt, GF_MOVE | GF_LOOK, Ltp_use, Ltp_cont, Ltp_start, Ltp_stop, Ltp_tick
Ltp_use:
    GBEGIN
    ldr w0, [x21, #TP_CALM]
    cmp w0, #0
    b.le 1f
    sub w0, w0, #1
    str w0, [x21, #TP_CALM]
    mov w0, #0
    b 9f
1:  str wzr, [x21, #TP_HAS]
    ADR x23, _ai_player
    ldr w0, [x23, #PV_FLAGS]
    mov w1, #(TIF_PRESENT | TIF_ALIVE | TIF_SPECTATOR)
    and w0, w0, w1
    cmp w0, #(TIF_PRESENT | TIF_ALIVE)
    b.ne 8f
    mov x0, x19
    mov x1, #1
    bl ai_here
    cbz w0, 9f
    ldr x24, [x22, #GTM_ITEMS]
    mov x0, x24
    ldr w1, [x23, #PV_MAIN]
    bl ai_intl
    cbnz w0, 2f
    mov x0, x24
    ldr w1, [x23, #PV_OFF]
    bl ai_intl
    cbz w0, 9f
2:  mov x0, x19
    bl ai_pvis
    fmov d1, #10.0
    fmul d0, d0, d1
    fmov d1, #2.0
    fmaxnm d8, d0, d1
    fmul d8, d8, d8
    mov x0, x19
    add x1, x23, #PV_POS
    bl ai_dist2
    fcmp d0, d8
    b.hi 8f
    mov w0, #1
    str w0, [x21, #TP_HAS]
    b 9f
8:  mov w0, #0
9:  LEAVE
Ltp_cont:
    ldr w4, [x3, #GTM_SCARE]
    cbz w4, Ltp_use
    ldr w4, [x2, #TP_HAS]
    cbz w4, Ltp_use
    GBEGIN
    ADR x23, _ai_player
    ldr s0, [x23, #PV_YAW]
    bl ai_wrap
    fcvt d9, s0
    ldr s0, [x23, #PV_PITCH]
    fcvt d8, s0
    mov x0, x19
    add x1, x23, #PV_POS
    bl ai_dist2
    mov w0, #36
    scvtf d1, w0
    fcmp d0, d1
    ldp d0, d1, [x23, #PV_POS]
    ldr d2, [x23, #PV_POS+16]
    b.pl 1f
    ldp d3, d4, [x21, #TP_POS]
    ldr d5, [x21, #TP_POS+16]
    bl nv_dist2
    KF d1, K_MOVED
    fcmp d0, d1
    b.gt 8f
    ldp d0, d1, [x21, #TP_ROT]
    fabd d0, d8, d0
    fabd d1, d9, d1
    fmov d2, #5.0
    fcmp d0, d2
    b.gt 8f
    fcmp d1, d2
    b.gt 8f
    b 2f
1:  stp d0, d1, [x21, #TP_POS]
    str d2, [x21, #TP_POS+16]
2:  stp d8, d9, [x21, #TP_ROT]
    mov x0, x19
    mov x1, x20
    mov x2, x21
    mov x3, x22
    bl Ltp_use
    b 9f
8:  mov w0, #0
9:  LEAVE
Ltp_start:
    ADR x4, _ai_player
    ldp d0, d1, [x4, #PV_POS]
    ldr d2, [x4, #PV_POS+16]
    stp d0, d1, [x2, #TP_POS]
    str d2, [x2, #TP_POS+16]
    ret
Ltp_stop:
    mov w4, #50                         ; reduced(100)
    stp wzr, w4, [x2, #TP_HAS]
    b _nav_stop
Ltp_tick:
    GBEGIN
    ldr w0, [x21, #TP_HAS]
    cbz w0, 9f
    ADR x23, _ai_player
    ldr s3, [x20, #AI_HEADY]
    fmov s4, #20.0
    fadd s3, s3, s4
    ldr s4, [x20, #AI_HEADX]
    ldr d0, [x23, #PV_POS]
    ldr d1, [x23, #PV_EYEY]
    ldr d2, [x23, #PV_POS+16]
    mov x0, x19
    bl _ai_look_speed
    mov x0, x19
    add x1, x23, #PV_POS
    bl ai_dist2
    ldr d1, [x22, #GTM_STOP]
    fmov d2, #2.5
    fcmp d1, #0.0
    fcsel d1, d2, d1, eq
    fmul d1, d1, d1
    fcmp d0, d1
    mov x0, x19
    b.pl 1f
    bl _nav_stop
    b 9f
1:  mov x1, #1
    mov w2, #1
    ldr d0, [x22, #GP_SPEED]
    bl _nav_move_who
9:  LEAVE

; ---------------------------------------------------------------- _gl_move_block
.set MB_POS, 0          ; i32[3]
.set MB_NEXT, 12        ; i32
.set MB_TRY, 16
.set MB_STAY, 20
.set MB_REACHED, 24     ; u32
; 0, 1, -1, 2, -2, ..
.macro ALTERNATE r
    cmp \r, #0
    neg \r, \r
    cinc \r, \r, le
.endm
; _gl_move_block waits the way RemoveBlockGoal does: 10 goal ticks after a find, 100 to 200 after a miss.
; _gl_walk_block is MoveToBlockGoal itself: 100 to 200 either way, drawn before the search
GOALDEF _gl_move_block, GF_MOVE | GF_JUMP | GF_EVERY, Lmb_use, Lmb_cont, Lmb_start, gl_ret, Lmb_tick
GOALDEF _gl_walk_block, GF_MOVE | GF_JUMP | GF_EVERY, Lwb_use, Lmb_cont, Lmb_start, gl_ret, Lmb_tick
Lwb_use:
    GBEGIN 16
    mov w27, #1
    b Lmb_use2
Lmb_use:
    GBEGIN 16
    mov w27, #0
Lmb_use2:
    ldr x9, [x22, #GMB_GATE]
    cbz x9, 1f
    blr x9
    cbz w0, 9f
1:  ldr w0, [x21, #MB_NEXT]
    cmp w0, #0
    b.le 2f
    sub w0, w0, #1
    str w0, [x21, #MB_NEXT]
    mov w0, #0
    b 9f
2:  ; the search: rings outward, heights 0, 1, -1, 2, ..
    cbz w27, 21f
    bl mb_next
21: mov x0, x19
    bl ai_feet
    stp w1, w2, [sp]
    str w3, [sp, #8]
    mov w23, #0                         ; y
3:  ldr w0, [x22, #GMB_VRANGE]
    cmp w23, w0
    b.gt 8f
    mov w24, #0                         ; ring
4:  ldr w0, [x22, #GMB_RANGE]
    cmp w24, w0
    b.ge 7f
    mov w25, #0                         ; x
5:  cmp w25, w24
    b.gt 65f
    neg w0, w24
    cmp w25, w24
    ccmp w25, w0, #4, lt
    csel w26, w24, wzr, gt              ; z
6:  cmp w26, w24
    b.gt 64f
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    add w1, w1, w25
    add w2, w2, w23
    sub w2, w2, #1
    add w3, w3, w26
    stp w1, w2, [x21, #MB_POS]
    str w3, [x21, #MB_POS+8]
    bl ai_athome
    cbz w0, 62f
    bl mb_valid
    cbnz w0, 85f
62: ALTERNATE w26
    b 6b
64: ALTERNATE w25
    b 5b
65: add w24, w24, #1
    b 4b
7:  ALTERNATE w23
    b 3b
85: cbnz w27, 86f
    mov w0, #10                         ; found: reduced(20) until the next search
    str w0, [x21, #MB_NEXT]
86: mov w0, #1
    b 9f
8:  cbnz w27, 87f
    bl mb_next
87: mov w0, #0
9:  LEAVE
; x19, x21: MoveToBlockGoal.nextStartTick
mb_next:
    mov x26, x30
    RBOUND 200
    add w0, w0, #200
    REDUCED w0
    str w0, [x21, #MB_NEXT]
    ret x26
; x19, x21, x22 -> w0: GMB_VALID of the block
mb_valid:
    mov x0, x19
    ldp w1, w2, [x21, #MB_POS]
    ldr w3, [x21, #MB_POS+8]
    ldr x9, [x22, #GMB_VALID]
    br x9
Lmb_cont:
    GBEGIN
    ldp w0, w1, [x21, #MB_TRY]
    neg w1, w1
    cmp w0, w1
    b.lt 8f
    cmp w0, #1200
    b.gt 8f
    bl mb_valid
    b 9f
8:  mov w0, #0
9:  LEAVE
; x19, x21, x22: walks onto the block
mb_go:
    ldp w1, w2, [x21, #MB_POS]
    ldr w3, [x21, #MB_POS+8]
    add w2, w2, #1
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    ldr d3, [x22, #GP_SPEED]
    mov x0, x19
    b _nav_move_to
Lmb_start:
    GBEGIN
    bl mb_go
    str wzr, [x21, #MB_TRY]
    RBOUND 1200
    add w1, w0, #1200
    add x0, x19, #EN_RNG
    bl _lr_bound
    add w0, w0, #1200
    str w0, [x21, #MB_STAY]
    LEAVE
Lmb_tick:
    GBEGIN 32
    ldp w1, w2, [x21, #MB_POS]
    ldr w3, [x21, #MB_POS+8]
    add w2, w2, #1
    scvtf d0, w1
    scvtf d1, w2
    scvtf d2, w3
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    stp d0, d1, [sp]
    str d2, [sp, #16]
    mov x0, x19
    mov x1, sp
    bl ai_dist2
    ldr d1, [x22, #GMB_NEAR]
    fmov d2, #1.0
    fcmp d1, #0.0
    fcsel d1, d2, d1, eq
    fmul d1, d1, d1
    ldr w23, [x21, #MB_TRY]
    fcmp d0, d1
    b.lt 2f
    str wzr, [x21, #MB_REACHED]
    add w24, w23, #1
    str w24, [x21, #MB_TRY]
    ; every 40th: floor(new / 40) > floor(old / 40), so new is a multiple of 40
    mov w0, #40
    sdiv w1, w24, w0
    msub w1, w1, w0, w24
    cbnz w1, 9f
    bl mb_go
    b 9f
2:  mov w0, #1
    str w0, [x21, #MB_REACHED]
    sub w23, w23, #1
    str w23, [x21, #MB_TRY]
    ldr x9, [x22, #GMB_THERE]
    cbz x9, 9f
    mov x0, x19
    ldp w1, w2, [x21, #MB_POS]
    ldr w3, [x21, #MB_POS+8]
    blr x9
9:  LEAVE

; ---------------------------------------------------------------- _gl_eat_block
; State: i32 ticks left. The head going down (entity event 10) is not sent: no interface for it
GOALDEF _gl_eat_block, GF_MOVE | GF_LOOK | GF_JUMP, Leb_use, Leb_cont, Leb_start, Leb_stop, Leb_tick
Leb_use:
    GBEGIN
    ldr w0, [x19, #EN_FLAGS]
    mov w1, #25                         ; reduced(50), reduced(1000)
    mov w2, #500
    tst w0, #EF2_BABY
    csel w1, w1, w2, ne
    add x0, x19, #EN_RNG
    bl _lr_bound
    cbnz w0, 8f
    bl eb_what
    cmp w0, #0
    cset w0, ne
    b 9f
8:  mov w0, #0
9:  LEAVE
; x19 -> w0: 1 something edible where it stands, 2 grass below, 0 nothing
eb_what:
    stp x29, x30, [sp, #-16]!
    mov x0, x19
    bl ai_feet
    bl ai_bb
    tst w0, #BB_EDIBLE
    mov w0, #1
    b.ne 9f
    mov x0, x19
    bl ai_feet
    sub w2, w2, #1
    bl ai_bb
    ubfx w0, w0, #2, #1                 ; BB_GRASS
    lsl w0, w0, #1
9:  ldp x29, x30, [sp], #16
    ret
Leb_cont:
    ldr w0, [x2]
    cmp w0, #0
    cset w0, gt
    ret
Leb_start:
    mov w4, #20                         ; reduced(40)
    str w4, [x2]
    b _nav_stop
Leb_stop:
    str wzr, [x2]
    ret
Leb_tick:
    GBEGIN
    ldr w0, [x21]
    subs w0, w0, #1
    csel w0, w0, wzr, gt
    str w0, [x21]
    cmp w0, #2                          ; reduced(4)
    b.ne 9f
    bl eb_what
    cbz w0, 9f
    mov w23, w0
    ADR x0, _ai_world
    ldr w0, [x0, #AW_FLAGS]
    tst w0, #AWF_GRIEF
    b.eq 8f
    mov x0, x19
    bl ai_feet
    mov w24, w1
    mov w26, w3
    sub w25, w2, #1
    cmp w23, #1
    csel w25, w2, w25, eq
    ADR x27, ai_g
    ldr w28, [x27, #AG_GRASS]           ; the default state, not a snowy one
    b.ne 1f
    mov w2, w25
    bl ai_get
    mov w28, w0
1:  ldr x0, [x19, #EN_LEVEL]
    mov w1, #2001
    mov w2, w24
    mov w3, w25
    mov w4, w26
    mov w5, w28
    bl _lvl_event
    ldr w4, [x27, #AG_DIRT]
    mov w5, #2
    mov w6, #3
    cmp w23, #1
    csel w4, wzr, w4, eq
    csel w5, w6, w5, eq
    ldr x0, [x19, #EN_LEVEL]
    mov w1, w24
    mov w2, w25
    mov w3, w26
    bl _lvl_set
8:  ldr x9, [x22, #GEB_ATE]
    cbz x9, 9f
    mov x0, x19
    blr x9
9:  LEAVE

; ---------------------------------------------------------------- _gl_bow (undead.rs BowAttack)
.set BW_ATTACK, 0       ; i32 attackTime + 1
.set BW_SEE, 4          ; i32
.set BW_CW, 8           ; u32 strafes clockwise
.set BW_BACK, 12        ; u32 strafes backwards
.set BW_STRAFE, 16      ; i32 strafingTime + 1
.set BW_INTERVAL, 20    ; i32, chosen by difficulty
GOALDEF _gl_bow, GF_MOVE | GF_LOOK | GF_EVERY, Lbo_use, Lbo_cont, Lbo_start, Lbo_stop, Lbo_tick
; bw_holds(x0 EN*) -> w0 1: a bow in either hand. w1 1: in the main hand. Keeps x0 out
bw_holds:
    ADR x2, ai_g
    ldr w2, [x2, #AG_BOW]
    ldr w3, [x0, #EN_EQUIP + SK_ITEM]
    ldr w4, [x0, #EN_EQUIP + SK_COUNT]
    cmp w3, w2
    ccmp w4, #0, #4, eq
    cset w1, gt
    ldr w3, [x0, #EN_EQUIP + SK_SIZE + SK_ITEM]
    ldr w4, [x0, #EN_EQUIP + SK_SIZE + SK_COUNT]
    cmp w3, w2
    ccmp w4, #0, #4, eq
    cset w0, gt
    orr w0, w0, w1
    ret
; bw_interval(x19, x21 bow state, x22): GBO_HARD on hard, else GBO_INTERVAL
bw_interval:
    ldp w0, w1, [x22, #GBO_INTERVAL]
    ldr x2, [x19, #EN_LEVEL]
    ldr w2, [x2, #LVL_DIFFICULTY]
    cmp w1, #0
    csel w1, w0, w1, eq
    cmp w2, #3
    csel w0, w1, w0, eq
    str w0, [x21, #BW_INTERVAL]
    ret
Lbo_use:
    GBEGIN
    bl bw_interval
    mov x0, x19
    bl bo_can
    LEAVE
; x0 EN* -> w0: it has a target and holds a bow
bo_can:
    ldr x1, [x0, #EN_TARGET]
    cbnz x1, bw_holds
    mov w0, #0
    ret
Lbo_cont:
    GBEGIN
    bl bw_holds
    cbz w0, 9f
    ldr x1, [x19, #EN_TARGET]
    cbnz x1, 9f
    mov x0, x20
    bl ai_navdone
    eor w0, w0, #1
9:  LEAVE
Lbo_start:
    GBEGIN
    mov w1, #1
    bl gl_aggr
    LEAVE
Lbo_stop:
    GBEGIN
    mov w1, #0
    bl gl_aggr
    stp wzr, wzr, [x21, #BW_ATTACK]
    str wzr, [x20, #AI_USING]
    LEAVE
Lbo_tick:
    GBEGIN TI_SIZE
    mov x1, sp
    bl ai_tgt
    cbz x0, 99f
    mov x23, x0
    mov x0, x19
    mov x1, sp
    bl ai_dist2
    fmov d8, d0
    mov x0, x19
    mov x1, x23
    bl _ai_sees
    mov w24, w0
    ldr w25, [x21, #BW_SEE]
    cmp w25, #0
    cset w0, gt
    cmp w0, w24
    csel w25, wzr, w25, ne
    sub w0, w25, #1
    cmp w24, #0
    csinc w25, w0, w25, eq
    str w25, [x21, #BW_SEE]
    ldr s0, [x22, #GBO_RADIUS]
    fmul s9, s0, s0
    fcvt d0, s9
    fcmp d8, d0
    b.hi 1f
    cmp w25, #20
    b.lt 1f
    mov x0, x19
    bl _nav_stop
    ldr w26, [x21, #BW_STRAFE]
    add w26, w26, #1
    b 2f
1:  mov x0, x19
    mov x1, x23
    mov w2, #1
    ldr d0, [x22, #GP_SPEED]
    bl _nav_move_who
    mov w26, #0
2:  cmp w26, #21
    b.lt 3f
    RFLOAT
    KF s10, K_03
    fcmp s0, s10
    b.pl 21f
    ldr w0, [x21, #BW_CW]
    eor w0, w0, #1
    str w0, [x21, #BW_CW]
21: RFLOAT
    fcmp s0, s10
    b.pl 22f
    ldr w0, [x21, #BW_BACK]
    eor w0, w0, #1
    str w0, [x21, #BW_BACK]
22: mov w26, #1
3:  str w26, [x21, #BW_STRAFE]
    cbz w26, 5f
    fmov s0, #0.75
    fmul s0, s9, s0
    fcvt d0, s0
    fmov s1, #0.25
    fmul s1, s9, s1
    fcvt d1, s1
    ldp w27, w28, [x21, #BW_CW]
    fcmp d8, d0
    b.gt 31f
    fcmp d8, d1
    b.pl 4f
    mov w28, #1
    b 32f
31: mov w28, #0
32: str w28, [x21, #BW_BACK]
4:  fmov s0, #0.5
    fmov s1, #-0.5
    cmp w28, #0
    fcsel s2, s1, s0, ne
    cmp w27, #0
    fcsel s1, s0, s1, ne
    fmov s0, s2
    mov x0, x19
    bl _ai_strafe
    mov x0, x19
    ldr d0, [sp, #TI_POS]
    ldr d1, [sp, #TI_EYEY]
    ldr d2, [sp, #TI_POS+16]
    fmov s3, #30.0
    fmov s4, #30.0
    bl _ai_turn_to
    b 6f
5:  mov x0, x19
    ldr d0, [sp, #TI_POS]
    ldr d1, [sp, #TI_EYEY]
    ldr d2, [sp, #TI_POS+16]
    fmov s3, #30.0
    fmov s4, #30.0
    bl _ai_look_speed
6:  ldr w27, [x20, #AI_USING]
    cmp w27, #0
    b.le 8f
    cbnz w24, 61f
    cmn w25, #60
    b.ge 7f
    str wzr, [x20, #AI_USING]
    b 99f
61: cmp w27, #20
    b.lt 7f
    str wzr, [x20, #AI_USING]
    scvtf s0, w27                       ; BowItem.getPowerForTime
    fmov s1, #20.0
    fdiv s0, s0, s1
    fmul s1, s0, s0
    fadd s0, s0, s0
    fadd s0, s1, s0
    fmov s1, #3.0
    fdiv s0, s0, s1
    fmov s1, #1.0
    fmin s0, s0, s1
    ldr w0, [x21, #BW_INTERVAL]
    add w0, w0, #1
    str w0, [x21, #BW_ATTACK]
    ldr x9, [x22, #GBO_SHOOT]
    cbz x9, 99f
    mov x0, x19
    mov x1, x23
    blr x9
    b 99f
7:  add w27, w27, #1
    str w27, [x20, #AI_USING]
    b 99f
8:  ldr w0, [x21, #BW_ATTACK]
    sub w0, w0, #1
    str w0, [x21, #BW_ATTACK]
    cmp w0, #1                          ; attackTime <= 0
    b.gt 99f
    cmn w25, #60
    b.lt 99f
    mov x0, x19
    bl bw_holds
    eor w1, w1, #1
    mov w0, #1
    str w0, [x20, #AI_USING]
    str w1, [x20, #AI_USEHAND]
99: LEAVE

; ---------------------------------------------------------------- _gl_bow_or_melee (undead.rs SkeletonWeapon)
; State: _gl_melee's 48 bytes, _gl_bow's 24, u32 uses the bow, u32 1 + what it was assessed for
.set BM_BOW, 48
.set BM_USE, 72
.set BM_FOR, 76
GOALDEF _gl_bow_or_melee, GF_MOVE | GF_LOOK | GF_EVERY, Lbm_use, Lbm_cont, Lbm_start, Lbm_stop, Lbm_tick
; to the goal in use: bow function, melee function
.macro BMSEND bow, melee
    ldr w4, [x2, #BM_USE]
    cbz w4, 1f
    add x2, x2, #BM_BOW
    b \bow
1:  ldr x3, [x3, #GBO_MELEE]
    b \melee
.endm
Lbm_use:
    GBEGIN
    bl bw_holds
    str w0, [x21, #BM_USE]
    ldr w1, [x21, #BM_FOR]
    add w2, w0, #1
    cmp w1, w2
    b.eq 1f
    str w2, [x21, #BM_FOR]
    add x21, x21, #BM_BOW
    bl bw_interval
    sub x21, x21, #BM_BOW
1:  ldr w0, [x21, #BM_USE]
    cbz w0, 2f
    mov x0, x19
    bl bo_can
    b 9f
2:  mov x0, x19
    mov x1, x20
    mov x2, x21
    ldr x3, [x22, #GBO_MELEE]
    bl Lml_use
9:  LEAVE
Lbm_cont:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    stp x2, x3, [sp, #32]
    bl bw_holds
    mov w5, w0
    ldp x0, x1, [sp, #16]
    ldp x2, x3, [sp, #32]
    ldp x29, x30, [sp], #48
    ldr w4, [x2, #BM_USE]
    cmp w4, w5
    b.eq 2f
    mov w0, #0                          ; another weapon: the goal is replaced
    ret
2:  BMSEND Lbo_cont, Lml_cont
Lbm_start:
    BMSEND Lbo_start, Lml_start
Lbm_stop:
    BMSEND Lbo_stop, Lml_stop
Lbm_tick:
    BMSEND Lbo_tick, Lml_tick

; ---------------------------------------------------------------- _gl_ranged (witch.rs RangedAttack)
; State: i32 attackTime + 1, i32 seeTime
GOALDEF _gl_ranged, GF_MOVE | GF_LOOK | GF_EVERY, Lra_use, Lra_use, gl_ret, Lra_stop, Lra_tick
Lra_use:                                ; canContinueToUse adds nothing: it needs a living target too
    GBEGIN TI_SIZE
    mov x1, sp
    bl ai_tgt
    cbz x0, 9f
    ldr w0, [sp, #TI_FLAGS]
    and w0, w0, #TIF_ALIVE
9:  LEAVE
Lra_stop:
    str xzr, [x2]
    ret
Lra_tick:
    GBEGIN TI_SIZE
    mov x1, sp
    bl ai_tgt
    cbz x0, 99f
    mov x23, x0
    mov x0, x19
    mov x1, sp
    bl ai_dist2
    fmov d8, d0
    mov x0, x19
    mov x1, x23
    bl _ai_sees
    mov w24, w0
    ldr w25, [x21, #4]
    add w25, w25, #1
    cmp w24, #0
    csel w25, w25, wzr, ne
    str w25, [x21, #4]
    ldr s9, [x22, #GRA_RADIUS]
    fmul s0, s9, s9
    fcvt d0, s0
    mov x0, x19
    fcmp d8, d0
    b.hi 1f
    cmp w25, #5
    b.lt 1f
    ldr w1, [x22, #GRA_FLAGS]
    tbnz w1, #0, 1f
    bl _nav_stop
    b 2f
1:  mov x1, x23
    mov w2, #1
    ldr d0, [x22, #GP_SPEED]
    bl _nav_move_who
2:  mov x0, x19
    ldr d0, [sp, #TI_POS]
    ldr d1, [sp, #TI_EYEY]
    ldr d2, [sp, #TI_POS+16]
    fmov s3, #30.0
    fmov s4, #30.0
    bl _ai_look_speed
    ldr w26, [x21]
    sub w26, w26, #1
    str w26, [x21]
    ldp w27, w28, [x22, #GRA_MIN]
    sub w28, w28, w27                   ; max - min
    cmp w26, #1
    b.gt 99f
    b.lt 5f
    cbz w24, 99f                        ; attackTime == 0
    fsqrt d0, d8
    fcvt s0, d0
    fdiv s10, s0, s9
    fmov s1, #1.0
    fmin s0, s10, s1
    adrp x9, Lvis@PAGE
    add x9, x9, Lvis@PAGEOFF
    ldr s1, [x9, #8]                    ; 0.1
    fmax s0, s0, s1
    ldr x9, [x22, #GRA_FIRE]
    cbz x9, 4f
    mov x0, x19
    mov x1, x23
    blr x9
4:  scvtf s0, w28
    fmul s0, s10, s0
    scvtf s1, w27
    fadd s0, s0, s1
    fcvtms w0, s0
    b 6f
5:  fsqrt d0, d8
    fcvt d1, s9
    fdiv d0, d0, d1
    scvtf d1, w28
    fmul d0, d0, d1
    scvtf d1, w27
    fadd d0, d1, d0
    fcvtms w0, d0
6:  add w0, w0, #1
    str w0, [x21]
99: LEAVE
.endif
