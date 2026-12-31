; Chunks another game saved go through a load and a save of this one with the real block entities and ticks:
;   ASFLAGS=-Ibuild/gen TN=foreign tools/t.sh save level world blocks pack nbt gfx jmath jobs json rng light mesher blockent recipe item
; test/foreign_check.py makes build/t_foreign/w from a world of Horizon 26.4.1 (FOREIGN_WORLD, or the one of the benchmark) and compares
; every chunk afterwards with a reader of its own. FOREIGN_DIM=1 takes the Nether, 2 the End. Without such a world, or without build/pack: SKIP. FOREIGN_REGIONS="0.1 1.1".
.include "test.inc"
.include "parity.inc"
.set REGIONS, 8
.zerofill __DATA,__bss,ld,LD_SIZE,4
.zerofill __DATA,__bss,list,4096,4      ; {i32 rx, rz} from the script, ended by 0x7fffffff
.zerofill __DATA,__bss,sums,64,4        ; ns load, adopt, snapshot, save; chunks whole, unfinished, absent, other
.zerofill __DATA,__bss,size,8,3
.text
.macro IS v, name, idx=#0
    cmp w0, #\v
    cset x0, eq
    CHECK "\name", \idx
.endm
FN _dim_can                             ; a player in any of the three may be loaded
    cmp w0, #3
    cset w0, lo
    ret
FN _ent_drop
FN _ent_in_box
FN _ent_remove
    mov x0, #0
    ret

; clock(w0 which): adds the time since the last call
clock:
    ENTER
    mov w19, w0
    bl _rt_time_ns
    ADR x9, last
    ldr x10, [x9]
    str x0, [x9]
    sub x10, x0, x10
    ADR x9, sums
    ldr x11, [x9, x19, lsl #3]
    add x11, x11, x10
    str x11, [x9, x19, lsl #3]
    LEAVE
.zerofill __DATA,__bss,last,8,3
count:
    ADR x9, sums+32
    ldr w10, [x9, w0, uxtw #2]
    add w10, w10, #1
    str w10, [x9, w0, uxtw #2]
    ret

; The generator here: section n has n+1 biomes, (((i * 0x9e37) >> 9) % (n+1)) + (cx & 3) for block i of it
FN _gen_biomes
    and w9, w0, #3
    mov w10, #0
    mov w11, #0x9e37
1:  and w12, w10, #4095
    mul w12, w12, w11
    lsr w12, w12, #9
    lsr w13, w10, #12
    add w13, w13, #1
    udiv w14, w12, w13
    msub w12, w14, w13, w12
    add w12, w12, w9
    strh w12, [x2, w10, uxtw #1]
    add w10, w10, #1
    cmp w10, #WORLD_H*256>>12, lsl #12
    b.lo 1b
    mov w0, #1
    ret

; biomes(chunk*): of one chunk in eight what _save_biome says goes to bio, {i32 cx, cz, u8[WORLD_H*256]}
biomes:
    ENTER
    mov x19, x0
    ldp w9, w10, [x19, #CH_X]
    add w10, w10, w10, lsl #1
    add w9, w9, w10
    tst w9, #7
    b.ne 9f
    ADR x21, one_bio
    mov w20, #0
1:  mov x0, x19
    and w1, w20, #15
    lsr w2, w20, #8
    sub w2, w2, #64
    ubfx w3, w20, #4, #4
    CKCALL _save_biome
    tbnz w0, #31, 8f
    strb w0, [x21, w20, uxtw]
    add w20, w20, #1
    cmp w20, #WORLD_H*256>>12, lsl #12
    b.lo 1b
    ; outside the world: the nearest block
    mov x0, x19
    mov w1, #3
    mov w2, #-1000
    mov w3, #5
    CKCALL _save_biome
    ldrb w9, [x21, #0x53]
    cmp w0, w9
    cset x0, eq
    CHECK "a biome below the world", x20
    mov x0, x19
    mov w1, #3
    mov w2, #320
    mov w3, #5
    CKCALL _save_biome
    MOV32 x9, (WORLD_H-1)*256+0x53
    ldrb w9, [x21, x9]
    cmp w0, w9
    cset x0, eq
    CHECK "a biome above the world", x20
    ADR x22, bio
    ldr x22, [x22]
    mov x0, x19
    mov x1, #8
    mov x2, #1
    mov x3, x22
    bl _fwrite
    mov x0, x21
    MOV32 x1, WORLD_H*256
    mov x2, #1
    mov x3, x22
    bl _fwrite
9:  LEAVE
8:  mov w0, #0
    CHECK "a loaded chunk knows its biomes", x20
    b 9b
.zerofill __DATA,__bss,one_bio,WORLD_H*256,3
.zerofill __DATA,__bss,bio,8,3

; one(w0 cx, w1 cz)
one:
    ENTER
    mov w20, w0
    mov w21, w1
    bl _chunk_new
    mov x19, x0
    bl _rt_time_ns
    ADR x9, last
    str x0, [x9]
    mov x0, x19
    CKCALL _save_load_chunk
    mov w22, w0
    mov w0, #0
    bl clock
    cmp w22, #1
    b.eq 1f
    cbnz w22, 5f
    mov x0, x19
    CKCALL _save_biome
    IS -1, "a new chunk brought no biomes", x20
    movi v0.16b, #10 
    str q0, [x19, #CH_BIOME]            ; not of our older generator
    mov x0, x19                         ; not there, or unfinished: an empty one goes over it
    CKCALL _save_chunk
    IS 0, "an unfinished chunk is replaced", x20
    mov w0, #1
    bl count
    b 8f
5:  mov w0, #3
    bl count
    mov w0, #0
    CHECK "a chunk loads", x20
    b 8f
1:  mov w0, #0
    bl count
    mov w9, #CS_GENERATED
    str w9, [x19, #CH_STATE]
    mov x0, x19
    bl _world_insert
    mov x0, x19
    bl biomes
    bl _rt_time_ns
    ADR x9, last
    str x0, [x9]
    mov x0, x19
    CKCALL _save_adopt
    mov w0, #1
    bl clock
    mov x0, x19
    CKCALL _save_snapshot
    mov w0, #2
    bl clock
    mov x0, x19
    CKCALL _save_chunk
    mov w23, w0
    mov w0, #3
    bl clock
    mov w0, w23
    IS 0, "a chunk is saved", x20
    mov x0, x19
    bl _save_snapshot_drop
    mov w0, w20
    mov w1, w21
    bl _world_remove
8:  mov x0, x19
    bl _chunk_free
    LEAVE

FN _main
    ENTER 64
    mov w0, #120
    bl _alarm
    CSTR x0, "test -f build/pack/26.4.1.pack && python3 test/foreign_check.py make build/t_foreign >&2"
    bl _system
    cbz w0, 1f
    CSTR x0, "foreign: SKIP, no build/pack or no world of Horizon\n"
    bl _printf
    mov w0, #0
    b 9f
1:  CSTR x0, "build/pack/26.4.1.pack"
    bl _blocks_init
    IS 0, "pack"
    bl _recipe_init
    bl _be_init
    ADR x9, _lvl_hooks
    ADR x10, _be_create
    ADR x11, _be_reset
    stp x10, x11, [x9, #5*8]
    ADR x9, _save_hooks
    ADR x10, _be_write
    ADR x11, _be_read
    stp x10, x11, [x9]
    ADR x10, _lvl_be_add
    ADR x11, _lvl_ticks
    stp x10, x11, [x9, #16]
    ADR x10, _lvl_schedule_any
    str x10, [x9, #32]
    CSTR x0, "build/t_foreign/w"
    CKCALL _save_init
    IS 0, "open"
    CKCALL _save_foreign
    IS 0, "a world of Horizon may be opened"
    ADR x0, ld
    CKCALL _save_load_level
    IS 1, "its level loads"
    CSTR x0, "FOREIGN_DIM"              ; the chunks are those of another dimension
    bl _getenv
    cbz x0, 11f
    bl _atoi
    mov w20, w0
    ADR x9, _save_pldim
    ldr w9, [x9]
    cmp w9, w20
    cset x0, eq
    CHECK "the player's dimension", x20
    mov w0, w20
    CKCALL _save_dim
    IS 0, "its folder"
    ADR x9, _lvl_main
    str w20, [x9, #LVL_DIM]
    mov w0, #3
    CKCALL _save_dim
    IS -1, "there is no fourth"
11:
    CSTR x0, "build/t_foreign/list"
    ADR x1, size
    bl _rt_read_file
    mov x25, x0
    mov w26, #2                         ; the second time over what we wrote ourselves
    CSTR x0, "build/t_foreign/bio_before"
    CSTR x1, "wb"
    bl _fopen
    ADR x9, bio
    str x0, [x9]
20: mov x19, x25
2:  ldp w20, w21, [x19], #8
    mov w9, #0x7fffffff
    cmp w20, w9
    b.eq 4f
    mov w22, #0
3:  ldr w23, [x19], #4                  ; which slots are in use, 32 at a time
    mov w24, #0
31: tbz w23, #0, 32f
    add w0, w24, w20, lsl #5
    add w1, w22, w21, lsl #5
    bl one
32: lsr w23, w23, #1
    add w24, w24, #1
    cmp w24, #32
    b.lo 31b
    add w22, w22, #1
    cmp w22, #32
    b.lo 3b
    b 2b
4:  ADR x9, bio
    ldr x0, [x9]
    bl _fclose
    subs w26, w26, #1
    b.eq 5f
    CSTR x0, "build/t_foreign/bio_w"
    CSTR x1, "wb"
    bl _fopen
    ADR x9, bio
    str x0, [x9]
    b 20b
5:
    ADR x0, ld
    CKCALL _save_level
    IS 0, "the level is saved"
    CKCALL _save_foreign
    IS 0, "and is ours now"
    CKCALL _save_close
    ADR x9, sums
    ldp x10, x11, [x9]
    ldp x12, x13, [x9, #16]
    ldp w14, w15, [x9, #32]
    mov w16, w14
    udiv x10, x10, x16
    udiv x11, x11, x16
    udiv x12, x12, x16
    udiv x13, x13, x16
    stp x14, x15, [sp]
    stp x10, x11, [sp, #16]
    stp x12, x13, [sp, #32]
    CSTR x0, "foreign: %lld whole, %lld unfinished; per whole chunk load %lld, adopt %lld, snapshot %lld, save %lld ns\n"
    bl _printf
    mov x0, #0
    bl _fflush
    CSTR x0, "exit $(uv run --quiet --no-project --with numpy python3 test/foreign_check.py check build/t_foreign >&2; echo $?)"
    bl _system
    lsr w0, w0, #8
    IS 0, "every chunk has what it had"
    CSTR x0, "foreign"
    bl _t_done
9:  LEAVE
