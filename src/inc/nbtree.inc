; Layouts of src/nbtree.s
; NT: one value
.set NT_TYPE, 0              ; u32 tag type
.set NT_N, 4                 ; u32 bytes of a string, elements, entries
.set NT_V, 8                 ; whole numbers as i64, a float's 32 or a double's 64 bits, the bytes of a string (NBT's UTF-8), or
                             ; NT*[]: elements of a list or array, entries of a compound in the order of their keys
.set NT_CAP, 16              ; u32 room in NT*[]
.set NT_KL, 20               ; u32 bytes of its key
.set NT_KEY, 24              ; not NUL-terminated
.set NT_SIZE, 32

; NE: why a path failed: a translation key and up to two arguments
.set NE_KEY, 0
.set NE_N, 8                 ; u32
.set NE_KIND, 12             ; u32 0 = cstr, 1 = i64
.set NE_A, 16
.set NE_B, 24
.set NE_SIZE, 32

; how _nt_text prints
.set NP_PRETTY, 1            ; coloured, with spaces and in the order of Java's hash map; without it: sorted, short
.set NP_BLOCK, 2             ; it is all of a block entity, whose id and place were written last
