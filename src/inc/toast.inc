; The toasts of the system: _toast_system(w0 SY_*, cstr title, cstr message or 0, w3 SYT_*, w4 colour) in src/toast.s.
; One toast for each: while it is there, new text replaces the old one and its time starts again (SystemToast.addOrUpdate).
.set SY_DOWNLOAD, 0             ; 4 of them: the packs of a server. toast.s asks for these itself
.set SY_LOAD_FAIL, 4            ; resourcePack.load_fail: also asked for
.set SY_LOW_DISK, 5             ; chunk.toast.lowDiskSpace, .description; SYT_LONG
.set SY_CHUNK_LOAD, 6           ; chunk.toast.loadFailure with "[x, z]", chunk.toast.checkLog; red
.set SY_CHUNK_SAVE, 7           ; chunk.toast.saveFailure, the same
.set SY_STORAGE, 8
.set SY_INSECURE, 9             ; multiplayer.unsecureserver.toast.title, multiplayer.unsecureserver.toast; SYT_LONG
.set SY_NARRATOR, 10
.set SY_WORLD, 11               ; selectWorld.edit.backupCreated and the like
.set SY_N, 12                   ; in the order they take their places
.set SYT_SHORT, 5000            ; ms
.set SYT_LONG, 10000
.set SY_YELLOW, 0xff00ffff      ; colours of the GUI: alpha, blue, green, red
.set SY_RED, 0xff5555ff
