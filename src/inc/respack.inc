; Resource packs, src/respack.s
.ifndef RESPACK_INC
.set RESPACK_INC, 1
; What _rp_info gives, valid until the lists change
.set RI_ID, 0               ; cstr: "vanilla", "file/<name>", "programmer_art", "high_contrast", "server/..."
.set RI_TITLE, 8            ; cstr, a translation key with RIF_KEY
.set RI_DESC, 16            ; cstr: JSON of a text component
.set RI_COMPAT, 24          ; u32 RIC_*
.set RI_FLAGS, 28           ; u32 RIF_*
.set RIC_FITS, 0
.set RIC_OLD, 1             ; made for an older version
.set RIC_NEW, 2
.set RIC_UNKNOWN, 3
.set RIF_REQUIRED, 1        ; cannot be taken off
.set RIF_FIXED, 2           ; cannot be moved, nor others past it
.set RIF_SERVER, 4
.set RIF_BUILTIN, 8
.set RIF_KEY, 16
.set RIF_ZIP, 32
.set RP_FORMAT, 104         ; crates/horizon-core/src/version.rs RESOURCE_PACK_FORMAT, minor 0
.set RP_MAXFILE, 0x4000000  ; bytes of one file of a pack
.set RP_SPACES, 64          ; name spaces that are looked at for texts and sounds
.endif
