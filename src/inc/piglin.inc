; What a piglin, a piglin brute or a hoglin remembers: the layout that piglin.s (its mind) and pigtrade.s (gold, its
; pack and its trades) share. Ported from reference/horizon crates/horizon-client/src/mobs/piglin.rs, Memories.
; The record is found through EN_PIGLIN of the mob, its index + 1. It holds as long as PR_EN, PR_ID and PR_TYPE fit.
.ifndef PIGLIN_INC
.set PIGLIN_INC, 1
.set EN_PIGLIN, 312     ; u32, the last word of EN_DATA0
.set PR_EN, 0           ; EN*
.set PR_ID, 8           ; i32 its EN_ID and
.set PR_TYPE, 12        ; u32 EN_TYPE
.set PR_KIND, 16        ; u32 PK_*
.set PR_ACT, 20         ; u32 PA_* it was in after its last turn
.set PR_SENSE, 24       ; i32 turns until it looks around, and until it asks who hurt it
.set PR_HURTIN, 28
.set PR_ANGER, 32       ; i32 ticks left of its anger at PR_ANGRY
.set PR_UNIV, 36        ; i32 ticks left of UNIVERSAL_ANGER
.set PR_ANGRY, 40       ; WH
.set PR_HUNT, 56        ; i64 HUNTED_RECENTLY: ticks left, -1 none, the largest number for ever
.set PR_AVOID, 64       ; WH whom it runs from, valid while PR_AVOIDTTL > 0
.set PR_AVOIDAT, 80     ; f64[3] where that one was last
.set PR_AVOIDTTL, 104   ; i32 turns left + 1
.set PR_HURT, 108       ; u32 HURT_BY: hit within the last 40 ticks
.set PR_HITSTOP, 112    ; u32 a hit ended the admiring: no trade
.set PR_LOVED, 116      ; u32 it sees a player that holds gold
.set PR_GOLDLESS, 120   ; i32 PV_ID + 1 of the player without gold that it may attack, 0 none
.set PR_NPIG, 124       ; i32 adult piglins (and brutes) it sees, adult hoglins
.set PR_NHOG, 128
.set PR_NNEAR, 132      ; u32 entries of PR_NEAR and PR_ADULTS
.set PR_NADULT, 136
.set PR_HASREP, 140     ; u32 PR_REP is the nearest block it cannot stand
.set PR_REP, 144        ; i32[3]
.set PR_HURTSEEN, 156   ; i32 AI_HURTBYAGE of the hit it answered last
.set PR_NEARPIG, 160    ; WH the nearest adult piglin a hoglin sees
.set PR_ZOMB, 176       ; WH zombified piglin or zoglin
.set PR_NEMESIS, 192    ; WH wither skeleton or wither
.set PR_BABYHOG, 208    ; WH
.set PR_BREED, 224      ; WH a hoglin's partner
.set PR_CANT, 240       ; i64 CANT_REACH_WALK_TARGET_SINCE + 1, 0 none
.set PR_RIDE, 248       ; WH what a baby wants to ride, valid while PR_RIDETTL > 0
.set PR_RIDETTL, 264    ; i32 turns left + 1
.set PR_RIDEWAIT, 268   ; i32
.set PR_RIDEAIM, 272    ; i32[3] block it walks to, valid with PR_RIDEAIMED
.set PR_RIDEAIMED, 284
.set PR_POINT, 288      ; f64[3] where a wanted item lies, valid with PR_HASPOINT
.set PR_HASPOINT, 312
.set PR_PACIFIED, 316   ; i32 hoglin: ticks
.set PR_HOME, 320       ; i32[3] brute: where it lives. Piglin: where it celebrates. Valid with PR_HASHOME
.set PR_HASHOME, 332    ; u32 0 none; a brute's: 1 + the LVL_DIM it is in
.set PR_CELEB, 336      ; i32 ticks of celebration left
.set PR_DANCE, 340      ; u32
.set PR_SEENADM, 344    ; i32 ticks left of ADMIRING_ITEM for an item that lies there
.set PR_REACHT, 348     ; i32 TIME_TRYING_TO_REACH_ADMIRE_ITEM + 1, 0 none
.set PR_WALKOFF, 352    ; i32 ticks left of DISABLE_WALK_TO_ADMIRE_ITEM
.set PR_ADMOFF, 356     ; i32 of ADMIRING_DISABLED
.set PR_ATE, 360        ; i32 of ATE_RECENTLY
.set PR_USING, 364      ; i32 ticks left that it admires what its other hand holds
.set PR_TURN, 368       ; i32 EN_AGE + 1 of its last turn
.set PR_NRET, 372       ; u32 entries of PR_RET
.set PR_RET, 376        ; {WH, f64[3]}[RET_CAP] whom others told it to run from
.set RET_CAP, 4
.set RET_SIZE, 40
.set PR_GUARDED, 536    ; u32 what a save says of its anger: 0 nothing, 1 no more, 2 PR_UUID
.set PR_UUID, 544       ; u64[2] of the player, as in EN_UUID
.set PR_PACK, 560       ; SK[PACK_SLOTS]
.set PACK_SLOTS, 8
.set PR_NEAR, 816       ; i32[ID_CAP] ids of the adult piglins and brutes around it, nearest first
.set PR_ADULTS, 1072    ; i32[ID_CAP] of its own adults that it sees
.set ID_CAP, 64
.set PR_FORCED, 1328    ; i32 hoglin: ticks that feeding took off its childhood
.set PR_FED, 1332       ; u32 hoglin: the player's food made it fall in love
.set PR_SIZE, 1344
.set PR_COUNT, 1024     ; records

.set PK_PIGLIN, 1
.set PK_BRUTE, 2
.set PK_HOGLIN, 3
.set PK_ZPIGLIN, 4      ; the others only as somebody they meet
.set PK_ZOGLIN, 5
.set PK_WITHERSKEL, 6
.set PK_WITHER, 7
.set PK_GHAST, 8
.set PA_IDLE, 0
.set PA_FIGHT, 1
.set PA_AVOID, 2
.set PA_ADMIRE, 3
.set PA_CELEBRATE, 4
.set PA_RIDE, 5
.set ADMIRE_TICKS, 119
.endif
