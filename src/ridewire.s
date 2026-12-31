; Riding on a server: who sits on what, where everybody sits, and the vehicles that the player's own client moves: a boat
; and a saddled horse. Carts and all other animals move on the server. The physics is that of vehicle.s and mount.s.
; Source: horizon-client/src/game/network/remote_vehicles.rs, remote_vehicles/passengers.rs, mobs/riders.rs, mobs/camel.rs.
; What is simpler or missing: docs/PARITY-remote.md. Main thread.
;
; _ride_list                        RD*: who sits on what, in the order of the seats
; _ride_on_passengers               listener of play.s for packet 110: fn(ctx, const u64 *fields, w2 id)
; _ride_gone(w0 entity id)          it leaves the world
; _ride_reset()                     nobody rides anything: another world, or none
; _ride_tick(PL*) -> w0 1           while the player rides, in place of _player_tick: moves the vehicle on the keys of the
;                                   last tick, then takes those of this one
; _ride_seat(PL*)                   after _play_tick_entities: everybody to their seats
; _ride_horse_tick(EN*)             once a tick for a horse: rearing and grazing
; _ride_saddle(EN*, w1 item, w2 count)  what is in its saddle slot
; _ride_attr(EN*, w1 RA_*, d0)      an attribute of a mob
.set VEH_DEFS_ONLY, 1
.include "../vehicle.s"
.set PASSIVE_DEFS_ONLY, 1
.include "../passive.s"
.set PLAY_DEFS_ONLY, 1
.include "../play.s"

DCONSTS
.text

.macro LDW r, s
    adrp x\r, \s@PAGE
    ldr w\r, [x\r, \s@PAGEOFF]
.endm
.macro LDX r, s
    adrp x\r, \s@PAGE
    ldr x\r, [x\r, \s@PAGEOFF]
.endm

; RD: one rider. remote.s reads the first three
.set RD_NEXT, 0
.set RD_WHO, 8                      ; i32 entity ids
.set RD_ON, 12
.set RD_SAT, 16                     ; u32 1: it has been seated before
.set RD_SIZE, 32
; attrwire.s
.set RA_SPEED, 0
.set RA_HEALTH, 3
.set RA_JUMP, 17
; mount.s: MR, MF, MK
.set MR_SADDLE, 0
.set MR_FWD, 32
.set MR_LEFT, 36
.set MR_YAW, 40
.set MR_PITCH, 44
.set MR_JUMP, 48
.set MR_FLAGS, 52
.set MF_RIDER, 1
.set MF_SLIDE, 2
.set MK_EQUINE, 1
.set MK_REARS, 2
.set MK_PASSIVE, 8
.set RF_ANIMAL, 1                   ; vehicle.s
.set UI_OPT, 8                      ; ui.inc

.globl _ride_list
.zerofill __DATA,__common,_ride_list,8,3
.zerofill __DATA,__bss,rd_ready,4,2
.zerofill __DATA,__bss,rd_types,16,2
.set RT_PLAYER, 0                   ; i32 entity types
.set RT_MANNEQUIN, 4
.set RT_GHAST, 8                    ; the happy one
.set RT_TURNS, 12                   ; i32 tag can_turn_in_boats
.zerofill __DATA,__bss,rd_row,256,0 ; u8 per type: its row in the seats + 1

; seats: where a rider is held (riders.rs base_attachment_at), up and ahead, and the same for a baby. A type that is not
; here has its seat on top of its box
.set SE_NAME, 0
.set SE_Y, 8                        ; f64
.set SE_Z, 16
.set SE_BY, 24
.set SE_BZ, 32
.set SE_SIZE, 40
.macro SEAT y, z, by, bz, names:vararg
.irp n, \names
    .section __TEXT,__cstring,cstring_literals
Lse\@_\n: .asciz "minecraft:\n"
    .section __DATA,__const
    .quad Lse\@_\n
    .double \y, \z, \by, \bz
.endr
.endm
; what grows up without a seat of its own for babies: half of it
.macro SEATS y, z, names:vararg
    SEAT \y, \z, -1, 0, \names
.endm
.section __DATA,__const
.p2align 3
seats:
    SEATS 0.7, -0.1, chicken
    SEATS 0.765, 0, spider
    SEATS 2.2625, -0.0625, ravager
    SEATS 1.44375, 0, horse
    SEATS 1.1125, 0, donkey, goat
    SEATS 1.2125, 0, mule
    SEATS 1.31875, 0, skeleton_horse, zombie_horse
    SEAT 0.86875, 0, 0.5, 0, pig
    SEAT 1.49375, 0, 0.875, 0, hoglin, zoglin
    SEATS 1.1375, 0, nautilus, zombie_nautilus
    SEATS 0.5125, 0, cat
    SEATS 1.36875, 0, cow, mooshroom
    SEATS 1.2375, 0, sheep
    SEATS 0.6375, 0, ocelot
    SEATS 0.4625, 0, parrot
    SEATS 0.3375, 0, phantom
    SEATS 0.7375, 0, vex
    SEATS 0.975, 0, guardian
    SEATS 2.350625, 0, elder_guardian
    SEATS 0.2375, 0, endermite, silverfish
    SEATS 2.80625, 0, enderman
    SEATS 4.0625, 0, ghast
    SEATS 3.15, 0, warden
    SEATS 2.09375, 0, sniffer
    SEATS 0.6375, -0.25, fox
    SEATS 0.375, -0.25, frog
    SEAT 1.37, -0.3, 0.81, -0.15, llama, trader_llama
    SEATS 0.55625, -0.25, turtle
    SEAT 0.81875, -0.0625, 0.4375, 0, wolf
    SEATS 2.2625, 0, witch
    SEATS 2.0, 0, evoker, illusioner, pillager, vindicator, zombified_piglin
    SEATS 2.0125, 0, zombie, drowned, frostbite, piglin, piglin_brute
    SEATS 2.075, 0, husk
    SEATS 2.125, 0, zombie_villager
    SEATS 2.0, 0, camel, camel_husk         ; Lcamel says where
    .quad 0
.section __TEXT,__const
.p2align 3
Lghast4: .double 0, 1.7,  -1.7, 0,  0, -1.7,  1.7, 0    ; x and z of its seats, 4 up
.text
.p2align 2

; Lids(): the numbers, once
Lids:
    LDW 9, rd_ready
    cbz w9, 1f
    ret
1:  ENTER
    ADR x9, rd_ready
    mov w10, #1
    str w10, [x9]
    ADR x19, seats
    ADR x20, rd_row
    mov w21, #0
2:  ldr x0, [x19], #SE_SIZE
    cbz x0, 3f
    add w21, w21, #1
    bl _ent_find
    cmp w0, #256
    b.hs 2b
    strb w21, [x20, w0, uxtw]
    b 2b
3:  ADR x20, rd_types
    CSTR x0, "minecraft:player"
    bl _ent_find
    str w0, [x20, #RT_PLAYER]
    CSTR x0, "minecraft:mannequin"
    bl _ent_find
    str w0, [x20, #RT_MANNEQUIN]
    CSTR x0, "minecraft:happy_ghast"
    bl _ent_find
    str w0, [x20, #RT_GHAST]
    mov w0, #2
    CSTR x1, "minecraft:can_turn_in_boats"
    bl _tag_find
    str w0, [x20, #RT_TURNS]
    LEAVE

; ---------------------------------------------------------------- who sits on what

; Lon(w0 id) -> w0 what it rides, 0 nothing. Leaf, x9 and w10
Lon:
    LDX 9, _ride_list
1:  cbz x9, 2f
    ldr w10, [x9, #RD_WHO]
    cmp w10, w0
    b.eq 3f
    ldr x9, [x9]
    b 1b
2:  mov w0, #0
    ret
3:  ldr w0, [x9, #RD_ON]
    ret
; Lmy_ride() -> w0 what the player rides, 0 nothing. Leaf
Lmy_ride:
    ADR x9, _play_me
    ldr w0, [x9, #PM_ID]
    b Lon
; Lfirst(w0 vehicle) -> w0 who sits in front, 0 nobody. Leaf
Lfirst:
    LDX 9, _ride_list
1:  cbz x9, 2f
    ldp w10, w11, [x9, #RD_WHO]
    ldr x9, [x9]
    cmp w11, w0
    b.ne 1b
    mov w0, w10
    ret
2:  mov w0, #0
    ret
; Lplace(x0 RD*) -> w0 its seat, w1 how many sit there. Leaf
Lplace:
    ldr w12, [x0, #RD_ON]
    mov x13, x0
    mov w0, #0
    mov w1, #0
    LDX 9, _ride_list
1:  cbz x9, 2f
    ldr w10, [x9, #RD_ON]
    cmp x9, x13
    csel w0, w1, w0, eq
    cmp w10, w12
    cinc w1, w1, eq
    ldr x9, [x9]
    b 1b
2:  ret

; Loff(w0 id, w1 1 = who sits on it get off, w2 1 = it gets off)
Loff:
    ENTER
    mov w19, w0
    mov w20, w1
    mov w21, w2
    ADR x22, _ride_list
1:  ldr x0, [x22]
    cbz x0, 5f
    ldp w9, w10, [x0, #RD_WHO]
    cmp w9, w19
    ccmp w21, #0, #4, eq
    b.ne 3f
    cmp w10, w19
    ccmp w20, #0, #4, eq
    b.ne 3f
    mov x22, x0
    b 1b
3:  ldr x9, [x0]
    str x9, [x22]
    bl _rt_free
    b 1b
5:  LEAVE

; Llinks(): the same list for vehicle.s, where the player has another number: it asks there who rides
Llinks:
    ENTER 64
    ADR x19, _veh_ride              ; it stays as it is
    ldp q0, q1, [x19]
    ldp q2, q3, [x19, #32]
    stp q0, q1, [sp]
    stp q2, q3, [sp, #32]
    bl _veh_reset
    ldp q0, q1, [sp]
    ldp q2, q3, [sp, #32]
    stp q0, q1, [x19]
    stp q2, q3, [x19, #32]
    ADR x9, _play_me
    ldr w20, [x9, #PM_ID]
    LDX 21, _ride_list
1:  cbz x21, 2f
    ldp w1, w0, [x21, #RD_WHO]
    MOV32 w9, PLAYER_ID
    cmp w1, w20
    csel w1, w9, w1, eq
    bl _veh_link
    ldr x21, [x21]
    b 1b
2:  LEAVE

; Lchanged(w0 what the player rode before): what follows from another list
Lchanged:
    ENTER
    mov w19, w0
    bl Llinks
    bl Lmy_ride
    mov w20, w0
    ADR x9, _play_me
    cmp w20, #0
    csinv w10, w20, wzr, ne         ; -1: on foot
    str w10, [x9, #PM_VEHICLE]
    cmp w19, w20
    b.eq 9f
    stp wzr, wzr, [x9, #PM_DRIVING] ; and PM_PADDLES. The next tick knows
    cbz w19, 9f
    mov w0, w19
    bl _play_ent
    cbz x0, 1f
    bl Lat_rest
1:  ADR x9, _veh_ride
    stp xzr, xzr, [x9]
    stp xzr, xzr, [x9, #16]
    stp xzr, xzr, [x9, #32]
    stp xzr, xzr, [x9, #48]
9:  LEAVE

; Lat_rest(EN*): nobody steers it from here
Lat_rest:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    stp xzr, xzr, [x19, #EN_VEL]
    str xzr, [x19, #EN_VEL+16]
    bl Lclass
    cmp w0, #VC_BOAT
    b.ne 1f
    str wzr, [x19, #B_DROT]
    str wzr, [x19, #B_KNOWN]
    str wzr, [x19, #B_INPUT]
    b 2f
1:  mov x0, x19
    bl _mount_left
2:  ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; Lclass(x19 EN*) -> w0 VC_* or 0, w1 its _veh_kind. Leaf
Lclass:
    ldr w9, [x19, #EN_TYPE]
    mov w1, #0
    cmp w9, #256
    b.hs 1f
    ADR x10, _veh_kind
    ldr w1, [x10, w9, uxtw #2]
1:  and w0, w1, #VK_CLASS
    ret
; Lmount(x19 EN*) -> w0 its _mount_kind. Leaf
Lmount:
    ldr w9, [x19, #EN_TYPE]
    mov w0, #0
    cmp w9, #256
    b.hs 1f
    ADR x10, _mount_kind
    ldr w0, [x10, w9, uxtw #2]
1:  ret

FN _ride_reset
    ENTER
    ADR x19, _ride_list
1:  ldr x0, [x19]
    cbz x0, 2f
    ldr x9, [x0]
    str x9, [x19]
    bl _rt_free
    b 1b
2:  bl _veh_reset
    ADR x9, _play_me
    stp wzr, wzr, [x9, #PM_DRIVING]
    LEAVE

FN _ride_gone
    ENTER
    mov w19, w0
    bl Lmy_ride
    mov w20, w0
    mov w0, w19
    mov w1, #1
    mov w2, #1
    bl Loff
    mov w0, w20
    bl Lchanged
    LEAVE

; passengers.rs remote_set_passengers. fields: v vehicle, count and bytes of [v]
FN _ride_on_passengers
    ENTER 16
    mov x19, x1
    bl Lids
    ADR x28, _play_me
    bl Lmy_ride
    mov w20, w0
    ldr w22, [x19]
    ldr w9, [x28, #PM_ID]
    cmp w9, w22
    b.eq 1f
    mov w0, w22
    bl _play_ent
    mov x21, x0
    cbz x0, 8f                      ; an unknown vehicle changes nothing
    b 2f
1:  mov x21, #0
2:  mov w0, w22
    mov w1, #1
    mov w2, #0
    bl Loff
    CSTR x0, "v"
    ldr w3, [x19, #8]
    ldp x1, x2, [x19, #16]
    ADR x4, Lsits
    mov x5, x19
    mov x6, #0
    bl _play_each
8:  mov w0, w20
    bl Lchanged
    cbz x21, 9f
    bl Lmy_ride
    cmp w0, w22
    b.ne 9f                         ; not this one
    bl _ent_g_player
    cbz x0, 9f
    mov x23, x0                     ; PL*
    mov x19, x21
    ; AbstractHorse.addPassenger: with every new list the look is the horse's of the last tick
    bl Lmount
    tbz w0, #0, 3f                  ; MK_EQUINE
    ldr s0, [x21, #EN_PHEADYAW]
    fabs s1, s0
    MOV32 w9, 0x7f800000
    fmov s2, w9
    fcmp s1, s2
    b.pl 31f                        ; not finite
    LITS s1, 0x43b40000             ; 360
    bl _fmodf
    str s0, [x23, #PL_YAW]
31: ldr s0, [x21, #EN_PPITCH]
    fcmp s0, s0
    b.vs 3f
    LITS s1, 0x42b40000             ; 90
    fminnm s0, s0, s1
    fneg s1, s1
    fmaxnm s0, s0, s1
    str s0, [x23, #PL_PITCH]
3:  cmp w20, w22
    b.eq 9f                         ; it sat there before
    bl Lclass
    cmp w0, #VC_BOAT
    b.ne 4f
    ldr w9, [x21, #EN_YAW]
    str w9, [x23, #PL_YAW]
4:  mov x0, x21
    bl Lat_rest
    stp xzr, xzr, [x23, #PL_VEL]
    str xzr, [x23, #PL_VEL+16]
    str wzr, [x23, #PL_FALL]
    bl Lonboard
9:  LEAVE

; _ent_g_player() -> x0 PL* of the game, or 0. Leaf
_ent_g_player:
    ADR x9, _ent_g
    ldr x0, [x9, #G_PLAYER]
    ret

; Lsits(fields of the packet, fields, index): one more on it, behind the others
Lsits:
    ENTER
    ldr w19, [x0]                   ; the vehicle
    ldr w20, [x1]
    cmp w19, w20
    b.eq 9f
    ADR x9, _play_me
    ldr w9, [x9, #PM_ID]
    cmp w9, w20
    b.eq 1f
    mov w0, w20
    bl _play_ent
    cbz x0, 9f
1:  mov w0, w19                     ; nobody sits on what sits on them
    mov w21, #64
2:  bl Lon
    cbz w0, 3f
    cmp w0, w20
    b.eq 9f
    subs w21, w21, #1
    b.ne 2b
    b 9f
3:  mov w0, w20
    mov w1, #0
    mov w2, #1
    bl Loff
    mov x0, #RD_SIZE
    bl _rt_alloc
    stp w20, w19, [x0, #RD_WHO]     ; and RD_ON
    ADR x9, _ride_list
4:  ldr x10, [x9]
    cbz x10, 5f
    mov x9, x10
    b 4b
5:  str x0, [x9]
9:  LEAVE

; Lonboard(): "Press Left Shift to Dismount" above the hotbar
Lonboard:
    ENTER 288
    CSTR x0, "mount.onboard"
    bl _lang_get
    cbz x0, 9f
    mov x19, x0
    CSTR x0, "key_key.sneak"
    bl _opt_find
    mov w1, w0
    tbnz w1, #31, 9f
    ADR x9, _ui
    ldr x0, [x9, #UI_OPT]
    cbz x0, 9f
    bl _opt_key
    bl _key_name
    mov x20, x0
    bl _lang_get
    cbnz x0, 3f
    ; no name in the language file: what stands behind the last dot
    mov x9, x20
1:  ldrb w10, [x9], #1
    cbz w10, 2f
    cmp w10, #'.'
    csel x20, x9, x20, eq
    b 1b
2:  ldrb w10, [x20]
    sub w11, w10, #'a'
    cmp w11, #26
    sub w11, w10, #32
    csel w10, w11, w10, lo
    strb w10, [sp, #272]
    strb wzr, [sp, #273]
    ldrb w9, [x20, #1]
    add x0, sp, #272
    cmp w9, #0                      ; one letter: a capital
    csel x0, x0, x20, eq
3:  str x0, [sp, #256]
    mov x0, sp
    mov x1, #256
    mov x2, x19
    add x3, sp, #256
    mov w4, #1
    bl _gui_fmt
    mov x0, sp
    bl _ui_action
9:  LEAVE

; ---------------------------------------------------------------- the player's own tick

; Lmute(w0 1 off, 0 on again): the sounds and effects of what we move here come from the server
Lmute:
    ADR x9, _lvl_hooks + 7*8        ; _lvl_sound, _lvl_event
    ADR x10, rd_hooks
    cbz w0, 1f
    ldp x11, x12, [x9]
    stp x11, x12, [x10]
    stp xzr, xzr, [x9]
    ret
1:  ldp x11, x12, [x10]
    stp x11, x12, [x9]
    ret
.zerofill __DATA,__bss,rd_hooks,16,3

FN _ride_tick
    ENTER
    mov x20, x0
    ADR x27, _veh_ride
    ADR x28, _play_me
    str wzr, [x27, #VR_TURN]
    str wzr, [x27, #VR_BUSY]
    str wzr, [x28, #PM_PADDLES]
    LDW 9, _sv_dead
    cbnz w9, 8f
    bl Lmy_ride
    cbz w0, 8f
    mov w26, w0
    bl _play_ent
    cbz x0, 8f
    mov x19, x0
    bl Lclass
    mov w25, w0
    stp w26, w1, [x27, #VR_ID]      ; and VR_KIND
    ; hearts: of what lives
    ldp s0, s1, [x19, #EN_HEALTH]   ; and EN_MAXHP
    movi d2, #0
    cmp w25, #0
    fcsel s0, s0, s2, eq
    fcsel s1, s1, s2, eq
    stp s0, s1, [x27, #VR_HEALTH]
    bl Ldrives
    mov w24, w0
    str w24, [x28, #PM_DRIVING]
    cmp w25, #VC_BOAT
    b.eq 2f
    cmp w25, #VC_CART
    b.eq 7f                         ; the server moves it with our keys
    bl Lhorse
    b 7f
2:  cbz w24, 3f
    mov w0, #1
    bl Lmute
    mov x0, x19
    mov w1, #1
    bl _veh_boat_move
    ldr w9, [x19, #EN_AGE]          ; _play_tick_entities counts it too
    sub w9, w9, #1
    str w9, [x19, #EN_AGE]
    mov x0, x19
    bl _ent_moved
    mov w0, #0
    bl Lmute
    ldr w9, [x19, #V_BITS]
    ubfx w9, w9, #VB_ROWL, #2
    orr w9, w9, #4
    str w9, [x28, #PM_PADDLES]
    ldr w9, [x20, #PL_INPUT]
    ubfx w10, w9, #2, #2            ; left, right
    and w11, w9, #(IN_FWD | IN_BACK)
    orr w10, w10, w11, lsl #2
    str w10, [x19, #B_INPUT]
    cmp w10, #0
    cset w9, ne
    str w9, [x27, #VR_BUSY]
    b 4f
3:  str wzr, [x19, #B_DROT]
4:  ldr s0, [x20, #PL_YAW]          ; the look turns with it
    ldr s8, [x19, #B_DROT]
    fadd s0, s0, s8
    ldr s1, [x19, #EN_YAW]
    bl _veh_clamp_yaw
    str s0, [x20, #PL_YAW]
    fadd s8, s8, s1
    str s8, [x27, #VR_TURN]
7:  cbz w24, 71f
    mov x0, x19
    bl _play_vehicle_at
71: mov x0, x19
    mov x1, x20
    bl _veh_rider
    mov w0, #1
    LEAVE
8:  str wzr, [x28, #PM_DRIVING]
    mov w0, #0
    LEAVE

; Ldrives(x19 EN*, w25 VC_*, w26 its id) -> w0 1: this client moves it: the player sits in front, of a boat or of a horse
; with a saddle that lives, and it stands on its own feet
Ldrives:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w0, w26
    bl Lon
    cbnz w0, 8f
    mov w0, w26
    bl Lfirst
    ldr w9, [x28, #PM_ID]
    cmp w0, w9
    b.ne 8f
    cmp w25, #VC_BOAT
    b.eq 7f
    bl Lmount
    tbz w0, #0, 8f                  ; MK_EQUINE
    ldr s0, [x19, #EN_HEALTH]
    fcmp s0, #0.0
    b.le 8f
    mov x0, x19
    bl _mount_saddled
    ldp x29, x30, [sp], #16
    ret
7:  mov w0, #1
    ldp x29, x30, [sp], #16
    ret
8:  mov w0, #0
    ldp x29, x30, [sp], #16
    ret

; Lhorse(x19 EN*, x20 PL*, x27 VR*, w24 it is ours to move): remote_vehicles.rs drive_mount and the bar of its jump
Lhorse:
    ENTER
    bl Lmount
    mov w23, w0
    str wzr, [x27, #VR_JUMP]
    str wzr, [x27, #VR_JUMPS]
    tbz w23, #0, 9f
    mov x0, x19
    bl _mount_saddled
    mov w22, w0
    str w22, [x27, #VR_JUMPS]
    cbnz w24, 1f
    mov x0, x19
    bl _mount_left
    b 2f
1:  bl Lgallop
2:  cbz w22, 9f
    ; LocalPlayer.aiStep: the bar fills while the key is held
    ldr w9, [x20, #PL_INPUT]
    ubfx w0, w9, #4, #1             ; IN_JUMP
    bl _mount_charge
    fmov s8, s0
    bl _mount_bar
    str s0, [x27, #VR_JUMP]
    cbz w24, 9f
    ldr x21, [x19, #E_MOUNT]
    fcmp s8, #0.0
    b.le 3f
    LITS s1, 0x42c80000             ; 100: sendRidingJump
    fmul s0, s0, s1
    fcvtms w1, s0
    mov w0, #3
    bl _play_command
    ldr w9, [x21, #MR_FLAGS]        ; onPlayerJump
    orr w9, w9, #MF_SLIDE
    str w9, [x21, #MR_FLAGS]
    str s8, [x21, #MR_JUMP]
    tst w23, #MK_REARS
    b.eq 3f
    mov w9, #20
    str w9, [x19, #U_STAND]
    str wzr, [x19, #U_GRAZING]
3:  ; the keys as LivingEntity.applyInput leaves them, for the next tick
    ldr w9, [x20, #PL_INPUT]
    ubfx w10, w9, #0, #1
    ubfx w11, w9, #1, #1
    sub w10, w10, w11
    ubfx w11, w9, #2, #1
    ubfx w12, w9, #3, #1
    sub w11, w11, w12
    scvtf s0, w10
    scvtf s1, w11
    LITS s2, F_0_98
    LITS s3, 0x3f3504f3             ; 0.70710677: both at once reach 1
    tst w10, #1
    ccmp w11, #0, #4, ne
    fcsel s2, s3, s2, ne
    fmul s0, s0, s2
    fmul s1, s1, s2
    stp s0, s1, [x21, #MR_FWD]
9:  LEAVE

; Lgallop(x19 EN*, x20 PL*): its tick: LivingEntity.aiStep and travelRidden of a horse that this client moves
Lgallop:
    ENTER
    mov w0, #1
    bl Lmute
    mov x0, x19
    bl _mount_rec
    mov x21, x0
    ldp w9, w10, [x20, #PL_YAW]     ; the look of now, the keys of the last tick
    stp w9, w10, [x21, #MR_YAW]
    ldr w9, [x21, #MR_FLAGS]
    tbnz w9, #0, 1f
    orr w9, w9, #MF_RIDER
    str w9, [x21, #MR_FLAGS]
    str xzr, [x21, #MR_FWD]         ; and MR_LEFT: it has none yet
1:  mov x0, x19
    bl _ent_prev
    ldr w9, [x19, #EN_AGE]          ; _play_tick_entities counts it too
    sub w9, w9, #1
    str w9, [x19, #EN_AGE]
    ldr w9, [x19, #EN_HEADYAW]
    str w9, [x19, #EN_PHEADYAW]
    ldr w9, [x19, #EN_BODYYAW]
    str w9, [x19, #EN_PBODYYAW]
    mov x0, x19
    bl _ent_fluids
    LITD d1, Lp003
    movi d2, #0
.irp i, 0, 8, 16
    ldr d0, [x19, #EN_VEL+\i]
    fabs d3, d0
    fcmp d3, d1
    fcsel d0, d2, d0, mi
    str d0, [x19, #EN_VEL+\i]
.endr
    mov x0, x19
    bl _mount_ridden
    ; a fall is the server's: far from the ground nothing here hurts it or tramples a field
    MOV64 x9, 0xc08f400000000000    ; -1000
    str x9, [x19, #EN_FALL]
    mov x0, x19
    bl _ent_travel
    str xzr, [x19, #EN_FALL]
    mov x0, x19
    bl _ent_moved
    bl Lclocks
    mov w0, #0
    bl Lmute
    LEAVE

; Lclocks(x19 EN*): the horse's rearing: from the server on or off, from a jump of ours for 20 ticks
Lclocks:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr w9, [x19, #U_STAND]
    cmp w9, #1
    b.le 1f
    subs w9, w9, #1
    cmp w9, #1
    csel w9, wzr, w9, eq
    str w9, [x19, #U_STAND]
1:  mov x0, x19
    bl _mount_anim
    ldp x29, x30, [sp], #16
    ret

FN _ride_horse_tick
    ldr x9, [x0, #E_MOUNT]
    cbz x9, 1f                      ; no saddle, no rider: entmodel.s takes the flags themselves
    ADR x9, _play_me
    ldp w10, w11, [x9, #PM_VEHICLE] ; and PM_DRIVING
    ldr w12, [x0, #EN_ID]
    cmp w10, w12
    ccmp w11, #0, #4, eq
    b.ne 1f                         ; Lgallop has done it
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl Lclocks
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
1:  ret

FN _ride_saddle
    ENTER
    mov x19, x0
    mov w20, w1
    mov w21, w2
    bl Lmount
    tst w0, #MK_PASSIVE
    b.eq 9f
    mov x0, x19
    bl _mount_rec
    stp w20, w21, [x0, #MR_SADDLE]  ; SK_ITEM, SK_COUNT; without its components
9:  LEAVE

; mobs of all kinds: only what is needed here
FN _ride_attr
    ENTER
    mov x19, x0
    cmp w1, #RA_HEALTH
    b.ne 1f
    ldr s1, [x19, #EN_MAXHP]
    fcmp s1, #0.0
    b.le 9f                         ; not alive
    fcvt s0, d0
    str s0, [x19, #EN_MAXHP]
    LEAVE
1:  mov w20, w1
    bl Lmount
    tst w0, #MK_PASSIVE
    b.eq 9f
    cmp w20, #RA_SPEED
    b.ne 2f
    str d0, [x19, #U_SPEED]
    LEAVE
2:  cmp w20, #RA_JUMP
    b.ne 9f
    str d0, [x19, #U_JUMP]
9:  LEAVE

; ---------------------------------------------------------------- the seats

FN _ride_seat
    ENTER
    mov x20, x0
    bl Lids
    ADR x28, _play_me
    mov w27, #0                     ; rounds: again when a vehicle rides itself, it may have come later in the list
1:  mov w26, #0
    LDX 22, _ride_list
2:  cbz x22, 6f
    ldr w0, [x22, #RD_ON]
    bl _play_ent
    cbz x0, 5f
    mov x19, x0
    ldr w0, [x22, #RD_ON]
    bl Lon
    cmp w0, #0
    csinc w26, w26, wzr, eq
    ldr w0, [x22, #RD_WHO]
    mov x21, #0
    ldr w9, [x28, #PM_ID]
    cmp w0, w9
    b.eq 3f
    bl _play_ent
    cbz x0, 5f
    mov x21, x0
3:  mov x0, x22
    bl Lplace
    mov w23, w0
    mov w24, w1
    bl Lseat
    cbz x21, 4f
    bl Lsit
    b 5f
4:  bl Lsit_us
5:  ldr x22, [x22]
    b 2b
6:  cbz w26, 7f
    add w27, w27, #1
    cmp w27, #4
    b.lo 1b
7:  LDX 22, _ride_list
    mov w9, #1
8:  cbz x22, 9f
    str w9, [x22, #RD_SAT]
    ldr x22, [x22]
    b 8b
9:  LEAVE

; Lsit_us(x20 PL*, x22 RD*, w27 round, d0-d2 the seat). The first time the camera does not travel there
Lsit_us:
    ldr w9, [x22, #RD_SAT]
    ldp d3, d4, [x20, #PL_POS]
    ldr d5, [x20, #PL_POS+16]
    cbnz w9, 1f
    fmov d3, d0
    fmov d4, d1
    fmov d5, d2
    b 2f
1:  cbnz w27, 3f
2:  stp d3, d4, [x20, #PL_PREV]
    str d5, [x20, #PL_PREV+16]
3:  stp d0, d1, [x20, #PL_POS]
    str d2, [x20, #PL_POS+16]
    ADR x9, _veh_ride
    stp d0, d1, [x9, #VR_SEAT]
    str d2, [x9, #VR_SEAT+16]
    stp xzr, xzr, [x20, #PL_VEL]
    str xzr, [x20, #PL_VEL+16]
    str wzr, [x20, #PL_FALL]
    ret

; Lsit(x19 vehicle, x21 rider, x22 RD*, w23 its seat, w24 of how many, d0-d2)
Lsit:
    ENTER
    stp d0, d1, [x21, #EN_POS]
    str d2, [x21, #EN_POS+16]
    ldr w9, [x22, #RD_SAT]
    cbnz w9, 1f
    stp d0, d1, [x21, #EN_PREV]
    str d2, [x21, #EN_PREV+16]
1:  mov x0, x21
    bl Lavatar
    cbnz w0, 8f                     ; players look where they look
    bl Lclass
    mov w25, w1
    cmp w0, #VC_CART
    b.eq 8f
    cmp w0, #VC_BOAT
    b.eq 2f
    ldr s0, [x19, #EN_MAXHP]        ; Mob.rideTick: its body stands as that of what it rides
    fcmp s0, #0.0
    b.le 8f
    ldr w9, [x19, #EN_BODYYAW]
    ldr w10, [x19, #EN_PBODYYAW]
    b 6f
2:  ADR x9, rd_types
    ldr w0, [x9, #RT_TURNS]
    ldr w1, [x21, #EN_TYPE]
    bl _tag_has
    cbnz w0, 8f
    ; it turns with the boat; an animal in a full one sits across
    mov w9, #2
    tst w25, #VK_CHEST
    csinc w9, w9, wzr, eq
    movi d8, #0
    cmp w24, w9
    b.ne 3f
    mov x0, x21
    mov x1, x19
    bl _veh_hang
    tbz w0, #0, 3f                  ; RF_ANIMAL
    LITS s8, 0x42b40000             ; 90
    LITS s1, 0x43870000             ; 270
    ldr w9, [x21, #EN_ID]
    tst w9, #1
    fcsel s8, s1, s8, ne
3:  ldr s1, [x19, #EN_PYAW]
    fadd s1, s1, s8
    str s1, [x21, #EN_PYAW]
    ldr s0, [x19, #EN_YAW]
    fadd s0, s0, s8
    str s0, [x21, #EN_YAW]
    fmov w9, s0
    fmov w10, s1
6:  str w9, [x21, #EN_BODYYAW]
    str w10, [x21, #EN_PBODYYAW]
8:  mov x0, x21
    bl _ent_moved
    LEAVE

; Lavatar(x0 EN*) -> w0 1: a player or a mannequin. Leaf
Lavatar:
    ldr w10, [x0, #EN_TYPE]
    ADR x9, rd_types
    ldp w11, w12, [x9, #RT_PLAYER]
    cmp w10, w11
    ccmp w10, w12, #4, ne
    cset w0, eq
    ret

; Lseat(x19 vehicle, x21 rider or 0 for the player, w23 its seat, w24 of how many) -> d0-d2 where its feet are
; Entity.positionRider: the vehicle's point for this seat, turned with it, less how far the rider hangs below
Lseat:
    ENTER 32
    LITD d8, Lp6
    mov w25, #0
    cbz x21, 1f
    mov x0, x21
    bl Lavatar
    cbnz w0, 1f
    mov x0, x21
    mov x1, x19
    bl _veh_hang
    fmov d8, d0
    and w25, w0, #RF_ANIMAL
1:  bl Lclass
    cmp w0, #VC_BOAT
    b.ne 2f
    mov x0, x19
    mov w1, w23
    mov w2, w24
    mov w3, w25
    fmov d0, d8
    bl _veh_boat_seat
    LEAVE
2:  movi d9, #0                     ; x, z of the point; d10 its height
    movi d11, #0
    cmp w0, #VC_CART
    b.ne 3f
    LITSD 10, 0x3e400000            ; 0.1875
    cbz x21, 7f
    mov x0, x21
    bl Lavatar
    cbnz w0, 7f
    mov x0, x19
    mov x1, x21
    bl _veh_cart_seat               ; villagers sit lower; less how far it hangs
    fadd d10, d0, d8
    b 7f
3:  cbnz x21, 4f
    mov x0, x19
    mov x1, sp
    bl _mount_seat                  ; a horse, which rears
    cbz w0, 4f
    ldp d0, d1, [sp]
    ldr d2, [sp, #16]
    LEAVE
4:  ldr w9, [x19, #EN_TYPE]
    ADR x10, rd_types
    ldr w10, [x10, #RT_GHAST]
    cmp w9, w10
    b.eq 6f
    ldr s10, [x19, #EN_HEIGHT]
    fcvt d10, s10
    cmp w9, #256
    b.hs 7f
    ADR x10, rd_row
    ldrb w9, [x10, w9, uxtw]
    cbz w9, 7f
    sub w9, w9, #1
    mov w10, #SE_SIZE
    ADR x11, seats
    umaddl x11, w9, w10, x11
    ldr x9, [x11, #SE_NAME]
    ldrb w12, [x9, #10]             ; "minecraft:camel"
    ldrb w13, [x9, #12]
    sub w12, w12, #'c'
    sub w13, w13, #'m'
    orr w12, w12, w13
    cbz w12, 5f
    ldr w9, [x19, #EN_FLAGS]
    ldp d10, d11, [x11, #SE_Y]
    tst w9, #EF2_BABY
    b.eq 7f
    ldp d0, d1, [x11, #SE_BY]
    fmov d2, #0.5
    fmul d10, d10, d2
    fmul d11, d11, d2
    fcmp d0, #0.0
    fcsel d10, d10, d0, mi
    fcsel d11, d11, d1, mi
    b 7f
5:  ; Camel.getPassengerAttachmentPoint, without the way it sways when it gets up or down
    LITSD 0, 0x3ec00000             ; 0.375
    ldr w9, [x19, #EN_FLAGS]
    fmov d1, #1.0
    LITD d2, Lp6
    tst w9, #EF2_BABY
    fcsel d1, d2, d1, ne
    fmul d0, d0, d1
    fsub d10, d10, d0
    LITSD 11, 0x3f000000            ; 0.5
    cmp w24, #1
    b.ls 51f
    LITSD 0, 0xbf333333             ; -0.7
    cmp w23, #0
    fcsel d11, d11, d0, eq
    cbz w25, 51f
    LITSD 0, 0x3e4ccccd             ; 0.2
    fadd d11, d11, d0
51: fmul d11, d11, d1
    b 7f
6:  mov w9, #3
    cmp w23, w9
    csel w9, w23, w9, lo
    ADR x10, Lghast4
    add x10, x10, w9, uxtw #4
    ldp d9, d11, [x10]
    fmov d10, #4.0
7:  ; Vec3.yRot(-yaw)
    ldr s0, [x19, #EN_YAW]
    fneg s0, s0
    LITS s1, F_RAD
    fmul s0, s0, s1
    fcvt d12, s0
    fmov d0, d12
    bl _jm_cos
    fcvt d13, s0
    fmov d0, d12
    bl _jm_sin
    fcvt d3, s0
    fmul d0, d9, d13
    fmul d1, d11, d3
    fadd d0, d0, d1
    fmul d2, d11, d13
    fmul d1, d9, d3
    fsub d2, d2, d1
    ldp d4, d5, [x19, #EN_POS]
    ldr d6, [x19, #EN_POS+16]
    fadd d0, d4, d0
    fadd d1, d5, d10
    fsub d1, d1, d8
    fadd d2, d6, d2
    LEAVE
