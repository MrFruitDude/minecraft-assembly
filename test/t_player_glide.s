; Gliding in player.s and glide.s, every tick bit for bit against test/fixtures/glide.bin, which test/climb_oracle.rs works
; out with Horizon's own fall_flying_movement, fly_into_wall_damage, living_air.rs, living_fluid.rs and entity_move.rs.
; The elytra's use, wear and damage are counted here in place of glide.s's own _glide_fn.
;   TN=player_glide tools/t.sh player glide feat_misc json ../test/stub_glide ../test/stub_piston world blocks pack jmath
.include "test.inc"
.include "contract.inc"
.include "parity.inc"
.include "test/sense.inc"

.set NKINDS, 13
.set AIR_KIND, 99                   ; climb_oracle.rs AIR
.set T_POSE, 140                    ; PL_POSE
.set T_TICKS, 142                   ; PL_GLIDETICKS
.set T_SWIM_BIT, 26                 ; PF_SWIM

.section __DATA,__const
.p2align 3
Lkinds:                             ; the kinds of climb_oracle.rs
    .quad K0, K1, K2, K3, K4, K5, K6, K7, K8, K9, K10, K11, K12
.section __TEXT,__cstring
K0: .asciz "minecraft:stone"
K1: .asciz "minecraft:ladder[facing=north]"
K2: .asciz "minecraft:ladder[facing=south]"
K3: .asciz "minecraft:vine[south=true]"
K4: .asciz "minecraft:oak_trapdoor[facing=north,open=true]"
K5: .asciz "minecraft:waxed_copper_trapdoor[facing=south,open=true]"
K6: .asciz "minecraft:scaffolding[distance=0,bottom=false]"
K7: .asciz "minecraft:scaffolding[distance=1,bottom=true]"
K8: .asciz "minecraft:scaffolding[distance=1,bottom=false]"
K9: .asciz "minecraft:powder_snow"
K10: .asciz "minecraft:cobweb"
K11: .asciz "minecraft:sweet_berry_bush[age=2]"
K12: .asciz "minecraft:water"
.zerofill __DATA,__bss,pl,PL_SIZE,4
.zerofill __DATA,__bss,iv,IV_SIZE,4
.zerofill __DATA,__bss,no_glider,4,2
.zerofill __DATA,__bss,spin,4,2         ; ticks left, for _player_spin
.zerofill __DATA,__bss,wear,16,3        ; u32 times worn, + 8 f64 damage from walls
.zerofill __DATA,__bss,states,4*NKINDS,3
.text

; put(x0 blocks of a case, w1 n, w2 1 the block or 0 air)
put:
    ENTER
    mov x19, x0
    mov w20, w1
    mov w22, w2
1:  cbz w20, 9f
    ldp w0, w1, [x19]
    ldp w2, w3, [x19, #8]
    add x19, x19, #16
    cmp w3, #AIR_KIND
    csel w21, w22, wzr, ne
    ADR x9, states
    csel w3, w3, wzr, ne
    ldr w3, [x9, w3, uxtw #2]
    cmp w21, #0
    csel w3, w3, wzr, ne
    bl _world_set_block
    sub w20, w20, #1
    b 1b
9:  LEAVE

; worn(w0 what, x1 PL*, s0) -> w0: _player_glide_fn
worn:
    cmp w0, #1
    b.hi 1f
    b.lo 3f
    b _glide_move
3:
    ADR x9, no_glider
    ldr w9, [x9]
    cmp w9, #0
    cset w0, eq
    ret
1:  ADR x9, wear
    cmp w0, #2
    b.ne 2f
    ldr w10, [x9]
    add w10, w10, #1
    str w10, [x9]
    ret
2:  ldr d1, [x9, #8]
    fcvt d0, s0
    fadd d1, d1, d0
    str d1, [x9, #8]
    ret

; WORN name, want: what _glide_worn answers now
.macro WORN name, want
    bl _glide_worn
    cmp w0, #\want
    cset x0, eq
    CHECK "\name", #0
.endm
; glider(): glide.s by itself: item_sync.rs can_glide_using, levitation, a server, the wall
glider:
    ENTER
    ADR x19, _sv_inv
    add x19, x19, #38*SK_SIZE
    WORN "nothing on the chest", 0
    CSTR x0, "minecraft:elytra"
    bl _item_find
    mov w9, #1
    stp w0, w9, [x19]
    WORN "an elytra", 1
    mov w9, #430
    str w9, [x19, #SK_DAMAGE]
    WORN "two uses left", 1
    mov w9, #431
    str w9, [x19, #SK_DAMAGE]
    WORN "the last use stays", 0
    str wzr, [x19, #SK_DAMAGE]
    ADR x20, _stub_levit
    str wzr, [x20]
    WORN "levitating", 0
    mov w9, #-1
    str w9, [x20]
    ADR x20, _rm_active
    mov w9, #1
    str w9, [x20]
    WORN "on a server", 3
    ADR x21, _stub_hurt
    mov w0, #3                      ; a server deals the damage itself
    ADR x1, pl
    fmov s0, #5.0
    bl _glide_fn
    ldr w9, [x21]
    cmp w9, #0
    cset x0, eq
    CHECK "a server hurts", #0
    str wzr, [x20]
    ADR x0, _stub_sound
    ADR x1, pl
    bl _glide_enter
    mov w0, #3
    ADR x1, pl
    fmov s0, #5.0
    bl _glide_fn
    ldr s0, [x21]
    fmov s1, #5.0
    fcmp s0, s1
    cset x0, eq
    CHECK "the wall hurts", #0
    CSTR x0, "minecraft:entity.player.big_fall"
    bl _snd_find
    ADR x9, _stub_sound
    ldr w9, [x9]
    cmp w0, w9
    cset x0, eq
    CHECK "and sounds like a fall", #0
    LEAVE

; FX name, offset, want: 32 bits of _player_fx after _move_fx
.macro FX name, off, want
    ldr w9, [x21, #\off]
    MOV32 w10, \want
    cmp w9, w10
    cset x0, eq
    CHECK "\name", x9
.endm
; ONLY id, amplifier: this is the one effect there is
.macro ONLY id, amp
    CSTR x0, "\id"
    bl _eff_find
    mov w9, #\amp
    ADR x10, _stub_effid
    str w0, [x10]
    ADR x10, _stub_levit
    str w9, [x10]
    mov x0, x19
    CKCALL _move_fx
.endm
; moves(): glide.s _move_fx by itself: which effect goes where, Depth Strider's numbers, the cold, fast lava
moves:
    ENTER
    ADR x19, pl
    ADR x21, _player_fx
    ADR x22, _sv_vit
    ADR x23, _stub_depth
    mov x0, x19
    fmov d0, #0.5
    ADR x9, Lstand
    ldr d1, [x9]
    fmov d2, #0.5
    bl _player_init
    ADR x9, _stub_speed
    fmov d0, #1.5
    str d0, [x9]
    ONLY "minecraft:jump_boost", 3
    FX "the attribute", 4, 0x3ff80000
    FX "jump boost 4", 16, 3
    FX "no levitation", 20, -1
    FX "neither of the others", 24, 0
    FX "no depth strider", 28, 0
    ONLY "minecraft:levitation", 0
    FX "no jump boost", 16, -1
    FX "levitation 1", 20, 0
    ONLY "minecraft:slow_falling", 0
    FX "slow falling", 24, 1
    ONLY "minecraft:dolphins_grace", 0
    FX "dolphin's grace", 24, 2
    ONLY "minecraft:weaving", 0
    FX "weaving", 24, 8
    ADR x9, _lvl_main
    ldr w10, [x9, #LVL_FLAGS]
    orr w10, w10, #4
    str w10, [x9, #LVL_FLAGS]
    ONLY "minecraft:luck", 0
    FX "fast lava", 24, 4
    ADR x9, _sv_inv
    add x9, x9, #36*SK_SIZE
    mov w10, #1
    str w10, [x9, #SK_COUNT]
    mov w10, #1                     ; enchantment/depth_strider.json: a third per level
    str w10, [x23]
    ONLY "minecraft:luck", 0
    FX "depth strider 1", 28, 0x3eaaaaab
    mov w10, #2
    str w10, [x23]
    ONLY "minecraft:luck", 0
    FX "depth strider 2", 28, 0x3f2aaaab
    mov w10, #9
    str w10, [x23]
    ONLY "minecraft:luck", 0
    FX "no more than 1", 28, 0x3f800000
    ; the cold: -0.05f * ticks / 140, on the ground
    mov w10, #70
    str w10, [x22, #VT_FROZEN]
    ONLY "minecraft:luck", 0
    FX "half frozen", 12, 0xbf999999
    mov w10, #900
    str w10, [x22, #VT_FROZEN]
    ONLY "minecraft:luck", 0
    FX "frozen", 12, 0xbfa99999
    ADR x9, Lup
    ldr d0, [x9]
    str d0, [x19, #PL_POS+8]
    ONLY "minecraft:luck", 0
    FX "frozen in the air", 12, 0
    LEAVE
.section __TEXT,__const
.p2align 3
Lstand: .double 64.0
Lup: .double 64.3
.text

; state(x19 PL) -> w10 as in glide.bin: 1 ground, 2 sprints, 4 swims, 16 glides, pose << 8. Without 8, in water: PF_INWATER is
; asked again after the move, for the picture and the sounds. Keeps w9. Clobbers w11.
state:
    ldr w11, [x19, #PL_FLAGS]
    and w10, w11, #1                ; PF_GROUND
    ubfx w12, w11, #2, #1           ; PF_SPRINT
    orr w10, w10, w12, lsl #1
    ubfx w12, w11, #T_SWIM_BIT, #1
    orr w10, w10, w12, lsl #2
    ubfx w12, w11, #27, #1          ; PF_GLIDE
    orr w10, w10, w12, lsl #4
    ldrb w12, [x19, #T_POSE]
    orr w10, w10, w12, lsl #8
    ret

FN _main
    ENTER 32
    CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    cbz w0, 1f
    CSTR x0, "no data pack in build/pack"
    bl _rt_panic
1:  bl _jm_init
    ADR x19, Lkinds
    ADR x20, states
    mov w21, #0
2:  ldr x0, [x19, w21, uxtw #3]
    bl _st_find
    str w0, [x20, w21, uxtw #2]
    cmp w0, #0
    cset x0, gt
    CHECK "state known", x21
    add w21, w21, #1
    cmp w21, #NKINDS
    b.ne 2b

    ; stone at y = 63 under everything
    mov w19, #-5
3:  mov w20, #-6
4:  mov w0, w19
    mov w1, w20
    bl _chunk_new
    mov w9, #CS_GENERATED
    str w9, [x0, #CH_STATE]
    bl _world_insert
    add w20, w20, #1
    cmp w20, #8
    b.le 4b
    add w19, w19, #1
    cmp w19, #5
    b.le 3b
    mov w19, #-80
5:  mov w20, #-96
6:  mov w0, w19
    mov w1, #63
    mov w2, w20
    ADR x9, states
    ldr w3, [x9]
    bl _world_set_block
    add w20, w20, #1
    cmp w20, #144
    b.ne 6b
    add w19, w19, #1
    cmp w19, #96
    b.ne 5b

    ADR x9, spin
    ADR x10, _player_spin
    str x9, [x10]
    ADR x9, worn
    ADR x10, _player_glide_fn
    str x9, [x10]
    ADR x9, _player_use_fn
    str xzr, [x9]

    CSTR x0, "test/fixtures/glide.bin"
    add x1, sp, #16
    bl _rt_read_file
    cbnz x0, 7f
    CSTR x0, "SKIP glide.bin\n"
    bl _printf
    b 99f
7:  ldr w28, [x0]                   ; cases
    add x27, x0, #4
    mov w26, #0
    mov w25, #0                     ; ticks
10: cmp w26, w28
    b.eq 90f
    ADR x19, pl
    ldp d0, d1, [x27]
    ldr d2, [x27, #16]
    mov x0, x19
    CKCALL _player_init
    SENSE_INIT
    ldr w9, [x27, #24]
    str w9, [x19, #PL_YAW]
    ldp w21, w22, [x27, #32]        ; blocks, ticks
    add x20, x27, #40
    stp x20, x21, [sp]
    mov x0, x20
    mov w1, w21
    mov w2, #1
    bl put
    add x24, x20, w21, uxtw #4
    ADR x9, wear
    stp xzr, xzr, [x9]
    ADR x9, spin
    str wzr, [x9]
    mov w23, #0
    mov w27, #0                     ; whether this case failed already
20: cmp w23, w22
    b.eq 30f
    ldr w9, [x24]
    ubfx w10, w9, #12, #1
    ADR x11, no_glider
    str w10, [x11]
    ubfx w10, w9, #14, #1           ; Slow Falling
    ADR x11, _player_fx
    str w10, [x11, #24]
    tbz w9, #13, 22f                ; a Riptide spin begins
    ADR x11, spin
    mov w10, #20
    str w10, [x11]
    fmov d2, #1.0
    ldp d0, d1, [x19, #PL_VEL+8]
    fadd d0, d0, d2
    fadd d1, d1, d2
    stp d0, d1, [x19, #PL_VEL+8]
22: and w9, w9, #255
    str w9, [x19, #PL_INPUT]
    ldr w9, [x24, #8]
    str w9, [x19, #PL_PITCH]
    ldr w9, [x24, #12]
    str w9, [x19, #PL_YAW]
    SENSE_BEFORE
    mov x0, x19
    CKCALL _player_tick
    SENSE_AFTER
    ADR x9, spin                    ; as itemuse.s counts, right after the tick
    ldr w10, [x9]
    subs w10, w10, #1
    csel w10, w10, wzr, gt
    ldr w11, [x19, #PL_FLAGS]
    tst w11, #PF_HCOLLIDE
    csel w10, w10, wzr, eq
    str w10, [x9]
    ldp x9, x10, [x24, #24]
    ldr x11, [x24, #40]
    ldp x12, x13, [x19, #PL_POS]
    ldr x14, [x19, #PL_POS+16]
    cmp x9, x12
    ccmp x10, x13, #0, eq
    ccmp x11, x14, #0, eq
    ldp x9, x10, [x24, #48]
    ldr x11, [x24, #64]
    ldp x12, x13, [x19, #PL_VEL]
    ldr x14, [x19, #PL_VEL+16]
    ccmp x9, x12, #0, eq
    ccmp x10, x13, #0, eq
    ccmp x11, x14, #0, eq
    cset w20, eq
    ldr w9, [x24, #4]
    and w9, w9, #~8
    bl state
    cmp w9, w10
    csel w20, w20, wzr, eq
    ldr d0, [x24, #72]              ; the fall is an f32 here and an f64 there
    ldr s1, [x19, #PL_FALL]
    fcvt d1, s1
    fabd d0, d0, d1
    MOV32 w9, 0x3727c5ac            ; 1e-5
    fmov s1, w9
    fcvt d1, s1
    fcmp d0, d1
    csel w20, w20, wzr, ls
    ldp w9, w10, [x24, #16]         ; ticks of gliding, times worn, damage
    ldrh w11, [x19, #T_TICKS]
    ADR x12, wear
    ldr w13, [x12]
    cmp w9, w11
    ccmp w10, w13, #0, eq
    ldr x9, [x24, #80]
    ldr x13, [x12, #8]
    ccmp x9, x13, #0, eq
    csel w20, w20, wzr, eq
    cbnz w27, 21f
    cbnz w20, 21f
    mov w27, #1
    mov w9, #1000
    madd w21, w26, w9, w23
    sub sp, sp, #64
    ldp d0, d1, [x24, #24]
    ldr d2, [x24, #40]
    ldp d3, d4, [x19, #PL_POS]
    ldr d5, [x19, #PL_POS+16]
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d4, d5, [sp, #32]
    CSTR x0, "  want %.17g %.17g %.17g\n  have %.17g %.17g %.17g\n"
    bl _printf
    ldp d0, d1, [x24, #56]
    ldp d2, d3, [x19, #PL_VEL+8]
    ldr s4, [x19, #PL_FALL]
    fcvt d4, s4
    ldr d5, [x24, #72]
    stp d0, d1, [sp]
    stp d2, d3, [sp, #16]
    stp d5, d4, [sp, #32]
    CSTR x0, "  speed y z want %.17g %.17g have %.17g %.17g, fall %.9g %.9g\n"
    bl _printf
    ldr w9, [x24, #4]
    bl state
    ldr w11, [x24]
    stp x9, x10, [sp]
    str x11, [sp, #16]
    CSTR x0, "  state want %#llx have %#llx, keys %#llx\n"
    bl _printf
    add sp, sp, #64
    mov x0, #0
    CHECK "case * 1000 + tick", x21
21: add x24, x24, #88
    add w23, w23, #1
    add w25, w25, #1
    b 20b
30: cmp w27, #0
    cset x0, eq
    CHECK "case", x26
    ldp x0, x1, [sp]                ; take this case's blocks away; the next one starts after the ticks
    mov w2, #0
    bl put
    mov x27, x24
    add w26, w26, #1
    b 10b
90: cmp w25, #1000
    cset x0, gt
    CHECK "fixture not empty", x25
    str x25, [sp]
    str x26, [sp, #8]
    CSTR x0, "  glide.bin               %d ticks in %d cases\n"
    bl _printf
    bl glider
    bl moves
    SENSE_END
99: CSTR x0, "player gliding"
    bl _t_done
    LEAVE
