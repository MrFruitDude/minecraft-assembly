; recreate.inc: RC, the choices of a world that Create New World starts from (recreate.s, screens.s)
.set RC_MODE, 0                     ; u32 as CW_MODE: 0 survival 1 hardcore 2 creative
.set RC_DIFF, 4                     ; u32 0 peaceful .. 3 hard
.set RC_CHEATS, 8                   ; u32 0 or 1
.set RC_TYPE, 12                    ; u32 as CW_TYPE
.set RC_STRUCT, 16                  ; u32
.set RC_BONUS, 20                   ; u32
.set RC_SEED, 24                    ; cstr, decimal
.set RC_NAME, 48                    ; cstr
.set RC_SIZE, 48+1024
