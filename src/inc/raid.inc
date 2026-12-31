; Raids: the records raid.s, raiders.s and the tests share. Owner: raids. See the head of raid.s.
.ifndef RAID_INC
.set RAID_INC, 1

; RD, one raid
.set RD_ID, 0
.set RD_STARTED, 4
.set RD_ACTIVE, 8
.set RD_OMEN, 12
.set RD_TICKS, 16           ; i64
.set RD_GROUPS, 24          ; waves that have come
.set RD_COOLDOWN, 28
.set RD_POST, 32
.set RD_HEALTH, 36          ; f32, of the whole wave
.set RD_COUNT, 40           ; waves without the bonus
.set RD_STATUS, 44          ; RS_*
.set RD_CENTER, 48          ; i32[3]
.set RD_CELEB, 60
.set RD_SPAWN, 64           ; i32[3], where the next wave comes, when RD_HASSPAWN
.set RD_HASSPAWN, 76
.set RD_BNAME, 80           ; the bar: BN_*
.set RD_BCOUNT, 84          ; raiders left, for BN_LEFT
.set RD_BPROG, 88           ; f32, may be NaN
.set RD_BVIS, 92
.set RD_NPLAY, 96           ; who sees the bar
.set RD_FIRST, 100          ; 1: the first player of the level does
.set RD_HEROES, 104         ; i32[4][], in the order they joined
.set RD_NHERO, 112
.set RD_HCAP, 116
.set RD_RNG, 120            ; LR
.set RD_NLEAD, 152
.set RD_LEAD, 160           ; {i32 wave, u32 entity}[RD_MAXLEAD]
.set RD_MAXLEAD, 16
.set RD_PLAYERS, 288        ; 16 bytes of UUID each
.set RD_MAXPLAY, 8
.set RD_SIZE, 416
.set RS_ONGOING, 0
.set RS_VICTORY, 1
.set RS_LOSS, 2
.set RS_STOPPED, 3
.set BN_RAID, 0
.set BN_LEFT, 1
.set BN_VICTORY, 2
.set BN_DEFEAT, 3

; RR, the raids of a level
.set RR_LIST, 0             ; RD*[], as they came
.set RR_N, 8
.set RR_CAP, 12
.set RR_NEXT, 16
.set RR_TICK, 20
.set RR_DIRTY, 24
.set RR_TN, 28              ; the size of the table
.set RR_KEYS, 32            ; i32[], its keys, 0 = free
.set RR_TSIZE, 40           ; keys in it
.set RR_NULL, 44            ; 1: key 0 is in it
.set RR_ACTS, 48            ; AC[] of the last _raid_run
.set RR_NACT, 56
.set RR_ACAP, 60
.set RR_ORD, 64             ; RD*[], in the order Java visits them
.set RR_SIZE, 72

; AC, what the game has to do after _raid_run
.set AC_KIND, 0
.set AC_RAID, 4
.set AC_A, 8                ; SPAWN and HORN: x, y, z in A, B, C
.set AC_B, 12
.set AC_C, 16
.set AC_D, 20
.set AC_SEED, 24            ; i64
.set AC_SIZE, 32
.set ACK_SPAWN, 1           ; D the wave, SEED (w) how many ACK_UNIT follow
.set ACK_UNIT, 2            ; A RT_*, B 1 = the leader, C RT_* of the rider or -1
.set ACK_HORN, 3
.set ACK_REMOVE, 4          ; A the entity
.set ACK_OUTSIDE, 5         ; A the entity, B its ticks outside
.set ACK_VICTORY, 6         ; A the amplifier of Hero of the Village
.set RT_VINDICATOR, 0
.set RT_EVOKER, 1
.set RT_PILLAGER, 2
.set RT_WITCH, 3
.set RT_RAVAGER, 4

; RI, a raider as the game reports it
.set RI_ID, 0
.set RI_WAVE, 4
.set RI_HEALTH, 8
.set RI_POS, 12             ; i32[3]
.set RI_AGE, 24
.set RI_NOACTION, 28
.set RI_OUTSIDE, 32
.set RI_FLAGS, 36           ; RIF_*
.set RI_SIZE, 40
.set RIF_REMOVED, 1
.set RIF_OTHERDIM, 2
.set RIF_INLEVEL, 4
.set RIF_LEADER, 8
.set RI_MAX, 256            ; raiders of one raid

; RP, a player
.set RP_UUID, 0
.set RP_POS, 16
.set RP_BLOCK, 40
.set RP_ALIVE, 52
.set RP_SIZE, 56

; RL, what the rules ask of the level. Every function gets RL_CTX in x0.
.set RL_CTX, 0
.set RL_DIFF, 8
.set RL_NPLAY, 12
.set RL_PLAYERS, 16         ; RP[]
.set RL_CHUNK, 24           ; (w1 x, w2 z) -> 1 loaded
.set RL_CHUNKS, 32          ; (w1 x0, w2 z0, w3 x1, w4 z1) -> 1 all loaded
.set RL_SECT, 40            ; (w1 x, w2 y, w3 z) -> sections to the next village, 0..7
.set RL_SURF, 48            ; (w1 x, w2 z) -> y of WORLD_SURFACE
.set RL_TICKING, 56         ; (w1 x, w2 y, w3 z) -> 1 entities tick there
.set RL_RAVAGER, 64         ; (w1 x, w2 y, w3 z) -> 1 a ravager may spawn there
.set RL_MEMBERS, 72         ; (w1 raid, x2 RI out[], w3 cap) -> n
.set RL_SIZE, 80
.endif
