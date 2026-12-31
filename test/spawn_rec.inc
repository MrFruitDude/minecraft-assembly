; Part of t_spawn.s: Horizon's recorded answers (docs/oracle/spawn.md, docs/FIXTURES2.md) against spawn.s.
;   spawn_difficulty.bin, spawn_order.bin   any build of the test
;   spawn_rules.bin, spawn_chunk/<n>.txt    REALPACK only: they name blocks, biomes and types of the game
; A missing file prints SKIP. Expected values are only ever read, never changed.
; Two things the recorder does that a level does not, copied here:
; - its light is the case's number in every dimension (spawn_rules_fixture.rs sky_light, natural_spawn_fixture.rs
;   lights_at), so these levels all say they have a sky;
; - finalizeSpawn draws nothing and leaves a fixed size (natural_spawn_fixture.rs neutral_box): Lrc_final.

.ifndef FAIL_MAX                    ; as test/harness.s: details of so many failures a file
.set FAIL_MAX, 10
.endif
.set RCX_REASON, 20                 ; C of spawn.s
.set RCX_DARKEN, 36
.set RCX_THUNDER, 40
.set RCX_SEA, 44
.set RCX_SLIME, 56
.set RCX_SPAWNABLE, 72
.set RCX_CX, 88
.set RBIT_MB, 26                    ; SB_MB of _spawn_state_table

.zerofill __DATA,__bss,Lrc_chunks,8*4096,4
.zerofill __DATA,__bss,Lrc_players,64*24,4
.zerofill __DATA,__bss,Lrc_pflags,64*4,4
.data
.p2align 3
Lrc_shown: .long 0                  ; details printed
Lrc_ran: .long 0
Lrc_bad: .long 0
.text

; SKIPPED "file": says so and leaves
.macro SKIPPED text
    CSTR x0, "SKIP: \text"
    bl _puts
    LEAVE
.endm
; RESULT "text": compared and wrong records of one file
.macro RESULT text
    ADR x9, Lrc_ran
    ldp w10, w11, [x9]
    str xzr, [x9]
    ADR x9, Lrc_shown
    str wzr, [x9]
    sub sp, sp, #16
    stp x10, x11, [sp]
    CSTR x0, "  \text: %d compared, %d wrong\n"
    bl _printf
    add sp, sp, #16
.endm
; record(x0 1 = right): counts it, keeps x0
Lrc_count:
    ADR x9, Lrc_ran
    ldp w10, w11, [x9]
    add w10, w10, #1
    cmp x0, #0
    cinc w11, w11, eq
    stp w10, w11, [x9]
    ret
; more() -> w0 1 while details of failures may still be printed
Lrc_more:
    ADR x9, Lrc_shown
    ldr w10, [x9]
    add w11, w10, #1
    str w11, [x9]
    MOV32 w11, FAIL_MAX
    cmp w10, w11
    cset w0, lo
    ret

Lt_recorded:
    ENTER
    bl Lt_rec_difficulty
    bl Lt_rec_order
.ifdef REALPACK
    bl Lrc_tables
    bl Lt_rec_rules
    bl Lt_rec_chunks
.else
    CSTR x0, "SKIP: spawn_rules.bin and spawn_chunk need the game's names: ASFLAGS=\"-Wa,-defsym,REALPACK=1\" tools/t.sh spawn ../test/stub_spawn rng json nbt pack"
    bl _puts
.endif
    LEAVE

; spawn_difficulty.bin: {i64 time, i64 inhabited, f32 moon, u32 base, f32 effective, f32 special}
Lt_rec_difficulty:
    ENTER 16
    CSTR x0, "build/fixtures2/spawn_difficulty.bin"
    mov x1, sp
    bl _rt_read_file
    cbnz x0, 1f
    SKIPPED "no build/fixtures2/spawn_difficulty.bin"
1:  mov x19, x0
    ldr x20, [sp]
    lsr x20, x20, #5
    mov x21, #0
2:  cmp x21, x20
    b.hs 3f
    ldp x1, x2, [x19]
    ldr s0, [x19, #16]
    ldr w0, [x19, #20]
    CKCALL _spawn_difficulty_of
    fmov w22, s0
    CKCALL _spawn_special
    fmov w23, s0
    ldp w9, w10, [x19, #24]
    cmp w9, w22
    ccmp w10, w23, #0, eq
    cset x0, eq
    bl Lrc_count
    CHECK "recorded difficulty", x21
    add x19, x19, #32
    add x21, x21, #1
    b 2b
3:  RESULT "spawn_difficulty.bin"
    LEAVE

; spawn_order.bin: 1 id x y z joins, 2 the same moves, 3 id leaves, 4 seed n pairs shuffled-pairs next, 0 = next case
Lt_rec_order:
    ENTER 16
    CSTR x0, "build/fixtures2/spawn_order.bin"
    mov x1, sp
    bl _rt_read_file
    cbnz x0, 1f
    SKIPPED "no build/fixtures2/spawn_order.bin"
1:  mov x19, x0
    ldr x20, [sp]
    add x20, x20, x19
    mov w21, #0                     ; case
    mov w22, #0                     ; pass
    CKCALL _spawn_reset
    SETUP Lrc_players, 0
Lro_op:
    cmp x19, x20
    b.hs Lro_end
    ldr w9, [x19], #4
    cbnz w9, 1f
    CKCALL _spawn_reset
    SETUP Lrc_players, 0
    add w21, w21, #1
    b Lro_op
1:  cmp w9, #3
    b.eq 2f
    b.hi 3f
    ldp w0, w1, [x19]
    ldp w2, w3, [x19, #8]
    add x19, x19, #16
    cmp w0, #64
    b.hs Lro_bad
    CKCALL _spawn_track_place
    b Lro_op
2:  ldr w0, [x19], #4
    cmp w0, #64
    b.hs Lro_bad
    CKCALL _spawn_track_leave
    b Lro_op
3:  cmp w9, #4
    b.ne Lro_bad
    ldr x23, [x19], #8              ; seed
    ldr w24, [x19], #4              ; n
    CKCALL _spawn_track_run
    cmp w0, w24
    cset w25, eq
    cbz w25, 4f
    ADR x0, Lrc_chunks
    mov w1, #4096
    CKCALL _spawn_chunks
    cmp w0, w24
    cset w25, eq
    cbz w25, 4f
    ADR x0, Lrc_chunks
    mov x1, x19
    lsl x2, x24, #3
    bl _memcmp
    cmp w0, #0
    cset w25, eq
4:  add x19, x19, x24, lsl #3
    cbz w25, 5f
    ADR x0, _stub_lvl+LVL_RNG
    mov x1, x23
    bl _lr_seed
    ADR x0, Lrc_chunks
    mov w1, w24
    CKCALL _spawn_shuffle
    ADR x0, Lrc_chunks
    mov x1, x19
    lsl x2, x24, #3
    bl _memcmp
    cmp w0, #0
    cset w25, eq
    ADR x0, _stub_lvl+LVL_RNG
    bl _lr_int
    add x9, x19, x24, lsl #3
    ldr w9, [x9]
    cmp w0, w9
    csel w25, w25, wzr, eq
5:  add x19, x19, x24, lsl #3
    add x19, x19, #4
    mov w0, w25
    bl Lrc_count
    CHECK "recorded chunk order, pass", x22
    add w22, w22, #1
    b Lro_op
Lro_bad:
    CHECK "spawn_order.bin holds something else, case", x21
    mov x0, #0
    CHECK "spawn_order.bin is not read to its end", x21
Lro_end:
    CKCALL _spawn_reset
    RESULT "spawn_order.bin"
    LEAVE

.ifdef REALPACK
; says whether the pack brings the game's own state flags. Without them 508 of the
; rules and 1 of the chunks below come out wrong (docs/PARITY-spawn.md, "Exported tables").
Lrc_tables:
    ENTER 16
    CSTR x0, "horizon/spawn_states"
    mov x1, sp
    bl _json_file
    cbnz x0, 1f
    CSTR x0, "  the pack has no horizon/spawn_states: flags as spawn.s derives them"
    bl _puts
1:  LEAVE

; ---------------------------------------------------------------- spawn_rules.bin
.set RR_TYPE, 0
.set RR_MODE, 4
.set RR_REASON, 8
.set RR_DIM, 12
.set RR_X, 16
.set RR_SKY, 28
.set RR_BLOCK, 32
.set RR_DARKEN, 36
.set RR_THUNDER, 40
.set RR_DIFF, 44
.set RR_SEA, 48
.set RR_SURFACE, 52
.set RR_SLIME, 56
.set RR_BIOME, 60
.set RR_SEED, 64
.set RR_WSEED, 72
.set RR_PLAYER, 80
.set RR_TARGET, 84
.set RR_AT, 88
.set RR_CELLS, 112
.set RR_ANSWER, 136
.set RR_DRAWS, 140
.set RR_SIZE, 152
.data
.p2align 3
Lrr_rec: .quad 0
Lrr_world: .quad Lrr_get, Lrr_light, Lrr_loaded, Lrr_surface
.text
; the recorder's Column: five cells of one column, everything else is air
Lrr_get:
    ADR x9, Lrr_rec
    ldr x9, [x9]
    mov w0, #0                      ; air
    ldp w10, w11, [x9, #RR_X]
    ldr w12, [x9, #RR_X+8]
    cmp w1, w10
    ccmp w3, w12, #0, eq
    b.ne 1f
    sub w11, w2, w11
    add w11, w11, #1
    cmp w11, #5
    b.hs 1f
    add x9, x9, #RR_CELLS
    ldr w0, [x9, w11, uxtw #2]
1:  ret
Lrr_light:
    ADR x9, Lrr_rec
    ldr x9, [x9]
    ldp w10, w11, [x9, #RR_SKY]
    orr w0, w11, w10, lsl #4
    ret
Lrr_loaded:
    mov w0, #1
    ret
Lrr_surface:
    ADR x9, Lrr_rec
    ldr x9, [x9]
    ldr w0, [x9, #RR_SURFACE]
    ret
Lrr_biome:
    ADR x9, Lrr_rec
    ldr x9, [x9]
    ldr w0, [x9, #RR_BIOME]
    ret

Lt_rec_rules:
    ENTER 96
    CSTR x0, "build/fixtures2/spawn_rules.bin"
    mov x1, sp
    bl _rt_read_file
    cbnz x0, 1f
    SKIPPED "no build/fixtures2/spawn_rules.bin"
1:  mov x19, x0
    ldr x20, [sp]
    mov x9, #RR_SIZE
    udiv x20, x20, x9
    mov x21, #0
    ADR x9, _stub_world
    ADR x10, Lrr_world
    str x10, [x9]
    ADR x9, _spawn_biome_fn
    ADR x10, Lrr_biome
    str x10, [x9]
    ADR x9, _spawn_surface_fn
    ADR x10, Lrr_surface
    str x10, [x9]
    CSTR x0, "minecraft:cow"
    bl _ent_find
    ADR x9, Lrr_cow
    str w0, [x9]
Lrr_next:
    cmp x21, x20
    b.hs Lrr_end
    ADR x9, Lrr_rec
    str x19, [x9]
    bl _stub_clear
    ADR x22, _stub_lvl
    mov w9, #-64
    mov w10, #384
    stp w9, w10, [x22, #LVL_MINY]
    ldr w9, [x19, #RR_DIM]
    str w9, [x22, #LVL_DIM]
    ldr w9, [x19, #RR_DIFF]
    str w9, [x22, #LVL_DIFFICULTY]
    mov w9, #1
    str w9, [x22, #LVL_FLAGS]
    ldr x9, [x19, #RR_WSEED]
    str x9, [x22, #LVL_SEED]
    ADR x9, Lrc_pflags
    ldr w10, [x19, #RR_TARGET]
    eor w10, w10, #1
    str w10, [x9]
    ADR x10, _spawn_env
    str x9, [x10, #48]
    mov x0, x22
    add x1, x19, #RR_AT
    ldr w2, [x19, #RR_PLAYER]
    CKCALL _spawn_setup
    ldp w9, w10, [x19, #RR_DARKEN]
    stp w9, w10, [x0, #RCX_DARKEN]
    ldr w9, [x19, #RR_SEA]
    str w9, [x0, #RCX_SEA]
    ldr w9, [x19, #RR_SLIME]
    str w9, [x0, #RCX_SLIME]
    add x0, x22, #LVL_RNG
    ldr x1, [x19, #RR_SEED]
    bl _lr_seed
    ldr w23, [x19, #RR_TYPE]
    ldp w24, w25, [x19, #RR_X]
    ldr w26, [x19, #RR_X+8]
    mov w27, #0                     ; our answer
    ldr w9, [x19, #RR_MODE]
    cmp w9, #1
    b.eq Lrr_room
    b.hi Lrr_empty
    mov w0, w23
    mov w1, w24
    mov w2, w25
    mov w3, w26
    CKCALL _spawn_place_ok
    mov w27, w0
    mov w0, w23
    mov w1, w24
    mov w2, w25
    mov w3, w26
    ldr w4, [x19, #RR_REASON]
    CKCALL _spawn_rules
    orr w27, w27, w0, lsl #1
    b Lrr_check
Lrr_room:                           ; one more entity in the way when the recorder says so
    ldr w9, [x19, #RR_CELLS+20]
    cbz w9, 1f
    mov x0, x22
    ADR x9, Lrr_cow
    ldr w1, [x9]
    scvtf d0, w24
    fmov d3, #0.5
    fadd d0, d0, d3
    scvtf d1, w25
    scvtf d2, w26
    fadd d2, d2, d3
    bl _ent_spawn
1:  mov w0, w23
    mov w1, w24
    mov w2, w25
    mov w3, w26
    mov w4, #1
    CKCALL _spawn_room_ok
    lsl w27, w0, #2
    b Lrr_check
Lrr_empty:
    mov w0, w23
    mov w1, w24
    mov w2, w25
    mov w3, w26
    CKCALL _spawn_empty_ok
    lsl w27, w0, #3
    orr w27, w27, w1, lsl #4
Lrr_check:
    ; the random must stand where the recorded number of steps leaves it
    add x0, sp, #16
    ldr x1, [x19, #RR_SEED]
    bl _lr_seed
    mov w28, #0                     ; our steps, up to 99
2:  ldr x9, [sp, #16]
    ldr x10, [x22, #LVL_RNG]
    cmp x9, x10
    b.eq 3f
    cmp w28, #99
    b.hs 3f
    add x0, sp, #16
    bl _lr_int
    add w28, w28, #1
    b 2b
3:  ldp w9, w10, [x19, #RR_ANSWER]
    cmp w9, w27
    ccmp w10, w28, #0, eq
    cset w24, eq
    mov w0, w24
    bl Lrc_count
    CHECK "recorded spawn rule", x21
    cbnz w24, 4f
    bl Lrc_more
    cbz w0, 4f
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    add x9, x0, x23, lsl #6
    ldr w0, [x9]
    bl _pack_str
    sub sp, sp, #64
    str x0, [sp]
    ldp w9, w10, [x19, #RR_MODE]
    stp x9, x10, [sp, #8]
    ldp w9, w10, [x19, #RR_ANSWER]
    stp x9, x10, [sp, #24]
    mov w9, w27
    mov w10, w28
    stp x9, x10, [sp, #40]
    CSTR x0, "    %s mode %d reason %d: recorded answer %x draws %d, ours %x draws %d\n"
    bl _printf
    add sp, sp, #64
4:  add x19, x19, #RR_SIZE
    add x21, x21, #1
    b Lrr_next
Lrr_end:
    ADR x9, _stub_world
    str xzr, [x9]
    ADR x9, _spawn_env
    str xzr, [x9, #48]
    RESULT "spawn_rules.bin"
    LEAVE

; ---------------------------------------------------------------- spawn_chunk/<n>.txt
; Values of a case's key=value words, as text
.set RV_MODE, 0
.set RV_DIM, 1
.set RV_SEA, 2
.set RV_BIOME, 3
.set RV_SEED, 4
.set RV_WSEED, 5
.set RV_DARKEN, 6
.set RV_DIFF, 7
.set RV_RESPAWN, 8
.set RV_CHUNKS, 9
.set RV_ENEMIES, 10
.set RV_PERSIST, 11
.set RV_CAT, 12
.set RV_START, 13
.set RV_GSEED, 14
.set RV_CHUNK, 15
.set RV_SKY, 16
.set RV_LIGHT, 17
.set RV_THUNDER, 18
.set RV_SLIME, 19
.set RV_RULES, 20
.set RV_UNLOADED, 21
.set RV_N, 22
; numbered words: k block boxes, l light, b biomes, e entities, s structures, p players
.set RL_CAP, 160
.set RB_CAP, 64                     ; boxes a list
.set RS_CAP, 4                      ; structures
.set RS_SO, 0
.set RS_NP, 8
.set RS_BOX, 12                     ; i32[6]
.set RS_PIECES, 36                  ; i32[6][20]
.set RS_REC, 520
.set ROUT, 65536

.data
.p2align 3
Lrv_names: .quad Lrn0, Lrn1, Lrn2, Lrn3, Lrn4, Lrn5, Lrn6, Lrn7, Lrn8, Lrn9, Lrn10, Lrn11, Lrn12, Lrn13, Lrn14, Lrn15
    .quad Lrn16, Lrn17, Lrn18, Lrn19, Lrn20, Lrn21
; what stands for a word that is missing (natural_spawn_fixture.rs get)
Lrv_defaults: .quad Lrd0, Lrd1, Lrd2, Lrd3, Lrd4, Lrd4, Lrd4, Lrd7, Lrd8, Lrd9, Lrd10, Lrd10, Lrd12, Lrd13, Lrd4, Lrd15
    .quad Lrd16, Lrd4, Lrd4, Lrd4, Lrd10, 0
Lrc_dims: .quad Lrd1, Lrdim1, Lrdim2, 0
Lrc_diffs: .quad Lrdf0, Lrdf1, Lrd7, Lrdf3, 0
Lrc_cats: .quad Lrd12, Lrct1, Lrct2, Lrct3, Lrct4, Lrct5, Lrct6, Lrct7, 0
Lrc_letters: .ascii "klbesp"
.p2align 3
Lrc_world: .quad Lrc_get, Lrc_light, Lrc_loaded, Lrc_height
; neutral_box: type, first member of the group it holds for, 1 = scale, width, height (species.rs Baby)
.macro NEUTRAL name, from, scale, w, h
    .section __TEXT,__cstring,cstring_literals
Lnt\@: .asciz "minecraft:\name"
    .data
    .quad Lnt\@
    .long -1, \from, \scale
    .float \w, \h
    .long 0
.endm
Lrc_neutral:
NEUTRAL polar_bear, 1, 0, 0.7, 0.7
NEUTRAL ocelot, 1, 0, 0.3, 0.35
NEUTRAL rabbit, 1, 0, 0.24, 0.4
NEUTRAL fox, 2, 1, 0.6, 0.6
NEUTRAL axolotl, 2, 0, 0.375, 0.21
NEUTRAL sulfur_cube, 0, 1, 2.0, 2.0
NEUTRAL salmon, 0, 1, 0.5, 0.5
    .quad 0
Lrr_cow: .long 0                    ; any mob that stands in the way
.section __TEXT,__cstring,cstring_literals
Lrn0: .asciz "mode"
Lrn1: .asciz "dim"
Lrn2: .asciz "sea"
Lrn3: .asciz "biome"
Lrn4: .asciz "seed"
Lrn5: .asciz "wseed"
Lrn6: .asciz "darken"
Lrn7: .asciz "difficulty"
Lrn8: .asciz "respawn"
Lrn9: .asciz "chunkcount"
Lrn10: .asciz "enemies"
Lrn11: .asciz "persistent"
Lrn12: .asciz "cat"
Lrn13: .asciz "start"
Lrn14: .asciz "gseed"
Lrn15: .asciz "chunk"
Lrn16: .asciz "sky"
Lrn17: .asciz "light"
Lrn18: .asciz "thunder"
Lrn19: .asciz "slime"
Lrn20: .asciz "rules"
Lrn21: .asciz "unloaded"
Lrd0: .asciz "chunk"
Lrd1: .asciz "minecraft:overworld"
Lrd2: .asciz "63"
Lrd3: .asciz "minecraft:plains"
Lrd4: .asciz "0"
Lrd7: .asciz "normal"
Lrd8: .asciz "0,-1000,0/minecraft:overworld"
Lrd9: .asciz "289"
Lrd10: .asciz "1"
Lrd12: .asciz "monster"
Lrd13: .asciz "0,0,0"
Lrd15: .asciz "0,0"
Lrd16: .asciz "15"
Lrdim1: .asciz "minecraft:the_nether"
Lrdim2: .asciz "minecraft:the_end"
Lrdf0: .asciz "peaceful"
Lrdf1: .asciz "easy"
Lrdf3: .asciz "hard"
Lrct1: .asciz "creature"
Lrct2: .asciz "ambient"
Lrct3: .asciz "axolotls"
Lrct4: .asciz "underground_water_creature"
Lrct5: .asciz "water_creature"
Lrct6: .asciz "water_ambient"
Lrct7: .asciz "misc"
.zerofill __DATA,__bss,Lrc_text,ROUT,4
.zerofill __DATA,__bss,Lrc_values,RV_N*8,4
.zerofill __DATA,__bss,Lrc_words,6*RL_CAP*8,4   ; cstr[6][RL_CAP]
.zerofill __DATA,__bss,Lrc_nwords,6*4,4
.zerofill __DATA,__bss,Lrc_boxes,3*RB_CAP*32,4  ; {i32[6], u32 value, u32 0} of k, l, b
.zerofill __DATA,__bss,Lrc_starts,RS_CAP*RS_REC,4
.zerofill __DATA,__bss,Lrc_unl,64*8,4           ; unloaded chunks
.zerofill __DATA,__bss,Lrc_nunl,4,2
.zerofill __DATA,__bss,Lrc_baselight,4,2
.zerofill __DATA,__bss,Lrc_basebiome,4,2
.zerofill __DATA,__bss,Lrc_out,ROUT,4
.zerofill __DATA,__bss,Lrc_out2,ROUT,4          ; the spawns of a generated chunk, printed after its columns
.zerofill __DATA,__bss,Lrc_ends,16,3            ; end of both
.zerofill __DATA,__bss,Lrc_gen,4,2
.zerofill __DATA,__bss,Lrc_so,16*64,4           ; {char[48], SO*, u32 adapts}
.text

; box(x0 list, w1 x, w2 y, w3 z) -> w0 value of the last box that holds the block, -1 without one
Lrc_box:
    mov w9, #RB_CAP*32
    ADR x10, Lrc_nwords
    ldr w11, [x10, w0, uxtw #2]
    ADR x10, Lrc_boxes
    umaddl x10, w0, w9, x10
1:  cbz w11, 2f
    sub w11, w11, #1
    add x12, x10, x11, lsl #5
    ldp w13, w14, [x12]
    ldp w15, w16, [x12, #8]
    cmp w1, w13
    ccmp w2, w14, #8, ge
    ccmp w3, w15, #8, ge
    b.lt 1b
    cmp w1, w16
    ldp w13, w14, [x12, #16]
    ccmp w2, w13, #0, le
    ccmp w3, w14, #0, le
    b.gt 1b
    ldr w0, [x12, #24]
    ret
2:  mov w0, #-1
    ret
Lrc_get:
    mov w0, #0
    stp x29, x30, [sp, #-16]!
    bl Lrc_box
    ldp x29, x30, [sp], #16
    cmp w0, #0
    csel w0, w0, wzr, ge
    ret
Lrc_light:
    mov w0, #1
    stp x29, x30, [sp, #-16]!
    bl Lrc_box
    ldp x29, x30, [sp], #16
    ADR x9, Lrc_baselight
    ldr w9, [x9]
    cmp w0, #0
    csel w0, w0, w9, ge
    ret
Lrc_biome:
    mov w0, #2
    stp x29, x30, [sp, #-16]!
    bl Lrc_box
    ldp x29, x30, [sp], #16
    ADR x9, Lrc_basebiome
    ldr w9, [x9]
    cmp w0, #0
    csel w0, w0, w9, ge
    ret
Lrc_loaded:
    asr w1, w1, #4
    asr w2, w2, #4
    ADR x9, Lrc_unl
    ADR x10, Lrc_nunl
    ldr w10, [x10]
1:  cbz w10, 2f
    sub w10, w10, #1
    ldp w11, w12, [x9], #8
    cmp w11, w1
    ccmp w12, w2, #0, eq
    b.ne 1b
    mov w0, #0
    ret
2:  mov w0, #1
    ret
; the motion blocking map: looks down from the top
Lrc_height:
    ENTER
    mov w19, w1
    mov w20, w2
    ldp w21, w22, [x0, #LVL_MINY]
    add w22, w22, w21
    bl _spawn_state_table
    mov x23, x0
1:  cmp w22, w21
    b.le 2f
    mov w1, w19
    sub w2, w22, #1
    mov w3, w20
    bl Lrc_get
    ldr x9, [x23, w0, uxtw #3]
    tbnz x9, #RBIT_MB, 2f
    sub w22, w22, #1
    b 1b
2:  mov w0, w22
    LEAVE
; finalizeSpawn as the recorder has it: no draws, a fixed size by the place in the pack, which is counted in
; the pack's shared bytes
Lrc_final:
    cbz x3, 9f
    ldr w9, [x3]
    add w10, w9, #1
    str w10, [x3]
    ldr w10, [x0, #EN_TYPE]
    ADR x11, Lrc_neutral
1:  ldr x12, [x11]
    cbz x12, 9f
    ldp w12, w13, [x11, #8]
    cmp w12, w10
    b.ne 3f
    cmp w9, w13
    b.lo 9f
    ldr w12, [x11, #16]
    ldp s0, s1, [x11, #20]
    cbz w12, 2f
    ldp s2, s3, [x0, #EN_WIDTH]
    fmul s0, s2, s0
    fmul s1, s3, s1
2:  stp s0, s1, [x0, #EN_WIDTH]
9:  ret
3:  add x11, x11, #32
    b 1b

; structures(LVL*, w1 category, w2 x, w3 y, w4 z, w5 bricks): the _spawn_structure_fn of the case
; (natural_spawn_fixture.rs structures_at)
Lrc_structs:
    ENTER 80
    mov w28, w1
    mov w27, w5
    mov w23, #0                     ; found
    mov w24, #0
    ADR x19, Lrc_starts
    ADR x9, Lrc_nwords
    ldr w25, [x9, #16]
    asr w20, w2, #4
    lsl w20, w20, #4
    asr w21, w4, #4
    lsl w21, w21, #4
1:  cmp w24, w25
    b.hs 9f
    add x9, x19, #RS_BOX            ; its box reaches the chunk
    ldr w10, [x9, #12]
    cmp w10, w20
    b.lt 8f
    ldr w10, [x9]
    add w11, w20, #15
    cmp w10, w11
    b.gt 8f
    ldr w10, [x9, #20]
    cmp w10, w21
    b.lt 8f
    ldr w10, [x9, #8]
    add w11, w21, #15
    cmp w10, w11
    b.gt 8f
    bl 20f
    mov w15, w0                     ; in the box
    mov w16, #0
    ldr w17, [x19, #RS_NP]
    add x9, x19, #RS_PIECES
2:  cbz w17, 3f
    sub w17, w17, #1
    bl 20f
    orr w16, w16, w0
    add x9, x9, #24
    b 2b
3:  ldr x10, [x19, #RS_SO]
    mov x11, sp
    mov w12, w23
4:  cbz w12, 5f                     ; one entry for all starts of a kind
    ldr x13, [x11]
    cmp x13, x10
    b.eq 6f
    add x11, x11, #16
    sub w12, w12, #1
    b 4b
5:  str x10, [x11]
    str xzr, [x11, #8]
    add w23, w23, #1
6:  ldp w12, w13, [x11, #8]
    orr w12, w12, w16
    orr w13, w13, w15
    stp w12, w13, [x11, #8]
8:  mov w9, #RS_REC
    add x19, x19, x9
    add w24, w24, #1
    b 1b
9:  mov x0, sp
    mov w1, w23
    mov w2, w28
    mov w3, w27
    bl _spawn_structure_pick
    LEAVE
; (x9 i32 box[6], w2-w4 block) -> w0 in it. Uses w10-w14.
20: ldp w10, w11, [x9]
    ldp w12, w13, [x9, #8]
    cmp w2, w10
    ccmp w3, w11, #8, ge
    ccmp w4, w12, #8, ge
    b.lt 21f
    cmp w2, w13
    ldp w12, w13, [x9, #16]
    ccmp w3, w12, #0, le
    ccmp w4, w13, #0, le
    cset w0, le
    ret
21: mov w0, #0
    ret

; emit(w0 1 = the second text, x1 format, arguments at the caller's sp): appends
.macro EMIT which, text
    mov w0, \which
    CSTR x1, "\text"
    mov x2, sp
    bl Lrc_emit
.endm
Lrc_emit:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    ADR x19, Lrc_ends
    add x19, x19, w0, uxtw #3
    ldr x20, [x19]
    mov x3, x2                      ; va_list: a pointer to the stacked arguments
    mov x2, x1
    mov x1, #512
    mov x0, x20
    bl _vsnprintf
    add x20, x20, w0, sxtw
    str x20, [x19]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; the trace of spawn.s in the recorder's words
Lrc_trace:
    ENTER 80
    mov w19, w0
    mov w20, w1
    mov w21, w2
    mov w22, w3
    mov w23, w4
    mov w24, w5
    fmov d8, d0
    fmov d9, d1
    fmov d10, d2
    fmov s11, s3
    ADR x25, Lrc_cats
    cmp w19, #2
    b.eq 2f
    b.lo 1f
    cmp w19, #4
    b.eq 4f
    b.lo 3f
    cmp w19, #5
    b.eq 5f
    stp x20, x21, [sp]
    EMIT #0, "col %d %d ; "
    b 9f
1:  ldr x9, [x25, w20, uxtw #3]
    bl 8f
    stp x9, x10, [sp]
    EMIT #0, "local %s %s ; "
    b 9f
2:  ldr x9, [x25, w20, uxtw #3]
    stp x9, x21, [sp]
    stp x22, x23, [sp, #16]
    EMIT #0, "start %s %d %d %d ; "
    b 9f
3:  stp x20, x21, [sp]
    EMIT #0, "try %d %d ; "
    b 9f
4:  bl 7f
    mov w21, w24
    bl 8f
    stp x9, x26, [sp]
    stp x22, x23, [sp, #16]
    str x10, [sp, #32]
    EMIT #0, "test %s %d %d %d %s ; "
    b 9f
5:  bl 7f
    stp x9, xzr, [sp]
    stp d8, d9, [sp, #8]
    str d10, [sp, #24]
    ADR x10, Lrc_gen
    ldr w27, [x10]
    ADR x10, Lrc_neutral+5*32       ; the sulfur cube's yaw is not told
    ldr w10, [x10, #8]
    cmp w10, w20
    b.eq 6f
    fmov w10, s11
    str x10, [sp, #32]
    EMIT w27, "spawn %s %llx %llx %llx %x ; "
    b 9f
6:  EMIT w27, "spawn %s %llx %llx %llx head ; "
9:  LEAVE
; -> x9 name of type w20; keeps x in w26
7:  stp x29, x30, [sp, #-16]!
    mov w26, w21
    mov w0, #SEC_ENTTYPES
    mov x1, #0
    bl _pack_sec
    add x9, x0, x20, lsl #6
    ldr w0, [x9]
    bl _pack_str
    mov x9, x0
    ldp x29, x30, [sp], #16
    ret
; -> x10 "true" or "false" for w21
8:  CSTR x10, "true"
    cbnz w21, 81f
    CSTR x10, "false"
81: ret

; ints(x0 text, x1 i32 out[], w2 n) -> x0 behind them: n numbers with one character between
Lrc_ints:
    ENTER 16
    mov x19, x1
    mov w20, w2
1:  mov x1, sp
    mov w2, #10
    bl _strtol
    str w0, [x19], #4
    ldr x0, [sp]
    subs w20, w20, #1
    b.eq 2f
    add x0, x0, #1
    b 1b
2:  LEAVE
; value(w0 RV_*) -> x0 text
Lrc_value:
    ADR x9, Lrc_values
    ldr x9, [x9, w0, uxtw #3]
    cbnz x9, 1f
    ADR x9, Lrv_defaults
    ldr x9, [x9, w0, uxtw #3]
1:  mov x0, x9
    ret
.macro NUMBER v                     ; -> x0
    mov w0, #\v
    bl Lrc_value
    mov x1, #0
    mov w2, #10
    bl _strtoll
.endm
; index(x0 text, x1 cstr[] ending in 0) -> w0 its place, -1
Lrc_index:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, #0
1:  ldr x1, [x20], #8
    cbz x1, 2f
    mov x0, x19
    bl _strcmp
    cbz w0, 3f
    add w21, w21, #1
    b 1b
2:  mov w21, #-1
3:  mov w0, w21
    LEAVE
; structure(x0 id) -> x0 SO*, w1 1 = its box grows by 12 (terrain adaptation). Each is read once.
Lrc_structure:
    ENTER 384
    mov x19, x0
    ADR x20, Lrc_so
1:  ldrb w9, [x20]
    cbz w9, 2f
    mov x0, x20
    mov x1, x19
    bl _strcmp
    cbz w0, 5f
    add x20, x20, #64
    b 1b
2:  mov x0, x20
    mov x1, x19
    mov x2, #48
    bl _strlcpy
    mov x0, x19
    CKCALL _spawn_structure
    str x0, [x20, #48]
    cmp x0, #0
    cset x0, ne
    CHECK "the structure is in the pack", #0
    sub sp, sp, #16
    add x9, x19, #10                ; behind "minecraft:"
    str x9, [sp]
    add x0, sp, #16
    mov x1, #128
    CSTR x2, "worldgen/structure/%s"
    bl _snprintf
    add sp, sp, #16
    mov x0, sp
    add x1, sp, #128
    bl _json_file
    cbz x0, 5f
    ldr x1, [sp, #128]
    CSTR x2, "terrain_adaptation"
    add x3, sp, #144
    bl _json_find
    cmp w0, #1
    b.ne 5f
    add x0, sp, #144
    add x1, sp, #192
    mov x2, #64
    bl _json_str
    add x0, sp, #192
    CSTR x1, "none"
    bl _strcmp
    cmp w0, #0
    cset w9, ne
    str w9, [x20, #56]
5:  ldr x0, [x20, #48]
    ldr w1, [x20, #56]
    LEAVE

; words(x0 line, cut up in place): fills the values and lists. -> w0 1 = every word is known
Lrc_parse:
    ENTER
    mov x19, x0
    ADR x0, Lrc_values
    mov w1, #0
    mov w2, #RV_N*8
    bl _memset
    ADR x0, Lrc_nwords
    mov w1, #0
    mov w2, #24
    bl _memset
    mov w25, #1
1:  ldrb w9, [x19]
    cbz w9, 9f
    mov x20, x19                    ; to the word's end
2:  ldrb w9, [x20]
    cbz w9, 3f
    cmp w9, #' '
    b.eq 21f
    add x20, x20, #1
    b 2b
21: strb wzr, [x20], #1
3:  mov x0, x19
    mov w1, #'='
    bl _strchr
    cbz x0, 8f                      ; the case's name
    strb wzr, [x0]
    add x21, x0, #1
    ldrb w9, [x19, #1]              ; a letter and a number
    sub w9, w9, #'0'
    cmp w9, #10
    b.hs 5f
    ldrb w9, [x19]
    ADR x10, Lrc_letters
    mov w11, #0
4:  ldrb w12, [x10, w11, uxtw]
    cmp w12, w9
    b.eq 41f
    add w11, w11, #1
    cmp w11, #6
    b.lo 4b
    mov w25, #0
    b 8f
41: ADR x10, Lrc_nwords
    ldr w12, [x10, w11, uxtw #2]
    cmp w12, #RL_CAP
    b.hs 7f
    add w13, w12, #1
    str w13, [x10, w11, uxtw #2]
    mov w13, #RL_CAP
    madd w12, w11, w13, w12
    ADR x10, Lrc_words
    str x21, [x10, w12, uxtw #3]
    b 8f
5:  mov w22, #0
6:  ADR x9, Lrv_names
    ldr x1, [x9, w22, uxtw #3]
    mov x0, x19
    bl _strcmp
    cbz w0, 61f
    add w22, w22, #1
    cmp w22, #RV_N
    b.lo 6b
7:  mov w25, #0
    b 8f
61: ADR x9, Lrc_values
    str x21, [x9, w22, uxtw #3]
8:  mov x19, x20
    b 1b
9:  mov w0, w25
    LEAVE

; build(): the level of the parsed case. -> w0 1 = every name is known
Lrc_build:
    ENTER 64
    mov w28, #1
    bl _stub_clear
    ADR x27, _stub_lvl
    mov w0, #RV_DIM
    bl Lrc_value
    ADR x1, Lrc_dims
    bl Lrc_index
    str w0, [x27, #LVL_DIM]
    mov w9, #-64
    mov w10, #384
    mov w11, #256
    cmp w0, #0
    csel w9, w9, wzr, eq
    csel w10, w10, w11, eq
    stp w9, w10, [x27, #LVL_MINY]
    cmp w0, #1
    mov w9, #1
    mov w10, #3                     ; the nether has a ceiling
    csel w9, w10, w9, eq
    str w9, [x27, #LVL_FLAGS]
    mov w0, #RV_DIFF
    bl Lrc_value
    ADR x1, Lrc_diffs
    bl Lrc_index
    str w0, [x27, #LVL_DIFFICULTY]
    NUMBER RV_WSEED
    str x0, [x27, #LVL_SEED]
    NUMBER RV_SKY
    mov w19, w0
    NUMBER RV_LIGHT
    orr w0, w0, w19, lsl #4
    ADR x9, Lrc_baselight
    str w0, [x9]
    mov w0, #RV_BIOME
    bl Lrc_value
    bl _biome_find
    ADR x9, Lrc_basebiome
    str w0, [x9]
    orr w28, w28, w0, asr #31       ; a name that is not known makes it negative
    ; spawn point and rule
    ADR x26, _spawn_env
    mov w9, #7
    mov w0, #RV_RESPAWN
    bl Lrc_value
    add x1, x26, #24
    mov w2, #3
    bl Lrc_ints
    add x0, x0, #1
    ADR x1, Lrc_dims
    bl Lrc_index
    str w0, [x26, #36]
    mov w9, #1
    str w9, [x26, #20]
    NUMBER RV_RULES
    orr w0, w0, #6
    str w0, [x26, #16]
    ; the boxes: x0,y0,z0,x1,y1,z1/value
    mov w19, #0                     ; list
1:  mov w20, #0
2:  ADR x9, Lrc_nwords
    ldr w9, [x9, w19, uxtw #2]
    cmp w20, w9
    b.hs 7f
    cmp w20, #RB_CAP
    b.hs 8f
    mov w9, #RL_CAP
    madd w9, w19, w9, w20
    ADR x10, Lrc_words
    ldr x0, [x10, w9, uxtw #3]
    mov w9, #RB_CAP
    madd w9, w19, w9, w20
    ADR x10, Lrc_boxes
    add x21, x10, x9, lsl #5
    mov x1, x21
    mov w2, #6
    bl Lrc_ints
    add x0, x0, #1
    cmp w19, #1
    b.eq 4f
    b.hi 3f
    bl _st_find
    b 5f
3:  bl _biome_find
    b 5f
4:  mov x1, sp
    mov w2, #2
    bl Lrc_ints
    ldp w9, w10, [sp]
    orr w0, w10, w9, lsl #4
5:  str w0, [x21, #24]
    orr w28, w28, w0, asr #31
    add w20, w20, #1
    b 2b
7:  add w19, w19, #1
    cmp w19, #3
    b.lo 1b
    b 9f
8:  mov w28, #-1
9:  ; unloaded chunks: x,z;x,z
    mov w22, #0
    mov w0, #RV_UNLOADED
    bl Lrc_value
    cbz x0, 11f
    ADR x21, Lrc_unl
10: mov x1, x21
    mov w2, #2
    bl Lrc_ints
    add x21, x21, #8
    add w22, w22, #1
    ldrb w9, [x0], #1
    cmp w9, #';'
    b.eq 10b
11: ADR x9, Lrc_nunl
    str w22, [x9]
    ; structures: id/box;box
    mov w20, #0
    ADR x21, Lrc_starts
12: ADR x9, Lrc_nwords
    ldr w9, [x9, #16]
    cmp w20, w9
    b.hs 18f
    cmp w20, #RS_CAP
    b.hs 8b
    ADR x10, Lrc_words+4*RL_CAP*8
    ldr x22, [x10, w20, uxtw #3]
    mov x0, x22
    mov w1, #'/'
    bl _strchr
    strb wzr, [x0]
    add x23, x0, #1
    mov x0, x22
    bl Lrc_structure
    str x0, [x21, #RS_SO]
    mov w24, w1
    mov w25, #0
    add x22, x21, #RS_PIECES
13: mov x0, x23
    mov x1, x22
    mov w2, #6
    bl Lrc_ints
    add w25, w25, #1
    add x23, x0, #1
    ldr q0, [x22]                   ; the box around all
    ldr d1, [x22, #16]
    add x9, x21, #RS_BOX
    cmp w25, #1
    b.ne 14f
    str q0, [x9]
    str d1, [x9, #16]
    b 16f
14: mov w10, #0
15: ldr w11, [x9, w10, uxtw #2]
    ldr w12, [x22, w10, uxtw #2]
    cmp w11, w12
    csel w13, w11, w12, lt
    csel w14, w12, w11, lt
    cmp w10, #3
    csel w11, w13, w14, lo
    str w11, [x9, w10, uxtw #2]
    add w10, w10, #1
    cmp w10, #6
    b.lo 15b
16: add x22, x22, #24
    ldrb w9, [x0]
    cmp w9, #';'
    b.ne 17f
    cmp w25, #20
    b.lo 13b
    b 8b
17: str w25, [x21, #RS_NP]
    mov w9, #12
    mul w9, w9, w24
    dup v1.4s, w9
    ldr q0, [x21, #RS_BOX]
    neg v2.4s, v1.4s
    mov v2.s[3], w9
    add v0.4s, v0.4s, v2.4s
    str q0, [x21, #RS_BOX]
    ldr d0, [x21, #RS_BOX+16]
    add v0.2s, v0.2s, v1.2s
    str d0, [x21, #RS_BOX+16]
    mov w9, #RS_REC
    add x21, x21, x9
    add w20, w20, #1
    b 12b
18: ; players: x,y,z/mode; spectators count for nothing
    mov w20, #0
    mov w22, #0
19: ADR x9, Lrc_nwords
    ldr w9, [x9, #20]
    cmp w20, w9
    b.hs 24f
    ADR x10, Lrc_words+5*RL_CAP*8
    ldr x0, [x10, w20, uxtw #3]
    add w20, w20, #1
    mov x1, sp
    bl Lrc_vec
    add x23, x0, #1
    ldrb w9, [x23, #1]
    cmp w9, #'p'                    ; s-p-ectator
    b.eq 19b
    ADR x9, Lrc_players
    mov w10, #24
    umaddl x9, w22, w10, x9
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    stp d0, d1, [x9]
    str d2, [x9, #16]
    ldrb w9, [x23]
    cmp w9, #'c'
    cset w9, eq
    ADR x10, Lrc_pflags
    str w9, [x10, w22, uxtw #2]
    add w22, w22, #1
    b 19b
24: ; the context
    ADR x9, Lrc_pflags
    str x9, [x26, #48]
    mov x0, x27
    ADR x1, Lrc_players
    mov w2, w22
    CKCALL _spawn_setup
    mov x25, x0
    NUMBER RV_DARKEN
    str w0, [x25, #RCX_DARKEN]
    NUMBER RV_THUNDER
    str w0, [x25, #RCX_THUNDER]
    NUMBER RV_SEA
    str w0, [x25, #RCX_SEA]
    NUMBER RV_CHUNKS
    str w0, [x25, #RCX_SPAWNABLE]
    mov w0, #RV_SLIME
    bl Lrc_value
    mov x1, #0
    bl _strtof
    str s0, [x25, #RCX_SLIME]
    ; entities: type/x,y,z[/p]. Peaceful holds no hostile ones.
    mov w20, #0
25: ADR x9, Lrc_nwords
    ldr w9, [x9, #12]
    cmp w20, w9
    b.hs 29f
    ADR x10, Lrc_words+3*RL_CAP*8
    ldr x22, [x10, w20, uxtw #3]
    add w20, w20, #1
    mov x0, x22
    mov w1, #'/'
    bl _strchr
    strb wzr, [x0]
    add x23, x0, #1
    mov x0, x22
    bl _ent_find
    mov w24, w0
    orr w28, w28, w0, asr #31
    tbnz w0, #31, 25b
    ldr w9, [x27, #LVL_DIFFICULTY]
    cbnz w9, 26f
    bl _spawn_species
    ldr w9, [x0, #8]                ; SP_FLAGS
    tbnz w9, #0, 25b
26: mov x0, x23
    mov x1, sp
    bl Lrc_vec
    mov x22, x0
    mov x0, x27
    mov w1, w24
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    bl _ent_spawn
    ldrb w9, [x22]
    cbz w9, 25b
    ldr w9, [x0, #EN_FLAGS]
    MOV32 w10, EF2_PERSIST
    orr w9, w9, w10
    str w9, [x0, #EN_FLAGS]
    b 25b
29: cmp w28, #1
    cset w0, eq
    LEAVE
; vec(x0 text, x1 f64 out[3]) -> x0 behind it
Lrc_vec:
    ENTER 16
    mov x19, x1
    mov w20, #3
1:  mov x1, sp
    bl _strtod
    str d0, [x19], #8
    ldr x0, [sp]
    subs w20, w20, #1
    b.eq 2f
    add x0, x0, #1
    b 1b
2:  LEAVE

; run(): the parsed and built case, its trace into Lrc_out
Lrc_run:
    ENTER 64
    ADR x27, _stub_lvl
    ADR x9, Lrc_ends
    ADR x10, Lrc_out
    strb wzr, [x10]
    ADR x11, Lrc_out2
    strb wzr, [x11]
    stp x10, x11, [x9]
    ADR x9, Lrc_gen
    str wzr, [x9]
    NUMBER RV_SEED
    mov x1, x0
    add x0, x27, #LVL_RNG
    bl _lr_seed
    mov w0, #RV_CHUNK
    bl Lrc_value
    mov x1, sp
    mov w2, #2
    bl Lrc_ints
    ldp w19, w20, [sp]
    ADR x28, _spawn_ctx
    CKCALL _spawn_count
    mov w0, #RV_MODE
    bl Lrc_value
    ldrb w9, [x0]
    cmp w9, #'p'
    b.eq 2f
    cmp w9, #'g'
    b.eq 3f
    ; a whole chunk: the categories, then each
    NUMBER RV_ENEMIES
    mov w21, w0
    NUMBER RV_PERSIST
    mov w1, w0
    mov w0, w21
    CKCALL _spawn_filter
    mov w21, w0
    EMIT #0, "cats "
    mov w22, #0
    mov w23, #0
1:  lsr w9, w21, w22
    tbz w9, #0, 12f
    CSTR x9, ","
    CSTR x10, ""
    cmp w23, #0
    csel x9, x9, x10, ne
    mov w23, #1
    ADR x10, Lrc_cats
    ldr x10, [x10, w22, uxtw #3]
    stp x9, x10, [sp]
    EMIT #0, "%s%s"
12: add w22, w22, #1
    cmp w22, #7
    b.lo 1b
    EMIT #0, " ; "
    mov w0, w19
    mov w1, w20
    mov w2, w21
    CKCALL _spawn_in_chunk
    b 8f
2:  ; one start
    stp w19, w20, [x28, #RCX_CX]
    mov w0, #RV_CAT
    bl Lrc_value
    ADR x1, Lrc_cats
    bl Lrc_index
    mov w21, w0
    mov w0, #RV_START
    bl Lrc_value
    mov x1, sp
    mov w2, #3
    bl Lrc_ints
    mov w0, w21
    ldp w1, w2, [sp]
    ldr w3, [sp, #8]
    CKCALL _spawn_at
    b 8f
3:  ; a chunk being generated
    ADR x9, Lrc_gen
    mov w10, #1
    str w10, [x9]
    str w10, [x28, #RCX_REASON]     ; chunk generation
    NUMBER RV_GSEED
    mov x1, x0
    add x0, sp, #16
    bl _lr_seed
    mov w0, w19
    mov w1, w20
    add x2, sp, #16
    CKCALL _spawn_animals
    str wzr, [x28, #RCX_REASON]
    ADR x9, Lrc_ends
    ldr x0, [x9]
    ADR x1, Lrc_out2
    bl _strcpy
    ADR x9, Lrc_ends
    ldp x0, x1, [x9]
    ADR x10, Lrc_out2
    sub x1, x1, x10
    add x0, x0, x1
    str x0, [x9]
    add x0, sp, #16
    b 9f
8:  add x0, x27, #LVL_RNG
9:  mov w1, #1000
    bl _lr_bound
    str x0, [sp]
    EMIT #0, "next %d"
    LEAVE

Lt_rec_chunks:
    ENTER 128
    ADR x9, _stub_world
    ADR x10, Lrc_world
    str x10, [x9]
    ADR x9, _spawn_biome_fn
    ADR x10, Lrc_biome
    str x10, [x9]
    ADR x9, _spawn_surface_fn       ; spawn.s's own look down the column
    ADR x10, Lown_surface
    ldr x10, [x10]
    str x10, [x9]
    ADR x9, _spawn_finalize_fn
    ADR x10, Lrc_final
    str x10, [x9]
    ADR x9, _spawn_structure_fn
    ADR x10, Lrc_structs
    str x10, [x9]
    ADR x9, _spawn_trace_fn
    ADR x10, Lrc_trace
    str x10, [x9]
    ADR x19, Lrc_neutral
1:  ldr x0, [x19]
    cbz x0, 2f
    bl _ent_find
    str w0, [x19, #8]
    add x19, x19, #32
    b 1b
2:  mov w20, #0
Lrc_next:
    sub sp, sp, #16
    str x20, [sp]
    add x0, sp, #32
    mov x1, #96
    CSTR x2, "build/fixtures2/spawn_chunk/%d.txt"
    bl _snprintf
    add sp, sp, #16
    add x0, sp, #16
    mov x1, sp
    bl _rt_read_file
    cbz x0, Lrc_end
    mov x21, x0
    ldr x2, [sp]
    MOV32 w9, ROUT-1
    cmp x2, x9
    csel x2, x2, x9, lo
    ADR x22, Lrc_text
    strb wzr, [x22, x2]
    mov x1, x0
    mov x0, x22
    bl _memcpy
    mov x0, x21
    bl _free
    mov x0, x22                     ; two lines
    mov w1, #'\n'
    bl _strchr
    strb wzr, [x0], #1
    mov x23, x0
    mov w1, #'\n'
    bl _strchr
    cbz x0, 3f
    strb wzr, [x0]
3:  mov x0, x23                     ; behind the case's name
    mov w1, #' '
    bl _strchr
    add x23, x0, #1
    mov x0, x22
    bl Lrc_parse
    CHECK "every word of the case is known", x20
    bl Lrc_build
    CHECK "every name of the case is known", x20
    bl Lrc_run
    ADR x24, Lrc_out
    mov x0, x24
    mov x1, x23
    bl _strcmp
    cmp w0, #0
    cset w25, eq
    mov w0, w25
    bl Lrc_count
    CHECK "recorded chunk", x20
    cbnz w25, 8f
    bl Lrc_more
    cbz w0, 8f
    mov x9, #0                      ; the first event that differs
    mov x10, #0
4:  ldrb w11, [x24, x9]
    ldrb w12, [x23, x9]
    cmp w11, w12
    b.ne 5f
    cmp w11, #';'
    csinc x10, x10, x9, ne          ; x10 = behind the last ';'
    add x9, x9, #1
    b 4b
5:  add x11, x24, x10
    add x12, x23, x10
    sub sp, sp, #32
    stp x22, x12, [sp]
    str x11, [sp, #16]
    CSTR x0, "    %s\n      recorded:%.150s\n      ours:    %.150s\n"
    bl _printf
    add sp, sp, #32
8:  add w20, w20, #1
    b Lrc_next
Lrc_end:
    cbnz w20, 1f
    CSTR x0, "SKIP: no build/fixtures2/spawn_chunk/0.txt"
    bl _puts
1:  RESULT "spawn_chunk"
    LEAVE
.endif
