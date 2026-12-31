; Tests of src/options.s. Expected values come from crates/horizon-core/src/java_number.rs (its tests),
; from the table and the tests of options_file.rs, from keybinds.rs and gamerules.rs, or are worked out
; by hand from the codecs there.
.include "test.inc"
.macro TS text
    .section __TEXT,__cstring,cstring_literals
Lts\@:  .asciz "\text"
    .section __DATA,__const
    .quad Lts\@
.endm
.section __DATA,__const
.p2align 3
Lfloats:
    .quad 0x00000001
    TS "1.4E-45"
    .quad 0x00000002
    TS "2.8E-45"
    .quad 0x00000007
    TS "9.8E-45"
    .quad 0x007fffff
    TS "1.1754942E-38"
    .quad 0x00800000
    TS "1.1754944E-38"
    .quad 0x00800001
    TS "1.1754945E-38"
    .quad 0x39800000
    TS "2.4414062E-4"
    .quad 0x44a45900
    TS "1314.7812"
    .quad 0x48116728
    TS "148892.62"
    .quad 0x4a000001
    TS "2097152.2"
    .quad 0x7f7fffff
    TS "3.4028235E38"
    .quad 0x3e19999a
    TS "0.15"
    .quad 0x501502f9
    TS "1.0E10"
    .quad 0x7f800000
    TS "Infinity"
Lfloats_e:
.p2align 3
Ldoubles:
    .quad 0x0000000000000001
    TS "4.9E-324"
    .quad 0x0000000000000002
    TS "9.9E-324"
    .quad 0x0000000000000014
    TS "9.9E-323"
    .quad 0x000fffffffffffff
    TS "2.225073858507201E-308"
    .quad 0x0010000000000000
    TS "2.2250738585072014E-308"
    .quad 0x0010000000000001
    TS "2.225073858507202E-308"
    .quad 0x3fefffffffffffff
    TS "0.9999999999999999"
    .quad 0x3ff0000000000001
    TS "1.0000000000000002"
    .quad 0x3e60000000000000
    TS "2.9802322387695312E-8"
    .quad 0x43000ef8712fe8d2
    TS "5.650074801267462E14"
    .quad 0x4310000000000001
    TS "1.1258999068426242E15"
    .quad 0x7fefffffffffffff
    TS "1.7976931348623157E308"
    .quad 0x3ff0000000000000
    TS "1.0"
    .quad 0x3fe0000000000000
    TS "0.5"
    .quad 0x3f1a36e2eb1c432d
    TS "1.0E-4"
    .quad 0x3f50624dd2f1a9fc
    TS "0.001"
    .quad 0x4132d68700000000
    TS "1234567.0"
    .quad 0x41678c29c0000000
    TS "1.2345678E7"
    .quad 0x4059000000000000
    TS "100.0"
    .quad 0xc004000000000000
    TS "-2.5"
    .quad 0x8000000000000000
    TS "-0.0"
    .quad 0xfff0000000000000
    TS "-Infinity"
    .quad 0x7ff8000000000000
    TS "NaN"
Ldoubles_e:
Lfixed:
    .quad 0x3ff2000000000000, 2
    TS "1.13"
    .quad 0x3ff0147ae147ae14, 2
    TS "1.01"
    .quad 0x8000000000000000, 1
    TS "-0.0"
    .quad 0xc2d6bcc41e900008, 2
    TS "-100000000000000.12"
    .quad 0x42d6bcc41e900018, 2
    TS "100000000000000.38"
    .quad 0x4023fd70a3d70a3d, 2
    TS "10.00"
    .quad 0x408f3fffffca501b, 6
    TS "1000.000000"
    .quad 0x3e9ad7f29abcaf48, 6
    TS "0.000000"
    .quad 0xbfe0000000000000, 6
    TS "-0.500000"
    .quad 0x4004000000000000, 0
    TS "3"
    .quad 0x4415af1d78b58c40, 1
    TS "100000000000000000000.0"
    .quad 0x4028b0fcc5b8dc55, 6
    TS "12.345679"
    .quad 0x01a56e1fc2f8f359, 6
    TS "0.000000"
Lfixed_e:
; key, text in the file, text after a load and a save
Lrows:
    TS "fov"
    TS "0.5"
    TS "0.5"
    TS "fov"
    TS "1.5"
    TS "0.0"
    TS "fov"
    TS "true"
    TS "0.0"
    TS "fov"
    TS "-1"
    TS "-1.0"
    TS "gamma"
    TS "true"
    TS "1.0"
    TS "gamma"
    TS "1.5"
    TS "0.5"
    TS "gamma"
    TS "-0.0"
    TS "0.5"
    TS "gamma"
    TS "1e0"
    TS "1.0"
    TS "gamma"
    TS "2.5e-1"
    TS "0.25"
    TS "gamma"
    TS "/* c */ 0.75"
    TS "0.75"
    TS "gamma"
    TS ".75"
    TS "0.5"
    TS "gamma"
    TS ""
    TS "0.5"
    TS "gamma"
    TS ")]}"
    TS "0.5"
    TS "renderDistance"
    TS "129"
    TS "12"
    TS "renderDistance"
    TS "1"
    TS "12"
    TS "renderDistance"
    TS "13.7"
    TS "13"
    TS "renderDistance"
    TS "2e1"
    TS "20"
    TS "renderDistance"
    TS "128"
    TS "128"
    TS "renderDistance"
    TS "4294967326"
    TS "30"
    TS "maxFps"
    TS "255"
    TS "250"
    TS "maxFps"
    TS "9"
    TS "120"
    TS "maxFps"
    TS "261"
    TS "120"
    TS "maxFps"
    TS "10"
    TS "10"
    TS "particles"
    TS "-1"
    TS "2"
    TS "particles"
    TS "5"
    TS "2"
    TS "particles"
    TS "4"
    TS "1"
    TS "renderClouds"
    TS "true"
    TS "\"true\""
    TS "renderClouds"
    TS "false"
    TS "\"false\""
    TS "renderClouds"
    TS "\"fast\""
    TS "\"fast\""
    TS "renderClouds"
    TS "\"fancy\""
    TS "\"true\""
    TS "renderClouds"
    TS "FALSE"
    TS "\"false\""
    TS "mainHand"
    TS "left"
    TS "\"left\""
    TS "mainHand"
    TS "'left'"
    TS "\"left\""
    TS "mainHand"
    TS "up"
    TS "\"right\""
    TS "darknessEffectScale"
    TS "0.5"
    TS "0.5"
    TS "darknessEffectScale"
    TS "false"
    TS "0.0"
    TS "fovEffectScale"
    TS "0.25"
    TS "0.25"
    TS "fovEffectScale"
    TS "true"
    TS "1.0"
    TS "chatDelay"
    TS "1.25"
    TS "1.2"
    TS "chatDelay"
    TS "7"
    TS "0.0"
    TS "entityDistanceScaling"
    TS "0.5"
    TS "0.5"
    TS "entityDistanceScaling"
    TS "0.8"
    TS "0.75"
    TS "mouseWheelSensitivity"
    TS "0.5"
    TS "0.4897788193684462"
    TS "mouseWheelSensitivity"
    TS "5"
    TS "4.897788193684462"
    TS "mouseWheelSensitivity"
    TS "11"
    TS "1.0"
    TS "guiScale"
    TS "-1"
    TS "0"
    TS "guiScale"
    TS "3"
    TS "3"
    TS "guiScale"
    TS "2147483647"
    TS "2147483646"
    TS "debugGuiScale"
    TS "-1"
    TS "-1"
    TS "debugGuiScale"
    TS "-2"
    TS "0"
    TS "hideServerAddress"
    TS "True"
    TS "false"
    TS "hideServerAddress"
    TS "true"
    TS "true"
    TS "overrideWidth"
    TS "+3"
    TS "3"
    TS "overrideWidth"
    TS "abc"
    TS "0"
    TS "overrideWidth"
    TS "2147483648"
    TS "0"
    TS "overrideWidth"
    TS "-007"
    TS "-7"
    TS "tutorialStep"
    TS "abc"
    TS "none"
    TS "tutorialStep"
    TS "find_tree"
    TS "find_tree"
    TS "lang"
    TS "a:b:c"
    TS "a:b:c"
    TS "lastServer"
    TS " x "
    TS " x "
    TS "key_key.jump"
    TS "key.keyboard.4"
    TS "key.keyboard.4"
    TS "key_key.jump"
    TS "key.keyboard.007"
    TS "key.keyboard.d"
    TS "key_key.jump"
    TS "key.keyboard.+4"
    TS "key.keyboard.a"
    TS "key_key.jump"
    TS "key.keyboard.-5"
    TS "key.keyboard.-5"
    TS "key_key.jump"
    TS "key.mouse.9"
    TS "key.mouse.9"
    TS "key_key.jump"
    TS "key.mouse.3"
    TS "key.mouse.right"
    TS "key_key.jump"
    TS "w"
    TS "key.keyboard.unknown"
    TS "key_key.jump"
    TS ""
    TS "key.keyboard.unknown"
    TS "key_key.jump"
    TS "key.keyboard.2147483648"
    TS "key.keyboard.unknown"
    TS "key_key.jump"
    TS "key.keyboardX5"
    TS "key.keyboard.b"
    TS "key_key.jump"
    TS "key.mouse.left"
    TS "key.mouse.left"
    TS "key_key.jump"
    TS "key.keyboard."
    TS "key.keyboard.unknown"
    TS "key_key.jump"
    TS "key.keyboard.99999"
    TS "key.keyboard.99999"
    TS "soundDevice"
    TS "\"a<b\""
    TS "\"a\\u003cb\""
    TS "soundDevice"
    TS "\"t\\u0041\\t\\u00e9\""
    TS "\"tA\\té\""
    TS "soundDevice"
    TS "\"\\ud83d\\ude00\""
    TS "\"😀\""
    TS "soundDevice"
    TS "5"
    TS "\"\""
    TS "resourcePacks"
    TS "[\"vanilla\",\"file/x.zip\"]"
    TS "[\"vanilla\",\"file/x.zip\"]"
    TS "resourcePacks"
    TS "[\"a<b>&='\"]"
    TS "[\"a\\u003cb\\u003e\\u0026\\u003d\\u0027\"]"
    TS "resourcePacks"
    TS "[]"
    TS "[]"
    TS "resourcePacks"
    TS "null"
    TS "[]"
    TS "soundCategory_voice"
    TS "0.3"
    TS "0.3"
    TS "modelPart_hat"
    TS "false"
    TS "false"
    TS "horizonAllowModScreenReplacement"
    TS "false"
    TS "false"
Lrows_e:
.section __TEXT,__const
Ldefault_file:
    .ascii "version:5141\n"
    .ascii "ao:true\n"
    .ascii "biomeBlendRadius:2\n"
    .ascii "chunkSectionFadeInTime:0.75\n"
    .ascii "cutoutLeaves:true\n"
    .ascii "enableVsync:true\n"
    .ascii "entityDistanceScaling:1.0\n"
    .ascii "entityShadows:true\n"
    .ascii "forceUnicodeFont:false\n"
    .ascii "japaneseGlyphVariants:false\n"
    .ascii "fov:0.0\n"
    .ascii "fovEffectScale:1.0\n"
    .ascii "darknessEffectScale:1.0\n"
    .ascii "glintSpeed:0.5\n"
    .ascii "glintStrength:0.75\n"
    .ascii "preferredGraphicsBackend:\"default\"\n"
    .ascii "preferDXGIPresent:false\n"
    .ascii "graphicsPreset:\"fancy\"\n"
    .ascii "prioritizeChunkUpdates:0\n"
    .ascii "fullscreen:false\n"
    .ascii "exclusiveFullscreen:false\n"
    .ascii "macFullscreenMenuVisibility:false\n"
    .ascii "gamma:0.5\n"
    .ascii "guiScale:0\n"
    .ascii "debugGuiScale:0\n"
    .ascii "maxAnisotropyBit:2\n"
    .ascii "textureFiltering:0\n"
    .ascii "maxFps:120\n"
    .ascii "improvedFog:true\n"
    .ascii "improvedTransparency:false\n"
    .ascii "inactivityFpsLimit:\"afk\"\n"
    .ascii "mipmapLevels:4\n"
    .ascii "narrator:0\n"
    .ascii "particles:0\n"
    .ascii "reducedDebugInfo:false\n"
    .ascii "renderClouds:\"true\"\n"
    .ascii "cloudRange:128\n"
    .ascii "renderDistance:12\n"
    .ascii "simulationDistance:12\n"
    .ascii "screenEffectScale:1.0\n"
    .ascii "soundDevice:\"\"\n"
    .ascii "vignette:true\n"
    .ascii "weatherRadius:10\n"
    .ascii "autoJump:false\n"
    .ascii "rotateWithMinecart:false\n"
    .ascii "operatorItemsTab:false\n"
    .ascii "autoSuggestions:true\n"
    .ascii "chatColors:true\n"
    .ascii "chatLinks:true\n"
    .ascii "chatLinksPrompt:true\n"
    .ascii "discrete_mouse_scroll:false\n"
    .ascii "invertXMouse:false\n"
    .ascii "invertYMouse:false\n"
    .ascii "realmsNotifications:true\n"
    .ascii "showSubtitles:false\n"
    .ascii "directionalAudio:false\n"
    .ascii "bobView:true\n"
    .ascii "toggleCrouch:false\n"
    .ascii "toggleSprint:false\n"
    .ascii "toggleAttack:false\n"
    .ascii "toggleUse:false\n"
    .ascii "sprintWindow:7\n"
    .ascii "darkMojangStudiosBackground:false\n"
    .ascii "hideLightningFlashes:false\n"
    .ascii "hideSplashTexts:false\n"
    .ascii "mouseSensitivity:0.5\n"
    .ascii "damageTiltStrength:1.0\n"
    .ascii "highContrast:false\n"
    .ascii "highContrastBlockOutline:false\n"
    .ascii "narratorHotkey:true\n"
    .ascii "resourcePacks:[]\n"
    .ascii "incompatibleResourcePacks:[]\n"
    .ascii "lastServer:\n"
    .ascii "lang:en_us\n"
    .ascii "chatVisibility:0\n"
    .ascii "chatOpacity:1.0\n"
    .ascii "chatLineSpacing:0.0\n"
    .ascii "textBackgroundOpacity:0.5\n"
    .ascii "backgroundForChatOnly:true\n"
    .ascii "hideServerAddress:false\n"
    .ascii "advancedItemTooltips:false\n"
    .ascii "pauseOnLostFocus:true\n"
    .ascii "overrideWidth:0\n"
    .ascii "overrideHeight:0\n"
    .ascii "chatHeightFocused:1.0\n"
    .ascii "chatDelay:0.0\n"
    .ascii "chatHeightUnfocused:0.4375\n"
    .ascii "chatScale:1.0\n"
    .ascii "chatWidth:1.0\n"
    .ascii "notificationDisplayTime:1.0\n"
    .ascii "useNativeTransport:true\n"
    .ascii "mainHand:\"right\"\n"
    .ascii "attackIndicator:1\n"
    .ascii "tutorialStep:movement\n"
    .ascii "mouseWheelSensitivity:1.0\n"
    .ascii "allowCursorChanges:true\n"
    .ascii "quitShortcuts:true\n"
    .ascii "ctrlClickEmulatesRightClick:false\n"
    .ascii "glDebugVerbosity:1\n"
    .ascii "skipMultiplayerWarning:false\n"
    .ascii "hideMatchedNames:true\n"
    .ascii "joinedFirstServer:false\n"
    .ascii "syncChunkWrites:false\n"
    .ascii "showAutosaveIndicator:true\n"
    .ascii "allowServerListing:true\n"
    .ascii "inGameNotification:false\n"
    .ascii "sharePresence:\"all\"\n"
    .ascii "onlyShowSecureChat:false\n"
    .ascii "saveChatDrafts:false\n"
    .ascii "panoramaScrollSpeed:1.0\n"
    .ascii "telemetryOptInExtra:false\n"
    .ascii "onboardAccessibility:true\n"
    .ascii "menuBackgroundBlurriness:5\n"
    .ascii "startedCleanly:true\n"
    .ascii "musicToast:\"never\"\n"
    .ascii "musicFrequency:\"DEFAULT\"\n"
    .ascii "key_key.attack:key.mouse.left\n"
    .ascii "key_key.use:key.mouse.right\n"
    .ascii "key_key.forward:key.keyboard.w\n"
    .ascii "key_key.left:key.keyboard.a\n"
    .ascii "key_key.back:key.keyboard.s\n"
    .ascii "key_key.right:key.keyboard.d\n"
    .ascii "key_key.jump:key.keyboard.space\n"
    .ascii "key_key.sneak:key.keyboard.left.shift\n"
    .ascii "key_key.sprint:key.keyboard.left.control\n"
    .ascii "key_key.drop:key.keyboard.q\n"
    .ascii "key_key.inventory:key.keyboard.e\n"
    .ascii "key_key.chat:key.keyboard.t\n"
    .ascii "key_key.playerlist:key.keyboard.tab\n"
    .ascii "key_key.pickItem:key.mouse.middle\n"
    .ascii "key_key.command:key.keyboard.slash\n"
    .ascii "key_key.friends:key.keyboard.o\n"
    .ascii "key_key.otherPlayers:key.keyboard.p\n"
    .ascii "key_key.toggleGui:key.keyboard.f1\n"
    .ascii "key_key.toggleSpectatorShaderEffects:key.keyboard.f4\n"
    .ascii "key_key.screenshot:key.keyboard.f2\n"
    .ascii "key_key.togglePerspective:key.keyboard.f5\n"
    .ascii "key_key.smoothCamera:key.keyboard.unknown\n"
    .ascii "key_key.fullscreen:key.keyboard.f11\n"
    .ascii "key_key.spectatorOutlines:key.keyboard.unknown\n"
    .ascii "key_key.spectatorHotbar:key.mouse.middle\n"
    .ascii "key_key.swapOffhand:key.keyboard.f\n"
    .ascii "key_key.repeatRecipeOrTrade:key.keyboard.r\n"
    .ascii "key_key.saveToolbarActivator:key.keyboard.c\n"
    .ascii "key_key.loadToolbarActivator:key.keyboard.x\n"
    .ascii "key_key.advancements:key.keyboard.l\n"
    .ascii "key_key.quickActions:key.keyboard.g\n"
    .ascii "key_key.debug.overlay:key.keyboard.f3\n"
    .ascii "key_key.debug.modifier:key.keyboard.f3\n"
    .ascii "key_key.hotbar.1:key.keyboard.1\n"
    .ascii "key_key.hotbar.2:key.keyboard.2\n"
    .ascii "key_key.hotbar.3:key.keyboard.3\n"
    .ascii "key_key.hotbar.4:key.keyboard.4\n"
    .ascii "key_key.hotbar.5:key.keyboard.5\n"
    .ascii "key_key.hotbar.6:key.keyboard.6\n"
    .ascii "key_key.hotbar.7:key.keyboard.7\n"
    .ascii "key_key.hotbar.8:key.keyboard.8\n"
    .ascii "key_key.hotbar.9:key.keyboard.9\n"
    .ascii "key_key.debug.reloadChunk:key.keyboard.a\n"
    .ascii "key_key.debug.showHitboxes:key.keyboard.b\n"
    .ascii "key_key.debug.clearChat:key.keyboard.d\n"
    .ascii "key_key.debug.crash:key.keyboard.c\n"
    .ascii "key_key.debug.showChunkBorders:key.keyboard.g\n"
    .ascii "key_key.debug.showAdvancedTooltips:key.keyboard.h\n"
    .ascii "key_key.debug.copyRecreateCommand:key.keyboard.i\n"
    .ascii "key_key.debug.spectate:key.keyboard.n\n"
    .ascii "key_key.debug.switchGameMode:key.keyboard.f4\n"
    .ascii "key_key.debug.debugOptions:key.keyboard.f6\n"
    .ascii "key_key.debug.focusPause:key.keyboard.p\n"
    .ascii "key_key.debug.dumpDynamicTextures:key.keyboard.s\n"
    .ascii "key_key.debug.reloadResourcePacks:key.keyboard.t\n"
    .ascii "key_key.debug.profiling:key.keyboard.l\n"
    .ascii "key_key.debug.copyLocation:key.keyboard.c\n"
    .ascii "key_key.debug.dumpVersion:key.keyboard.v\n"
    .ascii "key_key.debug.profilingChart:key.keyboard.1\n"
    .ascii "key_key.debug.fpsCharts:key.keyboard.2\n"
    .ascii "key_key.debug.networkCharts:key.keyboard.3\n"
    .ascii "key_key.debug.lightmapTexture:key.keyboard.4\n"
    .ascii "key_key.debug.improvedTransparency:key.keyboard.x\n"
    .ascii "soundCategory_master:1.0\n"
    .ascii "soundCategory_music:1.0\n"
    .ascii "soundCategory_record:1.0\n"
    .ascii "soundCategory_weather:1.0\n"
    .ascii "soundCategory_block:1.0\n"
    .ascii "soundCategory_hostile:1.0\n"
    .ascii "soundCategory_neutral:1.0\n"
    .ascii "soundCategory_player:1.0\n"
    .ascii "soundCategory_ambient:1.0\n"
    .ascii "soundCategory_voice:1.0\n"
    .ascii "soundCategory_ui:1.0\n"
    .ascii "modelPart_cape:true\n"
    .ascii "modelPart_jacket:true\n"
    .ascii "modelPart_left_sleeve:true\n"
    .ascii "modelPart_right_sleeve:true\n"
    .ascii "modelPart_left_pants_leg:true\n"
    .ascii "modelPart_right_pants_leg:true\n"
    .ascii "modelPart_hat:true\n"
    .byte 0
.text

; Lline(x0 text, x1 key, x2 out[512]) -> x0 1 and the value of "\nkey:" in out, or 0
Lline:
    ENTER 128
    mov x19, x0
    mov x20, x2
    stp x1, xzr, [sp]
    add x0, sp, #16
    mov x1, #100
    CSTR x2, "\n%s:"
    bl _snprintf
    mov x0, x19
    add x1, sp, #16
    bl _strstr
    cbz x0, 9f
    mov x19, x0
    add x0, sp, #16
    bl _strlen
    add x19, x19, x0
1:  ldrb w9, [x19], #1
    cmp w9, #10
    csel w9, wzr, w9, eq
    strb w9, [x20], #1
    cbnz w9, 1b
    mov x0, #1
9:  LEAVE

.macro EQZ r
    cmp \r, #0
    cset x0, eq
.endm
; x0 = whether option \key of x19 is int \v
.macro INTIS key, v
    CSTR x0, "\key"
    bl _opt_find
    mov x1, x0
    mov x0, x19
    bl _opt_i
    cmp x0, #\v
    cset x0, eq
.endm
; set_text on x19: result to x0
.macro SETT key, text
    CSTR x0, "\key"
    bl _opt_find
    mov x1, x0
    mov x0, x19
    CSTR x2, "\text"
    CKCALL _opt_set_text
.endm
.macro CODE name, v
    CSTR x0, "\name"
    CKCALL _key_code
    cmp w0, #\v
    cset x0, eq
    CHECK "key code \name", #0
.endm

; Compare every cached binding with the old read path, including keys without a Mac code.
Lcheck_codes:
    ENTER
    mov x19, x0
    bl _key_count
    mov w20, w0
    mov w21, #0
1:  mov w0, w21
    bl _key_opt
    mov w22, w0
    mov w1, w22
    mov x0, x19
    bl _opt_s
    bl _key_code
    mov w23, w0
    mov x0, x19
    mov w1, w22
    CKCALL _opt_key
    cmp w0, w23
    cset x0, eq
    CHECK "bound code matches its name", x21
    add w21, w21, #1
    cmp w21, w20
    b.lo 1b
    LEAVE

FN _main
    ENTER 1040
    ; ---- numbers
    mov x21, #0
1:  adrp x20, Lfloats@PAGE
    add x20, x20, Lfloats@PAGEOFF
    add x20, x20, x21, lsl #4
    ldr s0, [x20]
    mov x0, sp
    CKCALL _num_ftoa
    mov x22, x0
    mov x0, sp
    ldr x1, [x20, #8]
    bl _strcmp
    EQZ w0
    CHECK "Float.toString", x21
    mov x0, sp
    bl _strlen
    cmp x0, x22
    cset x0, eq
    CHECK "Float.toString length", x21
    add x21, x21, #1
    cmp x21, #(Lfloats_e - Lfloats) / 16
    b.lo 1b
    mov x21, #0
2:  adrp x20, Ldoubles@PAGE
    add x20, x20, Ldoubles@PAGEOFF
    add x20, x20, x21, lsl #4
    ldr d0, [x20]
    mov x0, sp
    CKCALL _num_dtoa
    mov x0, sp
    ldr x1, [x20, #8]
    bl _strcmp
    EQZ w0
    CHECK "Double.toString", x21
    add x21, x21, #1
    cmp x21, #(Ldoubles_e - Ldoubles) / 16
    b.lo 2b
    ; every random double survives a round trip and is no longer than 17 digits
    mov x21, #0
    MOV64 x22, 0x9e3779b97f4a7c15
3:  mul x23, x22, x22
    add x22, x22, x23, lsl #1
    add x22, x22, #1
    ror x22, x22, #23
    fmov d8, x22
    fcmp d8, d8
    b.vs 31f
    fmov d0, d8
    mov x0, sp
    bl _num_dtoa
    mov x0, sp
    mov x1, #0
    bl _strtod
    fcmp d0, d8
    cset x0, eq
    CHECK "a double round trips", x21
31: add x21, x21, #1
    mov w9, #20000
    cmp x21, x9
    b.lo 3b
    mov x21, #0
4:  adrp x20, Lfixed@PAGE
    add x20, x20, Lfixed@PAGEOFF
    mov x9, #24
    madd x20, x21, x9, x20
    ldr d0, [x20]
    ldr w1, [x20, #8]
    mov x0, sp
    CKCALL _num_fixed
    mov x0, sp
    ldr x1, [x20, #16]
    bl _strcmp
    EQZ w0
    CHECK "String.format %.Nf", x21
    add x21, x21, #1
    cmp x21, #(Lfixed_e - Lfixed) / 24
    b.lo 4b

    ; ---- the default file, byte for byte
    CKCALL _opt_new
    mov x19, x0
    mov x0, x19
    add x1, sp, #1024
    CKCALL _opt_text
    mov x20, x0
    adrp x1, Ldefault_file@PAGE
    add x1, x1, Ldefault_file@PAGEOFF
    bl _strcmp
    EQZ w0
    CHECK "the default options.txt", #0
    mov x0, x20
    bl _strlen
    ldr x9, [sp, #1024]
    cmp x0, x9
    cset x0, eq
    CHECK "its length", #0
    mov x0, x20
    bl _free
    CKCALL _opt_count
    mov w22, w0
    mov w21, #0
5:  mov x0, x19
    mov w1, w21
    CKCALL _opt_is_default
    uxtw x0, w0
    CHECK "a default is a default", x21
    mov w0, w21
    CKCALL _opt_name
    CKCALL _opt_find
    cmp x0, x21
    cset x0, eq
    CHECK "name and index agree", x21
    add w21, w21, #1
    cmp w21, w22
    b.lo 5b

    mov x0, x19
    bl Lcheck_codes

    ; ---- loads: what the codecs make of one value
    mov x21, #0
6:  adrp x20, Lrows@PAGE
    add x20, x20, Lrows@PAGEOFF
    mov x9, #24
    madd x20, x21, x9, x20
    ldp x9, x10, [x20]
    sub sp, sp, #16
    stp x9, x10, [sp]
    add x0, sp, #16
    mov x1, #1000
    CSTR x2, "version:5141\n%s:%s\n"
    bl _snprintf
    add sp, sp, #16
    mov x2, x0
    mov x1, sp
    mov x0, x19
    CKCALL _opt_parse
    mov x0, x19
    mov x1, #0
    bl _opt_text
    mov x23, x0
    ldr x1, [x20]
    mov x2, sp
    bl Lline
    cbz x0, 61f
    mov x0, sp
    ldr x1, [x20, #16]
    bl _strcmp
    EQZ w0
61: CHECK "load and save of one option", x21
    mov x0, x23
    bl _free
    add x21, x21, #1
    cmp x21, #(Lrows_e - Lrows) / 24
    b.lo 6b
    ; a syntax error ends the load: values before it stay, those after keep their defaults
    CSTR x1, "gamma:0.25\nmusicFrequency:\"FREQUENT\"\nmouseSensitivity:\"open\n"
    mov x0, x1
    mov x20, x1
    bl _strlen
    mov x2, x0
    mov x1, x20
    mov x0, x19
    CKCALL _opt_parse
    INTIS "musicFrequency", 0
    CHECK "nothing after a syntax error", #0
    CSTR x0, "gamma"
    bl _opt_find
    mov x1, x0
    mov x0, x19
    CKCALL _opt_d
    fmov d1, #0.25
    fcmp d0, d1
    cset x0, eq
    CHECK "values before a syntax error", #0
    ; the last of a repeated key counts, \r ends a line, a line without a colon is skipped
    CSTR x20, "guiScale:1\rnonsense\r\nguiScale:4\nfullscreenResolution:1x2@3\nwasm.compile_timeout_secs:120"
    mov x0, x20
    bl _strlen
    mov x2, x0
    mov x1, x20
    mov x0, x19
    bl _opt_parse
    INTIS "guiScale", 4
    CHECK "repeated key", #0
    mov x0, x19
    mov x1, #0
    bl _opt_text
    mov x20, x0
    CSTR x1, "\nfullscreenResolution:1x2@3\n"
    bl _strstr
    cmp x0, #0
    cset x0, ne
    CHECK "fullscreenResolution is kept", #0
    mov x0, x20
    CSTR x1, "version:5141\nwasm.compile_timeout_secs:120\nao:true\n"
    mov x2, #50
    bl _strncmp
    EQZ w0
    CHECK "the wasm setting is kept in second place", #0
    mov x0, x20
    bl _free

    ; ---- control_tests::sets_valid_values_and_refuses_others
    mov x0, x19
    mov x1, sp
    mov x2, #0
    bl _opt_parse
    SETT "fov", "90"
    EQZ w0
    CHECK "fov 90", #0
    SETT "fov", "200"
    cmn w0, #1
    cset x0, eq
    CHECK "fov 200 is refused", #0
    INTIS "fov", 90
    CHECK "a refused value changes nothing", #0
    SETT "renderClouds", "fast"
    INTIS "renderClouds", 1
    CHECK "clouds fast", #0
    SETT "renderClouds", "fancy"
    cmn w0, #1
    cset x0, eq
    CHECK "clouds fancy is refused", #0
    SETT "maxFps", "125"
    INTIS "maxFps", 120
    CHECK "maxFps in steps of 10", #0
    SETT "maxFps", "261"
    cmn w0, #1
    cset x0, eq
    CHECK "maxFps 261 is refused", #0
    SETT "guiScale", "-1"
    cmn w0, #1
    cset x0, eq
    CHECK "a negative GUI scale is refused", #0
    SETT "key_key.jump", "jump"
    cmn w0, #1
    cset x0, eq
    CHECK "no such key", #0
    SETT "key_key.jump", "key.keyboard.j"
    EQZ w0
    CHECK "rebinding", #0
    CSTR x0, "key_key.jump"
    bl _opt_find
    mov x1, x0
    mov x0, x19
    CKCALL _opt_key
    cmp w0, #0x26
    cset x0, eq
    CHECK "J is kVK_ANSI_J", #0
    ; A rejected edit must preserve J. Change the first and last bindings too.
    SETT "key_key.jump", "jump"
    SETT "key_key.attack", "key.mouse.32"
    SETT "key_key.debug.improvedTransparency", "key.keyboard.unknown"
    mov x0, x19
    bl Lcheck_codes
    CSTR x0, "key_key.attack"
    bl _opt_find
    mov w1, w0
    mov x0, x19
    CKCALL _opt_reset
    mov x0, x19
    bl Lcheck_codes
    SETT "gamma", "1.5"
    cmn w0, #1
    cset x0, eq
    CHECK "gamma 1.5 is refused", #0
    SETT "gamma", "0x1"
    cmn w0, #1
    cset x0, eq
    CHECK "no hex numbers", #0
    SETT "gamma", "nan"
    cmn w0, #1
    cset x0, eq
    CHECK "no NaN", #0
    CSTR x0, "nope"
    CKCALL _opt_find
    cmn x0, #1
    cset x0, eq
    CHECK "unknown option", #0
    ; typed set: out of range goes back to the default
    CSTR x0, "renderDistance"
    bl _opt_find
    mov x20, x0
    mov x0, x19
    mov w1, w20
    mov x2, #32
    CKCALL _opt_set_i
    cmp x0, #1
    cset x0, eq
    CHECK "typed set", #0
    INTIS "renderDistance", 32
    CHECK "typed set value", #0
    mov x0, x19
    mov w1, w20
    mov x2, #1000
    CKCALL _opt_set_i
    EQZ x0
    CHECK "typed set out of range", #0
    INTIS "renderDistance", 12
    CHECK "back to the default", #0

    ; ---- key bindings. forward is on W; inventory joins it
    CKCALL _key_count
    cmp w0, #63
    cset x0, eq
    CHECK "63 mappings", #0
    SETT "key_key.inventory", "key.keyboard.w"
    CSTR x0, "key_key.forward"
    bl _opt_find
    mov w1, w0
    mov x0, x19
    mov x2, sp
    mov w3, #8
    CKCALL _opt_conflicts
    mov w20, w0
    CSTR x0, "key_key.inventory"
    bl _opt_find
    ldr w9, [sp]
    cmp w9, w0
    ccmp w20, #1, #0, eq
    cset x0, eq
    CHECK "inventory conflicts with forward", #0
    ; swapping hotbar and debug keys share keys by default, which is no conflict
    CSTR x0, "key_key.debug.overlay"
    bl _opt_find
    mov w1, w0
    mov x0, x19
    mov x2, sp
    mov w3, #8
    CKCALL _opt_conflicts
    EQZ w0
    CHECK "defaults that share a key do not conflict", #0
    CODE "key.keyboard.w", 0x0d
    CODE "key.keyboard.space", 0x31
    CODE "key.keyboard.left.shift", 0x38
    CODE "key.keyboard.f3", 0x63
    CODE "key.keyboard.escape", 0x35
    CODE "key.mouse.left", 256
    CODE "key.mouse.right", 257
    CODE "key.mouse.middle", 258
    CODE "key.mouse.4", 259
    CODE "key.keyboard.unknown", -1
    CODE "key.keyboard.find", -1
    ; code to name and back
    mov w21, #0
7:  mov w0, w21
    CKCALL _key_name
    mov x20, x0
    bl _key_code
    cmp w0, w21
    b.eq 71f
    mov x0, x20
    CSTR x1, "key.keyboard.unknown"
    bl _strcmp
71: cmp w0, #0
    ccmp w0, w21, #4, ne
    cset x0, eq
    CHECK "code to name and back", x21
    add w21, w21, #1
    cmp w21, #270
    b.lo 7b
    mov w0, #1
    CKCALL _key_opt
    bl _opt_name
    CSTR x1, "key_key.use"
    bl _strcmp
    EQZ w0
    CHECK "second mapping", #0
    mov w0, #1
    mov x1, sp
    add x2, sp, #8
    CKCALL _key_info
    ldr x0, [sp]
    CSTR x1, "key.use"
    bl _strcmp
    mov w20, w0
    ldr x0, [sp, #8]
    CSTR x1, "gameplay"
    bl _strcmp
    orr w0, w0, w20
    EQZ w0
    CHECK "its name and category", #0

    ; ---- save and load
    CSTR x0, "build/t_options/data"
    bl _rt_mkdirs
    mov x0, x19
    CSTR x1, "build/t_options/data/options.txt"
    CKCALL _opt_save
    EQZ w0
    CHECK "save", #0
    CKCALL _opt_new
    mov x20, x0
    CSTR x1, "build/t_options/data/options.txt"
    CKCALL _opt_load
    EQZ w0
    CHECK "load", #0
    mov x0, x20
    bl Lcheck_codes
    mov x0, x19
    mov x1, #0
    bl _opt_text
    mov x21, x0
    mov x0, x20
    mov x1, #0
    bl _opt_text
    mov x1, x21
    bl _strcmp
    EQZ w0
    CHECK "the same after a round trip", #0
    ; Reset one profile without changing the keys of the other.
    mov x0, x20
    mov x1, sp
    mov x2, #0
    CKCALL _opt_parse
    mov x0, x20
    bl Lcheck_codes
    mov x0, x19
    bl Lcheck_codes
    mov x0, x20
    CSTR x1, "build/t_options/data/none.txt"
    CKCALL _opt_load
    cmn w0, #1
    cset x0, eq
    CHECK "a missing file", #0
    ; never in the player's Minecraft folder
    CSTR x0, "build/t_options/minecraft"
    bl _rt_mkdirs
    mov x0, x20
    CSTR x1, "build/t_options/minecraft/options.txt"
    CKCALL _opt_save
    mov w21, w0
    CSTR x0, "build/t_options/minecraft/options.txt"
    mov w1, #0
    bl _access
    cmn w0, #1
    ccmn w21, #1, #0, eq
    cset x0, eq
    CHECK "a Minecraft folder is refused", #0
    mov x0, x20
    CKCALL _opt_free
    mov x0, x19
    CKCALL _opt_free

    ; ---- game rules
    CKCALL _rule_count
    cmp w0, #58
    cset x0, eq
    CHECK "58 rules", #0
    mov x0, sp
    CKCALL _rules_init
    CSTR x0, "minecraft:random_tick_speed"
    CKCALL _rule_find
    mov x20, x0
    CSTR x0, "random_tick_speed"
    CKCALL _rule_find
    cmp x0, x20
    ldr w9, [sp, x20, lsl #2]
    ccmp w9, #3, #0, eq
    cset x0, eq
    CHECK "randomTickSpeed is 3", #0
    mov x0, sp
    mov w1, w20
    mov x2, #-1
    CKCALL _rule_set
    cmn w0, #1
    ldr w9, [sp, x20, lsl #2]
    ccmp w9, #3, #0, eq
    cset x0, eq
    CHECK "below the minimum", #0
    mov x0, sp
    mov w1, w20
    mov x2, #100
    CKCALL _rule_set
    ldr w9, [sp, x20, lsl #2]
    cmp w9, #100
    ccmp w0, #0, #0, eq
    cset x0, eq
    CHECK "a rule is set", #0
    CSTR x0, "keep_inventory"
    bl _rule_find
    ldr w9, [sp, x0, lsl #2]
    mov w20, w0
    EQZ w9
    CHECK "keepInventory is off", #0
    mov x0, sp
    mov w1, w20
    mov x2, #2
    bl _rule_set
    cmn w0, #1
    cset x0, eq
    CHECK "a boolean takes 0 and 1", #0
    CSTR x0, "nope"
    CKCALL _rule_find
    cmn x0, #1
    cset x0, eq
    CHECK "no such rule", #0
    CSTR x0, "max_snow_accumulation_height"
    bl _rule_find
    CKCALL _rule_info
    ldr w9, [x0, #28]
    cmp w9, #8
    cset x0, eq
    CHECK "rule bounds", #0
    CSTR x0, "options"
    bl _t_done
    LEAVE
