; Mobs that ride mobs: where the rider sits, and how it steers what carries it.
; Ported from reference/horizon crates/horizon-client/src/mobs/riders.rs (seats, drive, takes_vehicle_body), equine.rs
; (rear_offset) and game/entities/passengers/mob_seating.rs. vehicle.s keeps who rides whom. Main thread only.
;
;   _mob_seat(EN *vehicle, EN *rider, d0 hang) -> w0 1   puts the rider on its seat; 0 = not on this one
;   _ride_drive(EN *vehicle)                             before the vehicle's _ai_step: its rider takes the reins
;
; Missing: camels, happy ghasts and striders as mounts (their seats follow poses of their own), and the rider's own goals
; walking the vehicle (NavigationLoan): without a target the mount stands still.
.set AI_DEFS_ONLY, 1
.set ENT_DEFS_ONLY, 1
.set LAND_DEFS_ONLY, 1
.include "../animal_land.s"

; what a type is (ride_kind, by entity type)
.set RK_BODY, 1                 ; vehicle: every rider's body turns with its own (AbstractHorse, Chicken)
.set RK_STEERS, 2               ; rider: its body does so on what it steers (AbstractSkeleton, Drowned)
.set RK_NOPATH, 4               ; vehicle: no PathfinderMob
.set RK_RANGED, 8               ; rider: keeps its distance
.set RK_RAVAGER, 16
.set RK_REARS, 32               ; animal_land_skelhorse.s's layout, when mount.s knows nothing of it
.set RK_MOUNT, 64               ; mount.s knows how far it is up

; RS: a seat
.set RS_NAMES, 0                ; cstr "a b c"
.set RS_Y, 8                    ; f64
.set RS_Z, 16
.set RS_BY, 24                  ; f64 of a baby
.set RS_BZ, 32
.set RS_BABY, 40                ; u32 0 the same for a baby, 1 RS_BY and RS_BZ, 2 the top of its box
.set RS_SIZE, 48

.section __DATA,__const
.p2align 3
.set NOSEAT, 1                  ; in ride_seats: nobody is seated by this file. 0 is the top of the box
; heights the game has as floats, widened: high word, low word are the assembler's
.macro WIDE v
    .quad ((\v) & 0x80000000) << 32 | ((((\v) >> 23) & 0xff) + 896) << 52 | ((\v) & 0x7fffff) << 29
.endm
.macro SEAT names, y                    ; y: the float's bits
    .section __TEXT,__cstring,cstring_literals
Lsn\@: .asciz "\names"
    .section __DATA,__const
    .quad Lsn\@
    WIDE \y
    .quad 0, 0, 0
    .long 0, 0
.endm
.macro SEATB names, y, kind, by=0       ; and that of a baby
    .section __TEXT,__cstring,cstring_literals
Lsn\@: .asciz "\names"
    .section __DATA,__const
    .quad Lsn\@
    WIDE \y
    .quad 0
  .if \kind == 1
    WIDE \by
  .else
    .quad 0
  .endif
    .quad 0
    .long \kind, 0
.endm
.macro SEATD names, y, z, kind=0, by=0, bz=0  ; as doubles
    .section __TEXT,__cstring,cstring_literals
Lsn\@: .asciz "\names"
    .section __DATA,__const
    .quad Lsn\@
    .double \y, \z
    .quad \by, \bz
    .long \kind, 0
.endm
ride_table:
    SEATD "chicken", 0.7, -0.1
    SEATD "ravager", 2.2625, -0.0625
    SEATD "fox", 0.6375, -0.25
    SEATD "frog", 0.375, -0.25
    SEATD "llama trader_llama", 1.37, -0.3, 1, 0x3fe9eb8520000000, 0xbfc3333340000000  ; 0.81f, -0.15f
    SEATD "turtle", 0.55625, -0.25
    SEATD "wolf", 0.81875, -0.0625, 1, 0x3fdc000000000000, 0                          ; 0.4375
    SEAT "spider", 0x3f43d70a                   ; 0.765
    SEAT "horse", 0x3fb8cccd                    ; 1.44375
    SEAT "donkey", 0x3f8e6666                   ; 1.1125
    SEAT "mule", 0x3f9b3333                     ; 1.2125
    SEAT "skeleton_horse zombie_horse", 0x3fa8cccd  ; 1.31875
    SEATB "pig", 0x3f5e6666, 1, 0x3f000000      ; 0.86875, 0.5
    SEATB "hoglin", 0x3fbf3333, 1, 0x3f600000   ; 1.49375, 0.875
    SEATB "zoglin", 0x3fbf3333, 2
    SEAT "nautilus zombie_nautilus", 0x3f91999a ; 1.1375
    SEAT "cat", 0x3f033333                      ; 0.5125
    SEAT "cow mooshroom", 0x3faf3333            ; 1.36875
    SEAT "sheep", 0x3f9e6666                    ; 1.2375
    SEAT "goat", 0x3f8e6666                     ; 1.1125
    SEAT "ocelot", 0x3f233333                   ; 0.6375
    SEAT "parrot", 0x3eeccccd                   ; 0.4625
    SEAT "phantom", 0x3eaccccd                  ; 0.3375
    SEAT "vex", 0x3f3ccccd                      ; 0.7375
    SEAT "guardian", 0x3f79999a                 ; 0.975
    SEAT "elder_guardian", 0x401670a4           ; 2.350625
    SEAT "endermite silverfish", 0x3e733333     ; 0.2375
    SEAT "enderman", 0x4033999a                 ; 2.80625
    SEAT "ghast", 0x40820000                    ; 4.0625
    SEAT "warden", 0x4049999a                   ; 3.15
    SEAT "sniffer", 0x40060000                  ; 2.09375
    SEAT "witch", 0x4010cccd                    ; 2.2625
    SEAT "evoker illusioner pillager vindicator", 0x40000000
    SEATB "zombified_piglin", 0x40000000, 2
    SEATB "zombie drowned frostbite piglin piglin_brute", 0x4000cccd, 2 ; 2.0125
    SEATB "husk", 0x4004cccd, 2                 ; 2.075
    SEATB "zombie_villager", 0x40080000, 2      ; 2.125
    .quad 0
.macro KIND bits, names
    .section __TEXT,__cstring,cstring_literals
Lkn\@: .asciz "\names"
    .section __DATA,__const
    .quad Lkn\@, \bits
.endm
ride_kinds:
    KIND RK_BODY, "horse donkey mule skeleton_horse zombie_horse llama trader_llama camel camel_husk chicken"
    KIND RK_STEERS, "skeleton stray bogged parched wither_skeleton drowned frostbite"
    KIND RK_NOPATH, "bat ghast phantom"
    KIND RK_RANGED, "skeleton stray bogged parched frostbite pillager witch piglin"
    KIND RK_RAVAGER, "ravager"
    KIND RK_REARS, "skeleton_horse"
    KIND RK_MOUNT, "horse donkey mule skeleton_horse zombie_horse"
    .quad 0, 0
Lnoseats: .asciz "camel camel_husk happy_ghast strider"
.zerofill __DATA,__bss,ride_seats,256*8,3       ; const RS*, 0 or NOSEAT by entity type
.zerofill __DATA,__bss,ride_kind,256*4,2
.zerofill __DATA,__bss,ride_tags,8,2            ; non_controlling_rider, raiders
.zerofill __DATA,__bss,ride_ready,4,2

; where a test or a game without these modules links this one
.section __TEXT,__fallback,regular,pure_instructions
.p2align 2
    .long 0
.globl _mount_draw, _veh_riders, _veh_count
.weak_definition _mount_draw
.weak_definition _veh_riders
.weak_definition _veh_count
_mount_draw:
_veh_riders:
_veh_count:
    mov w0, #0
    mov x1, #0
    ret
.text

; Lnames(cstr "a b c", x1 table, x2 value, w3 its bytes, 8 or 4): the value for each of these entity types. Four bytes
; are ored in
Lnames:
    ENTER 80
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov w22, w3
1:  CSTR x9, "minecraft:"
    mov x10, sp
2:  ldrb w11, [x9], #1
    cbz w11, 3f
    strb w11, [x10], #1
    b 2b
3:  ldrb w11, [x19]
    cbz w11, 4f
    add x19, x19, #1
    cmp w11, #' '
    b.eq 4f
    strb w11, [x10], #1
    b 3b
4:  strb wzr, [x10]
    mov x0, sp
    bl _ent_find
    cmp w0, #256
    b.hs 6f                             ; a type this version does not have
    cmp w22, #8
    b.ne 5f
    str x21, [x20, w0, uxtw #3]
    b 6f
5:  ldr w9, [x20, w0, uxtw #2]
    orr w9, w9, w21
    str w9, [x20, w0, uxtw #2]
6:  ldrb w9, [x19]
    cbnz w9, 1b
    LEAVE

; Lready(): the tables, once
Lready:
    LDG w9, ride_ready
    cbz w9, 1f
    ret
1:  ENTER
    ADR x9, ride_ready
    mov w10, #1
    str w10, [x9]
    ADR x19, ride_table
2:  ldr x0, [x19, #RS_NAMES]
    cbz x0, 3f
    ADR x1, ride_seats
    mov x2, x19
    mov w3, #8
    bl Lnames
    add x19, x19, #RS_SIZE
    b 2b
3:  ADR x0, Lnoseats
    ADR x1, ride_seats
    mov x2, #NOSEAT
    mov w3, #8
    bl Lnames
    ADR x19, ride_kinds
4:  ldp x0, x2, [x19], #16
    cbz x0, 5f
    ADR x1, ride_kind
    mov w3, #4
    bl Lnames
    b 4b
5:  mov w0, #2
    CSTR x1, "minecraft:non_controlling_rider"
    bl _tag_find
    ADR x19, ride_tags
    str w0, [x19]
    mov w0, #2
    CSTR x1, "minecraft:raiders"
    bl _tag_find
    str w0, [x19, #4]
    LEAVE

; Lkind(EN*) -> w0 RK_*. Leaf
Lkind:
    ldr w9, [x0, #EN_TYPE]
    mov w0, #0
    cmp w9, #256
    b.hs 1f
    ADR x10, ride_kind
    ldr w0, [x10, w9, uxtw #2]
1:  ret

; Lcontroller(x19 EN *vehicle) -> x0 EN* who steers it (getControllingPassenger) or 0, x1 the first mob on it or 0. A
; player on it sits in front and is not this file's
Lcontroller:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    str x20, [sp, #16]
    mov x20, #0
    str xzr, [sp, #32]
    ldr w0, [x19, #EN_ID]
    bl _veh_count
    cbz w0, 9f
    cbnz w1, 9f
    mov x0, x19
    add x1, sp, #32
    mov w2, #1
    bl _veh_riders
    cbz w0, 9f
    ldr x20, [sp, #32]
    ldr w9, [x19, #E_PF]
    tst w9, #PF_NOAI
    b.ne 8f
    ldr w9, [x20, #EN_FLAGS]
    tbz w9, #0, 8f                      ; EF2_ALIVE
    LDG w0, ride_tags
    tbnz w0, #31, 1f
    ldr w1, [x20, #EN_TYPE]
    bl _tag_has
    cbnz w0, 8f
1:  mov x0, x20
    b 91f
8:
9:  mov x0, #0
91: mov x1, x20
    ldr x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

; Lseatat(d0 y, d1 z of the seat, d2-d4 where the vehicle is, s5 its yaw, d8 hang) -> d0-d2 the rider's feet
Lseatat:
    stp x29, x30, [sp, #-80]!
    mov x29, sp
    stp d0, d1, [sp, #16]
    stp d2, d3, [sp, #32]
    stp d4, d9, [sp, #48]
    LFS s0, 0x3c8efa35                  ; pi / 180
    fneg s5, s5
    fmul s0, s5, s0
    fcvt d9, s0
    fmov d0, d9
    bl _jm_sin
    str s0, [sp, #64]
    fmov d0, d9
    bl _jm_cos
    fcvt d3, s0                         ; Vec3.yRot of (0, y, z)
    ldr s0, [sp, #64]
    fcvt d4, s0
    ldp d5, d6, [sp, #16]
    fmul d0, d6, d4
    fmul d2, d6, d3
    ldp d16, d17, [sp, #32]
    ldp d18, d9, [sp, #48]
    fadd d0, d16, d0
    fadd d1, d17, d5
    fsub d1, d1, d8
    fadd d2, d18, d2
    ldp x29, x30, [sp], #80
    ret

; _mob_seat(EN *vehicle, EN *rider, d0 how far the rider's feet hang below its seat) -> w0 1, or 0 = this file seats
; nobody on it. Now and a tick ago, and the rider's body where it turns with the vehicle's
FN _mob_seat
    ENTER 16
    mov x19, x0
    mov x20, x1
    fmov d8, d0
    bl Lready
    ldr w9, [x19, #EN_TYPE]
    cmp w9, #256
    b.hs 8f
    ADR x10, ride_seats
    ldr x21, [x10, w9, uxtw #3]
    cmp x21, #NOSEAT
    b.eq 8f
    ldr w22, [x19, #EN_FLAGS]
    ubfx w22, w22, #7, #1               ; EF2_BABY
    cbz x21, 1f
    ldp d10, d11, [x21, #RS_Y]
    cbz w22, 2f
    ldr w9, [x21, #RS_BABY]
    cbz w9, 2f
    ldp d10, d11, [x21, #RS_BY]
    cmp w9, #1
    b.eq 2f
1:  ldr s0, [x19, #EN_HEIGHT]
    fcvt d10, s0
    movi d11, #0
2:  mov x0, x19
    bl Lkind
    mov w23, w0
    movi d0, #0                         ; up on its hind legs a horse slides its rider up and back, by where it was a tick
    tst w23, #RK_MOUNT                  ; ago
    b.eq 4f
    mov x0, x19
    bl _mount_draw
    movi d0, #0
    cbz x1, 3f
    ldr s0, [x1, #4]
    b 4f
3:  tst w23, #RK_REARS
    b.eq 4f
    LDW s0, x19, LD_D7
4:  fcvt d0, s0
    LFD d1, 0x3fc3333333333333          ; 0.15
    LFD d2, 0xbfe6666666666666          ; -0.7
    fmov d3, #1.0
    fmov d4, #0.5
    cmp w22, #0
    fcsel d3, d4, d3, ne
    fmul d1, d1, d0
    fmul d1, d1, d3
    fmul d2, d2, d0
    fmul d2, d2, d3
    fadd d10, d10, d1
    fadd d11, d11, d2
    fmov d0, d10
    fmov d1, d11
    ldp d2, d3, [x19, #EN_PREV]
    ldr d4, [x19, #EN_PREV+16]
    ldr s5, [x19, #EN_PYAW]
    bl Lseatat
    stp d0, d1, [x20, #EN_PREV]
    str d2, [x20, #EN_PREV+16]
    fmov d0, d10
    fmov d1, d11
    ldp d2, d3, [x19, #EN_POS]
    ldr d4, [x19, #EN_POS+16]
    ldr s5, [x19, #EN_YAW]
    bl Lseatat
    stp d0, d1, [x20, #EN_POS]
    str d2, [x20, #EN_POS+16]
    tst w23, #RK_BODY
    b.ne 5f
    tst w23, #RK_NOPATH
    b.ne 6f
    mov x0, x20
    bl Lkind
    tst w0, #RK_STEERS
    b.eq 6f
    bl Lcontroller
    cmp x0, x20
    b.ne 6f
5:  ldr s0, [x19, #EN_BODYYAW]
    ldr s1, [x19, #EN_PBODYYAW]
    str s0, [x20, #EN_BODYYAW]
    str s1, [x20, #EN_PBODYYAW]
6:  mov w0, #1
    LEAVE
8:  mov w0, #0
    LEAVE

; _ride_drive(EN *vehicle): Mob.updateControlFlags and riders.rs drive: with a mob at the reins its own goals neither walk,
; jump nor look, and it goes for what the rider is after. Before its _ai_step, not while it must stand still
FN _ride_drive
    ldr x9, [x0, #EN_AI]
    cbz x9, 9f
    ENTER TI_SIZE
    mov x19, x0
    mov x20, x9
    bl Lready
    bl Lcontroller
    mov x21, x0                         ; who steers
    ldr w9, [x20, #AI_FLAGS]
    and w9, w9, #~AIF_MOBRIDER
    orr w10, w9, #AIF_MOBRIDER
    cmp x1, #0
    csel w9, w10, w9, ne
    str w9, [x20, #AI_FLAGS]
    mov x0, x19
    bl Lkind
    mov w22, #(GF_MOVE | GF_JUMP | GF_LOOK)
    cmp x21, #0
    cset w23, ne
    tbz w0, #4, 1f                      ; RK_RAVAGER: a raider on it leaves it its own will
    mov w22, #(GF_MOVE | GF_JUMP | GF_LOOK | GF_TARGET)
    cbz x21, 1f
    ADR x9, ride_tags
    ldr w0, [x9, #4]
    tbnz w0, #31, 1f
    ldr w1, [x21, #EN_TYPE]
    bl _tag_has
    cmp w0, #0
    cset w23, eq
1:  add x10, x20, #AI_GOALDIS           ; for its goals and its targets
    ldp w11, w12, [x10]
    bic w11, w11, w22
    bic w12, w12, w22
    orr w13, w11, w22
    orr w14, w12, w22
    cmp w23, #0
    csel w11, w13, w11, ne
    csel w12, w14, w12, ne
    stp w11, w12, [x10]
    cbz x21, 99f
    ldr x9, [x21, #EN_AI]
    cbz x9, 99f
    mov x0, x21
    bl _ai_target
    cbz x0, 99f
    mov x22, x0
    mov x1, sp
    bl _ai_info
    cbz w0, 99f
    ldr w9, [sp, #TI_FLAGS]
    tst w9, #TIF_PLAYER
    b.eq 2f
    tst w9, #(TIF_SPECTATOR | TIF_HIDDEN)
    b.ne 5f                             ; it cannot be seen as an enemy
    tst w9, #TIF_CREATIVE
    b.ne 99f
2:  tst w9, #TIF_ALIVE
    b.eq 99f
    ldr d0, [sp, #TI_POS]
    ldr d1, [sp, #TI_EYEY]
    ldr d2, [sp, #TI_POS+16]
    fmov s3, #30.0
    fmov s4, #30.0
    mov x0, x19
    bl _ai_look_speed
    mov x0, x21
    bl Lkind
    tst w0, #RK_RANGED
    b.eq 3f
    ldp d0, d1, [x19, #EN_POS]
    ldr d2, [x19, #EN_POS+16]
    ldp d3, d4, [sp, #TI_POS]
    ldr d5, [sp, #TI_POS+16]
    fsub d0, d0, d3
    fsub d1, d1, d4
    fsub d2, d2, d5
    fmul d0, d0, d0
    fmul d1, d1, d1
    fmul d2, d2, d2
    fadd d0, d0, d1
    fadd d0, d0, d2
    mov w9, #64                         ; closer than 8 blocks it stops
    scvtf d1, w9
    fcmp d0, d1
    b.mi 5f
3:  mov x0, x19
    bl _nav_done
    cbnz w0, 4f
    ldr w9, [x19, #EN_AGE]
    ldr w10, [x19, #EN_ID]
    add w9, w9, w10
    mov w10, #10
    udiv w11, w9, w10
    msub w11, w11, w10, w9
    cbnz w11, 99f
4:  mov x0, x19
    mov x1, x22
    mov w2, #0
    fmov d0, #1.0
    bl _nav_move_who
    LEAVE
5:  mov x0, x19
    bl _nav_stop
99: LEAVE
9:  ret
