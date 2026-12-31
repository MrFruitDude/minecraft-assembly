; What the needles of compass and clock know of the world: _gui_world of gui.s, filled by overlay.s once a tick, and the
; places play.s and vitals.s keep for it.
.ifndef NEEDLE_INC
.set NEEDLE_INC, 1
.set NE_PL, 0               ; const PL* the player whose needles they are, 0 no world: they rest
.set NE_LVL, 8              ; const LVL*
.set NE_SUN, 16             ; fn(const LVL*) -> s0 degrees of the sun
.set NE_CUR, 24             ; u32 dimkey of the dimension the player is in
.set NE_SPAWN, 28           ; u32 dimkey of the world spawn, 0 none, then i32[3] its block
.set NE_DEATH, 44           ; u32, i32[3] the same of the last death
.set NE_OWNER, 64           ; const OW* 0, or who has the item instead of the player: set by who draws, for one item
.set NE_SIZE, 72
.set OW_POS, 0              ; f64[3]
.set OW_YAW, 24             ; f32 degrees
.set OW_SIZE, 32

; _vit_lastdeath: {i32 LVL_DIM + 1 or 0, i32[3] block} in our own world, player data "LastDeathLocation"
; _play_dims: {u32 current, u32 spawn, u32 death, i32[3] block of the death} as a server says it
.comm _vit_lastdeath, 16, 2
.comm _play_dims, 24, 2
.comm _gui_world, NE_SIZE, 3        ; a common everywhere: tests without gui.s link too

; dimkey(x0 a dimension's name, x1 its length) -> w0 a number for it, never 0: FNV-1a, "minecraft:" goes before a name
; without a colon. Leaf, x9-x13
.macro DIMKEY_FN
.p2align 2
dimkey:
    MOV32 w9, 0x811c9dc5
    MOV32 w13, 0x01000193
    mov x10, #0
1:  cmp x10, x1
    b.hs 2f
    ldrb w11, [x0, x10]
    add x10, x10, #1
    cmp w11, #':'
    b.ne 1b
    b 4f
2:  adr x10, 9f
3:  ldrb w11, [x10], #1
    cbz w11, 4f
    eor w9, w9, w11
    mul w9, w9, w13
    b 3b
4:  mov x10, #0
5:  cmp x10, x1
    b.hs 6f
    ldrb w11, [x0, x10]
    add x10, x10, #1
    eor w9, w9, w11
    mul w9, w9, w13
    b 5b
6:  orr w0, w9, #1
    ret
9:  .asciz "minecraft:"
    .p2align 2
.endm
.endif
