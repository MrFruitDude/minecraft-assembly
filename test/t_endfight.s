; Tests of src/endfight.s with the real dragon.s, entity.s, endportal.s and nbt.s on test/stub_level.s:
;   R=-Wa,-defsym; ASFLAGS="$R,DRG_TEST=1 $R,REAL_ENTITY=1 $R,REAL_AI=1 $R,REAL_VITALS=1 $R,REAL_EXPLODE=1 $R,REAL_ITEM=1 $R,REAL_PROJ=1" \
;   tools/t.sh endfight dragon endfight endportal entity ../test/stub_piston aicore path projectile explode vitals combat item \
;     player ray blocks rng nbt json pack jmath ../test/stub_level ../test/stub_hostile
; Skips without build/pack/26.4.1.pack, which is made from the player's own install.
; Expected values: gateway orders and places from a separate java.util.Random and libm in Python; tick counts by hand from
; tick_respawn in Horizon's game/mobs/dragon.rs; the rest is worked out next to the check.
.include "test.inc"
.include "parity.inc"
.set DRG_DEFS_ONLY, 1
.include "../dragon.s"
.include "../../test/ge_rec.inc"
.set NW_SIZE, 32
.set NV_COUNT, 20
.set TAG_COMPOUND, 10

.data
.p2align 3
.globl _blk_fx, _bx, _boss_hurt_time
_blk_fx: .space 256
_bx:     .space 65536
_boss_hurt_time: .quad 0
Lbar:    .long 0, 0, 0, 0           ; shown, progress bits, calls with a name, removed
.p2align 3
Lct:     .quad 0                    ; CT_TEXT of its name, 0: it has none
Lbartxt: .long 0, 0                 ; the first 4 bytes of the last name
Lgshow:  .long 0, 0                 ; bars for somebody else, the last flags
Lggone:  .long 0, 0
Laway:   .long 0
.p2align 2
Lputs:   .long 0, 0                 ; files put, and whether to refuse them
.p2align 4
Lpl:     .space PL_SIZE
.p2align 4
Lvt:     .space VT_SIZE
Lids:    .space 64
.set I_DRAGON, 0
.set I_CRYSTAL, 4
.set I_STONE, 8
.set I_BED, 12
.set I_PORT, 16
.set I_GATE, 20
.set I_EGG, 24
.set I_OBS, 28
.set I_BARS, 32
.set I_ITEM, 36
.set I_FIRE, 40
Lsk:     .space SK_SIZE
.p2align 3
Lht:     .space 64
Lkinds:  .space 1024                ; a stack for Lcount_state
Ldoc:    .quad 0                    ; the file's bytes, inflated
Lroot:   .space NV_SIZE
Ldata:   .space NV_SIZE
Lnv:     .space NV_SIZE
.section __TEXT,__const
.p2align 3
Lorders:
    .quad 42
    .long 15, 16, 14, 13, 5, 11, 17, 18, 8, 2, 6, 7, 3, 1, 19, 4, 12, 0, 9, 10
    .quad 0
    .long 6, 1, 15, 17, 4, 18, 12, 11, 14, 7, 19, 3, 16, 9, 8, 10, 2, 13, 5, 0
    .quad -1
    .long 5, 11, 14, 17, 6, 4, 7, 15, 2, 16, 0, 18, 12, 19, 3, 10, 8, 9, 1, 13
    .quad 123456789012345
    .long 0, 6, 16, 2, 1, 4, 15, 10, 11, 3, 12, 18, 17, 8, 13, 19, 9, 5, 7, 14
Lplaces:                            ; of gateway 0..19
    .long 96, 75, 0, 91, 75, 29, 77, 75, 56, 56, 75, 77, 29, 75, 91
    .long -1, 75, 96, -30, 75, 91, -57, 75, 77, -78, 75, 56, -92, 75, 29
    .long -96, 75, -1, -92, 75, -30, -78, 75, -57, -57, 75, -78, -30, 75, -92
    .long 0, 75, -96, 29, 75, -92, 56, 75, -78, 77, 75, -57, 91, 75, -30
; four spikes, so far apart that the 21 cubed cleared around one leaves the others alone; the list repeats them
Lspikes:
.rept 2
    .long -20, -20, 3, 40, 1
    .long 20, -20, 2, 42, 0
    .long 20, 20, 3, 41, 1
    .long -20, 20, 2, 39, 0
.endr
    .long -20, -20, 3, 40, 1
    .long 20, -20, 2, 42, 0
Lnear:   .long 5, 30, 5             ; a gateway inside the stub level
Lone:    .long 10
.text

; ---------------------------------------------------------------- stand-ins
.macro COUNT sym, off=0
    ADR x16, \sym
    ldr w17, [x16, #\off]
    add w17, w17, #1
    str w17, [x16, #\off]
.endm
.macro WORDX w, sym
    ADR x16, \sym
    ldr \w, [x16]
.endm
FN _blk_set
    b _lvl_set
FN _lvl_chunk                       ; (LVL*, cx, cz): all are there, changed since the last save when Lchunk says so
    ADR x0, Lchunk
    ret
.zerofill __DATA,__bss,Lchunk,64,3      ; as far as CH_MODIFIED
FN _ew_here                         ; 0 when Laway says so: 1 = outside of -2..1, 2 = everywhere
    WORDX w9, Laway
    add w10, w1, #2
    add w11, w2, #2
    orr w10, w10, w11
    cmp w10, #4
    cset w10, hs
    cmp w9, #1
    csel w10, w10, w9, le
    cmp w9, #0
    ccmp w10, #0, #4, ne
    cset w0, eq
    ret
FN _f2_spikes
    ADR x1, Lspikes
    mov x2, #200
    b _memcpy
FN _fj_cos                         ; feat_misc.s has the exact ones
    b _cos
FN _fj_sin
    b _sin
FN _bx_upd
FN _bx_destroy
FN _pt_type
FN _pt_add_with
FN _pt_add
FN _xp_spawn
FN _entsave_untag
    ret
FN _ent_drop
FN _entsave_nbt
    mov x0, #0
    ret
FN _entsave_register_named
    mov w0, #1
    ret
FN _name_get                        ; entname.s: CT* or 0
    ADR x0, Lct
    ldr x9, [x0]
    cmp x9, #0
    csel x0, x0, xzr, ne
    ret
FN _ui_boss
    cbz x1, 1f
    ldr w10, [x1]
    ADR x9, Lbartxt
    str w10, [x9]
1:  ADR x9, Lbar
    mov w10, #1
    str w10, [x9]
    str s0, [x9, #4]
    ldr w10, [x9, #8]
    cmp x1, #0
    cinc w10, w10, ne
    str w10, [x9, #8]
    ret
FN _ui_boss_remove
    ADR x9, Lbar
    str wzr, [x9]
    COUNT Lbar, 12
    ret
FN _entsave_put_uuid                ; (NW*, key, u64[2]): int[4], high halves first
    stp x29, x30, [sp, #-32]!
    ldp x9, x10, [x2]
    ror x9, x9, #32
    ror x10, x10, #32
    stp x9, x10, [sp, #16]
    add x2, sp, #16
    mov w3, #4
    bl _nbtw_ints
    ldp x29, x30, [sp], #32
    ret
FN _entsave_get_uuid                ; (NV*, key, out) -> 1
    stp x29, x30, [sp, #-(32+NV_SIZE)]!
    str x2, [sp, #16]
    mov x2, x1
    mov x1, x0
    add x0, sp, #32
    bl _nbtr_get
    cbz w0, 9f
    ldr x9, [sp, #32]
    ldp x10, x11, [x9]
    rev x10, x10
    rev x11, x11
    ldr x9, [sp, #16]
    stp x10, x11, [x9]
    mov w0, #1
9:  ldp x29, x30, [sp], #(32+NV_SIZE)
    ret
FN _entsave_put_file                ; (LVL*, name, malloc'd bytes, n) -> 0/-1: at once, and -1 while Lputs says so
    ENTER
    mov x19, x2
    mov x20, x3
    ADR x9, _stub_level
    cmp x0, x9
    b.ne 8f
    mov x0, x1
    CSTR x1, "dimensions/minecraft/the_end/data/minecraft/ender_dragon_fight.dat"
    bl _strcmp
    cbnz w0, 8f
    ADR x9, Lputs
    ldp w10, w11, [x9]
    add w10, w10, #1
    str w10, [x9]
    cbnz w11, 8f
    adr x0, Lfile
    mov x1, x19
    mov x2, x20
    bl _rt_write_file
    cbnz w0, 8f
    mov x0, x19
    bl _free
    mov w0, #0
    b 9f
8:  mov w0, #-1
9:  LEAVE
FN _save_path                       ; (buf, cap, SP_*, file or 0)
    stp x29, x30, [sp, #-32]!
    sub sp, sp, #16
    CSTR x9, ""
    cmp x3, #0
    csel x9, x9, x3, eq
    str x9, [sp]
    CSTR x2, "build/t_dragon/ef/%s"
    bl _snprintf
    add sp, sp, #16
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- helpers
.macro EXPECT name, r, v
    mov w10, \r
    MOV32 w9, \v
    cmp w10, w9
    cset w0, eq
    CHECK "\name", x10
.endm
.macro ID off, fn, name
    CSTR x0, "minecraft:\name"
    bl \fn
    ADR x9, Lids
    str w0, [x9, #\off]
.endm
.macro WORD w, base, off
    ADR x16, \base
    ldr \w, [x16, #\off]
.endm
.macro CELLIS name, x, y, z, id
    mov w1, #\x
    mov w2, #\y
    mov w3, #\z
    ADR x0, _stub_level
    bl _lvl_get
    WORD w9, Lids, \id
    cmp w0, w9
    mov x10, x0
    cset w0, eq
    CHECK "\name", x10
.endm
Lfile:  .asciz "build/t_dragon/ef/ender_dragon_fight.dat"
.p2align 2
; Lreset(): nothing saved, an End with a floor of end stone at y 20, the player at 10, 30, 10
Lreset:
    ENTER
    CKCALL _drg_leave
    adr x0, Lfile
    bl _unlink
    ADR x0, _stub_level
    bl _ent_clear
    bl _stub_reset
    ADR x20, _stub_level
    mov w9, #2
    str w9, [x20, #LVL_DIM]
    str w9, [x20, #LVL_DIFFICULTY]
    mov w9, #42
    str x9, [x20, #LVL_SEED]
    add x0, x20, #LVL_RNG
    mov w1, #42
    bl _lr_seed
    mov w21, #-32
1:  mov w22, #-32
2:  mov x0, x20
    mov w1, w21
    mov w2, #20
    mov w3, w22
    WORD w4, Lids, I_STONE
    bl _lvl_set
    add w22, w22, #1
    cmp w22, #32
    b.lt 2b
    add w21, w21, #1
    cmp w21, #32
    b.lt 1b
    ADR x9, Lbar
    stp xzr, xzr, [x9]
    ADR x9, _ent_g
    ADR x10, Lpl
    str x10, [x9, #G_PLAYER]
    ADR x9, _ai_player
    mov w10, #(TIF_PRESENT | TIF_ALIVE | TIF_PLAYER)
    str w10, [x9, #PV_FLAGS]
    str x20, [x9, #PV_LEVEL]
    fmov d0, #10.0
    fmov d1, #30.0
    fmov d2, #11.0
    mov w10, #32
    scvtf d3, w10
    stp d0, d1, [x9, #PV_POS]
    str d0, [x9, #PV_POS+16]
    add x9, x9, #PV_BOX
    stp d0, d1, [x9]
    stp d0, d2, [x9, #16]
    stp d3, d2, [x9, #32]
    LEAVE
; Lread() -> w0 1: Ldata is what is in the file now
Lread:
    ENTER 16
    ADR x19, Ldoc
    ldr x0, [x19]
    cbz x0, 1f
    bl _rt_free
    str xzr, [x19]
1:  adr x0, Lfile
    mov x1, sp
    bl _rt_read_file
    cbz x0, 9f
    mov x20, x0
    ldr x1, [sp]
    add x2, sp, #8
    mov x3, #0x100000
    bl _nbt_inflate
    str x0, [x19]
    mov x0, x20
    bl _rt_free
    ADR x0, Lroot
    ldr x1, [x19]
    ldr x2, [sp, #8]
    bl _nbtr_root
    ADR x0, Ldata
    ADR x1, Lroot
    CSTR x2, "data"
    bl _nbtr_get
    cmp w0, #TAG_COMPOUND
    cset w0, eq
9:  LEAVE
; Lints(x0 key, x1 const i32 want[], w2 n) -> w0 1 when that array is in the file
Lints:
    ENTER
    mov x20, x1
    mov w21, w2
    mov x2, x0
    ADR x0, Lnv
    ADR x1, Ldata
    bl _nbtr_get
    ADR x9, Lnv
    ldr w10, [x9, #NV_COUNT]
    cmp w0, #11
    ccmp w10, w21, #0, eq
    mov w0, #0
    b.ne 9f
    ldr x9, [x9]
1:  cbz w21, 8f
    sub w21, w21, #1
    ldr w10, [x9], #4
    rev w10, w10
    ldr w11, [x20], #4
    cmp w10, w11
    b.eq 1b
    b 9f
8:  mov w0, #1
9:  LEAVE
; Lint(x0 key) -> w0 the number there, -1 when there is none
Lint:
    stp x29, x30, [sp, #-16]!
    mov x2, x0
    ADR x0, Lnv
    ADR x1, Ldata
    bl _nbtr_get
    mov w9, w0
    mov w0, #-1
    cbz w9, 1f
    ADR x0, Lnv
    bl _nbtr_int
1:  ldp x29, x30, [sp], #16
    ret
.macro INFILE key, v
    CSTR x0, "\key"
    bl Lint
    EXPECT "in the file: \key", w0, \v
.endm
; Lwrite(x0 const i32 gateway[1], x1 const i32 pending[3]): a file of a world that was won
Lwrite:
    ENTER NW_SIZE + 16
    mov x19, x0
    mov x20, x1
    mov x0, sp
    bl _nbtw_init
    mov x0, sp
    CSTR x1, ""
    bl _nbtw_begin
    mov x0, sp
    CSTR x1, "data"
    bl _nbtw_begin
.irp k, 0, 1, 2
    mov x0, sp
.if \k == 0
    CSTR x1, "needs_state_scanning"
.elseif \k == 1
    CSTR x1, "dragon_killed"
.else
    CSTR x1, "previously_killed"
.endif
    mov w2, #(\k > 0)
    bl _nbtw_byte
.endr
    mov x0, sp
    CSTR x1, "gateways"
    mov x2, x19
    mov w3, #1
    bl _nbtw_ints
    mov x0, sp
    CSTR x1, "horizon_pending_gateways"
    mov x2, x20
    mov w3, #3
    bl _nbtw_ints
    mov x0, sp
    bl _nbtw_end
    mov x0, sp
    bl _nbtw_end
    ldp x0, x1, [sp]
    add x2, sp, #NW_SIZE
    mov w3, #1
    mov x4, #0
    bl _nbt_deflate
    mov x21, x0
    adr x0, Lfile
    mov x1, x21
    ldr x2, [sp, #NW_SIZE]
    bl _rt_write_file
    mov x0, x21
    bl _rt_free
    mov x0, sp
    bl _nbtw_free
    LEAVE
; Lcells(w0 state offset in Lids, x1 const i32 box[6]) -> w0 how many cells hold it
Lcells:
    ENTER
    ADR x9, Lids
    ldr w19, [x9, w0, uxtw]
    ldp w20, w21, [x1]
    ldp w22, w23, [x1, #8]
    ldp w24, w25, [x1, #16]
    mov w28, #0
1:  mov w26, w21
2:  mov w27, w22
3:  ADR x0, _stub_level
    mov w1, w20
    mov w2, w26
    mov w3, w27
    bl _lvl_get
    cmp w0, w19
    cinc w28, w28, eq
    add w27, w27, #1
    cmp w27, w25
    b.le 3b
    add w26, w26, #1
    cmp w26, w24
    b.le 2b
    add w20, w20, #1
    cmp w20, w23
    b.le 1b
    mov w0, w28
    LEAVE
.macro CELLS name, id, x0, y0, z0, x1, y1, z1, n
    adr x1, 7790f
    b 7791f
    .p2align 2
7790: .long \x0, \y0, \z0, \x1, \y1, \z1
7791:
    mov w0, #\id
    bl Lcells
    EXPECT "\name", w0, \n
.endm
; Lcrystals(w1 1 = count only those with a beam, 2 = the invulnerable, 0 all) -> w0, x1 the last one. Ldragons() -> w0, x1
Lcrystals:
    WORD w2, Lids, I_CRYSTAL
    b 1f
Ldragons:
    mov w1, #0
    WORD w2, Lids, I_DRAGON
1:  stp x29, x30, [sp, #-48]!
    stp w1, w2, [sp, #16]
    stp xzr, xzr, [sp, #32]
    ADR x0, _stub_level
    adr x1, 2f
    add x2, sp, #16
    bl _ent_each
    ldr w0, [sp, #32]
    ldr x1, [sp, #40]
    ldp x29, x30, [sp], #48
    ret
2:  ldr w9, [x0, #EN_TYPE]
    ldp w10, w11, [x1]
    cmp w9, w11
    b.ne 9f
    ldr w9, [x0, #EN_FLAGS]
    tst w9, #EF2_REMOVED
    b.ne 9f
    cmp w10, #1
    b.lo 4f
    b.hi 3f
    ldr w9, [x0, #C_BEAM]
    cbz w9, 9f
    b 4f
3:  ldr w9, [x0, #E_PF]
    tst w9, #PF_INVULN
    b.eq 9f
4:  ldr w9, [x1, #16]
    add w9, w9, #1
    str w9, [x1, #16]
    str x0, [x1, #24]
9:  ret
; Luse(w0 x, w1 y, w2 z) -> w0: the crystal in the hand on top of that block
Luse:
    stp x29, x30, [sp, #-16]!
    ADR x9, Lht
    stp w0, w1, [x9, #HT_X]
    str w2, [x9, #HT_Z]
    mov w10, #FACE_UP
    str w10, [x9, #HT_FACE]
    ADR x0, _stub_level
    ADR x1, Lsk
    mov x2, x9
    CKCALL _ef_use
    ldp x29, x30, [sp], #16
    ret
.macro USE x, y, z
    mov w0, #\x
    mov w1, #\y
    mov w2, #\z
    bl Luse
.endm
; Lticks(w0 n)
Lticks:
    stp x29, x30, [sp, #-32]!
    str x19, [sp, #16]
    mov w19, w0
1:  ADR x0, _stub_level
    CKCALL _ef_tick
    subs w19, w19, #1
    b.ne 1b
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- the tests
; the order of the gateways for four seeds, through the file
Lt_orders:
    ENTER
    ADR x19, Lorders
    mov w20, #4
1:  bl Lreset
    ADR x0, _stub_level
    ldr x9, [x19], #8
    str x9, [x0, #LVL_SEED]
    CKCALL _drg_enter
    ADR x0, _stub_level
    CKCALL _drg_save
    EXPECT "saved", w0, 0
    bl Lread
    EXPECT "a file with data", w0, 1
    CSTR x0, "gateways"
    mov x1, x19
    mov w2, #20
    bl Lints
    CHECK "the order of the gateways", x0
    add x19, x19, #80
    subs w20, w20, #1
    b.ne 1b
    INFILE needs_state_scanning, 1
    INFILE dragon_killed, 0
    INFILE dragon_uuid, -1
    LEAVE

; what a call of _drg_save does: w0 = its result, w1 = how often it put a file
.macro SAVES name, result, puts
    ADR x9, Lputs
    str wzr, [x9]
    CKCALL _drg_save
    EXPECT "\name: the result", w0, \result
    WORD w0, Lputs, 0
    EXPECT "\name: files", w0, \puts
.endm
Lt_saving:
    ENTER
    bl Lreset
    ADR x0, _stub_level
    SAVES "no fight yet", 0, 0
    ADR x0, _stub_level
    CKCALL _drg_enter
    mov w0, #1
    bl Lticks
    mov x0, #0
    SAVES "no level", 0, 0
    mov x0, #0xffffffff                 ; what a function before it gave back
    SAVES "not a level", 0, 0
    ADR x0, _stub_level
    str wzr, [x0, #LVL_DIM]
    SAVES "it is the overworld", 0, 0
    ADR x0, _stub_level
    mov w9, #2
    str w9, [x0, #LVL_DIM]
    ADR x9, Lputs
    str w9, [x9, #4]
    SAVES "refused", 0xffffffff, 1
    bl Lread
    EXPECT "no file", w0, 0
    ADR x9, Lputs
    str wzr, [x9, #4]
    ADR x0, _stub_level
    SAVES "again", 0, 1
    bl Lread
    EXPECT "the file", w0, 1
    ADR x0, _stub_level
    SAVES "nothing new", 0, 0
    ADR x0, _stub_level                 ; a win is only marked: the file waits for the next batch
    CKCALL _ef_killed
    bl Lread
    INFILE dragon_killed, 0
    ADR x9, Lputs
    str wzr, [x9]
    CKCALL _drg_leave
    CKCALL _drg_leave
    WORD w0, Lputs, 0
    EXPECT "leaving saves nothing", w0, 0
    bl Lread
    INFILE dragon_killed, 0
    ADR x0, _stub_level
    SAVES "it is forgotten", 0, 0
    LEAVE

; Lwipe(): no block of the portal or on it, as when the game was killed before its chunk was saved
Lwipe:
    ENTER
    mov w19, #-4
1:  mov w20, #-4
2:  mov w21, #0
3:  ADR x0, _stub_level
    mov w1, w19
    mov w2, w21
    mov w3, w20
    mov w4, #0
    mov w5, #0
    bl _lvl_set
    add w21, w21, #1
    cmp w21, #61
    b.lo 3b
    add w20, w20, #1
    cmp w20, #4
    b.le 2b
    add w19, w19, #1
    cmp w19, #4
    b.le 1b
    LEAVE
.macro CHANGED n                        ; whether the chunks have changes that are not on disk
    ADR x9, Lchunk
    mov w10, #\n
    str w10, [x9, #CH_MODIFIED]
.endm
; killed between the save of the fight and that of the blocks, in either order
Lt_unsaved:
    ENTER
    CHANGED 1
    bl Lwon                             ; the file has the win, the blocks are lost
    CKCALL _drg_leave
    bl Lwipe
    CELLS "all is lost", I_PORT, -4, 0, -4, 4, 60, 4, 0
    mov w0, #1
    bl Lticks
    CELLS "the portal is open again", I_PORT, -4, 0, -4, 4, 60, 4, 20
    CELLS "with its egg", I_EGG, -4, 0, -4, 4, 60, 4, 1
    mov w0, #5
    bl Lticks
    CELLS "and no other", I_EGG, -4, 0, -4, 4, 60, 4, 1
    CHANGED 0                           ; the blocks are on disk: what somebody breaks from now on stays broken
    mov w0, #1
    bl Lticks
    ADR x0, _stub_level
    CKCALL _drg_save
    EXPECT "the file goes along", w0, 0
    CKCALL _drg_leave
    bl Lwipe
    mov w0, #2
    bl Lticks
    CELLS "a broken portal stays broken", I_PORT, -4, 0, -4, 4, 60, 4, 0
    CELLS "nor is there a second egg", I_EGG, -4, 0, -4, 4, 60, 4, 0
    ; the blocks have the win, the file does not: the dragon dies again
    bl Lreset
    ADR x0, _stub_level
    CKCALL _drg_enter
    mov w0, #1
    bl Lticks
    ADR x0, _stub_level
    CKCALL _drg_save
    ADR x0, _stub_level
    CKCALL _ef_killed
    CKCALL _drg_leave
    ADR x0, _stub_level
    CKCALL _drg_enter
    CELLS "one lies there", I_EGG, -4, 0, -4, 4, 60, 4, 1
    ADR x0, _stub_level
    CKCALL _ef_killed
    CELLS "and stays the only one", I_EGG, -4, 0, -4, 4, 60, 4, 1
    CELLS "on an open portal", I_PORT, -4, 0, -4, 4, 60, 4, 20
    LEAVE

; twenty wins: every gateway in its place, all too far away for the stub level; one egg
Lt_wins:
    ENTER 256
    bl Lreset
    ADR x0, _stub_level
    CKCALL _drg_enter
    mov w19, #0
1:  ADR x0, _stub_level
    CKCALL _ef_killed
    cbnz w19, 2f
    ; the portal: its lowest layer stands in the ground; y is that of the highest bedrock ring
    CELLS "a lit portal", I_PORT, -4, 0, -4, 4, 60, 4, 20
    CELLS "one egg", I_EGG, -4, 0, -4, 4, 60, 4, 1
2:  add w19, w19, #1
    cmp w19, #20
    b.lo 1b
    CELLS "still one egg", I_EGG, -4, 0, -4, 4, 60, 4, 1
    ADR x9, Lorders+8                   ; taken from the end
    ADR x10, Lplaces
    mov x11, sp
    mov w12, #20
3:  sub w12, w12, #1
    ldr w13, [x9, w12, uxtw #2]
    mov w14, #12
    umaddl x13, w13, w14, x10
    ldr x14, [x13]
    str x14, [x11], #8
    ldr w14, [x13, #8]
    str w14, [x11], #4
    cbnz w12, 3b
    ADR x0, _stub_level
    CKCALL _drg_save
    bl Lread
    CSTR x0, "horizon_pending_gateways"
    mov x1, sp
    mov w2, #60
    bl Lints
    CHECK "where the twenty gateways are", x0
    CSTR x0, "gateways"
    mov x1, sp
    mov w2, #0
    bl Lints
    CHECK "none is left", x0
    INFILE dragon_killed, 1
    INFILE previously_killed, 1
    LEAVE

; a gateway that waited is built once its chunks are there
Lt_gateway:
    ENTER
    bl Lreset
    ADR x0, Lone
    ADR x1, Lnear
    bl Lwrite
    ADR x0, _stub_level
    CKCALL _drg_enter
    mov w0, #1
    bl Lticks
    CELLIS "the gateway", 5, 30, 5, I_GATE
    CELLIS "above it", 5, 31, 5, I_BED
    CELLIS "the top", 5, 32, 5, I_BED
    CELLIS "an arm", 4, 29, 5, I_BED
    CELLS "twelve of bedrock", I_BED, 4, 28, 4, 6, 32, 6, 12
    CELLS "one gateway", I_GATE, 4, 28, 4, 6, 32, 6, 1
    ADR x0, _stub_level
    CKCALL _drg_save
    bl Lread
    CSTR x0, "horizon_pending_gateways"
    bl Lint
    EXPECT "nothing waits", w0, -1
    CSTR x0, "gateways"
    ADR x1, Lone
    mov w2, #1
    bl Lints
    CHECK "the last gateway stays", x0
    bl Ldragons
    EXPECT "no dragon in a world that was won", w0, 0
    LEAVE

; Lwon() -> w0 y of the portal's origin: a won world with its portal
Lwon:
    ENTER
    bl Lreset
    mov w0, #1                          ; it comes, and is gone
    bl Lticks
    bl Ldragons
    mov x0, x1
    bl _ent_remove
    ADR x0, _stub_level
    CKCALL _ef_killed
    ADR x0, _stub_level
    CKCALL _drg_save
    bl Lread
    ADR x0, Lnv
    ADR x1, Ldata
    CSTR x2, "exit_portal_location"
    bl _nbtr_get
    ADR x9, Lnv
    ldr x9, [x9]
    ldr w0, [x9, #4]
    rev w0, w0
    LEAVE

; Lfour(w0 y): crystals on the four sides
Lfour:
    ENTER
    mov w19, w0
    adr x20, 7f
    mov w21, #4
1:  ldp w0, w2, [x20], #8
    mov w1, w19
    GEZERO
    bl Luse
    EXPECT "a crystal on the rim", w0, 1
    GECOUNT "which is heard", GE_entity_place, 1
    subs w21, w21, #1
    b.ne 1b
    LEAVE
    .p2align 2
7:  .long 0, -3, 0, 3, -3, 0, 3, 0

Lt_summon:
    ENTER
    bl Lwon
    mov w19, w0
    ; what is refused
    ADR x0, _stub_level
    ADR x1, Lsk
    mov x2, #0
    CKCALL _ef_use
    EXPECT "in the air: not mine", w0, 0
    mov w0, #15
    mov w1, #20
    mov w2, #15
    bl Luse
    EXPECT "end stone is no ground for it", w0, 3
    ADR x9, _ai_player                  ; the player in the way
    add x9, x9, #PV_BOX
    movi d0, #0
    fmov d1, #1.0
    scvtf d2, w19
    fadd d2, d2, d1
    mov w10, #3
    scvtf d3, w10
    fsub d4, d3, d1
    fadd d5, d2, d1
    stp d4, d2, [x9]
    stp d0, d3, [x9, #16]               ; x to 3 exactly: it only touches the cell at 3
    stp d5, d1, [x9, #32]
    mov w0, #3
    mov w1, w19
    mov w2, #0
    bl Luse
    EXPECT "beside the player", w0, 1
    bl Lcrystals0
    mov x0, x1
    bl _ent_remove
    ADR x9, _ai_player
    fmov d3, #3.5
    str d3, [x9, #(PV_BOX+24)]
    mov w0, #3
    mov w1, w19
    mov w2, #0
    bl Luse
    EXPECT "the player stands there", w0, 3
    ADR x9, _ai_player
    fmov d3, #10.0
    fmov d4, #11.0
    str d3, [x9, #PV_BOX]
    str d4, [x9, #(PV_BOX+24)]
    str d3, [x9, #(PV_BOX+16)]
    str d4, [x9, #(PV_BOX+40)]
    ; the summoning
    mov w0, w19
    bl Lfour
    mov w0, #0
    mov w1, w19
    mov w2, #3
    bl Luse
    EXPECT "a crystal stands there", w0, 3
    CELLS "the portal is out", I_PORT, -4, 0, -4, 4, 60, 4, 0
    mov w1, #0
    bl Lcrystals
    EXPECT "four of them", w0, 4
    ADR x9, _stub_calls
    str wzr, [x9, #4]
    ; start 1 tick; preparing 0..100, growls at 0, 50, 51, 52 and 95..99
    mov w0, #102
    bl Lticks
    WORD w0, _stub_calls, 4
    EXPECT "nine growls", w0, 9
    mov w1, #1
    bl Lcrystals
    mov x22, x1
    EXPECT "all four with a beam", w0, 4
    ldr w9, [x22, #C_TARGET+4]
    EXPECT "to y 128", w9, 128
    ; the spikes: a beam at 0, rebuilt at 39
    mov w0, #39
    bl Lticks
    mov w1, #1
    bl Lcrystals
    ldr w20, [x1, #C_TARGET]
    ldr w21, [x1, #C_TARGET+4]
    EXPECT "the beam goes to the first spike", w20, -20
    EXPECT "above its top", w21, 41
    CELLS "no spike yet", I_OBS, -31, 0, -31, -9, 60, -9, 0
    mov w0, #1
    bl Lticks
    CELLIS "obsidian", -20, 39, -20, I_OBS
    CELLIS "bedrock on top", -20, 40, -20, I_BED
    CELLIS "fire on that", -20, 41, -20, I_FIRE
    ; by hand: 3 squared + 1 = 10 takes 37 cells of a 7 by 7 layer, y 0..39
    CELLS "the first spike", I_OBS, -31, 0, -31, -9, 60, -9, 1480
    CELLIS "a corner of the cage", -22, 40, -22, I_BARS
    mov w1, #2
    bl Lcrystals
    EXPECT "its crystal is safe", w0, 1
    ; the world is left and opened again in between
    mov w0, #150
    bl Lticks
    ADR x0, _stub_level
    CKCALL _drg_save
    mov w0, #10
    bl Lticks
    ADR x0, _stub_level                 ; the last batch
    CKCALL _drg_save
    CKCALL _drg_leave
    bl Lread
    INFILE respawn_time, 200
    ADR x0, _stub_level
    CKCALL _drg_enter
    ADR x9, Laway                       ; the blocks come before the entities: nothing breaks off
    mov w10, #2
    str w10, [x9]
    mov w0, #40
    bl Lticks
    ADR x9, Laway                       ; and the spikes wait for the farther chunks
    mov w10, #1
    str w10, [x9]
    mov w0, #40
    bl Lticks
    ADR x9, Laway
    str wzr, [x9]
    mov w0, #201                        ; pillars 0..400
    bl Lticks
    mov w1, #2
    bl Lcrystals
    EXPECT "four spikes with a crystal", w0, 4
    ADR x9, _stub_calls
    str wzr, [x9, #4]
    mov w0, #100
    bl Lticks
    WORD w0, _stub_calls, 4
    EXPECT "24 growls: 1..4 and 80..99", w0, 24
    bl Ldragons
    EXPECT "not yet", w0, 0
    WORD w0, Lbar, 0
    EXPECT "no bar", w0, 0
    mov w0, #1                          ; 1 + 101 + 401 + 101 = 604
    bl Lticks
    bl Ldragons
    mov x22, x1
    EXPECT "the dragon after 604 ticks", w0, 1
    mov w1, #0
    bl Lcrystals
    EXPECT "the four are gone", w0, 4
    mov w1, #1
    bl Lcrystals
    EXPECT "no beams", w0, 0
    mov w1, #2
    bl Lcrystals
    EXPECT "and nothing guards them", w0, 0
    ; its bar
    WORD w0, Lbar, 0
    EXPECT "its bar", w0, 1
    WORD w0, Lbar, 4
    EXPECT "full", w0, 0x3f800000
    bl _ef_flags
    EXPECT "music and fog", w0, 6
    mov w9, #0x42480000                 ; 50 of 200
    str w9, [x22, #EN_HEALTH]
    mov w0, #1
    bl Lticks
    WORD w0, Lbar, 4
    EXPECT "a quarter", w0, 0x3e800000
    ; a name with a color, and the bar keeps it when the dragon has none any more
    ADR x9, Lct
    CSTR x10, "\302\247cRed"
    str x10, [x9]
    mov w0, #20
    bl Lticks
    WORD w0, Lbartxt, 0
    EXPECT "its name with its color", w0, 0x5263a7c2
    ADR x9, Lct
    str xzr, [x9]
    mov w0, #20
    bl Lticks
    WORD w0, Lbartxt, 0
    EXPECT "the last name stays", w0, 0x5263a7c2
    ; whose it is, and how many crystals
    mov w0, #100
    bl Lticks
    mov x0, x22
    CKCALL _ef_own
    EXPECT "four crystals for it", w0, 4
    mov x0, x22
    CKCALL _ef_first
    EXPECT "not the first dragon", w0, 0
    ldr x9, [x22, #EN_UUID]
    add x9, x9, #1
    str x9, [x22, #EN_UUID]
    mov x0, x22
    CKCALL _ef_own
    EXPECT "another one is not its", w0, -1
    ldr x9, [x22, #EN_UUID]
    sub x9, x9, #1
    str x9, [x22, #EN_UUID]
    ; the host goes far away: the fight waits. A crystal that disappears is not noticed
    ADR x9, _ai_player
    ldr x25, [x9, #PV_POS]
    bl Lcrystals0
    mov x0, x1
    bl _ent_remove
    MOV64 x0, 0x40c3880000000000
    bl Lat
    mov w0, #20
    bl Lticks
    WORD w0, Lbar, 0
    EXPECT "no bar far away", w0, 0
    mov w0, #200
    bl Lticks
    mov x0, x22
    CKCALL _ef_own
    EXPECT "nobody counts", w0, 4
    ; but it goes on for somebody else who is near, with a bar of their own
    mov x23, #0
    mov w24, #0
    mov w26, #130
71: bl Lguest
    subs w26, w26, #1
    b.ne 71b
    WORD w0, Lgshow, 4
    EXPECT "their bar: music and fog", w0, 6
    WORD w0, Lggone, 0
    EXPECT "it stays", w0, 0
    WORD w0, Lbar, 0
    EXPECT "none here", w0, 0
    mov x0, x22
    CKCALL _ef_own
    EXPECT "the fight goes on", w0, 3
    mov x0, x25
    bl Lat
    mov w0, #1
    bl Lticks
    WORD w0, Lbar, 0
    EXPECT "the host is back", w0, 1
    ADR x9, Lbar
    str wzr, [x9, #12]
    ADR x0, _stub_level
    CKCALL _ef_killed
    mov w0, #1
    bl Lticks
    WORD w0, Lbar, 0
    EXPECT "the bar goes", w0, 0
    WORD w0, Lbar, 12
    EXPECT "once", w0, 1
    LEAVE
Lg_show:                            ; what serve.s would send
    COUNT Lgshow
    str w4, [x16, #4]
    ret
Lg_gone:
    COUNT Lggone
    ret
; Lat(x0 bits of the player's x)
Lat:
    ADR x9, _ai_player
    str x0, [x9, #PV_POS]
    ret
; Lguest(): one tick with the host 10000 blocks away and somebody else, whose bar is in x23, x24, near the fight
Lguest:
    stp x29, x30, [sp, #-16]!
    MOV64 x0, 0x40c3880000000000
    bl Lat
    mov w0, #1
    bl Lticks
    MOV64 x0, 0x4024000000000000        ; 10
    bl Lat
    ADR x9, _ef_shown                   ; their seat: the first 12 bytes
    ldr x10, [x9]
    ldr w11, [x9, #8]
    str x23, [x9]
    str w24, [x9, #8]
    mov x23, x10
    mov w24, w11
    ADR x9, _boss_bar_fn
    ADR x10, Lg_show
    ADR x11, Lg_gone
    stp x10, x11, [x9]
    ADR x0, _stub_level
    CKCALL _ef_bars
    ADR x9, _boss_bar_fn
    stp xzr, xzr, [x9]
    ADR x9, _ef_shown
    ldr x10, [x9]
    ldr w11, [x9, #8]
    str x23, [x9]
    str w24, [x9, #8]
    mov x23, x10
    mov w24, w11
    ldp x29, x30, [sp], #16
    ret
Lcrystals0:
    mov w1, #0
    b Lcrystals

; a world that was won before the file was kept: its open portal says so
Lt_old:
    ENTER
    bl Lwon
    CKCALL _drg_leave
    adr x0, Lfile
    bl _unlink
    mov w0, #30
    bl Lticks
    ADR x0, _stub_level
    CKCALL _drg_save
    bl Lread
    INFILE dragon_killed, 1
    INFILE previously_killed, 1
    INFILE needs_state_scanning, 0
    bl Ldragons
    EXPECT "no dragon in an old won world", w0, 0
    CELLS "and its one egg", I_EGG, -4, 0, -4, 4, 60, 4, 1
    LEAVE

; one of the four breaks: nothing comes, the portal is open again
Lt_abort:
    ENTER
    bl Lwon
    bl Lfour
    mov w0, #30
    bl Lticks
    ADR x0, _stub_level
    mov w1, #1
    mov w2, #1
    mov w3, #1
    mov x4, sp
    CKCALL _ef_crystal_gone
    CELLS "the portal is lit again", I_PORT, -4, 0, -4, 4, 60, 4, 20
    ADR x0, _stub_level
    CKCALL _drg_save
    bl Lread
    CSTR x0, "respawn_stage"
    bl Lint
    EXPECT "no stage", w0, -1
    CSTR x0, "respawn_crystals"
    bl Lint
    EXPECT "no crystals", w0, -1
    mov w0, #30
    bl Lticks
    bl Ldragons
    EXPECT "no dragon", w0, 0
    LEAVE

; a new End: a dragon over the middle, the same one after it was away; none in another dimension
Lt_first:
    ENTER
    bl Lreset
    mov w0, #1
    bl Lticks
    bl Ldragons
    mov x19, x1
    EXPECT "a new world has one", w0, 1
    ldr d0, [x19, #EN_POS+8]
    fcvtzs w0, d0
    EXPECT "at y 128", w0, 128
    mov x0, x19
    CKCALL _ef_first
    EXPECT "the first dragon", w0, 1
    CELLS "the podium without a portal", I_PORT, -4, 0, -4, 4, 60, 4, 0
    mov w0, #200
    bl Lticks
    bl Ldragons
    EXPECT "still one", w0, 1
    mov x0, x19                         ; lost: another one after 1200 ticks
    bl _ent_remove
    ADR x9, Laway                       ; but not while the chunk it may be in is not there
    mov w10, #1
    str w10, [x9]
    mov w0, #2500
    bl Lticks
    bl Ldragons
    EXPECT "none while its chunk may be away", w0, 0
    ADR x9, Laway
    str wzr, [x9]
    mov w0, #1199
    bl Lticks
    bl Ldragons
    EXPECT "1199 ticks without it", w0, 0
    mov w0, #1
    bl Lticks
    bl Ldragons
    EXPECT "a new one", w0, 1
    ADR x9, _stub_level
    str wzr, [x9, #LVL_DIM]
    mov w0, #1
    bl Lticks
    WORD w0, Lbar, 0
    EXPECT "no bar in the overworld", w0, 0
    adr x0, Lfile
    mov w1, #0
    bl _access
    EXPECT "leaving saves nothing by itself", w0, 0xffffffff
    LEAVE

.globl _main
_main:
    ENTER
    CSTR x0, "build/pack/26.4.1.pack"
    mov w1, #4
    bl _access
    cbz w0, 1f
    CSTR x0, "SKIP endfight: no build/pack/26.4.1.pack\n"
    bl _printf
    mov w0, #0
    LEAVE
1:  CSTR x0, "build/t_dragon/ef"
    bl _rt_mkdirs
    CSTR x0, "build/pack/26.4.1.pack"
    bl _pack_open
    bl _jm_init
    bl _ent_init
    bl _proj_init
    bl _ai_init
    ADR x0, Lvt
    bl _vit_init
    ADR x9, _ent_g
    ADR x10, Lvt
    str x10, [x9, #G_VIT]
    mov w10, #1
    str w10, [x9, #G_GRIEF]
    CKCALL _drg_init
    ID I_DRAGON, _ent_find, "ender_dragon"
    ID I_CRYSTAL, _ent_find, "end_crystal"
    ID I_STONE, _st_find, "end_stone"
    ID I_BED, _st_find, "bedrock"
    ID I_PORT, _st_find, "end_portal"
    ID I_GATE, _st_find, "end_gateway"
    ID I_EGG, _st_find, "dragon_egg"
    ID I_OBS, _st_find, "obsidian"
    ID I_FIRE, _st_find, "fire"
    CSTR x0, "minecraft:iron_bars"      ; the corner at -2, -2: only south and east are bars
    bl _st_find
    CSTR x1, "south"
    CSTR x2, "true"
    bl _st_with
    CSTR x1, "east"
    CSTR x2, "true"
    bl _st_with
    ADR x9, Lids
    str w0, [x9, #I_BARS]
    CSTR x0, "minecraft:end_crystal"
    bl _item_find
    ADR x9, Lsk
    mov w10, #4
    stp w0, w10, [x9]
    bl Lt_orders
    bl Lt_saving
    bl Lt_unsaved
    bl Lt_wins
    bl Lt_gateway
    bl Lt_summon
    bl Lt_abort
    bl Lt_old
    bl Lt_first
    bl Lreset
    CSTR x0, "endfight"
    bl _t_done
    LEAVE
