; Resource packs of a server, src/srvpack.s
.ifndef SRVPACK_INC
.set SRVPACK_INC, 1
; ServerboundResourcePackPacket.Action
.set SRA_LOADED, 0
.set SRA_DECLINED, 1
.set SRA_FAILED_DOWNLOAD, 2
.set SRA_ACCEPTED, 3
.set SRA_DOWNLOADED, 4
.set SRA_INVALID_URL, 5
.set SRA_FAILED_RELOAD, 6
.set SRA_DISCARDED, 7
; What _srp_ask gives
.set SRQ_REQUIRED, 0        ; u32: multiplayer.requiredTexturePrompt.*, gui.proceed and menu.disconnect; else
                            ; multiplayer.texturePrompt.*, gui.yes and gui.no
.set SRQ_COUNT, 4           ; u32 packs
.set SRQ_LEN, 8             ; u64 bytes of the server's text, 0 = none (else multiplayer.texturePrompt.serverPrompt)
.set SRQ_SIZE, 16
; What _srp_progress gives
.set SRG_BYTES, 0           ; i64 bytes of this pack, -1 before the server answers
.set SRG_BYTES_ALL, 8       ; i64 its size, -1 when the server does not say
.set SRG_COUNT, 16          ; u32 the pack that is being fetched, from 1
.set SRG_TOTAL, 20          ; u32
.set SRG_FAILED, 24         ; u32
.set SRG_STATE, 28          ; u32 SRGS_*
.set SRG_NO, 32             ; u32
.set SRG_SIZE, 40
.set SRGS_LOADING, 1        ; download.pack.title count total; .progress.percent or .progress.bytes
.set SRGS_DONE, 2           ; hide the toast
.set SRGS_FAILED, 3         ; download.pack.failed failed total
.endif
