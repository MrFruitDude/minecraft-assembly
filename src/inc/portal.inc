; Where a portal leads (portal.s)
.ifndef PORTAL_INC
.set PORTAL_INC, 1
; PT: somebody's way through a portal, made while the dimension he leaves is still there
.set PT_DIM, 0          ; u32 where it leads, as LVL_DIM
.set PT_AXIS, 4         ; u32 1: the portal he went into runs along x, 0: along z
.set PT_AT, 8           ; i32[3] about where he arrives: his own place with the other scale, inside the border
.set PT_FLAGS, 20       ; u32 PTF_*
.set PT_OFF, 24         ; f64[3] his place in the portal: right and up 0..1, forward in blocks
.set PT_W, 48           ; f32 his box
.set PT_H, 52
.set PT_SIZE, 64
.set PTF_END, 1         ; through an End portal: PT_AT is the place itself
.set PTF_ENTRY, 2       ; into the End from elsewhere
.set PTF_OWN, 4         ; of the player only: PT_AT is his bed, anchor or /spawnpoint
.set PTF_GATE, 8        ; through an End gateway, within this dimension. The player: gateway.s knows where to. An ender pearl, with PTF_END:
                        ; PT_AT is the gateway's exit
.set PTF_ONTO, 32       ; with PTF_GATE, a pearl's: the gateway's ExactTeleport
.set PTF_EXACT, 16      ; with PTF_END, not the player's: its compound has the place and the way it looks already (_dim_send)
; RC: the largest rectangle of portal blocks around one of them
.set RC_POS, 0          ; i32[3] its lowest corner
.set RC_W, 12           ; i32 blocks along its axis
.set RC_H, 16           ; i32
.set RC_AXIS, 20        ; u32 1 = x, 0 = z
.set RC_SIZE, 24

.set DTK_PORTAL, 3        ; DT_KIND: through a Nether portal or one of the End's, to where _port_centre and _port_arrive say
.set TKK_PORTAL, 1        ; kinds of ticket (ticket.s): TicketType.PORTAL, ENDER_PEARL
.set TKK_PEARL, 2
.set TKK_WAIT, 3          ; ours: somebody on the way needs these chunks (portalent.s)
.set TKL_ENTITY, 31       ; levels of a chunk: up to here its entities tick, its blocks, it is loaded
.set TKL_BLOCK, 32
.set TKL_FULL, 33
.set PT_MAXLIST, 65536  ; most portal blocks a search looks at
.endif
