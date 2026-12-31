; potfx.s with the real vitals, item, pack and NBT modules over the stub level and entities:
;   tools/t.sh potfx vitals combat item pack rng jmath nbt json        (vitals.s with the potfx patches)
; Draws, places and speeds come from test/gen_potfx.py, a model of the rules in items/potions.rs and mobs.rs. SKIP without a pack.
; The hooks in entity.s, hostile.s and explode.s: test/e2e_enchfx.py.
.include "test.inc"
.include "test/stub_vitals.s"
.include "test/potfx_cases.inc"
.set XC_PLAYER, 32
.set XC_CAUSER, 40
.set XC_SPARE, 80
.set XP_FLAGS, 36
.set T_CRAMMING, 276                    ; entity.s
.set T_GRIEF, 324
.set T_PF, 696
.set T_BYTES, 1024
.zerofill __DATA,__common,_ent_g,8704,4
.globl _ent_g
.zerofill __DATA,__common,_xpl_cb,8,3
.globl _xpl_cb
.zerofill __DATA,__bss,cb,96,4
.zerofill __DATA,__bss,cbp,96,4
.zerofill __DATA,__bss,mob,T_BYTES,4
.zerofill __DATA,__bss,crowd,64*T_BYTES,4
.zerofill __DATA,__bss,made,8*T_BYTES,4
.zerofill __DATA,__bss,nmade,4,2
.zerofill __DATA,__bss,sized,8*4,2      ; what _cube_sized made of each
.zerofill __DATA,__bss,blast,80,4       ; u32 calls, flags; f32 radius; f64[3] at 16; who; causer, the player's flags; spare's answer
.zerofill __DATA,__bss,effs,16,2
.zerofill __DATA,__bss,kinds,8,2        ; slime, silverfish

FN _ent_spawn                           ; keeps type and place; no more than 8
    ADR x9, nmade
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    and w10, w10, #7
    ADR x9, made
    mov w12, #T_BYTES
    umaddl x0, w10, w12, x9
    str w1, [x0, #EN_TYPE]
    stp d0, d1, [x0, #EN_POS]
    str d2, [x0, #EN_POS+16]
    ret
FN _cube_sized
    ADR x9, made
    sub x9, x0, x9
    lsr x9, x9, #10
    ADR x10, sized
    str w1, [x10, x9, lsl #2]
    ret
FN _explode
    ENTER
    mov x19, x3
    ADR x20, blast
    ldr w10, [x20]
    add w10, w10, #1
    stp w10, w1, [x20]
    str s3, [x20, #8]
    stp d0, d1, [x20, #16]
    str d2, [x20, #32]
    ldr x9, [x19, #XC_CAUSER]
    stp x2, x9, [x20, #40]
    ldr x9, [x19, #XC_PLAYER]
    ldr w9, [x9, #XP_FLAGS]
    str w9, [x20, #56]
    mov w9, #-1
    str w9, [x20, #60]
    ldr x9, [x19, #XC_SPARE]            ; does a minecart sit it out?
    cbz x9, 1f
    mov x21, x9
    CSTR x0, "minecraft:chest_minecart"
    bl _ent_find
    ADR x1, crowd
    str w0, [x1, #EN_TYPE]
    blr x21
    str w0, [x20, #60]
    CSTR x0, "minecraft:zombie"
    bl _ent_find
    ADR x1, crowd
    str w0, [x1, #EN_TYPE]
    blr x21
    str w0, [x20, #64]
1:  LEAVE

; Horizon's recording, docs/FIXTURES2.md. efx_infested.bin, 72 bytes: u32 seed, look, silverfish, 0; f64 velocity[2][3]; u64 random
; state afterwards
.section __TEXT,__const
.p2align 3
looks: .double 0, 0, 1, 0.6, -0.48, 0.64, -0.8, 0.6, 0
.zerofill __DATA,__bss,leapdice,64,4
.zerofill __DATA,__bss,leaps,48,4
.text
.p2align 2
RecordedLeaps:
    ENTER 0
    CSTR x0, "build/fixtures2/efx_infested.bin"
    mov w1, #72
    mov w2, #3000
    bl Recording
    cbz x0, 9f
    mov x23, x0
    mov x24, x1
    mov x25, #0
    mov w26, #0
1:  ADR x0, leapdice
    ldr w1, [x23]
    bl _lr_seed
    ADR x9, leaps
    movi v0.16b, #0
    stp q0, q0, [x9]
    str q0, [x9, #32]
    ADR x0, leapdice
    ldr w9, [x23, #4]
    mov w10, #24
    ADR x1, looks
    umaddl x1, w9, w10, x1
    ADR x2, leaps
    CKCALL _potfx_leaps
    ldr w9, [x23, #8]
    add w26, w26, w9
    cmp w0, w9
    cset w0, eq
    CHECK "efx_infested count", x25
    ADR x0, leaps
    add x1, x23, #16
    mov x2, #48
    bl _memcmp
    cmp w0, #0
    cset w0, eq
    CHECK "efx_infested leap", x25
    ADR x9, leapdice
    ldr x9, [x9, #LR_STATE]
    ldr x10, [x23, #64]
    cmp x9, x10
    cset w0, eq
    CHECK "efx_infested random", x25
    add x25, x25, #1
    add x23, x23, #72
    cmp x23, x24
    b.lo 1b
    CSTR x0, "efx_infested.bin: %ld blows compared, %ld silverfish\n"
    mov x1, x25
    mov w2, w26
    bl Told
9:  LEAVE

FN _main
    ENTER 0
    ADR x19, vt
    ADR x20, pl
    ADR x21, _stub_level
    ADR x22, iv
    bl _jm_init
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    cbz w0, 1f
    CSTR x0, "SKIP: no build/pack/26.4.1.pack\n"
    bl _printf
    b 9f
1:  mov w0, #42
    bl _vit_seed
    mov x0, x19
    CKCALL _vit_init
    ADR x9, _xpl_cb
    ADR x10, cb
    str x10, [x9]
    ADR x9, cbp
    str x9, [x10, #XC_PLAYER]
    ADR x23, effs
    CSTR x0, "minecraft:oozing"
    bl _eff_find
    str w0, [x23]
    CSTR x0, "minecraft:weaving"
    bl _eff_find
    str w0, [x23, #4]
    CSTR x0, "minecraft:wind_charged"
    bl _eff_find
    str w0, [x23, #8]
    CSTR x0, "minecraft:infested"
    bl _eff_find
    str w0, [x23, #12]
    ADR x23, kinds
    CSTR x0, "minecraft:slime"
    bl _ent_find
    str w0, [x23]
    CSTR x0, "minecraft:silverfish"
    bl _ent_find
    str w0, [x23, #4]
    bl Fish
    bl Webs
    bl Wind
    bl Ooze
    bl Player
    bl RecordedLeaps
9:  CSTR x0, "potfx"
    bl _t_done
    LEAVE

; Mob(w0 index into effs): a dead zombie at (0.5, 60, 0.5) with that effect, and nothing recorded
Mob:
    ENTER
    mov w23, w0
    bl Fresh
    ADR x24, mob
    mov x0, x24
    mov x1, #T_BYTES
    bl _bzero
    ADR x0, made
    mov x1, #(8*T_BYTES)
    bl _bzero
    ADR x9, nmade
    str wzr, [x9]
    ADR x9, blast
    str wzr, [x9]
    ADR x9, _ent_g
    mov w10, #24
    str w10, [x9, #T_CRAMMING]
    mov w10, #1
    str w10, [x9, #T_GRIEF]
    str x21, [x24, #EN_LEVEL]
    fmov d0, #0.5
    DK d1, 60.0
    stp d0, d1, [x24, #EN_POS]
    str d0, [x24, #EN_POS+16]
    FK s0, 0.6
    FK s1, 1.95
    stp s0, s1, [x24, #EN_WIDTH]
    ADR x9, effs
    ldr w1, [x9, w23, uxtw #2]
    mov x0, x24
    mov w2, #0
    mov w3, #100
    mov w4, #0
    bl Give
    LEAVE
; Give(EN*, w1 effect): one more, straight into the record (entity.s: E_NEFF, E_EFF)
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
Give:
    ldr w9, [x0, #E_NEFF]
    add w10, w9, #1
    str w10, [x0, #E_NEFF]
    add x0, x0, #E_EFF
    mov w10, #EI_SIZE
    umaddl x0, w9, w10, x0
    str w1, [x0]
    ret
.macro MADE name, want
    ADR x9, nmade
    ldr w12, [x9]
    IS "\name", w12, \want
.endm
.macro BITS name, reg, mem              ; a double against the table's, bit for bit
    ldr x10, \mem
    fmov x11, \reg
    cmp x10, x11
    cset w0, eq
    CHECK "\name", x25
.endm

Fish:
    ENTER
    ADR x26, Cfish
    mov w25, #0
1:  mov w0, #3
    bl Mob
    ADR x24, mob
    add x0, x24, #EN_RNG
    ldr x1, [x26]
    bl _lr_seed
    ldp s0, s1, [x26, #8]
    str s0, [x24, #EN_PPITCH]
    str s1, [x24, #EN_PHEADYAW]
    mov x0, x24
    CKCALL _potfx_mob_hurt
    ADR x9, nmade
    ldr w10, [x9]
    ldr w11, [x26, #16]
    cmp w10, w11
    cset w0, eq
    CHECK "how many silverfish", x25
    ADR x9, _stub_calls
    ldr w10, [x9, #4]
    ldr w11, [x26, #16]
    cmp w10, w11
    cset w0, eq
    CHECK "a sound for each", x25
    ldr x10, [x24, #EN_RNG]
    ldr x11, [x26, #24]
    cmp x10, x11
    cset w0, eq
    CHECK "the bearer's random", x25
    ldr w23, [x26, #16]
    ADR x24, made
    add x27, x26, #32
2:  cbz w23, 3f
    ldp d0, d1, [x24, #EN_VEL]
    BITS "leaps x", d0, [x27]
    ldp d0, d1, [x24, #EN_VEL]
    BITS "leaps y", d1, "[x27, #8]"
    ldr d0, [x24, #EN_VEL+16]
    BITS "leaps z", d0, "[x27, #16]"
    ldr d0, [x24, #EN_POS+8]
    NEARD "from half the height", 60.975
    ADR x9, kinds
    ldr w9, [x9, #4]
    ldr w10, [x24, #EN_TYPE]
    cmp w9, w10
    cset w0, eq
    CHECK "a silverfish", x25
    add x24, x24, #T_BYTES
    add x27, x27, #24
    sub w23, w23, #1
    b 2b
3:  add x26, x26, #80
    add w25, w25, #1
    cmp w25, #NFISH
    b.lo 1b
    mov w0, #1                          ; another effect does nothing
    bl Mob
    ADR x0, mob
    CKCALL _potfx_mob_hurt
    MADE "not infested", 0
    LEAVE

; the ground of gen_potfx.py's solid()
Ground:
    ENTER
    CSTR x0, "minecraft:stone"
    bl _st_find
    mov w28, w0
    mov w23, #-6
1:  mov w24, #-6
2:  add w9, w23, w23, lsl #1
    add w9, w9, w24
    tst w9, #3
    b.eq 3f
    mov x0, x21
    mov w1, w23
    mov w2, #59
    mov w3, w24
    mov w4, w28
    mov w5, #3
    bl _lvl_set
3:  add w24, w24, #1
    cmp w24, #7
    b.ne 2b
    add w23, w23, #1
    cmp w23, #7
    b.ne 1b
    mov x0, x21
    mov w1, #1
    mov w2, #60
    mov w3, #1
    mov w4, w28
    mov w5, #3
    bl _lvl_set
    LEAVE

Webs:
    ENTER
    CSTR x0, "minecraft:cobweb"
    bl _st_find
    mov w28, w0
    ADR x26, Cwebs
    mov w25, #0
1:  mov w0, #1
    bl Mob
    bl Ground
    ADR x24, mob
    add x0, x24, #EN_RNG
    ldr x1, [x26]
    bl _lr_seed
    fmov d3, #0.5
    ldp w9, w10, [x26, #8]
    ldr w11, [x26, #16]
    scvtf d0, w9
    scvtf d1, w10
    scvtf d2, w11
    fadd d0, d0, d3
    fadd d2, d2, d3
    stp d0, d1, [x24, #EN_POS]
    str d2, [x24, #EN_POS+16]
    mov x0, x24
    CKCALL _potfx_mob_gone
    ldr x10, [x24, #EN_RNG]
    ldr x11, [x26, #24]
    cmp x10, x11
    cset w0, eq
    CHECK "the bearer's random", x25
    ADR x9, _stub_calls
    ldr w10, [x9, #8]
    ldr w11, [x26, #20]
    cmp w10, w11
    cset w0, eq
    CHECK "a level event for each web", x25
    ldr w23, [x26, #20]
    add x27, x26, #32
2:  cbz w23, 3f
    mov x0, x21
    ldp w1, w2, [x27]
    ldr w3, [x27, #8]
    bl _lvl_get
    cmp w0, w28
    cset w0, eq
    CHECK "a cobweb there", x25
    add x27, x27, #12
    sub w23, w23, #1
    b 2b
3:  mov w23, #0                         ; and nowhere else
    mov w24, #-6
4:  mov w27, #-6
5:  mov w20, #58
6:  mov x0, x21
    mov w1, w24
    mov w2, w20
    mov w3, w27
    bl _lvl_get
    cmp w0, w28
    cinc w23, w23, eq
    add w20, w20, #1
    cmp w20, #64
    b.ne 6b
    add w27, w27, #1
    cmp w27, #7
    b.ne 5b
    add w24, w24, #1
    cmp w24, #7
    b.ne 4b
    ADR x20, pl
    ldr w11, [x26, #20]
    cmp w23, w11
    cset w0, eq
    CHECK "no other cobweb", x25
    add x26, x26, #72
    add w25, w25, #1
    cmp w25, #NWEBS
    b.lo 1b
    mov w0, #1                          ; mob griefing off
    bl Mob
    bl Ground
    ADR x9, _ent_g
    str wzr, [x9, #T_GRIEF]
    ADR x0, mob
    CKCALL _potfx_mob_gone
    ADR x9, _stub_calls
    ldr w12, [x9, #8]
    IS "no webs without mob griefing", w12, 0
    LEAVE

Wind:
    ENTER
    ADR x26, Cwind
    mov w25, #0
1:  mov w0, #2
    bl Mob
    ADR x24, mob
    add x0, x24, #EN_RNG
    ldr x1, [x26]
    bl _lr_seed
    mov x0, x24
    CKCALL _potfx_mob_gone
    ADR x9, blast
    ldr w10, [x9, #8]
    ldr w11, [x26, #8]
    cmp w10, w11
    cset w0, eq
    CHECK "radius", x25
    add x26, x26, #16
    add w25, w25, #1
    cmp w25, #NWIND
    b.lo 1b
    ADR x23, blast
    ldr w12, [x23]
    IS "one gust", w12, 1
    ldr w12, [x23, #4]
    IS "with the breeze's sound, and it moves items", w12, 6275     ; 3 + 128 + 2048 + 4096
    ldr d0, [x23, #24]
    NEARD "from the middle", 60.975
    ldr x9, [x23, #40]
    cmp x9, x24
    cset w12, eq
    IS "the mob's own", w12, 1
    ldr w12, [x23, #60]
    IS "a minecart is pushed", w12, 0
    mov w0, #2
    bl Mob
    mov w9, #32768
    str w9, [x24, #T_PF]
    ADR x9, _ent_g
    str wzr, [x9, #T_GRIEF]
    mov x0, x24
    CKCALL _potfx_mob_gone
    ldr w12, [x23, #4]
    IS "a silent mob's is mute", w12, 14467
    ldr w12, [x23, #60]
    IS "a minecart ignores it without mob griefing", w12, 1
    ldr w12, [x23, #64]
    IS "a zombie does not", w12, 0
    mov w0, #2                          ; a server's
    bl Mob
    str wzr, [x21, #LVL_AUTH]
    mov x0, x24
    CKCALL _potfx_mob_gone
    mov w9, #1
    str w9, [x21, #LVL_AUTH]
    ldr w12, [x23]
    IS "not on a server's level", w12, 0
    LEAVE

; Near(w0 slimes): the bearer, a zombie, a slime that is gone, and so many slimes
Near:
    ENTER
    mov w23, w0
    ADR x24, _sv_ents
    ADR x25, crowd
    ADR x9, mob
    str x9, [x24], #8
    ADR x27, kinds
    ldr w27, [x27]
    str w27, [x9, #EN_TYPE]             ; a slime itself: it does not count
    mov w26, #0
1:  str x25, [x24], #8
    cmp w26, #0
    csel w9, wzr, w27, eq               ; the first is something else
    str w9, [x25, #EN_TYPE]
    mov w10, #EF2_ALIVE
    mov w11, #EF2_REMOVED
    cmp w26, #1
    csel w10, w11, w10, eq
    str w10, [x25, #EN_FLAGS]
    add x25, x25, #T_BYTES
    add w26, w26, #1
    add w9, w23, #2
    cmp w26, w9
    b.lo 1b
    ADR x9, _sv_nents
    add w10, w23, #3
    str w10, [x9]
    LEAVE
.macro OOZE name, slimes, limit, want
    mov w0, #0
    bl Mob
    mov w0, #\slimes
    bl Near
    ADR x9, _ent_g
    mov w10, #\limit
    str w10, [x9, #T_CRAMMING]
    ADR x0, mob
    CKCALL _potfx_mob_gone
    MADE "\name", \want
.endm
Ooze:
    ENTER 32
    ADR x9, _sv_ents                    ; room for 8: small limits
    OOZE "no limit", 4, 0, 2
    OOZE "limit 1 with one", 1, 1, 0
    OOZE "limit 4 with four", 4, 4, 0
    OOZE "limit 4 with three", 3, 4, 1
    OOZE "limit 3 with four", 4, 3, 0
    OOZE "limit 5 with three", 3, 5, 2
    add x0, x21, #LVL_RNG
    mov x1, #77
    bl _lr_seed
    OOZE "nobody near", 0, 24, 2
    mov x0, sp                          ; each turned by a draw of the level's
    mov x1, #77
    bl _lr_seed
    ADR x23, made
.rept 2
    mov x0, sp
    bl _lr_float
    FK s1, 360.0
    fmul s0, s0, s1
    ldr s1, [x23, #EN_YAW]
    ldr s2, [x23, #EN_PBODYYAW]
    fcmp s0, s1
    fccmp s0, s2, #0, eq
    cset w12, eq
    IS "its yaw", w12, 1
    add x23, x23, #T_BYTES
.endr
    ADR x23, sized
    ldp w12, w24, [x23]
    IS "size 2", w12, 2
    IS "both", w24, 2
    ADR x23, made
    ldr d0, [x23, #EN_POS+8]
    NEARD "half a block up", 60.5
    ldr w12, [x23, #EN_TYPE]
    ADR x9, kinds
    ldr w9, [x9]
    cmp w12, w9
    cset w12, eq
    IS "a slime", w12, 1
    LEAVE

.macro HAS name, amp=0
    EFF \name, \amp, 1000
.endm
Player:
    ENTER
    mov w0, #0
    bl Mob
    HAS oozing
    HAS wind_charged
    add x0, x21, #LVL_RNG
    mov x1, #1
    bl _lr_seed
    HURT generic_kill, 1000.0
    MADE "nothing yet at the blow", 0
    ldr w12, [x19, #VT_NEFF]
    IS "the effects are gone", w12, 0
    TICKS 1
    MADE "two slimes a tick later", 2
    ADR x23, blast
    ldr w12, [x23]
    IS "and a gust", w12, 1
    ldr d0, [x23, #24]
    NEARD "from their middle", 60.9
    ldr x9, [x23, #48]
    cmp x9, #1
    cset w12, eq
    IS "the player's", w12, 1
    ldr w12, [x23, #56]
    IS "which spares them", w12, 4
    ldr w12, [x23, #60]
    IS "no mob's", w12, -1
    TICKS 3
    MADE "once", 2
    ADR x9, cbp
    ldr w12, [x9, #XP_FLAGS]
    IS "their own flags stay", w12, 0
    ; they are back before that tick
    mov w0, #0
    bl Mob
    HAS oozing
    HURT generic_kill, 1000.0
    mov x0, x19
    mov x1, x20
    CKCALL _vit_respawn
    TICKS 2
    MADE "forgotten", 0
    ; infested: blows until one of them counts, as the level's random has it (seed 1 of the table)
    ADR x26, Cfish
    mov w0, #1
    bl Mob
    HAS infested
    add x0, x21, #LVL_RNG
    ldr x1, [x26]
    bl _lr_seed
    ldp s0, s1, [x26, #8]
    str s0, [x20, #PL_PITCH]
    str s1, [x20, #PL_YAW]
    HURT generic, 2.0
    ADR x9, nmade
    ldr w23, [x9]
    ldr w9, [x26, #16]
    cmp w23, w9
    cset w12, eq
    IS "silverfish from the player", w12, 1
    ADR x24, made
    mov x25, #0
    ldr d0, [x24, #EN_VEL]
    BITS "they leap where the player looks", d0, "[x26, #32]"
    ldr d0, [x24, #EN_POS+8]
    NEARD "from half their height", 60.9
    ; and the blow that kills
    mov w0, #1
    bl Mob
    HAS infested
    add x0, x21, #LVL_RNG
    ldr x1, [x26]
    bl _lr_seed
    HURT generic_kill, 1000.0
    ADR x9, nmade
    ldr w23, [x9]
    ldr w9, [x26, #16]
    cmp w23, w9
    cset w12, eq
    IS "also from the last blow", w12, 1
    LEAVE
