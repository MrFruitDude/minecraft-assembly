; What soundev.s has to know once a tick about the player and the things around that hum
.include "macros.inc"
.include "contract.inc"
.include "parity.inc"
.include "sound.inc"
.set ENT_DEFS_ONLY, 1
.include "../entity.s"
.set PLAY_DEFS_ONLY, 1
.include "../play.s"
.text
.macro FD r, bits
    MOV64 x16, \bits
    fmov \r, x16
.endm

.set MAXKIND, 512
.set ANGER, EN_DATA0+36             ; of a bee: entmodel.s flags
.set DF_ANGRY, 12
.set DF_SEARCHES, 13                ; entmodel.s DF_A of a sniffer
.set SNIFFER_DIGS, EN_DATA0+4       ; entmodel.s ED_D1: the tick after the one the digging began, 0 = it does not dig
.set SNIFFER_FLAGS, EN_DATA0+36
.set BEAM_TICKS, EN_DATA0+4         ; HD_B of hostile.s and remote.s
.set BEAM_FLAGS, EN_DATA0+8         ; HD_FLAGS, bit 0: the beam is on
.set NET_VALUE, 48                  ; net.s NV_SIZE
.zerofill __DATA,__bss,kinds,MAXKIND,3      ; u8 SK_* by entity type
.zerofill __DATA,__bss,elder,4,2            ; entity type of the elder guardian
.zerofill __DATA,__bss,bubbles,8,2          ; first state of the bubble column (drags down), the next one lifts; + 1
.zerofill __DATA,__common,_amb_tk,TK_SIZE,3    ; the last one, also for tests
.globl _amb_tk

; _amb_init(): after _ent_init. Finds what hums by its name
FN _amb_init
    ENTER
    ADR x9, song_name
    ADR x10, _se_song_fn
    str x9, [x10]
    ADR x21, kinds
    mov w20, #0
1:  CSTR x0, "minecraft:entity_type"
    mov w1, w20
    bl _reg_name
    cbz x0, 4f
    mov x22, x0
.macro IS name, kind
    mov x0, x22
    CSTR x1, "minecraft:\name"
    bl _strcmp
    mov w23, #\kind
    cbz w0, 3f
.endm
    IS bee, SK_BEE
    IS guardian, SK_GUARDIAN
    IS sniffer, SK_SNIFFER
    IS happy_ghast, SK_GHAST
    IS nautilus, SK_NAUTILUS
    IS zombie_nautilus, SK_NAUTILUS
    mov x0, x22
    CSTR x1, "minecraft:elder_guardian"
    bl _strcmp
    cbnz w0, 5f
    ADR x9, elder
    str w20, [x9]
    mov w23, #SK_GUARDIAN
    b 3f
5:  mov x0, x22
    CSTR x1, "minecart"
    bl _strstr
    mov w23, #SK_CART
    cbz x0, 2f
3:  strb w23, [x21, w20, uxtw]
2:  add w20, w20, #1
    cmp w20, #MAXKIND
    b.lo 1b
4:  CSTR x0, "minecraft:bubble_column"
    bl _block_by_name
    add w0, w0, #1
    ADR x9, bubbles
    str w0, [x9]
    LEAVE

; song_name(w0 number of a song in a jukebox) -> cstr or NULL: in the server's order, else in the pack's
.p2align 2
song_name:
    ENTER NET_VALUE
    mov w19, w0
    CSTR x0, "minecraft:jukebox_song"
    bl _net_reg
    cbz x0, 1f
    mov w1, w19
    mov x2, sp
    bl _net_reg_entry
    LEAVE
1:  CSTR x0, "minecraft:jukebox_song"
    mov w1, w19
    bl _reg_name
    LEAVE

; hum(EN*, ctx): mob_sounds.rs start_mob_sounds and start_riding_sound, and the carts
.p2align 2
hum:
    ldr w9, [x0, #EN_TYPE]
    cmp w9, #MAXKIND
    b.hs 1f
    ADR x10, kinds
    ldrb w3, [x10, w9, uxtw]
    cbz w3, 1f
    ldr w10, [x0, #E_PF]
    tbz w10, #15, 2f                ; PF_SILENT
1:  ret
2:  ENTER
    mov x19, x0
    mov w20, w3
    mov w21, #0                     ; SKF_*
    ldr w22, [x19, #EN_FLAGS]
    ; w23: the player sits on it. Only a server says so, own worlds have no riding
    ADR x9, _play_me
    ldr w9, [x9, #PM_VEHICLE]
    ldr w10, [x19, #EN_ID]
    cmp w9, w10
    cset w23, eq
    ubfx w9, w22, #8, #1            ; EF2_REMOTE
    and w23, w23, w9
    ldr d3, [x19, #EN_VEL]
    ldr d4, [x19, #EN_VEL+16]
    fmul d8, d3, d3
    fmadd d8, d4, d4, d8            ; along the ground, squared
    cmp w20, #SK_BEE
    b.eq 20f
    cmp w20, #SK_GUARDIAN
    b.eq 30f
    cmp w20, #SK_SNIFFER
    b.eq 40f
    b.hi 50f
    bfi w21, w23, #2, #1            ; SKF_RIDDEN
    b 80f

20: ldr w11, [x19, #ANGER]
    ubfx w21, w11, #DF_ANGRY, #1    ; SKF_ANGRY
    ubfx w11, w22, #7, #1           ; EF2_BABY
    bfi w21, w11, #1, #1            ; SKF_BABY
    b 80f

30: ldr w9, [x19, #BEAM_FLAGS]
    tbz w9, #0, 99f
    ldr w9, [x19, #EN_TYPE]
    ADR x10, elder
    ldr w10, [x10]
    cmp w9, w10
    mov w10, #80                    ; ticks until the beam hits
    mov w11, #60
    csel w10, w11, w10, eq
    ldr w9, [x19, #BEAM_TICKS]
    cmp w9, w10
    csel w9, w9, w10, lt            ; hostile.s and remote.s may count on
    scvtf s3, w9
    scvtf s0, w10
    fdiv s3, s3, s0
    b 81f

40: ldr x9, [x19, #EN_TARGET]
    cbnz x9, 99f
    ldr w9, [x19, #SNIFFER_FLAGS]
    ldr w10, [x19, #SNIFFER_DIGS]
    and w9, w9, #1 << DF_SEARCHES
    orr w9, w9, w10
    cbz w9, 99f
    b 80f

50: cbz w23, 99f
    ldr d3, [x19, #EN_VEL+8]
    fmadd d8, d3, d3, d8
    mov x0, x19
    bl _ent_eye_y
    fmov d9, d0
    ldr d0, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    fcvtms w1, d0
    fcvtms w2, d9
    fcvtms w3, d2
    mov w24, w2
    ldr x0, [x19, #EN_LEVEL]
    bl _ent_fluid_at
    cmp w0, #1
    b.ne 80f
    fcvt d0, s0
    scvtf d1, w24
    fadd d0, d0, d1
    fcmp d9, d0
    b.pl 80f
    mov w21, #SKF_UNDERWATER

80: fsqrt d3, d8
    fcvt s3, d3
81: ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    mov w0, w20
    ldr w1, [x19, #EN_ID]
    mov w2, w21
    bl _se_ent
99: LEAVE

; _amb_tick(PL*, w1 TKF_* the caller knows: world, paused, loading, boss, credits): 20 times a second, always.
; Without TKF_WORLD the player is not looked at.
FN _amb_tick
    ENTER
    mov x19, x0
    mov w20, w1
    ADR x21, _amb_tk
    stp xzr, xzr, [x21]
    stp xzr, xzr, [x21, #16]
    stp xzr, xzr, [x21, #32]
    stp xzr, xzr, [x21, #48]
    mov w9, #-1
    stp w9, wzr, [x21, #TK_BIOME]
    tbz w20, #0, 9f
    ADR x22, _lvl_main
    ldp d8, d9, [x19, #PL_POS]
    ldr d10, [x19, #PL_POS+16]
    ldr s0, [x19, #PL_EYE]
    fcvt d11, s0
    stp d8, d9, [x21, #TK_POS]
    str d10, [x21, #TK_POS+16]
    fadd d1, d9, d11
    str d1, [x21, #TK_EYEY]
    ldp d2, d3, [x19, #PL_VEL]
    ldr d4, [x19, #PL_VEL+16]
    fmul d2, d2, d2
    fmadd d2, d3, d3, d2
    fmadd d2, d4, d4, d2
    str d2, [x21, #TK_SPEED2]
    ADR x9, _lvl_light
    stp x9, x22, [x21, #TK_LIGHT]
    ldr w9, [x22, #LVL_DIM]
    str w9, [x21, #TK_DIM]
    ldr w9, [x19, #PL_FLAGS]
    mov w10, #TKF_UNDERWATER
    tst w9, #PF_EYEWATER
    csel w10, w10, wzr, ne
    orr w20, w20, w10
    mov w10, #TKF_GLIDING
    tst w9, #PF_GLIDE
    csel w10, w10, wzr, ne
    orr w20, w20, w10
    ldr w9, [x19, #PL_MODE]
    mov w10, #TKF_CREATIVE
    cmp w9, #1
    csel w10, w10, wzr, eq
    mov w11, #TKF_SPECTATOR
    cmp w9, #3
    csel w10, w11, w10, eq
    orr w20, w20, w10
    mov x0, x22
    fcvtms w1, d8
    fcvtms w2, d1
    fcvtms w3, d10
    adrp x9, _spawn_biome_fn@PAGE
    ldr x9, [x9, _spawn_biome_fn@PAGEOFF]
    blr x9
    str w0, [x21, #TK_BIOME]
    tbnz w20, #6, 9f                ; TKF_PAUSED: nothing moves
    bl bubble
    str w0, [x21, #TK_BUBBLE]
    mov x0, x22
    ADR x1, hum
    mov x2, #0
    bl _ent_each
9:  str w20, [x21, #TK_FLAGS]
    mov x0, x21
    bl _se_tick
    LEAVE

; bubble() -> w0 0 none, 1 upwards, 2 dragging down: the first bubble column in the player's box less 0.4 at both ends,
; x fastest, then y, then z. d8-d10 the feet, d11 the height of the eyes, x22 the level.
.p2align 2
bubble:
    ENTER
    FD d3, 0x3fd3333333333333       ; 0.3
    FD d4, 0x3eb0c6f7a0b5ed8d       ; 1e-6
    fsub d5, d3, d4
    fsub d0, d8, d5
    fadd d1, d8, d5
    fcvtms w19, d0
    fcvtms w20, d1
    fsub d0, d10, d5
    fadd d1, d10, d5
    fcvtms w23, d0
    fcvtms w24, d1
    FD d2, 0x3ffccccccccccccd       ; 1.8 high, 1.5 bent, 0.6 flat
    fmov d6, #1.5
    FD d7, 0x3ff6666666666666       ; 1.4
    fcmp d11, d7
    fcsel d2, d6, d2, mi
    FD d6, 0x3fe3333333333333
    fmov d7, #0.5
    fcmp d11, d7
    fcsel d2, d6, d2, mi
    FD d6, 0x3fd99999a0000000       ; 0.4f
    fadd d0, d9, d6
    fadd d1, d9, d2
    fsub d1, d1, d6
    fmin d2, d0, d1                 ; a flat box turns over
    fmax d1, d0, d1
    fadd d0, d2, d4
    fsub d1, d1, d4
    fcvtms w25, d0
    fcvtms w26, d1
    ADR x9, bubbles
    ldr w27, [x9]
    cbz w27, 8f
1:  mov w28, w25
2:  mov w21, w19
3:  mov x0, x22
    mov w1, w21
    mov w2, w28
    mov w3, w23
    bl _lvl_get
    add w0, w0, #1
    subs w0, w0, w27
    b.lo 4f
    cmp w0, #1
    b.hi 4f
    mov w9, #2
    sub w0, w9, w0
    LEAVE
4:  add w21, w21, #1
    cmp w21, w20
    b.le 3b
    add w28, w28, #1
    cmp w28, w26
    b.le 2b
    add w23, w23, #1
    cmp w23, w24
    b.le 1b
8:  mov w0, #0
    LEAVE
