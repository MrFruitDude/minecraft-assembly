; Water animals that passive.s does not know: tropical fish, pufferfish, glow squid; what they share with the axolotl
; and the tadpole (animal_water_axolotl.s); and the buckets of all of them, those of cod and salmon too. animal_land_ops.s says how the rest of the game asks. What is still missing is in
; docs/PARITY-animal_water.md. Ported from reference/horizon crates/horizon-client/src/mobs: aquatic.rs,
; finalize.rs, entity_nbt.rs, and src/game/mobs/creatures/pufferfish_player.rs.
;
; The words at EN_DATA0 are the ones entmodel.s draws from (its ED_*). Everything else that must last lies in
; EN_EXTRA; what an animal may forget when it is loaded again (its school, a squid's push) lies in AI_USER.
;
; Another file gets only the constants and macros with
;     .set AWATER_DEFS_ONLY, 1
;     .include "../animal_water.s"
.set AI_DEFS_ONLY, 1
.include "../aicore.s"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.set PASSIVE_DEFS_ONLY, 1
.include "../passive.s"

.ifndef AWATER_INC
.set AWATER_INC, 1
; ---------------------------------------------------------------- state
.set W_D0, EN_DATA0
.set W_DFLAGS, EN_DATA0+36      ; u32 as entmodel.s: bit 1 left handed
.set WDF_LEFT, 2

.set W_SPEC, EN_EXTRA           ; u32 row of Lrows + 1, 0 = not set up yet
.set W_BITS, EN_EXTRA+4         ; u32 WB_*
.set W_AGE, EN_EXTRA+8          ; i32 below 0 baby
.set W_FORCED, EN_EXTRA+12      ; i32 ForcedAge
.set W_FTIMER, EN_EXTRA+16      ; i32 particles after a forced age-up
.set W_LOCKT, EN_EXTRA+20       ; i32 golden dandelion timer
.set W_AMB, EN_EXTRA+24         ; i32 ambient sound timer
.set W_LOVE, EN_EXTRA+28        ; i32 ticks in love
.set W_FOLLOW, EN_EXTRA+32      ; f64 random_spawn_bonus: entsave.s ESF_ANIMAL reads it here
.set W_U, EN_EXTRA+40           ; 40 bytes for the species
.set WB_BUCKET, 1               ; FromBucket
.set WB_LOCKED, 2               ; AgeLocked
.set WB_CAUSE, 4                ; W_CAUSE says who made it love
.set W_CAUSE, W_U+24            ; u64[2] uuid, Animals only

; tropical fish: ED_D0 shape 0 small 1 large, D1 body dye, D2 pattern dye, D3 pattern 0..5
.set TF_SHAPE, EN_DATA0
.set TF_BASE, EN_DATA0+4
.set TF_DYE, EN_DATA0+8
.set TF_PATTERN, EN_DATA0+12
; pufferfish: ED_D0 puff state 0..2
.set PU_STATE, EN_DATA0
.set PU_INFLATE, W_U            ; i32 inflateCounter
.set PU_DEFLATE, W_U+4          ; i32 deflateTimer
; glow squid: ED_D2..D7 body pitch, roll and tentacle angle, each with its last value (all f32)
.set GS_XROT, EN_DATA0+8
.set GS_XROTO, EN_DATA0+12
.set GS_ZROT, EN_DATA0+16
.set GS_ZROTO, EN_DATA0+20
.set GS_ANG, EN_DATA0+24
.set GS_ANGO, EN_DATA0+28
.set GS_DARK, EN_DATA0+4        ; i32 dark ticks left: in ED_D1, so that the model can dim it
.set GS_MOVE, W_U               ; f32 tentacle movement, its speed, rotation speed
.set GS_TSPD, W_U+4
.set GS_RSPD, W_U+8

; AI_USER
.set UA_VEC, AI_USER            ; squid: f64[3] where it pushes itself, as passive.s's AS_VEC
.set UA_LEADER, AI_USER         ; fish: WH of its leader
.set UA_FLOCK, AI_USER+16       ; i32 followers
.set UA_FLOCKT, AI_USER+20      ; i32 ticks to the next look for a school
.set UA_FLOCKR, AI_USER+24      ; i32 ticks to the next path

; The pack of a natural spawn, 32 bytes, zeroed before its first animal. The same words as passive.s PG_*
.set WG_SIZE, 0                 ; i32 members so far
.set WG_KIND, 4                 ; u32 0 until the first member has filled in the rest
.set WG_BABIES, 8               ; u32
.set WG_CHANCE, 12              ; f32
.set WG_VAR, 16                 ; u32 shared tropical fish variant as saved, bit 31 = there is one
.set WG_LEADER, 24              ; EN* of the school's leader
; ---------------------------------------------------------------- macros
.macro FS s, bits                   ; f32 constant, clobbers w16
    MOV32 w16, \bits
    fmov \s, w16
.endm
.macro FD d, bits                   ; f64 constant, clobbers x16
    MOV64 x16, \bits
    fmov \d, x16
.endm
.macro ROW x, e                     ; x = the row of entity e, clobbers w16
    ldr w16, [\e, #W_SPEC]
    sub w16, w16, #1
    adrp \x, _aw_rows@PAGE
    add \x, \x, _aw_rows@PAGEOFF
    lsl w16, w16, #R_SHIFT
    add \x, \x, w16, uxtw
.endm
.macro LDPO a, b, e, off            ; pairs out of an instruction's reach, clobber x16
    add x16, \e, #\off
    ldp \a, \b, [x16]
.endm
.macro STPO a, b, e, off
    add x16, \e, #\off
    stp \a, \b, [x16]
.endm

; ---------------------------------------------------------------- the species
.set R_NAME, 0                  ; cstr
.set R_SND, 8                   ; cstr after "minecraft:entity."
.set R_AI, 16                   ; SP*
.set R_NEW, 24                  ; fn(x19 EN*): the constructor's own part, after _ai_new
.set R_TICK, 32                 ; fn(EN*): before the whole tick
.set R_PRE, 40                  ; fn(EN*): the AI's turn, 0 = _ai_step
.set R_POST, 48                 ; fn(EN*): the end of aiStep, NoAI too
.set R_FIN, 56                  ; code reached by br from _awater_finalize_g
.set R_READ, 64                 ; fn(x19 EN*, x20 compound)
.set R_WRITE, 72                ; fn(x19 EN*, x20 NW*)
.set R_FLAGS, 80                ; u32 RF_*
.set R_VOL, 84                  ; f32 sound volume
.set R_BABYW, 88                ; f32 baby width, height, eye
.set R_BABYH, 92
.set R_BABYE, 96
.set R_TYPE, 100                ; from here on filled in by _awater_init
.set R_W, 104                   ; f32 adult width, height, eye
.set R_H, 108
.set R_EYE, 112
.set R_SAMB, 116                ; sounds: ambient, flop
.set R_SFLOP, 120
.set R_TFOOD, 124               ; item tag of its food
.set R_TRAVEL, 128              ; fn(EN*): E_TRAVEL
.set R_HURT, 136                ; fn(EN*, w1 damage type, s0, x2 attacker) before anything else of a hit, or 0
.set R_CALL, 144                ; fn(EN*) -> w1 its ambient sound now, -1 none. 0 = R_SAMB
.set R_FOOD, 152                ; cstr after "minecraft:", or 0
.set R_OPS, 160                 ; const AO*
.set R_CLICK, 168               ; fn(x19 EN*, w22 item held) -> w0 PR_* or -1: before the common rules, or 0
.set R_BABYAGE, 176             ; i32 the age a golden dandelion sets
.set R_EAT, 184                 ; fn(EN*): it was fed, or 0
.set R_SIZE, 256
.set R_SHIFT, 8
.set RF_AGE, 1                  ; AgeableMob
.set RF_FISH, 2                 ; AbstractFish: flops, comes in a bucket
.set RF_SCHOOL, 4
.set RF_ANIMAL, 8               ; Animal: food, love, InLove
.set RF_NOXP, 16
.set RF_NOBUCK, 32              ; an Animal no bucket takes
.set RF_GROWN, 64               ; never a baby, whatever its age says, and its save leaves the age out
.set NV_SIZE, 48                ; nbt.s
.set NW_BUF, 0
.set NW_SIZE, 32
.set TAG_COMPOUND, 10
.set AMBIENT, 120               ; getAmbientSoundInterval of all of them

.endif

.ifndef AWATER_DEFS_ONLY
.set ANIMAL_DEFS_ONLY, 1
.include "../animal_land_ops.s"
.macro ID w, off                    ; w = Lids[off], clobbers x16
    adrp x16, Lids@PAGE
    add x16, x16, Lids@PAGEOFF
    ldr \w, [x16, #\off]
.endm
; without those two files
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.globl _animal_ops_set, _name_put, _name_from_item
.weak_definition _animal_ops_set
.weak_definition _name_put
.weak_definition _name_from_item
_animal_ops_set:
_name_put:
_name_from_item:
    mov x0, #0
    ret
.macro WROW name, snd, ai, new, tick, pre, post, fin, read, write, flags, vol, bw=0, bh=0, be=0, travel=Lfish_travel, hurt=0, call=0, food, ops=Lops_fish, click=0, babyage=-24000, eat=0
    .section __TEXT,__cstring,cstring_literals
Lrn\@: .asciz "\name"
Lrs\@: .asciz "\snd"
.ifnb \food
Lrf\@: .asciz "\food"
.endif
    .section __DATA,__data
    .quad Lrn\@, Lrs\@, \ai, \new, \tick, \pre, \post, \fin, \read, \write
    .long \flags
    .float \vol, \bw, \bh, \be
    .long -1
    .float 0, 0, 0
    .long -1, -1, -1
    .quad \travel, \hurt, \call
.ifnb \food
    .quad Lrf\@
.else
    .quad 0
.endif
    .quad \ops, \click
    .long \babyage, 0
    .quad \eat
    .space R_SIZE - R_EAT - 8
.endm
.section __DATA,__data
.p2align 3
.globl _aw_rows
_aw_rows:
Lrows:
    WROW tropical_fish, tropical_fish, Lai_school, Lflock_delay, 0, Lfish_ai, Lschool_tick, Lfin_tropical, Lread_tropical, Lwrite_tropical, RF_FISH|RF_SCHOOL, 1.0
    WROW pufferfish, puffer_fish, Lai_puffer, Lpuff_size, Lpuff_tick, Lfish_ai, Lpuff_sting, Lfin_mob, Lread_puffer, Lwrite_puffer, RF_FISH, 1.0
    ; Squid.travel: by its velocity and nothing else
    WROW glow_squid, glow_squid, Lai_squid, Lsquid_speed, 0, 0, Lglow_step, Lfin_age, Lread_glow, Lwrite_glow, RF_AGE, 0.4, 0.5, 0.5, 0.37, travel=_ent_move, ops=Lops_squid
    WROW axolotl, axolotl, _ax_ai, _ax_new, _ax_tick, 0, _ax_post, _ax_finalize, _ax_read, _ax_write, RF_AGE|RF_ANIMAL, 1.0, 0.375, 0.21, 0.09375, travel=_ax_travel, hurt=_ax_hurt, call=_ax_call, food=axolotl_food, ops=Lops_animal, click=0
    WROW tadpole, tadpole, _tad_ai, _tad_new, 0, Lfish_ai, _tad_post, Lfin_mob, _tad_read, _tad_write, RF_FISH|RF_NOXP, 1.0, food=frog_food, click=_tad_click, babyage=0
    WROW dolphin, dolphin, _dol_ai, _dol_new, _dol_tick, _dol_pre, _dol_post, _dol_finalize, _dol_read, _dol_write, RF_AGE, 1.0, 0.58499998, 0.39000001549720764, 0.09375, travel=_dol_travel, call=_dol_call, food=fishes, ops=Lops_squid, click=_dol_click
    WROW frog, frog, _frog_ai, _frog_new, _frog_tick, 0, _frog_post, _frog_finalize, _frog_read, _frog_write, RF_AGE|RF_ANIMAL|RF_NOBUCK|RF_GROWN, 1.0, travel=_frog_travel, food=frog_food, ops=_frog_ops, eat=_frog_eat
.set NROWS, 7

.section __DATA,__const
.p2align 3
.macro WSP name, goals, move, movefn
\name: .quad \goals, 0
    .long 0, NAV_WATER, \move, LK_DEFAULT
    .space SP_MALUS - 32
    .quad Lm_water
    .space SP_MOVEFN - SP_MALUS - 8
    .quad \movefn
    .space SP_SIZE - SP_MOVEFN - 8
.endm
    WSP Lai_school, Lg_school, MV_GROUND, Lfish_move
    WSP Lai_puffer, Lg_puffer, MV_GROUND, Lfish_move
    WSP Lai_squid, Lg_squid, MV_NONE, 0
Lm_water:
    .long PT_WATER
    .float 0
    .long -1, 0
Lp_panic: .double 1.25
    .quad 0, 0, 0, 0
Lp_avoid: .double 1.6, 1.4
    .float 8
    .long 1
    .quad 0, 0, 0
Lp_swim: .double 1.0
    .long 40, GSTF_SWIM
    .quad 0, 0, 0
Lp_schoolswim: .double 1.0
    .long 40, GSTF_SWIM
    .quad 0, 0, Lfish_free
; The order of registration counts: aquatic.rs register
Lg_school:
    GOAL 0, _gl_panic, Lp_panic
    GOAL 2, _gl_avoid, Lp_avoid
    GOAL 4, _gl_stroll, Lp_schoolswim
    GOAL 5, _gl_flock
    GOALS_END
Lg_puffer:
    GOAL 0, _gl_panic, Lp_panic
    GOAL 2, _gl_avoid, Lp_avoid
    GOAL 4, _gl_stroll, Lp_swim
    GOAL 1, _gl_puff
    GOALS_END
Lg_squid:
    GOAL 0, _gl_squid_move          ; passive.s's: they use only AI_USER and the shared fields
    GOAL 1, _gl_squid_flee
    GOALS_END
; TropicalFish.COMMON_VARIANTS: pattern 0..11, body dye, pattern dye (aquatic.rs COMMON_TROPICAL)
Lcommon:
    .byte 7,1,7, 6,7,7, 6,7,11, 11,0,7, 1,11,7, 0,1,0, 5,6,3, 9,10,4, 11,0,14, 5,0,4, 8,0,7
    .byte 11,0,1, 3,9,6, 4,5,3, 10,14,0, 2,7,14, 9,14,0, 6,0,4, 0,14,0, 1,7,0, 3,9,4, 6,4,4
.p2align 2
.text

; Set by alive.s, all optional:
;   _awater_hurt_player_fn(x0 1, w1 damage type, s0 amount, x2 EN*) -> 1 if it hurt
;   _awater_poison_fn(w0 ticks): poison for the player
;   _awater_pt_fn(w0 WPT_*, d0-d2 position, d3-d5 velocity): one particle
; Names of mobs live in entname.s: _name_put(NW*, key, const EN*), _name_from_item(EN*, const SK*)
.set WPT_GLOW, 0
.set WPT_INK, 1                 ; glow_squid_ink
.globl _awater_puff_tick, _awater_sting      ; Pufferfish.tick and its stings alone, for the test
.globl _awater_hurt_player_fn, _awater_poison_fn, _awater_pt_fn
.zerofill __DATA,__bss,_awater_hurt_player_fn,8,3
.zerofill __DATA,__bss,_awater_poison_fn,8,3
.zerofill __DATA,__bss,_awater_pt_fn,8,3
.zerofill __DATA,__bss,Lids,96,3
.set I_TCALM, 0                 ; entity tag not_scary_for_pufferfish
.set I_STAND, 4                 ; entity type armor_stand
.set I_DMOB, 8                  ; damage type mob_attack
.set I_POISON, 12               ; effect
.set I_SUP, 16                  ; blow_up, blow_out, sting, squirt
.set I_SOUT, 20
.set I_SSTING, 24
.set I_SINK, 28
.set I_WATERB, 32               ; items water_bucket, golden_dandelion
.set I_GOLDEN, 36
.set I_TNOLOCK, 40              ; entity tag cannot_be_age_locked
.set I_SLOCK, 44                ; item.golden_dandelion.use, unuse
.set I_SUNLOCK, 48
.set I_TROPB, 52                ; item tropical_fish_bucket

; ---------------------------------------------------------------- what the others ask, and buckets
.section __DATA,__const
.p2align 3
Lops_fish:
    .quad _awater_new, _awater_finalize_g, _awater_interact, _awater_set_age, _awater_xp, 0, 0, _awater_call, _awater_bucket, 0
Lops_squid:
    .quad _awater_new, _awater_finalize_g, _awater_interact, _awater_set_age, _awater_xp, 0, Legg_baby, _awater_call, 0, 0
Lops_animal:
    .quad _awater_new, _awater_finalize_g, _awater_interact, _awater_set_age, _awater_xp, 0, _ax_egg_baby, _awater_call, _awater_bucket, 0
Lops_old:                       ; cod and salmon: all else stays passive.s's
    .quad 0, 0, _awater_interact, 0, 0, 0, 0, 0, _awater_bucket, 0

; Every animal that a bucket of water takes
.set BU_NAME, 0                 ; cstr "cod_bucket"
.set BU_SOUND, 8                ; cstr after "item.bucket."
.set BU_SAVE, 16                ; fn(x19 EN*, x20 NW*) its own components, or 0
.set BU_LOAD, 24                ; fn(x19 EN*, x20 const SK*, x22 NV* bucket_entity_data or 0), or 0
.set BU_TYPE, 32                ; i32
.set BU_ITEM, 36
.set BU_SND, 40
.set BU_DATA, 48                ; fn(x19 EN*, x20 NW*) its own part of bucket_entity_data, or 0
.set BU_SIZE, 56
.macro BUCK type, snd, save=0, load=0, data=0
    .section __TEXT,__cstring,cstring_literals
Lbn\@: .asciz "\type"
Lbs\@: .asciz "\snd"
    .section __DATA,__data
    .quad Lbn\@, Lbs\@, \save, \load
    .long -1, -1, -1, 0
    .quad \data
.endm
.section __DATA,__data
.p2align 3
Lbuckets:
    BUCK cod, fill_fish
    BUCK salmon, fill_fish, Lbs_salmon, Lbl_salmon
    BUCK tropical_fish, fill_fish, Lbs_tropical, Lbl_tropical
    BUCK pufferfish, fill_fish
    BUCK axolotl, fill_axolotl, _ax_bucket_save, _ax_bucket_load, _ax_bucket_data
    BUCK tadpole, fill_tadpole, 0, _tad_bucket_load, _tad_bucket_data
.set NBUCK, 6
.section __TEXT,__const         ; not with the other strings: the linker merges and moves those
Lsizes: .asciz "small"
    .asciz "medium"
    .asciz "large"
    .byte 0
Lpatterns:                      ; TropicalFish.Pattern: the six small ones, then the large ones
    .irp n, kob, sunstreak, snooper, dasher, brinely, spotty, flopper, stripey, glitter, blockfish, betty, clayfish
    .asciz "\n"
    .endr
    .byte 0
Ldyes:
    .irp n, white, orange, magenta, light_blue, yellow, lime, pink, gray, light_gray, cyan, purple, blue, brown, green, red, black
    .asciz "\n"
    .endr
    .byte 0
.text
.p2align 2

; ================================================================ init
; join(x0 buf, x1, x2, x3 cstr or 0): one after the other
Ljoin:
    stp x1, x2, [sp, #-32]!
    stp x3, xzr, [sp, #16]
    mov x9, sp
1:  ldr x10, [x9], #8
    cbz x10, 3f
2:  ldrb w11, [x10], #1
    cbz w11, 1b
    strb w11, [x0], #1
    b 2b
3:  strb wzr, [x0]
    add sp, sp, #32
    ret

; rowsound(x19 row, x3 ".kind") -> w0 id or -1. Needs 96 free bytes at x20
Lrowsound:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x20
    CSTR x1, "minecraft:entity."
    ldr x2, [x19, #R_SND]
    bl Ljoin
    mov x0, x20
    bl _snd_find
    ldp x29, x30, [sp], #16
    ret

; _awater_init(): ids by name, the types' own functions. After _ent_init and _ai_init
FN _awater_init
    ENTER 96
    mov x20, sp
    ADR x19, Lrows
    mov w21, #NROWS
1:  mov x0, sp
    CSTR x1, "minecraft:"
    ldr x2, [x19, #R_NAME]
    mov x3, #0
    bl Ljoin
    mov x0, sp
    bl _ent_find
    str w0, [x19, #R_TYPE]
    tbnz w0, #31, 3f
    mov w22, w0
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    mov w9, #ET_SIZE
    umaddl x9, w22, w9, x0
    ldp w10, w11, [x9, #ET_WIDTH]
    ldr w12, [x9, #ET_EYE]
    stp w10, w11, [x19, #R_W]
    str w12, [x19, #R_EYE]
    CSTR x3, ".ambient"
    bl Lrowsound
    str w0, [x19, #R_SAMB]
    CSTR x3, ".flop"
    bl Lrowsound
    str w0, [x19, #R_SFLOP]
    CSTR x3, ".hurt"
    bl Lrowsound
    mov w23, w0
    CSTR x3, ".death"
    bl Lrowsound
    ADR x9, _ent_g                  ; the living rules play these two
    ldr x9, [x9, #G_TSND]
    cbz x9, 2f
    add x9, x9, x22, lsl #3
    stp w23, w0, [x9]
2:  mov w0, w22
    ADR x1, _awater_tick
    ADR x2, _awater_hurt
    mov x3, #0
    bl _ent_register
    ldr x1, [x19, #R_OPS]
    mov w0, w22
    bl _animal_ops_set
    ldr x2, [x19, #R_FOOD]
    cbz x2, 3f
    mov x0, sp
    CSTR x1, "minecraft:"
    mov x3, #0
    bl Ljoin
    mov w0, #1
    mov x1, sp
    bl _tag_find
    str w0, [x19, #R_TFOOD]
3:  add x19, x19, #R_SIZE
    subs w21, w21, #1
    b.ne 1b

    ADR x19, Lbuckets
    mov w21, #NBUCK
4:  mov x0, sp
    CSTR x1, "minecraft:"
    ldr x2, [x19, #BU_NAME]
    mov x3, #0
    bl Ljoin
    mov x0, sp
    bl _ent_find
    str w0, [x19, #BU_TYPE]
    mov w22, w0
    mov x0, sp
    CSTR x1, "minecraft:"
    ldr x2, [x19, #BU_NAME]
    CSTR x3, "_bucket"
    bl Ljoin
    mov x0, sp
    bl _item_find
    str w0, [x19, #BU_ITEM]
    mov x0, sp
    CSTR x1, "minecraft:item.bucket."
    ldr x2, [x19, #BU_SOUND]
    mov x3, #0
    bl Ljoin
    mov x0, sp
    bl _snd_find
    str w0, [x19, #BU_SND]
    mov w0, w22
    bl _awater_owns
    cbnz w0, 5f
    mov w0, w22
    ADR x1, Lops_old
    bl _animal_ops_set
5:  add x19, x19, #BU_SIZE
    subs w21, w21, #1
    b.ne 4b

    ADR x19, Lids
    CSTR x0, "minecraft:water_bucket"
    bl _item_find
    str w0, [x19, #I_WATERB]
    CSTR x0, "minecraft:golden_dandelion"
    bl _item_find
    str w0, [x19, #I_GOLDEN]
    CSTR x0, "minecraft:tropical_fish_bucket"
    bl _item_find
    str w0, [x19, #I_TROPB]
    mov w0, #2
    CSTR x1, "minecraft:cannot_be_age_locked"
    bl _tag_find
    str w0, [x19, #I_TNOLOCK]
    CSTR x0, "minecraft:item.golden_dandelion.use"
    bl _snd_find
    str w0, [x19, #I_SLOCK]
    CSTR x0, "minecraft:item.golden_dandelion.unuse"
    bl _snd_find
    str w0, [x19, #I_SUNLOCK]
    mov w0, #2
    CSTR x1, "minecraft:not_scary_for_pufferfish"
    bl _tag_find
    str w0, [x19, #I_TCALM]
    CSTR x0, "minecraft:armor_stand"
    bl _ent_find
    str w0, [x19, #I_STAND]
    CSTR x0, "minecraft:damage_type"
    CSTR x1, "minecraft:mob_attack"
    bl _reg_find
    str w0, [x19, #I_DMOB]
    CSTR x0, "minecraft:mob_effect"
    CSTR x1, "minecraft:poison"
    bl _reg_find
    str w0, [x19, #I_POISON]
.macro SND text, off
    CSTR x0, "minecraft:entity.\text"
    bl _snd_find
    str w0, [x19, #\off]
.endm
    SND "puffer_fish.blow_up", I_SUP
    SND "puffer_fish.blow_out", I_SOUT
    SND "puffer_fish.sting", I_SSTING
    SND "glow_squid.squirt", I_SINK
    bl _brain_setup
    bl _ax_init
    bl _dol_init
    bl _frog_init
    LEAVE

; _awater_owns(w0 entity type) -> w0 1 when this module runs that type. Leaf
FN _awater_owns
    ADR x10, Lrows
    mov w11, #NROWS
1:  ldr w12, [x10, #R_TYPE]
    add x10, x10, #R_SIZE
    cmp w12, w0
    b.eq 2f
    subs w11, w11, #1
    b.ne 1b
    mov w0, #0
    ret
2:  mov w0, #1
    ret

; _awater_new(EN*): what the type's constructor does, once. Safe to repeat
FN _awater_new
    ldr w9, [x0, #W_SPEC]
    cbz w9, 1f
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    ldr w9, [x0, #EN_TYPE]
    ADR x20, Lrows
    mov w10, #1
2:  ldr w11, [x20, #R_TYPE]
    cmp w11, w9
    b.eq 3f
    add x20, x20, #R_SIZE
    add w10, w10, #1
    cmp w10, #NROWS
    b.ls 2b
    b 9f                            ; not one of ours: leave it alone
3:  movi v0.2d, #0
    STPO q0, q0, x19, EN_DATA0
    str d0, [x19, #EN_DATA0+32]
    STPO q0, q0, x19, EN_EXTRA
    STPO q0, q0, x19, EN_EXTRA+32
    str q0, [x19, #EN_EXTRA+64]
    str w10, [x19, #W_SPEC]
    mov x0, x19
    ldr x1, [x20, #R_AI]
    bl _ai_new
    ldr x9, [x20, #R_TRAVEL]
    str x9, [x19, #E_TRAVEL]
    ldr x9, [x20, #R_NEW]
    blr x9
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ================================================================ small helpers
; play(EN*, w1 sound id, s0 volume, s1 pitch): at its feet, unless it is silent
.globl _aw_play
_aw_play:
Lplay:
    tbnz w1, #31, 1f
    ldr w9, [x0, #E_PF]
    mov w10, #PF_SILENT
    tst w9, w10
    b.ne 1f
    fmov s3, s0
    fmov s4, s1
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    ldr x0, [x0, #EN_LEVEL]
    b _lvl_sound
1:  ret

; voice(EN*, w1 sound id): Mob.makeSound: the pitch is drawn even when nothing is heard
.globl _aw_voice
_aw_voice:
Lvoice:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov w20, w1
    bl _ent_voice_pitch
    fmov s1, s0
    ROW x9, x19
    ldr s0, [x9, #R_VOL]
    mov x0, x19
    mov w1, w20
    bl Lplay
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; around(x0 f64 out[6], x19 EN*, d0): its box, wider by d0 on every side. Leaf
Laround:
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    ldp s6, s7, [x19, #EN_WIDTH]
    fcvt d6, s6
    fcvt d7, s7
    fmov d16, #0.5
    fmul d6, d6, d16
    fadd d16, d6, d0
    fsub d18, d3, d16
    fsub d19, d4, d0
    stp d18, d19, [x0]
    fsub d18, d5, d16
    fadd d19, d3, d16
    stp d18, d19, [x0, #16]
    fadd d18, d4, d7
    fadd d18, d18, d0
    fadd d19, d5, d16
    stp d18, d19, [x0, #32]
    ret

; far(x19 EN*, x1 EN*) -> d0 squared distance. Leaf
Lfar:
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldp d3, d4, [x1, #EN_POS]
    ldr d5, [x1, #EN_POS+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    ret

; meets(const f64 a[6], const f64 b[6]) -> flags ne when the boxes overlap by more than nothing. Leaf
Lmeets:
    ldp q0, q1, [x0]                ; x0 y0 | z0 x1
    ldr q2, [x0, #32]               ; y1 z1
    ldp q3, q4, [x1]
    ldr q5, [x1, #32]
    ext v6.16b, v1.16b, v2.16b, #8  ; a: x1 y1
    ext v7.16b, v4.16b, v5.16b, #8  ; b: x1 y1
    fcmgt v6.2d, v6.2d, v3.2d       ; a.max > b.min
    fcmgt v7.2d, v7.2d, v0.2d
    and v6.16b, v6.16b, v7.16b
    mov d16, v2.d[1]
    fcmgt d16, d16, d4
    mov d17, v5.d[1]
    fcmgt d17, d17, d1
    and v16.8b, v16.8b, v17.8b
    fmov x9, d6
    mov x10, v6.d[1]
    fmov x11, d16
    and x9, x9, x10
    tst x9, x11
    ret

; float(x19 EN*) -> s0, from its own random
.globl _aw_float
_aw_float:
Lfloat:
    add x0, x19, #EN_RNG
    b _lr_float
; bound(x19 EN*, w1) -> w0
.globl _aw_bound
_aw_bound:
Lbound:
    add x0, x19, #EN_RNG
    b _lr_bound
; lfloat(x20 LVL*), lbound(x20 LVL*, w1): from the level's random
.globl _aw_lfloat
_aw_lfloat:
Llfloat:
    add x0, x20, #LVL_RNG
    b _lr_float
.globl _aw_lbound
_aw_lbound:
Llbound:
    add x0, x20, #LVL_RNG
    b _lr_bound
; draws(x19 EN*, w1 n): n doubles, for particles that are not shown
.globl _aw_draws
_aw_draws:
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

; sync(EN*): what the shared goals read. Leaf, keeps x0
.globl _aw_sync
_aw_sync:
Lsync:
    ldr x9, [x0, #EN_AI]
    cbz x9, 1f
    ROW x11, x0
    ldr w11, [x11, #R_FLAGS]
    ldr w10, [x0, #W_AGE]
    tst w11, #RF_AGE                ; a tadpole's age makes it no baby
    csel w10, w10, wzr, ne
    tst w11, #RF_GROWN
    bic w11, w10, w10, asr #31
    csel w10, w10, w11, eq
    str w10, [x9, #AI_GROWTH]
    ldr w10, [x0, #W_LOVE]
    str w10, [x9, #AI_INLOVE]
    ldr w10, [x0, #E_EYE]
    str w10, [x9, #AI_EYE]
1:  ret

; _awater_set_age(EN*, w1 age): AgeableMob.setAge: the baby flag and the size follow
FN _awater_set_age
    str w1, [x0, #W_AGE]
    ROW x9, x0
    ldr w10, [x9, #R_FLAGS]
    mov w11, #(RF_AGE | RF_GROWN)
    and w10, w10, w11
    cmp w10, #RF_AGE
    b.ne Lsync
    ldr w10, [x0, #EN_FLAGS]
    lsr w11, w10, #7                ; EF2_BABY
    eor w11, w11, w1, lsr #31
    tbz w11, #0, Lsync
    eor w10, w10, #EF2_BABY
    str w10, [x0, #EN_FLAGS]
    ldp s0, s1, [x9, #R_W]
    ldr s2, [x9, #R_EYE]
    tbz w1, #31, 1f
    ldp s0, s1, [x9, #R_BABYW]
    ldr s2, [x9, #R_BABYE]
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _ent_set_size
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
    b Lsync

; egg_baby(EN *child, const EN *parent): a spawn egg on its own kind: no draw, nothing to inherit
Legg_baby:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    bl _awater_new
    ldr x0, [sp, #16]
    mov w1, #-24000
    ldp x29, x30, [sp], #32
    b _awater_set_age

; age_step(x19 EN*, x20 row): AgeableMob.aiStep and Animal.aiStep (ai.rs ageable_animal_step), with the draws of
; the particles in vanilla's order
Lage_step:
    ldr w9, [x19, #W_AGE]
    ldr w10, [x19, #W_LOVE]
    LDPO w11, w12, x19, W_FTIMER    ; and W_LOCKT
    orr w9, w9, w10
    orr w11, w11, w12
    orr w9, w9, w11
    cbnz w9, 1f
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x21, [sp, #16]
    ldr w9, [x19, #W_FTIMER]
    cmp w9, #0
    b.le 2f
    tst w9, #3
    b.ne 11f
    mov w1, #3
    bl Ldraws
11: ldr w9, [x19, #W_FTIMER]
    sub w9, w9, #1
    str w9, [x19, #W_FTIMER]
2:  ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 4f
    ldr w1, [x19, #W_AGE]
    cbz w1, 4f
    tbz w1, #31, 3f
    ldr w9, [x19, #W_BITS]
    tst w9, #WB_LOCKED
    b.ne 4f
    add w1, w1, #1
    mov x0, x19
    bl _awater_set_age
    b 4f
3:  sub w1, w1, #1
    str w1, [x19, #W_AGE]
4:  mov x0, x19
    bl _awater_lock_step
    ldr w9, [x20, #R_FLAGS]
    tst w9, #RF_ANIMAL
    b.eq 9f
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 9f
    ldr w9, [x19, #W_AGE]
    ldr w10, [x19, #W_LOVE]
    cmp w9, #0
    csel w10, w10, wzr, eq
    subs w10, w10, #1
    csel w10, w10, wzr, ge
    str w10, [x19, #W_LOVE]
    b.lt 9f
    mov w11, #10
    udiv w12, w10, w11
    msub w12, w12, w11, w10
    cbnz w12, 9f
    mov w21, #3                     ; a heart: its speed, then its place
5:  add x0, x19, #EN_RNG
    bl _lr_gauss
    subs w21, w21, #1
    b.ne 5b
    mov w1, #3
    bl Ldraws
9:  mov x0, x19
    ldr x21, [sp, #16]
    ldp x29, x30, [sp], #32
    b Lsync

; _awater_lock_step(EN*): AgeableMob.makeAgeLockedParticle: 40 ticks after a golden dandelion, a particle every other
FN _awater_lock_step
    ldr w9, [x0, #W_LOCKT]
    cmp w9, #0
    b.gt 1f
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    tbnz w9, #0, 2f
    mov w1, #3
    bl Ldraws
2:  ldr w9, [x19, #W_LOCKT]
    sub w9, w9, #1
    str w9, [x19, #W_LOCKT]
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _awater_age_up(EN*, w1 seconds): AgeableMob.ageUp, forced
FN _awater_age_up
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr w10, [x0, #W_AGE]
    mov w9, #20
    madd w1, w1, w9, w10
    cmp w1, #0
    csel w1, w1, wzr, lt
    LDPO w11, w12, x0, W_FORCED     ; and W_FTIMER
    sub w9, w1, w10
    add w11, w11, w9
    mov w9, #40
    cmp w12, #0
    csel w12, w9, w12, eq
    STPO w11, w12, x0, W_FORCED
    bl _awater_set_age
    ldr w9, [x19, #W_AGE]
    cbnz w9, 1f
    mov x0, x19                     ; grown up: what was forced becomes a breeding pause
    ldr w1, [x19, #W_FORCED]
    bl _awater_set_age
1:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _awater_food(w0 item, x19 EN*) -> w0 1: Animal.isFood by its tag
FN _awater_food
    mov w1, w0
    ROW x9, x19
    ldr w0, [x9, #R_TFOOD]
    b _tag_has

; _awater_tenth(w0 ticks) -> w0 seconds: getSpeedUpSecondsWhenFeeding: a tenth of what is left. Leaf
FN _awater_tenth
    mov w9, #20
    sdiv w0, w0, w9
    scvtf s0, w0
    FS s1, 0x3dcccccd
    fmul s0, s0, s1
    fcvtzs w0, s0
    ret

; _awater_bite(EN*, who) -> w0 1 if it hurt them: Mob.doHurtTarget with its type's attack damage
FN _awater_bite
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    ldp x2, x3, [sp, #16]
    ldr w9, [x2, #EN_TYPE]
    mov w10, #ET_SIZE
    umaddl x9, w9, w10, x0
    ldr s0, [x9, #ET_ATTACK]
    mov x0, x3
    ID w1, I_DMOB
    ldp x29, x30, [sp], #32
    cmp x0, #1
    b.ls 1f
    b _ent_hurt
1:  ADR x9, _awater_hurt_player_fn
    ldr x9, [x9]
    cbz x9, 2f
    br x9
2:  mov w0, #0
    ret

; _awater_event(EN*, w1 entity event): tells the renderer, if it listens
FN _awater_event
    adrp x9, _passive_event_fn@PAGE
    ldr x9, [x9, _passive_event_fn@PAGEOFF]
    cbz x9, 1f
    br x9
1:  ret

; ================================================================ the tick and damage
; _awater_ambient(EN*): Mob.baseTick's part: one draw of 1000 every tick while alive
FN _awater_ambient
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    mov w1, #1000
    bl Lbound
    ldr w9, [x19, #W_AMB]
    add w10, w9, #1
    str w10, [x19, #W_AMB]
    cmp w0, w9
    b.ge 1f
    mov w10, #-AMBIENT
    str w10, [x19, #W_AMB]
    mov x0, x19
    bl _awater_call
1:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _awater_call(EN*): its ambient sound, now
FN _awater_call
    ROW x9, x0
    ldr w1, [x9, #R_SAMB]
    ldr x9, [x9, #R_CALL]
    cbz x9, 1f
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    blr x9
    ldr x0, [sp, #16]
    ldp x29, x30, [sp], #32
1:  tbz w1, #31, Lvoice
    ret

; _awater_tick(EN*): one tick of an animal simulated here
FN _awater_tick
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    bl _awater_new
    ROW x20, x19
    ldr w9, [x19, #EN_FLAGS]
    tbz w9, #0, 2f
    ldr x9, [x20, #R_TICK]
    cbz x9, 1f
    mov x0, x19
    blr x9
1:  mov x0, x19
    bl _awater_ambient
2:  mov x0, x19
    bl Lsync
    ldr x1, [x20, #R_PRE]
    ldr x9, [x19, #EN_AI]
    cmp x9, #0
    csel x1, x1, xzr, ne
    bl _ent_living_tick
    ldr w9, [x19, #EN_FLAGS]
    MOV32 w10, EF2_REMOVED
    tst w9, w10
    b.ne 9f
    ldr w9, [x19, #E_PF]
    tst w9, #PF_NOAI                ; without AI it still flops
    b.eq 3f
    ldr w9, [x20, #R_FLAGS]
    tst w9, #RF_FISH
    b.eq 3f
    bl Lflop
3:  ldr w9, [x20, #R_FLAGS]
    tbz w9, #0, 4f
    bl Lage_step
4:  mov x0, x19
    ldr x9, [x20, #R_POST]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    br x9
9:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; _awater_hurt(EN*, w1 damage type, s0 amount, x2 attacker) -> w0 1 if it took damage. A hit restarts the
; wait for the ambient sound. A glow squid that somebody has hit squirts ink and goes dark for 100 ticks;
; without such a somebody Squid.hurtServer answers no.
FN _awater_hurt
    ENTER 16
    mov x19, x0
    stp w1, wzr, [sp]
    mov x20, x2
    fmov s8, s0
    bl _awater_new
    ROW x9, x19
    ldr x9, [x9, #R_HURT]
    cbz x9, 10f
    mov x0, x19
    ldr w1, [sp]
    fmov s0, s8
    mov x2, x20
    blr x9
10: ldr w21, [x19, #EN_HURTTIME]    ; a mark: a hit outside the cooldown writes its own time over it
    mov w9, #-1
    str w9, [x19, #EN_HURTTIME]
    mov x0, x19
    ldr w1, [sp]
    mov x2, x20
    fmov s0, s8
    bl _ent_living_hurt
    mov w20, w0
    ldr w9, [x19, #EN_HURTTIME]
    cmn w9, #1
    b.ne 1f
    str w21, [x19, #EN_HURTTIME]
    b 2f
1:  ldr s0, [x19, #EN_HEALTH]
    fcmp s0, #0.0
    b.ls 2f
    mov w9, #-AMBIENT
    str w9, [x19, #W_AMB]
2:  cbz w20, 9f
    ROW x9, x19
    ldr x9, [x9, #R_POST]
    ADR x10, Lglow_step
    cmp x9, x10
    b.ne 9f
    mov w20, #0
    ldr x0, [x19, #EN_AI]
    cbz x0, 9f
    add x0, x0, #AI_HURTBY
    bl _ai_who
    cbz x0, 9f
    bl Link
    mov w9, #100
    str w9, [x19, #GS_DARK]
    mov w20, #1
9:  mov w0, w20
    LEAVE

; _awater_xp(EN*) -> w0: 1 to 3 from its own random, nothing for a baby
FN _awater_xp
    ROW x10, x0
    ldr w10, [x10, #R_FLAGS]
    tst w10, #RF_NOXP
    b.ne 1f
    tst w10, #RF_GROWN
    b.ne 0f
    ldr w9, [x0, #W_AGE]
    tbnz w9, #31, 1f
0:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x0, #EN_RNG
    mov w1, #3
    bl _lr_bound
    add w0, w0, #1
    ldp x29, x30, [sp], #16
    ret
1:  mov w0, #0
    ret

; ================================================================ fish
; _awater_flop(EN*)
FN _awater_flop
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl Lflop
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; flop(x19 EN*): AbstractFish.aiStep: on land it jumps about
Lflop:
    ldr w9, [x19, #EN_FLAGS]
    mov w10, #(EF2_GROUND | EF2_VCOLLIDE | EF2_INWATER)
    and w10, w9, w10
    cmp w10, #(EF2_GROUND | EF2_VCOLLIDE)
    b.eq 1f
    ret
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str d8, [sp, #16]
    bic w9, w9, #EF2_GROUND
    str w9, [x19, #EN_FLAGS]
    bl Lflop1
    fmov d8, d0
    bl Lflop1
    ldp d1, d2, [x19, #EN_VEL]
    ldr d3, [x19, #EN_VEL+16]
    fadd d1, d1, d8
    FS s4, 0x3ecccccd               ; (double)0.4f
    fcvt d4, s4
    fadd d2, d2, d4
    fadd d3, d3, d0
    stp d1, d2, [x19, #EN_VEL]
    str d3, [x19, #EN_VEL+16]
    ROW x9, x19
    ldr w1, [x9, #R_SFLOP]
    mov x0, x19
    bl Lvoice
    ldr d8, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
Lflop1:                             ; -> d0: (f * 2 - 1) * 0.05
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lfloat
    fadd s0, s0, s0
    fmov s1, #1.0
    fsub s0, s0, s1
    FS s1, 0x3d4ccccd
    fmul s0, s0, s1
    fcvt d0, s0
    ldp x29, x30, [sp], #16
    ret

Lfish_ai:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl Lflop
    mov x0, x19
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    b _ai_step

; fish_move(EN*, AI*): FishMoveControl.tick
Lfish_move:
    ENTER
    mov x19, x0
    mov x20, x1
    ldr w9, [x0, #E_PF]
    tst w9, #PF_EYEW
    b.eq 1f
    ldr d0, [x0, #EN_VEL+8]         ; it floats up a little
    FD d1, 0x3f747ae147ae147b       ; 0.005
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
    LDPO d0, d1, x20, AI_MW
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
    FD d1, 0x3fb999999999999a       ; 0.1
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
    bl _proj_atan2
    FS s1, 0x42652ee0               ; Mth.RAD_TO_DEG
    fcvt d1, s1
    fmul d0, d0, d1
    fcvt s0, d0
    FS s1, 0x42b40000               ; 90
    fsub s0, s0, s1
    ldr s8, [x19, #EN_YAW]          ; Mth.rotlerp, at most a quarter turn
    fsub s0, s0, s8
    FS s1, 0x43b40000               ; wrapDegrees
    bl _fmodf
    FS s1, 0x43b40000
    FS s2, 0x43340000
    fcmp s0, s2
    b.lt 4f
    fsub s0, s0, s1
4:  fneg s2, s2
    fcmp s0, s2
    b.pl 5f
    fadd s0, s0, s1
5:  FS s2, 0x42b40000
    fminnm s0, s0, s2
    fneg s2, s2
    fmaxnm s0, s0, s2
    fadd s0, s8, s0
    fcmp s0, #0.0
    b.pl 6f
    fadd s0, s0, s1
    b 7f
6:  fcmp s0, s1
    b.le 7f
    fsub s0, s0, s1
7:  str s0, [x19, #EN_YAW]
    str s0, [x19, #EN_BODYYAW]
    b 9f
8:  mov x0, x19
    movi d0, #0
    bl _ai_set_speed
9:  LEAVE

; slow9(x19 EN*): its motion times 0.9. Leaf
.globl _aw_slow9
_aw_slow9:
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

; fish_travel(EN*): AbstractFish.travelInWater; elsewhere the ordinary rules
Lfish_travel:
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_INWATER
    b.ne 1f
    tst w9, #EF2_INLAVA
    b.eq 2f
    b _ent_travel_fluid
2:  b _ent_travel_air
1:  stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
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
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- schools
; flock_delay(x19 EN*): FollowFlockLeaderGoal.nextStartTick: 100 to 110 goal ticks. The draw happens without AI too
Lflock_delay:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w1, #200
    bl Lbound
    mov w9, #20
    udiv w10, w0, w9
    msub w0, w10, w9, w0
    add w0, w0, #201
    lsr w0, w0, #1
    ldr x9, [x19, #EN_AI]
    cbz x9, 1f
    str w0, [x9, #UA_FLOCKT]
1:  ldp x29, x30, [sp], #16
    ret

; leader(EN*) -> x0 its living leader or 0
Lleader:
    ldr x0, [x0, #EN_AI]
    cbz x0, 2f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x0, #UA_LEADER
    bl _ai_who
    ldp x29, x30, [sp], #16
    cmp x0, #1
    b.ls 1f
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_ALIVE
    csel x0, x0, xzr, ne
    ret
1:  mov x0, #0
2:  ret
; fish_free(EN*) -> w0 1: canRandomSwim: it follows no one
Lfish_free:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lleader
    cmp x0, #0
    cset w0, eq
    ldp x29, x30, [sp], #16
    ret
; flock(EN*) -> w0 followers. Leaf
Lflock:
    ldr x9, [x0, #EN_AI]
    mov w0, #0
    cbz x9, 1f
    ldr w0, [x9, #UA_FLOCK]
1:  ret
.set SCHOOLMAX, 8               ; getMaxSchoolSize

; follow(EN *fish, EN *leader): startFollowing: the leader counts it. Neither without an AI record
Lfollow:
    ldr x9, [x0, #EN_AI]
    ldr x10, [x1, #EN_AI]
    cbz x9, 1f
    cbz x10, 1f
    ldr w11, [x10, #UA_FLOCK]
    add w11, w11, #1
    str w11, [x10, #UA_FLOCK]
    add x0, x9, #UA_LEADER
    b _ai_remember
1:  ret

; sectionkey(x0 EN*) -> x0: its section as one number that sorts by x, z, y. Leaf
Lsectionkey:
    ldp d0, d1, [x0, #EN_POS]
    ldr d2, [x0, #EN_POS+16]
    fcvtms w9, d0
    fcvtms w10, d1
    fcvtms w11, d2
    asr w9, w9, #4
    asr w10, w10, #4
    asr w11, w11, #4
    mov w12, #(1 << 21)             ; positive to 30 million blocks
    add w9, w9, w12
    add w10, w10, #512
    add w11, w11, w12
    and x0, x10, #0xffff
    orr x0, x0, x11, lsl #16
    orr x0, x0, x9, lsl #40
    ret

; schoolmates(x19 EN*, x20 EN *out[64]) -> w0 count: living fish of its kind within 8 blocks, itself included,
; in the order of vanilla's section search: x, z, then y; inside a section as they came
Lschoolmates:
    ENTER 48
    mov x0, sp
    fmov d0, #8.0
    bl Laround
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    mov x2, x20
    mov w3, #64
    bl _ent_in_box
    mov w21, w0
    mov w22, #0                     ; read
    mov w23, #0                     ; kept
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
    bl _awater_new                  ; one that has not ticked yet has no school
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

; FollowFlockLeaderGoal
GOALDEF _gl_flock, 0, Lsch_use, Lsch_cont, Lsch_start, Lsch_stop, Lsch_tick
Lsch_use:
    ENTER 512
    mov x19, x0
    mov x28, x1
    ldr w9, [x28, #UA_FLOCK]
    cmp w9, #0
    b.gt 8f
    bl Lleader
    cbnz x0, 7f
    ldr w9, [x28, #UA_FLOCKT]
    cmp w9, #0
    b.le 1f
    sub w9, w9, #1
    str w9, [x28, #UA_FLOCKT]
    b 8f
1:  bl Lflock_delay
    mov x20, sp
    bl Lschoolmates
    mov w21, w0
    ; the first one that leads a school with room (canBeFollowed), else itself
    mov x22, x19
    mov w23, #0
2:  cmp w23, w21
    b.hs 3f
    ldr x24, [x20, w23, uxtw #3]
    add w23, w23, #1
    mov x0, x24
    bl Lflock
    cmp w0, #0
    b.le 2b
    cmp w0, #(SCHOOLMAX-1)
    b.ge 2b
    mov x22, x24
3:  mov x0, x22
    bl Lflock
    mov w9, #(SCHOOLMAX-1)
    sub w25, w9, w0                 ; room: the limit counts the leader before it is skipped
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
    bl Lfollow
    b 4b
6:  mov x0, x19
    bl Lleader
    cbz x0, 8f
7:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE
Lsch_cont:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl Lleader
    cbz x0, 9f
    mov x1, x0
    bl Lfar
    FD d1, 0x405e400000000000       ; 121
    fcmp d0, d1
    cset w0, ls
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
Lsch_start:
    str wzr, [x1, #UA_FLOCKR]
    ret
Lsch_stop:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x1
    add x0, x1, #UA_LEADER
    bl _ai_who
    STPO xzr, xzr, x19, UA_LEADER
    cmp x0, #1
    b.ls 9f
    ldr x9, [x0, #EN_AI]
    cbz x9, 9f
    ldr w10, [x9, #UA_FLOCK]
    sub w10, w10, #1
    str w10, [x9, #UA_FLOCK]
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
Lsch_tick:
    ldr w9, [x1, #UA_FLOCKR]
    sub w9, w9, #1
    cmp w9, #0
    b.le 1f
    str w9, [x1, #UA_FLOCKR]
    ret
1:  mov w9, #5
    str w9, [x1, #UA_FLOCKR]
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl Lleader
    cbz x0, 9f
    mov x1, x0
    mov x0, x19
    mov w2, #1
    fmov d0, #1.0
    bl _nav_move_who
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; school_tick(EN*): AbstractSchoolingFish.tick: one tick in 200, drawn from the level, a leader that is alone
; forgets its school
Lschool_tick:
    ldr x9, [x0, #EN_AI]
    cbz x9, 1f
    ldr w9, [x9, #UA_FLOCK]
    cmp w9, #0
    b.gt 2f
1:  ret
2:  ENTER 512
    mov x19, x0
    ldr x20, [x0, #EN_LEVEL]
    mov w1, #200
    bl Llbound
    cmp w0, #1
    b.ne 9f
    mov x20, sp
    bl Lschoolmates
    ldr w9, [x19, #EN_FLAGS]
    and w9, w9, #EF2_ALIVE          ; itself is in the count while it lives
    cmp w0, w9
    b.hi 9f
    ldr x9, [x19, #EN_AI]
    str wzr, [x9, #UA_FLOCK]
9:  LEAVE

; ================================================================ pufferfish
; puff_size(x19 EN*): its box and eyes: half, 0.7 or whole by its state
Lpuff_size:
    ROW x9, x19
    ldp s0, s1, [x9, #R_W]
    ldr s2, [x9, #R_EYE]
    ldr w10, [x19, #PU_STATE]
    fmov s3, #1.0
    fmov s4, #0.5
    FS s5, 0x3f333333
    cmp w10, #0
    fcsel s3, s4, s3, eq
    cmp w10, #1
    fcsel s3, s5, s3, eq
    fmul s0, s0, s3
    fmul s1, s1, s3
    fmul s2, s2, s3
    mov x0, x19
    b _ent_set_size

; puff_tick(EN*): Pufferfish.tick: it swells in two steps and shrinks in two
_awater_puff_tick:
Lpuff_tick:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    ldr w10, [x0, #PU_STATE]
    ldr w9, [x0, #PU_INFLATE]
    cmp w9, #0
    b.le 3f
    add w11, w9, #1
    str w11, [x0, #PU_INFLATE]
    cbz w10, 1f
    cmp w9, #40
    b.le 9f
    cmp w10, #1
    b.ne 9f
1:  add w10, w10, #1
    ID w1, I_SUP
2:  str w10, [sp, #24]
    bl Lvoice
    ldr w10, [sp, #24]
    str w10, [x19, #PU_STATE]
    bl Lpuff_size
    b 9f
3:  cbz w10, 9f
    ldr w9, [x0, #PU_DEFLATE]
    add w11, w9, #1
    str w11, [x0, #PU_DEFLATE]
    cmp w9, #60
    ccmp w10, #2, #0, gt
    b.eq 4f
    cmp w9, #100
    ccmp w10, #1, #0, gt
    b.ne 9f
4:  sub w10, w10, #1
    ID w1, I_SOUT
    b 2b
9:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; scary(x0 EN *other, x19 EN *fish) -> w0 1: TARGETING_CONDITIONS: alive, living, not in the tag
Lscary:
    cmp x0, x19
    b.eq 8f
    ldr w9, [x0, #EN_FLAGS]
    tbz w9, #0, 8f
    ldr s0, [x0, #EN_MAXHP]
    fcmp s0, #0.0
    b.le 8f
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w1, [x0, #EN_TYPE]
    ID w0, I_TCALM
    bl _tag_has
    eor w0, w0, #1
    ldp x29, x30, [sp], #16
    ret
8:  mov w0, #0
    ret

.set NEARMAX, 64
; PufferfishPuffGoal: a player who can be hurt, a mob or an armor stand within 2 blocks
GOALDEF _gl_puff, 0, Lpf_use, 0, Lpf_start, Lpf_stop
Lpf_use:
    ENTER 48+NEARMAX*8
    mov x19, x0
    mov x0, sp
    fmov d0, #2.0
    bl Laround
    ADR x20, _ai_player
    ldr w9, [x20, #PV_FLAGS]
    mov w10, #(TIF_PRESENT | TIF_ALIVE | TIF_CREATIVE | TIF_SPECTATOR)
    and w9, w9, w10
    mov w10, #(TIF_PRESENT | TIF_ALIVE)
    cmp w9, w10
    b.ne 1f
    ldr x9, [x20, #PV_LEVEL]
    ldr x10, [x19, #EN_LEVEL]
    cmp x9, x10
    b.ne 1f
    mov x0, sp
    add x1, x20, #PV_BOX
    bl Lmeets
    b.ne 8f
1:  ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    add x2, sp, #48
    mov w3, #NEARMAX
    bl _ent_in_box
    mov w21, w0
    add x22, sp, #48
2:  cbz w21, 9f
    sub w21, w21, #1
    ldr x0, [x22], #8
    bl Lscary
    cbz w0, 2b
8:  mov w0, #1
    LEAVE
9:  mov w0, #0
    LEAVE
Lpf_start:
    mov w9, #1
    STPO w9, wzr, x0, PU_INFLATE
    ret
Lpf_stop:
    str wzr, [x0, #PU_INFLATE]
    ret

; puff_sting(EN*): Pufferfish.aiStep: puffed it stings every mob that touches it, NoAI or not. Armor stands are
; no Mob. Teams do not count yet.
_awater_sting:
Lpuff_sting:
    ldr w9, [x0, #EN_FLAGS]
    ldr w10, [x0, #PU_STATE]
    tbz w9, #0, 1f
    cmp w10, #0
    b.gt 2f
1:  ret
2:  ENTER 48+NEARMAX*8
    mov x19, x0
    mov w23, w10
    mov x0, sp
    FD d0, 0x3fd3333333333333       ; 0.3
    bl Laround
    ldr x0, [x19, #EN_LEVEL]
    mov x1, sp
    add x2, sp, #48
    mov w3, #NEARMAX
    bl _ent_in_box
    mov w21, w0
    add x22, sp, #48
3:  cbz w21, 9f
    sub w21, w21, #1
    ldr x24, [x22], #8
    ldr w9, [x24, #EN_TYPE]
    ID w10, I_STAND
    cmp w9, w10
    b.eq 3b
    mov x0, x24
    bl Lscary
    cbz w0, 3b
    add w9, w23, #1
    scvtf s0, w9
    mov x0, x24
    ID w1, I_DMOB
    mov x2, x19
    bl _ent_hurt
    cbz w0, 3b
    mov x0, x24
    ID w1, I_POISON
    mov w2, #0
    mov w3, #60
    mul w3, w3, w23
    mov w4, #6                      ; particles, icon
    bl _ent_add_effect
    mov x0, x19
    ID w1, I_SSTING
    fmov s0, #1.0
    fmov s1, #1.0
    bl Lplay
    b 3b
9:  LEAVE

; _awater_player(): after the entities: Pufferfish.playerTouch for the local player. pufferfish_player.rs:
; damage, the sting if it landed, then the poison. The player's box is wider by (1, 0.5, 1). In a vehicle the
; vehicle's box should count too; it does not yet.
FN _awater_player
    ENTER 48+NEARMAX*8
    ADR x20, _ai_player
    ldr w9, [x20, #PV_FLAGS]
    mov w10, #(TIF_PRESENT | TIF_ALIVE | TIF_SPECTATOR)
    and w9, w9, w10
    mov w10, #(TIF_PRESENT | TIF_ALIVE)
    cmp w9, w10
    b.ne 9f
    ldr x0, [x20, #PV_LEVEL]
    cbz x0, 9f
    LDPO d0, d1, x20, PV_BOX
    LDPO d2, d3, x20, PV_BOX+16
    LDPO d4, d5, x20, PV_BOX+32
    fmov d6, #1.0
    fmov d7, #0.5
    fsub d0, d0, d6
    fsub d1, d1, d7
    fsub d2, d2, d6
    fadd d3, d3, d6
    fadd d4, d4, d7
    fadd d5, d5, d6
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d4, d5, [sp, #32]
    mov x1, sp
    add x2, sp, #48
    mov w3, #NEARMAX
    bl _ent_in_box
    mov w21, w0
    add x22, sp, #48
    ADR x23, Lrows+R_SIZE           ; the pufferfish's row
1:  cbz w21, 9f
    sub w21, w21, #1
    ldr x19, [x22], #8
    ldr w9, [x19, #EN_TYPE]
    ldr w10, [x23, #R_TYPE]
    cmp w9, w10
    b.ne 1b
    ldr w9, [x19, #EN_FLAGS]
    MOV32 w10, (EF2_ALIVE | EF2_REMOTE | EF2_REMOVED)
    and w9, w9, w10
    cmp w9, #EF2_ALIVE
    b.ne 1b
    ldr w24, [x19, #PU_STATE]
    cmp w24, #0
    b.le 1b
    ADR x9, _awater_hurt_player_fn
    ldr x9, [x9]
    cbz x9, 9f
    mov x0, #1
    ID w1, I_DMOB
    add w10, w24, #1
    scvtf s0, w10
    mov x2, x19
    blr x9
    cbz w0, 1b
    mov x0, x19
    ID w1, I_SSTING
    fmov s0, #1.0
    fmov s1, #1.0
    bl Lplay
    ADR x9, _awater_poison_fn
    ldr x9, [x9]
    cbz x9, 1b
    mov w0, #60
    mul w0, w0, w24
    blr x9
    b 1b
9:  LEAVE

; ================================================================ glow squid
; squid_speed(x19 EN*): how fast the tentacles beat: 1 / (f + 1) * 0.2
Lsquid_speed:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lfloat
    fmov s1, #1.0
    fadd s0, s0, s1
    fdiv s0, s1, s0
    FS s1, 0x3e4ccccd
    fmul s0, s0, s1
    str s0, [x19, #GS_TSPD]
    ldp x29, x30, [sp], #16
    ret

; v += (goal - v) * share
.macro TOWARDS v, goal, share
    fsub \goal, \goal, \v
    fmul \goal, \goal, \share
    fadd \v, \v, \goal
.endm
; glow_step(EN*): Squid.aiStep, then GlowSquid.aiStep: the dark timer and, with AI, one glowing spark
Lglow_step:
    ENTER
    mov x19, x0
    bl Lsquid_step
    ldr w9, [x19, #GS_DARK]
    subs w9, w9, #1
    b.lt 1f
    str w9, [x19, #GS_DARK]
1:  ldr w9, [x19, #E_PF]
    tst w9, #PF_NOAI
    b.ne 9f
    ldp s0, s1, [x19, #EN_WIDTH]
    fcvt d8, s0
    fcvt d9, s1
    FD d12, 0x3fe3333333333333      ; 0.6
    bl Lspark
    ldr d10, [x19, #EN_POS]
    fadd d10, d10, d0
    add x0, x19, #EN_RNG
    bl _lr_double
    fmul d0, d9, d0
    ldr d11, [x19, #EN_POS+8]
    fadd d11, d11, d0
    bl Lspark
    ldr d2, [x19, #EN_POS+16]
    fadd d2, d2, d0
    ADR x9, _awater_pt_fn
    ldr x9, [x9]
    cbz x9, 9f
    mov w0, #WPT_GLOW
    fmov d0, d10
    fmov d1, d11
    movi d3, #0
    movi d4, #0
    movi d5, #0
    blr x9
9:  LEAVE
Lspark:                             ; -> d0: width d8 * ((2 r - 1) * 0.6)
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    add x0, x19, #EN_RNG
    bl _lr_double
    fadd d0, d0, d0
    fmov d1, #1.0
    fsub d0, d0, d1
    fmul d0, d0, d12
    fmul d0, d8, d0
    ldp x29, x30, [sp], #16
    ret

; squid_step(x19 EN*): Squid.aiStep after the travel: the beat, the push, the turn
Lsquid_step:
    ENTER
    ldr w20, [x19, #EN_FLAGS]
    ldr w9, [x19, #GS_ANG]
    str w9, [x19, #GS_ANGO]
    ldr w9, [x19, #GS_XROT]
    str w9, [x19, #GS_XROTO]
    ldr w9, [x19, #GS_ZROT]
    str w9, [x19, #GS_ZROTO]
    LDPO s8, s0, x19, GS_MOVE       ; movement, speed
    fadd s8, s8, s0
    fcvt d0, s8
    FD d1, 0x401921fb54442d18       ; 2 pi
    fcmp d0, d1
    b.le 1f
    FS s0, 0x40c90fdb
    fsub s8, s8, s0
    mov w1, #10
    bl Lbound
    cbnz w0, 1f
    bl Lsquid_speed
1:  str s8, [x19, #GS_MOVE]
    FS s9, 0x40490fdb               ; pi
    tst w20, #EF2_INWATER
    b.eq 5f
    ldr s10, [x19, #GS_RSPD]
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
    str s0, [x19, #GS_ANG]
    fmov s0, #0.75
    fcmp s11, s0
    b.le 2f
    fmov s10, #1.0
    ldr x9, [x19, #EN_AI]           ; the end of a stroke pushes it
    cbz x9, 4f
    LDPO x10, x11, x9, UA_VEC
    ldr x9, [x9, #UA_VEC+16]
    stp x10, x11, [x19, #EN_VEL]
    str x9, [x19, #EN_VEL+16]
    b 4f
2:  FS s0, 0x3f4ccccd
    fmul s10, s10, s0
    b 4f
3:  str wzr, [x19, #GS_ANG]
    bl Lslow9
    FS s0, 0x3f7d70a4
    fmul s10, s10, s0
4:  str s10, [x19, #GS_RSPD]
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
    ldr s1, [x19, #GS_ZROT]
    fadd s1, s1, s0
    str s1, [x19, #GS_ZROT]
    fmov d0, d12
    ldr d1, [x19, #EN_VEL+8]
    bl _proj_atan2
    fcvt s0, d0
    fneg s0, s0
    fmul s0, s0, s11
    ldr s1, [x19, #GS_XROT]
    TOWARDS s1, s0, s13
    str s1, [x19, #GS_XROT]
    b 9f
5:  fcvt d0, s8                     ; on land it only falls and flaps
    bl _jm_sin
    fabs s0, s0
    fmul s0, s0, s9
    fmov s1, #0.25
    fmul s0, s0, s1
    str s0, [x19, #GS_ANG]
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
7:  FS s0, 0x3f7ae148               ; (double)0.98f
    fcvt d0, s0
    fmul d0, d8, d0
    str xzr, [x19, #EN_VEL]
    str d0, [x19, #EN_VEL+8]
    str xzr, [x19, #EN_VEL+16]
    ldr s1, [x19, #GS_XROT]
    FS s0, 0xc2b40000               ; -90
    FS s2, 0x3ca3d70a
    TOWARDS s1, s0, s2
    str s1, [x19, #GS_XROT]
9:  LEAVE

; ink(x19 EN*): Squid.spawnInk: the squirt, then 30 particles shot from under it, turned with its body
Link:
    ENTER
    mov x0, x19
    ID w1, I_SINK
    bl Lvoice
    FS s8, 0x3c8efa35               ; (float)(pi / 180)
    ldr s0, [x19, #GS_XROTO]
    fmul s9, s0, s8
    fcvt d0, s9
    bl _jm_cos
    fcvt d10, s0
    fcvt d0, s9
    bl _jm_sin
    fcvt d11, s0
    ldr s0, [x19, #EN_PBODYYAW]
    fneg s0, s0
    fmul s9, s0, s8
    fcvt d0, s9
    bl _jm_cos
    fcvt d12, s0
    fcvt d0, s9
    bl _jm_sin
    fcvt d13, s0
    movi d0, #0                     ; where they start: (0, -1, 0) turned
    fmov d1, #-1.0
    movi d2, #0
    bl Lturn
    ldp d3, d4, [x19, #EN_POS]
    ldr d5, [x19, #EN_POS+16]
    fadd d0, d0, d3
    fadd d1, d1, d4
    fadd d2, d2, d5
    fmov d3, #0.5
    fadd d1, d1, d3
    sub sp, sp, #48
    stp d0, d1, [sp]
    str d2, [sp, #16]
    FS s0, 0x3e99999a               ; 0.3, a baby's 0.1
    FS s1, 0x3dcccccd
    ldr w9, [x19, #EN_FLAGS]
    tst w9, #EF2_BABY
    fcsel s14, s1, s0, ne
    mov w20, #30
1:  bl Linkoff
    str d0, [sp, #24]
    bl Linkoff
    fmov d2, d0
    ldr d0, [sp, #24]
    fmov d1, #-1.0
    bl Lturn
    stp d0, d1, [sp, #24]
    str d2, [sp, #40]
    bl Lfloat
    fadd s0, s0, s0
    fadd s0, s14, s0
    fcvt d6, s0
    ADR x9, _awater_pt_fn
    ldr x9, [x9]
    cbz x9, 2f
    ldp d3, d4, [sp, #24]
    ldr d5, [sp, #40]
    FS s7, 0x3dcccccd               ; (double)0.1f, the packet's speed
    fcvt d7, s7
.irp r, 3, 4, 5                     ; the packet carries the offset as floats
    fmul d\r, d\r, d6
    fcvt s\r, d\r
    fcvt d\r, s\r
    fmul d\r, d7, d\r
.endr
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    mov w0, #WPT_INK
    blr x9
2:  subs w20, w20, #1
    b.ne 1b
    LEAVE
Linkoff:                            ; -> d0: (double)f * 0.6 - 0.3
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl Lfloat
    fcvt d0, s0
    FD d1, 0x3fe3333333333333
    fmul d0, d0, d1
    FD d1, 0x3fd3333333333333
    fsub d0, d0, d1
    ldp x29, x30, [sp], #16
    ret
; turn(d0-d2; d10, d11 cos and sin about x; d12, d13 about y): Vec3.xRot, then yRot. Leaf
Lturn:
    fmul d3, d1, d10
    fmul d4, d2, d11
    fadd d3, d3, d4                 ; y
    fmul d4, d2, d10
    fmul d5, d1, d11
    fsub d4, d4, d5                 ; z
    fmov d1, d3
    fmul d3, d0, d12
    fmul d5, d4, d13
    fadd d3, d3, d5
    fmul d4, d4, d12
    fmul d5, d0, d13
    fsub d2, d4, d5
    fmov d0, d3
    ret

; ================================================================ finalizeSpawn
; _awater_finalize_g(EN*, LVL*, w2 reason, x3 pack of 32 bytes or 0): draws from the level's random in the order
; of finalize.rs. A species' part (R_FIN) is entered with x19 EN*, x20 LVL*, x21 the pack, w22 0 for its first member,
; w23 the reason, and ends in _aw_fin_age, _aw_fin_mob or _aw_fin_done
FN _awater_finalize_g
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov w23, w2
    mov x21, x3
    cbnz x21, 1f
    mov x21, sp
    stp xzr, xzr, [sp]
    stp xzr, xzr, [sp, #16]
1:  bl _awater_new
    ldr w22, [x21, #WG_KIND]        ; 0: the first of its pack
    cbnz w22, 2f
    mov w9, #1
    stp w9, w9, [x21, #WG_KIND]
    MOV32 w9, 0x3d4ccccd            ; 0.05
    str w9, [x21, #WG_CHANCE]
2:  ROW x9, x19
    ldr x9, [x9, #R_FIN]
    br x9

.globl _aw_fin_age
_aw_fin_age:
Lfin_age:                           ; AgeableMob: only a later member can be a baby
    ldr w9, [x21, #WG_BABIES]
    ldr w10, [x21, #WG_SIZE]
    cbz w9, 1f
    cmp w10, #0
    b.le 1f
    bl Llfloat
    ldr s1, [x21, #WG_CHANCE]
    fcmp s0, s1
    b.hi 1f
    mov x0, x19
    mov w1, #-24000
    bl _awater_set_age
1:  ldr w10, [x21, #WG_SIZE]
    add w10, w10, #1
    str w10, [x21, #WG_SIZE]
Lfin_mob:
    bl Lmobspawn
.globl _aw_fin_done
_aw_fin_done:
    LEAVE

Lfin_tropical:                      ; the mob, its school, then its looks: the school's, or its own
    bl Lmobspawn
    cbnz w22, 1f
    str x19, [x21, #WG_LEADER]
    b 2f
1:  ldr x9, [x19, #EN_AI]           ; it knows its leader, whose count stays as it is, as in Horizon
    ldr x1, [x21, #WG_LEADER]
    cbz x9, 2f
    cbz x1, 2f
    add x0, x9, #UA_LEADER
    bl _ai_remember
2:  ldr w23, [x21, #WG_VAR]
    tbnz w23, #31, 5f
    bl Llfloat
    fcvt d0, s0
    FD d1, 0x3feccccccccccccd       ; 0.9
    fcmp d0, d1
    b.pl 3f
    mov w1, #22
    bl Llbound
    ADR x9, Lcommon
    add w0, w0, w0, lsl #1
    add x9, x9, w0, uxtw
    ldrb w23, [x9]
    ldrb w24, [x9, #1]
    ldrb w25, [x9, #2]
    str x19, [x21, #WG_LEADER]
    bl Lpack3
    orr w9, w23, #0x80000000
    str w9, [x21, #WG_VAR]
    b 5f
3:  mov w1, #12                     ; one of its own kind: the pack ends with it, see _awater_alone
    bl Llbound
    mov w23, w0
    mov w1, #16
    bl Llbound
    mov w24, w0
    mov w1, #16
    bl Llbound
    mov w25, w0
    bl Lpack3
    mov w9, #1
    str w9, [x19, #W_U]
5:  and w1, w23, #0x7fffffff
    mov x0, x19
    bl Lset_tropical
    LEAVE
; pack3(w23 pattern 0..11, w24, w25 dyes) -> w23 as TropicalFish.packVariant. Leaf
Lpack3:
    mov w10, #6
    cmp w23, w10
    cset w9, hs
    sub w10, w23, #6
    csel w10, w10, w23, hs
    orr w9, w9, w10, lsl #8
    orr w9, w9, w24, lsl #16
    orr w23, w9, w25, lsl #24
    ret
; set_tropical(EN*, w1 packed): an unknown pattern is a kob, an unknown colour white. Leaf
Lset_tropical:
    and w9, w1, #0xff
    ubfx w10, w1, #8, #8
    cmp w9, #1
    ccmp w10, #5, #2, ls
    csel w9, w9, wzr, ls
    csel w10, w10, wzr, ls
    ubfx w11, w1, #16, #8
    ubfx w12, w1, #24, #8
    cmp w11, #16
    csel w11, w11, wzr, lo
    cmp w12, #16
    csel w12, w12, wzr, lo
    STPO w9, w11, x0, TF_SHAPE
    STPO w12, w10, x0, TF_DYE
    ret

; _awater_alone(EN*) -> w0 1: TropicalFish.isMaxGroupSizeReached: !isSchool: no more of its pack. Leaf
FN _awater_alone
    ldr w9, [x0, #W_SPEC]
    ldr w10, [x0, #W_U]
    cmp w9, #1
    csel w0, w10, wzr, eq
    ret

; mobspawn(x19 EN*, x20 LVL*): Mob.finalizeSpawn: the follow range bonus and the left hand
.globl _aw_mobspawn
_aw_mobspawn:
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
    FD d1, 0x3fbd66cf41f212d8       ; 0.11485000000000001
    fmul d0, d0, d1
    str d0, [x19, #W_FOLLOW]
    ldr x9, [x19, #EN_AI]
    cbz x9, 1f
    fmov d1, #1.0
    fadd d0, d1, d0
    ldr d1, [x9, #AI_FOLLOW]
    fmul d0, d1, d0
    str d0, [x9, #AI_FOLLOW]
1:  bl Llfloat
    FS s1, 0x3d4ccccd               ; 0.05
    ldr w9, [x19, #W_DFLAGS]
    orr w10, w9, #WDF_LEFT
    fcmp s0, s1
    csel w9, w10, w9, mi
    str w9, [x19, #W_DFLAGS]
    ldp x29, x30, [sp], #32
    ret

; ================================================================ buckets
; nth(x0 names one after the other, w1 index) -> x0 cstr. Leaf
.globl _aw_nth
_aw_nth:
Lnth:
    cbz w1, 2f
1:  ldrb w9, [x0], #1
    cbnz w9, 1b
    subs w1, w1, #1
    b.ne 1b
2:  ret
; whichis(x0 names, x1 cstr, with or without "minecraft:") -> w0 index or -1
.globl _aw_whichis
_aw_whichis:
Lwhichis:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x0, x1
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _strncmp
    add x9, x20, #10
    cmp w0, #0
    csel x20, x9, x20, eq
    mov w21, #0
1:  ldrb w9, [x19]
    cbz w9, 8f
    mov x0, x19
    mov x1, x20
    bl _strcmp
    cbz w0, 9f
    mov x0, x19
    bl _strlen
    add x19, x19, x0
    add x19, x19, #1
    add w21, w21, #1
    b 1b
8:  mov w21, #-1
9:  mov w0, w21
    LEAVE

; bucketrow(w0 entity type) -> x0 its row of Lbuckets or 0. Leaf
Lbucketrow:
    ADR x9, Lbuckets
    mov w10, #NBUCK
1:  ldr w11, [x9, #BU_TYPE]
    cmp w11, w0
    b.eq 2f
    add x9, x9, #BU_SIZE
    subs w10, w10, #1
    b.ne 1b
    mov x9, #0
2:  mov x0, x9
    ret

; _awater_interact(EN*, const SK *held or 0, LVL*) -> w0 PR_*: a click of the local player, as mod.rs interact_mob asks:
; the bucket of water takes it, with what it is (entity_nbt.rs bucket_components); a golden dandelion; its food
FN _awater_interact
    ENTER 80                        ; NW at sp, NV at sp + 32
    mov x19, x0
    mov x24, x2
    cbz x1, 9f
    ldp w22, w10, [x1]
    cmp w10, #0
    b.le 9f
    ldr w9, [x0, #EN_FLAGS]
    MOV32 w10, (EF2_ALIVE | EF2_REMOVED)
    and w9, w9, w10
    cmp w9, #EF2_ALIVE
    b.ne 9f
    ID w11, I_WATERB
    cmp w22, w11
    b.ne 8f
    ldr w0, [x0, #EN_TYPE]
    bl Lbucketrow
    cbz x0, 8f
    mov x21, x0
    ldr w9, [x0, #BU_ITEM]
    tbnz w9, #31, 8f
    mov x20, sp
    mov x0, x20
    bl _nbtw_init
    mov x0, x20
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, x20
    CSTR x1, "minecraft:custom_name"
    mov x2, x19
    bl _name_put                    ; nothing without a name
    mov x0, x20
    CSTR x1, "minecraft:bucket_entity_data"
    bl _nbtw_begin
    mov x0, x20
    CSTR x1, "Health"
    ldr s0, [x19, #EN_HEALTH]
    bl _nbtw_float
.macro BFLAG key, off, bits         ; only when set
    ldr w9, [x19, #\off]
    mov w10, #\bits
    tst w9, w10
    b.eq 7f
    mov x0, x20
    CSTR x1, "\key"
    mov w2, #1
    bl _nbtw_byte
7:
.endm
    BFLAG "NoAI", E_PF, PF_NOAI
    BFLAG "Silent", E_PF, PF_SILENT
    BFLAG "NoGravity", EN_FLAGS, EF2_NOGRAV
    BFLAG "Glowing", EN_FLAGS, EF2_GLOWING
    BFLAG "Invulnerable", E_PF, PF_INVULN
    bl Lfrombucket                  ; one from a bucket has EF2_PERSIST for that alone
    cbnz w0, 2f
    BFLAG "PersistenceRequired", EN_FLAGS, EF2_PERSIST
2:  ldr x9, [x21, #BU_DATA]
    cbz x9, 21f
    blr x9
21: mov x0, x20
    bl _nbtw_end
    ldr x9, [x21, #BU_SAVE]
    cbz x9, 3f
    blr x9
3:  mov x0, x20
    bl _nbtw_end
    ldp x1, x2, [x20, #NW_BUF]
    add x0, sp, #32
    bl _nbtr_root
    mov w22, w0
    ADR x0, _passive_give
    ldr w1, [x21, #BU_ITEM]
    mov w2, #1
    bl _item_set
    cbz w22, 4f
    ADR x0, _passive_give
    add x1, sp, #32
    bl _item_comp_set
4:  mov x0, x20
    bl _nbtw_free
    mov x0, x19
    ldr w1, [x21, #BU_SND]
    fmov s0, #1.0
    fmov s1, #1.0
    bl Lplay
    mov x0, x19
    bl _ent_remove
    mov w0, #PR_SWAPPED
    LEAVE
8:  ldr w0, [x19, #EN_TYPE]
    bl _awater_owns                 ; cod and salmon: the rest is passive.s's
    cbz w0, 9f
    bl Lclick
    LEAVE
9:  mov w0, #PR_PASS
    LEAVE

; click(x19 EN*, w22 item, x24 LVL*) -> w0 PR_*. Within the frame of _awater_interact
Lclick:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x0, x19
    bl _awater_new
    ROW x23, x19
    ID w9, I_GOLDEN                 ; AgeableMob.canUseGoldenDandelion, a tadpole's too
    cmp w22, w9
    b.ne 3f
    ldr w9, [x19, #W_LOCKT]
    cbnz w9, 3f
    ldr w9, [x23, #R_BABYAGE]
    cbz w9, 1f
    ldr w9, [x23, #R_FLAGS]
    tbz w9, #0, 3f
    ldr w9, [x19, #W_AGE]
    tbz w9, #31, 3f
1:  ID w0, I_TNOLOCK
    ldr w1, [x19, #EN_TYPE]
    bl _tag_has
    cbnz w0, 3f
    ldr w25, [x19, #W_BITS]
    eor w25, w25, #WB_LOCKED
    str w25, [x19, #W_BITS]
    mov x0, x19
    ldr w1, [x23, #R_BABYAGE]
    bl _awater_set_age
    mov w9, #40
    str w9, [x19, #W_LOCKT]
    ID w1, I_SUNLOCK
    tst w25, #WB_LOCKED
    b.eq 2f
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_PERSIST
    str w9, [x19, #EN_FLAGS]
    ID w1, I_SLOCK
2:  tbnz w1, #31, 7f
    ldp d0, d1, [x19, #EN_POS]      ; from the middle of its block
    ldr d2, [x19, #EN_POS+16]
    fmov d3, #0.5
.irp r, 0, 1, 2
    frintm d\r, d\r
    fadd d\r, d\r, d3
.endr
    mov x0, x24
    fmov s3, #1.0
    fmov s4, #1.0
    bl _lvl_sound
    b 7f
3:  ldr x9, [x23, #R_CLICK]
    cbz x9, 4f
    blr x9
    tbz w0, #31, 9f
4:  ldr w9, [x23, #R_FLAGS]
    tst w9, #RF_ANIMAL
    b.eq 8f
    mov w0, w22
    bl _awater_food
    cbz w0, 8f
    ldr w9, [x19, #W_AGE]           ; ai.rs takes_food: a click with food it does not want ends here all the same
    cbz w9, 5f
    tbz w9, #31, 6f
    ldr w10, [x23, #R_FLAGS]
    tst w10, #RF_GROWN
    b.ne 6f
    ldr w10, [x19, #W_BITS]
    tst w10, #WB_LOCKED
    b.ne 6f
    neg w0, w9
    bl _awater_tenth
    mov w1, w0
    mov x0, x19
    bl _awater_age_up
    b 51f
5:  ldr w9, [x19, #W_LOVE]
    cmp w9, #0
    b.gt 6f
    mov w9, #600
    str w9, [x19, #W_LOVE]
    ADR x9, _passive_player_uuid
    ldp x10, x11, [x9]
    STPO x10, x11, x19, W_CAUSE
    ldr w9, [x19, #W_BITS]
    orr w9, w9, #WB_CAUSE
    str w9, [x19, #W_BITS]
    mov x0, x19
    mov w1, #18                     ; hearts
    bl _awater_event
51: mov x0, x19
    bl Lsync
    ldr x9, [x23, #R_EAT]
    cbz x9, 52f
    mov x0, x19
    blr x9
52:
    ID w9, I_TROPB                  ; Axolotl.usePlayerItem: the water stays in the bucket
    cmp w22, w9
    b.ne 7f
    ADR x0, _passive_give
    ID w1, I_WATERB
    mov w2, #1
    bl _item_set
    mov w0, #PR_SWAPPED
    b 9f
6:  mov w0, #PR_HANDLED
    b 9f
7:  mov w0, #PR_CONSUMED
    b 9f
8:  mov w0, #PR_PASS
9:  ldp x29, x30, [sp], #16
    ret

; frombucket(x19 EN*) -> w0: AbstractFish.fromBucket. Leaf
Lfrombucket:
    ldr w9, [x19, #EN_TYPE]
    ADR x10, Lbuckets
    ldr w11, [x10, #BU_TYPE]
    ldr w12, [x10, #BU_SIZE+BU_TYPE]
    cmp w9, w11
    ccmp w9, w12, #4, ne
    b.eq 1f
    ldr w9, [x19, #W_BITS]
    and w0, w9, #WB_BUCKET
    ret
1:  ldr w9, [x19, #P_BITS]          ; cod and salmon
    tst w9, #PB_BUCKET
    cset w0, ne
    ret

; bs_*(x19 EN*, x20 NW*): the species' own components
.macro BTEXT key                    ; x0 = its value
    mov x2, x0
    mov x0, x20
    CSTR x1, "\key"
    bl _nbtw_string
.endm
Lbs_salmon:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldrb w1, [x19, #P_VAR]
    ADR x0, Lsizes
    bl Lnth
    BTEXT "minecraft:salmon/size"
    ldp x29, x30, [sp], #16
    ret
Lbs_tropical:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    LDPO w9, w10, x19, TF_SHAPE
    ldr w1, [x19, #TF_PATTERN]
    add w9, w9, w9, lsl #1
    add w1, w1, w9, lsl #1
    ADR x0, Lpatterns
    bl Lnth
    BTEXT "minecraft:tropical_fish/pattern"
    ldr w1, [x19, #TF_BASE]
    ADR x0, Ldyes
    bl Lnth
    BTEXT "minecraft:tropical_fish/base_color"
    ldr w1, [x19, #TF_DYE]
    ADR x0, Ldyes
    bl Lnth
    BTEXT "minecraft:tropical_fish/pattern_color"
    ldp x29, x30, [sp], #16
    ret

; _awater_bucket(EN*, const SK *bucket): let out of a bucket, after its finalizeSpawn (dispenser.rs mob_placed):
; name, health, flags and looks from the stack, then it is marked as one from a bucket, which never despawns, and
; calls out. A bucket without data changes nothing else.
FN _awater_bucket
    ENTER 96                        ; NV of bucket_entity_data at sp, a field at sp + 48
    mov x19, x0
    mov x20, x1
    ldr w0, [x0, #EN_TYPE]
    bl Lbucketrow
    cbz x0, 9f
    mov x21, x0
    ldr w9, [x19, #EN_FLAGS]
    orr w9, w9, #EF2_PERSIST        ; spawn.s asks this flag
    str w9, [x19, #EN_FLAGS]
    cbz x20, 7f
    mov x22, #0
    mov x0, x19
    mov x1, x20
    bl _name_from_item
    mov x0, x20
    CSTR x1, "minecraft:bucket_entity_data"
    mov x2, sp
    bl _item_comp_get
    cmp w0, #TAG_COMPOUND
    b.ne 6f
    mov x22, sp
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "Health"
    bl _nbtr_get
    cbz w0, 1f
    add x0, sp, #48
    bl _nbtr_num
    fcvt s0, d0
    str s0, [x19, #EN_HEALTH]
1:
.macro LFLAG key, off, bits
    add x0, sp, #48
    mov x1, sp
    CSTR x2, "\key"
    bl _nbtr_get
    cbz w0, 8f
    add x0, sp, #48
    bl _nbtr_int
    ldr w9, [x19, #\off]
    mov w10, #\bits
    bic w11, w9, w10
    orr w9, w9, w10
    cmp x0, #0
    csel w9, w9, w11, ne
    str w9, [x19, #\off]
8:
.endm
    LFLAG "NoAI", E_PF, PF_NOAI
    LFLAG "Silent", E_PF, PF_SILENT
    LFLAG "NoGravity", EN_FLAGS, EF2_NOGRAV
    LFLAG "Glowing", EN_FLAGS, EF2_GLOWING
    LFLAG "Invulnerable", E_PF, PF_INVULN
6:  ldr x9, [x21, #BU_LOAD]
    cbz x9, 7f
    blr x9
7:  ldr w0, [x19, #EN_TYPE]
    bl _awater_owns
    cbz w0, 8f
    ldr w9, [x19, #W_BITS]
    orr w9, w9, #WB_BUCKET
    str w9, [x19, #W_BITS]
    mov x0, x19
    bl _awater_call
    LEAVE
8:  ldr w9, [x19, #P_BITS]
    orr w9, w9, #PB_BUCKET
    str w9, [x19, #P_BITS]
    mov x0, x19
    mov w1, #0                      ; K_AMBIENT
    bl _passive_voice
9:  LEAVE

; bcomp(x20 const SK*, x1 key, x2 names) -> w0 which of the names that component is, -1 none
.globl _aw_bcomp
_aw_bcomp:
Lbcomp:
    ENTER 112
    mov x21, x2
    mov x0, x20
    mov x2, sp
    bl _item_comp_get
    cbz w0, 8f
    mov x0, sp
    add x1, sp, #48
    mov x2, #64
    bl _nbtr_str
    tbnz w0, #31, 8f
    mov x0, x21
    add x1, sp, #48
    bl Lwhichis
    LEAVE
8:  mov w0, #-1
    LEAVE
.macro BNAME key, names
    CSTR x1, "\key"
    ADR x2, \names
    bl Lbcomp
.endm
Lbl_salmon:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    BNAME "minecraft:salmon/size", Lsizes
    tbnz w0, #31, 1f
    strb w0, [x19, #P_VAR]
    mov x0, x19
    bl _passive_salmon_size
1:  ldp x29, x30, [sp], #16
    ret
Lbl_tropical:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    BNAME "minecraft:tropical_fish/pattern", Lpatterns
    tbnz w0, #31, 1f
    mov w9, #6
    udiv w10, w0, w9
    msub w11, w10, w9, w0
    str w10, [x19, #TF_SHAPE]
    str w11, [x19, #TF_PATTERN]
1:  BNAME "minecraft:tropical_fish/base_color", Ldyes
    tbnz w0, #31, 2f
    str w0, [x19, #TF_BASE]
2:  BNAME "minecraft:tropical_fish/pattern_color", Ldyes
    tbnz w0, #31, 3f
    str w0, [x19, #TF_DYE]
3:  ldp x29, x30, [sp], #16
    ret

; ================================================================ saving
; LeftHanded and the follow range bonus are entsave.s's (ESF_ANIMAL)
.macro WNUM fn, key                 ; w2 or x2 = value
    mov x0, x20
    CSTR x1, "\key"
    bl \fn
.endm
; _awater_nbt_write(EN*, NW*): the species' own fields into the open compound (entity_nbt.rs)
FN _awater_nbt_write
    ENTER
    mov x19, x0
    mov x20, x1
    bl _awater_new
    ROW x21, x19
    ldr w22, [x21, #R_FLAGS]
    mov w9, #(RF_AGE | RF_GROWN)
    and w9, w22, w9
    cmp w9, #RF_AGE
    b.ne 1f
    ldrsw x2, [x19, #W_AGE]
    WNUM _nbtw_int, "Age"
    ldr w2, [x19, #W_BITS]
    ubfx w2, w2, #1, #1             ; WB_LOCKED
    WNUM _nbtw_byte, "AgeLocked"
    ldrsw x2, [x19, #W_FORCED]
    WNUM _nbtw_int, "ForcedAge"
1:  tst w22, #RF_ANIMAL
    b.eq 11f
    ldrsw x2, [x19, #W_LOVE]
    WNUM _nbtw_int, "InLove"
    ldr w9, [x19, #W_BITS]
    tst w9, #WB_CAUSE
    b.eq 12f
    mov x0, x20
    CSTR x1, "LoveCause"
    add x2, x19, #W_CAUSE
    bl _awater_uuid_write
12: tst w22, #RF_NOBUCK
    b.ne 2f
    b 13f
11: tst w22, #RF_FISH
    b.eq 2f
13: ldr w2, [x19, #W_BITS]
    and w2, w2, #WB_BUCKET
    WNUM _nbtw_byte, "FromBucket"
2:  ldr x9, [x21, #R_WRITE]
    blr x9
    LEAVE
Lwrite_tropical:
    LDPO w9, w10, x19, TF_SHAPE     ; shape, body dye
    LDPO w11, w12, x19, TF_DYE      ; pattern dye, pattern
    orr w9, w9, w12, lsl #8
    orr w9, w9, w10, lsl #16
    orr w9, w9, w11, lsl #24
    sxtw x2, w9
    mov x0, x20
    CSTR x1, "Variant"
    b _nbtw_int
Lwrite_puffer:
    ldrsw x2, [x19, #PU_STATE]
    mov x0, x20
    CSTR x1, "PuffState"
    b _nbtw_int
Lwrite_glow:
    ldrsw x2, [x19, #GS_DARK]
    mov x0, x20
    CSTR x1, "DarkTicksRemaining"
    b _nbtw_int

; _awater_uuid_write(NW*, x1 key, const u64[2]*): int[4], as vanilla
FN _awater_uuid_write
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    ldp x9, x10, [x2]
    ror x9, x9, #32
    ror x10, x10, #32
    stp x9, x10, [sp, #16]
    add x2, sp, #16
    mov w3, #4
    bl _nbtw_ints
    ldp x29, x30, [sp], #32
    ret
; _awater_uuid_read(const NV *compound, x1 key, u64[2] out) -> w0 1 when it is an int[4]
FN _awater_uuid_read
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    str x2, [sp, #64]
    mov x2, x1
    mov x1, x0
    add x0, sp, #16
    bl _nbtr_get
    ldp x9, x10, [sp, #16]          ; NV_PTR: big-endian in place
    ldr w11, [sp, #36]              ; NV_COUNT
    ldr x2, [sp, #64]
    ldp x29, x30, [sp], #80
    cmp w0, #11
    ccmp w11, #4, #0, eq
    mov w0, #0
    b.ne 1f
    ldp x10, x11, [x9]
    rev x10, x10
    rev x11, x11
    stp x10, x11, [x2]
    mov w0, #1
1:  ret

; num(x20 compound, x2 key) -> w0 the number, 0 when missing
.globl _aw_num
_aw_num:
Lnum:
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
.macro RNUM key
    CSTR x2, "\key"
    bl Lnum
.endm
; bit(x19 EN*, w0 the byte, w1 WB_*): sets or clears it. Leaf
.globl _aw_bit
_aw_bit:
Lbit:
    ldr w9, [x19, #W_BITS]
    bic w10, w9, w1
    orr w9, w9, w1
    tst w0, #0xff
    csel w9, w9, w10, ne
    str w9, [x19, #W_BITS]
    ret
; _awater_nbt_read(EN*, const NV *compound): the same fields back, missing ones as 0
FN _awater_nbt_read
    ENTER
    mov x19, x0
    mov x20, x1
    bl _awater_new
    ROW x21, x19
    ldr w22, [x21, #R_FLAGS]
    tbz w22, #0, 1f
    RNUM "ForcedAge"
    str w0, [x19, #W_FORCED]
    RNUM "AgeLocked"
    mov w1, #WB_LOCKED
    bl Lbit
    RNUM "Age"
    mov w1, w0
    mov x0, x19
    bl _awater_set_age
1:  tst w22, #RF_ANIMAL
    b.eq 11f
    RNUM "InLove"
    str w0, [x19, #W_LOVE]
    mov x0, x20
    CSTR x1, "LoveCause"
    add x2, x19, #W_CAUSE
    bl _awater_uuid_read
    neg w0, w0
    mov w1, #WB_CAUSE
    bl Lbit
    tst w22, #RF_NOBUCK
    b.ne 2f
    b 12f
11: tst w22, #RF_FISH
    b.eq 2f
12: RNUM "FromBucket"
    mov w1, #WB_BUCKET
    bl Lbit
2:  ldr x9, [x21, #R_READ]
    blr x9
    mov x0, x19
    bl Lsync
    LEAVE
Lread_tropical:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    RNUM "Variant"
    mov w1, w0
    mov x0, x19
    bl Lset_tropical
    ldp x29, x30, [sp], #16
    ret
Lread_puffer:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    RNUM "PuffState"
    mov w9, #2
    cmp w0, w9
    csel w0, w0, w9, lt
    str w0, [x19, #PU_STATE]
    bl Lpuff_size
    ldp x29, x30, [sp], #16
    ret
Lread_glow:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    RNUM "DarkTicksRemaining"
    str w0, [x19, #GS_DARK]
    ldp x29, x30, [sp], #16
    ret
.endif
