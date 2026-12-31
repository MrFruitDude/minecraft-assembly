; Records of score.s. Names are UTF-8 cstr. After writing a field of one, call _sb_touch.
.ifndef SCORE_INC
.set SCORE_INC, 1

; what every record that is found by name starts with
.set RN_HASH, 0         ; u32 HashCommon.mix of the name's String.hashCode
.set RN_NAME, 8         ; cstr

; CT: a text component, or a number format
.set CT_TEXT, 0         ; cstr: as text with section-sign codes. In a format the byte 1 stands for the number
.set CT_LEN, 8          ; u32 bytes of CT_DATA
.set CT_KIND, 12        ; u32 CTK_*
.set CT_DATA, 16        ; the tag as in a packet: type byte and payload. CTK_STYLED: the style compound
.set CTK_BLANK, 0       ; formats: the numbers of the packets
.set CTK_STYLED, 1
.set CTK_FIXED, 2
.set CTK_TEXT, 3        ; no format

; TM: a team
.set TM_NAME, RN_NAME
.set TM_COLOR, 16       ; i32 0..15 in the order of the codes, -1 none
.set TM_OPT, 20         ; u32 TMO_*
.set TM_VIS, 24         ; u32 name tags: 0 always, 1 never, 2 hidden from other teams, 3 hidden from its own
.set TM_DVIS, 28        ; u32 death messages, the same
.set TM_COLL, 32        ; u32 0 always, 1 never, 2 pushes other teams, 3 pushes its own
.set TM_TITLE, 40       ; CT*, all three always there
.set TM_PREFIX, 48
.set TM_SUFFIX, 56
.set TM_TAB, 64         ; MB** the buckets of java.util.HashSet, 0 until somebody joins
.set TM_NTAB, 72        ; u32
.set TM_N, 76           ; u32 members
.set TM_SIZE, 80
.set TMO_FRIENDLYFIRE, 1
.set TMO_SEEINVISIBLE, 2

; MB: a member
.set MB_JHASH, 4        ; u32 String.hashCode
.set MB_WHO, RN_NAME
.set MB_TEAM, 16
.set MB_NEXT, 24        ; in its bucket
.set MB_TEXT, 32        ; the name itself

; OB: an objective
.set OB_NAME, RN_NAME
.set OB_CRIT, 16        ; cstr
.set OB_KIND, 24        ; i32 CK_*
.set OB_ID, 28          ; i32 what it counts: block, item, entity type, custom statistic, color
.set OB_TITLE, 32       ; CT*
.set OB_FORMAT, 40      ; CT* or 0
.set OB_RENDER, 48      ; u32 0 integer, 1 hearts
.set OB_AUTO, 52        ; u32 display_auto_update
.set OB_NEXT, 56        ; in the order they were made
.set OB_SIZE, 64

; HO: a score holder
.set HO_WHO, RN_NAME
.set HO_SCORES, 16      ; SC*
.set HO_TEXT, 24
; SC: a score
.set SC_NEXT, 0
.set SC_OBJ, 8
.set SC_DISPLAY, 16     ; CT* or 0
.set SC_FORMAT, 24      ; CT* or 0
.set SC_VALUE, 32       ; i32
.set SC_LOCKED, 36      ; u32
.set SC_SIZE, 40

; criteria
.set CK_NONE, -1        ; nothing counts it
.set CK_DUMMY, 0
.set CK_TRIGGER, 1
.set CK_DEATHS, 2
.set CK_PLAYERKILLS, 3
.set CK_TOTALKILLS, 4
.set CK_HEALTH, 5       ; from here to CK_LEVEL read only
.set CK_FOOD, 6
.set CK_AIR, 7
.set CK_ARMOR, 8
.set CK_XP, 9
.set CK_LEVEL, 10
.set CK_TEAMKILL, 11
.set CK_KILLEDBYTEAM, 12
.set CK_STAT, 16        ; + SBT_*
.set SBT_MINED, 0
.set SBT_CRAFTED, 1
.set SBT_USED, 2
.set SBT_BROKEN, 3
.set SBT_PICKED_UP, 4
.set SBT_DROPPED, 5
.set SBT_KILLED, 6
.set SBT_KILLED_BY, 7
.set SBT_CUSTOM, 8

; display slots
.set DS_LIST, 0
.set DS_SIDEBAR, 1
.set DS_BELOW, 2
.set DS_TEAM, 3         ; + color
.set DS_N, 19

; SBL: a line of the sidebar
.set SBL_NAME, 0        ; cstr
.set SBL_SCORE, 8       ; cstr
.set SBL_VALUE, 16      ; i32
.set SBL_SIZE, 24
.set SBL_MAX, 15

; _sb_next
.set SBN_OBJECTIVES, 0
.set SBN_HOLDERS, 1
.set SBN_TEAMS, 2
.set SBN_LIST, 0        ; the order of getObjectives, listPlayerScores
.set SBN_STREAM, 1      ; the order of saving, getTrackedPlayers and the list of teams
.endif
