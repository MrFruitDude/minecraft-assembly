; Animals: pig, cow, sheep, chicken, wolf, cat, rabbit, squid, cod, salmon, bat, horse, villager
; (placeholder) and iron golem. Written from Horizon's behaviour (reference/horizon 20fba7c):
; crates/horizon-client/src/mobs/{farm,tame,rabbit,aquatic,bat,equine,golem,ai,goals,finalize,
; breeding,sheep_dye}.rs, mobs.rs, entity_nbt.rs and game/mobs/creatures/{mod,breeding}.rs.
; The state layout and every export are described in docs/PARITY-passive.md.
;
; Another file gets only the layout of the first part with
;     .set PASSIVE_DEFS_ONLY, 1
;     .include "../passive.s"
.set AI_DEFS_ONLY, 1
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "../aicore.s"          ; its constants and macros only
.set ENT_DEFS_ONLY, 1
.include "../entity.s"          ; the same, for the E_* fields and _ent_g
.include "ge.inc"

.ifndef PASSIVE_INC
.set PASSIVE_INC, 1
; ---------------------------------------------------------------- layout
; Species index, stored + 1 in P_SPEC so that 0 means "not constructed yet".
.set SP_PIG, 0
.set SP_COW, 1
.set SP_SHEEP, 2
.set SP_CHICKEN, 3
.set SP_WOLF, 4
.set SP_CAT, 5
.set SP_RABBIT, 6
.set SP_SQUID, 7
.set SP_COD, 8
.set SP_SALMON, 9
.set SP_BAT, 10
.set SP_HORSE, 11
.set SP_VILLAGER, 12
.set SP_GOLEM, 13
.set SP_N, 14

; State common to all of them, in the entity's 40 bytes of type state
.set P_SPEC, EN_DATA0           ; u8 species + 1
.set P_VAR, EN_DATA0+1          ; u8 variant (coat, rabbit colour, salmon size)
.set P_VAR2, EN_DATA0+2         ; u8 horse markings
.set P_SND, EN_DATA0+3          ; u8 sound variant
.set P_COLOR, EN_DATA0+4        ; u8 wool or collar dye colour
.set P_BITS, EN_DATA0+8         ; u32 PB_*
.set P_AGE, EN_DATA0+12         ; i32 below 0 baby, above 0 breeding pause
.set P_LOVE, EN_DATA0+16        ; i32 love ticks left
.set P_FORCED, EN_DATA0+20      ; i32 ForcedAge
.set P_FTIMER, EN_DATA0+24      ; i32 particles after a forced age-up
.set P_LOCKT, EN_DATA0+28       ; i32 golden dandelion timer
.set P_AMB, EN_DATA0+32         ; i32 ambient sound timer
.set P_ANGER, EN_DATA0+36       ; i32 persistent anger ticks
.set P_OWNER, EN_EXTRA          ; 16 bytes: the owner's UUID, valid with PB_OWNED
.set P_CAUSE, EN_EXTRA+16       ; 16 bytes: the feeder's UUID, valid with PB_CAUSE
.set P_FOLLOW, EN_EXTRA+32      ; f64 random_spawn_bonus on the follow range (x base)
.set P_U, EN_EXTRA+40           ; 40 bytes for the species
.set PB_SHEARED, 1
.set PB_TAME, 2
.set PB_SIT, 4                  ; ordered to sit
.set PB_SITPOSE, 8
.set PB_LOCKED, 16              ; AgeLocked
.set PB_LEFT, 32                ; left-handed
.set PB_OWNED, 64
.set PB_CAUSE, 128
.set PB_BRED, 256
.set PB_BUILT, 512              ; PlayerCreated
.set PB_JOCKEY, 1024
.set PB_BUCKET, 2048            ; FromBucket

; Per species
.set U_EGG, P_U                 ; chicken: i32 ticks to the next egg
.set U_FLAP, P_U+4              ; f32 wing angle, its last value, wing spread, last value, flapping
.set U_FLAPO, P_U+8
.set U_SPREAD, P_U+12
.set U_SPREADO, P_U+16
.set U_FLAPPING, P_U+20
.set U_EAT, P_U                 ; sheep: i32 goal ticks left while eating
.set U_EATANIM, P_U+4           ; sheep: i32 head animation, 40 down to 0
.set U_TEMPER, P_U              ; horse: i32
.set U_STAND, P_U+4             ; horse: i32 rearing ticks
.set U_GRAZE, P_U+8             ; horse: i32 eating counter
.set U_GRAZING, P_U+12          ; horse: u32
.set U_SPEED, P_U+16            ; horse: f64 movement speed base
.set U_JUMP, P_U+24             ; horse: f64 jump strength base
.set U_IDLE, P_U                ; rabbit: i32
.set U_BEG, P_U                 ; wolf: u32 tilts its head
.set U_WET, P_U+4               ; wolf: u32 has water in its fur
.set U_SHAKING, P_U+8           ; wolf: u32
.set U_SHAKE, P_U+12            ; wolf: f32 0..2 and its last value
.set U_SHAKEO, P_U+16
.set U_INTER, P_U+20            ; wolf: f32 head tilt 0..1 and its last value
.set U_INTERO, P_U+24
.set U_LYING, P_U               ; cat: u32 lies on a bed
.set U_RELAX, P_U+4             ; cat: u32 relaxes on its owner
.set U_LIE, P_U+8               ; cat: f32 0..1 body, tail and head, each with its last value
.set U_LIETAIL, P_U+16
.set U_RELAXV, P_U+24
.set U_CARROT, P_U+4            ; rabbit: i32 MoreCarrotTicks
.set U_HOP, P_U+8               ; rabbit: i32 jump clock and its length
.set U_HOPLEN, P_U+12
.set U_HOPWAIT, P_U+16          ; i32 ticks before the next hop
.set U_WASGND, P_U+20           ; u32 stood on the ground in the last tick
.set U_HOPPING, P_U+24          ; u32 RabbitJumpControl's jumping
.set U_CHOP, P_U+28             ; i32 the client's jump clock and its length, for the model
.set U_CHOPLEN, P_U+32
.set U_RESTS, P_U+36            ; i32 EN_AGE when the idle animation last started
.set U_LEADER, P_U              ; fish: WH of the leader
.set U_FLOCK, P_U+16            ; fish: i32 followers
.set U_FLOCKT, P_U+20           ; fish: i32 ticks to the next look for a school
.set U_FLOCKR, P_U+24           ; fish: i32 ticks to the next path
.set U_TENT, P_U                ; squid: f32 tentacle movement, its angle, last angle
.set U_TANG, P_U+4
.set U_TANGO, P_U+8
.set U_XROT, P_U+12             ; f32 body pitch and roll, each with its last value
.set U_XROTO, P_U+16
.set U_ZROT, P_U+20
.set U_ZROTO, P_U+24
.set U_TSPD, P_U+28             ; f32 tentacle speed, rotation speed
.set U_RSPD, P_U+32
.set U_HANGS, P_U               ; bat: u32 hangs from a block
.set U_HASGOAL, P_U+4           ; bat: u32 and i32[3] block it flies to
.set U_GOAL, P_U+8
.set U_TAIL, P_U+32             ; horse: i32 tail wagging 0..8
.set U_ARMS, P_U                ; golem: i32 swing 10..0, poppy 400..0
.set U_POPPY, P_U+4
; Per mob in AI_USER
.set AR_SPEED, AI_USER          ; rabbit: f64 speed of the last wanted position
.set AR_WANTS, AI_USER+8        ; rabbit: u32 is hungry for carrots
.set AR_EVIL, AI_USER+12        ; rabbit: u32 has the killer's goals
.set AS_VEC, AI_USER            ; squid: f64[3] where it pushes itself
.set EVIL, 99                   ; rabbit variant

; One row of Lspec
.set S_NAME, 0                  ; cstr without namespace
.set S_FOODN, 8                 ; cstr item tag, 0 none
.set S_TEMPTN, 16
.set S_VARS, 24                 ; cstr list of sound variants, 0 none
.set S_KINDS, 32                ; u32 bit mask of K_*
.set S_FLAGS, 36                ; u32 SF1_*
.set S_AMBIENT, 40              ; i32 ambient interval
.set S_VOLUME, 44               ; f32
.set S_BABYW, 48                ; f32 baby width and height
.set S_BABYH, 52
.set S_TYPE, 56                 ; from here on filled in by _passive_init
.set S_FOOD, 60                 ; i32 tag index or -1
.set S_TEMPT, 64
.set S_W, 68                    ; f32 adult width and height
.set S_H, 72
.set S_NSND, 76                 ; u32 sound variants
.set S_SNDDEF, 80               ; u32 index of "classic"
.set S_EYE, 84                  ; f32 eye height, adult and baby
.set S_BABYE, 88
.set S_ATTACK, 92               ; f32
.set S_SIZE, 96
.set SF1_AGEABLE, 1             ; has a baby form and saves Age
.set SF1_ANIMAL, 2              ; breeds and eats
.set SF1_BABYSND, 4             ; entity.baby_<name>.*
.set SF1_PET, 8                 ; tame, owner, collar

.set K_AMBIENT, 0
.set K_HURT, 1
.set K_DEATH, 2
.set K_STEP, 3
.set K_EAT, 4
.set K_GROWL, 5
.set K_PANT, 6
.set K_WHINE, 7
.set K_PURR, 8
.set K_PURREOW, 9
.set K_STRAY, 10
.set K_BEG, 11
.set K_HISS, 12
.set K_ANGRY, 13
.set K_N, 14
.set SETS, 8                    ; 7 sound variants and the baby set
.set SET_BABY, 7

; Finalize group, zeroed by the caller before the first animal of a pack
.set PG_SIZE, 0                 ; i32 members so far
.set PG_KIND, 4                 ; u32 0 until the first member has filled in the rest
.set PG_BABIES, 8               ; u32 should_spawn_baby
.set PG_CHANCE, 12              ; f32
.set PG_VAR, 16                 ; u32 shared variant
.set PG_LEADER, 24              ; EN* of the school's leader

; _passive_owner: whom the local player fought last. Whoever hurts the player, or lets the player hurt
; a mob, stores the WH and the player's tick count (never 0). OW_BY goes back to 0 after 100 ticks.
.set OW_BY, 0                   ; WH who hurt the player
.set OW_BYT, 16                 ; i64
.set OW_HIT, 24                 ; WH whom the player hurt
.set OW_HITT, 40                ; i64
.set OW_SIZE, 48

; Results of _passive_interact
.set PR_PASS, 0
.set PR_USED, 1
.set PR_CONSUMED, 2
.set PR_SWAPPED, 3
.set PR_TOOL, 4
.set PR_HANDLED, 5

.endif

.ifndef PASSIVE_DEFS_ONLY
.macro SPEC name, food, tempt, vars, kinds, flags, interval, volume, bw, bh, be=0
    .quad \name, \food, \tempt, \vars
    .long \kinds, \flags, \interval
    .float \volume, \bw, \bh
    .long -1, -1, -1
    .float 0, 0
    .long 0, 0
    .float 0, \be
    .space 4
.endm
.set KV, 7                      ; ambient, hurt, death
.data
.p2align 3
; mobs/species.rs (baby sizes, food tags, intervals), mobs/ai.rs sound_volume
Lspec:
    SPEC Ln_pig, Lt_pig, Lt_pig, Lv_pig, KV|1<<K_STEP|1<<K_EAT, 7, 120, 1.0, 0.45, 0.45, 0.40625
    SPEC Ln_cow, Lt_cow, Lt_cow, Lv_cow, KV|1<<K_STEP, 3, 120, 0.4, 0.45, 0.7, 0.69
    SPEC Ln_sheep, Lt_sheep, Lt_sheep, 0, KV|1<<K_STEP, 3, 120, 1.0, 0.45, 0.65, 0.65625
    SPEC Ln_chicken, Lt_chicken, Lt_chicken, Lv_chicken, KV|1<<K_STEP, 7, 120, 1.0, 0.3, 0.4, 0.28125
    SPEC Ln_wolf, Lt_wolf, Lt_wolf, Lv_wolf, KV|1<<K_STEP|1<<K_GROWL|1<<K_PANT|1<<K_WHINE, 15, 120, 0.4, 0.3, 0.425, 0.34375
    SPEC Ln_cat, Lt_cat, Lt_cat, Lv_cat, KV|1<<K_EAT|1<<K_PURR|1<<K_PURREOW|1<<K_STRAY|1<<K_BEG|1<<K_HISS, 15, 120, 1.0, 0.3, 0.35, 0.34375
    SPEC Ln_rabbit, Lt_rabbit, Lt_rabbit, 0, KV, 3, 120, 1.0, 0.24, 0.4, 0.39
    SPEC Ln_squid, 0, 0, 0, KV, 1, 120, 0.4, 0.5, 0.5, 0.37
    SPEC Ln_cod, 0, 0, 0, KV, 0, 120, 1.0, 0, 0
    SPEC Ln_salmon, 0, 0, 0, KV, 0, 120, 1.0, 0, 0
    SPEC Ln_bat, 0, 0, 0, KV, 0, 80, 0.1, 0, 0
    SPEC Ln_horse, Lt_horse, Lt_horset, 0, KV|1<<K_STEP|1<<K_ANGRY, 7, 400, 0.8, 0, 0
    SPEC Ln_villager, 0, 0, 0, KV, 1, 80, 1.0, 0.49, 0.98, 0.63
    SPEC Ln_golem, 0, 0, 0, 1<<K_HURT|1<<K_DEATH|1<<K_STEP, 0, 120, 1.0, 0, 0
; Sound variants in registry (file name) order: mobs/finalize.rs sound_variants
Lv_pig:     .quad Ls_big, Ls_classic, Ls_mini, 0
Lv_cow:     .quad Ls_classic, Ls_moody, 0
Lv_chicken: .quad Ls_classic, Ls_picky, 0
Lv_cat:     .quad Ls_classic, Ls_royal, 0
Lv_wolf:    .quad Ls_angry, Ls_big, Ls_classic, Ls_cute, Ls_grumpy, Ls_puglin, Ls_sad, 0
Lkinds: .quad Lk0, Lk1, Lk2, Lk3, Lk4, Lk5, Lk6, Lk7, Lk8, Lk9, Lk10, Lk11, Lk12, Lk13
; Dye colours in DyeColor order
Ldyes:  .quad Ld0, Ld1, Ld2, Ld3, Ld4, Ld5, Ld6, Ld7, Ld8, Ld9, Ld10, Ld11, Ld12, Ld13, Ld14, Ld15
; Names a save uses, by P_VAR
Lvn_farm: .quad Lb_temperate, Lb_warm, Lb_cold, 0
Lvn_wolf: .quad Lb_pale, Lb_spotted, Lb_snowy, Lb_black, Lb_ashen, Lb_rusty, Lb_woods, Lb_chestnut, Lb_striped, 0
Lvn_cat:  .quad Lb_tabby, Lb_black, Lb_red, Lb_siamese, Lb_british, Lb_calico, Lb_persian, Lb_ragdoll, Lb_white, Lb_jellie, Lb_allblack, 0
Lvn_salmon: .quad Lb_small, Lb_medium, Lb_large, 0

; Spawn conditions of the wolf coats in file name order: u32 variant, u32 1 = tag, name
Lwolfsel:
    .quad 4, Lw_ashen, 3, Lw_black, 7, Lw_chestnut
    .quad 5|1<<32, Lw_rusty, 2, Lw_snowy, 1|1<<32, Lw_spotted, 8|1<<32, Lw_striped, 6, Lw_woods
.set NWOLFSEL, 8
; The cat coats in file name order after all_black, which needs a bright moon
Lcatsel: .byte 10, 1, 4, 5, 9, 6, 7, 2, 3, 0, 8
.p2align 2
; Fallbacks that main.s may change
.globl _passive_mob_drops, _passive_mob_griefing
_passive_mob_drops: .long 1
_passive_mob_griefing: .long 1

.section __TEXT,__cstring,cstring_literals
Ln_pig: .asciz "pig"
Ln_cow: .asciz "cow"
Ln_sheep: .asciz "sheep"
Ln_chicken: .asciz "chicken"
Ln_wolf: .asciz "wolf"
Ln_cat: .asciz "cat"
Ln_rabbit: .asciz "rabbit"
Ln_squid: .asciz "squid"
Ln_cod: .asciz "cod"
Ln_salmon: .asciz "salmon"
Ln_bat: .asciz "bat"
Ln_horse: .asciz "horse"
Ln_villager: .asciz "villager"
Ln_golem: .asciz "iron_golem"
Lt_pig: .asciz "minecraft:pig_food"
Lt_cow: .asciz "minecraft:cow_food"
Lt_sheep: .asciz "minecraft:sheep_food"
Lt_chicken: .asciz "minecraft:chicken_food"
Lt_wolf: .asciz "minecraft:wolf_food"
Lt_cat: .asciz "minecraft:cat_food"
Lt_rabbit: .asciz "minecraft:rabbit_food"
Lt_horse: .asciz "minecraft:horse_food"
Lt_horset: .asciz "minecraft:horse_tempt_items"
Ls_classic: .asciz "classic"
Ls_big: .asciz "big"
Ls_mini: .asciz "mini"
Ls_moody: .asciz "moody"
Ls_picky: .asciz "picky"
Ls_royal: .asciz "royal"
Ls_angry: .asciz "angry"
Ls_cute: .asciz "cute"
Ls_grumpy: .asciz "grumpy"
Ls_puglin: .asciz "puglin"
Ls_sad: .asciz "sad"
Lk0: .asciz "ambient"
Lk1: .asciz "hurt"
Lk2: .asciz "death"
Lk3: .asciz "step"
Lk4: .asciz "eat"
Lk5: .asciz "growl"
Lk6: .asciz "pant"
Lk7: .asciz "whine"
Lk8: .asciz "purr"
Lk9: .asciz "purreow"
Lk10: .asciz "stray_ambient"
Lk11: .asciz "beg_for_food"
Lk12: .asciz "hiss"
Lk13: .asciz "angry"
Ld0: .asciz "white"
Ld1: .asciz "orange"
Ld2: .asciz "magenta"
Ld3: .asciz "light_blue"
Ld4: .asciz "yellow"
Ld5: .asciz "lime"
Ld6: .asciz "pink"
Ld7: .asciz "gray"
Ld8: .asciz "light_gray"
Ld9: .asciz "cyan"
Ld10: .asciz "purple"
Ld11: .asciz "blue"
Ld12: .asciz "brown"
Ld13: .asciz "green"
Ld14: .asciz "red"
Ld15: .asciz "black"
Lb_temperate: .asciz "minecraft:temperate"
Lb_warm: .asciz "minecraft:warm"
Lb_cold: .asciz "minecraft:cold"
Lb_pale: .asciz "minecraft:pale"
Lb_spotted: .asciz "minecraft:spotted"
Lb_snowy: .asciz "minecraft:snowy"
Lb_black: .asciz "minecraft:black"
Lb_ashen: .asciz "minecraft:ashen"
Lb_rusty: .asciz "minecraft:rusty"
Lb_woods: .asciz "minecraft:woods"
Lb_chestnut: .asciz "minecraft:chestnut"
Lb_striped: .asciz "minecraft:striped"
Lb_tabby: .asciz "minecraft:tabby"
Lb_red: .asciz "minecraft:red"
Lb_siamese: .asciz "minecraft:siamese"
Lb_british: .asciz "minecraft:british_shorthair"
Lb_calico: .asciz "minecraft:calico"
Lb_persian: .asciz "minecraft:persian"
Lb_ragdoll: .asciz "minecraft:ragdoll"
Lb_white: .asciz "minecraft:white"
Lb_jellie: .asciz "minecraft:jellie"
Lb_allblack: .asciz "minecraft:all_black"
Lb_small: .asciz "small"
Lb_medium: .asciz "medium"
Lb_large: .asciz "large"
Lw_ashen: .asciz "minecraft:snowy_taiga"
Lw_black: .asciz "minecraft:old_growth_pine_taiga"
Lw_chestnut: .asciz "minecraft:old_growth_spruce_taiga"
Lw_rusty: .asciz "minecraft:is_jungle"
Lw_snowy: .asciz "minecraft:grove"
Lw_spotted: .asciz "minecraft:is_savanna"
Lw_striped: .asciz "minecraft:is_badlands"
Lw_woods: .asciz "minecraft:forest"
.text

; Set by main.s, all optional:
;   _passive_biome_fn(LVL*, w1 x, w2 y, w3 z) -> biome id or -1
;   _passive_orb_fn(LVL*, w1 amount, d0 x, d1 y, d2 z): one experience orb
;   _passive_event_fn(EN*, w1 entity event): what a client shows, 18 hearts, 10 a sheep's head down
;   _passive_player_uuid: 16 bytes, the local player, who clicks
;   _passive_hurt_player_fn(x0 1, w1 damage type, s0 amount, x2 EN *attacker) -> 1 if it hurt the player
;   _passive_toss_player_fn(d0): adds d0 * (1 - knockback resistance) to the player's upward speed
.zerofill __DATA,__bss,_passive_biome_fn,8,3
.zerofill __DATA,__bss,_passive_orb_fn,8,3
.zerofill __DATA,__bss,_passive_event_fn,8,3
.zerofill __DATA,__bss,_passive_player_uuid,16,3
.zerofill __DATA,__bss,_passive_give,SK_SIZE,3      ; the stack handed over with PR_SWAPPED
.zerofill __DATA,__bss,_passive_hurt_player_fn,8,3
.zerofill __DATA,__bss,_passive_toss_player_fn,8,3
.zerofill __DATA,__bss,_passive_owner,OW_SIZE,3
; what a golem has to do with a village, all with x0 EN* the golem and w0 1 for yes; vilbrain.s fills them in, 0 = no
; villages: {away(EN*), back(EN*, f64 out[3]), round(EN*, f64 out[3], w2 1 = villagers before their places), foe(EN*):
; the player stands near it and near a villager who thinks badly of them}
.globl _passive_village_fn
.zerofill __DATA,__common,_passive_village_fn,32,3
.globl _passive_villager_fn             ; {fn(EN*) once a tick after navigation, fn(EN*, w1 biome) when one spawns,
.zerofill __DATA,__common,_passive_villager_fn,32,3 ; fn(EN*) -> its idle sound, -1 none, -2 the usual, fn(EN*) at the end of a tick}
.globl _passive_hurt_player_fn, _passive_toss_player_fn, _passive_owner
.globl _passive_biome_fn, _passive_orb_fn, _passive_event_fn, _passive_player_uuid, _passive_give
.zerofill __DATA,__bss,Lsnd,SP_N*SETS*K_N*4,3       ; i32 sound ids, -1 none
.zerofill __DATA,__bss,Lmix,256,3                   ; dye colour from two, 0xff no recipe
.zerofill __DATA,__bss,Ldyeitem,64,3                ; item ids by colour
.zerofill __DATA,__bss,Lwoolitem,64,3
.zerofill __DATA,__bss,Lwolfcond,NWOLFSEL*4,3       ; biome ids or tag indices of Lwolfsel
.zerofill __DATA,__bss,Lids,256,3
.set TEMPTN, 64                                     ; u32 count, then at most 63 items
.zerofill __DATA,__bss,Ltempt,SP_N*TEMPTN*4,3
.zerofill __DATA,__bss,Lstick,8,3

; Single ids found at init, offsets into Lids
.set I_EGG, 0                   ; three eggs by chicken variant
.set I_GOLDEN, 12
.set I_BUCKET, 16
.set I_MILK, 20
.set I_SHEARS, 24
.set I_GRASSB, 28               ; block ids
.set I_DIRT, 32                 ; block state
.set I_SNDEGG, 36
.set I_SNDDYE, 40
.set I_SNDSHEAR, 44
.set I_SNDMILK, 48
.set I_SNDLOCK, 52
.set I_SNDUNLOCK, 56
.set I_TWOOL, 60                ; tags
.set I_TWARM, 64
.set I_TCOLD, 68
.set I_TNOLOCK, 72
.set I_TGRASS, 76
.set I_TWHITER, 80
.set I_TGOLDR, 84
.set I_BONE, 88
.set I_TLEAVES, 92
.set I_TLIE, 96
.set I_TSEAT, 100
.set I_TCOLLARW, 104
.set I_TCOLLARC, 108
.set I_FURNACE, 112
.set I_ECREEPER, 116
.set I_EGHAST, 120
.set I_DMGMOB, 124
.set I_SNDSHAKE, 128
.set I_SNDHOP, 132
.set I_SNDBITE, 136
.set I_SNDINK, 140
.set I_SNDFLOP, 144             ; cod, salmon
.set I_SNDREPAIR, 152
.set I_SNDPUNCH, 156
.set I_SNDCRACK, 160
.set I_SNDFILL, 164
.set I_SNDMUNCH, 168            ; horse, foal
.set I_WATERB, 176
.set I_FISHB, 180               ; bucket of cod, of salmon
.set I_INGOT, 188
.set I_HFOOD, 192               ; what a horse eats, in the order of Lhfood
.set I_AIR, 224                 ; block state
.set I_TCROPS, 228

; w = Lids[off]
.macro ID w, off
    adrp x16, Lids@PAGE
    add x16, x16, Lids@PAGEOFF
    ldr \w, [x16, #\off]
.endm
; x = Lspec row of entity e, clobbers w16
.macro ROW x, e
    ldrb w16, [\e, #P_SPEC]
    sub w16, w16, #1
    adrp \x, Lspec@PAGE
    add \x, \x, Lspec@PAGEOFF
    .if S_SIZE != 96
    .error "ROW assumes 96-byte rows"
    .endif
    add w16, w16, w16, lsl #1
    lsl w16, w16, #5
    add \x, \x, w16, uxtw
.endm

; ldp and stp at an offset their own field cannot hold; clobber x16
.macro LDPO a, b, e, off
    add x16, \e, #\off
    ldp \a, \b, [x16]
.endm
.macro STPO a, b, e, off
    add x16, \e, #\off
    stp \a, \b, [x16]
.endm

; ---------------------------------------------------------------- init
; join(x0 buf, x1 a, x2 b, x3 c, x4 d, x5 e): concatenates up to five strings, NULL ones skipped
Ljoin:
    stp x1, x2, [sp, #-48]!
    stp x3, x4, [sp, #16]
    str x5, [sp, #32]
    mov w9, #0
1:  ldr x10, [sp, w9, uxtw #3]
    cbz x10, 3f
2:  ldrb w11, [x10], #1
    cbz w11, 3f
    strb w11, [x0], #1
    b 2b
3:  add w9, w9, #1
    cmp w9, #5
    b.lo 1b
    strb wzr, [x0]
    add sp, sp, #48
    ret

; _passive_init(): finds every id by name, builds the sound and dye tables, registers the types.
; Call it after _pack_open and after the entity module's own init.
FN _passive_init
    ENTER 96
    ADR x19, Lspec
    mov w20, #0
1:  ; type id and adult size
    mov x0, sp
    CSTR x1, "minecraft:"
    ldr x2, [x19, #S_NAME]
    mov x3, #0
    mov x4, #0
    mov x5, #0
    bl Ljoin
    mov x0, sp
    bl _ent_find
    str w0, [x19, #S_TYPE]
    tbnz w0, #31, 2f
    mov w21, w0
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    mov w9, #ET_SIZE
    umaddl x9, w21, w9, x0
    ldp s0, s1, [x9, #ET_WIDTH]
    stp s0, s1, [x19, #S_W]
    ldr s0, [x9, #ET_EYE]
    str s0, [x19, #S_EYE]
    ldr s0, [x9, #ET_ATTACK]
    str s0, [x19, #S_ATTACK]
2:  ; food and tempt tags
    mov w0, #1
    ldr x1, [x19, #S_FOODN]
    bl Ltagor
    str w0, [x19, #S_FOOD]
    mov w0, #1
    ldr x1, [x19, #S_TEMPTN]
    bl Ltagor
    str w0, [x19, #S_TEMPT]
    ADR x1, Ltempt
    mov w9, #(TEMPTN*4)
    umaddl x1, w20, w9, x1
    bl Ltaglist
    ; a foal is 0.7 of a horse, every other baby has its own size
    cmp w20, #SP_HORSE
    b.ne 3f
    ldp s0, s1, [x19, #S_W]
    MOV32 w9, 0x3f333333
    fmov s2, w9
    fmul s0, s0, s2
    fmul s1, s1, s2
    stp s0, s1, [x19, #S_BABYW]
    ldr s0, [x19, #S_EYE]
    fmul s0, s0, s2
    str s0, [x19, #S_BABYE]
3:  ; sound variants: how many, and which one is "classic"
    mov w21, #0
    str wzr, [x19, #S_SNDDEF]
    ldr x22, [x19, #S_VARS]
    cbz x22, 5f
4:  ldr x0, [x22, w21, uxtw #3]
    cbz x0, 5f
    ADR x1, Ls_classic
    bl _strcmp
    cbnz w0, 41f
    str w21, [x19, #S_SNDDEF]
41: add w21, w21, #1
    b 4b
5:  str w21, [x19, #S_NSND]
    ; sound table: x24 = this species' SETS x K_N ids
    ADR x24, Lsnd
    mov w9, #(SETS*K_N*4)
    umaddl x24, w20, w9, x24
    mov w22, #0                     ; set
6:  mov w23, #0                     ; kind
7:  mov w25, #-1
    ldr w9, [x19, #S_KINDS]
    lsr w9, w9, w23
    tbz w9, #0, 12f
    ; name = "minecraft:entity." [baby_] name [_variant] "." kind
    CSTR x1, "minecraft:entity."
    ldr x2, [x19, #S_NAME]
    mov x3, #0
    mov x4, #0
    cmp w22, #SET_BABY
    b.ne 8f
    ldr w9, [x19, #S_FLAGS]
    tbz w9, #2, 10f                 ; without baby sounds the adult's stay
    CSTR x1, "minecraft:entity.baby_"
    b 10f
8:  ldr w9, [x19, #S_NSND]
    cmp w22, w9
    b.hs 10f
    ldr w9, [x19, #S_SNDDEF]
    cmp w22, w9
    b.eq 10f
    cmp w23, #K_STEP                ; every variant shares the footsteps, except a cow's
    b.ne 9f
    cmp w20, #SP_COW
    b.ne 10f
9:  CSTR x3, "_"
    ldr x4, [x19, #S_VARS]
    ldr x4, [x4, w22, uxtw #3]
10: mov x0, sp
    mov x5, #0
    bl Ljoin                        ; leaves x0 at the terminator
    CSTR x1, "."
    ADR x9, Lkinds
    ldr x2, [x9, w23, uxtw #3]
    mov x3, #0
    mov x4, #0
    mov x5, #0
    bl Ljoin
    mov x0, sp
    bl _snd_find
    mov w25, w0
    tbz w25, #31, 12f
    cmp w22, #SET_BABY              ; a foal has no step sound of its own
    b.ne 12f
    ldr w25, [x24, w23, uxtw #2]    ; the adult's, from set 0
12: mov w9, #K_N
    madd w9, w22, w9, w23
    str w25, [x24, w9, uxtw #2]
    add w23, w23, #1
    cmp w23, #K_N
    b.lo 7b
    add w22, w22, #1
    cmp w22, #SETS
    b.lo 6b
    ; register
    ldr w0, [x19, #S_TYPE]
    tbnz w0, #31, 13f
    ADR x1, _passive_tick
    ADR x2, _passive_hurt
    mov x3, #0
    bl _ent_register
13: add x19, x19, #S_SIZE
    add w20, w20, #1
    cmp w20, #SP_N
    b.lo 1b

    ; dye and wool items by colour
    ADR x19, Ldyes
    mov w20, #0
14: mov x0, sp
    CSTR x1, "minecraft:"
    ldr x2, [x19, w20, uxtw #3]
    CSTR x3, "_dye"
    mov x4, #0
    mov x5, #0
    bl Ljoin
    mov x0, sp
    bl _item_find
    ADR x9, Ldyeitem
    str w0, [x9, w20, uxtw #2]
    mov x0, sp
    CSTR x1, "minecraft:"
    ldr x2, [x19, w20, uxtw #3]
    CSTR x3, "_wool"
    mov x4, #0
    mov x5, #0
    bl Ljoin
    mov x0, sp
    bl _item_find
    ADR x9, Lwoolitem
    str w0, [x9, w20, uxtw #2]
    add w20, w20, #1
    cmp w20, #16
    b.lo 14b

    ; the wolf coats' biomes: a biome id, or a biome tag
    ADR x19, Lwolfsel
    ADR x21, Lwolfcond
    mov w20, #0
15: ldr w9, [x19, #4]
    ldr x1, [x19, #8]
    mov w0, #4
    cbnz w9, 16f
    mov x0, x1
    bl _biome_find
    b 17f
16: bl _tag_find
17: str w0, [x21, w20, uxtw #2]
    add x19, x19, #16
    add w20, w20, #1
    cmp w20, #NWOLFSEL
    b.lo 15b

    ADR x19, Lids
.macro FIND fn, text, off
    CSTR x0, "\text"
    bl \fn
    str w0, [x19, #\off]
.endm
.macro FTAG reg, text, off
    mov w0, #\reg
    CSTR x1, "\text"
    bl _tag_find
    str w0, [x19, #\off]
.endm
    FIND _item_find, "minecraft:egg", I_EGG
    FIND _item_find, "minecraft:brown_egg", I_EGG+4
    FIND _item_find, "minecraft:blue_egg", I_EGG+8
    FIND _item_find, "minecraft:golden_dandelion", I_GOLDEN
    FIND _item_find, "minecraft:bucket", I_BUCKET
    FIND _item_find, "minecraft:milk_bucket", I_MILK
    FIND _item_find, "minecraft:shears", I_SHEARS
    FIND _blk_find, "minecraft:grass_block", I_GRASSB
    FIND _st_find, "minecraft:dirt", I_DIRT
    FIND _snd_find, "minecraft:entity.chicken.egg", I_SNDEGG
    FIND _snd_find, "minecraft:item.dye.use", I_SNDDYE
    FIND _snd_find, "minecraft:entity.sheep.shear", I_SNDSHEAR
    FIND _snd_find, "minecraft:entity.cow.milk", I_SNDMILK
    FIND _snd_find, "minecraft:item.golden_dandelion.use", I_SNDLOCK
    FIND _snd_find, "minecraft:item.golden_dandelion.unuse", I_SNDUNLOCK
    FTAG 1, "minecraft:sheep_wool_dyes", I_TWOOL
    FTAG 4, "minecraft:spawns_warm_variant_farm_animals", I_TWARM
    FTAG 4, "minecraft:spawns_cold_variant_farm_animals", I_TCOLD
    FTAG 2, "minecraft:cannot_be_age_locked", I_TNOLOCK
    FTAG 0, "minecraft:edible_for_sheep", I_TGRASS
    FTAG 4, "minecraft:spawns_white_rabbits", I_TWHITER
    FTAG 4, "minecraft:spawns_gold_rabbits", I_TGOLDR
    FIND _item_find, "minecraft:bone", I_BONE
    FIND _blk_find, "minecraft:furnace", I_FURNACE
    FIND _ent_find, "minecraft:creeper", I_ECREEPER
    FIND _ent_find, "minecraft:ghast", I_EGHAST
    FIND _snd_find, "minecraft:entity.wolf.shake", I_SNDSHAKE
    FTAG 0, "minecraft:leaves", I_TLEAVES
    FTAG 0, "minecraft:cats_can_lie_on", I_TLIE
    FTAG 0, "minecraft:cats_can_sit_on", I_TSEAT
    FTAG 1, "minecraft:wolf_collar_dyes", I_TCOLLARW
    FTAG 1, "minecraft:cat_collar_dyes", I_TCOLLARC
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:mob_attack"
    bl _reg_find
    str w0, [x19, #I_DMGMOB]
    mov w0, #5
    CSTR x1, "minecraft:panic_environmental_causes"
    bl _tag_find
    add w0, w0, #1                  ; the goal wants the index + 1; without the tag the default's
    ADR x9, Lp_wolfpanic
    str w0, [x9, #GPN_TAG]
.macro TYPES list, names
    ADR x0, \list
    ADR x1, \names
    bl _ai_types
.endm
    TYPES Ltl_prey, Ltn_prey
    TYPES Ltl_skeletons, Ltn_skeletons
    TYPES Ltl_turtle, Ltn_turtle
    TYPES Ltl_rabbit, Ltn_rabbit
    CSTR x0, "minecraft:carrot_on_a_stick"
    bl _item_find
    mov w9, #1
    ADR x10, Lstick
    stp w9, w0, [x10]
    bl Lmix_init
    bl Lrest_init
    LEAVE

; taglist(w0 tag index or -1, x1 TL*): the tag's ids as the list the shared goals take
Ltaglist:
    str wzr, [x1]
    tbz w0, #31, 1f
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    mov w0, #SEC_TAGS
    mov x1, #0
    bl _pack_sec
    ldr w9, [sp, #16]
    add x9, x0, w9, uxtw #4         ; TG_SIZE
    ldp w10, w11, [x9, #TG_FIRST]
    stp w10, w11, [sp, #16]
    mov w0, #SEC_TAGIDS
    mov x1, #0
    bl _pack_sec
    ldp w10, w11, [sp, #16]
    ldr x1, [sp, #24]
    add x0, x0, w10, uxtw #2
    mov w9, #(TEMPTN-1)
    cmp w11, w9
    csel w11, w11, w9, lo
    str w11, [x1], #4
2:  cbz w11, 3f
    ldr w9, [x0], #4
    str w9, [x1], #4
    sub w11, w11, #1
    b 2b
3:  ldp x29, x30, [sp], #32
    ret

; tagor(w0 registry, x1 name or NULL) -> tag index or -1
Ltagor:
    cbz x1, 1f
    b _tag_find
1:  mov w0, #-1
    ret

; dyeof(w0 item) -> colour 0..15 or -1
Ldyeof:
    cbz w0, 2f
    ADR x9, Ldyeitem
    mov w10, #0
1:  ldr w11, [x9, w10, uxtw #2]
    cmp w11, w0
    b.eq 3f
    add w10, w10, #1
    cmp w10, #16
    b.lo 1b
2:  mov w10, #-1
3:  mov w0, w10
    ret

; mix_init(): Lmix[a*16+b] = colour of the first shapeless two-item recipe that takes dye a and dye b
; and makes a dye (DyeColor.findColorMixInRecipes, crafting/dye_mix.rs), else 0xff.
Lmix_init:
    ENTER 16
    ADR x0, Lmix
    mov w1, #0xff
    mov x2, #256
    bl _memset
    mov w0, #SEC_RECIPES
    mov x1, sp
    bl _pack_sec
    mov x19, x0
    ldr x20, [sp]
    add x20, x19, x20
    mov w0, #SEC_RECDATA
    mov x1, #0
    bl _pack_sec
    mov x21, x0
1:  add x9, x19, #RC_SIZE
    cmp x9, x20
    b.hi 9f
    ldrb w9, [x19, #RC_TYPE]
    ldrb w10, [x19, #RC_NING]
    cmp w9, #RT_SHAPELESS
    b.ne 8f
    cmp w10, #2
    b.ne 8f
    ldr w0, [x19, #RC_RESULT]
    bl Ldyeof
    tbnz w0, #31, 8f
    mov w22, w0
    ldr w9, [x19, #RC_ING]
    add x9, x21, w9, uxtw #2
    ldp w23, w24, [x9]              ; the two ingredients
    mov w25, #0                     ; colour a
2:  mov w26, #0                     ; colour b
3:  ADR x27, Ldyeitem
    ldr w1, [x27, w25, uxtw #2]
    mov w0, w23
    bl Lingr
    mov w28, w0
    ldr w1, [x27, w26, uxtw #2]
    mov w0, w24
    bl Lingr
    and w0, w0, w28
    cbz w0, 5f
    ADR x9, Lmix
    add w10, w26, w25, lsl #4
    add w11, w25, w26, lsl #4
    ldrb w12, [x9, w10, uxtw]
    cmp w12, #0xff
    b.ne 5f
    strb w22, [x9, w10, uxtw]       ; a shapeless recipe takes them either way round
    strb w22, [x9, w11, uxtw]
5:  add w26, w26, #1
    cmp w26, #16
    b.lo 3b
    add w25, w25, #1
    cmp w25, #16
    b.lo 2b
8:  add x19, x19, #RC_SIZE
    b 1b
9:  LEAVE

; ingr(w0 ingredient word, w1 item, x21 SEC_RECDATA) -> 1 if the ingredient takes the item
Lingr:
    cbz w0, 8f
    tbz w0, #31, 1f
    and w0, w0, #0x7fffffff
    b _tag_has
1:  add x9, x21, w0, uxtw #2
    ldr w10, [x9], #4
2:  cbz w10, 8f
    ldr w11, [x9], #4
    sub w10, w10, #1
    cmp w11, w1
    b.ne 2b
    mov w0, #1
    ret
8:  mov w0, #0
    ret

; ---------------------------------------------------------------- small helpers
; _passive_owns(w0 entity type) -> 1 when this module runs that type
FN _passive_owns
    ADR x10, Lspec
    mov w11, #SP_N
1:  ldr w12, [x10, #S_TYPE]
    add x10, x10, #S_SIZE
    cmp w12, w0
    b.eq 2f
    subs w11, w11, #1
    b.ne 1b
    mov w0, #0
    ret
2:  mov w0, #1
    ret

; _passive_new(EN*) -> x0 the entity: what the type's constructor does, once. Safe to repeat. Draws
; from the entity's random as vanilla's constructor does (a chicken's egg timer).
FN _passive_new
    ldrb w9, [x0, #P_SPEC]
    cbz w9, 1f
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    ldr w9, [x0, #EN_TYPE]
    ADR x10, Lspec
    mov w20, #0
2:  ldr w11, [x10, #S_TYPE]
    cmp w11, w9
    b.eq 3f
    add x10, x10, #S_SIZE
    add w20, w20, #1
    cmp w20, #SP_N
    b.lo 2b
    CSTR x0, "passive: entity type is not an animal"
    bl _rt_panic
3:  movi v0.2d, #0
    STPO q0, q0, x19, EN_DATA0
    str d0, [x19, #EN_DATA0+32]
    stp q0, q0, [x19, #EN_EXTRA]
    stp q0, q0, [x19, #EN_EXTRA+32]
    str q0, [x19, #EN_EXTRA+64]
    add w9, w20, #1
    strb w9, [x19, #P_SPEC]
    ldr w9, [x10, #S_SNDDEF]
    strb w9, [x19, #P_SND]
    ; collars start out red
    mov w9, #14
    ldr w11, [x10, #S_FLAGS]
    tst w11, #SF1_PET
    csel w9, w9, wzr, ne
    strb w9, [x19, #P_COLOR]
    ADR x9, Laispec
    ldr x1, [x9, w20, uxtw #3]
    cbz x1, 31f
    mov x0, x19
    bl _ai_new
    ldr x9, [x19, #EN_AI]
    cbz x9, 31f
    ldr d0, [x9, #AI_SPEEDATTR]         ; a speed of 0.7 is the attribute's own default, a double (cod, salmon, bat, squid ...)
    fcvt s1, d0
    fmov w10, s1
    MOV32 w11, 0x3f333333
    cmp w10, w11
    b.ne 31f
    mov x0, x19
    mov x9, #0x6666666666666666
    movk x9, #0x3fe6, lsl #48           ; 0.7
    fmov d0, x9
    mov w1, #0
    bl _gc_attr_mob
    ldr x9, [x19, #EN_AI]
    str d0, [x9, #AI_SPEEDATTR]
31: str wzr, [x19, #EN_SPEED]           ; LivingEntity.speed is 0 until something sets it: a fish gains speed from there
    cmp w20, #SP_CHICKEN
    b.ne 4f
    bl Legg_reset_x19
4:  bl Lrest_new
    cmp w20, #SP_CAT                ; an unfinalized cat is black, a salmon medium
    b.eq 5f
    cmp w20, #SP_SALMON
    b.ne 6f
5:  mov w9, #1
    strb w9, [x19, #P_VAR]
6:  mov x0, x19
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; egg_reset(x19 EN*): next egg in 6000..11999 ticks, from the chicken's own random
Legg_reset_x19:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x19, #EN_RNG
    mov w1, #6000
    bl _lr_bound
    mov w9, #6000
    add w0, w0, w9
    str w0, [x19, #U_EGG]
    ldp x29, x30, [sp], #16
    ret

; sound(EN*, w1 K_*) -> w0 sound id or -1 (finalize.rs variant_sound)
Lsound:
    ldrb w9, [x0, #P_SPEC]
    sub w9, w9, #1
    ldrb w10, [x0, #P_SND]
    ldr w11, [x0, #P_AGE]
    tbz w11, #31, 1f
    mov w10, #SET_BABY
1:  add w9, w10, w9, lsl #3
    mov w10, #K_N
    madd w9, w9, w10, w1
    ADR x10, Lsnd
    ldr w0, [x10, w9, uxtw #2]
    ret

; _passive_footstep(EN*) -> w0 its footstep, -1 none (mobstep.s)
FN _passive_footstep
    ldrb w9, [x0, #P_SPEC]
    mov w1, #K_STEP
    cbnz w9, Lsound
    mov w0, #-1
    ret

; play(EN*, w1 sound id, s0 volume, s1 pitch): at the entity's feet. -1 plays nothing.
Lplay:
    tbnz w1, #31, 1f
    fmov s3, s0
    fmov s4, s1
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    ldr x0, [x0, #EN_LEVEL]
    b _lvl_sound
1:  ret

; pitch(EN*) -> s0: LivingEntity.getVoicePitch, two draws of the entity's random
Lpitch:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    add x0, x0, #EN_RNG
    bl _lr_float
    str s0, [sp, #24]
    add x0, x19, #EN_RNG
    bl _lr_float
    ldr s1, [sp, #24]
    fsub s0, s1, s0
    MOV32 w9, 0x3e4ccccd            ; 0.2f
    fmov s1, w9
    fmul s0, s0, s1
    fmov s1, #1.0
    fmov s2, #1.5
    ldr w9, [x19, #P_AGE]
    cmp w9, #0
    fcsel s1, s2, s1, lt
    fadd s0, s0, s1
    ldrb w9, [x19, #P_SPEC]
    cmp w9, #SP_BAT+1
    b.ne 1f
    MOV32 w9, 0x3f733333            ; 0.95f
    fmov s1, w9
    fmul s0, s0, s1
1:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _passive_voice(EN*, w1 K_*): the sound at the species' volume and a drawn pitch (Mob.makeSound)
FN _passive_voice
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    bl Lsound
    tbnz w0, #31, 1f                ; no such sound: no pitch is drawn either
    mov w20, w0
    mov x0, x19
    bl Lpitch
    fmov s1, s0
    ROW x9, x19
    ldr s0, [x9, #S_VOLUME]
    mov x0, x19
    mov w1, w20
    bl Lplay
1:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; event(EN*, w1 entity event): tells the renderer, if it listens
Levent:
    adrp x9, _passive_event_fn@PAGE
    ldr x9, [x9, _passive_event_fn@PAGEOFF]
    cbz x9, 1f
    br x9
1:  ret

; canageup(EN*) -> w0: a baby no golden dandelion holds back
Lcanageup:
    ldr w9, [x0, #P_AGE]
    ldr w10, [x0, #P_BITS]
    lsr w0, w9, #31
    tst w10, #PB_LOCKED
    csel w0, wzr, w0, ne
    ret

; _passive_set_age(EN*, w1 age): AgeableMob.setAge. Keeps the baby flag, the size and the AI in step.
FN _passive_set_age
    str w1, [x0, #P_AGE]
    ROW x9, x0
    ldr w10, [x9, #S_FLAGS]
    tbz w10, #0, Lsync
    ldr w10, [x0, #EN_FLAGS]
    lsr w11, w10, #7                ; EF2_BABY
    eor w11, w11, w1, lsr #31
    tbz w11, #0, Lsync              ; no change of size
    eor w10, w10, #EF2_BABY
    str w10, [x0, #EN_FLAGS]
    ldp s0, s1, [x9, #S_W]
    ldr s2, [x9, #S_EYE]
    tbz w1, #31, 1f
    ldp s0, s1, [x9, #S_BABYW]
    ldr s2, [x9, #S_BABYE]
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _ent_set_size
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
; sync(EN*): what the shared goals read: age, love, tame, sitting, eye height. Leaf, keeps x0.
Lsync:
    ldr x12, [x0, #EN_AI]
    cbz x12, 1f
    ldr w10, [x0, #P_AGE]
    ldr w11, [x0, #P_LOVE]
    str w10, [x12, #AI_GROWTH]
    str w11, [x12, #AI_INLOVE]
    ROW x9, x0
    ldr s0, [x9, #S_EYE]
    ldr s1, [x9, #S_BABYE]
    ldr w11, [x0, #EN_FLAGS]
    tst w11, #EF2_BABY
    fcsel s0, s1, s0, ne
    ldrb w11, [x0, #P_SPEC]
    cmp w11, #SP_VILLAGER+1         ; a sleeper's eye lies low
    b.ne 21f
    ldr s0, [x0, #E_EYE]
21: cmp w11, #SP_SALMON+1           ; a salmon's eye goes with its size
    b.eq 2f
    str s0, [x12, #AI_EYE]
2:  cmp w11, #SP_HORSE+1            ; every horse has its own speed
    b.ne 3f
    ldr d0, [x0, #U_SPEED]
    fcmp d0, #0.0
    b.eq 3f
    stp x30, x1, [sp, #-16]!
    mov w1, #0                      ; what /attribute did to it
    bl _gc_attr_mob
    ldp x30, x1, [sp], #16
    str d0, [x12, #AI_SPEEDATTR]
3:
    ldr w10, [x0, #P_BITS]
    ldr w11, [x12, #AI_FLAGS]
    bic w11, w11, #(AIF_TAME | AIF_SITTING)
    tst w10, #PB_TAME
    orr w13, w11, #AIF_TAME
    csel w11, w13, w11, ne
    tst w10, #PB_SIT
    orr w13, w11, #AIF_SITTING
    csel w11, w13, w11, ne
    str w11, [x12, #AI_FLAGS]
1:  ret

; _passive_food(EN*, w1 item) -> w0 1 when it eats that
FN _passive_food
    ROW x9, x0
    ldr w0, [x9, #S_FOOD]
    b Lbiometag

; animal_land_cat.s has the real one: without it no cat comes to its sleeping owner
.section __DATA,__fallback
.p2align 3
    .quad 0
.globl _gl_cat_relax
.weak_definition _gl_cat_relax
_gl_cat_relax:
    .quad Lnorelax, 0, 0, 0, 0, 0, 0, Lnorelax_n
.section __TEXT,__cstring,cstring_literals
Lnorelax_n: .asciz "_gl_cat_relax"
.text
.p2align 2
Lnorelax:
    mov w0, #0
    ret

; mount.s and animal_land.s have the real ones: without them nobody rides, and nothing else flies
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.irp f, _mount_ridden, _mount_player, _mount_anim, _mount_taken, _land_flies
    .globl \f
    .weak_definition \f
\f:
.endr
    mov w0, #0
    ret
.text
.p2align 2

; _passive_age_up(EN*, w1 seconds, w2 forced): AgeableMob.ageUp
FN _passive_age_up
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    ldr w20, [x0, #P_AGE]
    mov w9, #20
    madd w1, w1, w9, w20
    cmp w1, #0
    csel w1, w1, wzr, lt            ; min(age + 20 s, 0)
    cbz w2, 1f
    ldr w9, [x0, #P_FORCED]
    sub w10, w1, w20
    add w9, w9, w10
    str w9, [x0, #P_FORCED]
    ldr w9, [x0, #P_FTIMER]
    cbnz w9, 1f
    mov w9, #40
    str w9, [x0, #P_FTIMER]
1:  bl _passive_set_age
    ldr w9, [x19, #P_AGE]
    cbnz w9, 2f
    mov x0, x19                     ; grown up: the forced share becomes a breeding pause
    ldr w1, [x19, #P_FORCED]
    bl _passive_set_age
2:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- ageing and love, every tick
; draws(x19 EN*, w1 n): n doubles of the entity's random, for particles nobody shows yet
Ldraws:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x20, [sp, #16]
    mov w20, w1
1:  add x0, x19, #EN_RNG
    bl _lr_double
    subs w20, w20, #1
    b.ne 1b
    ldr x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _passive_age_step(EN*): AgeableMob.aiStep and Animal.aiStep (ai.rs ageable_animal_step). Growing,
; the breeding pause and love, with the particle draws in vanilla's order.
FN _passive_age_step
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    LDPO w9, w10, x0, P_AGE       ; age, love
    LDPO w11, w12, x0, P_FTIMER   ; forced, lock timer
    orr w9, w9, w10
    orr w9, w9, w11
    orr w9, w9, w12
    cbz w9, 9f
    cmp w11, #0
    b.le 2f
    tst w11, #3
    b.ne 1f
    mov w1, #3
    bl Ldraws
1:  ldr w9, [x19, #P_FTIMER]
    sub w9, w9, #1
    str w9, [x19, #P_FTIMER]
2:  ROW x9, x19
    ldr w20, [x9, #S_FLAGS]
    tbz w20, #0, 6f
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 4f
    mov x0, x19
    bl Lcanageup
    ldr w1, [x19, #P_AGE]
    cbz w0, 3f
    add w1, w1, #1
    mov x0, x19
    bl _passive_set_age
    b 4f
3:  cmp w1, #0
    b.le 4f
    sub w1, w1, #1
    str w1, [x19, #P_AGE]
4:  ldr w9, [x19, #P_LOCKT]
    cmp w9, #0
    b.le 6f
    tbnz w9, #0, 5f
    mov w1, #3
    bl Ldraws
5:  ldr w9, [x19, #P_LOCKT]
    sub w9, w9, #1
    str w9, [x19, #P_LOCKT]
6:  ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 9f
    LDPO w9, w10, x19, P_AGE
    cmp w9, #0
    csel w10, w10, wzr, eq
    cmp w10, #0
    b.le 8f
    sub w10, w10, #1
    str w10, [x19, #P_LOVE]
    mov w11, #10
    udiv w12, w10, w11
    msub w12, w12, w11, w10
    cbnz w12, 9f
    mov w20, #3                     ; a heart: its speed, then its place
7:  add x0, x19, #EN_RNG
    bl _lr_gauss
    subs w20, w20, #1
    b.ne 7b
    mov w1, #3
    bl Ldraws
    b 9f
8:  str w10, [x19, #P_LOVE]
9:  mov x0, x19
    bl Lsync
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _passive_takes_food(EN*) -> 1 if its food breeds or grows it now (ai.rs takes_food)
FN _passive_takes_food
    LDPO w9, w10, x0, P_AGE
    cbnz w9, Lcanageup
    cmp w10, #0
    cset w0, le
    ret

; feed(EN*) -> 1 if it took its food: a baby grows a tenth of what is left, an adult falls in love
; for 600 ticks (ai.rs feed_animal). Plays the eating sound of a pig or cat.
Lfeed:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl _passive_takes_food
    cbz w0, 9f
    ldr w9, [x19, #P_AGE]
    cbz w9, 1f
    neg w9, w9
    mov w10, #20
    sdiv w9, w9, w10
    scvtf s0, w9
    MOV32 w10, 0x3dcccccd           ; 0.1f
    fmov s1, w10
    fmul s0, s0, s1
    fcvtzs w1, s0
    mov x0, x19
    mov w2, #1
    bl _passive_age_up
    b 2f
1:  mov w9, #600
    str w9, [x19, #P_LOVE]
    ADR x9, _passive_player_uuid
    ldp x10, x11, [x9]
    STPO x10, x11, x19, P_CAUSE
    ldr w9, [x19, #P_BITS]
    orr w9, w9, #PB_CAUSE
    str w9, [x19, #P_BITS]
2:  mov x0, x19
    bl Lsync
    bl Leatsound
    ldr w9, [x19, #P_LOVE]
    cmp w9, #0
    b.le 3f
    mov x0, x19
    mov w1, #18
    bl Levent
3:  mov w0, #1
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; eatsound(EN*): a pig's voice, a cat's plain sound, silence for the rest
Leatsound:
    ldrb w9, [x0, #P_SPEC]
    mov w1, #K_EAT
    cmp w9, #SP_PIG+1
    b.eq _passive_voice
    cmp w9, #SP_CAT+1
    b.ne 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl Lsound
    mov w1, w0
    ldr x0, [sp, #16]
    fmov s0, #1.0
    fmov s1, #1.0
    ldp x29, x30, [sp], #32
    b Lplay
1:  ret

; ---------------------------------------------------------------- the player's click
; _passive_interact(EN*, SK *held or NULL, LVL*) -> PR_*:
;   0 pass on, 1 used: swing, 2 consumed: swing and take one item, 3 swapped: swing, take one item
;   and hand over _passive_give, 4 tool: swing and wear the held tool by one, 5 the click ends without
;   a swing. The caller leaves a creative player's stack alone.
; Order of game/mobs/creatures/mod.rs interact_mob: golden dandelion, sheep, species, food.
FN _passive_interact
    ENTER 48
    mov x19, x0
    mov x20, x1                     ; the held stack
    mov x21, x2
    bl _passive_new
    mov w22, #0                     ; its item, 0 for an empty hand
    cbz x20, 1f
    ldr w9, [x20, #SK_COUNT]
    cmp w9, #0
    b.le 1f
    ldr w22, [x20, #SK_ITEM]
1:  ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, Lpass
    ROW x23, x19
    ldrb w24, [x19, #P_SPEC]
    sub w24, w24, #1

    ; golden dandelion on a baby: growth stops, or starts again from the beginning
    ID w9, I_GOLDEN
    cmp w22, w9
    b.ne 3f
    ldr w9, [x19, #P_AGE]
    tbz w9, #31, 3f
    ldr w9, [x19, #P_LOCKT]
    cbnz w9, 3f
    ID w0, I_TNOLOCK
    tbnz w0, #31, 2f
    ldr w1, [x19, #EN_TYPE]
    bl _tag_has
    cbnz w0, 3f
2:  ldr w25, [x19, #P_BITS]
    eor w25, w25, #PB_LOCKED
    str w25, [x19, #P_BITS]
    mov x0, x19
    mov w1, #-24000
    bl _passive_set_age
    mov w9, #40
    str w9, [x19, #P_LOCKT]
    ID w1, I_SNDUNLOCK
    tst w25, #PB_LOCKED
    b.eq 21f
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_PERSIST
    str w9, [x19, #EN_FLAGS]
    ID w1, I_SNDLOCK
21: tbnz w1, #31, Lconsumed
    ldp d0, d1, [x19, #EN_POS]      ; from the middle of its block
    ldr d2, [x19, #EN_POS+16]
    frintm d0, d0
    frintm d1, d1
    frintm d2, d2
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    mov x0, x21
    fmov s3, #1.0
    fmov s4, #1.0
    bl _lvl_sound
    b Lconsumed

3:  cmp w24, #SP_SHEEP
    b.eq Lclick_sheep
    cmp w24, #SP_COW
    b.eq Lclick_cow
    cmp w24, #SP_WOLF
    b.eq Lclick_wolf
    cmp w24, #SP_CAT
    b.eq Lclick_cat
    cmp w24, #SP_HORSE
    b.eq Lclick_horse
    cmp w24, #SP_COD
    b.eq Lclick_fish
    cmp w24, #SP_SALMON
    b.eq Lclick_fish
    cmp w24, #SP_GOLEM
    b.eq Lclick_golem

    ; Animal.mobInteract: its food. A click with food it does not want still ends here.
Lclick_food:
    cbz w22, Lpass
    ldr w9, [x23, #S_FLAGS]
    tbz w9, #1, Lpass
    ldr w0, [x23, #S_FOOD]
    tbnz w0, #31, Lpass
    mov w1, w22
    bl _tag_has
    cbz w0, Lpass
    mov x0, x19
    bl Lfeed
    cbnz w0, Lconsumed
    mov w0, #PR_HANDLED
    LEAVE
Lpass:
    mov w0, #PR_PASS
    LEAVE
Lconsumed:
    mov w0, #PR_CONSUMED
    LEAVE

Lused:
    mov w0, #PR_USED
    LEAVE

; petclick(x19 EN*, w22 item, x23 row, w0 collar tag): w25 = it is this player's, w26 = the item is
; its food, w27 = the collar colour of the held dye or -1
Lpetclick:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w1, w22
    bl Lbiometag
    mov w27, #-1
    cbz w0, 1f
    mov w0, w22
    bl Ldyeof
    mov w27, w0
1:  mov x0, x19
    bl Lmine
    cset w25, eq
    mov w26, #0
    cbz w22, 2f
    ldr w0, [x23, #S_FOOD]
    mov w1, w22
    bl Lbiometag
    mov w26, w0
2:  ldp x29, x30, [sp], #16
    ret

; petheal(x19 EN*, w22 item, w0 factor): the food's nutrition times factor, up to its full health
Lpetheal:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str w0, [sp, #16]
    mov w0, w22
    bl _item_rec
    ldrh w9, [x0, #IT_FOOD]
    mov w10, #1
    cbz w9, 1f
    str w9, [sp, #20]
    mov w0, #SEC_FOODS
    mov x1, #0
    bl _pack_sec
    ldr w9, [sp, #20]
    mov w10, #FD_SIZE
    umaddl x9, w9, w10, x0
    ldr w10, [x9, #FD_NUTRITION]
1:  ldr w9, [sp, #16]
    mul w9, w9, w10
    scvtf s0, w9
    bl Lheal
    ldp x29, x30, [sp], #32
    ret
; heal(x19 EN*, s0 amount)
Lheal:
    ldp s1, s2, [x19, #EN_HEALTH]
    fadd s0, s1, s0
    fminnm s0, s0, s2
    str s0, [x19, #EN_HEALTH]
    ret
; hurt(x19 EN*) -> flags mi when it has less than full health
Lbelow:
    ldp s1, s2, [x19, #EN_HEALTH]
    fcmp s1, s2
    ret

; tame(x19 EN*, w0 1 when it worked): it belongs to the player and sits down
Lbefriend:
    ldr w9, [x19, #P_BITS]
    mov w10, #(PB_OWNED | PB_SIT)
    orr w9, w9, w10
    str w9, [x19, #P_BITS]
    ADR x9, _passive_player_uuid
    ldp x10, x11, [x9]
    STPO x10, x11, x19, P_OWNER
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x19
    mov w1, #1
    bl _passive_set_tame
    mov w0, #TR_TAME_ANIMAL
    mov x1, x19
    bl _adv_entity
    ldp x29, x30, [sp], #16
    ret

; the owner tells it to sit down or get up
Ltoggle:
    ldr w9, [x19, #P_BITS]
    eor w9, w9, #PB_SIT
    bic w10, w9, #PB_SITPOSE
    tst w9, #PB_SIT
    csel w9, w9, w10, ne
    str w9, [x19, #P_BITS]
    cmp w24, #SP_WOLF
    b.ne 1f
    ldr x9, [x19, #EN_AI]           ; a wolf stops at once and lets go of its target
    cbz x9, 1f
    ldr w10, [x9, #AI_FLAGS]
    bic w10, w10, #AIF_JUMPING
    str w10, [x9, #AI_FLAGS]
    mov x0, x19
    bl _nav_stop
    mov x0, x19
    mov x1, #0
    bl _ai_set_target
1:  mov x0, x19
    bl Lsync
    b Lused

; Wolf.mobInteract. Wolf armor is left out.
Lclick_wolf:
    ID w0, I_TCOLLARW
    bl Lpetclick
    ldr w9, [x19, #P_BITS]
    tbz w9, #1, 3f
    cbz w26, 1f
    bl Lbelow
    b.pl 1f
    mov w0, #2                      ; anyone may feed a hurt one: twice the nutrition
    bl Lpetheal
    b Lconsumed
1:  cbz w25, Lclick_food
    tbz w27, #31, Lcollar
2:  cbz w26, Ltoggle                ; food goes to breeding and growing first
    mov x0, x19
    bl _passive_takes_food
    cbz w0, Ltoggle
    b Lclick_food
3:  ID w9, I_BONE                   ; a bone tames a wild, calm one, one time in three
    cmp w22, w9
    b.ne Lclick_food
    ldr w9, [x19, #P_ANGER]
    cmp w9, #0
    b.gt Lclick_food
    add x0, x19, #EN_RNG
    mov w1, #3
    bl _lr_bound
    mov w1, #6
    cbnz w0, 4f
    bl Lbefriend
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_PERSIST
    str w9, [x19, #EN_FLAGS]
    mov x0, x19
    bl _nav_stop
    mov x0, x19
    mov x1, #0
    bl _ai_set_target
    mov x0, x19
    bl Lsync
    mov w1, #7
4:  mov x0, x19
    bl Levent
    b Lconsumed

; the owner's dye: another colour is used up; its own colour does nothing to a wolf, a cat sits down
Lcollar:
    ldrb w9, [x19, #P_COLOR]
    cmp w9, w27
    b.eq 1f
    strb w27, [x19, #P_COLOR]
    ldr w9, [x19, #EN_FLAGS]
    orr w10, w9, #EF2_PERSIST
    cmp w24, #SP_CAT
    csel w9, w10, w9, eq
    str w9, [x19, #EN_FLAGS]
    mov x0, x19
    ID w1, I_SNDDYE
    fmov s0, #1.0
    fmov s1, #1.0
    bl Lplay
    b Lconsumed
1:  cmp w24, #SP_CAT
    b.eq 2b
    b Lclick_food

; Cat.mobInteract
Lclick_cat:
    ID w0, I_TCOLLARC
    bl Lpetclick
    ldr w9, [x19, #P_BITS]
    tbz w9, #1, 3f
    cbz w25, Lclick_food
    tbnz w27, #31, 1f
    ldrb w9, [x19, #P_COLOR]
    cmp w9, w27
    b.ne Lcollar
1:  cbz w26, Ltoggle
    bl Lbelow
    b.pl 2b
    mov w0, #1
    bl Lpetheal
    mov x0, x19
    bl Leatsound
    b Lconsumed
3:  cbz w26, Lclick_food            ; food tames a stray, one time in three
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_PERSIST
    str w9, [x19, #EN_FLAGS]
    add x0, x19, #EN_RNG
    mov w1, #3
    bl _lr_bound
    mov w28, #6
    cbnz w0, 4f
    bl Lbefriend
    mov x0, x19
    bl Lsync
    mov w28, #7
4:  mov x0, x19
    bl Leatsound
    mov x0, x19
    mov w1, w28
    bl Levent
    b Lconsumed

Lclick_cow:
    ID w9, I_BUCKET
    cmp w22, w9
    b.ne Lclick_food
    ldr w9, [x19, #P_AGE]
    tbnz w9, #31, Lclick_food
    ADR x9, _passive_give
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
    ID w10, I_MILK
    mov w11, #1
    stp w10, w11, [x9]
    mov x0, x19
    ID w1, I_SNDMILK
    fmov s0, #1.0
    fmov s1, #1.0
    bl Lplay
    mov w0, #PR_SWAPPED
    LEAVE

Lclick_sheep:
    cbz w22, Lpass
    ldr w25, [x19, #P_BITS]
    ID w9, I_SHEARS
    cmp w22, w9
    b.eq 4f
    ; dye: only on wool, and only a new colour is used up (sheep_dye.rs)
    ID w0, I_TWOOL
    tbnz w0, #31, Lclick_food
    mov w1, w22
    bl _tag_has
    cbz w0, Lclick_food
    tbnz w25, #0, Lclick_food
    mov w0, w22
    bl Ldyeof
    tbnz w0, #31, Lended
    ldrb w9, [x19, #P_COLOR]
    cmp w9, w0
    b.eq Lended
    strb w0, [x19, #P_COLOR]
    mov x0, x19
    ID w1, I_SNDDYE
    fmov s0, #1.0
    fmov s1, #1.0
    bl Lplay
    b Lconsumed
Lended:
    mov w0, #PR_HANDLED
    LEAVE
4:  tbnz w25, #0, Lended            ; shears on a shorn sheep or a lamb do nothing
    ldr w9, [x19, #P_AGE]
    tbnz w9, #31, Lended
    mov x0, x19
    bl _passive_shear
    mov w0, #PR_TOOL
    LEAVE

; _passive_try_shear(EN*, fn(name) -> XR*) -> 1 if a dispenser sheared a sheep.
; Check its type and wool before asking for the world's sequence.
FN _passive_try_shear
    ADR x9, Lspec
    ldr w9, [x9, #S_SIZE*SP_SHEEP + S_TYPE]
    ldr w10, [x0, #EN_TYPE]
    cmp w9, w10
    b.ne 8f
    ldr w9, [x0, #P_BITS]
    tst w9, #PB_SHEARED
    b.ne 8f
    ldr w9, [x0, #P_AGE]
    tbnz w9, #31, 8f
    b Lshear
8:  mov w0, #0
    ret

; _passive_shear(EN *sheep): Sheep.shear for a player's click (game/mobs/creatures/mod.rs). One to three
; wool of its colour (what loot table shearing/sheep/<colour> gives), each thrown a little on its own, all
; from the level's random. A dispenser draws elsewhere (dispenser.rs shear_mob): the count from the random
; sequence of shearing/sheep, the throw from the sheep's own random.
FN _passive_shear
    mov x1, #0
Lshear:
    ENTER 48
    mov x19, x0
    mov x22, x1
    bl _passive_new
    ldr x20, [x19, #EN_LEVEL]
    ID w1, I_SNDSHEAR
    mov x0, x19
    fmov s0, #1.0
    fmov s1, #1.0
    bl Lplay
    ldr w9, [x19, #P_BITS]
    orr w9, w9, #PB_SHEARED
    str w9, [x19, #P_BITS]
    cbnz x22, 3f
    add x23, x20, #LVL_RNG
    mov x0, x23
    mov w1, #3
    bl _lr_bound
    b 4f
3:  CSTR x0, "minecraft:shearing/sheep"      ; all colours use the parent's sequence for 1..3 rolls
    blr x22
    mov w1, #3
    bl _xr_bound
    add x23, x19, #EN_RNG
4:  add w21, w0, #1
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
    ldrb w9, [x19, #P_COLOR]
    ADR x10, Lwoolitem
    ldr w9, [x10, w9, uxtw #2]
    mov w10, #1
    stp w9, w10, [sp]
    MOV64 x9, 0x3fb999999999999a    ; 0.1
    fmov d14, x9
    MOV64 x9, 0x3fa999999999999a    ; 0.05
    fmov d15, x9
    cbz x22, 1f
    fcvt s14, d14
    fcvt s15, d15
    b 5f
1:  bl Lspread
    fcvt d0, s0
    fmul d8, d0, d14
    mov x0, x23
    bl _lr_float
    fcvt d9, s0
    fmul d9, d9, d15
    bl Lspread
    fcvt d0, s0
    fmul d10, d0, d14
5:  mov x0, x20
    mov x1, sp
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fmov d3, #1.0
    fadd d1, d1, d3
    bl _ent_drop
    cbz x0, 2f
    cbz x22, 6f
    mov x24, x0                     ; dispenser.rs draws only after a successful drop, and multiplies as f32
    bl Lspread
    fmul s8, s0, s14
    fcvt d8, s8
    mov x0, x23
    bl _lr_float
    fmul s9, s0, s15
    fcvt d9, s9
    bl Lspread
    fmul s10, s0, s14
    fcvt d10, s10
    mov x0, x24
6:  ldp d0, d1, [x0, #EN_VEL]
    ldr d2, [x0, #EN_VEL+16]
    fadd d0, d0, d8
    fadd d1, d1, d9
    fadd d2, d2, d10
    stp d0, d1, [x0, #EN_VEL]
    str d2, [x0, #EN_VEL+16]
    mov w9, #10
    str w9, [x0, #EN_PICKUP]
2:  subs w21, w21, #1
    b.eq 7f
    cbnz x22, 5b
    b 1b
7:  mov w0, #1
    LEAVE
; spread(x23 LR*) -> s0 = f - f, subtracted as floats
Lspread:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    mov x0, x23
    bl _lr_float
    str s0, [sp, #16]
    mov x0, x23
    bl _lr_float
    ldr s1, [sp, #16]
    fsub s0, s1, s0
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- chicken
; _passive_chicken_step(EN*): Chicken.aiStep: the wings, the slow fall and the egg (farm.rs)
FN _passive_chicken_step
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    ldr w20, [x0, #EN_FLAGS]
    ldr s0, [x0, #U_FLAP]
    ldr s1, [x0, #U_SPREAD]
    ldr s2, [x0, #U_FLAPPING]
    str s0, [x0, #U_FLAPO]
    str s1, [x0, #U_SPREADO]
    ; the spread falls by 0.3 on the ground and rises by 1.2 in the air, within 0..1
    MOV32 w9, 0x3e99999a            ; 0.3f
    fmov s3, w9
    fmov s4, #-1.0
    fmov s5, #4.0
    tst w20, #EF2_GROUND
    fcsel s4, s4, s5, ne
    fmul s4, s4, s3
    fadd s1, s1, s4
    fmov s5, wzr
    fmaxnm s1, s1, s5
    fmov s6, #1.0
    fminnm s1, s1, s6
    b.ne 1f
    fcmp s2, s6
    fcsel s2, s6, s2, mi
1:  MOV32 w9, 0x3f666666            ; 0.9f
    fmov s4, w9
    fmul s2, s2, s4
    fadd s4, s2, s2
    fadd s0, s0, s4
    str s0, [x0, #U_FLAP]
    str s1, [x0, #U_SPREAD]
    str s2, [x0, #U_FLAPPING]
    ; in the air it falls at 0.6 of the speed
    tbnz w20, #1, 2f
    ldr d0, [x0, #EN_VEL+8]
    fcmp d0, #0.0
    b.pl 2f
    MOV64 x9, 0x3fe3333333333333    ; 0.6
    fmov d1, x9
    fmul d0, d0, d1
    str d0, [x0, #EN_VEL+8]
2:  ; the egg
    tbz w20, #0, 9f
    ldr w9, [x0, #P_AGE]
    tbnz w9, #31, 9f
    ldr w9, [x0, #P_BITS]
    tst w9, #PB_JOCKEY
    b.ne 9f
    ldr w9, [x0, #U_EGG]
    sub w9, w9, #1
    str w9, [x0, #U_EGG]
    cmp w9, #0
    b.gt 9f
    bl Lpitch                       ; an adult's pitch: (f - f) * 0.2 + 1
    str s0, [sp, #32]
    mov x0, x19
    bl Llay
    bl Legg_reset_x19
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; lay(EN*, s0 pitch): the egg of its variant (gameplay/chicken_lay), and the sound if it dropped
Llay:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    str x19, [sp, #16]
    str s0, [sp, #24]
    mov x19, x0
    ldrb w9, [x0, #P_VAR]
    cmp w9, #2
    b.hi 1f
    ADR x10, Lids
    ldr w9, [x10, w9, uxtw #2]      ; I_EGG is 0
    mov w10, #1
    stp w9, w10, [sp, #32]
    stp xzr, xzr, [sp, #40]
    str xzr, [sp, #56]
    ldr x0, [x19, #EN_LEVEL]
    add x1, sp, #32
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl _ent_drop
    cbz x0, 1f
    mov x0, x19
    ID w1, I_SNDEGG
    fmov s0, #1.0
    ldr s1, [sp, #24]
    bl Lplay
1:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #64
    ret

; ---------------------------------------------------------------- sheep and grass
; EatBlockGoal's body (goals.rs EatBlock), without the goal bookkeeping. It holds MOVE, LOOK, JUMP.
; blockat(x19 EN*, w0 dy) -> w0 block id at its feet block + dy
Lblockat:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x20, [sp, #16]
    mov w20, w0
    ldr d0, [x19, #EN_POS]
    fcvtms w1, d0
    ldr d0, [x19, #EN_POS+8]
    fcvtms w2, d0
    add w2, w2, w20
    ldr d0, [x19, #EN_POS+16]
    fcvtms w3, d0
    ldr x0, [x19, #EN_LEVEL]
    bl _lvl_get
    bl _st_rec
    ldrh w0, [x0, #ST_BLOCK]
    ldr x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; edible(x19 EN*) -> w0: 0 nothing to eat, 1 a plant at its feet, 2 grass below
Ledible:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, #0
    bl Lblockat
    mov w1, w0
    ID w0, I_TGRASS
    tbnz w0, #31, 1f
    bl _tag_has
    cbnz w0, 2f
1:  mov w0, #-1
    bl Lblockat
    ID w9, I_GRASSB
    cmp w0, w9
    cset w0, eq
    lsl w0, w0, #1
2:  ldp x29, x30, [sp], #16
    ret

; _passive_graze_try(EN*) -> 1 to start eating. One chance in 500 per full goal tick, 25 for a lamb.
FN _passive_graze_try
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr w9, [x0, #P_AGE]
    mov w1, #500
    mov w10, #25
    cmp w9, #0
    csel w1, w10, w1, lt
    add x0, x0, #EN_RNG
    bl _lr_bound
    cbnz w0, 1f
    bl Ledible
    cmp w0, #0
    cset w0, ne
    b 2f
1:  mov w0, #0
2:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _passive_graze_start(EN*): 20 goal ticks, 40 game ticks. The caller stops the navigation.
FN _passive_graze_start
    mov w9, #20
    str w9, [x0, #U_EAT]
    mov w9, #40
    str w9, [x0, #U_EATANIM]
    mov w1, #10
    b Levent

; _passive_graze_tick(EN*) -> goal ticks left; the goal goes on while that is above 0. With two left it
; bites: the plant breaks without a drop or the grass block turns to dirt, unless mob griefing is off,
; and the wool grows back either way.
FN _passive_graze_tick
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    ldr w9, [x0, #U_EAT]
    subs w9, w9, #1
    csel w9, w9, wzr, gt
    str w9, [x0, #U_EAT]
    cmp w9, #2
    b.ne 9f
    bl Ledible
    mov w20, w0
    cbz w20, 9f
    ADR x9, _passive_mob_griefing
    ldr w9, [x9]
    cbz w9, 3f
    ldr d0, [x19, #EN_POS]
    fcvtms w1, d0
    ldr d0, [x19, #EN_POS+8]
    fcvtms w2, d0
    ldr d0, [x19, #EN_POS+16]
    fcvtms w3, d0
    ldr x0, [x19, #EN_LEVEL]
    cmp w20, #1
    b.eq 1f
    sub w2, w2, #1
1:  stp w1, w2, [sp, #-32]!
    str w3, [sp, #8]
    bl _lvl_get                     ; the break effect of what is there now: event 2001
    str w0, [sp, #12]
    mov w5, w0
    ldp w2, w3, [sp]
    ldr w4, [sp, #8]
    mov w1, #2001
    ldr x0, [x19, #EN_LEVEL]
    bl _lvl_event
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    mov w4, #0
    mov w5, #UPD_ALL
    cmp w20, #1
    b.eq 2f
    ID w4, I_DIRT
    mov w5, #UPD_CLIENTS
2:  ldr x0, [x19, #EN_LEVEL]
    bl _lvl_set
    add sp, sp, #32
3:  mov x0, x19
    bl _passive_ate
9:  ldr w0, [x19, #U_EAT]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _passive_ate(EN *sheep): the wool is back, a lamb grows by a minute (ai.rs ate)
FN _passive_ate
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov x2, x0                          ; Mob.ate: heard by sculk sensors
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    ldr x0, [x0, #EN_LEVEL]
    mov w1, #GE_eat
    mov x3, #0
    mov w4, #-1
    bl _ge_post
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    ldr w9, [x0, #P_BITS]
    bic w9, w9, #PB_SHEARED
    str w9, [x0, #P_BITS]
    ldr w10, [x0, #P_AGE]
    tbz w10, #31, 1f
    tst w9, #PB_LOCKED
    b.ne 1f
    mov w1, #60
    mov w2, #0
    b _passive_age_up
1:  ret

; ---------------------------------------------------------------- breeding
; dyemix(LVL*, w1 a, w2 b) -> colour: the recipe's, else one of the two by the level's coin
Ldyemix:
    ADR x9, Lmix
    add w10, w2, w1, lsl #4
    ldrb w9, [x9, w10, uxtw]
    cmp w9, #0xff
    b.eq 1f
    mov w0, w9
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp w1, w2, [sp, #16]
    add x0, x0, #LVL_RNG
    bl _lr_bool
    ldp w1, w2, [sp, #16]
    cmp w0, #0
    csel w0, w1, w2, ne
    ldp x29, x30, [sp], #32
    ret

; offspring(x0 LR*, d0 a, d1 b, d2 min, d3 max) -> d0: AbstractHorse.createOffspringAttribute
Loffspring:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    stp d8, d9, [sp, #16]
    stp d10, d11, [sp, #32]
    stp d12, d13, [sp, #48]
    str x19, [sp, #64]
    mov x19, x0
    fmov d10, d2
    fmov d11, d3
    fmaxnm d8, d0, d2
    fminnm d8, d8, d3
    fmaxnm d9, d1, d2
    fminnm d9, d9, d3
    bl _lr_double
    fmov d12, d0
    mov x0, x19
    bl _lr_double
    fadd d12, d12, d0
    mov x0, x19
    bl _lr_double
    fadd d12, d12, d0
    fmov d1, #3.0
    fdiv d12, d12, d1
    fmov d1, #0.5
    fsub d12, d12, d1               ; quality -0.5..0.5
    MOV64 x9, 0x3fc3333333333333    ; 0.15
    fmov d2, x9
    fsub d3, d11, d10
    fmul d2, d2, d3                 ; margin
    fsub d3, d8, d9
    fabs d3, d3
    fadd d2, d2, d2
    fadd d2, d3, d2                 ; range
    fadd d0, d8, d9
    fmov d1, #2.0
    fdiv d0, d0, d1
    fmul d2, d2, d12
    fadd d0, d0, d2
    fcmp d0, d11                    ; outside the limits it bounces back in
    b.le 1f
    fsub d1, d0, d11
    fsub d0, d11, d1
    b 2f
1:  fcmp d0, d10
    b.pl 2f
    fsub d1, d10, d0
    fadd d0, d10, d1
2:  ldp d8, d9, [sp, #16]
    ldp d10, d11, [sp, #32]
    ldp d12, d13, [sp, #48]
    ldr x19, [sp, #64]
    ldp x29, x30, [sp], #80
    ret

; _passive_breed(EN *parent, EN *partner) -> EN *child or NULL. The end of BreedGoal and
; Animal.spawnChildFromBreeding. The parent's random draws, in order: a horse's coat, markings and
; three attributes, or the coin for the coat, a wolf's voice, and 1 to 7 experience; sheep and rabbits
; draw the experience last. Wool, collars and a fresh rabbit coat come from the level's random.
FN _passive_breed
    ENTER 64
    mov x19, x0
    mov x20, x1
    bl _passive_credit
    str w0, [sp, #48]
    mov x0, x19
    ldr x21, [x0, #EN_LEVEL]
    ldrb w22, [x0, #P_SPEC]
    sub w22, w22, #1
    ldrb w23, [x0, #P_VAR]          ; w23 child's variant, w24 second variant, w25 colour
    mov w24, #0
    mov w25, #-1
    mov w26, #-1                    ; experience, -1 while not drawn
    cmp w22, #SP_HORSE
    b.eq Lbreed_horse
    cmp w22, #SP_SHEEP
    b.eq 3f
    cmp w22, #SP_RABBIT
    b.eq Lbreed_rabbit
    add x0, x19, #EN_RNG
    bl _lr_bool
    ldrb w9, [x20, #P_VAR]
    cmp w0, #0
    csel w23, w23, w9, ne
    cmp w22, #SP_WOLF
    b.ne 1f
    add x0, x19, #EN_RNG            ; the pup's voice
    mov w1, #7
    bl _lr_bound
    mov w24, w0
1:  bl Lbreed_xp
    b 3f

Lbreed_horse:
    add x0, x19, #EN_RNG
    mov w1, #9
    bl _lr_bound
    cmp w0, #4
    b.lo 11f
    ldrb w23, [x20, #P_VAR]
    cmp w0, #8
    b.lo 11f
    add x0, x19, #EN_RNG
    mov w1, #7
    bl _lr_bound
    mov w23, w0
11: add x0, x19, #EN_RNG
    mov w1, #5
    bl _lr_bound
    ldrb w24, [x19, #P_VAR2]
    cmp w0, #2
    b.lo 12f
    ldrb w24, [x20, #P_VAR2]
    cmp w0, #4
    b.lo 12f
    add x0, x19, #EN_RNG
    mov w1, #5
    bl _lr_bound
    mov w24, w0
12: ldr s0, [x19, #EN_MAXHP]
    fcvt d0, s0
    ldr s1, [x20, #EN_MAXHP]
    fcvt d1, s1
    fmov d2, #15.0
    fmov d3, #30.0
    add x0, x19, #EN_RNG
    bl Loffspring
    fcvt s8, d0
    ldr d0, [x19, #U_JUMP]
    ldr d1, [x20, #U_JUMP]
    MOV64 x9, 0x3fd999999999999a    ; 0.4
    fmov d2, x9
    fmov d3, #1.0
    add x0, x19, #EN_RNG
    bl Loffspring
    fmov d9, d0
    ldr d0, [x19, #U_SPEED]
    ldr d1, [x20, #U_SPEED]
    MOV64 x9, 0x3fbccccccccccccd    ; 0.1125
    fmov d2, x9
    MOV64 x9, 0x3fd599999999999a    ; 0.3375
    fmov d3, x9
    add x0, x19, #EN_RNG
    bl Loffspring
    fmov d10, d0
    bl Lbreed_xp
    b 3f

Lbreed_rabbit:
    mov x0, x19
    bl Lbiomeof
    mov w1, w0
    add x0, x21, #LVL_RNG
    bl Lrabbit_fresh
    mov w24, w0
    add x0, x19, #EN_RNG
    mov w1, #20
    bl _lr_bound
    cbnz w0, 2f
    mov w23, w24
    b 3f
2:  add x0, x19, #EN_RNG
    bl _lr_bool
    ldrb w9, [x20, #P_VAR]
    cmp w0, #0
    csel w23, w9, w23, ne           ; here the coin means the partner's

3:  ; wool and collars mix, by recipe or by the level's coin
    cmp w22, #SP_SHEEP
    b.eq 4f
    cmp w22, #SP_WOLF
    ccmp w22, #SP_CAT, #4, ne
    b.ne 5f
    ldr w9, [x19, #P_BITS]
    tst w9, #PB_TAME
    b.eq 5f
4:  mov x0, x21
    ldrb w1, [x19, #P_COLOR]
    ldrb w2, [x20, #P_COLOR]
    bl Ldyemix
    mov w25, w0
5:  tbz w26, #31, 6f
    bl Lbreed_xp
6:  ; both rest for 6000 ticks, and nobody fed them any more
    mov w9, #6000
    STPO w9, wzr, x19, P_AGE
    STPO w9, wzr, x20, P_AGE
    ldr w9, [x19, #P_BITS]
    bic w9, w9, #PB_CAUSE
    str w9, [x19, #P_BITS]
    ldr w9, [x20, #P_BITS]
    bic w9, w9, #PB_CAUSE
    str w9, [x20, #P_BITS]
    mov x0, x19
    bl Lsync
    mov x0, x20
    bl Lsync
    mov x0, x19
    mov w1, #18
    bl Levent
    ; the experience appears before the child
    cmp w26, #0
    b.le 7f
    adrp x9, _passive_orb_fn@PAGE
    ldr x9, [x9, _passive_orb_fn@PAGEOFF]
    cbz x9, 7f
    mov x0, x21
    mov w1, w26
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    blr x9
7:  ; the baby stands where its parent does, looking south
    mov x0, x21
    ldr w1, [x19, #EN_TYPE]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    bl _ent_spawn
    mov x27, x0
    cbz x27, 99f
    bl _passive_new
    movi v0.2d, #0
    STPO q0, q0, x27, EN_YAW        ; all eight angles
    strb w23, [x27, #P_VAR]
    tbnz w25, #31, 8f
    strb w25, [x27, #P_COLOR]
8:  cmp w22, #SP_HORSE
    b.ne 9f
    strb w24, [x27, #P_VAR2]
    str s8, [x27, #EN_MAXHP]
    str s8, [x27, #EN_HEALTH]
    str d9, [x27, #U_JUMP]
    str d10, [x27, #U_SPEED]
    ldr w9, [x27, #P_BITS]
    orr w9, w9, #PB_BRED
    str w9, [x27, #P_BITS]
9:  cmp w22, #SP_WOLF
    b.ne 10f
    strb w24, [x27, #P_SND]
10: ldr w28, [x19, #P_BITS]         ; a tame parent's owner has the baby too
    tst w28, #PB_TAME
    b.eq 11f
    cmp w22, #SP_HORSE              ; a foal is not
    b.eq 11f
    mov x0, x27
    mov w1, #1
    bl _passive_set_tame
    LDPO x9, x10, x19, P_OWNER
    STPO x9, x10, x27, P_OWNER
    ldr w9, [x27, #P_BITS]
    and w10, w28, #PB_OWNED
    orr w9, w9, w10
    str w9, [x27, #P_BITS]
11: mov x0, x27
    mov w1, #-24000
    bl _passive_set_age
    ldr w9, [sp, #48]
    cbz w9, 99f
    mov x0, x19
    mov x1, x20
    mov x2, x27
    bl _adv_bred
99: mov x0, x27
    LEAVE
; _passive_credit(EN *parent, EN *partner) -> w0 1: the local player fed them: who fed the parent counts, else who fed the partner
; (breeding_credit). Asked before they rest, which forgets it. Leaf, x9-x12
FN _passive_credit
    ldr w9, [x0, #P_BITS]
    add x10, x0, #P_CAUSE
    tst w9, #PB_CAUSE
    b.ne 1f
    ldr w9, [x1, #P_BITS]
    add x10, x1, #P_CAUSE
    tst w9, #PB_CAUSE
    b.ne 1f
    mov w0, #0
    ret
1:  ldp x11, x12, [x10]
    ADR x9, _passive_player_uuid
    ldp x9, x10, [x9]
    cmp x9, x11
    ccmp x10, x12, #0, eq
    cset w0, eq
    ret
; breed_xp(x19 EN*) -> w26 = 1..7, or 0 without a draw when mob drops are off
Lbreed_xp:
    ADR x9, _passive_mob_drops
    ldr w26, [x9]
    cbz w26, 1f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x19, #EN_RNG
    mov w1, #7
    bl _lr_bound
    add w26, w0, #1
    ldp x29, x30, [sp], #16
1:  ret

; _passive_set_tame(EN*, w1 tame): a tame wolf has 40 health, a wild one 8 (tame.rs set_tame)
FN _passive_set_tame
    ldr w9, [x0, #P_BITS]
    bic w9, w9, #PB_TAME
    cmp w1, #0
    mov w10, #PB_TAME
    csel w10, w10, wzr, ne
    orr w9, w9, w10
    str w9, [x0, #P_BITS]
    ldrb w9, [x0, #P_SPEC]
    cmp w9, #SP_WOLF+1
    b.ne 2f
    fmov s0, #8.0
    cbz w1, 1f
    MOV32 w9, 0x42200000            ; 40.0f, and it heals fully
    fmov s0, w9
    str s0, [x0, #EN_HEALTH]
1:  str s0, [x0, #EN_MAXHP]
    ldr s1, [x0, #EN_HEALTH]
    fminnm s1, s1, s0
    str s1, [x0, #EN_HEALTH]
2:  ret

; ---------------------------------------------------------------- spawning
; biomeof(EN*) -> biome id at its feet block, or -1
Lbiomeof:
    adrp x9, _passive_biome_fn@PAGE
    ldr x9, [x9, _passive_biome_fn@PAGEOFF]
    cbz x9, 1f
    ldr d0, [x0, #EN_POS]
    fcvtms w1, d0
    ldr d0, [x0, #EN_POS+8]
    fcvtms w2, d0
    ldr d0, [x0, #EN_POS+16]
    fcvtms w3, d0
    ldr x0, [x0, #EN_LEVEL]
    br x9
1:  mov w0, #-1
    ret

; biometag(w0 tag, w1 biome) -> 1 or 0; an unknown tag or biome is 0
Lbiometag:
    orr w9, w0, w1
    tbnz w9, #31, 1f
    b _tag_has
1:  mov w0, #0
    ret

; rabbit_fresh(LR*, w1 biome) -> variant (rabbit.rs random_variant). Always one draw.
Lrabbit_fresh:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov w19, w1
    mov w1, #100
    bl _lr_bound
    mov w20, w0
    ID w0, I_TWHITER
    mov w1, w19
    bl Lbiometag
    cbz w0, 1f
    cmp w20, #80
    mov w0, #1
    mov w9, #3
    csel w0, w0, w9, lo
    b 3f
1:  ID w0, I_TGOLDR
    mov w1, w19
    bl Lbiometag
    cbz w0, 2f
    mov w0, #4
    b 3f
2:  mov w0, #2
    cmp w20, #90
    mov w9, #5
    csel w0, w9, w0, lo
    cmp w20, #50
    csel w0, wzr, w0, lo
3:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _passive_sheep_color(LR*, w1 climate 0 temperate, 1 warm, 2 cold) -> colour (farm.rs sheep_color)
FN _passive_sheep_color
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    ADR x20, Lwool
    add x20, x20, w1, uxtw #3
    mov w1, #100
    bl _lr_bound
    mov w9, #0
1:  ldrb w10, [x20, w9, uxtw]       ; colours with weights 5, 5, 5, 3
    mov w11, #5
    cmp w9, #3
    mov w12, #3
    csel w11, w12, w11, eq
    cmp w0, w11
    b.lo 3f
    sub w0, w0, w11
    add w9, w9, #1
    cmp w9, #4
    b.lo 1b
    mov x0, x19
    mov w1, #500
    bl _lr_bound
    ldrb w10, [x20, #4]
    mov w9, #499
    cmp w0, w9
    mov w9, #6                      ; pink, once in 500
    csel w10, w10, w9, lo
3:  mov w0, w10
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
Lwool:
    .byte 15, 7, 8, 12, 0, 0, 0, 0
    .byte 7, 8, 0, 15, 12, 0, 0, 0
    .byte 8, 7, 0, 12, 15, 0, 0, 0
    .p2align 2

; pick(x20 LVL*, x1 bytes, w2 n) -> one of n bytes by the level's random. One draw even for n = 1.
Lpick:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    add x0, x20, #LVL_RNG
    mov w1, w2
    bl _lr_bound
    ldr x1, [sp, #16]
    ldrb w0, [x1, w0, uxtw]
    ldp x29, x30, [sp], #32
    ret

; customServerAiStep of a villager: villager.s
Lvillager_step:
    ADR x9, _passive_villager_fn
    ldr x9, [x9]
    cbz x9, 1f
    br x9
1:  ret

; _passive_finalize(EN*, LVL*, w2 reason): Mob.finalizeSpawn of a lone animal
FN _passive_finalize
    mov x3, #0
    b _passive_finalize_g

; _passive_finalize_g(EN*, LVL*, w2 reason, x3 group of 32 bytes or NULL): the same for a member of a
; pack. The caller zeroes the group before the first member and passes it to each. Draws from the
; level's random in the order of mobs/finalize.rs. The reason is not used by these species.
FN _passive_finalize_g
    ENTER 48
    mov x19, x0
    mov x20, x1
    mov x21, x3
    cbnz x21, 1f
    mov x21, sp
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
1:  bl _passive_new
    ROW x23, x19
    ldrb w22, [x19, #P_SPEC]
    sub w22, w22, #1
    mov x0, x19
    bl Lbiomeof
    mov w24, w0
    ; babies: 5 in 100 after the first, unless the species says otherwise below
    ldr w25, [x21, #PG_KIND]
    cbnz w25, 2f
    mov w9, #1
    stp w9, w9, [x21, #PG_KIND]
    MOV32 w9, 0x3d4ccccd            ; 0.05f
    str w9, [x21, #PG_CHANCE]
2:  adr x9, Lfin
    ldrsw x10, [x9, w22, uxtw #2]
    add x9, x9, x10
    br x9
Lfin:
    .long Lfin_farm-Lfin, Lfin_farm-Lfin, Lfin_sheep-Lfin, Lfin_farm-Lfin
    .long Lfin_wolf-Lfin, Lfin_cat-Lfin, Lfin_rabbit-Lfin, Lfin_age-Lfin
    .long Lfin_mob-Lfin, Lfin_salmon-Lfin, Lfin_mob-Lfin, Lfin_horse-Lfin
    .long Lfin_villager-Lfin, Lfin_mob-Lfin

Lfin_farm:                          ; coat by biome, a voice, then the age
    mov w25, #0                     ; candidates at [sp,#32], cold before warm
    ID w0, I_TCOLD
    mov w1, w24
    bl Lbiometag
    cbz w0, 3f
    mov w9, #2
    strb w9, [sp, #32]
    mov w25, #1
3:  ID w0, I_TWARM
    mov w1, w24
    bl Lbiometag
    cbz w0, 4f
    mov w9, #1
    add x10, sp, #32
    strb w9, [x10, w25, uxtw]
    add w25, w25, #1
4:  cbnz w25, 5f
    strb wzr, [sp, #32]
    mov w25, #1
5:  add x1, sp, #32
    mov w2, w25
    bl Lpick
    strb w0, [x19, #P_VAR]
    bl Lfin_voice
    b Lfin_age

Lfin_sheep:
    ID w0, I_TWARM
    mov w1, w24
    bl Lbiometag
    mov w25, w0
    cbnz w25, 6f
    ID w0, I_TCOLD
    mov w1, w24
    bl Lbiometag
    lsl w25, w0, #1
6:  add x0, x20, #LVL_RNG
    mov w1, w25
    bl _passive_sheep_color
    strb w0, [x19, #P_COLOR]
    b Lfin_age

Lfin_wolf:                          ; one coat for the pack, never pups
    ldr w0, [x21, #PG_VAR]
    cbnz w25, 10f
    str wzr, [x21, #PG_BABIES]
    mov w25, #0
    mov w26, #0
    ADR x27, Lwolfsel
    ADR x28, Lwolfcond
7:  ldr w9, [x28, w26, uxtw #2]
    ldr w10, [x27, #4]
    cbz w10, 8f
    mov w0, w9
    mov w1, w24
    bl Lbiometag
    b 9f
8:  cmp w9, w24
    ccmp w24, #0, #8, eq            ; the same biome, and a known one
    cset w0, ge
9:  cbz w0, 91f
    ldr w9, [x27]
    add x10, sp, #32
    strb w9, [x10, w25, uxtw]
    add w25, w25, #1
91: add x27, x27, #16
    add w26, w26, #1
    cmp w26, #NWOLFSEL
    b.lo 7b
    cbnz w25, 92f
    strb wzr, [sp, #32]             ; pale everywhere else
    mov w25, #1
92: add x1, sp, #32
    mov w2, w25
    bl Lpick
    str w0, [x21, #PG_VAR]
10: strb w0, [x19, #P_VAR]
    bl Lfin_voice
    b Lfin_age

Lfin_cat:                           ; the age first
    bl Lageable
    ldr x9, [x20, #LVL_DAYTIME]
    mov w10, #24000
    sdiv x9, x9, x10
    ADR x1, Lcatsel
    mov w2, #11
    tst x9, #7                      ; all black only under a full moon
    b.eq 11f
    add x1, x1, #1
    mov w2, #10
11: bl Lpick
    strb w0, [x19, #P_VAR]
    bl Lfin_voice
    LEAVE

Lfin_rabbit:                        ; drawn every time, but the pack shares the first one's
    add x0, x20, #LVL_RNG
    mov w1, w24
    bl Lrabbit_fresh
    cbnz w25, 12f
    str w0, [x21, #PG_VAR]
    fmov s0, #1.0
    str s0, [x21, #PG_CHANCE]
12: ldr w0, [x21, #PG_VAR]
    strb w0, [x19, #P_VAR]
    b Lfin_age

Lfin_salmon:                        ; its size, from its own random: 30 small, 50 medium, 15 large
    add x0, x19, #EN_RNG
    mov w1, #95
    bl _lr_bound
    cmp w0, #30
    cset w9, hs
    cmp w0, #80
    cinc w9, w9, hs
    strb w9, [x19, #P_VAR]
    mov x0, x19
    bl _passive_salmon_size
    b Lfin_mob

Lfin_villager:
    str wzr, [x21, #PG_BABIES]
    ADR x9, _passive_villager_fn
    ldr x9, [x9, #8]
    cbz x9, 1f
    mov x0, x19
    mov w1, w24
    blr x9
1:
    b Lfin_age

Lfin_horse:                         ; coat (shared), markings, health, speed, jump
    cbnz w25, 13f
    add x0, x20, #LVL_RNG
    mov w1, #7
    bl _lr_bound
    str w0, [x21, #PG_VAR]
13: ldr w0, [x21, #PG_VAR]
    strb w0, [x19, #P_VAR]
    add x0, x20, #LVL_RNG
    mov w1, #5
    bl _lr_bound
    strb w0, [x19, #P_VAR2]
    add x0, x20, #LVL_RNG
    mov w1, #8
    bl _lr_bound
    mov w25, w0
    add x0, x20, #LVL_RNG
    mov w1, #9
    bl _lr_bound
    add w0, w0, w25
    add w0, w0, #15
    scvtf s0, w0
    str s0, [x19, #EN_MAXHP]
    str s0, [x19, #EN_HEALTH]
    MOV32 w9, 0x3ee66666            ; 0.45f
    fmov s0, w9
    fcvt d8, s0
    MOV64 x9, 0x3fd3333333333333    ; 0.3
    fmov d9, x9
    bl Lthree
    fmov d0, #0.25
    fmul d8, d8, d0
    str d8, [x19, #U_SPEED]
    MOV32 w9, 0x3ecccccd            ; 0.4f
    fmov s0, w9
    fcvt d8, s0
    MOV64 x9, 0x3fc999999999999a    ; 0.2
    fmov d9, x9
    bl Lthree
    str d8, [x19, #U_JUMP]

Lfin_age:
    bl Lageable
    LEAVE
Lfin_mob:
    bl Lmobspawn
    LEAVE

; three(x20 LVL*): d8 += double * d9, three times
Lthree:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x25, [sp, #16]
    mov w25, #3
1:  add x0, x20, #LVL_RNG
    bl _lr_double
    fmul d0, d0, d9
    fadd d8, d8, d0
    subs w25, w25, #1
    b.ne 1b
    ldr x25, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; fin_voice(x19 EN*, x20 LVL*, x23 row): any sound variant
Lfin_voice:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x20, #LVL_RNG
    ldr w1, [x23, #S_NSND]
    bl _lr_bound
    strb w0, [x19, #P_SND]
    ldp x29, x30, [sp], #16
    ret

; ageable(x19 EN*, x20 LVL*, x21 group): AgeableMob.finalizeSpawn. Only a later member can be a baby.
Lageable:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w9, [x21, #PG_BABIES]
    ldr w10, [x21, #PG_SIZE]
    cbz w9, 1f
    cmp w10, #0
    b.le 1f
    add x0, x20, #LVL_RNG
    bl _lr_float
    ldr s1, [x21, #PG_CHANCE]
    fcmp s0, s1
    b.hi 1f
    mov x0, x19
    mov w1, #-24000
    bl _passive_set_age
1:  ldr w10, [x21, #PG_SIZE]
    add w10, w10, #1
    str w10, [x21, #PG_SIZE]
    ldp x29, x30, [sp], #16

; mobspawn(x19 EN*, x20 LVL*): Mob.finalizeSpawn: the follow range bonus and the left hand
Lmobspawn:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    add x0, x20, #LVL_RNG
    bl _lr_double
    str d0, [sp, #16]
    add x0, x20, #LVL_RNG
    bl _lr_double
    ldr d1, [sp, #16]
    fsub d0, d1, d0
    MOV64 x9, 0x3fbd66cf41f212d8    ; 0.11485000000000001
    fmov d1, x9
    fmul d0, d0, d1
    str d0, [x19, #P_FOLLOW]
    ldr x9, [x19, #EN_AI]           ; random_spawn_bonus, a share of the base
    cbz x9, 1f
    fmov d1, #1.0
    fadd d0, d1, d0
    ldr d1, [x9, #AI_FOLLOW]
    fmul d0, d1, d0
    str d0, [x9, #AI_FOLLOW]
1:
    add x0, x20, #LVL_RNG
    bl _lr_float
    MOV32 w9, 0x3d4ccccd            ; 0.05f
    fmov s1, w9
    ldr w9, [x19, #P_BITS]
    orr w10, w9, #PB_LEFT
    fcmp s0, s1
    csel w9, w10, w9, mi
    str w9, [x19, #P_BITS]
    ldp x29, x30, [sp], #32
    ret

; ================================================================ goals
; Priorities, speeds and order from mobs/farm.rs goals(). Every animal walks round fire (Animal's
; constructor: FIRE_IN_NEIGHBOR 16, FIRE -1).
.section __DATA,__const
.p2align 3
Laispec: .quad Lai_pig, Lai_cow, Lai_sheep, Lai_chicken, Lai_wolf, Lai_cat, Lai_rabbit, Lai_squid
    .quad Lai_fish, Lai_fish, Lai_bat, Lai_horse, Lai_villager, Lai_golem
.macro AISPEC goals, targets, flags, malus
    .quad \goals, \targets
    .long \flags, NAV_GROUND, MV_GROUND, LK_DEFAULT
    .space SP_MALUS - 32
    .quad \malus
    .space SP_SIZE - SP_MALUS - 8
.endm
; the same with hooks: customServerAiStep, move control, doHurtTarget
.macro AISPEC2 goals, targets, flags, malus, nav, move, custom=0, movefn=0, hurt=0
    .quad \goals, \targets
    .long \flags, \nav, \move, LK_DEFAULT
    .space SP_MALUS - 32
    .quad \malus, \hurt, 0, \custom, \movefn
    .space SP_SIZE - SP_MOVEFN - 8
.endm
Lai_wolf:    AISPEC2 Lg_wolf, Lt_wolf_ai, SPF_ANIMAL | SPF_FLOAT, Lm_wolf, NAV_GROUND, MV_GROUND, 0, 0, _passive_bite     ; without it a wolf cannot hurt the player
Lai_cat:     AISPEC2 Lg_cat, Lt_cat_ai, SPF_ANIMAL | SPF_FLOAT, Lm_animal, NAV_GROUND, MV_GROUND, Lcatmove
Lai_pig:     AISPEC Lg_pig, 0, SPF_ANIMAL | SPF_FLOAT, Lm_animal
Lai_cow:     AISPEC Lg_cow, 0, SPF_ANIMAL | SPF_FLOAT, Lm_animal
Lai_sheep:   AISPEC Lg_sheep, 0, SPF_ANIMAL | SPF_FLOAT, Lm_animal
Lai_chicken: AISPEC Lg_chicken, 0, SPF_ANIMAL | SPF_FLOAT, Lm_chicken
.macro MALUS type, cost
    .long \type
    .float \cost
.endm
Lm_animal:
    MALUS PT_NEARFIRE, 16.0
    MALUS PT_FIRE, -1.0
    .long -1, 0
Lm_wolf:
    MALUS PT_NEARFIRE, 16.0
    MALUS PT_FIRE, -1.0
    MALUS PT_POWDERSNOW, -1.0
    MALUS PT_ONPOWDERSNOW, -1.0
    .long -1, 0
Lm_chicken:
    MALUS PT_NEARFIRE, 16.0
    MALUS PT_FIRE, -1.0
    MALUS PT_WATER, 0.0
    .long -1, 0

.macro PSPEED name, v               ; a goal with only a speed, the rest vanilla's defaults
\name: .double \v
    .quad 0, 0, 0, 0
.endm
.macro PSTROLL name, v
\name: .double \v
    .long 0, GSTF_DRY
    .float 0.001
    .long 0
    .quad 0, 0
.endm
.macro PBREED name, v
\name: .double \v
    .quad 0, _passive_breed
.endm
.macro PTEMPT name, v, items
\name: .double \v
    .quad \items, 0
    .double 0
.endm
    PSPEED Lp_s125, 1.25
    PSPEED Lp_s200, 2.0
    PSPEED Lp_s140, 1.4
    PSPEED Lp_s110, 1.1
    PSTROLL Lp_stroll, 1.0
    PBREED Lp_breed, 1.0
    PTEMPT Lp_pigstick, 1.2, Lstick
    PTEMPT Lp_pigfood, 1.2, Ltempt+SP_PIG*TEMPTN*4
    PTEMPT Lp_cowfood, 1.25, Ltempt+SP_COW*TEMPTN*4
    PTEMPT Lp_sheepfood, 1.1, Ltempt+SP_SHEEP*TEMPTN*4
    PTEMPT Lp_chickenfood, 1.0, Ltempt+SP_CHICKEN*TEMPTN*4
Lp_look6: .float 6.0, 0
    .quad 0, 0
Lg_pig:
    GOAL 0, _gl_float
    GOAL 1, _gl_panic, Lp_s125
    GOAL 3, _gl_breed, Lp_breed
    GOAL 4, _gl_tempt, Lp_pigstick
    GOAL 4, _gl_tempt, Lp_pigfood
    GOAL 5, _gl_follow_parent, Lp_s110
    GOAL 6, _gl_stroll, Lp_stroll
    GOAL 7, _gl_look_player, Lp_look6
    GOAL 8, _gl_look_around
    GOALS_END
Lg_cow:
    GOAL 0, _gl_float
    GOAL 1, _gl_panic, Lp_s200
    GOAL 2, _gl_breed, Lp_breed
    GOAL 3, _gl_tempt, Lp_cowfood
    GOAL 4, _gl_follow_parent, Lp_s125
    GOAL 5, _gl_stroll, Lp_stroll
    GOAL 6, _gl_look_player, Lp_look6
    GOAL 7, _gl_look_around
    GOALS_END
Lg_sheep:
    GOAL 0, _gl_float
    GOAL 1, _gl_panic, Lp_s125
    GOAL 2, _gl_breed, Lp_breed
    GOAL 3, _gl_tempt, Lp_sheepfood
    GOAL 4, _gl_follow_parent, Lp_s110
    GOAL 5, _gl_graze
    GOAL 6, _gl_stroll, Lp_stroll
    GOAL 7, _gl_look_player, Lp_look6
    GOAL 8, _gl_look_around
    GOALS_END
Lg_chicken:
    GOAL 0, _gl_float
    GOAL 1, _gl_panic, Lp_s140
    GOAL 2, _gl_breed, Lp_breed
    GOAL 3, _gl_tempt, Lp_chickenfood
    GOAL 4, _gl_follow_parent, Lp_s110
    GOAL 5, _gl_stroll, Lp_stroll
    GOAL 6, _gl_look_player, Lp_look6
    GOAL 7, _gl_look_around
    GOALS_END
.text

; mobs/tame.rs register and register_cat. Left out: the wolf's fear of llamas and the cat on its
; sleeping owner.
.section __DATA,__const
.p2align 3
Ltn_prey:      .quad Le_sheep, Le_rabbit, Le_fox, 0
Ltn_skeletons: .quad Le_skeleton, Le_stray, Le_bogged, Le_witherskel, 0
Ltn_turtle:    .quad Le_turtle, 0
Ltn_rabbit:    .quad Le_rabbit, 0
.section __TEXT,__cstring,cstring_literals
Le_sheep: .asciz "minecraft:sheep"
Le_rabbit: .asciz "minecraft:rabbit"
Le_fox: .asciz "minecraft:fox"
Le_skeleton: .asciz "minecraft:skeleton"
Le_stray: .asciz "minecraft:stray"
Le_bogged: .asciz "minecraft:bogged"
Le_witherskel: .asciz "minecraft:wither_skeleton"
Le_turtle: .asciz "minecraft:turtle"
.data
.p2align 3
Lp_wolfpanic: .double 1.5
    .long 0, 0                      ; the tag is filled in at init
    .quad 0, 0
Ltl_prey: .space 16
Ltl_skeletons: .space 20
Ltl_turtle: .space 8
Ltl_rabbit: .space 8
.section __DATA,__const
.p2align 3
.macro PLOOK name, range
\name: .float \range, 0
    .quad 0, 0
.endm
.macro PFOLLOW name, v, start2, stop2
\name: .double \v, \start2, \stop2
.endm
; targets: flags, types, filter on a candidate, gate, and a test after the interval's draw
.macro PNEAR name, flags, types, filter=0, gate=0, when=0
\name: .long \flags, 0
    .quad \types, \filter, \gate, \when, 0, 0, 0
.endm
    PLOOK Lp_look8, 8.0
    PLOOK Lp_look10, 10.0
    PSPEED Lp_s150, 1.5
    PSPEED Lp_s100, 1.0
Lp_melee1: .double 1.0
    .long GMLF_FOLLOW, 0
    .quad 0, 0
Lp_leap4: .float 0.4, 0
Lp_leap3: .float 0.3, 0
    PFOLLOW Lp_wolfowner, 1.0, 100.0, 4.0
    PFOLLOW Lp_catowner, 1.0, 100.0, 25.0
Lp_wolfbreed: .double 1.0
    .quad Lwolfmate, _passive_breed
Lp_catbreed: .double 0.8
    .quad Lcatmate, _passive_breed
Lp_catstroll: .double 0.8
    .long 0, GSTF_DRY
    .float 1.0000001e-5
    .long 0
    .quad 0, 0
Lp_catfish: .double 0.6             ; shy, then trusting
    .quad Ltempt+SP_CAT*TEMPTN*4, 1
    .double 0
    .double 0.6
    .quad Ltempt+SP_CAT*TEMPTN*4, 0
    .double 0
Lp_lie: .double 1.1
    .long 8, 6, -2, 0
    .quad Llie_ok
Lp_seat: .double 0.8
    .long 8, 1, 0, 0
    .quad Lseat_ok
Lp_catavoid: .double 0.8, 1.33
    .float 16.0
    .long 1
    .quad 0, 0, Lwild
Lp_alert: .quad 1, 0, 0, 0
    PNEAR Lp_angry, GNTF_SEE | GNTF_PLAYER, 0, 0, 0, Langry_player
    PNEAR Lp_prey, GNTF_MOBS, Ltl_prey, 0, Lwild
    PNEAR Lp_turtle, GNTF_MOBS, Ltl_turtle, Llandbaby, Lwild
    PNEAR Lp_skeletons, GNTF_MOBS, Ltl_skeletons
    PNEAR Lp_rabbit, GNTF_MOBS, Ltl_rabbit, 0, Lwild
Lg_wolf:
    GOAL 1, _gl_float
    GOAL 1, _gl_tame_panic, Lp_wolfpanic
    GOAL 2, _gl_sit
    GOAL 4, _gl_leap, Lp_leap4
    GOAL 5, _gl_melee, Lp_melee1
    GOAL 6, _gl_follow_owner, Lp_wolfowner
    GOAL 7, _gl_breed, Lp_wolfbreed
    GOAL 8, _gl_stroll, Lp_stroll
    GOAL 9, _gl_beg
    GOAL 10, _gl_look_player, Lp_look8
    GOAL 10, _gl_look_around
    GOALS_END
Lt_wolf_ai:
    GOAL 1, _gl_owner_hurt_by
    GOAL 2, _gl_owner_hurt
    GOAL 3, _gl_hurt_by, Lp_alert
    GOAL 4, _gl_nearest, Lp_angry
    GOAL 5, _gl_nearest, Lp_prey
    GOAL 6, _gl_nearest, Lp_turtle
    GOAL 7, _gl_nearest, Lp_skeletons
    GOALS_END
Lg_cat:
    GOAL 1, _gl_float
    GOAL 1, _gl_tame_panic, Lp_s150
    GOAL 2, _gl_sit
    GOAL 3, _gl_cat_relax
    GOAL 4, _gl_cat_tempt, Lp_catfish
    GOAL 5, _gl_cat_lie, Lp_lie
    GOAL 6, _gl_follow_owner, Lp_catowner
    GOAL 7, _gl_cat_seat, Lp_seat
    GOAL 8, _gl_leap, Lp_leap3
    GOAL 9, _gl_stalk
    GOAL 10, _gl_breed, Lp_catbreed
    GOAL 11, _gl_stroll, Lp_catstroll
    GOAL 12, _gl_look_player, Lp_look10
    GOAL 4, _gl_avoid, Lp_catavoid
    GOALS_END
Lt_cat_ai:
    GOAL 1, _gl_nearest, Lp_rabbit
    GOAL 1, _gl_nearest, Lp_turtle
    GOALS_END
.text

; A sheep eats grass (EatBlockGoal). The body is in _passive_graze_*.
GOALDEF _gl_graze, GF_MOVE | GF_LOOK | GF_JUMP, _passive_graze_try, Lgz_cont, Lgz_start, Lgz_stop, _passive_graze_tick
Lgz_cont:
    ldr w0, [x0, #U_EAT]
    cmp w0, #0
    cset w0, gt
    ret
Lgz_start:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _passive_graze_start
    ldr x0, [sp, #16]
    bl _nav_stop
    ldp x29, x30, [sp], #32
    ret
Lgz_stop:
    str wzr, [x0, #U_EAT]
    ret

; ================================================================ pets: owner, sitting, following
; mobs/tame.rs. The local player is the only possible owner that is ever near.
; herepv(EN*) -> x9 PV* of the player if they are in its level, else 0. Leaf, keeps x0..x8.
Lherepv:
    ADR x12, _ai_player
    mov x9, #0
    ldr w10, [x12, #PV_FLAGS]
    tbz w10, #8, 1f                 ; TIF_PRESENT
    ldr x10, [x12, #PV_LEVEL]
    ldr x11, [x0, #EN_LEVEL]
    cmp x10, x11
    csel x9, x12, xzr, eq
1:  ret

; mine(EN*) -> Z set (eq) when it is tame and the local player owns it. Leaf, keeps x0..x9.
Lmine:
    ldr w10, [x0, #P_BITS]
    mov w11, #(PB_TAME | PB_OWNED)
    and w10, w10, w11
    cmp w10, w11
    b.ne 1f
    LDPO x10, x11, x0, P_OWNER
    ADR x12, _passive_player_uuid
    ldp x12, x13, [x12]
    cmp x10, x12
    ccmp x11, x13, #0, eq
1:  ret

; ownerpv(EN*) -> x9 PV* of its owner, 0 when it has none or they are elsewhere. Keeps x0..x8.
Lownerpv:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x9, #0
    bl Lmine
    b.ne 1f
    bl Lherepv
1:  ldp x29, x30, [sp], #16
    ret

; pdist(EN*, x9 PV*) -> d0 squared distance, feet to feet. Leaf, keeps the x registers.
Lpdist:
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    ldp d3, d4, [x9, #PV_POS]
    ldr d5, [x9, #PV_POS+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    ret

; stays(EN*, x9 owner PV*) -> w10 not 0 when it must not walk to its owner (unableToMoveToOwner). Keeps x0-x3 and x9
Lstays:
    stp x29, x30, [sp, #-48]!
    stp x0, x1, [sp, #16]
    stp x2, x9, [sp, #32]
    bl _lead_on                         ; a lead that still waits for its holder counts too
    mov w12, w0
    ldp x0, x1, [sp, #16]
    ldp x2, x9, [sp, #32]
    ldp x29, x30, [sp], #48
    ldr x10, [x0, #EN_AI]               ; isPassenger
    cbz x10, 1f
    ldr w10, [x10, #AI_FLAGS]
    and w10, w10, #AIF_SEATED
    orr w12, w12, w10
1:
    ldr w10, [x0, #P_BITS]
    and w10, w10, #PB_SIT
    ldr w11, [x9, #PV_FLAGS]
    and w11, w11, #TIF_SPECTATOR
    orr w10, w10, w11
    orr w10, w10, w12
    ret

; lookpv(x19 EN*, x20 PV*): looks at the player's eyes, 10 degrees a tick
Llookpv:
    ldr x9, [x19, #EN_AI]
    ldr d0, [x20, #PV_POS]
    ldr d1, [x20, #PV_EYEY]
    ldr d2, [x20, #PV_POS+16]
    fmov s3, #10.0
    ldr s4, [x9, #AI_HEADX]
    mov x0, x19
    b _ai_look_speed

; staterec(EN *x19, w1 x, w2 y, w3 z) -> x0 ST*, w1 the state
Lstaterec:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr x0, [x19, #EN_LEVEL]
    bl _lvl_get
    str w0, [sp, #16]
    bl _st_rec
    ldr w1, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _passive_teleport(EN*, const f64 owner[3]) -> 1 when it moved: TamableAnimal.teleportToAroundBlockPos.
; Ten tries: two draws of 7, a third of 3 when the spot is not too close.
FN _passive_teleport
    ENTER 64
    mov x19, x0
    ldp d0, d1, [x1]
    ldr d2, [x1, #16]
    fcvtms w20, d0
    fcvtms w21, d1
    fcvtms w22, d2
    mov w28, #10
1:  add x0, x19, #EN_RNG
    mov w1, #7
    bl _lr_bound
    sub w23, w0, #3
    add x0, x19, #EN_RNG
    mov w1, #7
    bl _lr_bound
    sub w25, w0, #3
    add w9, w23, #1                 ; both within -1..1: no
    add w10, w25, #1
    cmp w9, #3
    ccmp w10, #3, #2, lo
    b.lo 8f
    add x0, x19, #EN_RNG
    mov w1, #3
    bl _lr_bound
    sub w24, w0, #1
    add w23, w20, w23
    add w24, w21, w24
    add w25, w22, w25
    mov w1, w23                     ; solid ground that is not leaves
    sub w2, w24, #1
    mov w3, w25
    bl Lstaterec
    ldr w9, [x0, #ST_FLAGS]
    tbz w9, #1, 8f                  ; SF_FULLCOLL
    ldrh w1, [x0, #ST_BLOCK]
    ID w0, I_TLEAVES
    bl Lbiometag
    cbz w0, 2f
    mov x0, x19                     ; only what flies may stand on leaves
    bl _land_flies
    cbz w0, 8f
2:  mov w1, w23                     ; no fluid
    mov w2, w24
    mov w3, w25
    bl Lstaterec
    ldrb w9, [x0, #ST_FLUID]
    cbnz w9, 8f
    scvtf d8, w23                   ; and room for its box
    scvtf d9, w24
    scvtf d10, w25
    fmov d3, #0.5
    fadd d8, d8, d3
    fadd d10, d10, d3
    ldp s0, s1, [x19, #EN_WIDTH]
    fcvt d0, s0
    fcvt d1, s1
    fmul d0, d0, d3
    fsub d2, d8, d0
    fadd d3, d8, d0
    fsub d4, d10, d0
    fadd d5, d10, d0
    fadd d1, d9, d1
    stp d2, d9, [sp]
    stp d4, d3, [sp, #16]
    stp d1, d5, [sp, #32]
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    mov x2, #0
    mov w3, #1
    mov x4, #0
    bl _ent_boxes
    cbnz w0, 8f
    mov x0, x19
    fmov d0, d8
    fmov d1, d9
    fmov d2, d10
    bl _ent_set_pos
    stp d8, d9, [x19, #EN_PREV]     ; there at once, not a slide
    str d10, [x19, #EN_PREV+16]
    mov x0, x19
    bl _nav_stop
    mov w0, #1
    LEAVE
8:  subs w28, w28, #1
    b.ne 1b
    mov w0, #0
    LEAVE

; A goal that hands one of its functions to a shared goal. none: what to answer without one.
.macro DELEG goal, slot, none=1
    ADR x9, \goal
    ldr x9, [x9, #\slot]
    cbz x9, 98f
    br x9
98: mov w0, #\none
    ret
.endm

; Panic, but far from its owner it jumps to them first (TamableAnimalPanicGoal)
GOALDEF _gl_tame_panic, GF_MOVE, Ltp_use, Ltp_cont, Ltp_start, Ltp_stop, Ltp_tick
Ltp_use:
    DELEG _gl_panic, GL_USE
Ltp_cont:
    ADR x9, _gl_panic
    ldr x9, [x9, #GL_CONT]
    cbz x9, Ltp_use
    br x9
Ltp_start:
    DELEG _gl_panic, GL_START
Ltp_stop:
    DELEG _gl_panic, GL_STOP
Ltp_tick:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    stp x2, x3, [sp, #32]
    bl Lownerpv
    cbz x9, 1f
    bl Lstays
    cbnz w10, 1f
    bl Lpdist
    MOV64 x10, 0x4062000000000000   ; 144.0
    fmov d1, x10
    fcmp d0, d1
    b.lt 1f
    add x1, x9, #PV_POS
    bl _passive_teleport
1:  ldp x0, x1, [sp, #16]
    ldp x2, x3, [sp, #32]
    ldp x29, x30, [sp], #48
    DELEG _gl_panic, GL_TICK

; Sits while told to (SitWhenOrderedToGoal), unless its owner was just hurt nearby
GOALDEF _gl_sit, GF_JUMP | GF_MOVE, Lsit_use, Lsit_cont, Lsit_start, Lsit_stop
Lsit_use:
    ldr w10, [x0, #P_BITS]
    ldr w11, [x0, #EN_FLAGS]
    and w10, w10, #(PB_TAME | PB_SIT)
    cmp w10, #(PB_TAME | PB_SIT)
    b.ne 8f
    tbnz w11, #4, 8f                ; in water
    tbz w11, #1, 8f                 ; not on the ground
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lownerpv
    cbz x9, 1f
    bl Lpdist
    MOV64 x10, 0x4062000000000000
    fmov d1, x10
    fcmp d0, d1
    b.pl 1f
    ADR x0, _passive_owner
    add x0, x0, #OW_BY
    bl _ai_who
    cmp x0, #0
    cset w0, eq
    b 2f
1:  mov w0, #1
2:  ldp x29, x30, [sp], #16
    ret
8:  mov w0, #0
    ret
Lsit_cont:
    ldr w0, [x0, #P_BITS]
    ubfx w0, w0, #2, #1
    ret
Lsit_start:
    ldr w9, [x0, #P_BITS]
    orr w9, w9, #PB_SITPOSE
    str w9, [x0, #P_BITS]
    b _nav_stop
Lsit_stop:
    ldr w9, [x0, #P_BITS]
    bic w9, w9, #PB_SITPOSE
    str w9, [x0, #P_BITS]
    ret

; Walks to its owner, or appears next to them from 12 blocks on (FollowOwnerGoal).
; Params: speed, start and stop distance squared, all f64. State: i32 ticks to the next path.
.set FO_START2, 8
.set FO_STOP2, 16
GOALDEF _gl_follow_owner, GF_MOVE | GF_LOOK, Lfo_use, Lfo_cont, Lfo_start, Lfo_stop, Lfo_tick
Lfo_use:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lownerpv
    cbz x9, 1f
    bl Lstays
    cbnz w10, 1f
    bl Lpdist
    ldr d1, [x3, #FO_START2]
    fcmp d0, d1
    cset w0, ge
    b 2f
1:  mov w0, #0
2:  ldp x29, x30, [sp], #16
    ret
Lfo_cont:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x3, [sp, #16]
    bl _nav_done
    cbnz w0, 1f
    ldp x0, x3, [sp, #16]
    bl Lownerpv
    cbz x9, 1f
    bl Lstays
    cbnz w10, 1f
    bl Lpdist
    ldr d1, [x3, #FO_STOP2]
    fcmp d0, d1
    cset w0, gt
    b 2f
1:  mov w0, #0
2:  ldp x29, x30, [sp], #32
    ret
Lfo_start:
    str wzr, [x2]
    str wzr, [x1, #AI_MALUS + PT_WATER*4]
    ret
Lfo_stop:
    fmov s0, #8.0                   ; the water cost it was made with (path.rs PathType::malus)
    str s0, [x1, #AI_MALUS + PT_WATER*4]
    b _nav_stop
Lfo_tick:
    ENTER 16
    mov x19, x0
    mov x21, x2
    mov x22, x3
    bl Lownerpv
    cbz x9, 9f
    mov x20, x9
    bl Lpdist
    MOV64 x10, 0x4062000000000000
    fmov d1, x10
    fcmp d0, d1
    cset w23, ge
    cbnz w23, 1f
    bl Llookpv
1:  ldr w9, [x21]
    sub w9, w9, #1
    str w9, [x21]
    cmp w9, #0
    b.gt 9f
    mov w9, #5                      ; every 10 ticks, counted in goal ticks
    str w9, [x21]
    mov x0, x19
    cbz w23, 2f
    add x1, x20, #PV_POS
    bl _passive_teleport
    b 9f
2:  mov x1, #1
    mov w2, #0
    ldr d0, [x22]
    bl _nav_move_who
9:  LEAVE

; Attacks who hurt its owner, or whom its owner hurt (OwnerHurtByTargetGoal, OwnerHurtTargetGoal).
; State: i64 time of the fight it has already joined, i64 time of the one it wants, WH who.
GOALDEF _gl_owner_hurt_by, GF_TARGET, Loh_use_by, Loh_cont, Loh_start, Loh_stop
GOALDEF _gl_owner_hurt, GF_TARGET, Loh_use_hit, Loh_cont, Loh_start, Loh_stop
Loh_use_by:
    ADR x4, _passive_owner
    add x4, x4, #OW_BY
    b Loh_use
Loh_use_hit:
    ADR x4, _passive_owner
    add x4, x4, #OW_HIT
Loh_use:
    ENTER 16
    mov x19, x0
    mov x20, x2
    mov x21, x4
    ldr w9, [x0, #P_BITS]
    tbnz w9, #2, 8f                 ; told to sit
    bl Lownerpv
    cbz x9, 8f
    mov x0, x21
    bl _ai_who
    cbz x0, 8f
    ldr x22, [x21, #OW_BYT - OW_BY]
    ldr x9, [x20]
    cmp x9, x22
    b.eq 8f
    mov x23, x0
    mov x1, x0
    mov x0, x19
    bl _passive_wants
    cbz w0, 8f
    str x22, [x20, #8]
    add x0, x20, #16
    mov x1, x23
    bl _ai_remember
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
Loh_cont:
    b Ltarget_lives
Loh_start:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x2, [sp, #16]
    ldr x9, [x2, #8]
    str x9, [x2]
    add x0, x2, #16
    bl _ai_who
    mov x1, x0
    ldr x0, [sp, #16]
    bl _ai_set_target
    ldp x29, x30, [sp], #32
    ret
Loh_stop:
    mov x1, #0
    b _ai_set_target

; target_lives(EN*) -> w0: its target is there, alive and may be fought
Ltarget_lives:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    sub sp, sp, #TI_SIZE
    bl _ai_target
    cbz x0, 1f
    mov x1, sp
    bl _ai_info
    cbz w0, 1f
    ldr w9, [sp, #TI_FLAGS]
    mov w10, #(TIF_ALIVE | TIF_HIDDEN)
    and w9, w9, w10
    cmp w9, #TIF_ALIVE
    cset w0, eq
1:  add sp, sp, #TI_SIZE
    ldp x29, x30, [sp], #16
    ret

; _passive_wants(EN *pet, who) -> 1 when the pet would fight them for its owner (Wolf.wantsToAttack):
; never its owner, a creeper, a ghast, or another tame animal; another's wolf yes.
FN _passive_wants
    cmp x1, #1
    b.ls 8f
    cmp x0, x1
    b.eq 8f
    ldr w9, [x1, #EN_FLAGS]
    tbz w9, #0, 8f
    ldr w9, [x1, #EN_TYPE]
    ID w10, I_ECREEPER
    ID w11, I_EGHAST
    cmp w9, w10
    ccmp w9, w11, #4, ne
    b.eq 8f
    ADR x10, Lspec
    ldr w11, [x10, #S_SIZE*SP_WOLF + S_TYPE]
    ldr w12, [x10, #S_SIZE*SP_CAT + S_TYPE]
    ldr w13, [x10, #S_SIZE*SP_HORSE + S_TYPE]
    cmp w9, w11
    b.eq 1f
    cmp w9, w12
    ccmp w9, w13, #4, ne
    b.ne 7f
    ldr w9, [x1, #P_BITS]
    tbnz w9, #1, 8f                 ; PB_TAME
7:  mov w0, #1
    ret
1:  ldr w9, [x1, #P_BITS]
    tbz w9, #1, 7b
    LDPO x9, x10, x0, P_OWNER
    LDPO x11, x12, x1, P_OWNER
    cmp x9, x11
    ccmp x10, x12, #0, eq
    b.ne 7b
8:  mov w0, #0
    ret

; begs(EN*) -> x9 PV*, or 0: a player within 8 blocks with a bone or its food in either hand
Lbegs:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl Lherepv
    cbz x9, 8f
    ldr w10, [x9, #PV_FLAGS]
    mov w11, #(TIF_ALIVE | TIF_SPECTATOR)
    and w10, w10, w11
    cmp w10, #TIF_ALIVE
    b.ne 8f
    bl Lpdist
    MOV64 x10, 0x4050000000000000   ; 64.0
    fmov d1, x10
    fcmp d0, d1
    b.hi 8f
    str x9, [sp, #24]
    ldr w0, [x9, #PV_MAIN]
    bl 5f
    cbnz w0, 7f
    ldr x9, [sp, #24]
    ldr w0, [x9, #PV_OFF]
    bl 5f
    cbz w0, 8f
7:  ldr x9, [sp, #24]
    b 9f
8:  mov x9, #0
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
5:  ID w9, I_BONE                   ; w0 item -> 1 if a wolf wants it
    cmp w0, w9
    b.eq 6f
    mov w1, w0
    ADR x9, Lspec
    ldr w0, [x9, #S_SIZE*SP_WOLF + S_FOOD]
    b Lbiometag
6:  mov w0, #1
    ret

; Tilts its head at food in the player's hand (BegGoal). State: i32 ticks left.
GOALDEF _gl_beg, GF_LOOK, Lbeg_use, Lbeg_cont, Lbeg_start, Lbeg_stop, Lbeg_tick
Lbeg_use:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lbegs
    cmp x9, #0
    cset w0, ne
    ldp x29, x30, [sp], #16
    ret
Lbeg_cont:
    ldr w9, [x2]
    cmp w9, #0
    b.gt Lbeg_use
    mov w0, #0
    ret
Lbeg_start:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x2, [sp, #16]
    mov w9, #1
    str w9, [x0, #U_BEG]
    add x0, x0, #EN_RNG
    mov w1, #40
    bl _lr_bound
    add w0, w0, #41                 ; (40 + r) ticks in goal ticks
    lsr w0, w0, #1
    ldr x2, [sp, #16]
    str w0, [x2]
    ldp x29, x30, [sp], #32
    ret
Lbeg_stop:
    str wzr, [x0, #U_BEG]
    ret
Lbeg_tick:
    ENTER 16
    mov x19, x0
    ldr w9, [x2]
    sub w9, w9, #1
    str w9, [x2]
    bl Lherepv
    cbz x9, 1f
    mov x20, x9
    bl Llookpv
1:  LEAVE

; ---------------------------------------------------------------- persistent anger (NeutralMob)
; The one it is angry at is a WH in AI_USER. angry_player(EN*) -> 1: a target condition
Langry_player:
    ldr x9, [x0, #EN_AI]
    ldr x9, [x9, #AI_USER]
    ldr w10, [x0, #P_ANGER]
    cmp x9, #1
    cset w0, eq
    cmp w10, #0
    csel w10, w10, wzr, gt
    cbz w10, 1f
    cbnz x9, 1f
    ADR x9, _ai_world               ; universal anger
    ldr w9, [x9, #AW_FLAGS]
    ubfx w9, w9, #2, #1
    orr w0, w0, w9
1:  ret

; _passive_calm(EN*): stopBeingAngry
FN _passive_calm
    ldr x9, [x0, #EN_AI]
    str wzr, [x0, #P_ANGER]
    cbz x9, 1f
    ldr w10, [x0, #EN_AGE]
    str w10, [x9, #AI_HURTBYAGE]
    stp xzr, xzr, [x9, #AI_HURTBY]
    STPO xzr, xzr, x9, AI_USER
    mov x1, #0
    b _ai_set_target
1:  ret

; _passive_forgive(EN*): NeutralMob.playerDied of a wolf or an iron golem: angry at the player, it is so no more
; (tame.rs forgive_dead_player)
FN _passive_forgive
    ldr x9, [x0, #EN_AI]
    cbz x9, Lforgive_done
    ldr x9, [x9, #AI_USER]
    cmp x9, #1
    b.ne Lforgive_done
    b _passive_calm
Lforgive_done:
    ret

; _passive_anger_step(EN*): updatePersistentAnger. Each tick with a target draws a new 400..780.
FN _passive_anger_step
    ENTER 16
    mov x19, x0
    ldr x20, [x0, #EN_AI]
    cbz x20, 9f
    LDPO x21, x22, x20, AI_USER     ; whom it was angry at
    ldp x23, x24, [x20, #AI_TGT]
    bl _ai_target
    mov x25, x0
    cmp x23, #1
    b.ls 1f
    cbz x25, 11f
    ldr w9, [x25, #EN_FLAGS]
    tbnz w9, #0, 1f
11: cmp x23, x21                    ; the one it was after is dead
    ccmp w24, w22, #0, eq
    b.eq 8f
1:  ADR x26, _ai_player             ; w26 = the player may not be hunted
    ldr w26, [x26, #PV_FLAGS]
    mov w9, #(TIF_CREATIVE | TIF_SPECTATOR | TIF_HIDDEN)
    tst w26, w9
    cset w26, ne
    cbz x25, 3f
    cmp x25, #1
    b.ne 2f
    cbnz w26, 3f
2:  add x0, x20, #AI_USER
    mov x1, x25
    bl _ai_remember
    add x0, x19, #EN_RNG
    mov w1, #381
    bl _lr_bound
    add w0, w0, #400
    str w0, [x19, #P_ANGER]
    b 4f
3:  ldr w9, [x19, #P_ANGER]
    subs w9, w9, #1
    b.lt 4f
    str w9, [x19, #P_ANGER]
4:  cbz x21, 9f
    ldr w9, [x19, #P_ANGER]
    cmp w9, #0
    b.le 8f
    cmp x21, #1
    b.ne 9f
    ldr x9, [x19, #EN_LEVEL]
    ldr w9, [x9, #LVL_DIFFICULTY]
    cbz w9, 8f
    cbz w26, 9f
8:  mov x0, x19
    bl _passive_calm
9:  LEAVE

; rained(x19 EN*) -> w0: rain falls on it, at its feet or its top. The biome's own weather is not
; asked: there is no lookup for it yet.
Lrained:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldr x9, [x19, #EN_LEVEL]
    ldr s0, [x9, #LVL_RAIN]
    MOV32 w10, 0x3e4ccccd           ; Level.isRaining: more than 0.2
    fmov s1, w10
    fcmp s0, s1
    mov w0, #0
    b.le 2f
    ldr d0, [x19, #EN_POS+8]
    str d0, [sp, #16]
    bl 5f
    cbnz w0, 2f
    ldr d0, [x19, #EN_POS+8]
    ldr s1, [x19, #EN_HEIGHT]
    fcvt d1, s1
    fadd d0, d0, d1
    bl 5f
2:  ldp x29, x30, [sp], #32
    ret
5:  fcvtms w2, d0
    ldr d0, [x19, #EN_POS]
    fcvtms w1, d0
    ldr d0, [x19, #EN_POS+16]
    fcvtms w3, d0
    ldr x0, [x19, #EN_LEVEL]
    b _ai_sky

; _passive_wolf_step(EN*): Wolf.aiStep and tick: anger, the tilted head, shaking off water. The spray
; is drawn from its random although nobody shows it yet.
FN _passive_wolf_step
    ENTER 16
    mov x19, x0
    bl _passive_anger_step
    ldr w9, [x19, #EN_FLAGS]
    tbnz w9, #0, 1f
    str wzr, [x19, #U_WET]          ; dead
    b Lws_dry
1:  ldr w9, [x19, #U_BEG]
    scvtf s0, w9
    ldr s1, [x19, #U_INTER]
    str s1, [x19, #U_INTERO]
    fsub s0, s0, s1
    MOV32 w9, 0x3ecccccd            ; 0.4f
    fmov s2, w9
    fmul s0, s0, s2
    fadd s0, s0, s1
    str s0, [x19, #U_INTER]
    ldr w20, [x19, #EN_FLAGS]
    ubfx w20, w20, #4, #1
    bl Lrained
    orr w20, w20, w0                ; wet now
    ; out of the water, standing still: it starts
    ldr w9, [x19, #U_WET]
    cbz w9, 2f
    ldr w9, [x19, #U_SHAKING]
    cbnz w9, 2f
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #1, 2f
    mov x0, x19
    bl _nav_done
    cbz w0, 2f
    mov w9, #1
    str w9, [x19, #U_SHAKING]
    str wzr, [x19, #U_SHAKE]
    str wzr, [x19, #U_SHAKEO]
    mov x0, x19
    mov w1, #8
    bl Levent
2:  ldr w21, [x19, #U_SHAKING]
    cbz w20, 3f
    mov w9, #1
    str w9, [x19, #U_WET]
    cbz w21, 9f
    mov x0, x19                     ; wet again: it stops
    mov w1, #56
    bl Levent
    b Lws_dry
3:  cbz w21, 9f
    ldr s0, [x19, #U_SHAKE]
    fcmp s0, #0.0
    b.ne 4f
    add x0, x19, #EN_RNG
    bl _lr_float
    fmov s8, s0
    add x0, x19, #EN_RNG
    bl _lr_float
    fsub s1, s8, s0
    MOV32 w9, 0x3e4ccccd            ; 0.2f
    fmov s2, w9
    fmul s1, s1, s2
    fmov s2, #1.0
    fadd s1, s1, s2
    MOV32 w9, 0x3ecccccd
    fmov s0, w9
    mov x0, x19
    ID w1, I_SNDSHAKE
    bl Lplay
4:  ldr s0, [x19, #U_SHAKE]
    str s0, [x19, #U_SHAKEO]
    MOV32 w9, 0x3d4ccccd            ; 0.05f
    fmov s1, w9
    fadd s1, s0, s1
    str s1, [x19, #U_SHAKE]
    fmov s2, #2.0
    fcmp s0, s2
    b.lt 5f
    str wzr, [x19, #U_WET]
Lws_dry:
    str wzr, [x19, #U_SHAKING]
    str wzr, [x19, #U_SHAKE]
    str wzr, [x19, #U_SHAKEO]
    b 9f
5:  MOV32 w9, 0x3ecccccd
    fmov s2, w9
    fcmp s1, s2
    b.le 9f
    fsub s0, s1, s2                 ; sin((shake - 0.4) * pi) * 7 drops, two draws each
    MOV32 w9, 0x40490fdb
    fmov s1, w9
    fmul s0, s0, s1
    fcvt d0, s0
    bl _jm_sin
    fmov s1, #7.0
    fmul s0, s0, s1
    fcvtzs w20, s0
    lsl w20, w20, #1
6:  cmp w20, #0
    b.le 9f
    add x0, x19, #EN_RNG
    bl _lr_float
    sub w20, w20, #1
    b 6b
9:  LEAVE

; wolfmate(EN*, EN *other) -> 1 (Wolf.canMate); catmate (Cat.canMate)
Lwolfmate:
    ldr w9, [x1, #P_BITS]
    tst w9, #PB_TAME
    b.eq 8f
    tst w9, #PB_SITPOSE
    b.ne 8f
Lcatmate:
    ldr w9, [x0, #P_BITS]
    tbz w9, #1, 8f
    ldrb w9, [x0, #P_SPEC]
    ldrb w10, [x1, #P_SPEC]
    cmp w9, w10
    b.ne 8f
    ldr w9, [x0, #P_LOVE]
    ldr w10, [x1, #P_LOVE]
    cmp w9, #0
    ccmp w10, #0, #4, gt
    cset w0, gt
    ret
8:  mov w0, #0
    ret

; wild(EN*) -> 1 while it belongs to nobody
Lwild:
    ldr w0, [x0, #P_BITS]
    ubfx w0, w0, #1, #1
    eor w0, w0, #1
    ret
; landbaby(EN*, who) -> 1: a baby (turtle) out of the water
Llandbaby:
    mov w0, #0
    cmp x1, #1
    b.ls 1f
    ldr w9, [x1, #EN_FLAGS]
    mov w10, #(EF2_BABY | EF2_INWATER)
    and w9, w9, w10
    cmp w9, #EF2_BABY
    cset w0, eq
1:  ret

; ---------------------------------------------------------------- walking to a block (MoveToBlockGoal)
; Own copy of the goal's body: cats and rabbits need its wait, its first height and its "arrived".
; State: i32 wait, i32 try, i32 longest stay, u32 there, i32[3] block.
.set MB_NEXT, 0
.set MB_TRY, 4
.set MB_STAY, 8
.set MB_THERE, 12
.set MB_POS, 16
.set MB_X, 28                       ; free for the goal
; Params
.set MP_SPEED, 0                    ; f64
.set MP_RANGE, 8                    ; i32
.set MP_VRANGE, 12
.set MP_VSTART, 16
.set MP_VALID, 24                   ; fn(EN*, w1 x, w2 y, w3 z) -> w0
; next(w) : 0, 1, -1, 2, -2, ...
.macro ZIGZAG w
    cmp \w, #0
    neg w9, \w
    cinc w9, w9, le
    mov \w, w9
.endm

; mb_find(EN*, x2 state, x3 params) -> 1 with MB_POS set: nearest ring first, from its own height out
Lmb_find:
    ENTER 16
    mov x19, x0
    mov x20, x2
    mov x21, x3
    ldr d0, [x0, #EN_POS]
    fcvtms w0, d0
    ldr d0, [x19, #EN_POS+8]
    fcvtms w1, d0
    ldr d0, [x19, #EN_POS+16]
    fcvtms w2, d0
    stp w0, w1, [sp]
    str w2, [sp, #8]
    ldp w22, w23, [x21, #MP_RANGE]  ; w22 range, w23 vertical range
    ldr w24, [x21, #MP_VSTART]      ; w24 y
    ldr x28, [x21, #MP_VALID]
1:  cmp w24, w23
    b.gt 8f
    mov w25, #0                     ; w25 ring
2:  cmp w25, w22
    b.ge 7f
    mov w26, #0                     ; w26 x
3:  cmp w26, w25
    b.gt 6f
    neg w9, w25                     ; w27 z: inside the ring only its far edges
    cmp w26, w25
    ccmp w26, w9, #4, lt
    csel w27, w25, wzr, gt
4:  cmp w27, w25
    b.gt 5f
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    add w1, w1, w26
    add w2, w2, w24
    sub w2, w2, #1
    add w3, w3, w27
    stp w1, w2, [x20, #MB_POS]
    str w3, [x20, #MB_POS+8]
    mov x0, x19
    blr x28
    cbnz w0, 9f
    ZIGZAG w27
    b 4b
5:  ZIGZAG w26
    b 3b
6:  add w25, w25, #1
    b 2b
7:  ZIGZAG w24
    b 1b
8:  mov w0, #0
9:  LEAVE

; mb_cont(EN*, x2, x3) -> 1 while it may go on
Lmb_cont:
    ldp w9, w10, [x2, #MB_TRY]
    neg w10, w10
    cmp w9, w10
    b.lt 1f
    cmp w9, #1200
    b.gt 1f
    ldr x9, [x3, #MP_VALID]             ; before x2 and x3 become the place
    ldr w3, [x2, #MB_POS+8]
    ldp w1, w2, [x2, #MB_POS]
    b 2f
1:  mov w0, #0
    ret
2:  br x9

; mb_go(x19 EN*, x20 state, x21 params): a path to the top of the block
Lmb_go:
    ldp w9, w10, [x20, #MB_POS]
    ldr w11, [x20, #MB_POS+8]
    scvtf d0, w9
    add w10, w10, #1
    scvtf d1, w10
    scvtf d2, w11
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    ldr d3, [x21, #MP_SPEED]
    mov x0, x19
    b _nav_move_to

; mb_start(EN*, x2, x3): two draws decide how long it stays
Lmb_start:
    ENTER 16
    mov x19, x0
    mov x20, x2
    mov x21, x3
    bl Lmb_go
    str wzr, [x20, #MB_TRY]
    add x0, x19, #EN_RNG
    mov w1, #1200
    bl _lr_bound
    add w1, w0, #1200
    add x0, x19, #EN_RNG
    bl _lr_bound
    add w0, w0, #1200
    str w0, [x20, #MB_STAY]
    LEAVE

; mb_tick(EN*, x2, x3): sets MB_THERE within a block of the spot, else walks on every 40 tries
Lmb_tick:
    ENTER 16
    mov x19, x0
    mov x20, x2
    mov x21, x3
    ldp w9, w10, [x2, #MB_POS]
    ldr w11, [x2, #MB_POS+8]
    add w10, w10, #1
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    ldp d3, d4, [x0, #EN_POS]
    ldr d5, [x0, #EN_POS+16]
    fsub d0, d3, d0
    fsub d1, d4, d1
    fsub d2, d5, d2
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    fmov d1, #1.0
    ldr w9, [x20, #MB_TRY]
    fcmp d0, d1
    b.ge 1f
    mov w10, #1
    str w10, [x20, #MB_THERE]
    sub w9, w9, #1
    str w9, [x20, #MB_TRY]
    b 9f
1:  str wzr, [x20, #MB_THERE]
    add w9, w9, #1
    str w9, [x20, #MB_TRY]
    mov w10, #40
    sdiv w11, w9, w10
    msub w11, w11, w10, w9
    cbnz w11, 9f
    bl Lmb_go
9:  LEAVE

; ---------------------------------------------------------------- the cat's own goals
; bare(EN*, w1, w2, w3) -> w0 block id of the cell and x4 its ST*, or -1 when it is not under air
Lbare:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp w1, w2, [sp, #32]
    str w3, [sp, #40]
    mov x19, x0
    add w2, w2, #1
    ldr x0, [x0, #EN_LEVEL]
    bl _lvl_get
    cbnz w0, 1f                     ; minecraft:air is state 0
    ldp w1, w2, [sp, #32]
    ldr w3, [sp, #40]
    bl Lstaterec
    mov x4, x0
    mov w5, w1
    ldrh w0, [x0, #ST_BLOCK]
    b 2f
1:  mov w0, #-1
2:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
Llie_ok:                            ; a bed under air
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lbare
    mov w1, w0
    ID w0, I_TLIE
    bl Lbiometag
    ldp x29, x30, [sp], #16
    ret
Lseat_ok:                           ; a chest, a burning furnace or the foot of a bed
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    bl Lbare
    stp x4, x5, [sp, #16]
    mov w1, w0
    ID w0, I_TSEAT
    bl Lbiometag
    cbz w0, 9f
    ldp x4, x5, [sp, #16]
    ldrh w9, [x4, #ST_BLOCK]
    ID w10, I_FURNACE
    cmp w9, w10
    b.ne 1f
    ldrb w9, [x4, #ST_LIGHT]
    cmp w9, #0
    cset w0, ne
    b 9f
1:  mov w0, w5
    CSTR x1, "part"
    bl _st_get_str
    cbz x0, 2f
    ldrb w9, [x0]
    cmp w9, #'h'
    cset w0, ne
    b 9f
2:  mov w0, #1
9:  ldp x29, x30, [sp], #32
    ret

; free(EN*) -> Z clear (ne) unless it is tame and not told to sit
Lobeys:
    ldr w9, [x0, #P_BITS]
    and w9, w9, #(PB_TAME | PB_SIT)
    cmp w9, #PB_TAME
    ret

; Lies down on a bed (CatLieOnBedGoal)
GOALDEF _gl_cat_lie, GF_JUMP | GF_MOVE | GF_EVERY, Lcl_use, Lmb_cont, Lcs_start, Lcl_stop, Lcl_tick
Lcl_use:
    mov x15, x30
    bl Lobeys
    mov x30, x15
    b.ne 1f
    ldr w9, [x0, #U_LYING]
    cbnz w9, 1f
    ldr w9, [x2, #MB_NEXT]
    subs w9, w9, #1
    b.ge 2f
    mov w9, #40
    str w9, [x2, #MB_NEXT]
    b Lmb_find
2:  str w9, [x2, #MB_NEXT]
1:  mov w0, #0
    ret
Lcl_stop:
    str wzr, [x0, #U_LYING]
    ret
Lcl_tick:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x2, [sp, #16]
    bl Lmb_tick
    ldp x0, x2, [sp, #16]
    ldr w9, [x2, #MB_THERE]
    str w9, [x0, #U_LYING]
    ldp x29, x30, [sp], #32
    b Lsit_stop
Lcs_start:
    ldr w9, [x0, #P_BITS]
    bic w9, w9, #PB_SITPOSE
    str w9, [x0, #P_BITS]
    b Lmb_start

; Sits down on a chest, a furnace or a bed (CatSitOnBlockGoal)
GOALDEF _gl_cat_seat, GF_JUMP | GF_MOVE | GF_EVERY, Lcs_use, Lmb_cont, Lcs_start, Lsit_stop, Lcs_tick
Lcs_use:
    mov x15, x30
    bl Lobeys
    mov x30, x15
    b.ne 1b
    ldr w9, [x2, #MB_NEXT]
    subs w9, w9, #1
    b.ge 2b
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x0, x2, [sp, #16]
    str x3, [sp, #32]
    add x0, x0, #EN_RNG
    mov w1, #200
    bl _lr_bound
    add w9, w0, #201                ; 200..399 ticks in goal ticks
    lsr w9, w9, #1
    ldp x0, x2, [sp, #16]
    ldr x3, [sp, #32]
    str w9, [x2, #MB_NEXT]
    ldp x29, x30, [sp], #48
    b Lmb_find
Lcs_tick:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x2, [sp, #16]
    bl Lmb_tick
    ldp x0, x2, [sp, #16]
    ldr w9, [x2, #MB_THERE]
    ldr w10, [x0, #P_BITS]
    bfi w10, w9, #3, #1             ; PB_SITPOSE
    str w10, [x0, #P_BITS]
    ldp x29, x30, [sp], #32
    ret

; A stray comes for fish, begging, and runs from a player who moves unless it has picked them
; (CatTemptGoal). State: the shared goal's 72 bytes, then u32 picked. Params: the shy set, then at
; +PT_SIZE the trusting one.
.set CT_PICKED, 96
.set PT_SIZE, 32
GOALDEF _gl_cat_tempt, GF_MOVE | GF_LOOK, Lct_use, Lct_cont, Lct_start, Lct_stop, Lct_tick, Lct_every
Lct_use:
    ldr w9, [x0, #P_BITS]
    tbnz w9, #1, 1b
    DELEG _gl_tempt, GL_USE, 0
Lct_cont:
    ldr w9, [x0, #P_BITS]
    tbnz w9, #1, 1b
    ldr w9, [x2, #CT_PICKED]
    cbz w9, 1f
    add x3, x3, #PT_SIZE
1:  ADR x9, _gl_tempt
    ldp x10, x9, [x9, #GL_USE]
    cmp x9, #0
    csel x9, x9, x10, ne
    br x9
Lct_start:
    DELEG _gl_tempt, GL_START
Lct_stop:
    DELEG _gl_tempt, GL_STOP
Lct_every:
    ADR x9, _gl_tempt
    ldr x10, [x9, #GL_EVERY]
    cbz x10, 1f
    br x10
1:  ldr w0, [x9, #GL_FLAGS]
    ubfx w0, w0, #4, #1
    ret
Lct_tick:
    ENTER 16
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x22, x3
    ldr w9, [x0, #EN_AGE]
    mov w10, #100
    sdiv w11, w9, w10
    msub w11, w11, w10, w9
    cbnz w11, 1f
    mov w1, #K_BEG
    bl Lsound
    mov w1, w0
    mov x0, x19
    fmov s0, #1.0
    fmov s1, #1.0
    bl Lplay
1:  mov x0, x19
    mov x1, x20
    mov x2, x21
    mov x3, x22
    ADR x9, _gl_tempt
    ldr x9, [x9, #GL_TICK]
    cbz x9, 2f
    blr x9
2:  ldr w9, [x21, #CT_PICKED]
    cbnz w9, 3f
    add x0, x19, #EN_RNG
    mov w1, #300                    ; 600 ticks in goal ticks
    bl _lr_bound
    cbnz w0, 3f
    mov w9, #1
    str w9, [x21, #CT_PICKED]
    b 9f
3:  add x0, x19, #EN_RNG
    mov w1, #250
    bl _lr_bound
    cbnz w0, 9f
    str wzr, [x21, #CT_PICKED]
9:  LEAVE

; Stalks and pounces (OcelotAttackGoal). State: i32 ticks to the next bite.
GOALDEF _gl_stalk, GF_MOVE | GF_LOOK | GF_EVERY, Lst_use, Lst_cont, 0, Lst_stop, Lst_tick
Lst_use:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _ai_target
    cmp x0, #0
    cset w0, ne
    ldp x29, x30, [sp], #16
    ret
Lst_stop:
    b _nav_stop
; tdist(x19 EN*, TI at x1) -> d0 squared distance
Ltdist:
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldp d3, d4, [x1, #TI_POS]
    ldr d5, [x1, #TI_POS+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    ret
Lst_cont:
    ENTER TI_SIZE
    mov x19, x0
    bl _ai_target
    cbz x0, 9f
    mov x1, sp
    bl _ai_info
    cbz w0, 9f
    mov w0, #0
    ldr w9, [sp, #TI_FLAGS]
    tbz w9, #0, 9f
    mov x1, sp
    bl Ltdist
    MOV64 x9, 0x406c200000000000    ; 225.0
    fmov d1, x9
    fcmp d0, d1
    cset w0, ls
9:  LEAVE
Lst_tick:
    ENTER TI_SIZE
    mov x19, x0
    mov x20, x2
    bl _ai_target
    cbz x0, 9f
    mov x21, x0
    mov x1, sp
    bl _ai_info
    cbz w0, 9f
    ldr d0, [sp, #TI_POS]
    ldr d1, [sp, #TI_EYEY]
    ldr d2, [sp, #TI_POS+16]
    fmov s3, #30.0
    fmov s4, #30.0
    mov x0, x19
    bl _ai_look_speed
    mov x1, sp
    bl Ltdist
    fmov d8, d0
    ldr s1, [x19, #EN_WIDTH]
    fadd s1, s1, s1
    fcvt d9, s1
    fmul d9, d9, d9                 ; (2 widths) squared
    MOV64 x9, 0x3fe999999999999a    ; 0.8, stalking at 0.6, the rush at 1.33
    MOV64 x10, 0x3fe3333333333333
    MOV64 x11, 0x3ff547ae147ae148
    MOV64 x12, 0x406c200000000000
    fmov d1, x12
    fcmp d8, d1
    csel x9, x10, x9, mi
    fmov d1, #16.0
    fcmp d8, d1
    b.pl 1f
    fcmp d8, d9
    csel x9, x11, x9, gt
1:  fmov d0, x9
    mov x0, x19
    mov x1, x21
    mov w2, #0
    bl _nav_move_who
    ldr w9, [x20]
    subs w9, w9, #1
    csel w9, w9, wzr, gt
    str w9, [x20]
    fcmp d8, d9
    b.hi 9f
    cbnz w9, 9f
    mov w9, #20
    str w9, [x20]
    mov x0, x19
    mov x1, x21
    bl _passive_bite
9:  LEAVE

; _passive_bite(EN*, who) -> 1 if it hurt them: Mob.doHurtTarget with the type's attack damage
FN _passive_bite
    ROW x9, x0
    ldr s0, [x9, #S_ATTACK]
; bite_for(EN*, who, s0 amount) -> the same with a given amount
Lbite_for:
    mov x2, x0
    mov x0, x1
    ID w1, I_DMGMOB
    cmp x0, #1
    b.ls 1f
    b _ent_hurt
1:  adrp x9, _passive_hurt_player_fn@PAGE
    ldr x9, [x9, _passive_hurt_player_fn@PAGEOFF]
    cbz x9, 2f
    br x9
2:  mov w0, #0
    ret

; catmove(EN*, AI*): Cat.customServerAiStep: it crouches while it stalks, sprints while it rushes
Lcatmove:
    ldr w9, [x0, #EN_FLAGS]
    mov w10, #(EF2_SNEAK | EF2_SPRINT)
    bic w9, w9, w10
    ldr w10, [x1, #AI_MOP]
    cmp w10, #MOP_MOVE
    b.ne 1f
    ldr x10, [x1, #AI_MSPD]
    MOV64 x11, 0x3fe3333333333333
    orr w12, w9, #EF2_SNEAK
    cmp x10, x11
    csel w9, w12, w9, eq
    MOV64 x11, 0x3ff547ae147ae148
    orr w12, w9, #EF2_SPRINT
    cmp x10, x11
    csel w9, w12, w9, eq
1:  str w9, [x0, #EN_FLAGS]
    ret

; _passive_cat_step(EN*): Cat.tick: purring while it lies, and how far it has lain down
FN _passive_cat_step
    ENTER 16
    mov x19, x0
    LDPO w20, w21, x0, U_LYING
.macro EASE off, on, up, down       ; the last value is kept at off + 4
    ldr s0, [x19, #\off]
    str s0, [x19, #\off+4]
    MOV32 w9, \up
    MOV32 w10, \down
    cmp \on, #0
    csel w9, w9, w10, ne
    fmov s1, w9
    fadd s0, s0, s1
    movi d1, #0
    fmaxnm s0, s0, s1
    fmov s1, #1.0
    fminnm s0, s0, s1
    str s0, [x19, #\off]
.endm
    EASE U_LIE, w20, 0x3e19999a, 0xbe6147ae     ; + 0.15, - 0.22
    EASE U_LIETAIL, w20, 0x3da3d70a, 0xbe051eb8 ; + 0.08, - 0.13
    EASE U_RELAXV, w21, 0x3dcccccd, 0xbe051eb8  ; + 0.1, - 0.13
    orr w9, w20, w21
    cbz w9, 9f
    ldr w9, [x19, #EN_AGE]
    mov w10, #5
    sdiv w11, w9, w10
    msub w11, w11, w10, w9
    cbnz w11, 9f
    add x0, x19, #EN_RNG
    bl _lr_float
    fmov s8, s0
    add x0, x19, #EN_RNG
    bl _lr_float
    fsub s0, s8, s0
    MOV32 w9, 0x3ecccccd            ; 0.4f, 0.6f
    fmov s1, w9
    fmul s0, s0, s1
    MOV32 w9, 0x3f19999a
    fmov s1, w9
    fadd s8, s0, s1
    mov x0, x19
    mov w1, #K_PURR
    bl Lsound
    mov w1, w0
    mov x0, x19
    fmov s0, s8
    fmov s1, #1.0
    bl Lplay
9:  LEAVE

; ================================================================ rabbit, fish, squid, bat, horse, golem
; Their goals, controls and clocks: mobs/{rabbit,aquatic,bat,equine,golem}.rs. What happens before
; the travel sits in the function _passive_tick hands to _ent_living_tick (Lprefn), what follows it
; in _passive_step.
.macro FS s, bits                   ; f32 constant, clobbers w16
    MOV32 w16, \bits
    fmov \s, w16
.endm
.macro FD d, bits                   ; f64 constant, clobbers x16
    MOV64 x16, \bits
    fmov \d, x16
.endm

.zerofill __DATA,__bss,Lcarrots,32,3        ; carrot states by age
.zerofill __DATA,__bss,Lmonsters,4*48,3     ; TL: Monster classes
.zerofill __DATA,__bss,Lprey_t,4*48,3       ; TL: what a golem hunts: Enemy, no creeper
.zerofill __DATA,__bss,Lgifted,16,3         ; TL: villager, copper golem
.zerofill __DATA,__bss,Lwolf_t,8,3

; wobble(x19 EN*) -> s0: 1 + (f - f) * 0.2, two draws of its own random
Lwobble:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    add x0, x19, #EN_RNG
    bl _lr_float
    str s0, [sp, #16]
    add x0, x19, #EN_RNG
    bl _lr_float
    ldr s1, [sp, #16]
    fsub s0, s1, s0
    FS s1, 0x3e4ccccd
    fmul s0, s0, s1
    fmov s1, #1.0
    fadd s0, s0, s1
    ldp x29, x30, [sp], #32
    ret

; heading(d0 z, d1 x) -> s0: the yaw that looks along (x, z): atan2 in degrees - 90
Lheading:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _proj_atan2
    FS s1, 0x42652ee0               ; Mth.RAD_TO_DEG, a float division: not the nearest one
    fcvt d1, s1
    fmul d0, d0, d1
    fcvt s0, d0
    FS s1, 0x42b40000               ; 90
    fsub s0, s0, s1
    ldp x29, x30, [sp], #16
    ret

; wrap(s0) -> s0 in -180..180 (living.rs wrap)
Lwrap:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    FS s1, 0x43b40000               ; 360
    bl _fmodf
    FS s1, 0x43b40000
    FS s2, 0x43340000               ; 180
    fcmp s0, s2
    b.lt 1f
    fsub s0, s0, s1
1:  fneg s2, s2
    fcmp s0, s2
    b.pl 2f
    fadd s0, s0, s1
2:  ldp x29, x30, [sp], #16
    ret

; blockpos(x19 EN*) -> w1, w2, w3: the cell its feet are in. Leaf.
Lblockpos:
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    ret

; around(x19 EN*, x0 f64[6], d0 dx, d1 dy, d2 dz): its box, grown. Leaf.
Laround:
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    ldp s6, s7, [x19, #EN_WIDTH]
    fcvt d6, s6
    fcvt d7, s7
    fmov d16, #0.5
    fmul d6, d6, d16
    fadd d16, d6, d0
    fadd d17, d6, d2
    fsub d18, d3, d16
    fsub d19, d4, d1
    stp d18, d19, [x0]
    fsub d18, d5, d17
    fadd d19, d3, d16
    stp d18, d19, [x0, #16]
    fadd d18, d4, d7
    fadd d18, d18, d1
    fadd d19, d5, d17
    stp d18, d19, [x0, #32]
    ret

; far(x19 EN*, x1 EN*) -> d0 squared distance. Leaf.
Lfar:
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldp d3, d4, [x1, #EN_POS]
    ldr d5, [x1, #EN_POS+16]
Lfar3:                              ; d0-d2 to d3-d5
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    ret

; listed(w0 id, x1 TL*) -> w0. Leaf.
Llisted:
    ldr w9, [x1]
1:  cbz w9, 2f
    ldr w10, [x1, w9, uxtw #2]
    sub w9, w9, #1
    cmp w10, w0
    b.ne 1b
    mov w0, #1
    ret
2:  mov w0, #0
    ret

Lno:
    mov w0, #0
    ret
Lyes:
    mov w0, #1
    ret

; ---------------------------------------------------------------- goal lists
.macro PAVOID name, walk, sprint, dist, players, types=0, filter=0, when=0
\name: .double \walk, \sprint
    .float \dist
    .long \players
    .quad \types, \filter, \when
.endm
.section __DATA,__const
.p2align 3
Lai_rabbit:  AISPEC2 Lg_rabbit, 0, SPF_ANIMAL | SPF_FLOAT, Lm_animal, NAV_GROUND, MV_GROUND, Lrabbit_custom, 0, Lrabbit_bite
Lai_squid:   AISPEC2 Lg_squid, 0, 0, Lm_water, NAV_WATER, MV_NONE
Lai_fish:    AISPEC2 Lg_fish, 0, 0, Lm_water, NAV_WATER, MV_GROUND, 0, Lfish_move
Lai_bat:     AISPEC2 Lg_none, 0, 0, 0, NAV_GROUND, MV_GROUND, Lbat_custom
Lai_horse:   AISPEC Lg_horse, 0, SPF_ANIMAL | SPF_FLOAT, Lm_animal
; a villager thinks with a brain (villager.s), not with goals
Lai_villager: AISPEC2 Lg_none, 0, SPF_FLOAT, Lm_animal, NAV_GROUND, MV_GROUND, Lvillager_step
Lai_golem:
    .quad Lg_golem, Lt_golem
    .long 0, NAV_GROUND, MV_GROUND, LK_DEFAULT
    .space SP_HURT - 32
    .quad Lgolem_hit
    .space SP_SPARES - SP_HURT - 8
    .quad Lgolem_spares
    .space SP_SIZE - SP_SPARES - 8
Lm_water:
    MALUS PT_WATER, 0.0
    .long -1, 0
Lprefn: .quad 0, 0, 0, 0, 0, 0, Lrabbit_ai, 0, Lfish_ai, Lfish_ai, 0, Lhorse_ai, 0, 0

    PSPEED Lp_s220, 2.2
    PSPEED Lp_s120, 1.2
    PSTROLL Lp_stroll06, 0.6
    PSTROLL Lp_stroll07, 0.7
    PBREED Lp_rabbreed, 0.8
Lp_horsebreed: .double 1.0
    .quad Lhorsemate, _passive_breed
    PTEMPT Lp_rabfood, 1.0, Ltempt+SP_RABBIT*TEMPTN*4
    PTEMPT Lp_horsefood, 1.25, Ltempt+SP_HORSE*TEMPTN*4
    PAVOID Lp_rabplayer, 2.2, 2.2, 8.0, 1, 0, 0, Lmild
    PAVOID Lp_rabwolf, 2.2, 2.2, 10.0, 0, Lwolf_t, 0, Lmild
    PAVOID Lp_rabmonster, 2.2, 2.2, 4.0, 0, Lmonsters, 0, Lmild
    PAVOID Lp_fishplayer, 1.6, 1.4, 8.0, 1
Lp_raid: .double 0.7
    .long 16, 1, 0, 0
    .quad Lraid_ok
Lp_swim: .double 1.0
    .long 40, GSTF_SWIM
    .float 0
    .long 0
    .quad 0, Lfish_free
Lp_evilbite: .double 1.4
    .long GMLF_FOLLOW, 0
    .quad 0, 0
    PNEAR Lp_seeplayer, GNTF_SEE | GNTF_PLAYER, 0
    PNEAR Lp_seewolf, GNTF_SEE | GNTF_MOBS, Lwolf_t
Lp_golemwalk: .double 0.6
    .long 240, GSTF_NOIDLE
    .float 0
    .long 0
    .quad Lgolem_spot, 0
Lp_golemback: .double 0.6
    .long 10, GSTF_NOIDLE
    .float 0
    .long 0
    .quad Lgolem_back, Lgolem_away
Lp_quiet: .quad 0, 0, 0, 0
Lp_monsters: .long GNTF_MOBS, 5
    .quad Lprey_t, 0, 0, 0, 0, 0, 0

Lg_none: GOALS_END
Lg_rabbit:
    GOAL 1, _gl_float
    GOAL 1, _gl_panic, Lp_s220
    GOAL 2, _gl_breed, Lp_rabbreed
    GOAL 3, _gl_tempt, Lp_rabfood
    GOAL 4, _gl_avoid, Lp_rabplayer
    GOAL 4, _gl_avoid, Lp_rabwolf
    GOAL 4, _gl_avoid, Lp_rabmonster
    GOAL 5, _gl_raid, Lp_raid
    GOAL 6, _gl_stroll, Lp_stroll06
    GOAL 11, _gl_look_player, Lp_look10
    GOALS_END
Lg_squid:
    GOAL 0, _gl_squid_move
    GOAL 1, _gl_squid_flee
    GOALS_END
Lg_fish:
    GOAL 0, _gl_panic, Lp_s125
    GOAL 2, _gl_avoid, Lp_fishplayer
    GOAL 4, _gl_stroll, Lp_swim
    GOAL 5, _gl_school
    GOALS_END
Lg_horse:
    GOAL 2, _gl_breed, Lp_horsebreed
    GOAL 4, _gl_follow_parent, Lp_s100
    GOAL 6, _gl_stroll, Lp_stroll07
    GOAL 7, _gl_look_player, Lp_look6
    GOAL 8, _gl_look_around
    GOAL 9, _gl_horse_stand
    GOAL 0, _gl_float
    GOAL 1, _gl_panic, Lp_s120
    GOAL 3, _gl_tempt, Lp_horsefood
    GOALS_END
Lg_golem:
    GOAL 1, _gl_melee, Lp_melee1
    GOAL 2, _gl_approach
    GOAL 2, _gl_stroll, Lp_golemback
    GOAL 4, _gl_stroll, Lp_golemwalk
    GOAL 5, _gl_poppy
    GOAL 7, _gl_look_player, Lp_look6
    GOAL 8, _gl_look_around
    GOALS_END
Lt_golem:
    GOAL 1, _gl_defend
    GOAL 2, _gl_hurt_by, Lp_quiet
    GOAL 3, _gl_nearest, Lp_angry
    GOAL 3, _gl_nearest, Lp_monsters
    GOALS_END

; Monster's subclasses (mobs/ai.rs is_monster), then what else counts as an Enemy, the creeper last
.macro ENTN names:vararg
.irp n, \names
    .section __TEXT,__cstring,cstring_literals
9:  .asciz "minecraft:\n"
    .section __DATA,__const
    .quad 9b
.endr
.endm
Ltn_monsters:
    ENTN zombie, husk, drowned, frostbite, zombie_villager, zombified_piglin, giant, skeleton, stray
    ENTN bogged, parched, wither_skeleton, creeper, spider, cave_spider, enderman, endermite
    ENTN silverfish, witch, pillager, vindicator, evoker, illusioner, ravager, vex, piglin
    ENTN piglin_brute, zoglin, blaze, guardian, elder_guardian, breeze, creaking, warden, wither
    .quad 0
Ltn_prey_t:
    ENTN zombie, husk, drowned, frostbite, zombie_villager, zombified_piglin, giant, skeleton, stray
    ENTN bogged, parched, wither_skeleton, spider, cave_spider, enderman, endermite
    ENTN silverfish, witch, pillager, vindicator, evoker, illusioner, ravager, vex, piglin
    ENTN piglin_brute, zoglin, blaze, guardian, elder_guardian, breeze, creaking, warden, wither
    ENTN hoglin, ghast, phantom, shulker, slime, magma_cube
    .quad 0
Ltn_gifted:
    ENTN villager, copper_golem
    .quad 0
Ltn_wolf:
    ENTN wolf
    .quad 0
.text

; rest_init(): the ids of this part
Lrest_init:
    ENTER 48
    ADR x19, Lids
    FIND _snd_find, "minecraft:entity.rabbit.jump", I_SNDHOP
    FIND _snd_find, "minecraft:entity.rabbit.attack", I_SNDBITE
    FIND _snd_find, "minecraft:entity.squid.squirt", I_SNDINK
    FIND _snd_find, "minecraft:entity.cod.flop", I_SNDFLOP
    FIND _snd_find, "minecraft:entity.salmon.flop", I_SNDFLOP+4
    FIND _snd_find, "minecraft:entity.iron_golem.repair", I_SNDREPAIR
    FIND _snd_find, "minecraft:entity.iron_golem.attack", I_SNDPUNCH
    FIND _snd_find, "minecraft:entity.iron_golem.damage", I_SNDCRACK
    FIND _snd_find, "minecraft:item.bucket.fill_fish", I_SNDFILL
    FIND _snd_find, "minecraft:entity.horse.eat", I_SNDMUNCH
    FIND _snd_find, "minecraft:entity.baby_horse.eat", I_SNDMUNCH+4
    FIND _item_find, "minecraft:water_bucket", I_WATERB
    FIND _item_find, "minecraft:cod_bucket", I_FISHB
    FIND _item_find, "minecraft:salmon_bucket", I_FISHB+4
    FIND _item_find, "minecraft:iron_ingot", I_INGOT
    FIND _item_find, "minecraft:wheat", I_HFOOD
    FIND _item_find, "minecraft:sugar", I_HFOOD+4
    FIND _item_find, "minecraft:hay_block", I_HFOOD+8
    FIND _item_find, "minecraft:apple", I_HFOOD+12
    FIND _item_find, "minecraft:carrot", I_HFOOD+16
    FIND _item_find, "minecraft:golden_carrot", I_HFOOD+20
    FIND _item_find, "minecraft:golden_apple", I_HFOOD+24
    FIND _item_find, "minecraft:enchanted_golden_apple", I_HFOOD+28
    FIND _st_find, "minecraft:air", I_AIR
    FTAG 0, "minecraft:supports_crops", I_TCROPS
    TYPES Lmonsters, Ltn_monsters
    TYPES Lprey_t, Ltn_prey_t
    TYPES Lgifted, Ltn_gifted
    TYPES Lwolf_t, Ltn_wolf
    ; the eight ages of carrots
    ADR x20, Lcarrots
    CSTR x0, "minecraft:carrots[age=0]"
    mov x1, sp
1:  ldrb w9, [x0], #1
    strb w9, [x1], #1
    cbnz w9, 1b
    mov w21, #0
2:  add w9, w21, #'0'
    strb w9, [sp, #22]
    mov x0, sp
    bl _st_find
    str w0, [x20, w21, uxtw #2]
    add w21, w21, #1
    cmp w21, #8
    b.lo 2b
    LEAVE

; rest_new(x19 EN*, w20 species): what these constructors add, after _ai_new
Lrest_new:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    cmp w20, #SP_RABBIT
    b.eq 1f
    cmp w20, #SP_SQUID
    b.eq 2f
    cmp w20, #SP_COD
    b.eq 3f
    cmp w20, #SP_SALMON
    b.eq 3f
    cmp w20, #SP_BAT
    b.ne 9f
    mov w9, #1                      ; a new bat hangs
    str w9, [x19, #U_HANGS]
    b 9f
1:  movi d0, #0                     ; the move control starts out towards 0, 0, 0
    movi d1, #0
    movi d2, #0
    movi d3, #0
    mov x0, x19
    bl _ai_want
    bl Lrabbit_idle
    b 9f
2:  bl Lsquid_speed
    ADR x9, Lsquid_travel
    b 4f
3:  bl Lflock_delay
    ADR x9, Lfish_travel
4:  str x9, [x19, #E_TRAVEL]
9:  ldp x29, x30, [sp], #32
    ret

; ================================================================ rabbit
; idle(x19 EN*): 180..219 ticks to the next look around
Lrabbit_idle:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x19, #EN_RNG
    mov w1, #40
    bl _lr_bound
    add w0, w0, #180
    str w0, [x19, #U_IDLE]
    ldp x29, x30, [sp], #16
    ret

; mild(EN*) -> 1 unless it is the killer rabbit, which flees nothing
Lmild:
    ldrb w9, [x0, #P_VAR]
    cmp w9, #EVIL
    cset w0, ne
    ret

; hop(x19 EN*): Rabbit.startJumping: the clock starts and it squeaks
Lrabbit_hop:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w9, #1
    str w9, [x19, #U_HOPPING]
    mov w9, #15
    STPO wzr, w9, x19, U_HOP
    bl Lwobble
    FS s1, 0x3f4ccccd               ; 0.8
    fmul s1, s0, s1
    fmov s0, #1.0
    mov x0, x19
    ID w1, I_SNDHOP
    bl Lplay
    ldp x29, x30, [sp], #16
    ret

; face(x19 EN*, d0 x, d1 z): turns to that point at once
Lrabbit_face:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr d2, [x19, #EN_POS]
    ldr d3, [x19, #EN_POS+16]
    fsub d4, d0, d2
    fsub d0, d1, d3
    fmov d1, d4
    bl Lheading
    str s0, [x19, #EN_YAW]
    ldp x29, x30, [sp], #16
    ret

; rabbit_custom(EN*, AI*): customServerAiStep, then the first half of RabbitMoveControl.tick; the
; shared ground control does the rest
Lrabbit_custom:
    ENTER TI_SIZE
    mov x19, x0
    mov x20, x1
    ldr w21, [x19, #EN_FLAGS]
    ldr d0, [x20, #AI_MSPD]
    fcmp d0, #0.0
    b.le 1f
    tst w21, #EF2_INWATER
    b.eq 1f
    fmov d0, #1.5
    str d0, [x20, #AI_MSPD]
1:  ldr w9, [x19, #U_HOPWAIT]
    subs w9, w9, #1
    b.lt 2f
    str w9, [x19, #U_HOPWAIT]
2:  ldr w22, [x19, #U_CARROT]       ; carrots eaten wear off by 0..2
    cmp w22, #0
    b.le 3f
    add x0, x19, #EN_RNG
    mov w1, #3
    bl _lr_bound
    subs w22, w22, w0
    csel w22, w22, wzr, gt
    str w22, [x19, #U_CARROT]
3:  tst w21, #EF2_GROUND
    b.eq 8f
    ldr w9, [x19, #U_WASGND]
    cbnz w9, 4f
    str wzr, [x19, #U_HOPPING]      ; just landed: a pause, short when it runs
    ldr d0, [x20, #AI_MSPD]
    FD d1, 0x400199999999999a       ; 2.2
    mov w9, #10
    mov w10, #3
    fcmp d0, d1
    csel w9, w9, w10, mi
    str w9, [x19, #U_HOPWAIT]
4:  ldrb w9, [x19, #P_VAR]          ; the killer jumps at a target within 4 blocks
    cmp w9, #EVIL
    b.ne 6f
    ldr w9, [x19, #U_HOPWAIT]
    cbnz w9, 6f
    mov x0, x19
    bl _ai_target
    cbz x0, 6f
    mov x1, sp
    bl _ai_info
    cbz w0, 6f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldp d3, d4, [sp, #TI_POS]
    ldr d5, [sp, #TI_POS+16]
    bl Lfar3
    fmov d1, #16.0
    fcmp d0, d1
    b.pl 6f
    ldr d0, [sp, #TI_POS]
    ldr d1, [sp, #TI_POS+16]
    bl Lrabbit_face
    ldp d0, d1, [sp, #TI_POS]
    ldr d2, [sp, #TI_POS+16]
    ldr d3, [x20, #AI_MSPD]
    mov x0, x19
    bl _ai_want
    bl Lrabbit_hop
6:  ldr w9, [x20, #AI_FLAGS]        ; on to the next node of its path
    tbnz w9, #0, 8f                 ; AIF_JUMP
    ldr w9, [x20, #AI_MOP]
    cmp w9, #MOP_MOVE
    b.ne 8f
    ldr w9, [x19, #U_HOPWAIT]
    cbnz w9, 8f
    ldr d0, [x20, #AI_MW]
    ldr d1, [x20, #AI_MW+16]
    bl Lnextnode
    cbz x9, 7f
    ldr s2, [x19, #EN_WIDTH]        ; Path.getEntityPosAtNode
    fmov s3, #1.0
    fadd s2, s2, s3
    fcvtzs w11, s2
    scvtf d2, w11
    fmov d3, #0.5
    fmul d2, d2, d3
    ldr w10, [x9]
    scvtf d0, w10
    fadd d0, d0, d2
    ldr w10, [x9, #8]
    scvtf d1, w10
    fadd d1, d1, d2
7:  bl Lrabbit_face
    bl Lrabbit_hop
8:  ubfx w22, w21, #1, #1           ; on the ground
    str w22, [x19, #U_WASGND]
    ; RabbitMoveControl.tick: it waits on the ground, and in flight has its last speed back
    fmov d2, #1.5
    tst w21, #EF2_INWATER
    ldr d0, [x20, #AI_MSPD]
    fcsel d1, d2, d0, ne
    fcmp d0, #0.0
    b.le 81f
    str d1, [x20, #AR_SPEED]
81: ldr w9, [x20, #AI_FLAGS]
    and w9, w9, #AIF_JUMP
    ldr w10, [x19, #U_HOPPING]
    orr w9, w9, w10
    cbz w22, 82f
    cbnz w9, 82f
    str xzr, [x20, #AI_MSPD]
    mov x0, x19
    movi d0, #0
    bl _ai_set_speed
    b 9f
82: ldr w9, [x20, #AI_MOP]
    cmp w9, #MOP_MOVE
    ccmp w9, #MOP_JUMP, #4, ne
    b.ne 9f
    ldr d0, [x20, #AR_SPEED]
    tst w21, #EF2_INWATER
    fmov d2, #1.5
    fcsel d0, d2, d0, ne
    str d0, [x20, #AI_MSPD]
9:  LEAVE

; nextnode(x20 AI*) -> x9 the path's next node or 0. Leaf, clobbers x10, x11 only.
Lnextnode:
    mov w10, #AI_PATH
    add x10, x20, x10
    mov x9, #0
    ldr w11, [x10, #PH_HAS]
    cbz w11, 1f
    ldp w11, w9, [x10, #PH_LEN]
    cmp w9, w11
    add x10, x10, #PH_NODES
    add x9, x10, w9, uxtw #4
    csel x9, x9, xzr, lo
1:  ret

; rabbit_ai(EN*): the tick's part before the travel: idling, the AI, the jump control, the leap.
; The shared code would make every rabbit jump like a cow, so the leap happens here and the jump
; delay keeps the shared one away.
Lrabbit_ai:
    ENTER 16
    mov x19, x0
    ldr x20, [x0, #EN_AI]
    mov x0, x19
    bl _lead_on                         ; no idling on a lead (isLeashed: 1 to 3)
    sub w10, w0, #1
    ldr w9, [x19, #U_IDLE]
    cmp w9, #0
    b.gt 1f
    cmp w10, #3
    b.lo 1f
    ldr w10, [x19, #EN_AGE]
    str w10, [x19, #U_RESTS]
    bl Lrabbit_idle
    b 2f
1:  ldr w10, [x19, #U_CHOP]
    cmp w10, #0
    b.gt 2f
    sub w9, w9, #1
    str w9, [x19, #U_IDLE]
2:  ldr w9, [x20, #AI_FLAGS]        ; so that the flag means "asked for in this tick"
    bic w9, w9, #AIF_JUMPING
    str w9, [x20, #AI_FLAGS]
    mov x0, x19
    bl _ai_step
    ldr w9, [x20, #AI_FLAGS]
    tst w9, #AIF_JUMPING
    b.eq 3f
    bl Lrabbit_hop
3:  ldr w10, [x19, #U_HOPPING]
    ldr w9, [x20, #AI_FLAGS]
    bfi w9, w10, #1, #1
    str w9, [x20, #AI_FLAGS]
    cbz w10, 9f
    bl Lrabbit_leap
9:  LEAVE

; leap(x19 EN*, x20 AI*): Rabbit.jumpFromGround, when the shared conditions for a jump hold
Lrabbit_leap:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp d8, d9, [sp, #16]
    str d10, [sp, #32]
    ldr w9, [x19, #E_JDELAY]
    cbnz w9, 9f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_GROUND
    b.eq 9f
    tst w9, #EF2_INLAVA
    b.ne 9f
    tst w9, #EF2_INWATER
    b.eq 1f
    ldr s0, [x19, #E_EYE]           ; deep water: the shared code swims up
    fcvt d0, s0
    FD d1, 0x3fd999999999999a
    movi d2, #0
    fcmp d0, d1
    fcsel d1, d2, d1, mi
    ldr d0, [x19, #E_WATERH]
    fcmp d0, d1
    b.gt 9f
1:  ; how high: 0.5 against a wall or up a step, 0.2 at a walk, else 0.3
    ldr d0, [x19, #EN_POS+8]
    fmov d1, #0.5
    fadd d0, d0, d1
    FS s8, 0x3f000000
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_HCOLLIDE
    b.ne 2f
    bl Lnextnode
    cbz x9, 11f
    ldr w10, [x9, #4]
    scvtf d1, w10
    fcmp d1, d0
    b.gt 2f
11: ldr d1, [x20, #AI_MW+8]
    fcmp d1, d0
    b.gt 2f
    FS s8, 0x3e4ccccd
    ldr d0, [x20, #AI_MSPD]
    FD d1, 0x3fe3333333333333       ; 0.6
    fcmp d0, d1
    b.ls 2f
    FS s8, 0x3e99999a
2:  ; the block's jump factor and Jump Boost, out of the shared jump
    ldr d9, [x19, #EN_VEL+8]
    FD d0, 0xc08f400000000000       ; -1000
    str d0, [x19, #EN_VEL+8]
    mov x0, x19
    bl _ent_jump
    ldr d0, [x19, #EN_VEL+8]
    str d9, [x19, #EN_VEL+8]
    fcvt s10, d0
    ADR x9, _ent_g
    ldr w1, [x9, #G_XJUMP]
    mov x0, x19
    bl _ent_effect
    add w0, w0, #1
    scvtf s1, w0
    FS s0, 0x3dcccccd
    fmul s1, s0, s1                 ; 0.1 a level
    fsub s0, s10, s1
    FS s2, 0x3e99999a
    fmov s3, #0.5
    fmov s4, #1.0
    fcmp s0, s2
    fcsel s3, s4, s3, gt            ; only honey differs from 1
    FS s0, 0x3ed70a3d               ; 0.42
    fdiv s2, s8, s0
    fmul s0, s0, s2
    fmul s0, s0, s3
    fadd s0, s0, s1
    fcvt d0, s0
    fmaxnm d0, d0, d9
    str d0, [x19, #EN_VEL+8]
    ; from a standstill it also kicks off forward
    ldr d0, [x20, #AI_MSPD]
    fcmp d0, #0.0
    b.le 3f
    ldr d0, [x19, #EN_VEL]
    ldr d1, [x19, #EN_VEL+16]
    fmul d0, d0, d0
    fmul d1, d1, d1
    fadd d0, d0, d1
    FD d1, 0x3f847ae147ae147b       ; 0.01
    fcmp d0, d1
    b.pl 3f
    ldr x9, [x19, #EN_MOVE]
    ldr w10, [x19, #EN_MOVE+8]
    str x9, [sp, #40]
    str w10, [sp, #48]
    ldr w9, [x19, #P_AGE]
    fmov s0, #1.5
    fmov s1, #0.5
    cmp w9, #0
    fcsel s0, s1, s0, lt
    fmov s1, #1.0
    str wzr, [x19, #EN_MOVE]
    str s0, [x19, #EN_MOVE+4]
    str s1, [x19, #EN_MOVE+8]
    mov x0, x19
    FS s0, 0x3dcccccd
    bl _ent_move_relative
    ldr x9, [sp, #40]
    ldr w10, [sp, #48]
    str x9, [x19, #EN_MOVE]
    str w10, [x19, #EN_MOVE+8]
3:  mov w9, #15
    STPO wzr, w9, x19, U_CHOP
    mov w9, #10
    str w9, [x19, #E_JDELAY]
    mov x0, x19
    mov w1, #1
    bl Levent
9:  ldr d10, [sp, #32]
    ldp d8, d9, [sp, #16]
    ldp x29, x30, [sp], #64
    ret

; _passive_rabbit_step(EN*): Rabbit.aiStep: both jump clocks. The hop ends the tick after 15.
FN _passive_rabbit_step
    LDPO w9, w10, x0, U_HOP
    cmp w9, w10
    b.ne 1f
    cbz w10, 2f
    STPO wzr, wzr, x0, U_HOP
    str wzr, [x0, #U_HOPPING]
    b 2f
1:  add w9, w9, #1
    str w9, [x0, #U_HOP]
2:  LDPO w9, w10, x0, U_CHOP
    cmp w9, w10
    b.ne 3f
    STPO wzr, wzr, x0, U_CHOP
    ret
3:  add w9, w9, #1
    str w9, [x0, #U_CHOP]
    ret

; _passive_rabbit_kind(EN*, w1 variant): Rabbit.setVariant: 99 is the killer: armor 8, five more
; attack damage and goals of its own. The name "The Killer Bunny" is left to whoever keeps names.
FN _passive_rabbit_kind
    strb w1, [x0, #P_VAR]
    cmp w1, #EVIL
    b.eq 1f
    ret
1:  ENTER 16
    mov x19, x0
    fmov s0, #8.0
    str s0, [x19, #E_ARMOR]
    ldr x20, [x19, #EN_AI]
    cbz x20, 9f
    ldr w9, [x20, #AR_EVIL]
    cbnz w9, 9f
    mov w9, #1
    str w9, [x20, #AR_EVIL]
.macro ADDGOAL which, prio, goal, params
    mov x0, x19
    mov w1, #\which
    mov w2, #\prio
    GOT x3, \goal
    ADR x4, \params
    bl _ai_goal_add
.endm
    ADDGOAL 0, 4, _gl_melee, Lp_evilbite
    ADDGOAL 1, 1, _gl_hurt_by, Lp_alert
    ADDGOAL 1, 2, _gl_nearest, Lp_seeplayer
    ADDGOAL 1, 2, _gl_nearest, Lp_seewolf
9:  LEAVE

; rabbit_bite(EN*, who) -> 1 if it hurt. Only the killer bites with a sound.
Lrabbit_bite:
    ENTER 16
    mov x19, x0
    ROW x9, x0
    ldr s0, [x9, #S_ATTACK]
    ldrb w20, [x19, #P_VAR]
    cmp w20, #EVIL
    b.ne 1f
    fmov s1, #5.0
    fadd s0, s0, s1
1:  bl Lbite_for
    mov w21, w0
    cbz w0, 9f
    cmp w20, #EVIL
    b.ne 9f
    bl Lwobble
    fmov s1, s0
    fmov s0, #1.0
    mov x0, x19
    ID w1, I_SNDBITE
    bl Lplay
9:  mov w0, w21
    LEAVE

; Rabbit.RaidGardenGoal: walks to ripe carrots and eats one age of them. Vanilla's own continue test
; asks for a block that is still wanted and not found, so the goal ends after its first tick and only
; its path goes on; it eats when it starts within a block of the crop.
GOALDEF _gl_raid, GF_MOVE | GF_JUMP | GF_EVERY, Lraid_use, Lno, Lmb_start, 0, Lraid_tick
Lraid_ok:                           ; (EN*, x, y, z): ripe carrots on ground for crops
    ENTER 16
    mov x19, x0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    ldr x9, [x0, #EN_AI]
    ldr w9, [x9, #AR_WANTS]
    mov w0, #0
    cbz w9, 9f
    ldr x0, [x19, #EN_LEVEL]        ; the crop first: it is rare
    mov w1, w20
    add w2, w21, #1
    mov w3, w22
    bl _lvl_get
    ADR x9, Lcarrots
    ldr w9, [x9, #28]
    cmp w0, w9
    mov w0, #0
    b.ne 9f
    mov w1, w20
    mov w2, w21
    mov w3, w22
    bl Lstaterec
    ldrh w1, [x0, #ST_BLOCK]
    ID w0, I_TCROPS
    bl Lbiometag
9:  LEAVE
Lraid_use:
    ENTER 16
    mov x19, x0
    mov x20, x2
    mov x21, x3
    ldr w9, [x20, #MB_NEXT]
    cmp w9, #0
    b.le 1f
    sub w9, w9, #1
    str w9, [x20, #MB_NEXT]
    b 8f
1:  adrp x9, _passive_mob_griefing@PAGE
    ldr w9, [x9, _passive_mob_griefing@PAGEOFF]
    cbz w9, 8f
    str wzr, [x20, #MB_X]           ; canRaid
    ldr w9, [x19, #U_CARROT]
    cmp w9, #0
    cset w22, le
    ldr x9, [x19, #EN_AI]
    str w22, [x9, #AR_WANTS]
    add x0, x19, #EN_RNG
    mov w1, #200
    bl _lr_bound
    add w0, w0, #201
    lsr w0, w0, #1
    str w0, [x20, #MB_NEXT]
    cbz w22, 8f
    mov x0, x19
    mov x2, x20
    mov x3, x21
    bl Lmb_find
    str w0, [x20, #MB_X]
    b 9f
8:  mov w0, #0
9:  LEAVE
Lraid_tick:
    ENTER 16
    mov x19, x0
    mov x20, x2
    bl Lmb_tick
    ldp w21, w22, [x20, #MB_POS]
    ldr w23, [x20, #MB_POS+8]
    add w22, w22, #1                ; the crop
    scvtf d0, w21
    scvtf d1, w22
    scvtf d2, w23
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    ldr x9, [x19, #EN_AI]
    fmov s3, #10.0
    ldr s4, [x9, #AI_HEADX]
    mov x0, x19
    bl _ai_look_speed
    ldr w9, [x20, #MB_THERE]
    cbz w9, 9f
    ldr w9, [x20, #MB_X]
    cbz w9, 5f
    ldr x24, [x19, #EN_LEVEL]
    mov x0, x24
    mov w1, w21
    mov w2, w22
    mov w3, w23
    bl _lvl_get
    mov w25, w0
    ADR x9, Lcarrots
    mov w10, #0
1:  ldr w11, [x9, w10, uxtw #2]
    cmp w11, w25
    b.eq 2f
    add w10, w10, #1
    cmp w10, #8
    b.lo 1b
    b 5f
2:  ID w4, I_AIR
    mov w26, w10
    cbz w10, 3f
    sub w10, w10, #1
    ldr w4, [x9, w10, uxtw #2]
3:  mov x0, x24
    mov w1, w21
    mov w2, w22
    mov w3, w23
    mov w5, #UPD_CLIENTS
    bl _lvl_set
    cbz w26, 4f
    mov x0, x24
    mov w1, #2001
    mov w2, w21
    mov w3, w22
    mov w4, w23
    mov w5, w25
    bl _lvl_event
4:  mov w9, #40
    str w9, [x19, #U_CARROT]
5:  str wzr, [x20, #MB_X]
    mov w9, #10
    str w9, [x20, #MB_NEXT]
9:  LEAVE

; ================================================================ fish: cod and salmon
; flock_delay(x19 EN*): 100..110 goal ticks to the next look for a school
Lflock_delay:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x19, #EN_RNG
    mov w1, #200
    bl _lr_bound
    mov w9, #20
    udiv w10, w0, w9
    msub w0, w10, w9, w0
    add w0, w0, #201
    lsr w0, w0, #1
    str w0, [x19, #U_FLOCKT]
    ldp x29, x30, [sp], #16
    ret

; leader(EN*) -> x0 its leader, alive, or 0. Keeps only what _ai_who keeps.
Lleader:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x0, #U_LEADER
    bl _ai_who
    cmp x0, #1
    b.ls 1f
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_ALIVE
    csel x0, x0, xzr, ne
    b 2f
1:  mov x0, #0
2:  ldp x29, x30, [sp], #16
    ret
; fish_free(EN*) -> 1: it swims about on its own only while it follows no one
Lfish_free:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lleader
    cmp x0, #0
    cset w0, eq
    ldp x29, x30, [sp], #16
    ret
; schoolmax(EN*) -> w0: 5 salmon, 8 cod. Leaf.
Lschoolmax:
    ldrb w9, [x0, #P_SPEC]
    cmp w9, #SP_SALMON+1
    mov w0, #8
    mov w9, #5
    csel w0, w9, w0, eq
    ret
; roomy(EN*) -> w0 1: it leads a school with room (canBeFollowed)
Lroomy:
    ldr w10, [x0, #U_FLOCK]
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lschoolmax
    add w9, w10, #1
    cmp w9, w0
    cset w0, lt
    cmp w10, #0
    csel w0, w0, wzr, gt
    ldp x29, x30, [sp], #16
    ret

; schoolmates(x19 EN*, x20 EN *out[64]) -> w0 count: living fish of its kind within 8 blocks, itself
; included, in the order of vanilla's section search: x, z, then y; inside a section as they came
Lschoolmates:
    ENTER 48
    mov x0, sp
    fmov d0, #8.0
    fmov d1, #8.0
    fmov d2, #8.0
    bl Laround
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    mov x2, x20
    mov w3, #64
    bl _ent_in_box
    mov w21, w0
    mov w22, #0                     ; read
    mov w23, #0                     ; kept
    ldrb w24, [x19, #P_SPEC]
1:  cmp w22, w21
    b.hs 9f
    ldr x25, [x20, w22, uxtw #3]
    add w22, w22, #1
    ldr w9, [x25, #EN_FLAGS]
    tst w9, #EF2_ALIVE
    b.eq 1b
    ldr w9, [x25, #EN_TYPE]
    ldr w10, [x19, #EN_TYPE]
    cmp w9, w10
    b.ne 1b
    mov x0, x25
    bl _passive_new                 ; one that has not ticked yet has no school state
    mov x0, x25
    bl Lsectionkey
    mov x26, x0
    mov w27, w23                    ; insertion keeps equal ones in order
2:  cbz w27, 3f
    sub w9, w27, #1
    ldr x28, [x20, w9, uxtw #3]
    mov x0, x28
    bl Lsectionkey
    cmp x0, x26
    b.ls 3f
    str x28, [x20, w27, uxtw #3]
    sub w27, w27, #1
    b 2b
3:  str x25, [x20, w27, uxtw #3]
    add w23, w23, #1
    b 1b
9:  mov w0, w23
    LEAVE
; sectionkey(EN*) -> x0: its section as one number that sorts by x, z, y. Leaf.
Lsectionkey:
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    asr w9, w9, #4
    asr w10, w10, #4
    asr w11, w11, #4
    add w9, w9, #1, lsl #12         ; 4096 down to 0: sections stay positive to 30 million blocks
    mov w12, #(1 << 21)
    add w9, w9, w12
    add w10, w10, #512
    add w11, w11, w12
    and x0, x10, #0xffff
    orr x0, x0, x11, lsl #16
    orr x0, x0, x9, lsl #40
    ret

; join(EN *fish, EN *leader): startFollowing, unless another took it first
Ljoinschool:
    ENTER 16
    mov x19, x0
    mov x20, x1
    bl Lleader
    cbnz x0, 9f
    add x0, x19, #U_LEADER
    mov x1, x20
    bl _ai_remember
    ldr w9, [x20, #U_FLOCK]
    add w9, w9, #1
    str w9, [x20, #U_FLOCK]
9:  LEAVE

; FollowFlockLeaderGoal
GOALDEF _gl_school, 0, Lsch_use, Lsch_cont, Lsch_start, Lsch_stop, Lsch_tick
Lsch_use:
    ENTER 512
    mov x19, x0
    ldr w9, [x0, #U_FLOCK]
    cmp w9, #0
    b.gt 8f
    bl Lleader
    cbnz x0, 7f
    ldr w9, [x19, #U_FLOCKT]
    cmp w9, #0
    b.le 1f
    sub w9, w9, #1
    str w9, [x19, #U_FLOCKT]
    b 8f
1:  bl Lflock_delay
    mov x20, sp
    bl Lschoolmates
    mov w21, w0
    ; the first leader with room, else itself
    mov x22, x19
    mov w23, #0
2:  cmp w23, w21
    b.hs 3f
    ldr x24, [x20, w23, uxtw #3]
    add w23, w23, #1
    mov x0, x24
    bl Lroomy
    cbz w0, 2b
    mov x22, x24
3:  mov x0, x19
    bl Lschoolmax
    ldr w9, [x22, #U_FLOCK]
    add w9, w9, #1
    sub w25, w0, w9                 ; room; the limit counts the leader before it is skipped
    mov w23, #0
4:  cmp w23, w21
    b.hs 6f
    cmp w25, #0
    b.le 6f
    ldr x24, [x20, w23, uxtw #3]
    add w23, w23, #1
    mov x0, x24
    bl Lleader
    cbnz x0, 4b
    sub w25, w25, #1
    cmp x24, x22
    b.eq 4b
    mov x0, x24
    mov x1, x22
    bl Ljoinschool
    b 4b
6:  mov x0, x19
    bl Lleader
    cbz x0, 8f
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
Lsch_cont:
    ENTER 16
    mov x19, x0
    bl Lleader
    cbz x0, 9f
    mov x1, x0
    bl Lfar
    FD d1, 0x405e400000000000       ; 121
    fcmp d0, d1
    cset w0, ls
9:  LEAVE
Lsch_start:
    str wzr, [x0, #U_FLOCKR]
    ret
Lsch_stop:
    ENTER 16
    mov x19, x0
    add x0, x0, #U_LEADER
    bl _ai_who
    STPO xzr, xzr, x19, U_LEADER
    cmp x0, #1
    b.ls 9f
    ldr w9, [x0, #U_FLOCK]
    sub w9, w9, #1
    str w9, [x0, #U_FLOCK]
9:  LEAVE
Lsch_tick:
    ldr w9, [x0, #U_FLOCKR]
    sub w9, w9, #1
    str w9, [x0, #U_FLOCKR]
    cmp w9, #0
    b.gt 1f
    mov w9, #5
    str w9, [x0, #U_FLOCKR]
    ENTER 16
    mov x19, x0
    bl Lleader
    cbz x0, 9f
    mov x1, x0
    mov x0, x19
    mov w2, #1
    fmov d0, #1.0
    bl _nav_move_who
9:  LEAVE
1:  ret

; fish_ai(EN*): on land it flops first (AbstractFish.aiStep), then thinks
Lfish_ai:
    ENTER 16
    mov x19, x0
    ldr w9, [x0, #EN_FLAGS]
    mov w10, #(EF2_GROUND | EF2_VCOLLIDE | EF2_INWATER)
    and w10, w9, w10
    cmp w10, #(EF2_GROUND | EF2_VCOLLIDE)
    b.ne 1f
    bic w9, w9, #EF2_GROUND
    str w9, [x0, #EN_FLAGS]
    bl Lflop
    fmov d8, d0
    bl Lflop
    ldr d1, [x19, #EN_VEL+16]
    fadd d1, d1, d0
    str d1, [x19, #EN_VEL+16]
    ldp d1, d2, [x19, #EN_VEL]
    fadd d1, d1, d8
    FS s3, 0x3ecccccd
    fcvt d3, s3
    fadd d2, d2, d3
    FD d3, 0x3f689374bc6a7efa           ; 0.003: hardly any motion is dropped after the hop, _ent_living_tick did it before
    movi d4, #0
    fabs d5, d1
    fcmp d5, d3
    fcsel d1, d4, d1, mi
    ldr d0, [x19, #EN_VEL+16]
    fabs d5, d0
    fcmp d5, d3
    fcsel d0, d4, d0, mi
    str d0, [x19, #EN_VEL+16]
    stp d1, d2, [x19, #EN_VEL]
    mov x0, x19
    bl Lpitch
    fmov s1, s0
    fmov s0, #1.0
    ADR x9, Lids
    ldrb w10, [x19, #P_SPEC]
    sub w10, w10, #(SP_COD+1)
    add x9, x9, w10, uxtw #2
    ldr w1, [x9, #I_SNDFLOP]
    mov x0, x19
    bl Lplay
1:  mov x0, x19
    bl _ai_step
    LEAVE
; flop(x19 EN*) -> d0: (f * 2 - 1) * 0.05
Lflop:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x19, #EN_RNG
    bl _lr_float
    fmov s1, #2.0
    fmul s0, s0, s1
    fmov s1, #1.0
    fsub s0, s0, s1
    FS s1, 0x3d4ccccd
    fmul s0, s0, s1
    fcvt d0, s0
    ldp x29, x30, [sp], #16
    ret

; fish_move(EN*, AI*): FishMoveControl.tick
Lfish_move:
    ENTER 16
    mov x19, x0
    mov x20, x1
    ldr w9, [x0, #E_PF]
    tst w9, #PF_EYEW
    b.eq 1f
    ldr d0, [x0, #EN_VEL+8]         ; it floats up a little
    FD d1, 0x3f747ae147ae147b
    fadd d0, d0, d1
    str d0, [x0, #EN_VEL+8]
1:  ldr w9, [x20, #AI_MOP]
    cmp w9, #MOP_MOVE
    b.ne 8f
    bl _nav_done
    cbnz w0, 8f
    ldr d0, [x20, #AI_MSPD]
    ldr d1, [x20, #AI_SPEEDATTR]
    fmul d0, d0, d1
    fcvt s0, d0
    ldr s1, [x19, #EN_SPEED]
    fsub s0, s0, s1
    fmov s2, #0.125
    fmul s0, s0, s2
    fadd s8, s1, s0
    fmov s0, s8
    mov x0, x19
    bl _ai_set_speed
    ldp d0, d1, [x20, #AI_MW]
    ldr d2, [x20, #AI_MW+16]
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fsub d9, d0, d3
    fsub d1, d1, d4
    fsub d10, d2, d5
    fcmp d1, #0.0
    b.eq 2f
    fmul d3, d9, d9
    fmul d4, d1, d1
    fmul d5, d10, d10
    fadd d3, d3, d4
    fadd d3, d3, d5
    fsqrt d3, d3
    fdiv d1, d1, d3
    fcvt d0, s8
    fmul d0, d0, d1
    FD d1, 0x3fb999999999999a
    fmul d0, d0, d1
    ldr d1, [x19, #EN_VEL+8]
    fadd d1, d1, d0
    str d1, [x19, #EN_VEL+8]
2:  fcmp d9, #0.0
    b.ne 3f
    fcmp d10, #0.0
    b.eq 9f
3:  fmov d0, d10
    fmov d1, d9
    bl Lheading
    ldr s8, [x19, #EN_YAW]          ; Mth.rotlerp, at most a quarter turn
    fsub s0, s0, s8
    bl Lwrap
    FS s1, 0x42b40000
    fminnm s0, s0, s1
    fneg s1, s1
    fmaxnm s0, s0, s1
    fadd s0, s8, s0
    FS s1, 0x43b40000
    fcmp s0, #0.0
    b.pl 4f
    fadd s0, s0, s1
    b 5f
4:  fcmp s0, s1
    b.le 5f
    fsub s0, s0, s1
5:  str s0, [x19, #EN_YAW]
    str s0, [x19, #EN_BODYYAW]
    b 9f
8:  mov x0, x19
    movi d0, #0
    bl _ai_set_speed
9:  LEAVE

; slow9(x19 EN*): its motion times 0.9
Lslow9:
    FD d3, 0x3feccccccccccccd
    ldp d0, d1, [x19, #EN_VEL]
    ldr d2, [x19, #EN_VEL+16]
    fmul d0, d0, d3
    fmul d1, d1, d3
    fmul d2, d2, d3
    stp d0, d1, [x19, #EN_VEL]
    str d2, [x19, #EN_VEL+16]
    ret

; fish_travel(EN*): AbstractFish.travelInWater. On land the ordinary rules hold.
Lfish_travel:
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.ne 1f
    tst w9, #EF2_INLAVA
    b.eq 2f
    b _ent_travel_fluid
2:  b _ent_travel_air
1:  ENTER 16
    mov x19, x0
    FS s0, 0x3c23d70a               ; 0.01
    bl _ent_move_relative
    mov x0, x19
    bl _ent_move
    bl Lslow9
    ldr x9, [x19, #EN_TARGET]
    cbnz x9, 9f
    FD d3, 0x3f747ae147ae147b       ; it sinks
    ldr d0, [x19, #EN_VEL+8]
    fsub d0, d0, d3
    str d0, [x19, #EN_VEL+8]
9:  LEAVE

; _passive_fish_step(EN*): AbstractSchoolingFish.tick: one tick in 200, drawn from the level, a leader
; that is alone forgets its school
FN _passive_fish_step
    ldr w9, [x0, #U_FLOCK]
    cmp w9, #0
    b.gt 1f
    ret
1:  ENTER 512
    mov x19, x0
    ldr x0, [x0, #EN_LEVEL]
    add x0, x0, #LVL_RNG
    mov w1, #200
    bl _lr_bound
    cmp w0, #1
    b.ne 9f
    mov x20, sp
    bl Lschoolmates
    ldr w9, [x19, #EN_FLAGS]
    and w9, w9, #EF2_ALIVE          ; itself is in the count while it lives
    cmp w0, w9
    b.hi 9f
    str wzr, [x19, #U_FLOCK]
9:  LEAVE

; _passive_salmon_size(EN*): its box: half, whole or half again by P_VAR
FN _passive_salmon_size
    ROW x9, x0
    ldp s0, s1, [x9, #S_W]
    ldr s2, [x9, #S_EYE]
    ldrb w10, [x0, #P_VAR]
    fmov s3, #1.0
    fmov s4, #0.5
    fmov s5, #1.5
    cmp w10, #0
    fcsel s3, s4, s3, eq
    cmp w10, #2
    fcsel s3, s5, s3, eq
    fmul s0, s0, s3
    fmul s1, s1, s3
    fmul s2, s2, s3
    ldr x9, [x0, #EN_AI]
    cbz x9, 1f
    str s2, [x9, #AI_EYE]
1:  b _ent_set_size

; ================================================================ squid
; speed(x19 EN*): how fast the tentacles beat: 1 / (f + 1) * 0.2
Lsquid_speed:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x19, #EN_RNG
    bl _lr_float
    fmov s1, #1.0
    fadd s0, s0, s1
    fdiv s0, s1, s0
    FS s1, 0x3e4ccccd
    fmul s0, s0, s1
    str s0, [x19, #U_TSPD]
    ldp x29, x30, [sp], #16
    ret

; squid_travel(EN*): Squid.travel: it moves by its velocity and nothing else
Lsquid_travel:
    b _ent_move

; SquidRandomMovementGoal: now and then another direction, always one out of the water
GOALDEF _gl_squid_move, 0, Lyes, 0, 0, 0, Lsqm_tick
Lsqm_tick:
    ENTER 16
    mov x19, x0
    mov x20, x1
    ldr w9, [x0, #EN_NOACTION]
    cmp w9, #100
    b.le 1f
    STPO xzr, xzr, x20, AS_VEC
    str xzr, [x20, #AS_VEC+16]
    b 9f
1:  add x0, x19, #EN_RNG
    mov w1, #25
    bl _lr_bound
    cbz w0, 2f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.eq 2f
    LDPO d0, d1, x20, AS_VEC
    ldr d2, [x20, #AS_VEC+16]
    fcmp d0, #0.0
    b.ne 9f
    fcmp d1, #0.0
    b.ne 9f
    fcmp d2, #0.0
    b.ne 9f
2:  add x0, x19, #EN_RNG
    bl _lr_float
    FS s1, 0x40490fdb
    fmul s0, s0, s1
    fmov s1, #2.0
    fmul s8, s0, s1
    add x0, x19, #EN_RNG
    bl _lr_float
    FS s1, 0x3e4ccccd
    fmul s0, s0, s1
    FS s1, 0xbdcccccd
    fadd s0, s1, s0
    fcvt d0, s0
    str d0, [x20, #AS_VEC+8]
    fcvt d0, s8
    bl _jm_cos
    FS s1, 0x3e4ccccd
    fmul s0, s0, s1
    fcvt d0, s0
    str d0, [x20, #AS_VEC]
    fcvt d0, s8
    bl _jm_sin
    FS s1, 0x3e4ccccd
    fmul s0, s0, s1
    fcvt d0, s0
    str d0, [x20, #AS_VEC+16]
9:  LEAVE

; SquidFleeGoal: away from whoever hit it last, within 10 blocks
GOALDEF _gl_squid_flee, GF_EVERY, Lsqf_use, 0, 0, 0, Lsqf_tick
; hitter(x19 EN*, x0 TI*) -> w0 1 with the last attacker's data
Lhitter:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    ldr x0, [x19, #EN_AI]
    cbz x0, 1f
    add x0, x0, #AI_HURTBY
    bl _ai_who
    cbz x0, 1f
    ldr x1, [sp, #16]
    bl _ai_info
1:  cmp x0, #0
    cset w0, ne
    ldp x29, x30, [sp], #32
    ret
Lsqf_use:
    ENTER TI_SIZE
    mov x19, x0
    mov x0, sp
    bl Lhitter
    cbz w0, 9f
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_INWATER
    mov w0, #0
    b.eq 9f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldp d3, d4, [sp, #TI_POS]
    ldr d5, [sp, #TI_POS+16]
    bl Lfar3
    FD d1, 0x4059000000000000       ; 100
    fcmp d0, d1
    cset w0, mi
9:  LEAVE
Lsqf_tick:
    ENTER TI_SIZE
    mov x19, x0
    mov x20, x1
    mov x0, sp
    bl Lhitter
    cbz w0, 9f
    ldp d8, d9, [x19, #EN_POS]
    ldr d10, [x19, #EN_POS+16]
    ldp d3, d4, [sp, #TI_POS]
    ldr d5, [sp, #TI_POS+16]
    fsub d3, d8, d3
    fsub d4, d9, d4
    fsub d5, d10, d5
    fadd d0, d8, d3
    fadd d1, d9, d4
    fadd d2, d10, d5
    fmov d8, d3
    fmov d9, d4
    fmov d10, d5
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    bl Lstaterec
    ldr w9, [x0, #ST_FLAGS]
    tst w9, #SF_AIR
    cset w21, ne
    b.ne 1f
    ldrb w9, [x0, #ST_FLUID]
    cmp w9, #1                      ; water
    b.ne 9f
1:  fmul d0, d8, d8
    fmul d1, d9, d9
    fmul d2, d10, d10
    fadd d0, d0, d1
    fadd d0, d0, d2
    fsqrt d0, d0
    fcmp d0, #0.0
    b.le 3f
    fmov d1, #3.0
    fmov d2, #5.0
    fcmp d0, d2
    b.le 2f
    fsub d3, d0, d2
    fdiv d3, d3, d2
    fsub d1, d1, d3
2:  fcmp d1, #0.0
    b.le 3f
    fmul d8, d8, d1
    fmul d9, d9, d1
    fmul d10, d10, d1
3:  movi d0, #0
    cmp w21, #0
    fcsel d9, d0, d9, ne
    fmov d0, #20.0
    fdiv d8, d8, d0
    fdiv d9, d9, d0
    fdiv d10, d10, d0
    STPO d8, d9, x20, AS_VEC
    str d10, [x20, #AS_VEC+16]
9:  LEAVE

; ink(x19 EN*): Squid.spawnInk: the squirt, and 30 particles of three draws each that no one shows yet
Link:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x20, [sp, #16]
    mov x0, x19
    bl Lpitch
    fmov s1, s0
    ROW x9, x19
    ldr s0, [x9, #S_VOLUME]
    mov x0, x19
    ID w1, I_SNDINK
    bl Lplay
    mov w20, #90
1:  add x0, x19, #EN_RNG
    bl _lr_float
    subs w20, w20, #1
    b.ne 1b
    ldr x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ease10(s0 value, s1 goal, s2 share) -> s0 value + (goal - value) * share
.macro TOWARDS v, goal, share
    fsub \goal, \goal, \v
    fmul \goal, \goal, \share
    fadd \v, \v, \goal
.endm

; _passive_squid_step(EN*): Squid.aiStep after the travel: the beat, the push, the turn
FN _passive_squid_step
    ENTER 16
    mov x19, x0
    ldr w20, [x0, #EN_FLAGS]
    ldr s0, [x0, #U_TANG]
    str s0, [x0, #U_TANGO]
    ldr s0, [x0, #U_XROT]
    str s0, [x0, #U_XROTO]
    ldr s0, [x0, #U_ZROT]
    str s0, [x0, #U_ZROTO]
    ldr s8, [x0, #U_TENT]
    ldr s0, [x0, #U_TSPD]
    fadd s8, s8, s0
    fcvt d0, s8
    FD d1, 0x401921fb54442d18       ; 2 pi
    fcmp d0, d1
    b.le 1f
    FS s0, 0x40c90fdb
    fsub s8, s8, s0
    add x0, x19, #EN_RNG
    mov w1, #10
    bl _lr_bound
    cbnz w0, 11f
    bl Lsquid_speed
11: mov x0, x19
    mov w1, #19
    bl Levent
1:  str s8, [x19, #U_TENT]
    FS s9, 0x40490fdb               ; pi
    tst w20, #EF2_INWATER
    b.eq 5f
    ldr s10, [x19, #U_RSPD]
    fcmp s8, s9
    b.pl 3f
    fdiv s11, s8, s9
    fmul s0, s11, s11
    fmul s0, s0, s9
    fcvt d0, s0
    bl _jm_sin
    fmul s0, s0, s9
    fmov s1, #0.25
    fmul s0, s0, s1
    str s0, [x19, #U_TANG]
    fmov s0, #0.75
    fcmp s11, s0
    b.le 2f
    fmov s10, #1.0
    ldr x9, [x19, #EN_AI]           ; the end of a stroke pushes it
    cbz x9, 4f
    LDPO x10, x11, x9, AS_VEC
    ldr x9, [x9, #AS_VEC+16]
    stp x10, x11, [x19, #EN_VEL]
    str x9, [x19, #EN_VEL+16]
    b 4f
2:  FS s0, 0x3f4ccccd
    fmul s10, s10, s0
    b 4f
3:  str wzr, [x19, #U_TANG]
    bl Lslow9
    FS s0, 0x3f7d70a4
    fmul s10, s10, s0
4:  str s10, [x19, #U_RSPD]
    ldr d0, [x19, #EN_VEL]
    ldr d1, [x19, #EN_VEL+16]
    fmul d2, d0, d0
    fmul d3, d1, d1
    fadd d2, d2, d3
    fsqrt d12, d2
    bl _proj_atan2
    fcvt s0, d0
    fneg s0, s0
    FS s11, 0x42652ee0              ; 57.295776
    fmul s0, s0, s11
    FS s13, 0x3dcccccd
    ldr s1, [x19, #EN_BODYYAW]
    TOWARDS s1, s0, s13
    str s1, [x19, #EN_BODYYAW]
    str s1, [x19, #EN_YAW]
    fmul s0, s9, s10
    fmov s1, #1.5
    fmul s0, s0, s1
    ldr s1, [x19, #U_ZROT]
    fadd s1, s1, s0
    str s1, [x19, #U_ZROT]
    fmov d0, d12
    ldr d1, [x19, #EN_VEL+8]
    bl _proj_atan2
    fcvt s0, d0
    fneg s0, s0
    fmul s0, s0, s11
    ldr s1, [x19, #U_XROT]
    TOWARDS s1, s0, s13
    str s1, [x19, #U_XROT]
    b 9f
5:  fcvt d0, s8                     ; on land it only falls and flaps
    bl _jm_sin
    fabs s0, s0
    fmul s0, s0, s9
    fmov s1, #0.25
    fmul s0, s0, s1
    str s0, [x19, #U_TANG]
    ADR x9, _ent_g
    ldr w1, [x9, #G_XLEVIT]
    mov x0, x19
    bl _ent_effect
    tbnz w0, #31, 6f
    add w0, w0, #1
    scvtf d0, w0
    FD d1, 0x3fa999999999999a       ; 0.05
    fmul d8, d1, d0
    b 7f
6:  mov x0, x19
    bl _ent_gravity
    ldr d1, [x19, #EN_VEL+8]
    fsub d8, d1, d0
7:  FS s0, 0x3f7ae148
    fcvt d0, s0
    fmul d0, d8, d0
    str xzr, [x19, #EN_VEL]
    str d0, [x19, #EN_VEL+8]
    str xzr, [x19, #EN_VEL+16]
    ldr s1, [x19, #U_XROT]
    FS s0, 0xc2b40000               ; -90
    FS s2, 0x3ca3d70a
    TOWARDS s1, s0, s2
    str s1, [x19, #U_XROT]
9:  LEAVE

; ================================================================ bat
; solidabove(x19 EN*) -> w0: a full block above its cell, to hang from. Vanilla asks for a redstone
; conductor; the pack has no such flag, so glass and the like count too.
Lsolidabove:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lblockpos
    add w2, w2, #1
    bl Lstaterec
    ldr w9, [x0, #ST_FLAGS]
    tst w9, #SF_FULLCOLL
    cset w0, ne
    ldp x29, x30, [sp], #16
    ret

; bat_custom(EN*, AI*): Bat.customServerAiStep
Lbat_custom:
    ENTER 32
    mov x19, x0
    ldr w9, [x0, #U_HANGS]
    cbz w9, 3f
    bl Lsolidabove
    cbz w0, 2f
    add x0, x19, #EN_RNG
    mov w1, #200
    bl _lr_bound
    cbnz w0, 1f
    add x0, x19, #EN_RNG
    mov w1, #360
    bl _lr_bound
    scvtf s0, w0
    str s0, [x19, #EN_HEADYAW]
1:  mov x0, x19                     ; a player within 4 blocks whom it sees, creative ones too
    bl Lherepv
    cbz x9, 9f
    ldr w10, [x9, #PV_FLAGS]
    mov w11, #(TIF_ALIVE | TIF_SPECTATOR)
    and w10, w10, w11
    cmp w10, #TIF_ALIVE
    b.ne 9f
    bl Lpdist
    fmov d1, #16.0
    fcmp d0, d1
    b.hi 9f
    mov x1, #1
    bl _ai_sees
    cbz w0, 9f
2:  str wzr, [x19, #U_HANGS]        ; off it goes
    bl Lblockpos
    mov w4, w3
    mov w3, w2
    mov w2, w1
    ldr x0, [x19, #EN_LEVEL]
    mov w1, #1025
    mov w5, #0
    bl _lvl_event
    b 9f

3:  ldr w20, [x19, #U_HASGOAL]
    cbz w20, 4f
    LDPO w1, w2, x19, U_GOAL
    ldr w3, [x19, #U_GOAL+8]
    ldr x9, [x19, #EN_LEVEL]
    ldr w9, [x9, #LVL_MINY]
    cmp w2, w9
    cset w20, gt
    b.le 4f
    bl Lstaterec
    ldr w9, [x0, #ST_FLAGS]
    tst w9, #SF_AIR
    cset w20, ne
4:  cbz w20, 5f
    add x0, x19, #EN_RNG
    mov w1, #30
    bl _lr_bound
    cbz w0, 5f
    LDPO w9, w10, x19, U_GOAL
    ldr w11, [x19, #U_GOAL+8]
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d1, d1, d3
    fadd d2, d2, d3
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    bl Lfar3
    fmov d1, #4.0
    fcmp d0, d1
    b.pl 6f
5:  ; another place: up to 6 away, a little more up than down
    ldp d8, d9, [x19, #EN_POS]
    ldr d10, [x19, #EN_POS+16]
.macro OFFS n                       ; d0 = rand(n)
    add x0, x19, #EN_RNG
    mov w1, #\n
    bl _lr_bound
    scvtf d0, w0
.endm
    OFFS 7
    fadd d8, d8, d0
    OFFS 7
    fsub d8, d8, d0
    OFFS 6
    fadd d9, d9, d0
    fmov d0, #2.0
    fsub d9, d9, d0
    OFFS 7
    fadd d10, d10, d0
    OFFS 7
    fsub d10, d10, d0
    fcvtms w9, d8
    fcvtms w10, d9
    fcvtms w11, d10
    STPO w9, w10, x19, U_GOAL
    str w11, [x19, #U_GOAL+8]
    mov w20, #1
6:  str w20, [x19, #U_HASGOAL]
    LDPO w9, w10, x19, U_GOAL
    ldr w11, [x19, #U_GOAL+8]
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fmov d3, #0.5
    fadd d0, d0, d3
    fadd d2, d2, d3
    FD d3, 0x3fb999999999999a
    fadd d1, d1, d3
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    ldp d3, d4, [x19, #EN_VEL]
    ldr d5, [x19, #EN_VEL+16]
    FS s16, 0x3dcccccd              ; (double)0.1f
    fcvt d16, s16
.macro STEER d, v, top              ; v += (sign(d) * top - v) * 0.1
    fmov d17, #1.0
    fneg d18, d17
    fcmp \d, #0.0
    fcsel \d, d17, \d, gt
    fcsel \d, d18, \d, mi
    fmul \d, \d, \top
    fsub \d, \d, \v
    fmul \d, \d, d16
    fadd \v, \v, \d
.endm
    fmov d6, #0.5
    FS s7, 0x3f333333
    fcvt d7, s7
    STEER d0, d3, d6
    STEER d1, d4, d7
    STEER d2, d5, d6
    stp d3, d4, [x19, #EN_VEL]
    str d5, [x19, #EN_VEL+16]
    fmov d0, d5
    fmov d1, d3
    bl Lheading
    ldr s8, [x19, #EN_YAW]
    fsub s0, s0, s8
    bl Lwrap
    fadd s0, s8, s0
    str s0, [x19, #EN_YAW]
    fmov s0, #0.5
    str s0, [x19, #EN_MOVE+8]       ; the move control takes it back in this same tick, as vanilla's
    add x0, x19, #EN_RNG
    mov w1, #100
    bl _lr_bound
    cbnz w0, 9f
    bl Lsolidabove
    cbz w0, 9f
    mov w9, #1
    str w9, [x19, #U_HANGS]
9:  LEAVE

; _passive_bat_step(EN*): Bat.tick: hanging it sticks to the ceiling, flying it sinks slowly
FN _passive_bat_step
    ldr w9, [x0, #U_HANGS]
    cbnz w9, 1f
    ldr d0, [x0, #EN_VEL+8]
    FD d1, 0x3fe3333333333333
    fmul d0, d0, d1
    str d0, [x0, #EN_VEL+8]
    ret
1:  stp xzr, xzr, [x0, #EN_VEL]
    str xzr, [x0, #EN_VEL+16]
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    ldr s3, [x0, #EN_HEIGHT]
    fcvt d3, s3
    frintm d1, d1
    fmov d4, #1.0
    fadd d1, d1, d4
    fsub d1, d1, d3
    b _ent_set_pos

; ================================================================ horse, not ridden
; rears(x19 EN*): standIfPossible: 20 ticks on its hind legs, and it stops grazing. Leaf.
Lrears:
    mov w9, #20
    str w9, [x19, #U_STAND]
    str wzr, [x19, #U_GRAZING]
    ret
; still(EN*) -> w0: it grazes or rears and does nothing else. Leaf.
Lstill:
    ldr w9, [x0, #U_STAND]
    ldr w10, [x0, #U_GRAZING]
    cmp w9, #0
    cset w0, gt
    cmp w10, #0
    csinc w0, w0, wzr, eq
    ret
; horsemate(EN*, EN *other) -> 1: both tame, grown, whole and in love (Horse.canMate)
Lhorsemate:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x1, [sp, #16]
    ldr w9, [x0, #EN_TYPE]
    ldr w10, [x1, #EN_TYPE]
    cmp w9, w10
    mov w9, #0
    b.ne 1f
    bl 2f
    cbz w9, 1f
    ldr x0, [sp, #16]
    bl 2f
1:  mov w0, w9
    ldp x29, x30, [sp], #32
    ret
2:  ldr w9, [x0, #P_BITS]           ; one of them: w9 = ready
    ubfx w9, w9, #1, #1
    LDPO w10, w11, x0, P_AGE
    cmp w10, #0
    csel w9, w9, wzr, ge
    cmp w11, #0
    csel w9, w9, wzr, gt
    ldp s0, s1, [x0, #EN_HEALTH]
    fcmp s0, s1
    csel w9, w9, wzr, ge
    ret

; RandomStandGoal: from 400 ticks after the last time, ever more likely, it may rear
GOALDEF _gl_horse_stand, 0, Lhs_use, Lno, Lhs_start
Lhs_use:
    ENTER 16
    mov x19, x0
    mov x20, x2
    ldr w9, [x20]                   ; the state starts at 0 and stands for -400
    add w9, w9, #1
    str w9, [x20]
    subs w21, w9, #400
    b.le 8f
    add x0, x19, #EN_RNG
    mov w1, #1000
    bl _lr_bound
    cmp w0, w21
    b.ge 8f
    str wzr, [x20]
    mov x0, x19
    bl Lstill
    cbnz w0, 8f
    add x0, x19, #EN_RNG
    mov w1, #10
    bl _lr_bound
    cmp w0, #0
    cset w0, eq
    b 9f
8:  mov w0, #0
9:  LEAVE
Lhs_start:
    ENTER 16
    mov x19, x0
    bl Lrears
    mov x0, x19
    mov w1, #K_AMBIENT
    bl Lsound
    mov w1, w0
    mov x0, x19
    fmov s0, #1.0
    fmov s1, #1.0
    bl Lplay
    LEAVE

; horse_ai(EN*): the tail's draw, then the AI unless it grazes or rears (isImmobile)
Lhorse_ai:
    ENTER 16
    mov x19, x0
    add x0, x0, #EN_RNG
    mov w1, #200
    bl _lr_bound
    ldr w9, [x19, #U_TAIL]
    cmp w0, #0
    csinc w9, w9, wzr, ne
    cbz w9, 1f
    add w9, w9, #1
    cmp w9, #8
    csel w9, w9, wzr, le
1:  str w9, [x19, #U_TAIL]
    mov x0, x19
    bl _mount_ridden                ; its rider steers it, even while it rears
    cbnz w0, 3f
    mov x0, x19
    bl Lstill
    cbnz w0, 2f
    mov x0, x19
    bl _ai_step
3:  LEAVE
2:  ldr x9, [x19, #EN_AI]
    ldr w10, [x9, #AI_FLAGS]
    bic w10, w10, #AIF_JUMPING
    str w10, [x9, #AI_FLAGS]
    str wzr, [x19, #EN_MOVE]
    str wzr, [x19, #EN_MOVE+8]
    LEAVE

; _passive_horse_step(EN*): AbstractHorse.aiStep and tick: slow healing, grazing, the rear's clock, a
; bred foal keeps to its mother
FN _passive_horse_step
    ENTER 512
    mov x19, x0
    ldr w9, [x0, #EN_FLAGS]
    tbz w9, #0, 2f
    add x0, x19, #EN_RNG
    mov w1, #900
    bl _lr_bound
    cbnz w0, 1f
    fmov s0, #1.0
    bl Lheal
1:  mov x0, x19
    bl _mount_player
    cbnz w0, 2f                     ; not with the player on its back
    ldr w9, [x19, #U_GRAZING]
    cbnz w9, 2f
    add x0, x19, #EN_RNG
    mov w1, #300
    bl _lr_bound
    cbnz w0, 2f
    bl Lblockpos
    sub w2, w2, #1
    bl Lstaterec
    ldrh w9, [x0, #ST_BLOCK]
    ID w10, I_GRASSB
    cmp w9, w10
    b.ne 2f
    mov w9, #1
    str w9, [x19, #U_GRAZING]
    str wzr, [x19, #U_GRAZE]
2:  ldr w9, [x19, #U_GRAZING]
    cbz w9, 3f
    ldr w9, [x19, #U_GRAZE]
    add w9, w9, #1
    str w9, [x19, #U_GRAZE]
    cmp w9, #50
    b.le 3f
    str wzr, [x19, #U_GRAZE]
    str wzr, [x19, #U_GRAZING]
3:  ldr w9, [x19, #U_STAND]
    subs w9, w9, #1
    b.lt 4f
    str w9, [x19, #U_STAND]
4:  mov x0, x19
    bl _mount_anim
    ; followMommy
    ldr w9, [x19, #P_BITS]
    tst w9, #PB_BRED
    b.eq 9f
    ldr w9, [x19, #P_AGE]
    tbz w9, #31, 9f
    ldr w9, [x19, #U_GRAZING]
    cbnz w9, 9f
    ldr x9, [x19, #EN_AI]
    cbz x9, 9f
    mov x0, sp
    fmov d0, #16.0
    fmov d1, #16.0
    fmov d2, #16.0
    bl Laround
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    add x2, sp, #48
    mov w3, #56
    bl _ent_in_box
    mov w20, w0
    mov w21, #0
    mov x22, #0
    FD d8, 0x4070000000000000       ; 256
5:  cmp w21, w20
    b.hs 7f
    add x9, sp, #48
    ldr x1, [x9, w21, uxtw #3]
    add w21, w21, #1
    cmp x1, x19
    b.eq 5b
    ldr w9, [x1, #EN_FLAGS]
    tbz w9, #0, 5b
    ldrb w9, [x1, #P_SPEC]
    ldr w10, [x1, #EN_TYPE]
    ldr w11, [x19, #EN_TYPE]
    cmp w10, w11
    ccmp w9, #SP_HORSE+1, #0, eq
    b.ne 5b
    ldr w9, [x1, #P_BITS]
    tst w9, #PB_BRED
    b.eq 5b
    bl Lfar
    fcmp d0, d8
    b.hi 5b
    b.ne 6f
    cbnz x22, 5b                    ; the first of equals
6:  fmov d8, d0
    mov x22, x1
    b 5b
7:  cbz x22, 9f
    fmov d0, #4.0
    fcmp d8, d0
    b.ls 9f
    ldp d0, d1, [x22, #EN_POS]
    ldr d2, [x22, #EN_POS+16]
    fcvtms w1, d0
    fcvtms w2, d1
    fcvtms w3, d2
    mov w4, #0
    mov x0, x19
    bl _nav_create
    mov x1, x0
    ldr x9, [x19, #EN_AI]
    ldr d0, [x9, #AI_NSPD]
    mov x0, x19
    bl _nav_start
9:  LEAVE

; What a horse makes of its food (mounts.rs eating): health, seconds of growth, temper, love
.section __TEXT,__const
.p2align 2
Lhfood:
    .float 2
    .long 20, 3, 0
    .float 1
    .long 30, 3, 0
    .float 20
    .long 180, 0, 0
    .float 3
    .long 60, 3, 0
    .float 3
    .long 60, 3, 0
    .float 4
    .long 60, 5, 1
    .float 10
    .long 240, 10, 1
    .float 10
    .long 240, 10, 1
.text

; horsefeed(x19 EN*, w22 item) -> w0 1 if it ate
Lhorsefeed:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x20, x21, [sp, #16]
    stp x24, x25, [sp, #32]
    ADR x9, Lids
    add x9, x9, #I_HFOOD
    mov w10, #0
1:  ldr w11, [x9, w10, uxtw #2]
    cmp w11, w22
    b.eq 2f
    add w10, w10, #1
    cmp w10, #8
    b.lo 1b
    mov w0, #0
    b 9f
2:  ADR x20, Lhfood
    add x20, x20, w10, uxtw #4
    mov w21, #0                     ; used
    mov w24, #0                     ; in love
    ldr w25, [x19, #P_BITS]
    ldr w9, [x20, #12]
    cbz w9, 3f
    tbz w25, #1, 3f                 ; PB_TAME
    LDPO w9, w10, x19, P_AGE
    cbnz w9, 3f
    cmp w10, #0
    b.gt 3f
    mov w9, #600
    str w9, [x19, #P_LOVE]
    ADR x9, _passive_player_uuid
    ldp x10, x11, [x9]
    STPO x10, x11, x19, P_CAUSE
    orr w25, w25, #PB_CAUSE
    str w25, [x19, #P_BITS]
    mov w21, #1
    mov w24, #1
3:  bl Lbelow
    b.pl 4f
    ldr s0, [x20]
    bl Lheal
    mov w21, #1
4:  mov x0, x19
    bl Lcanageup
    cbz w0, 6f
    mov w21, #1
.rept 3                             ; the place of the green sparkle
    add x0, x19, #EN_RNG
    bl _lr_double
.endr
    ldr w9, [x20, #4]
    mov w10, #20
    ldr w11, [x19, #P_AGE]
    madd w1, w9, w10, w11
    cmp w1, #0
    csel w1, w1, wzr, lt
    mov x0, x19
    bl _passive_set_age
6:  ldr w9, [x20, #8]
    cbz w9, 7f
    eor w10, w25, #PB_TAME
    ubfx w10, w10, #1, #1
    orr w10, w10, w21
    cbz w10, 7f
    ldr w10, [x19, #U_TEMPER]
    cmp w10, #100
    b.ge 7f
    add w9, w9, w10
    mov w10, #100
    cmp w9, w10
    csel w9, w9, w10, lt
    str w9, [x19, #U_TEMPER]
    mov w21, #1
7:  cbz w21, 8f
    mov x0, x19
    bl Lsync
    bl Lwobble
    fmov s1, s0
    fmov s0, #1.0
    ADR x9, Lids
    ldr w10, [x19, #P_AGE]
    lsr w10, w10, #31
    add x9, x9, w10, uxtw #2
    ldr w1, [x9, #I_SNDMUNCH]
    mov x0, x19
    bl Lplay
    cbz w24, 8f
    mov x0, x19
    mov w1, #18
    bl Levent
8:  mov w0, w21
9:  ldp x20, x21, [sp, #16]
    ldp x24, x25, [sp, #32]
    ldp x29, x30, [sp], #64
    ret

; the click on a horse. Riding and its saddle are mount.s's, which was asked before; its inventory is missing
Lclick_horse:
    cbz w22, Lpass
    mov x0, x19
    bl _mount_taken
    cbnz w0, Lpass
    ldr w9, [x19, #P_BITS]
    ldr w10, [x19, #P_AGE]
    tbnz w10, #31, 1f
    tbz w9, #1, 2f                  ; a tame grown one: sneaking opens its inventory
    ADR x10, _ai_player
    ldr w10, [x10, #PV_FLAGS]
    tst w10, #TIF_SNEAK
    b.ne Lpass
    b 2f
1:  ID w10, I_GOLDEN                ; a foal and a golden dandelion that did nothing
    cmp w22, w10
    b.eq Lpass
2:  ldr w0, [x23, #S_FOOD]
    mov w1, w22
    bl Lbiometag
    cbz w0, 3f
    bl Lhorsefeed
    cbnz w0, Lconsumed
    b Lpass
3:  ldr w9, [x19, #P_BITS]
    tbnz w9, #1, Lpass
    ldr w9, [x19, #U_STAND]         ; makeMad
    cmp w9, #0
    b.gt Lused
    bl Lrears
    mov x0, x19
    mov w1, #K_ANGRY
    bl _passive_voice
    b Lused

; the click on a fish: a water bucket takes it along (Bucketable.bucketMobPickup)
Lclick_fish:
    ID w9, I_WATERB
    cmp w22, w9
    b.ne Lpass
    ID w1, I_SNDFILL
    mov x0, x19
    fmov s0, #1.0
    fmov s1, #1.0
    bl Lplay
    ADR x9, _passive_give
    stp xzr, xzr, [x9]
    str xzr, [x9, #16]
    str xzr, [x9, #24]
    ADR x10, Lids
    sub w11, w24, #SP_COD
    add x10, x10, w11, uxtw #2
    ldr w10, [x10, #I_FISHB]
    str w10, [x9, #SK_ITEM]
    mov w10, #1
    str w10, [x9, #SK_COUNT]
    mov x0, x19
    bl _ent_remove
    mov w0, #PR_SWAPPED
    LEAVE

; the click on a golem: an iron ingot mends 25 health
Lclick_golem:
    ID w9, I_INGOT
    cmp w22, w9
    b.ne Lpass
    bl Lbelow
    b.pl Lpass
    fmov s0, #25.0
    bl Lheal
    bl Lwobble
    fmov s1, s0
    fmov s0, #1.0
    mov x0, x19
    ID w1, I_SNDREPAIR
    bl Lplay
    b Lconsumed

; ================================================================ iron golem
; spares(EN*, who) -> 1: never a creeper, and one a player built never a player
Lgolem_spares:
    cmp x1, #1
    b.hi 1f
    ldr w0, [x0, #P_BITS]
    ubfx w0, w0, #9, #1             ; PB_BUILT
    ret
1:  ldr w9, [x1, #EN_TYPE]
    ID w10, I_ECREEPER
    cmp w9, w10
    cset w0, eq
    ret

; golem_hit(EN*, who) -> 1 if it hurt: IronGolem.doHurtTarget: half to one and a half times its
; damage, and whom it hits flies up. The player is thrown by _passive_toss_player_fn.
Lgolem_hit:
    ENTER 16
    mov x19, x0
    mov x20, x1
    mov w9, #10
    str w9, [x19, #U_ARMS]
    mov w1, #4
    bl Levent
    ROW x9, x19
    ldr s8, [x9, #S_ATTACK]
    fcvtzs w1, s8
    cmp w1, #0
    b.le 1f
    add x0, x19, #EN_RNG
    bl _lr_bound
    scvtf s0, w0
    fmov s1, #0.5
    fmul s8, s8, s1
    fadd s8, s8, s0
1:  mov x0, x19
    mov x1, x20
    fmov s0, s8
    bl Lbite_for
    mov w21, w0
    cbz w0, 3f
    FS s0, 0x3ecccccd
    fcvt d8, s0                     ; (double)0.4f
    cmp x20, #1
    b.hi 2f
    adrp x9, _passive_toss_player_fn@PAGE
    ldr x9, [x9, _passive_toss_player_fn@PAGEOFF]
    cbz x9, 3f
    fmov d0, d8
    blr x9
    b 3f
2:  ldr s1, [x20, #E_KBRES]
    fcvt d1, s1
    fmov d0, #1.0
    fsub d0, d0, d1
    movi d1, #0
    fmaxnm d0, d0, d1
    fmul d0, d8, d0
    ldr d1, [x20, #EN_VEL+8]
    fadd d1, d1, d0
    str d1, [x20, #EN_VEL+8]
3:  mov x0, x19
    ID w1, I_SNDPUNCH
    fmov s0, #1.0
    fmov s1, #1.0
    bl Lplay
    mov w0, w21
    LEAVE

; crack(EN*) -> w0 0 whole .. 3: Crackiness.GOLEM. Leaf.
Lcrack:
    ldp s0, s1, [x0, #EN_HEALTH]
    fdiv s0, s0, s1
    fmov s1, #0.75
    fcmp s0, s1
    cset w0, mi
    fmov s1, #0.5
    fcmp s0, s1
    cinc w0, w0, mi
    fmov s1, #0.25
    fcmp s0, s1
    cinc w0, w0, mi
    ret

; MoveTowardsTargetGoal(0.9, 32): a spot on the way to its target. State: f64[3].
.section __DATA,__const
.p2align 3
Lquarter: .double 1.5707963267948966
.text
GOALDEF _gl_approach, GF_MOVE, Lap_use, Lap_cont, Lap_start, Lap_stop
; aim(x19 EN*, x0 TI*) -> w0 1 with its target's data, d0 squared distance
Laim:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov x0, x19
    bl _ai_target
    cbz x0, 1f
    ldr x1, [sp, #16]
    bl _ai_info
    cbz w0, 1f
    ldr x9, [sp, #16]
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldp d3, d4, [x9, #TI_POS]
    ldr d5, [x9, #TI_POS+16]
    bl Lfar3
    mov w0, #1
1:  ldp x29, x30, [sp], #32
    ret
Lap_use:
    ENTER TI_SIZE
    mov x19, x0
    mov x20, x2
    mov x0, sp
    bl Laim
    cbz w0, 9f
    FD d1, 0x4090000000000000       ; 1024
    fcmp d0, d1
    mov w0, #0
    b.hi 9f
    mov x0, x19
    mov w1, #16
    mov w2, #7
    mov x3, sp                      ; TI_POS is 0
    mov x4, x20
    ADR x9, Lquarter
    ldr d0, [x9]
    bl _ai_rand_towards
9:  LEAVE
Lap_cont:
    ENTER TI_SIZE
    mov x19, x0
    bl _nav_done
    eor w0, w0, #1
    cbz w0, 9f
    mov x0, sp
    bl Laim
    cbz w0, 9f
    ldr w9, [sp, #TI_FLAGS]
    and w0, w9, #TIF_ALIVE
    FD d1, 0x4090000000000000
    fcmp d0, d1
    csel w0, w0, wzr, mi
9:  LEAVE
Lap_start:
    ldp d0, d1, [x2]
    ldr d2, [x2, #16]
    FD d3, 0x3feccccccccccccd
    b _nav_move_to
Lap_stop:
    b _nav_stop

; MoveBackToVillageGoal: when it may start, and where to
Lgolem_away:
    ADR x9, _passive_village_fn
    ldr x9, [x9]
    b 1f
Lgolem_back:
    ADR x9, _passive_village_fn
    ldr x9, [x9, #8]
1:  cbz x9, 2f
    br x9
2:  mov w0, #0
    ret

; DefendVillageTargetGoal: the player whom a villager near it thinks badly of
GOALDEF _gl_defend, GF_TARGET, Ldv_use, Ldv_cont, Ldv_start, Loh_stop
Ldv_use:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    mov x1, #1
    bl Lgolem_spares
    cbnz w0, 8f
    ADR x9, _passive_village_fn
    ldr x9, [x9, #24]
    cbz x9, 8f
    ldr x0, [sp, #16]
    blr x9
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #32
    ret
Ldv_cont:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl Ltarget_lives
    cbz w0, 9f
    ldr x0, [sp, #16]
    bl _ai_target
    mov x1, x0
    ldr x0, [sp, #16]
    bl Lgolem_spares
    cbnz w0, 8f
    ldr x0, [sp, #16]
    sub sp, sp, #TI_SIZE
    bl _ai_target
    mov x1, sp
    bl _ai_info
    mov w10, w0
    ldp d0, d1, [sp, #TI_POS]
    ldr d2, [sp, #TI_POS+16]
    add sp, sp, #TI_SIZE
    cbz w10, 8f
    ldr x9, [sp, #16]
    ldp d3, d4, [x9, #EN_POS]
    ldr d5, [x9, #EN_POS+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    mov w9, #4096                   ; 64 blocks, its follow range
    scvtf d1, w9
    fcmp d0, d1
    cset w0, ls
    b 9f
8:  mov w0, #0
9:  ldp x29, x30, [sp], #32
    ret
Ldv_start:
    mov x1, #1
    b _ai_set_target

; golem_spot(EN*, f64 out[3]) -> w0: GolemRandomStrollInVillageGoal's position: any spot on land in three of ten,
; else near a villager or one of their places
Lgolem_spot:
    ENTER 16
    mov x19, x0
    mov x20, x1
    ldr x21, [x0, #EN_LEVEL]
    add x0, x21, #LVL_RNG
    bl _lr_float
    FS s1, 0x3e99999a
    fcmp s0, s1
    b.mi 1f
    add x0, x21, #LVL_RNG
    bl _lr_float
    FS s1, 0x3f333333
    fcmp s0, s1
    cset w2, mi
    ADR x9, _passive_village_fn
    ldr x9, [x9, #16]
    cbz x9, 1f
    mov x0, x19
    mov x1, x20
    blr x9
    cbnz w0, 2f
1:  mov x0, x19
    mov w1, #10
    mov w2, #7
    mov x3, x20
    bl _ai_rand_land
2:  LEAVE

; OfferFlowerGoal: by day, one time in 8000, it holds out a poppy to a villager for 20 seconds
; State: i32 ticks, WH at + 8
GOALDEF _gl_poppy, GF_MOVE | GF_LOOK, Lpo_use, Lpo_cont, Lpo_start, Lpo_stop, Lpo_tick
Lpo_use:
    ENTER 560
    mov x19, x0
    mov x20, x2
    ADR x9, _ai_world
    ldr w9, [x9, #AW_FLAGS]
    tst w9, #AWF_BRIGHT
    b.eq 8f
    add x0, x19, #EN_RNG
    mov w1, #8000
    bl _lr_bound
    cbnz w0, 8f
    mov x0, sp
    fmov d0, #6.0
    fmov d1, #2.0
    fmov d2, #6.0
    bl Laround
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    add x2, sp, #48
    mov w3, #64
    bl _ent_in_box
    mov w21, w0
    mov w22, #0
    mov x23, #0
    FD d8, 0x4042000000000000       ; 36
1:  cmp w22, w21
    b.hs 3f
    add x9, sp, #48
    ldr x24, [x9, w22, uxtw #3]
    add w22, w22, #1
    ldr w9, [x24, #EN_FLAGS]
    tbz w9, #0, 1b
    ldr w0, [x24, #EN_TYPE]
    ADR x1, Lgifted
    bl Llisted
    cbz w0, 1b
    mov x1, x24
    bl Lfar
    fcmp d0, d8
    b.hi 1b
    b.ne 2f
    cbnz x23, 1b
2:  fmov d9, d0
    mov x0, x19
    mov x1, x24
    bl _ai_sees
    cbz w0, 1b
    fmov d8, d9
    mov x23, x24
    b 1b
3:  cbz x23, 8f
    add x0, x20, #8
    mov x1, x23
    bl _ai_remember
    mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
Lpo_cont:
    ldr w0, [x2]
    cmp w0, #0
    cset w0, gt
    ret
Lpo_start:
    mov w9, #200
    str w9, [x2]
    mov w9, #400
    str w9, [x0, #U_POPPY]
    mov w1, #11
    b Levent
Lpo_stop:
    str wzr, [x0, #U_POPPY]
    stp xzr, xzr, [x2, #8]
    mov w1, #34
    b Levent
Lpo_tick:
    ENTER TI_SIZE
    mov x19, x0
    mov x20, x2
    add x0, x2, #8
    bl _ai_who
    cbz x0, 1f
    mov x1, sp
    bl _ai_info
    cbz w0, 1f
    ldr d0, [sp, #TI_POS]
    ldr d1, [sp, #TI_EYEY]
    ldr d2, [sp, #TI_POS+16]
    fmov s3, #30.0
    fmov s4, #30.0
    mov x0, x19
    bl _ai_look_speed
1:  ldr w9, [x20]
    sub w9, w9, #1
    str w9, [x20]
    LEAVE

; _passive_golem_step(EN*): IronGolem.doPush for whom it touches, then aiStep: both clocks, the anger
FN _passive_golem_step
    ENTER 192
    mov x19, x0
    ldr w9, [x0, #EN_FLAGS]
    tbz w9, #0, 3f
    ldr x9, [x0, #EN_AI]
    cbz x9, 9f
    mov x0, sp
    movi d0, #0
    movi d1, #0
    movi d2, #0
    bl Laround
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    add x2, sp, #48
    mov w3, #16
    bl _ent_in_box
    mov w21, w0
    mov w22, #0
1:  cmp w22, w21
    b.hs 3f
    add x9, sp, #48
    ldr x24, [x9, w22, uxtw #3]
    add w22, w22, #1
    ldr w9, [x24, #EN_FLAGS]
    tbz w9, #0, 1b
    ldr w0, [x24, #EN_TYPE]
    ADR x1, Lprey_t
    bl Llisted
    cbz w0, 1b
    add x0, x19, #EN_RNG
    mov w1, #20
    bl _lr_bound
    cbnz w0, 1b
    mov x0, x19
    mov x1, x24
    bl _ai_set_target
    b 1b
3:  LDPO w9, w10, x19, U_ARMS
    sub w11, w9, #1
    cmp w9, #0
    csel w9, w11, w9, gt
    sub w11, w10, #1
    cmp w10, #0
    csel w10, w11, w10, gt
    STPO w9, w10, x19, U_ARMS
    mov x0, x19
    bl _passive_anger_step
9:  LEAVE

; _passive_xp(EN*) -> w0: the experience a player gets for killing it, drawn from its random when it
; dies (drops.rs drops_experience, base_experience). Nothing for a baby.
FN _passive_xp
    ldr w9, [x0, #P_AGE]
    tbnz w9, #31, 8f
    ldrb w9, [x0, #P_SPEC]
    cmp w9, #SP_CHICKEN+1
    b.ne 1f
    ldr w10, [x0, #P_BITS]
    tst w10, #PB_JOCKEY
    b.eq 2f
    mov w0, #10
    ret
1:  cmp w9, #SP_BAT+1
    b.eq 8f
    cmp w9, #SP_VILLAGER+1
    b.hs 8f
    cbz w9, 8f
2:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x0, #EN_RNG
    mov w1, #3
    bl _lr_bound
    add w0, w0, #1
    ldp x29, x30, [sp], #16
    ret
8:  mov w0, #0
    ret

; ================================================================ the tick and damage
; ambkind(x19 EN*) -> w0 K_* or -1: which ambient sound now (getAmbientSound)
Lambkind:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldrb w9, [x19, #P_SPEC]
    cmp w9, #SP_WOLF+1
    b.eq 1f
    cmp w9, #SP_CAT+1
    b.eq 3f
    cmp w9, #SP_BAT+1
    b.ne 2f
    ldr w9, [x19, #U_HANGS]         ; a hanging bat is silent three times in four
    cbz w9, 2f
    add x0, x19, #EN_RNG
    mov w1, #4
    bl _lr_bound
    cmp w0, #0
    csetm w0, ne                    ; K_AMBIENT is 0
    b 9f
2:  mov w0, #K_AMBIENT
    b 9f
1:  ldr w9, [x19, #P_ANGER]         ; wolf: growls when angry, pants or whines one time in three
    mov w0, #K_GROWL
    cmp w9, #0
    b.gt 9f
    add x0, x19, #EN_RNG
    mov w1, #3
    bl _lr_bound
    mov w9, w0
    mov w0, #K_AMBIENT
    cbnz w9, 9f
    mov w0, #K_PANT
    ldr w9, [x19, #P_BITS]
    tbz w9, #1, 9f
    ldr s0, [x19, #EN_HEALTH]
    fmov s1, #20.0
    fcmp s0, s1
    mov w9, #K_WHINE
    csel w0, w9, w0, mi
    b 9f
3:  ldr w9, [x19, #P_BITS]          ; cat: a stray's call, or purring
    mov w0, #K_STRAY
    tbz w9, #1, 9f
    ldr w9, [x19, #P_LOVE]
    mov w0, #K_PURR
    cmp w9, #0
    b.gt 9f
    add x0, x19, #EN_RNG
    mov w1, #4
    bl _lr_bound
    cmp w0, #0
    mov w9, #K_PURREOW
    csel w0, w9, wzr, eq            ; K_AMBIENT is 0
9:  ldp x29, x30, [sp], #16
    ret

; _passive_ambient(EN*): Mob.baseTick's part: one draw of 1000 every tick while alive
FN _passive_ambient
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    add x0, x0, #EN_RNG
    mov w1, #1000
    bl _lr_bound
    ldr w9, [x19, #P_AMB]
    add w10, w9, #1
    str w10, [x19, #P_AMB]
    cmp w0, w9
    b.ge 1f
    ROW x10, x19
    ldr w10, [x10, #S_AMBIENT]
    neg w10, w10
    str w10, [x19, #P_AMB]
    ldrb w9, [x19, #P_SPEC]
    cmp w9, #SP_VILLAGER+1
    b.ne 2f
    ADR x9, _passive_villager_fn
    ldr x9, [x9, #16]
    cbz x9, 2f
    mov x0, x19
    blr x9
    cmn w0, #2
    b.eq 2f
    tbnz w0, #31, 1f
    str w0, [sp, #24]
    mov x0, x19
    bl Lpitch
    fmov s1, s0
    ROW x9, x19
    ldr s0, [x9, #S_VOLUME]
    mov x0, x19
    ldr w1, [sp, #24]
    bl Lplay
    b 1f
2:  bl Lambkind
    mov w1, w0
    tbnz w1, #31, 1f
    mov x0, x19
    bl _passive_voice
1:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _passive_tick(EN*): one tick of a mob simulated here, called by the entity module
FN _passive_tick
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl _passive_new
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 1f
    ADR x10, _passive_ambient
    ADR x9, _ent_ambient_fn
    str x10, [x9]
1:  mov x0, x19
    bl Lsync
    ldrb w9, [x19, #P_SPEC]         ; what the species does before it moves, 0 = just its AI
    ADR x10, Lprefn
    add x10, x10, w9, uxtw #3
    ldr x1, [x10, #-8]
    ldr x9, [x19, #EN_AI]
    cmp x9, #0
    csel x1, x1, xzr, ne
    bl _ent_living_tick
    ldr w9, [x19, #EN_FLAGS]
    tbnz w9, #15, 9f                ; EF2_REMOVED
    mov x0, x19
    bl _passive_step
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _passive_step(EN*): the end of aiStep: age and love, then what the species adds
FN _passive_step
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl _passive_age_step
    ldrb w9, [x19, #P_SPEC]
    ADR x10, Lsteps
    add x10, x10, w9, uxtw #3
    ldr x9, [x10, #-8]
    mov x0, x19
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    cbz x9, 1f
    br x9
1:  ret
.section __DATA,__const
.p2align 3
Lsteps:
    .quad 0, 0, Lsheep_step, _passive_chicken_step, _passive_wolf_step, _passive_cat_step
    .quad _passive_rabbit_step, _passive_squid_step, _passive_fish_step, _passive_fish_step
    .quad _passive_bat_step, _passive_horse_step, Lvillager_after, _passive_golem_step
.text
Lvillager_after:
    ADR x9, _passive_villager_fn
    ldr x9, [x9, #24]
    cbz x9, 1f
    br x9
1:  ret
Lsheep_step:                        ; the head goes down and up again
    ldr w9, [x0, #U_EATANIM]
    subs w9, w9, #1
    b.lt 1f
    str w9, [x0, #U_EATANIM]
1:  ret

; _passive_hurt(EN*, w1 damage type, s0 amount, x2 attacker) -> 1 if it took damage. A wolf ordered to
; sit stands up on every hit, also on one that then does nothing (tame.rs); a cat stays. A hit wakes a
; bat. A squid then squirts ink, a horse may rear, a golem cracks.
FN _passive_hurt
    ENTER 32
    mov x19, x0
    mov w20, w1
    mov x21, x2
    fmov s8, s0
    bl _passive_new
    ldrb w22, [x19, #P_SPEC]
    sub w22, w22, #1
    cmp w22, #SP_WOLF
    b.ne 1f
    ldr w9, [x19, #P_BITS]
    bic w9, w9, #PB_SIT
    str w9, [x19, #P_BITS]
1:  cmp w22, #SP_BAT
    b.ne 2f
    str wzr, [x19, #U_HANGS]
2:  mov w23, #0
    cmp w22, #SP_GOLEM
    b.ne 3f
    mov x0, x19
    bl Lcrack
    mov w23, w0
3:  ; the shared rules play one hurt and one death sound per type. For this hit they become the ones
    ; of this animal: its voice, or a baby's
    ldrb w9, [x19, #P_SND]
    mov x24, #0
    mov x0, x19
    mov w1, #K_HURT
    bl Lsound
    mov w25, w0
    mov x0, x19
    mov w1, #K_DEATH
    bl Lsound
    ADR x9, _ent_g
    ldr x9, [x9, #G_TSND]
    cbz x9, 4f
    ldr w10, [x19, #EN_TYPE]
    add x24, x9, x10, lsl #3
    ldr x26, [x24]
    stp w25, w0, [x24]
4:  ldr w25, [x19, #EN_HURTTIME]    ; a mark: a hit outside the cooldown writes its own time over it
    mov w9, #-1
    str w9, [x19, #EN_HURTTIME]
    mov x0, x19
    mov w1, w20
    mov x2, x21
    fmov s0, s8
    bl _ent_living_hurt
    mov w20, w0
    ldr w9, [x19, #EN_HURTTIME]
    cmn w9, #1
    b.ne 41f
    str w25, [x19, #EN_HURTTIME]
    b 42f
41: ldr s0, [x19, #EN_HEALTH]       ; Mob.playHurtSound: the wait for the ambient sound starts again
    fcmp s0, #0.0
    b.ls 42f
    ROW x9, x19
    ldr w9, [x9, #S_AMBIENT]
    neg w9, w9
    str w9, [x19, #P_AMB]
42:
    cbz x24, 5f
    str x26, [x24]
5:  cbz w20, 9f
    cmp w22, #SP_SQUID
    b.ne 6f
    ldr x0, [x19, #EN_AI]           ; only one that somebody has hit
    cbz x0, 9f
    add x0, x0, #AI_HURTBY
    bl _ai_who
    cbz x0, 9f
    bl Link
    b 9f
6:  cmp w22, #SP_HORSE
    b.ne 7f
    add x0, x19, #EN_RNG
    mov w1, #3
    bl _lr_bound
    cbnz w0, 9f
    bl Lrears
    b 9f
7:  cmp w22, #SP_GOLEM
    b.ne 9f
    mov x0, x19
    bl Lcrack
    cmp w0, w23
    b.eq 9f
    mov x0, x19
    ID w1, I_SNDCRACK
    fmov s0, #1.0
    fmov s1, #1.0
    bl Lplay
9:  mov w0, w20
    LEAVE

; ================================================================ saving
; _passive_nbt_write(EN*, NW*): the species' own fields into the open compound (entity_nbt.rs)
FN _passive_nbt_write
    ENTER 16
    mov x19, x0
    mov x20, x1
    bl _passive_new
    ROW x21, x19
    ldr w22, [x21, #S_FLAGS]
    ldrb w23, [x19, #P_SPEC]
    sub w23, w23, #1
.macro WNUM fn, key                 ; x2 = value
    mov x0, x20
    CSTR x1, "\key"
    bl \fn
.endm
    tbz w22, #0, 1f
    ldrsw x2, [x19, #P_AGE]
    WNUM _nbtw_int, "Age"
    ldr w2, [x19, #P_BITS]
    ubfx w2, w2, #4, #1             ; PB_LOCKED
    WNUM _nbtw_byte, "AgeLocked"
    ldrsw x2, [x19, #P_FORCED]
    WNUM _nbtw_int, "ForcedAge"
1:  tbz w22, #1, 2f
    ldrsw x2, [x19, #P_LOVE]
    WNUM _nbtw_int, "InLove"
    ldr w9, [x19, #P_BITS]
    tst w9, #PB_CAUSE
    b.eq 2f
    LDPO x9, x10, x19, P_CAUSE
    CSTR x1, "LoveCause"
    bl Lnbt_uuid
2:  bl Lvarnames
    cbz x0, 3f
    ldrb w9, [x19, #P_VAR]
    ldr x2, [x0, w9, uxtw #3]
    mov x0, x20
    CSTR x1, "variant"
    bl _nbtw_string
3:  ldr w9, [x21, #S_NSND]
    cbz w9, 4f
    ldr x10, [x21, #S_VARS]
    ldrb w9, [x19, #P_SND]
    ldr x2, [x10, w9, uxtw #3]
    sub sp, sp, #48
    mov x0, sp
    CSTR x1, "minecraft:"
    mov x3, #0
    mov x4, #0
    mov x5, #0
    bl Ljoin
    mov x0, x20
    CSTR x1, "sound_variant"
    mov x2, sp
    bl _nbtw_string
    add sp, sp, #48
4:  cmp w23, #SP_CHICKEN
    b.ne 5f
    ldrsw x2, [x19, #U_EGG]
    WNUM _nbtw_int, "EggLayTime"
5:  cmp w23, #SP_SHEEP
    b.ne 9f
    ldrb w2, [x19, #P_COLOR]
    WNUM _nbtw_byte, "Color"
    ldr w2, [x19, #P_BITS]
    and w2, w2, #PB_SHEARED
    WNUM _nbtw_byte, "Sheared"
9:  bl Lrest_write
    tbz w22, #3, 11f                ; SF1_PET
    ldr w9, [x19, #P_BITS]
    tst w9, #PB_OWNED
    b.eq 10f
    LDPO x9, x10, x19, P_OWNER
    CSTR x1, "Owner"
    bl Lnbt_uuid
10: ldr w2, [x19, #P_BITS]
    ubfx w2, w2, #2, #1
    WNUM _nbtw_byte, "Sitting"
    ldrb w2, [x19, #P_COLOR]
    WNUM _nbtw_byte, "CollarColor"
11: cmp w23, #SP_WOLF
    b.ne 13f
    ldrsw x9, [x19, #P_ANGER]       ; the game time its anger ends, or -1
    mov x2, #-1
    cbz x9, 12f
    ldr x10, [x19, #EN_LEVEL]
    ldr x10, [x10, #LVL_TIME]
    add x2, x10, x9
12: WNUM _nbtw_long, "anger_end_time"
13: LEAVE

; nbt_uuid(x20 NW*, x1 name, x9 high half, x10 low half): the UUID as four ints
Lnbt_uuid:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ror x9, x9, #32
    ror x10, x10, #32
    stp x9, x10, [sp, #16]
    mov x0, x20
    add x2, sp, #16
    mov w3, #4
    bl _nbtw_ints
    ldp x29, x30, [sp], #32
    ret

; varnames(w23 species) -> x0 the names its "variant" can have, by P_VAR, or 0
Lvarnames:
    mov x0, #0
    cmp w23, #SP_PIG
    b.eq 1f
    cmp w23, #SP_COW
    b.eq 1f
    cmp w23, #SP_CHICKEN
    b.eq 1f
    cmp w23, #SP_WOLF
    b.eq 2f
    cmp w23, #SP_CAT
    b.eq 3f
    ret
1:  ADR x0, Lvn_farm
    ret
2:  ADR x0, Lvn_wolf
    ret
3:  ADR x0, Lvn_cat
    ret

; _passive_nbt_read(EN*, const NV *compound): the same fields back. What a missing or unknown value
; becomes follows Horizon: ages and love 0, an unknown variant or voice stays as it was.
FN _passive_nbt_read
    ENTER 176                       ; NV at sp, text at sp + 48
    mov x19, x0
    mov x20, x1
    bl _passive_new
    ROW x21, x19
    ldr w22, [x21, #S_FLAGS]
    ldrb w23, [x19, #P_SPEC]
    sub w23, w23, #1
.macro RINT key                     ; w0 = the number, 0 when missing
    CSTR x2, "\key"
    bl Lnbt_int
.endm
    tbz w22, #0, 1f
    RINT "ForcedAge"
    str w0, [x19, #P_FORCED]
    RINT "AgeLocked"
    ldr w9, [x19, #P_BITS]
    bic w10, w9, #PB_LOCKED
    orr w9, w9, #PB_LOCKED
    tst w0, #0xff
    csel w9, w9, w10, ne
    str w9, [x19, #P_BITS]
    RINT "Age"
    mov w1, w0
    mov x0, x19
    bl _passive_set_age
1:  tbz w22, #1, 2f
    RINT "InLove"
    str w0, [x19, #P_LOVE]
    CSTR x2, "LoveCause"
    mov w3, #PB_CAUSE
    add x4, x19, #P_CAUSE
    bl Lnbt_ruuid
2:  bl Lvarnames
    cbz x0, 3f
    mov x24, x0
    CSTR x2, "variant"
    bl Lnbt_text
    cbz w0, 3f
    mov x0, x24
    bl Lnbt_index
    tbnz w0, #31, 3f
    strb w0, [x19, #P_VAR]
3:  ldr w9, [x21, #S_NSND]
    cbz w9, 4f
    CSTR x2, "sound_variant"
    bl Lnbt_text
    cbz w0, 4f
    ldr x0, [x21, #S_VARS]
    bl Lnbt_index
    tbnz w0, #31, 4f
    strb w0, [x19, #P_SND]
4:  cmp w23, #SP_CHICKEN
    b.ne 5f
    mov x0, sp
    mov x1, x20
    CSTR x2, "EggLayTime"
    bl _nbtr_get
    cbz w0, 5f
    mov x0, sp
    bl _nbtr_int
    str w0, [x19, #U_EGG]
5:  cmp w23, #SP_SHEEP
    b.ne 9f
    RINT "Color"                    ; the low byte, and white for what is no colour
    and w0, w0, #0xff
    cmp w0, #16
    csel w0, w0, wzr, lo
    strb w0, [x19, #P_COLOR]
    RINT "Sheared"
    ldr w9, [x19, #P_BITS]
    bic w10, w9, #PB_SHEARED
    orr w9, w9, #PB_SHEARED
    tst w0, #0xff
    csel w9, w9, w10, ne
    str w9, [x19, #P_BITS]
9:  bl Lrest_read
    tbz w22, #3, 11f
    CSTR x2, "Owner"
    mov w3, #PB_OWNED
    add x4, x19, #P_OWNER
    bl Lnbt_ruuid
    RINT "Sitting"
    mov w9, #(PB_SIT | PB_SITPOSE)
    ldr w10, [x19, #P_BITS]
    bic w10, w10, w9
    orr w9, w10, w9
    tst w0, #0xff
    csel w9, w9, w10, ne
    str w9, [x19, #P_BITS]
    mov x0, sp                      ; no collar colour is red, one out of range white
    mov x1, x20
    CSTR x2, "CollarColor"
    bl _nbtr_get
    mov w9, w0
    mov w0, #14
    cbz w9, 10f
    mov x0, sp
    bl _nbtr_int
    and w0, w0, #0xff
    cmp w0, #16
    csel w0, w0, wzr, lo
10: strb w0, [x19, #P_COLOR]
    ; an owner makes it tame; the health stays as saved
    ldr w9, [x19, #P_BITS]
    ubfx w1, w9, #6, #1             ; PB_OWNED
    ldr s8, [x19, #EN_HEALTH]
    mov x0, x19
    bl _passive_set_tame
    ldr s0, [x19, #EN_MAXHP]
    fminnm s0, s8, s0
    str s0, [x19, #EN_HEALTH]
11: cmp w23, #SP_WOLF
    b.ne 12f
    mov x0, sp
    mov x1, x20
    CSTR x2, "anger_end_time"
    bl _nbtr_get
    cbz w0, 12f
    mov x0, sp
    bl _nbtr_int
    str wzr, [x19, #P_ANGER]
    ldr x9, [x19, #EN_LEVEL]
    ldr x9, [x9, #LVL_TIME]
    subs x9, x0, x9
    b.le 12f
    str w9, [x19, #P_ANGER]
12: mov x0, x19
    bl Lsync
    LEAVE

; rest_write(x19 EN*, x20 NW*, w23 species): the fields of the kinds without a flag of their own
Lrest_write:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    cmp w23, #SP_PIG
    b.ne 1f
    mov x0, x20                     ; nobody rides yet, so the steering is always at rest
    CSTR x1, "item_based_steering"
    bl _nbtw_begin
    mov x2, #0
    WNUM _nbtw_byte, "boosting"
    mov x2, #0
    WNUM _nbtw_int, "boost_time"
    mov x2, #0
    WNUM _nbtw_int, "boost_time_total"
    mov x0, x20
    bl _nbtw_end
    b 9f
1:  cmp w23, #SP_RABBIT
    b.ne 2f
    ldrb w2, [x19, #P_VAR]
    WNUM _nbtw_int, "RabbitType"
    ldrsw x2, [x19, #U_CARROT]
    WNUM _nbtw_int, "MoreCarrotTicks"
    b 9f
2:  cmp w23, #SP_BAT
    b.ne 3f
    ldr w2, [x19, #U_HANGS]
    WNUM _nbtw_byte, "BatFlags"
    b 9f
3:  cmp w23, #SP_SALMON
    b.ne 4f
    ldrb w9, [x19, #P_VAR]
    ADR x10, Lvn_salmon
    ldr x2, [x10, w9, uxtw #3]
    mov x0, x20
    CSTR x1, "type"
    bl _nbtw_string
    b 5f
4:  cmp w23, #SP_COD
    b.ne 6f
5:  ldr w2, [x19, #P_BITS]
    tst w2, #PB_BUCKET
    cset w2, ne
    WNUM _nbtw_byte, "FromBucket"
    b 9f
6:  cmp w23, #SP_GOLEM
    b.ne 7f
    ldr w2, [x19, #P_BITS]
    tst w2, #PB_BUILT
    cset w2, ne
    WNUM _nbtw_byte, "PlayerCreated"
    b 9f
7:  ; A villager writes nothing: its job, level and trades stay in the tags entsave.s keeps for it.
8:  cmp w23, #SP_HORSE
    b.ne 9f
    ldr w2, [x19, #P_BITS]
    ubfx w2, w2, #1, #1             ; PB_TAME
    WNUM _nbtw_byte, "Tame"
    ldrsw x2, [x19, #U_TEMPER]
    WNUM _nbtw_int, "Temper"
    ldr w2, [x19, #P_BITS]
    tst w2, #PB_BRED
    cset w2, ne
    WNUM _nbtw_byte, "Bred"
    ldr w2, [x19, #U_GRAZING]
    cmp w2, #0
    cset w2, ne
    WNUM _nbtw_byte, "EatingHaystack"
    ldr w9, [x19, #P_BITS]
    tst w9, #PB_OWNED
    b.eq 1f
    LDPO x9, x10, x19, P_OWNER
    CSTR x1, "Owner"
    bl Lnbt_uuid
1:  ldrb w2, [x19, #P_VAR]
    ldrb w9, [x19, #P_VAR2]
    orr w2, w2, w9, lsl #8
    WNUM _nbtw_int, "Variant"
    mov x0, x20                     ; what makes this horse differ from the next
    CSTR x1, "attributes"
    mov w2, #10
    mov w3, #3
    bl _nbtw_list
    CSTR x2, "minecraft:movement_speed"
    ldr d0, [x19, #U_SPEED]
    bl 2f
    CSTR x2, "minecraft:jump_strength"
    ldr d0, [x19, #U_JUMP]
    bl 2f
    CSTR x2, "minecraft:max_health"
    ldr s0, [x19, #EN_MAXHP]
    fcvt d0, s0
    bl 2f
9:  ldp x29, x30, [sp], #16
    ret
2:  stp x29, x30, [sp, #-32]!       ; one entry: x2 id, d0 base
    mov x29, sp
    str d0, [sp, #16]
    WNUM _nbtw_string, "id"
    ldr d0, [sp, #16]
    mov x0, x20
    CSTR x1, "base"
    bl _nbtw_double
    mov x0, x20
    bl _nbtw_end
    ldp x29, x30, [sp], #32
    ret

; rest_read(x19 EN*, x20 const NV*, w23 species): the same fields back
Lrest_read:
    ENTER 336                       ; NV at sp, text at sp + 48, a list walk at 176, an entry at 208,
                                    ; the walk through the whole compound at 256, its entry at 288
    cmp w23, #SP_RABBIT
    b.ne 2f
    RINT "RabbitType"               ; 0..5 or 99, all else is brown
    cmp w0, #EVIL
    b.eq 1f
    cmp w0, #5
    csel w0, w0, wzr, ls
1:  mov w1, w0
    mov x0, x19
    bl _passive_rabbit_kind
    RINT "MoreCarrotTicks"
    str w0, [x19, #U_CARROT]
    b 9f
2:  cmp w23, #SP_BAT
    b.ne 3f
    RINT "BatFlags"
    and w0, w0, #1
    str w0, [x19, #U_HANGS]
    b 9f
3:  cmp w23, #SP_SALMON
    b.ne 5f
    mov w24, #1                     ; medium when missing or unknown
    CSTR x2, "type"
    bl Lnbt_text
    cbz w0, 4f
    ADR x0, Lvn_salmon
    bl Lnbt_index
    cmp w0, #0
    csel w24, w0, w24, ge
4:  strb w24, [x19, #P_VAR]
    mov x0, x19
    bl _passive_salmon_size
    b 6f
5:  cmp w23, #SP_COD
    b.ne 7f
6:  RINT "FromBucket"
    mov w1, #PB_BUCKET
    bl 20f
    b 9f
7:  cmp w23, #SP_GOLEM
    b.ne 8f
    RINT "PlayerCreated"
    mov w1, #PB_BUILT
    bl 20f
    b 9f
8:  cmp w23, #SP_HORSE
    b.ne 9f
    RINT "Tame"
    mov w1, #PB_TAME
    bl 20f
    RINT "Temper"
    str w0, [x19, #U_TEMPER]
    RINT "Bred"
    mov w1, #PB_BRED
    bl 20f
    RINT "EatingHaystack"
    tst w0, #0xff
    cset w0, ne
    str w0, [x19, #U_GRAZING]
    CSTR x2, "Owner"
    mov w3, #PB_OWNED
    add x4, x19, #P_OWNER
    bl Lnbt_ruuid
    RINT "Variant"                  ; horse_look: both ids wrap around
    and w9, w0, #0xff
    ubfx w10, w0, #8, #8
    mov w11, #7
    udiv w12, w9, w11
    msub w9, w12, w11, w9
    mov w11, #5
    udiv w12, w10, w11
    msub w10, w12, w11, w10
    strb w9, [x19, #P_VAR]
    strb w10, [x19, #P_VAR2]
    ; entsave.s may have put a list with only the health before ours, so every list counts
    add x0, sp, #256
    mov x1, x20
    bl _nbtr_iter
14: add x0, sp, #256
    add x1, sp, #288
    bl _nbtr_next
    cbz w0, 9f
    cmp w0, #9
    b.ne 14b
    ldr w9, [sp, #288+28]           ; NV_KEYLEN
    cmp w9, #10
    b.ne 14b
    ldr x0, [sp, #288+32]           ; NV_KEY
    CSTR x1, "attributes"
    mov x2, #10
    bl _strncmp
    cbnz w0, 14b
    add x0, sp, #176
    add x1, sp, #288
    bl _nbtr_iter
10: add x0, sp, #176
    add x1, sp, #208
    bl _nbtr_next
    cbz w0, 14b
    cmp w0, #10
    b.ne 10b
    mov x0, sp
    add x1, sp, #208
    CSTR x2, "base"
    bl _nbtr_get
    cbz w0, 10b
    mov x0, sp
    bl _nbtr_num
    fmov d8, d0
    mov x25, x20
    add x20, sp, #208
    CSTR x2, "id"
    bl Lnbt_text
    mov x20, x25
    cbz w0, 10b
    ADR x0, Lvn_attr
    bl Lnbt_index
    cbz w0, 11f
    cmp w0, #1
    b.eq 12f
    b.gt 13f
    b 10b
11: str d8, [x19, #U_SPEED]
    b 10b
12: str d8, [x19, #U_JUMP]
    b 10b
13: fcvt s0, d8
    str s0, [x19, #EN_MAXHP]
    b 10b
9:  LEAVE
20: ldr w9, [x19, #P_BITS]          ; w1 PB_* bit as the byte w0 says
    bic w10, w9, w1
    orr w9, w9, w1
    tst w0, #0xff
    csel w9, w9, w10, ne
    str w9, [x19, #P_BITS]
    ret
.section __DATA,__const
.p2align 3
Lvn_attr: .quad Lat_speed, Lat_jump, Lat_hp, 0
.section __TEXT,__cstring,cstring_literals
Lat_speed: .asciz "movement_speed"
Lat_jump:  .asciz "jump_strength"
Lat_hp:    .asciz "max_health"
.text

; nbt_int(x20 compound, x2 key) -> w0
Lnbt_int:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    add x0, sp, #16
    mov x1, x20
    bl _nbtr_get
    cbz w0, 1f
    add x0, sp, #16
    bl _nbtr_int
1:  ldp x29, x30, [sp], #64
    ret

; nbt_text(x20 compound, x2 key) -> w0 1 with the text at the caller's sp + 48, or 0
Lnbt_text:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    add x0, sp, #16
    mov x1, x20
    bl _nbtr_get
    cmp w0, #8
    mov w0, #0
    b.ne 1f
    add x0, sp, #16
    add x1, sp, #(64+48)
    mov x2, #120
    bl _nbtr_str
    cmp w0, #0
    cset w0, gt
1:  ldp x29, x30, [sp], #64
    ret

; nbt_index(x0 names, text at the caller's sp + 48) -> its index or -1. "minecraft:" may be missing
; on either side.
Lnbt_index:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x19, x0
    add x0, sp, #(48+48)
    bl Lpath
    mov x20, x0
    mov w21, #0
1:  ldr x0, [x19, w21, uxtw #3]
    cbz x0, 2f
    bl Lpath
    mov x1, x20
    bl _strcmp
    cbz w0, 3f
    add w21, w21, #1
    b 1b
2:  mov w21, #-1
3:  mov w0, w21
    ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x29, x30, [sp], #48
    ret
; path(cstr) -> it without a leading "minecraft:"
Lpath:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _strncmp
    mov w9, w0
    ldr x0, [sp, #16]
    cbnz w9, 1f
    add x0, x0, #10
1:  ldp x29, x30, [sp], #32
    ret

; nbt_ruuid(x19 EN*, x20 compound, x2 key, w3 PB_* bit, x4 16 bytes): an int[4] sets the bit
Lnbt_ruuid:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    stp x3, x4, [sp, #64]
    ldr w9, [x19, #P_BITS]
    bic w9, w9, w3
    str w9, [x19, #P_BITS]
    add x0, sp, #16
    mov x1, x20
    bl _nbtr_get
    cmp w0, #11
    b.ne 1f
    ldr w9, [sp, #16+20]            ; NV_COUNT
    cmp w9, #4
    b.ne 1f
    ldr x9, [sp, #16]               ; NV_PTR: big-endian in place
    ldp x10, x11, [x9]
    rev x10, x10
    rev x11, x11
    ldp x3, x4, [sp, #64]
    stp x10, x11, [x4]
    ldr w9, [x19, #P_BITS]
    orr w9, w9, w3
    str w9, [x19, #P_BITS]
1:  ldp x29, x30, [sp], #80
    ret
.include "advance.inc"
.include "advweak.inc"
.include "sculkweak.inc"
.include "leadweak.inc"
.endif
.include "attrweak.inc"
