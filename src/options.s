; options.s: the options file in vanilla's options.txt format, key bindings, game rules and Java's
; number formatting. Follows crates/horizon-client-render/src/options_file.rs and java_text.rs,
; crates/horizon-client-input/src/keybinds.rs and key_names.rs, crates/horizon-client-core/src/
; gamerules.rs, crates/horizon-core/src/java_number.rs.
;
; Options. OPT is opaque. An index comes from _opt_find once, then reads are one load.
;   _opt_new() -> OPT* with defaults, _opt_free(OPT*)
;   _opt_count() -> number of options, _opt_name(w0 idx) -> cstr
;   _opt_find(cstr key) -> idx or -1. A key binding is "key_key.jump"
;   _opt_i(OPT*, w1 idx) -> x0 int, bool or enum index. _opt_d(OPT*, w1 idx) -> d0. _opt_s(OPT*, w1 idx) -> cstr
;   _opt_set_i(OPT*, w1 idx, x2), _opt_set_d(OPT*, w1 idx, d0), _opt_set_s(OPT*, w1 idx, cstr) -> 1, or 0
;       when the value was out of range and the option went back to its default (OptionInstance.set)
;   _opt_set_text(OPT*, w1 idx, cstr) -> 0, or -1 and nothing changed when refused
;   _opt_reset(OPT*, w1 idx), _opt_is_default(OPT*, w1 idx) -> 1/0
;   _opt_parse(OPT*, text, len): defaults, then Options.load on that text
;   _opt_text(OPT*, u64 *len) -> malloc'd text, Options.save
;   _opt_load(OPT*, path) -> 0, or -1 when there is no such file (defaults stay)
;   _opt_save(OPT*, path) -> 0, or -1. Both refuse a path inside the player's Minecraft folder
; Key bindings
;   _key_count() -> mappings, _key_opt(w0 i) -> option index, _key_info(w0 i, cstr *name, cstr *category)
;   _key_code(cstr key name) -> macOS virtual key code, 256 + button (0 left, 1 right, 2 middle), or -1
;   _key_name(w0 code) -> cstr key name, "key.keyboard.unknown" when there is none
;   _opt_key(OPT*, w1 idx) -> _key_code of the bound key
;   _opt_conflicts(OPT*, w1 idx, u32 *out, w3 cap) -> how many other mappings share the key and matter
; Game rules. Values are an array of _rule_count() i32
;   _rule_count(), _rule_find(cstr, with or without minecraft:) -> idx or -1
;   _rule_info(w0 idx) -> RL*: RL_NAME cstr, RL_CAT cstr, RL_TYPE u32 (0 bool, 1 int), RL_DEF, RL_MIN, RL_MAX i32
;   _rules_init(i32 *vals), _rule_set(i32 *vals, w1 idx, x2 value) -> 0, or -1 out of range and unchanged
; Java numbers
;   _num_dtoa(buf[32], d0) -> len Double.toString, _num_ftoa(buf[32], s0) -> len Float.toString
;   _num_fixed(buf[352], d0, w1 decimals up to 17) -> len, String.format("%.Nf"), half up on the shortest decimal
.include "macros.inc"

.set DATA_VERSION, 5141      ; crates/horizon-core/src/version.rs

; OPT
.set OPT_FSRES, 0            ; fullscreenResolution kept as text, or NULL
.set OPT_WASM, 8             ; wasm.compile_timeout_secs likewise
.set OPT_VALS, 16            ; 8 bytes per option: int, double bits or an owned string

; OD: one option
.set OD_NAME, 0
.set OD_KIND, 8
.set OD_N, 12                ; how many ids or names
.set OD_LO, 16
.set OD_HI, 24
.set OD_K, 32
.set OD_DEF, 40
.set OD_IMIN, 48
.set OD_IMAX, 52
.set OD_NAMES, 56            ; names of an enum, or the category of a key mapping
.set OD_SIZE, 64
; Kinds. 1 to 14 are JSON in the file, the rest plain text
.set OK_BOOL, 1
.set OK_INT, 2
.set OK_LAZY, 3
.set OK_SCALED, 4
.set OK_FRAME, 5
.set OK_FOV, 6
.set OK_WHEEL, 7
.set OK_UNIT, 8
.set OK_USQ, 9
.set OK_USQI, 10
.set OK_NAMED, 11
.set OK_ID, 12
.set OK_CLOUDS, 13
.set OK_ANYSTR, 14
.set OK_PBOOL, 15
.set OK_PINT, 16
.set OK_PSTR, 17
.set OK_LIST, 18
.set OK_TUT, 19
.set OK_KEY, 20
.set DBL_KINDS, (1<<OK_SCALED)|(1<<OK_WHEEL)|(1<<OK_UNIT)|(1<<OK_USQ)|(1<<OK_USQI)
.set STR_KINDS, (1<<OK_ANYSTR)|(1<<OK_PSTR)|(1<<OK_LIST)|(1<<OK_KEY)

.set RL_NAME, 0
.set RL_CAT, 8
.set RL_TYPE, 16
.set RL_DEF, 20
.set RL_MIN, 24
.set RL_MAX, 28
.set RL_SIZE, 32

; a pointer to a string in a data table
.macro PS text
    .section __TEXT,__cstring,cstring_literals
Lps\@:  .asciz "\text"
    .section __DATA,__const
    .p2align 3
    .quad Lps\@
.endm
.macro OREC key, kind, n
    PS "\key"
    .long \kind, \n
.endm
.macro OB key, d
    OREC "\key", OK_BOOL, 0
    .quad 0, 0, 0, \d
    .long 0, 1
    .quad 0
.endm
.macro OPB key, d
    OREC "\key", OK_PBOOL, 0
    .quad 0, 0, 0, \d
    .long 0, 1
    .quad 0
.endm
.macro OX key, kind, lo, hi, d
    OREC "\key", \kind, 0
    .quad 0, 0, 0, \d
    .long \lo, \hi
    .quad 0
.endm
.macro OI key, lo, hi, d
    OX "\key", OK_INT, \lo, \hi, \d
.endm
.macro OU key, kind, d
    OREC "\key", \kind, 0
    .double 0.0, 1.0, 1.0, \d
    .long 0, 0
    .quad 0
.endm
.macro OSC key, imin, imax, k, lo, hi, d
    OREC "\key", OK_SCALED, 0
    .double \lo, \hi, \k, \d
    .long \imin, \imax
    .quad 0
.endm
.macro ON key, kind, names, d
    OREC "\key", \kind, (\names\()_n)
    .quad 0, 0, 0, \d
    .long 0, \names\()_n - 1
    .quad \names
.endm
.macro OID key, n, d
    OREC "\key", OK_ID, \n
    .quad 0, 0, 0, \d
    .long 0, \n - 1
    .quad 0
.endm
.macro OS key, kind, d
    OREC "\key", \kind, 0
    .quad 0, 0, 0
    PS "\d"
    .long 0, 0
    .quad 0
.endm
.macro OKEY key, d, cat
    OREC "\key", OK_KEY, 0
    .quad 0, 0, 0
    PS "\d"
    .long 0, 0
    PS "\cat"
.endm
; key name: SDL scancode of InputConstants, macOS virtual key code of HIToolbox/Events.h or -1
.macro KN scan, name, vk
    PS "\name"
    .long \scan, \vk
.endm
.macro RL name, cat, type, def, lo, hi
    PS "\name"
    PS "\cat"
    .long \type, \def, \lo, \hi
.endm
.macro NAMES label, count
    .set \label\()_n, \count
\label:
.endm

.section __DATA,__const
.p2align 3
NAMES Ln_backend, 3
    PS "default"
    PS "opengl"
    PS "vulkan"
NAMES Ln_preset, 4
    PS "fast"
    PS "fancy"
    PS "fabulous"
    PS "custom"
NAMES Ln_inact, 2
    PS "minimized"
    PS "afk"
NAMES Ln_clouds, 3
    PS "false"
    PS "fast"
    PS "true"
NAMES Ln_hand, 2
    PS "left"
    PS "right"
NAMES Ln_presence, 3
    PS "none"
    PS "limited"
    PS "all"
NAMES Ln_toast, 3
    PS "never"
    PS "pause"
    PS "pause_and_toast"
NAMES Ln_freq, 3
    PS "DEFAULT"
    PS "FREQUENT"
    PS "CONSTANT"
NAMES Ln_tut, 6
    PS "movement"
    PS "find_tree"
    PS "punch_tree"
    PS "open_inventory"
    PS "craft_planks"
    PS "none"
; In the order of Options.processOptions, which is also the order of the file
Lod_tab:
    OB "ao", 1
    OI "biomeBlendRadius", 0, 7, 2
    OSC "chunkSectionFadeInTime", 0, 40, 20.0, 0.0, 2.0, 0.75
    OB "cutoutLeaves", 1
    OB "enableVsync", 1
    OSC "entityDistanceScaling", 2, 20, 4.0, 0.5, 5.0, 1.0
    OB "entityShadows", 1
    OB "forceUnicodeFont", 0
    OB "japaneseGlyphVariants", 0
    OX "fov", OK_FOV, 30, 110, 70
    OU "fovEffectScale", OK_USQ, 1.0
    OU "darknessEffectScale", OK_USQI, 1.0
    OU "glintSpeed", OK_UNIT, 0.5
    OU "glintStrength", OK_UNIT, 0.75
    ON "preferredGraphicsBackend", OK_NAMED, Ln_backend, 0
    OB "preferDXGIPresent", 0
    ON "graphicsPreset", OK_NAMED, Ln_preset, 1
    OID "prioritizeChunkUpdates", 3, 0
    OB "fullscreen", 0
    OB "exclusiveFullscreen", 0
    OB "macFullscreenMenuVisibility", 0
    OU "gamma", OK_UNIT, 0.5
    OX "guiScale", OK_LAZY, 0, 2147483646, 0
    OX "debugGuiScale", OK_LAZY, -1, 2147483646, 0
    OI "maxAnisotropyBit", 1, 3, 2
    OID "textureFiltering", 3, 0
    OX "maxFps", OK_FRAME, 10, 260, 120
    OB "improvedFog", 1
    OB "improvedTransparency", 0
    ON "inactivityFpsLimit", OK_NAMED, Ln_inact, 1
    OI "mipmapLevels", 0, 4, 4
    OID "narrator", 4, 0
    OID "particles", 3, 0
    OB "reducedDebugInfo", 0
    ON "renderClouds", OK_CLOUDS, Ln_clouds, 2
    OI "cloudRange", 2, 128, 128
    OI "renderDistance", 2, 128, 12
    OI "simulationDistance", 5, 32, 12
    OU "screenEffectScale", OK_UNIT, 1.0
    OS "soundDevice", OK_ANYSTR, ""
    OB "vignette", 1
    OI "weatherRadius", 3, 10, 10
    OB "autoJump", 0
    OB "rotateWithMinecart", 0
    OB "operatorItemsTab", 0
    OB "autoSuggestions", 1
    OB "chatColors", 1
    OB "chatLinks", 1
    OB "chatLinksPrompt", 1
    OB "discrete_mouse_scroll", 0
    OB "invertXMouse", 0
    OB "invertYMouse", 0
    OB "realmsNotifications", 1
    OB "showSubtitles", 0
    OB "directionalAudio", 0
    OB "bobView", 1
    OB "toggleCrouch", 0
    OB "toggleSprint", 0
    OB "toggleAttack", 0
    OB "toggleUse", 0
    OI "sprintWindow", 0, 10, 7
    OB "darkMojangStudiosBackground", 0
    OB "hideLightningFlashes", 0
    OB "hideSplashTexts", 0
    OB "horizonAllowModScreenReplacement", 1
    OI "horizonWormholeThroat", 1, 3200, 800     ; hundredths of the mouth's radius (wormhole.s)
    OU "mouseSensitivity", OK_UNIT, 0.5
    OU "damageTiltStrength", OK_UNIT, 1.0
    OB "highContrast", 0
    OB "highContrastBlockOutline", 0
    OB "narratorHotkey", 1
    OS "resourcePacks", OK_LIST, "[]"
    OS "incompatibleResourcePacks", OK_LIST, "[]"
    OS "lastServer", OK_PSTR, ""
    OS "lang", OK_PSTR, "en_us"
    OID "chatVisibility", 3, 0
    OU "chatOpacity", OK_UNIT, 1.0
    OU "chatLineSpacing", OK_UNIT, 0.0
    OU "textBackgroundOpacity", OK_UNIT, 0.5
    OB "backgroundForChatOnly", 1
    OPB "hideServerAddress", 0
    OPB "advancedItemTooltips", 0
    OPB "pauseOnLostFocus", 1
    OX "overrideWidth", OK_PINT, 0, 0, 0
    OX "overrideHeight", OK_PINT, 0, 0, 0
    OU "chatHeightFocused", OK_UNIT, 1.0
    OSC "chatDelay", 0, 60, 10.0, 0.0, 6.0, 0.0
    OU "chatHeightUnfocused", OK_UNIT, 0.4375
    OU "chatScale", OK_UNIT, 1.0
    OU "chatWidth", OK_UNIT, 1.0
    OSC "notificationDisplayTime", 5, 100, 10.0, 0.5, 10.0, 1.0
    OPB "useNativeTransport", 1
    ON "mainHand", OK_NAMED, Ln_hand, 1
    OID "attackIndicator", 3, 1
    ON "tutorialStep", OK_TUT, Ln_tut, 0
    OU "mouseWheelSensitivity", OK_WHEEL, 1.0
    OB "allowCursorChanges", 1
    OB "quitShortcuts", 1
    OB "ctrlClickEmulatesRightClick", 0
    OX "glDebugVerbosity", OK_PINT, 0, 0, 1
    OPB "skipMultiplayerWarning", 0
    OB "hideMatchedNames", 1
    OPB "joinedFirstServer", 0
    OPB "syncChunkWrites", 0
    OB "showAutosaveIndicator", 1
    OB "allowServerListing", 1
    OB "inGameNotification", 0
    ON "sharePresence", OK_NAMED, Ln_presence, 2
    OB "onlyShowSecureChat", 0
    OB "saveChatDrafts", 0
    OU "panoramaScrollSpeed", OK_UNIT, 1.0
    OB "telemetryOptInExtra", 0
    OPB "onboardAccessibility", 1
    OI "menuBackgroundBlurriness", 0, 10, 5
    OPB "startedCleanly", 1
    ON "musicToast", OK_NAMED, Ln_toast, 0
    ON "musicFrequency", OK_NAMED, Ln_freq, 0
Lod_keys:
    OKEY "key_key.attack", "key.mouse.left", "gameplay"
    OKEY "key_key.use", "key.mouse.right", "gameplay"
    OKEY "key_key.forward", "key.keyboard.w", "movement"
    OKEY "key_key.left", "key.keyboard.a", "movement"
    OKEY "key_key.back", "key.keyboard.s", "movement"
    OKEY "key_key.right", "key.keyboard.d", "movement"
    OKEY "key_key.jump", "key.keyboard.space", "movement"
    OKEY "key_key.sneak", "key.keyboard.left.shift", "movement"
    OKEY "key_key.sprint", "key.keyboard.left.control", "movement"
    OKEY "key_key.drop", "key.keyboard.q", "inventory"
    OKEY "key_key.inventory", "key.keyboard.e", "inventory"
    OKEY "key_key.chat", "key.keyboard.t", "multiplayer"
    OKEY "key_key.playerlist", "key.keyboard.tab", "multiplayer"
    OKEY "key_key.pickItem", "key.mouse.middle", "gameplay"
    OKEY "key_key.command", "key.keyboard.slash", "multiplayer"
    OKEY "key_key.friends", "key.keyboard.o", "multiplayer"
    OKEY "key_key.otherPlayers", "key.keyboard.p", "multiplayer"
    OKEY "key_key.toggleGui", "key.keyboard.f1", "misc"
    OKEY "key_key.toggleSpectatorShaderEffects", "key.keyboard.f4", "misc"
    OKEY "key_key.screenshot", "key.keyboard.f2", "misc"
    OKEY "key_key.togglePerspective", "key.keyboard.f5", "misc"
    OKEY "key_key.smoothCamera", "key.keyboard.unknown", "misc"
    OKEY "key_key.fullscreen", "key.keyboard.f11", "misc"
    OKEY "key_key.spectatorOutlines", "key.keyboard.unknown", "spectator"
    OKEY "key_key.spectatorHotbar", "key.mouse.middle", "spectator"
    OKEY "key_key.swapOffhand", "key.keyboard.f", "inventory"
    OKEY "key_key.repeatRecipeOrTrade", "key.keyboard.r", "inventory"
    OKEY "key_key.saveToolbarActivator", "key.keyboard.c", "creative"
    OKEY "key_key.loadToolbarActivator", "key.keyboard.x", "creative"
    OKEY "key_key.advancements", "key.keyboard.l", "misc"
    OKEY "key_key.quickActions", "key.keyboard.g", "misc"
    OKEY "key_key.debug.overlay", "key.keyboard.f3", "debug"
    OKEY "key_key.debug.modifier", "key.keyboard.f3", "debug"
    OKEY "key_key.hotbar.1", "key.keyboard.1", "inventory"
    OKEY "key_key.hotbar.2", "key.keyboard.2", "inventory"
    OKEY "key_key.hotbar.3", "key.keyboard.3", "inventory"
    OKEY "key_key.hotbar.4", "key.keyboard.4", "inventory"
    OKEY "key_key.hotbar.5", "key.keyboard.5", "inventory"
    OKEY "key_key.hotbar.6", "key.keyboard.6", "inventory"
    OKEY "key_key.hotbar.7", "key.keyboard.7", "inventory"
    OKEY "key_key.hotbar.8", "key.keyboard.8", "inventory"
    OKEY "key_key.hotbar.9", "key.keyboard.9", "inventory"
    OKEY "key_key.debug.reloadChunk", "key.keyboard.a", "debug"
    OKEY "key_key.debug.showHitboxes", "key.keyboard.b", "debug"
    OKEY "key_key.debug.clearChat", "key.keyboard.d", "debug"
    OKEY "key_key.debug.crash", "key.keyboard.c", "debug"
    OKEY "key_key.debug.showChunkBorders", "key.keyboard.g", "debug"
    OKEY "key_key.debug.showAdvancedTooltips", "key.keyboard.h", "debug"
    OKEY "key_key.debug.copyRecreateCommand", "key.keyboard.i", "debug"
    OKEY "key_key.debug.spectate", "key.keyboard.n", "debug"
    OKEY "key_key.debug.switchGameMode", "key.keyboard.f4", "debug"
    OKEY "key_key.debug.debugOptions", "key.keyboard.f6", "debug"
    OKEY "key_key.debug.focusPause", "key.keyboard.p", "debug"
    OKEY "key_key.debug.dumpDynamicTextures", "key.keyboard.s", "debug"
    OKEY "key_key.debug.reloadResourcePacks", "key.keyboard.t", "debug"
    OKEY "key_key.debug.profiling", "key.keyboard.l", "debug"
    OKEY "key_key.debug.copyLocation", "key.keyboard.c", "debug"
    OKEY "key_key.debug.dumpVersion", "key.keyboard.v", "debug"
    OKEY "key_key.debug.profilingChart", "key.keyboard.1", "debug"
    OKEY "key_key.debug.fpsCharts", "key.keyboard.2", "debug"
    OKEY "key_key.debug.networkCharts", "key.keyboard.3", "debug"
    OKEY "key_key.debug.lightmapTexture", "key.keyboard.4", "debug"
    OKEY "key_key.debug.improvedTransparency", "key.keyboard.x", "debug"
Lod_kend:
    OU "soundCategory_master", OK_UNIT, 1.0
    OU "soundCategory_music", OK_UNIT, 1.0
    OU "soundCategory_record", OK_UNIT, 1.0
    OU "soundCategory_weather", OK_UNIT, 1.0
    OU "soundCategory_block", OK_UNIT, 1.0
    OU "soundCategory_hostile", OK_UNIT, 1.0
    OU "soundCategory_neutral", OK_UNIT, 1.0
    OU "soundCategory_player", OK_UNIT, 1.0
    OU "soundCategory_ambient", OK_UNIT, 1.0
    OU "soundCategory_voice", OK_UNIT, 1.0
    OU "soundCategory_ui", OK_UNIT, 1.0
    OPB "modelPart_cape", 1
    OPB "modelPart_jacket", 1
    OPB "modelPart_left_sleeve", 1
    OPB "modelPart_right_sleeve", 1
    OPB "modelPart_left_pants_leg", 1
    OPB "modelPart_right_pants_leg", 1
    OPB "modelPart_hat", 1
Lod_end:
; Key names of InputConstants 26.3 in table order
Lkn_tab:
    KN 0, "key.keyboard.unknown", -1
    KN 4, "key.keyboard.a", 0x00
    KN 5, "key.keyboard.b", 0x0b
    KN 6, "key.keyboard.c", 0x08
    KN 7, "key.keyboard.d", 0x02
    KN 8, "key.keyboard.e", 0x0e
    KN 9, "key.keyboard.f", 0x03
    KN 10, "key.keyboard.g", 0x05
    KN 11, "key.keyboard.h", 0x04
    KN 12, "key.keyboard.i", 0x22
    KN 13, "key.keyboard.j", 0x26
    KN 14, "key.keyboard.k", 0x28
    KN 15, "key.keyboard.l", 0x25
    KN 16, "key.keyboard.m", 0x2e
    KN 17, "key.keyboard.n", 0x2d
    KN 18, "key.keyboard.o", 0x1f
    KN 19, "key.keyboard.p", 0x23
    KN 20, "key.keyboard.q", 0x0c
    KN 21, "key.keyboard.r", 0x0f
    KN 22, "key.keyboard.s", 0x01
    KN 23, "key.keyboard.t", 0x11
    KN 24, "key.keyboard.u", 0x20
    KN 25, "key.keyboard.v", 0x09
    KN 26, "key.keyboard.w", 0x0d
    KN 27, "key.keyboard.x", 0x07
    KN 28, "key.keyboard.y", 0x10
    KN 29, "key.keyboard.z", 0x06
    KN 30, "key.keyboard.1", 0x12
    KN 31, "key.keyboard.2", 0x13
    KN 32, "key.keyboard.3", 0x14
    KN 33, "key.keyboard.4", 0x15
    KN 34, "key.keyboard.5", 0x17
    KN 35, "key.keyboard.6", 0x16
    KN 36, "key.keyboard.7", 0x1a
    KN 37, "key.keyboard.8", 0x1c
    KN 38, "key.keyboard.9", 0x19
    KN 39, "key.keyboard.0", 0x1d
    KN 40, "key.keyboard.enter", 0x24
    KN 41, "key.keyboard.escape", 0x35
    KN 42, "key.keyboard.backspace", 0x33
    KN 43, "key.keyboard.tab", 0x30
    KN 44, "key.keyboard.space", 0x31
    KN 45, "key.keyboard.minus", 0x1b
    KN 46, "key.keyboard.equal", 0x18
    KN 47, "key.keyboard.left.bracket", 0x21
    KN 48, "key.keyboard.right.bracket", 0x1e
    KN 49, "key.keyboard.backslash", 0x2a
    KN 50, "key.keyboard.world.2", -1
    KN 51, "key.keyboard.semicolon", 0x29
    KN 52, "key.keyboard.apostrophe", 0x27
    KN 53, "key.keyboard.grave.accent", 0x32
    KN 54, "key.keyboard.comma", 0x2b
    KN 55, "key.keyboard.period", 0x2f
    KN 56, "key.keyboard.slash", 0x2c
    KN 57, "key.keyboard.caps.lock", 0x39
    KN 58, "key.keyboard.f1", 0x7a
    KN 59, "key.keyboard.f2", 0x78
    KN 60, "key.keyboard.f3", 0x63
    KN 61, "key.keyboard.f4", 0x76
    KN 62, "key.keyboard.f5", 0x60
    KN 63, "key.keyboard.f6", 0x61
    KN 64, "key.keyboard.f7", 0x62
    KN 65, "key.keyboard.f8", 0x64
    KN 66, "key.keyboard.f9", 0x65
    KN 67, "key.keyboard.f10", 0x6d
    KN 68, "key.keyboard.f11", 0x67
    KN 69, "key.keyboard.f12", 0x6f
    KN 70, "key.keyboard.print.screen", -1
    KN 71, "key.keyboard.scroll.lock", -1
    KN 72, "key.keyboard.pause", -1
    KN 73, "key.keyboard.insert", 0x72
    KN 74, "key.keyboard.home", 0x73
    KN 75, "key.keyboard.page.up", 0x74
    KN 76, "key.keyboard.delete", 0x75
    KN 77, "key.keyboard.end", 0x77
    KN 78, "key.keyboard.page.down", 0x79
    KN 79, "key.keyboard.right", 0x7c
    KN 80, "key.keyboard.left", 0x7b
    KN 81, "key.keyboard.down", 0x7d
    KN 82, "key.keyboard.up", 0x7e
    KN 83, "key.keyboard.num.lock", 0x47
    KN 84, "key.keyboard.keypad.divide", 0x4b
    KN 85, "key.keyboard.keypad.multiply", 0x43
    KN 86, "key.keyboard.keypad.subtract", 0x4e
    KN 87, "key.keyboard.keypad.add", 0x45
    KN 88, "key.keyboard.keypad.enter", 0x4c
    KN 89, "key.keyboard.keypad.1", 0x53
    KN 90, "key.keyboard.keypad.2", 0x54
    KN 91, "key.keyboard.keypad.3", 0x55
    KN 92, "key.keyboard.keypad.4", 0x56
    KN 93, "key.keyboard.keypad.5", 0x57
    KN 94, "key.keyboard.keypad.6", 0x58
    KN 95, "key.keyboard.keypad.7", 0x59
    KN 96, "key.keyboard.keypad.8", 0x5b
    KN 97, "key.keyboard.keypad.9", 0x5c
    KN 98, "key.keyboard.keypad.0", 0x52
    KN 99, "key.keyboard.keypad.period", 0x41
    KN 100, "key.keyboard.world.1", 0x0a
    KN 101, "key.keyboard.application", -1
    KN 102, "key.keyboard.power", -1
    KN 103, "key.keyboard.keypad.equal", 0x51
    KN 104, "key.keyboard.f13", 0x69
    KN 105, "key.keyboard.f14", 0x6b
    KN 106, "key.keyboard.f15", 0x71
    KN 107, "key.keyboard.f16", 0x6a
    KN 108, "key.keyboard.f17", 0x40
    KN 109, "key.keyboard.f18", 0x4f
    KN 110, "key.keyboard.f19", 0x50
    KN 111, "key.keyboard.f20", 0x5a
    KN 112, "key.keyboard.f21", -1
    KN 113, "key.keyboard.f22", -1
    KN 114, "key.keyboard.f23", -1
    KN 115, "key.keyboard.f24", -1
    KN 116, "key.keyboard.execute", -1
    KN 117, "key.keyboard.help", -1
    KN 118, "key.keyboard.menu", 0x6e
    KN 119, "key.keyboard.select", -1
    KN 120, "key.keyboard.stop", -1
    KN 121, "key.keyboard.again", -1
    KN 122, "key.keyboard.undo", -1
    KN 123, "key.keyboard.cut", -1
    KN 124, "key.keyboard.copy", -1
    KN 125, "key.keyboard.paste", -1
    KN 126, "key.keyboard.find", -1
    KN 127, "key.keyboard.mute", 0x4a
    KN 128, "key.keyboard.volume.up", 0x48
    KN 129, "key.keyboard.volume.down", 0x49
    KN 133, "key.keyboard.keypad.comma", 0x5f
    KN 134, "key.keyboard.keypad.equals.as400", -1
    KN 135, "key.keyboard.international1", 0x5e
    KN 136, "key.keyboard.international2", -1
    KN 137, "key.keyboard.international3", 0x5d
    KN 138, "key.keyboard.international4", -1
    KN 139, "key.keyboard.international5", -1
    KN 140, "key.keyboard.international6", -1
    KN 141, "key.keyboard.international7", -1
    KN 142, "key.keyboard.international8", -1
    KN 143, "key.keyboard.international9", -1
    KN 144, "key.keyboard.lang1", 0x68
    KN 145, "key.keyboard.lang2", 0x66
    KN 146, "key.keyboard.lang3", -1
    KN 147, "key.keyboard.lang4", -1
    KN 148, "key.keyboard.lang5", -1
    KN 149, "key.keyboard.lang6", -1
    KN 150, "key.keyboard.lang7", -1
    KN 151, "key.keyboard.lang8", -1
    KN 152, "key.keyboard.lang9", -1
    KN 153, "key.keyboard.alternate.erase", -1
    KN 154, "key.keyboard.sys.req", -1
    KN 155, "key.keyboard.cancel", -1
    KN 156, "key.keyboard.clear", -1
    KN 157, "key.keyboard.prior", -1
    KN 158, "key.keyboard.enter2", -1
    KN 159, "key.keyboard.separator", -1
    KN 160, "key.keyboard.out", -1
    KN 161, "key.keyboard.oper", -1
    KN 162, "key.keyboard.clear.again", -1
    KN 163, "key.keyboard.crsel", -1
    KN 164, "key.keyboard.exsel", -1
    KN 176, "key.keyboard.keypad.00", -1
    KN 177, "key.keyboard.keypad.000", -1
    KN 178, "key.keyboard.thousands.separator", -1
    KN 179, "key.keyboard.decimal.separator", -1
    KN 180, "key.keyboard.currency.unit", -1
    KN 181, "key.keyboard.currency.subunit", -1
    KN 182, "key.keyboard.keypad.left.parenthesis", -1
    KN 183, "key.keyboard.keypad.right.parenthesis", -1
    KN 184, "key.keyboard.keypad.left.brace", -1
    KN 185, "key.keyboard.keypad.right.brace", -1
    KN 186, "key.keyboard.keypad.tab", -1
    KN 187, "key.keyboard.keypad.backspace", -1
    KN 188, "key.keyboard.keypad.a", -1
    KN 189, "key.keyboard.keypad.b", -1
    KN 190, "key.keyboard.keypad.c", -1
    KN 191, "key.keyboard.keypad.d", -1
    KN 192, "key.keyboard.keypad.e", -1
    KN 193, "key.keyboard.keypad.f", -1
    KN 194, "key.keyboard.keypad.xor", -1
    KN 195, "key.keyboard.keypad.power", -1
    KN 196, "key.keyboard.keypad.percent", -1
    KN 197, "key.keyboard.keypad.less", -1
    KN 198, "key.keyboard.keypad.greater", -1
    KN 199, "key.keyboard.keypad.ampersand", -1
    KN 200, "key.keyboard.keypad.double.ampersand", -1
    KN 201, "key.keyboard.keypad.vertical.bar", -1
    KN 202, "key.keyboard.keypad.double.vertical.bar", -1
    KN 203, "key.keyboard.keypad.colon", -1
    KN 204, "key.keyboard.keypad.hash", -1
    KN 205, "key.keyboard.keypad.space", -1
    KN 206, "key.keyboard.keypad.at", -1
    KN 207, "key.keyboard.keypad.exclamation", -1
    KN 208, "key.keyboard.keypad.memory.store", -1
    KN 209, "key.keyboard.keypad.memory.recall", -1
    KN 210, "key.keyboard.keypad.memory.clear", -1
    KN 211, "key.keyboard.keypad.memory.add", -1
    KN 212, "key.keyboard.keypad.memory.subtract", -1
    KN 213, "key.keyboard.keypad.memory.multiply", -1
    KN 214, "key.keyboard.keypad.memory.divide", -1
    KN 215, "key.keyboard.keypad.plus.minus", -1
    KN 216, "key.keyboard.keypad.clear", -1
    KN 217, "key.keyboard.keypad.clear.entry", -1
    KN 218, "key.keyboard.keypad.binary", -1
    KN 219, "key.keyboard.keypad.octal", -1
    KN 220, "key.keyboard.keypad.decimal", -1
    KN 221, "key.keyboard.keypad.hexadecimal", -1
    KN 224, "key.keyboard.left.control", 0x3b
    KN 225, "key.keyboard.left.shift", 0x38
    KN 226, "key.keyboard.left.alt", 0x3a
    KN 227, "key.keyboard.left.win", 0x37
    KN 228, "key.keyboard.right.control", 0x3e
    KN 229, "key.keyboard.right.shift", 0x3c
    KN 230, "key.keyboard.right.alt", 0x3d
    KN 231, "key.keyboard.right.win", 0x36
    KN 257, "key.keyboard.mode", -1
    KN 258, "key.keyboard.sleep", -1
    KN 259, "key.keyboard.wake", -1
    KN 260, "key.keyboard.channel.up", -1
    KN 261, "key.keyboard.channel.down", -1
    KN 262, "key.keyboard.media.play", -1
    KN 263, "key.keyboard.media.pause", -1
    KN 264, "key.keyboard.media.record", -1
    KN 265, "key.keyboard.media.fast.forward", -1
    KN 266, "key.keyboard.media.rewind", -1
    KN 267, "key.keyboard.media.next.track", -1
    KN 268, "key.keyboard.media.previous.track", -1
    KN 269, "key.keyboard.media.stop", -1
    KN 270, "key.keyboard.media.eject", -1
    KN 271, "key.keyboard.media.play.pause", -1
    KN 272, "key.keyboard.media.select", -1
    KN 273, "key.keyboard.ac.new", -1
    KN 274, "key.keyboard.ac.open", -1
    KN 275, "key.keyboard.ac.close", -1
    KN 276, "key.keyboard.ac.exit", -1
    KN 277, "key.keyboard.ac.save", -1
    KN 278, "key.keyboard.ac.print", -1
    KN 279, "key.keyboard.ac.properties", -1
    KN 280, "key.keyboard.ac.search", -1
    KN 281, "key.keyboard.ac.home", -1
    KN 282, "key.keyboard.ac.back", -1
    KN 283, "key.keyboard.ac.forward", -1
    KN 284, "key.keyboard.ac.stop", -1
    KN 285, "key.keyboard.ac.refresh", -1
    KN 286, "key.keyboard.ac.bookmarks", -1
    KN 287, "key.keyboard.soft.left", -1
    KN 288, "key.keyboard.soft.right", -1
    KN 289, "key.keyboard.call", -1
    KN 290, "key.keyboard.end.call", -1
Lkn_end:
; Every rule without experimental features, in registration order
Lrl_tab:
    RL "advance_time", "updates", 0, 1, 0, 1
    RL "advance_weather", "updates", 0, 1, 0, 1
    RL "allow_entering_nether_using_portals", "misc", 0, 1, 0, 1
    RL "block_drops", "drops", 0, 1, 0, 1
    RL "block_explosion_drop_decay", "drops", 0, 1, 0, 1
    RL "command_blocks_work", "misc", 0, 1, 0, 1
    RL "command_block_output", "chat", 0, 1, 0, 1
    RL "drowning_damage", "player", 0, 1, 0, 1
    RL "elytra_movement_check", "player", 0, 1, 0, 1
    RL "ender_pearls_vanish_on_death", "player", 0, 1, 0, 1
    RL "entity_drops", "drops", 0, 1, 0, 1
    RL "fall_damage", "player", 0, 1, 0, 1
    RL "fire_damage", "player", 0, 1, 0, 1
    RL "fire_spread_radius_around_player", "updates", 1, 128, -1, 0x7fffffff
    RL "forgive_dead_players", "mobs", 0, 1, 0, 1
    RL "freeze_damage", "player", 0, 1, 0, 1
    RL "global_sound_events", "misc", 0, 1, 0, 1
    RL "immediate_respawn", "player", 0, 0, 0, 1
    RL "keep_inventory", "player", 0, 0, 0, 1
    RL "lava_source_conversion", "updates", 0, 0, 0, 1
    RL "limited_crafting", "player", 0, 0, 0, 1
    RL "locator_bar", "player", 0, 1, 0, 1
    RL "log_admin_commands", "chat", 0, 1, 0, 1
    RL "max_block_modifications", "misc", 1, 32768, 1, 0x7fffffff
    RL "max_command_forks", "misc", 1, 65536, 0, 0x7fffffff
    RL "max_command_sequence_length", "misc", 1, 65536, 0, 0x7fffffff
    RL "max_entity_cramming", "mobs", 1, 24, 0, 0x7fffffff
    RL "max_snow_accumulation_height", "updates", 1, 1, 0, 8
    RL "mob_drops", "drops", 0, 1, 0, 1
    RL "mob_explosion_drop_decay", "drops", 0, 1, 0, 1
    RL "mob_griefing", "mobs", 0, 1, 0, 1
    RL "natural_health_regeneration", "player", 0, 1, 0, 1
    RL "player_movement_check", "player", 0, 1, 0, 1
    RL "players_nether_portal_creative_delay", "player", 1, 0, 0, 0x7fffffff
    RL "players_nether_portal_default_delay", "player", 1, 80, 0, 0x7fffffff
    RL "players_sleeping_percentage", "player", 1, 100, 0, 0x7fffffff
    RL "projectiles_can_break_blocks", "drops", 0, 1, 0, 1
    RL "pvp", "player", 0, 1, 0, 1
    RL "raids", "mobs", 0, 1, 0, 1
    RL "random_tick_speed", "updates", 1, 3, 0, 0x7fffffff
    RL "reduced_debug_info", "misc", 0, 0, 0, 1
    RL "respawn_radius", "player", 1, 10, 0, 0x7fffffff
    RL "send_command_feedback", "chat", 0, 1, 0, 1
    RL "show_advancement_messages", "chat", 0, 1, 0, 1
    RL "show_death_messages", "chat", 0, 1, 0, 1
    RL "spawner_blocks_work", "misc", 0, 1, 0, 1
    RL "spawn_mobs", "spawning", 0, 1, 0, 1
    RL "spawn_monsters", "spawning", 0, 1, 0, 1
    RL "spawn_patrols", "spawning", 0, 1, 0, 1
    RL "spawn_phantoms", "spawning", 0, 1, 0, 1
    RL "spawn_wandering_traders", "spawning", 0, 1, 0, 1
    RL "spawn_wardens", "spawning", 0, 1, 0, 1
    RL "spectators_generate_chunks", "player", 0, 1, 0, 1
    RL "spread_vines", "updates", 0, 1, 0, 1
    RL "tnt_explodes", "misc", 0, 1, 0, 1
    RL "tnt_explosion_drop_decay", "drops", 0, 0, 0, 1
    RL "universal_anger", "mobs", 0, 0, 0, 1
    RL "water_source_conversion", "updates", 0, 1, 0, 1
Lrl_end:
Lcounts:                     ; options, first key mapping, end of the key mappings, key names, rules
    .long (Lod_end - Lod_tab) / OD_SIZE, (Lod_keys - Lod_tab) / OD_SIZE, (Lod_kend - Lod_tab) / OD_SIZE
    .long (Lkn_end - Lkn_tab) / 16, (Lrl_end - Lrl_tab) / RL_SIZE
; Trailing signed 16-bit virtual codes (-1..287), one per binding. Subtract the
; first binding's index here so the input loop can use the option index as is.
Lcode_bias:
    .long OPT_VALS + 8 * ((Lod_end - Lod_tab) / OD_SIZE) - 2 * ((Lod_keys - Lod_tab) / OD_SIZE)
Lopt_size:
    .long OPT_VALS + 8 * ((Lod_end - Lod_tab) / OD_SIZE) + 2 * ((Lod_kend - Lod_keys) / OD_SIZE)
.text

; ---------------------------------------------------------------- growable text
; SB: +0 bytes, +8 length, +16 capacity
; Lsb_put(x0 SB*, x1 bytes, x2 len)
Lsb_put:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov x20, x1
    mov x21, x2
    ldp x0, x9, [x19]
    ldr x10, [x19, #16]
    add x11, x9, x21
    add x11, x11, #1
    cmp x11, x10
    b.ls 1f
    lsl x1, x11, #1
    add x1, x1, #256
    str x1, [x19, #16]
    bl _realloc
    cbz x0, Loom
    str x0, [x19]
1:  ldp x0, x9, [x19]
    add x0, x0, x9
    add x10, x9, x21
    str x10, [x19, #8]
    strb wzr, [x0, x21]
    mov x1, x20
    mov x2, x21
    bl _memcpy
    ldr x21, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
Loom:
    CSTR x0, "options: out of memory"
    bl _rt_panic
; Lsb_z(x0 SB*, x1 cstr)
Lsb_z:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    mov x0, x1
    bl _strlen
    mov x2, x0
    ldp x0, x1, [sp, #16]
    ldp x29, x30, [sp], #32
    b Lsb_put
; Lsb_c(x0 SB*, w1 char)
Lsb_c:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    strb w1, [sp, #16]
    add x1, sp, #16
    mov x2, #1
    bl Lsb_put
    ldp x29, x30, [sp], #32
    ret

; Lgson(x0 SB*, x1 bytes, x2 len): a JSON string as Gson writes it, java_text::gson_string
Lgson:
    ENTER 32
    mov x19, x0
    mov x20, x1
    add x21, x1, x2
    mov w1, #'"'
    bl Lsb_c
1:  cmp x20, x21
    b.hs 9f
    ldrb w22, [x20], #1
    ; short escapes
    mov w9, #'"'
    cmp w22, #'"'
    b.eq 5f
    mov w9, #'\\'
    cmp w22, #'\\'
    b.eq 5f
    mov w9, #'n'
    cmp w22, #10
    b.eq 5f
    mov w9, #'r'
    cmp w22, #13
    b.eq 5f
    mov w9, #'t'
    cmp w22, #9
    b.eq 5f
    mov w9, #'b'
    cmp w22, #8
    b.eq 5f
    mov w9, #'f'
    cmp w22, #12
    b.eq 5f
    ; \u00xx for controls and the HTML characters
    mov w23, w22
    cmp w22, #0x20
    b.lo 6f
    cmp w22, #'<'
    b.eq 6f
    cmp w22, #'>'
    b.eq 6f
    cmp w22, #'&'
    b.eq 6f
    cmp w22, #'='
    b.eq 6f
    cmp w22, #'\''
    b.eq 6f
    ; U+2028 and U+2029 are e2 80 a8 and e2 80 a9
    cmp w22, #0xe2
    b.ne 4f
    sub x9, x21, x20
    cmp x9, #2
    b.lt 4f
    ldrb w9, [x20]
    ldrb w10, [x20, #1]
    cmp w9, #0x80
    b.ne 4f
    sub w10, w10, #0xa8
    cmp w10, #1
    b.hi 4f
    mov w23, #0x2028
    add w23, w23, w10
    add x20, x20, #2
    b 6f
4:  mov x0, x19
    mov w1, w22
    bl Lsb_c
    b 1b
5:  mov w10, #'\\'
    strb w10, [sp, #16]
    strb w9, [sp, #17]
    mov x0, x19
    add x1, sp, #16
    mov x2, #2
    bl Lsb_put
    b 1b
6:  str x23, [sp]
    add x0, sp, #16
    mov x1, #16
    CSTR x2, "\\u%04x"
    bl _snprintf
    mov x0, x19
    add x1, sp, #16
    mov x2, #6
    bl Lsb_put
    b 1b
9:  mov x0, x19
    mov w1, #'"'
    bl Lsb_c
    LEAVE

; Ldup(x0 bytes, x1 len) -> owned C string
Ldup:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x1
    add x0, x1, #1
    bl _rt_alloc
    mov x1, x19
    mov x2, x20
    mov x19, x0
    bl _memcpy
    mov x0, x19
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; ---------------------------------------------------------------- Java numbers
; Lroundtrip(x0 text, d8 value, w20 float?) -> flags eq when the text parses back to the value
Lroundtrip:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x1, #0
    cbnz w20, 1f
    bl _strtod
    fcmp d0, d8
    b 2f
1:  bl _strtof
    fcvt d0, s0
    fcmp d0, d8
2:  ldp x29, x30, [sp], #16
    ret
; Ldigits(x0 out, d0 magnitude, w1 float?): the decimal java_number::nearest_decimal picks.
; out: digits without trailing zeros as values 0-9 [0..31], +32 count, +36 decimal exponent of the first
Ldigits:
    ENTER 96
    mov x19, x0
    mov w20, w1
    fmov d8, d0
    stp xzr, xzr, [x19]
    mov w9, #1
    str w9, [x19, #32]
    str wzr, [x19, #36]
    fcmp d8, #0.0
    b.eq 9f
    fmov x9, d8
    tst x9, #0xfffffffffffff
    cset w21, eq                        ; a power of two: the interval below is half as wide
    mov w22, #0                         ; digits after the point
1:  mov w0, w22
    bl Lsci
    add x0, sp, #16
    bl Lroundtrip
    b.eq 3f
    cbz w21, 2f
    ; at a power of two only the next decimal up can still be inside
    add x9, sp, #16
    mov x10, x9
11: ldrb w11, [x10, #1]!
    cmp w11, #'e'
    b.ne 11b
12: sub x10, x10, #1
    cmp x10, x9
    b.lo 2f
    ldrb w11, [x10]
    cmp w11, #'.'
    b.eq 12b
    cmp w11, #'9'
    b.ne 13f
    mov w11, #'0'
    strb w11, [x10]
    b 12b
13: add w11, w11, #1
    strb w11, [x10]
    add x0, sp, #16
    bl Lroundtrip
    b.eq 3f
2:  add w22, w22, #1
    cmp w22, #17
    b.lo 1b
3:  ; one digit is enough: Java still takes the nearest two-digit decimal
    cbnz w22, 5f
    ldp q0, q1, [sp, #16]
    stp q0, q1, [sp, #48]
    mov w0, #1
    bl Lsci
    cbz w21, 5f
    add x0, sp, #16
    bl Lroundtrip
    b.eq 5f
    ldp q0, q1, [sp, #48]
    stp q0, q1, [sp, #16]
5:  add x9, sp, #16
    mov w10, #0
6:  ldrb w11, [x9], #1
    cmp w11, #'e'
    b.eq 7f
    cmp w11, #'.'
    b.eq 6b
    sub w11, w11, #'0'
    strb w11, [x19, w10, uxtw]
    add w10, w10, #1
    b 6b
7:  cmp w10, #1
    b.ls 8f
    sub w11, w10, #1
    ldrb w12, [x19, w11, uxtw]
    cbnz w12, 8f
    mov w10, w11
    b 7b
8:  str w10, [x19, #32]
    mov x0, x9
    bl _atoi
    str w0, [x19, #36]
9:  LEAVE
; Lsci(w0 precision): d8 in scientific notation at the caller's sp+16
Lsci:
    add x9, sp, #16
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    sub sp, sp, #16
    str x0, [sp]
    str d8, [sp, #8]
    mov x0, x9
    mov x1, #32
    CSTR x2, "%.*e"
    bl _snprintf
    mov sp, x29
    ldp x29, x30, [sp], #32
    ret

; _num_dtoa(x0 buf, d0) -> x0 length. Double.toString
FN _num_dtoa
    mov w1, #0
    b Ltoa
; _num_ftoa(x0 buf, s0) -> x0 length. Float.toString
FN _num_ftoa
    fcvt d0, s0
    mov w1, #1
Ltoa:
    ENTER 64
    mov x19, x0                         ; start
    mov x20, x0                         ; write position
    bl Lspecial
    cbnz w0, 9f
    fabs d0, d0
    mov x0, sp
    bl Ldigits
    ldp w21, w22, [sp, #32]             ; count, exponent
    mov x23, sp
    add w9, w22, #3
    cmp w9, #10
    b.hs 5f
    tbnz w22, #31, 3f
    ; plain, at least 1: digits, zeros up to the point, then the rest or a zero
    mov w9, #0
1:  cmp w9, w22
    b.gt 2f
    bl Lput_digit
    b 1b
2:  mov w10, #'.'
    strb w10, [x20], #1
21: bl Lput_digit
    cmp w9, w21
    b.lt 21b
    b 9f
3:  ; 0.00ddd
    mov w10, #'0'
    strb w10, [x20], #1
    mov w11, #'.'
    strb w11, [x20], #1
31: add w22, w22, #1
    cbz w22, 32f
    strb w10, [x20], #1
    b 31b
32: mov w9, #0
33: bl Lput_digit
    cmp w9, w21
    b.lt 33b
    b 9f
5:  ; d.dddE-n
    mov w9, #0
    bl Lput_digit
    mov w10, #'.'
    strb w10, [x20], #1
51: bl Lput_digit
    cmp w9, w21
    b.lt 51b
    mov w10, #'E'
    strb w10, [x20], #1
    mov x0, x20
    sxtw x1, w22
    bl _rt_itoa
    add x20, x20, x0
9:  strb wzr, [x20]
    sub x0, x20, x19
    LEAVE
; Digit w9 (0 past the end) of x23/w21 to x20, w9 + 1
Lput_digit:
    mov w10, #'0'
    cmp w9, w21
    b.hs 1f
    ldrb w10, [x23, w9, uxtw]
    add w10, w10, #'0'
1:  strb w10, [x20], #1
    add w9, w9, #1
    ret
; Sign, NaN and Infinity to x20. w0 = 1 when that was all. Keeps d0
Lspecial:
    fcmp d0, d0
    b.vc 1f
    mov w9, #'N'
    mov w10, #'a'
    strb w9, [x20], #1
    strb w10, [x20], #1
    strb w9, [x20], #1
    mov w0, #1
    ret
1:  fmov x9, d0
    tbz x9, #63, 2f
    mov w10, #'-'
    strb w10, [x20], #1
2:  ubfx x9, x9, #52, #11
    mov w0, #0
    cmp x9, #0x7ff
    b.ne 3f
    MOV64 x9, 0x7974696e69666e49        ; "Infinity"
    str x9, [x20], #8
    mov w0, #1
3:  ret

; _num_fixed(x0 buf, d0, w1 decimals) -> x0 length. java_number::format_fixed
FN _num_fixed
    ENTER 64
    mov x19, x0
    mov x20, x0
    mov w24, w1
    bl Lspecial
    cbnz w0, 9f
    fabs d0, d0
    mov x0, sp
    mov w1, #0
    bl Ldigits
    ldp w21, w22, [sp, #32]
    mov x25, x20                        ; first digit goes here, after room for a carry
    mov w10, #'0'
    strb w10, [x20], #1
    ; the digit for 10^e is digit number exponent - e
    cmp w22, #0
    csel w23, w22, wzr, gt              ; e
1:  neg w26, w24
    cmp w23, w26
    b.lt 2f
    bl Lexp_digit
    strb w10, [x20], #1
    sub w23, w23, #1
    b 1b
2:  bl Lexp_digit
    cmp w10, #'5'
    b.lo 4f
    mov x9, x20
3:  ldrb w10, [x9, #-1]!
    add w10, w10, #1
    cmp w10, #'9'
    b.ls 31f
    mov w10, #'0'
    strb w10, [x9]
    b 3b
31: strb w10, [x9]
4:  ; drop the carry digit when it stayed 0
    ldrb w10, [x25]
    cmp w10, #'0'
    b.ne 5f
    mov x0, x25
    add x1, x25, #1
    sub x2, x20, x1
    sub x20, x20, #1
    bl _memmove
5:  cbz w24, 9f
    uxtw x24, w24
    sub x1, x20, x24
    add x0, x1, #1
    mov x2, x24
    mov x26, x1
    bl _memmove
    mov w10, #'.'
    strb w10, [x26]
    add x20, x20, #1
9:  strb wzr, [x20]
    sub x0, x20, x19
    LEAVE
; w10 = the character of digits [sp] for 10^w23
Lexp_digit:
    mov w10, #'0'
    sub w9, w22, w23
    cmp w9, w21
    b.hs 1f
    ldrb w10, [sp, w9, uxtw]
    add w10, w10, #'0'
1:  ret

; ---------------------------------------------------------------- lenient JSON (java_text.rs)
.set JR_CUR, 0
.set JR_END, 8
.set JR_BUF, 16              ; owned: the last string read, unescaped
.set JR_LEN, 24
.set JR_LIST, 32             ; SB* that collects the elements of the outer array, or NULL
.set JR_DEPTH, 40
.set JR_BOOL, 44
.set JR_NUM, 48              ; the last number as text
.set JR_NLEN, 56
.set JR_SIZE, 64
; Value types: 0 null, 1 bool, 2 number, 3 string, 4 array, 5 object, -1 syntax error

; Lis_lit(w9 char) -> flags eq when it ends an unquoted literal. Keeps all but x10, x11
Lis_end:
    adrp x10, Lends@PAGE
    add x10, x10, Lends@PAGEOFF
1:  ldrb w11, [x10], #1
    cmp w11, w9
    b.eq 2f
    cbnz w11, 1b
    cmp x10, #0                         ; ne
2:  ret
.section __TEXT,__const
Lends: .ascii "/\\;#={}[]:, \t\f\r\n\0"
.text

; Ljskip(x19 JR*) -> w0 next character after spaces and comments, -1 at the end, -2 on an open comment
Ljskip:
    ldp x9, x10, [x19]
1:  cmp x9, x10
    b.hs 8f
    ldrb w0, [x9]
    cmp w0, #' '
    b.eq 2f
    cmp w0, #9
    b.eq 2f
    cmp w0, #10
    b.eq 2f
    cmp w0, #13
    b.eq 2f
    cmp w0, #'#'
    b.eq 3f
    cmp w0, #'/'
    b.ne 9f
    add x11, x9, #1
    cmp x11, x10
    b.hs 9f
    ldrb w11, [x11]
    cmp w11, #'/'
    b.eq 3f
    cmp w11, #'*'
    b.ne 9f
    add x9, x9, #2
4:  add x11, x9, #1
    cmp x11, x10
    b.hs 7f
    ldrb w11, [x9], #1
    cmp w11, #'*'
    b.ne 4b
    ldrb w11, [x9]
    cmp w11, #'/'
    b.ne 4b
2:  add x9, x9, #1
    b 1b
3:  cmp x9, x10
    b.hs 1b
    ldrb w11, [x9], #1
    cmp w11, #10
    b.eq 1b
    cmp w11, #13
    b.eq 1b
    b 3b
7:  mov w0, #-2
    str x9, [x19]
    ret
8:  mov w0, #-1
9:  str x9, [x19]
    ret

; Ljquoted(x19 JR*, w0 quote) -> w0 0, or -1. The text goes to JR_BUF
Ljquoted:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x28, [sp, #16]
    mov w15, w0
    ldp x9, x10, [x19]
    ldr x11, [x19, #JR_BUF]
    add x9, x9, #1
1:  cmp x9, x10
    b.hs 8f
    ldrb w12, [x9], #1
    cmp w12, w15
    b.eq 7f
    cmp w12, #'\\'
    b.eq 2f
0:  strb w12, [x11], #1
    b 1b
2:  cmp x9, x10
    b.hs 8f
    ldrb w12, [x9], #1
    cmp w12, #'u'
    b.eq 4f
    mov w13, #9
    cmp w12, #'t'
    b.eq 3f
    mov w13, #8
    cmp w12, #'b'
    b.eq 3f
    mov w13, #10
    cmp w12, #'n'
    b.eq 3f
    mov w13, #13
    cmp w12, #'r'
    b.eq 3f
    mov w13, #12
    cmp w12, #'f'
    b.eq 3f
    mov w13, w12
    cmp w12, #10
    b.eq 3f
    cmp w12, #'\''
    b.eq 3f
    cmp w12, #'"'
    b.eq 3f
    cmp w12, #'\\'
    b.eq 3f
    cmp w12, #'/'
    b.ne 8f
3:  strb w13, [x11], #1
    b 1b
4:  bl Lhex4
    tbnz w13, #31, 8f
    ; a high surrogate followed by an escaped low one is one character
    lsr w14, w13, #10
    cmp w14, #0x36
    b.ne 5f
    sub x14, x10, x9
    cmp x14, #2
    b.lt 5f
    ldrh w14, [x9]
    mov w28, #0x755c                    ; "\u"
    cmp w14, w28
    b.ne 5f
    mov w28, w13
    mov x14, x9
    add x9, x9, #2
    bl Lhex4
    tbnz w13, #31, 8f
    lsr w12, w13, #10
    cmp w12, #0x37
    b.eq 41f
    mov x9, x14
    mov w13, w28
    b 5f
41: sub w28, w28, #0xd, lsl #12
    sub w28, w28, #0x800
    and w13, w13, #0x3ff
    add w13, w13, w28, lsl #10
    add w13, w13, #0x10, lsl #12
5:  ; a lone surrogate becomes U+FFFD
    lsr w14, w13, #11
    cmp w14, #0x1b
    mov w14, #0xfffd
    csel w13, w14, w13, eq
    bl Lutf8
    b 1b
7:  str x9, [x19]
    ldr x9, [x19, #JR_BUF]
    strb wzr, [x11]
    sub x11, x11, x9
    str x11, [x19, #JR_LEN]
    mov w0, #0
    b 9f
8:  mov w0, #-1
9:  ldr x28, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; w13 = four hex digits at x9 (end x10), or -1. Uses w12, w16, w17
Lhex4:
    mov w13, #0
    mov w16, #4
1:  cmp x9, x10
    b.hs 3f
    ldrb w12, [x9], #1
    sub w17, w12, #'0'
    cmp w17, #10
    b.lo 2f
    orr w12, w12, #0x20
    sub w17, w12, #'a'
    cmp w17, #6
    b.hs 3f
    add w17, w17, #10
2:  add w13, w17, w13, lsl #4
    subs w16, w16, #1
    b.ne 1b
    ret
3:  mov w13, #-1
    ret
; code point w13 as UTF-8 to x11. Uses w12
Lutf8:
    cmp w13, #0x80
    b.hs 1f
    strb w13, [x11], #1
    ret
1:  cmp w13, #0x800
    b.hs 2f
    lsr w12, w13, #6
    orr w12, w12, #0xc0
    b 4f
2:  cmp w13, #0x10, lsl #12
    b.hs 3f
    lsr w12, w13, #12
    orr w12, w12, #0xe0
    b 5f
3:  lsr w12, w13, #18
    orr w12, w12, #0xf0
    strb w12, [x11], #1
    ubfx w12, w13, #12, #6
    orr w12, w12, #0x80
5:  strb w12, [x11], #1
    ubfx w12, w13, #6, #6
    orr w12, w12, #0x80
4:  strb w12, [x11], #1
    and w12, w13, #0x3f
    orr w12, w12, #0x80
    strb w12, [x11], #1
    ret

; Ljval(x19 JR*) -> w0 type or -1. Recursive, at most 255 levels like Gson's nesting limit
Ljval:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x20, x21, [sp, #16]
    bl Ljskip
    tbnz w0, #31, Ljbad
    cmp w0, #'"'
    b.eq 1f
    cmp w0, #'\''
    b.ne 2f
1:  bl Ljquoted
    tbnz w0, #31, Ljbad
    mov w0, #3
    b Ljret
2:  mov w20, w0
    ldr w9, [x19, #JR_DEPTH]
    add w9, w9, #1
    cmp w9, #255
    b.hi Ljbad
    cmp w0, #'['
    b.eq Ljarr
    cmp w0, #'{'
    b.eq Ljobj
    ; an unquoted literal
    ldp x12, x13, [x19]
    mov x14, x12
3:  cmp x14, x13
    b.hs 4f
    ldrb w9, [x14]
    bl Lis_end
    b.eq 4f
    add x14, x14, #1
    b 3b
4:  subs x21, x14, x12
    b.eq Ljbad
    str x14, [x19]
    stp x12, x21, [x19, #JR_NUM]
    mov x20, x12
    CSTR x1, "true"
    mov w9, #1
    cmp x21, #4
    b.eq 5f
    CSTR x1, "false"
    mov w9, #0
    cmp x21, #5
    b.ne 6f
5:  str w9, [x19, #JR_BOOL]
    mov x0, x20
    mov x2, x21
    bl _strncasecmp
    mov w9, w0
    mov w0, #1
    cbz w9, Ljret
    cmp x21, #4
    b.ne 6f
    CSTR x1, "null"
    mov x0, x20
    mov x2, x21
    bl _strncasecmp
    cbz w0, Ljret
6:  mov x0, x20
    mov x1, x21
    bl Lis_number
    cbz w0, 7f
    mov w0, #2
    b Ljret
7:  ldr x0, [x19, #JR_BUF]
    str x21, [x19, #JR_LEN]
    strb wzr, [x0, x21]
    mov x1, x20
    mov x2, x21
    bl _memcpy
    mov w0, #3
    b Ljret

Ljarr:
    str w9, [x19, #JR_DEPTH]
    ldr x9, [x19]
    add x9, x9, #1
    str x9, [x19]
1:  bl Ljskip
    tbnz w0, #31, Ljbad
    cmp w0, #']'
    b.eq 4f
    cmp w0, #','
    b.eq 2f
    cmp w0, #';'
    b.eq 2f
    bl Ljval
    tbnz w0, #31, Ljbad
    ; the outer array of a list option collects its strings
    ldr x21, [x19, #JR_LIST]
    cbz x21, 3f
    ldr w9, [x19, #JR_DEPTH]
    cmp w9, #1
    b.ne 3f
    sub w9, w0, #1
    cmp w9, #2
    b.hi Ljbad                          ; Gson's String adapter takes booleans, numbers and strings
    mov w20, w0
    ldr x9, [x21, #8]
    cbz x9, 11f
    mov x0, x21
    mov w1, #','
    bl Lsb_c
11: add x9, x19, #JR_NUM
    add x10, x19, #JR_BUF
    cmp w20, #3
    csel x9, x10, x9, eq
    ldp x1, x2, [x9]
    mov x0, x21
    bl Lgson
3:  bl Ljskip
    tbnz w0, #31, Ljbad
    cmp w0, #']'
    b.eq 4f
    cmp w0, #','
    b.eq 5f
    cmp w0, #';'
    b.ne Ljbad
5:  bl Ljbump
    b 1b
2:  ; an empty element is null, which a list of strings refuses
    ldr x9, [x19, #JR_LIST]
    cbnz x9, Ljbad
    b 5b
4:  mov w20, #4
Ljclose:
    bl Ljbump
    ldr w9, [x19, #JR_DEPTH]
    sub w9, w9, #1
    str w9, [x19, #JR_DEPTH]
    mov w0, w20
    b Ljret

Ljobj:
    str w9, [x19, #JR_DEPTH]
    bl Ljbump
1:  bl Ljskip
    tbnz w0, #31, Ljbad
    mov w20, #5
    cmp w0, #'}'
    b.eq Ljclose
    cmp w0, #'"'
    b.eq 2f
    cmp w0, #'\''
    b.eq 2f
    mov w9, w0
    bl Lis_end
    b.eq Ljbad
    ldp x12, x13, [x19]
3:  add x12, x12, #1
    cmp x12, x13
    b.hs 4f
    ldrb w9, [x12]
    bl Lis_end
    b.ne 3b
4:  str x12, [x19]
    b 5f
2:  bl Ljquoted
    tbnz w0, #31, Ljbad
5:  bl Ljskip
    cmp w0, #':'
    b.eq 6f
    cmp w0, #'='
    b.ne Ljbad
    bl Ljbump
    ldp x9, x10, [x19]
    cmp x9, x10
    b.hs 7f
    ldrb w0, [x9]
    cmp w0, #'>'
    b.ne 7f
6:  bl Ljbump
7:  bl Ljval
    tbnz w0, #31, Ljbad
    bl Ljskip
    mov w20, #5
    cmp w0, #'}'
    b.eq Ljclose
    cmp w0, #','
    b.eq 8f
    cmp w0, #';'
    b.ne Ljbad
8:  bl Ljbump
    b 1b
Ljbad:
    mov w0, #-1
Ljret:
    ldp x20, x21, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
Ljbump:
    ldr x9, [x19]
    add x9, x9, #1
    str x9, [x19]
    ret

; Lis_number(x0 bytes, x1 len) -> w0 1 if it is a JSON number
Lis_number:
    add x1, x0, x1
    mov x2, x30
    bl 8f
    cmp w9, #'-'
    b.ne 1f
    add x0, x0, #1
    bl 8f
1:  cmp w9, #'0'
    b.eq 2f
    bl 7f
    cbz w10, 6f
    b 3f
2:  add x0, x0, #1
    bl 8f
3:  cmp w9, #'.'
    b.ne 4f
    add x0, x0, #1
    bl 8f
    bl 7f
    cbz w10, 6f
4:  orr w9, w9, #0x20
    cmp w9, #'e'
    b.ne 5f
    add x0, x0, #1
    bl 8f
    sub w10, w9, #'+'                   ; + is 43, - is 45
    tst w10, #~2
    b.ne 41f
    add x0, x0, #1
    bl 8f
41: bl 7f
    cbz w10, 6f
5:  cmp x0, x1
    cset w0, eq
    ret x2
6:  mov w0, #0
    ret x2
; a run of digits: w10 = how many, w9 = the character after it
7:  mov w10, #0
71: sub w11, w9, #'0'
    cmp w11, #10
    b.hs 72f
    add w10, w10, #1
    add x0, x0, #1
    cmp x0, x1
    mov w9, #0
    b.hs 72f
    ldrb w9, [x0]
    b 71b
72: ret
; w9 = the character at x0 or 0
8:  mov w9, #0
    cmp x0, x1
    b.hs 81f
    ldrb w9, [x0]
81: ret

; Ljson(x0 JR*, x1 bytes, x2 len) -> w0 type or -1: a whole text, java_text::parse_lenient.
; JR_BUF holds at least len + 1 bytes
Ljson:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    add x2, x1, x2
    stp x1, x2, [x19]
    str wzr, [x19, #JR_DEPTH]
    ; the prefix )]}'\n that Gson's writer can put in front
    sub x9, x2, x1
    cmp x9, #5
    b.lo 1f
    ldr w9, [x1]
    MOV32 w10, 0x277d5d29
    cmp w9, w10
    b.ne 1f
    ldrb w9, [x1, #4]
    cmp w9, #10
    b.ne 1f
    add x1, x1, #5
    str x1, [x19]
1:  bl Ljskip
    cmn w0, #1
    b.eq 5f
    bl Ljval
    cmp w0, #0
    b.le 6f
    ldp x9, x10, [x19]
2:  cmp x9, x10
    b.hs 6f
    ldrb w11, [x9], #1
    cmp w11, #' '
    b.eq 2b
    cmp w11, #9
    b.eq 2b
    cmp w11, #10
    b.eq 2b
    cmp w11, #13
    b.eq 2b
    mov w0, #-1
    b 6f
5:  mov w0, #0
6:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

; Lnum_int(x0 bytes, x1 len) -> w0: a JSON number as Java's intValue, wrapping. Json::int_value
Lnum_int:
    add x1, x0, x1
    mov w2, #0                          ; minus
    ldrb w9, [x0]
    cmp w9, #'-'
    b.ne 1f
    mov w2, #1
    add x0, x0, #1
1:  ; find the exponent and the number of fraction digits
    mov x3, x0
    mov x4, #0                          ; digits in all
    mov x5, #0                          ; fraction digits
    mov w6, #0                          ; past the point
2:  cmp x3, x1
    b.hs 3f
    ldrb w9, [x3]
    cmp w9, #'.'
    b.eq 21f
    sub w10, w9, #'0'
    cmp w10, #10
    b.hs 3f
    add x4, x4, #1
    add x5, x5, x6
    b 22f
21: mov w6, #1
22: add x3, x3, #1
    b 2b
3:  ; exponent, saturated far outside anything that matters
    mov x7, #0
    cmp x3, x1
    b.hs 5f
    add x3, x3, #1
    ldrb w9, [x3]
    mov w8, #0
    cmp w9, #'+'
    b.eq 31f
    cmp w9, #'-'
    b.ne 4f
    mov w8, #1
31: add x3, x3, #1
4:  cmp x3, x1
    b.hs 41f
    ldrb w9, [x3], #1
    sub w9, w9, #'0'
    mov x10, #10
    madd x7, x7, x10, x9
    lsr x10, x7, #40
    cbz x10, 4b
    mov x7, #1
    lsl x7, x7, #40
    b 4b
41: cmp w8, #0
    cneg x7, x7, ne
5:  sub x7, x7, x5                      ; scale
    adds x9, x4, x7
    csel x9, x9, xzr, gt                ; digits kept when the scale is negative
    cmp x7, #0
    csel x9, x4, x9, ge
    mov w3, #0
    mov w10, #10
6:  cbz x9, 7f
    ldrb w11, [x0], #1
    cmp w11, #'.'
    b.eq 6b
    sub w11, w11, #'0'
    madd w3, w3, w10, w11
    sub x9, x9, #1
    b 6b
7:  cmp x7, #32                         ; 10^32 is 0 mod 2^32
    b.lt 8f
    mov w3, #0
8:  cmp x7, #0
    b.le 9f
    mul w3, w3, w10
    sub x7, x7, #1
    cbnz w3, 8b
9:  cmp w2, #0
    cneg w0, w3, ne
    ret

; Lparse_int(x0 bytes, x1 len) -> x0 value, w1 1 if it is Integer.parseInt text
Lparse_int:
    add x1, x0, x1
    mov x2, #1
    cmp x0, x1
    b.hs 8f
    ldrb w9, [x0]
    cmp w9, #'+'
    b.eq 1f
    cmp w9, #'-'
    b.ne 2f
    mov x2, #-1
1:  add x0, x0, #1
2:  mov x3, #0
    mov x10, #10
    cmp x0, x1
    b.hs 8f
3:  ldrb w9, [x0], #1
    sub w9, w9, #'0'
    cmp w9, #10
    b.hs 8f
    madd x3, x3, x10, x9
    lsr x9, x3, #33
    cbnz x9, 8f
    cmp x0, x1
    b.lo 3b
    mul x0, x3, x2
    sxtw x9, w0
    cmp x9, x0
    b.ne 8f
    mov w1, #1
    ret
8:  mov x0, #0
    mov w1, #0
    ret

; ---------------------------------------------------------------- option records
; x0 = OD* of index w1
.macro ODP r, i
    adrp x9, Lod_tab@PAGE
    add x9, x9, Lod_tab@PAGEOFF
    add x9, x9, \i, uxtw #4             ; four times 16: an extended register shifts by 4 at most
    add x9, x9, \i, uxtw #4
    add x9, x9, \i, uxtw #4
    add \r, x9, \i, uxtw #4
.endm
.macro COUNT r, k
    adrp x9, Lcounts@PAGE
    add x9, x9, Lcounts@PAGEOFF
    ldr \r, [x9, #(\k)*4]
.endm

; Lrange(x0 bits, x1 lo bits, x2 hi bits) -> flags eq when lo <= v <= hi in Double.compareTo order.
; As integers with the lower 63 bits flipped for negatives. NaN sorts above everything
Lrange:
    asr x9, x0, #63
    eor x0, x0, x9, lsr #1
    asr x9, x1, #63
    eor x1, x1, x9, lsr #1
    asr x9, x2, #63
    eor x2, x2, x9, lsr #1
    cmp x0, x1
    ccmp x0, x2, #0, ge                 ; lt gives nzcv 0, which is gt
    cset w9, le
    cmp x0, x1
    csel w9, wzr, w9, lt
    cmp w9, #1
    ret

; Lfind_name(x0 OD*, x1 bytes, x2 len) -> x0 index or -1
Lfind_name:
    ENTER
    mov x19, x1
    mov x20, x2
    ldr w21, [x0, #OD_N]
    ldr x22, [x0, #OD_NAMES]
    mov x23, #0
1:  cmp w23, w21
    b.hs 8f
    ldr x24, [x22, x23, lsl #3]
    mov x0, x24
    mov x1, x19
    mov x2, x20
    bl _strncmp
    cbnz w0, 2f
    ldrb w9, [x24, x20]
    cbz w9, 9f
2:  add x23, x23, #1
    b 1b
8:  mov x23, #-1
9:  mov x0, x23
    LEAVE

; log_mouse(w0) -> d0 = 10^(i/100)
Llog_mouse:
    scvtf d1, w0
    mov w9, #100
    scvtf d0, w9
    fdiv d1, d1, d0
    fmov d0, #10.0
    b _pow

; Ldecode(x0 OD*, x1 JR*, w2 type) -> x0 1 and x1 value bits, or x0 0. Spec::decode
Ldecode:
    ENTER
    mov x19, x0
    mov x20, x1
    mov w21, w2
    ldr w22, [x19, #OD_KIND]
    ldp x0, x1, [x20, #JR_NUM]
    ; which JSON type the kind wants
    cmp w22, #OK_BOOL
    b.eq Ld_bool
    cmp w22, #OK_NAMED
    b.eq Ld_name
    cmp w22, #OK_CLOUDS
    b.eq Ld_clouds
    cmp w22, #OK_ANYSTR
    b.eq Ld_str
    cmp w21, #2
    b.ne Ld_notnum
    MOV32 w9, DBL_KINDS|(1<<OK_FOV)
    lsr w9, w9, w22
    tbnz w9, #0, Ld_dbl
    bl Lnum_int
    sxtw x1, w0
    ldp w10, w11, [x19, #OD_IMIN]
    cmp w22, #OK_ID
    b.eq 3f
    cmp w22, #OK_LAZY
    b.eq 2f
    cmp w22, #OK_INT                    ; the codec allows one more than the slider
    cset w9, eq
    sxtw x11, w11
    add x11, x11, x9
    cmp x1, x11
    b.gt Ld_no
2:  cmp x1, w10, sxtw
    b.lt Ld_no
    b Ld_yes
3:  ldr w9, [x19, #OD_N]                ; rem_euclid
    sdiv w10, w1, w9
    msub w1, w10, w9, w1
    add w10, w1, w9
    cmp w1, #0
    csel w1, w10, w1, lt
    b Ld_yes
Ld_dbl:
    mov x1, #0
    bl _strtod
    cmp w22, #OK_FOV
    b.ne 1f
    fmov d1, #10.0
    fmov d2, #4.0
    fmul d2, d2, d1                     ; 40
    fmov d3, #7.0
    fmul d3, d3, d1                     ; 70
    fmul d0, d0, d2
    fadd d0, d0, d3
    fcvtzs w1, d0
    sxtw x1, w1
    b Ld_yes
1:  fmov d8, d0
    ldp x1, x2, [x19, #OD_LO]
    cmp w22, #OK_WHEEL
    b.ne 2f
    mov w0, #-200
    bl Llog_mouse
    fmov d9, d0
    mov w0, #100
    bl Llog_mouse
    fmov x1, d9
    fmov x2, d0
2:  fmov x0, d8
    bl Lrange
    b.ne Ld_no
3:  cmp w22, #OK_USQI
    b.ne 4f
    fmul d8, d8, d8
4:  fmov x1, d8
    b Ld_yes
Ld_notnum:
    ; the plain unit codec also takes a boolean
    cmp w21, #1
    b.ne Ld_no
    cmp w22, #OK_UNIT
    ccmp w22, #OK_USQI, #4, ne
    b.ne Ld_no
    ldr w9, [x20, #JR_BOOL]
    scvtf d8, w9
    b 4b
Ld_bool:
    cmp w21, #1
    b.ne Ld_no
    ldr w1, [x20, #JR_BOOL]
    b Ld_yes
Ld_clouds:
    cmp w21, #1
    b.ne Ld_name
    ldr w1, [x20, #JR_BOOL]
    lsl w1, w1, #1
    b Ld_yes
Ld_name:
    cmp w21, #3
    b.ne Ld_no
    mov x0, x19
    ldp x1, x2, [x20, #JR_BUF]
    bl Lfind_name
    mov x1, x0
    tbnz x0, #63, Ld_no
    b Ld_yes
Ld_str:
    cmp w21, #3
    b.ne Ld_no
    ldr x1, [x20, #JR_BUF]
Ld_yes:
    mov x0, #1
    LEAVE
Ld_no:
    mov x0, #0
    LEAVE

; Lvalidate(x0 OD*, x1 bits) -> x0 1 and x1 value, or x0 0. Spec::validate
Lvalidate:
    ENTER
    mov x19, x0
    mov x20, x1
    ldr w22, [x19, #OD_KIND]
    ldp w10, w11, [x19, #OD_IMIN]
    cmp w22, #OK_PBOOL
    b.hs 8f
    cmp w22, #OK_ANYSTR
    b.eq 8f
    MOV32 w9, DBL_KINDS
    lsr w9, w9, w22
    tbnz w9, #0, 3f
    sxtw x20, w20
    cmp w22, #OK_LAZY
    b.ne 1f
    cmp w20, w10
    csel w20, w10, w20, lt
    cmp w20, w11
    csel w20, w11, w20, gt
    sxtw x20, w20
    b 8f
1:  cmp w22, #OK_FRAME
    b.ne 2f
    mov w9, #10
    sdiv w20, w20, w9
    mul w20, w20, w9
    sxtw x20, w20
2:  cmp w20, w10
    b.lt 9f
    cmp w20, w11
    b.gt 9f
    b 8f
3:  fmov d0, x20
    cmp w22, #OK_SCALED
    b.ne 4f
    ldr d1, [x19, #OD_K]
    fmul d0, d0, d1
    fcvtzs w9, d0
    cmp w9, w10
    b.lt 9f
    cmp w9, w11
    b.gt 9f
    scvtf d0, w9
    fdiv d0, d0, d1
    b 7f
4:  cmp w22, #OK_WHEEL
    b.ne 5f
    bl _log10
    mov w9, #100
    scvtf d1, w9
    fmul d0, d0, d1
    fcvtms w0, d0
    cmn w0, #200
    b.lt 9f
    cmp w0, #100
    b.gt 9f
    bl Llog_mouse
    b 7f
5:  cmp w22, #OK_UNIT
    b.eq 6f
    fsqrt d0, d0
6:  fcmp d0, #0.0
    b.lt 9f                             ; also NaN
    fmov d1, #1.0
    fcmp d0, d1
    b.gt 9f
    cmp w22, #OK_UNIT
    b.eq 7f
    fmul d0, d0, d0
7:  fmov x20, d0
8:  mov x0, #1
    mov x1, x20
    LEAVE
9:  mov x0, #0
    LEAVE

; Lstore(x0 OPT*, w1 idx, x2 bits or bytes, x3 len): puts a value in place. A string is copied, len -1 = cstr
Lstore:
    ENTER
    add x19, x0, #OPT_VALS
    add x19, x19, w1, uxtw #3
    mov x20, x2
    mov x21, x3
    ODP x9, w1
    ldr w9, [x9, #OD_KIND]
    MOV32 w10, STR_KINDS
    lsr w10, w10, w9
    tbz w10, #0, 2f
    ; Every binding write comes through here, including defaults, file loads,
    ; changes in Controls and resets. Keep the string for saving and conflicts.
    mov x22, #0
    cmp w9, #OK_KEY
    b.ne Lstore_string
    adrp x10, Lcode_bias@PAGE
    ldr w10, [x10, Lcode_bias@PAGEOFF]
    add x22, x0, x10
    add x22, x22, w1, uxtw #1
Lstore_string:
    cmn x21, #1
    b.ne 1f
    mov x0, x20
    bl _strlen
    mov x21, x0
1:  mov x0, x20
    mov x1, x21
    bl Ldup
    mov x20, x0
    ldr x0, [x19]
    bl _rt_free
    cbz x22, 2f
    mov x0, x20
    bl _key_code
    strh w0, [x22]
2:  str x20, [x19]
    LEAVE

; ---------------------------------------------------------------- objects
; _opt_new() -> x0 OPT* with every default
FN _opt_new
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    adrp x9, Lopt_size@PAGE
    ldr w0, [x9, Lopt_size@PAGEOFF]
    bl _rt_alloc
    mov x19, x0
    bl Ldefaults
    mov x0, x19
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
; Ldefaults(x0 OPT*)
Ldefaults:
    ENTER
    mov x19, x0
    COUNT w21, 0
    mov w20, #0
1:  mov x0, x19
    mov w1, w20
    bl _opt_reset
    add w20, w20, #1
    cmp w20, w21
    b.lo 1b
    ldr x0, [x19, #OPT_FSRES]
    bl _rt_free
    ldr x0, [x19, #OPT_WASM]
    bl _rt_free
    stp xzr, xzr, [x19]
    LEAVE
; _opt_reset(x0 OPT*, w1 idx): back to the default
FN _opt_reset
    ODP x9, w1
    ldr x2, [x9, #OD_DEF]
    mov x3, #-1
    b Lstore
; _opt_free(x0 OPT*)
FN _opt_free
    cbz x0, 9f
    ENTER
    mov x19, x0
    COUNT w21, 0
    mov w20, #0
1:  ODP x9, w20
    ldr w9, [x9, #OD_KIND]
    MOV32 w10, STR_KINDS
    lsr w10, w10, w9
    tbz w10, #0, 2f
    add x9, x19, #OPT_VALS
    ldr x0, [x9, w20, uxtw #3]
    bl _rt_free
2:  add w20, w20, #1
    cmp w20, w21
    b.lo 1b
    ldr x0, [x19, #OPT_FSRES]
    bl _rt_free
    ldr x0, [x19, #OPT_WASM]
    bl _rt_free
    mov x0, x19
    bl _rt_free
    LEAVE
9:  ret
; _opt_count() -> w0
FN _opt_count
    COUNT w0, 0
    ret
; _opt_name(w0 idx) -> x0 cstr
FN _opt_name
    ODP x9, w0
    ldr x0, [x9, #OD_NAME]
    ret
; _opt_find(x0 cstr key) -> x0 idx or -1
FN _opt_find
    ENTER
    mov x19, x0
    COUNT w21, 0
    mov x20, #0
1:  ODP x9, w20
    ldr x0, [x9, #OD_NAME]
    mov x1, x19
    bl _strcmp
    cbz w0, 2f
    add x20, x20, #1
    cmp w20, w21
    b.lo 1b
    mov x20, #-1
2:  mov x0, x20
    LEAVE
; _opt_i(OPT*, w1 idx) -> x0, _opt_s -> x0 cstr, _opt_d -> d0
FN _opt_i
FN _opt_s
    add x9, x0, #OPT_VALS
    ldr x0, [x9, w1, uxtw #3]
    ret
FN _opt_d
    add x9, x0, #OPT_VALS
    ldr d0, [x9, w1, uxtw #3]
    ret
; _opt_is_default(OPT*, w1 idx) -> w0
FN _opt_is_default
    ODP x10, w1
    add x9, x0, #OPT_VALS
    ldr x0, [x9, w1, uxtw #3]
    ldr x1, [x10, #OD_DEF]
    ldr w9, [x10, #OD_KIND]
    MOV32 w10, STR_KINDS
    lsr w10, w10, w9
    tbnz w10, #0, 1f
    cmp x0, x1
    cset w0, eq
    ret
1:  stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _strcmp
    cmp w0, #0
    cset w0, eq
    ldp x29, x30, [sp], #16
    ret
; _opt_set_d(OPT*, w1 idx, d0) -> w0 1, or 0 and back to the default
FN _opt_set_d
    fmov x2, d0
; _opt_set_i(OPT*, w1 idx, x2) likewise. OptionInstance.set
FN _opt_set_i
    ENTER
    mov x19, x0
    mov w20, w1
    ODP x0, w1
    mov x1, x2
    bl Lvalidate
    mov x21, x0
    mov x2, x1
    mov x0, x19
    mov w1, w20
    cbnz x21, 1f
    bl _opt_reset
    b 2f
1:  bl Lstore
2:  mov x0, x21
    LEAVE
; _opt_set_s(OPT*, w1 idx, x2 cstr) -> w0 1, or 0. For text options. A list is JSON text, a key its name
FN _opt_set_s
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x0, x1, [sp, #16]
    bl _opt_set_text
    cbz w0, 1f
    ldp x0, x1, [sp, #16]
    bl _opt_reset
    mov w0, #-1
1:  add w0, w0, #1
    ldp x29, x30, [sp], #32
    ret

; _opt_set_text(x0 OPT*, w1 idx, x2 cstr) -> w0 0, or -1 and unchanged. OptionsFile::set_text
FN _opt_set_text
    ENTER 32
    mov x19, x0
    mov w20, w1
    mov x21, x2
    ODP x22, w1
    ldr w23, [x22, #OD_KIND]
    mov x0, x2
    bl _strlen
    mov x24, x0
    MOV32 w9, (1<<OK_NAMED)|(1<<OK_CLOUDS)|(1<<OK_TUT)
    lsr w9, w9, w23
    tbnz w9, #0, Lst_name
    cmp w23, #OK_KEY
    b.eq Lst_key
    cmp w23, #OK_LIST
    b.eq Lst_list
    cmp w23, #OK_ANYSTR
    b.eq Lst_str
    cmp w23, #OK_PSTR
    b.eq Lst_str
    cmp w23, #OK_BOOL
    b.eq Lst_bool
    cmp w23, #OK_PBOOL
    b.eq Lst_bool
    MOV32 w9, DBL_KINDS
    lsr w9, w9, w23
    tbnz w9, #0, Lst_dbl
    mov x0, x21
    mov x1, x24
    bl Lparse_int
    cbz w1, Lst_no
    mov x25, x0
    ; refused before it would be snapped: Spec::accepts_raw
    cmp w23, #OK_PINT
    b.eq Lst_put
    ldp w10, w11, [x22, #OD_IMIN]
    cmp w25, w10
    b.lt Lst_no
    cmp w25, w11
    ccmp w23, #OK_LAZY, #4, gt
    b.ne Lst_no
Lst_check:
    mov x0, x22
    mov x1, x25
    bl Lvalidate
    cbz x0, Lst_no
    mov x25, x1
Lst_put:
    mov x2, x25
    mov x3, x24
    b Lst_store
Lst_dbl:
    ; digits, signs, a point and an exponent only: no hex, inf or nan
    cbz x24, Lst_no
    mov x9, x21
1:  ldrb w10, [x9], #1
    cbz w10, 2f
    sub w11, w10, #'0'
    cmp w11, #10
    b.lo 1b
    cmp w10, #'.'
    b.eq 1b
    cmp w10, #'+'
    b.eq 1b
    cmp w10, #'-'
    b.eq 1b
    orr w10, w10, #0x20
    cmp w10, #'e'
    b.eq 1b
    b Lst_no
2:  mov x0, x21
    add x1, sp, #16
    bl _strtod
    ldr x9, [sp, #16]
    add x10, x21, x24
    cmp x9, x10
    b.ne Lst_no
    fmov x25, d0
    cmp w23, #OK_SCALED
    b.eq 3f
    cmp w23, #OK_WHEEL
    b.ne Lst_check
    mov w0, #-200
    bl Llog_mouse
    fmov d8, d0
    mov w0, #100
    bl Llog_mouse
    fmov x1, d8
    fmov x2, d0
    b 4f
3:  ldp x1, x2, [x22, #OD_LO]
4:  mov x0, x25
    bl Lrange
    b.ne Lst_no
    b Lst_check
Lst_bool:
    mov x0, x21
    CSTR x1, "true"
    bl _strcmp
    mov x25, #1
    cbz w0, Lst_put
    mov x0, x21
    CSTR x1, "false"
    bl _strcmp
    mov x25, #0
    cbz w0, Lst_put
    b Lst_no
Lst_name:
    mov x0, x22
    mov x1, x21
    mov x2, x24
    bl Lfind_name
    tbnz x0, #63, Lst_no
    mov x25, x0
    b Lst_put
Lst_key:
    mov x0, x21
    mov x1, x24
    add x2, sp, #0
    bl Lcanon
    cbz x0, Lst_no
    mov x25, x0
    CSTR x1, "key.keyboard.unknown"
    bl _strcmp
    cbnz w0, 5f
    mov x0, x25
    mov x1, x21
    bl _strcmp
    cbnz w0, Lst_no
5:  mov x2, x25
    mov x3, #-1
    b Lst_store
Lst_list:
    mov x0, x19
    mov w1, w20
    mov x2, x21
    mov x3, x24
    bl Llist
    b 9f
Lst_str:
    mov x2, x21
    mov x3, x24
Lst_store:
    mov x0, x19
    mov w1, w20
    bl Lstore
    mov w0, #0
9:  LEAVE
Lst_no:
    mov w0, #-1
    LEAVE

; Llist(x0 OPT*, w1 idx, x2 bytes, x3 len) -> w0 0, or -1: a list of strings, kept as ["a","b"]
Llist:
    ENTER JR_SIZE + 32
    mov x19, x0
    mov w20, w1
    mov x21, x2
    mov x22, x3
    stp xzr, xzr, [sp, #JR_SIZE]
    str xzr, [sp, #JR_SIZE + 16]
    add x9, sp, #JR_SIZE
    str x9, [sp, #JR_LIST]
    add x0, x3, #1
    bl _rt_alloc
    str x0, [sp, #JR_BUF]
    mov x0, sp
    mov x1, x21
    mov x2, x22
    bl Ljson
    mov w23, w0
    mov w24, #-1
    cmp w23, #0
    b.eq 1f
    cmp w23, #4
    b.ne 3f
    ; "[" + elements + "]"
1:  mov w24, #0
    ldr x9, [sp, #JR_SIZE + 8]
    add x0, x9, #3
    bl _rt_alloc
    mov x25, x0
    mov w9, #'['
    strb w9, [x0], #1
    ldp x1, x2, [sp, #JR_SIZE]
    mov x26, x2
    cbz x2, 2f
    bl _memcpy
2:  add x9, x25, x26
    mov w10, #']'
    strb w10, [x9, #1]
    mov x0, x19
    mov w1, w20
    mov x2, x25
    mov x3, #-1
    bl Lstore
    mov x0, x25
    bl _rt_free
3:  ldr x0, [sp, #JR_BUF]
    bl _rt_free
    ldr x0, [sp, #JR_SIZE]
    bl _free
    mov w0, w24
    LEAVE

; ---------------------------------------------------------------- keys
; Lkn(x0 bytes, x1 len) -> x0 row of Lkn_tab or -1
Lkn:
    ENTER
    mov x19, x0
    mov x20, x1
    COUNT w21, 3
    mov x22, #0
    adrp x23, Lkn_tab@PAGE
    add x23, x23, Lkn_tab@PAGEOFF
1:  add x9, x23, x22, lsl #4
    ldr x24, [x9]
    mov x0, x24
    mov x1, x19
    mov x2, x20
    bl _strncmp
    cbnz w0, 2f
    ldrb w9, [x24, x20]
    cbz w9, 3f
2:  add x22, x22, #1
    cmp w22, w21
    b.lo 1b
    mov x22, #-1
3:  mov x0, x22
    LEAVE

; Lmouse(x0 bytes, x1 len) -> x0 cstr of a mouse button with a name, or NULL
Lmouse:
    ENTER
    mov x19, x0
    mov x20, x1
    adrp x21, Lmouse_tab@PAGE
    add x21, x21, Lmouse_tab@PAGEOFF
1:  ldr x22, [x21], #16
    cbz x22, 2f
    mov x0, x22
    mov x1, x19
    mov x2, x20
    bl _strncmp
    cbnz w0, 1b
    ldrb w9, [x22, x20]
    cbnz w9, 1b
2:  mov x0, x22
    LEAVE
; name, number in the file, button of IS_BUTTONS
.macro MB name, n, b
    PS "\name"
    .long \n, \b
.endm
.section __DATA,__const
.p2align 3
Lmouse_tab:
    MB "key.mouse.left", 1, 0
    MB "key.mouse.middle", 2, 2
    MB "key.mouse.right", 3, 1
    .quad 0, 0
.text

; Lcanon(x0 bytes, x1 len, x2 buf[32]) -> x0 cstr: the name InputConstants.getKey gives, or NULL where
; Java throws. canonical_key. The text need not end in NUL
Lcanon:
    ENTER
    mov x19, x0
    mov x20, x1
    mov x26, x2
    bl Lkn
    tbz x0, #63, 7f
    mov x0, x19
    mov x1, x20
    bl Lmouse
    cbnz x0, 9f
    CSTR x22, "key.keyboard"
    mov x23, #12
    mov w24, #0
    cmp x20, x23
    b.lo 1f
    mov x0, x19
    mov x1, x22
    mov x2, x23
    bl _strncmp
    cbz w0, 2f
1:  CSTR x22, "key.mouse"
    mov x23, #9
    mov w24, #1
    cmp x20, x23
    b.lo 6f
    mov x0, x19
    mov x1, x22
    mov x2, x23
    bl _strncmp
    cbnz w0, 6f
2:  subs x9, x20, x23
    b.eq 8f
    ; the separator is skipped unseen, as one character
    add x0, x19, x23
    add x0, x0, #1
    sub x1, x9, #1
21: cbz x1, 6f
    ldrb w10, [x0]
    and w10, w10, #0xc0
    cmp w10, #0x80
    b.ne 22f
    add x0, x0, #1
    sub x1, x1, #1
    b 21b
22: bl Lparse_int
    cbz w1, 6f
    mov w25, w0
    ; a number with a name
    adrp x9, Lkn_tab@PAGE
    add x9, x9, Lkn_tab@PAGEOFF
    adrp x10, Lmouse_tab@PAGE
    add x10, x10, Lmouse_tab@PAGEOFF
    adrp x11, Lcounts@PAGE
    add x11, x11, Lcounts@PAGEOFF
    ldr w11, [x11, #12]
    mov w12, #3
    cmp w24, #0
    csel x9, x9, x10, eq
    csel w11, w11, w12, eq
3:  ldr w10, [x9, #8]
    cmp w10, w25
    b.eq 5f
    add x9, x9, #16
    subs w11, w11, #1
    b.ne 3b
    mov x0, x26
    mov x1, x22
    mov x2, x23
    bl _memcpy
    add x0, x26, x23
    mov w9, #'.'
    strb w9, [x0], #1
    sxtw x1, w25
    bl _rt_itoa
    mov x0, x26
    b 9f
5:  ldr x0, [x9]
    b 9f
6:  CSTR x0, "key.keyboard.unknown"
    b 9f
7:  adrp x9, Lkn_tab@PAGE
    add x9, x9, Lkn_tab@PAGEOFF
    lsl x0, x0, #4
    ldr x0, [x9, x0]
    b 9f
8:  mov x0, #0
9:  LEAVE

; _key_code(x0 cstr name) -> w0 macOS virtual key code, 256 + button, or -1 when unbound or absent on a Mac
FN _key_code
    ENTER
    mov x19, x0
    bl _strlen
    mov x20, x0
    mov x1, x0
    mov x0, x19
    bl Lkn
    tbnz x0, #63, 1f
    adrp x9, Lkn_tab@PAGE
    add x9, x9, Lkn_tab@PAGEOFF
    add x9, x9, x0, lsl #4
    ldr w0, [x9, #12]
    b 9f
1:  mov x0, x19
    mov x1, x20
    bl Lmouse
    cbz x0, 2f
    adrp x9, Lmouse_tab@PAGE
    add x9, x9, Lmouse_tab@PAGEOFF
11: ldr x10, [x9], #16
    cmp x10, x0
    b.eq 12f
    ldr x10, [x9]
    cbnz x10, 11b
12: ldr w0, [x9, #-4]
    add w0, w0, #256
    b 9f
2:  ; key.mouse.N is button N - 1
    mov x0, x19
    CSTR x1, "key.mouse."
    mov x2, #10
    bl _strncmp
    cbnz w0, 8f
    add x0, x19, #10
    sub x1, x20, #10
    bl Lparse_int
    cbz w1, 8f
    cmp w0, #1
    b.lt 8f
    cmp w0, #32
    b.gt 8f
    add w0, w0, #255
    b 9f
8:  mov w0, #-1
9:  LEAVE
; _key_name(w0 code) -> x0 cstr. The other way round, for binding a pressed key
FN _key_name
    cmp w0, #256
    b.hs 3f
    adrp x9, Lkn_tab@PAGE
    add x9, x9, Lkn_tab@PAGEOFF
    adrp x10, Lcounts@PAGE
    add x10, x10, Lcounts@PAGEOFF
    ldr w10, [x10, #12]
1:  ldr w11, [x9, #12]
    cmp w11, w0
    b.eq 2f
    add x9, x9, #16
    subs w10, w10, #1
    b.ne 1b
    adrp x9, Lkn_tab@PAGE               ; the first row is the unbound key
    add x9, x9, Lkn_tab@PAGEOFF
2:  ldr x0, [x9]
    ret
3:  sub w0, w0, #256
    adrp x9, Lbtn_names@PAGE
    add x9, x9, Lbtn_names@PAGEOFF
    cmp w0, #8
    mov w10, #8
    csel w0, w0, w10, lo
    ldr x0, [x9, w0, uxtw #3]
    ret
.section __DATA,__const
.p2align 3
Lbtn_names:
    PS "key.mouse.left"
    PS "key.mouse.right"
    PS "key.mouse.middle"
    PS "key.mouse.4"
    PS "key.mouse.5"
    PS "key.mouse.6"
    PS "key.mouse.7"
    PS "key.mouse.8"
    PS "key.keyboard.unknown"
.text

; _key_count() -> w0, _key_opt(w0 i) -> w0 option index, _key_info(w0 i, x1 cstr *name, x2 cstr *category)
FN _key_count
    COUNT w1, 1
    COUNT w0, 2
    sub w0, w0, w1
    ret
FN _key_opt
    COUNT w1, 1
    add w0, w0, w1
    ret
FN _key_info
    COUNT w3, 1
    add w0, w0, w3
    ODP x10, w0
    ldr x11, [x10, #OD_NAME]
    add x11, x11, #4                    ; past "key_"
    str x11, [x1]
    ldr x11, [x10, #OD_NAMES]
    str x11, [x2]
    ret
; _opt_key(x0 OPT*, w1 idx) -> w0 code of the bound key
FN _opt_key
    adrp x9, Lcode_bias@PAGE
    ldr w9, [x9, Lcode_bias@PAGEOFF]
    add x9, x0, x9
    ldrsh w0, [x9, w1, uxtw #1]
    ret

; _opt_conflicts(x0 OPT*, w1 idx, x2 u32 *out, w3 cap) -> w0 mappings with the same key, where at least
; one of the two was changed. keybinds::conflicts
FN _opt_conflicts
    ENTER
    mov x19, x0
    mov w20, w1
    mov x21, x2
    mov w22, w3
    mov w23, #0
    add x26, x19, #OPT_VALS
    ldr x24, [x26, w20, uxtw #3]
    mov x0, x24
    CSTR x1, "key.keyboard.unknown"
    bl _strcmp
    cbz w0, 9f
    mov x0, x19
    mov w1, w20
    bl _opt_is_default
    mov w27, w0
    COUNT w25, 1
    COUNT w28, 2
1:  cmp w25, w28
    b.hs 9f
    cmp w25, w20
    b.eq 2f
    ldr x0, [x26, w25, uxtw #3]
    mov x1, x24
    bl _strcmp
    cbnz w0, 2f
    mov x0, x19
    mov w1, w25
    bl _opt_is_default
    tst w0, w27
    b.ne 2f
    cmp w23, w22
    b.hs 11f
    str w25, [x21, w23, uxtw #2]
11: add w23, w23, #1
2:  add w25, w25, #1
    b 1b
9:  mov w0, w23
    LEAVE

; ---------------------------------------------------------------- the file
; Lapply(x0 OPT*, w1 idx, x2 bytes, x3 len) -> w0 0, or -1 for a syntax error that ends the load
Lapply:
    ENTER JR_SIZE + 32
    mov x19, x0
    mov w20, w1
    mov x21, x2
    mov x22, x3
    ODP x23, w1
    ldr w24, [x23, #OD_KIND]
    cmp w24, #OK_PBOOL
    b.lo La_json
    b.eq La_bool
    cmp w24, #OK_PINT
    b.eq La_int
    cmp w24, #OK_LIST
    b.eq La_list
    cmp w24, #OK_TUT
    b.eq La_tut
    cmp w24, #OK_KEY
    b.eq La_key
    ; plain text
    mov x2, x21
    mov x3, x22
    b La_store
La_bool:
    mov x2, #0
    cmp x22, #4
    b.ne La_store
    ldr w9, [x21]
    MOV32 w10, 0x65757274               ; "true"
    cmp w9, w10
    cset x2, eq
    b La_store
La_int:
    mov x0, x21
    mov x1, x22
    bl Lparse_int
    cbz w1, La_ok
    mov x2, x0
    b La_store
La_tut:
    mov x0, x23
    mov x1, x21
    mov x2, x22
    bl Lfind_name
    cmp x0, #0
    mov x9, #5
    csel x2, x0, x9, ge
    b La_store
La_list:
    mov x0, x19
    mov w1, w20
    mov x2, x21
    mov x3, x22
    bl Llist
    LEAVE
La_key:
    mov x0, x21
    mov x1, x22
    add x2, sp, #JR_SIZE
    bl Lcanon
    cbz x0, La_bad
    mov x2, x0
    mov x3, #-1
La_store:
    mov x0, x19
    mov w1, w20
    bl Lstore
La_ok:
    mov w0, #0
    LEAVE
La_bad:
    mov w0, #-1
    LEAVE
La_json:
    str xzr, [sp, #JR_LIST]
    add x0, x22, #1
    bl _rt_alloc
    str x0, [sp, #JR_BUF]
    str xzr, [sp, #JR_LEN]
    mov w25, #3                         ; an empty value is the empty string
    cbz x22, 1f
    mov x0, sp
    mov x1, x21
    mov x2, x22
    bl Ljson
    mov w25, w0
    tbnz w0, #31, 3f
1:  mov x0, x23
    mov x1, sp
    mov w2, w25
    bl Ldecode
    cbz x0, 3f                          ; not what the codec takes: keeps its value
    cmp w24, #OK_ANYSTR
    b.eq 2f
    mov x2, x1
    mov x0, x19
    mov w1, w20
    bl _opt_set_i
    b 3f
2:  ldp x2, x3, [sp, #JR_BUF]
    mov x0, x19
    mov w1, w20
    bl Lstore
3:  ldr x0, [sp, #JR_BUF]
    bl _rt_free
    asr w0, w25, #31
    LEAVE

; Lkey_is(x0 bytes, x1 len, x2 cstr) -> flags eq when equal
Lkey_is:
    ldrb w9, [x2], #1
    cbz x1, 1f
    ldrb w10, [x0], #1
    sub x1, x1, #1
    cmp w9, w10
    b.ne 2f
    cbnz w9, Lkey_is
    cmp x2, #0
    ret
1:  cmp w9, #0
2:  ret

; _opt_parse(x0 OPT*, x1 text, x2 len): defaults, then the text. Lines end in \n, \r or \r\n, split at
; the first colon, the last of a repeated key counts. OptionsFile::parse without the data fixes
FN _opt_parse
    ENTER 32
    mov x19, x0
    mov x20, x1
    mov x21, x2
    bl Ldefaults
    COUNT w22, 0
    add w0, w22, #2                     ; two extra rows: fullscreenResolution, wasm.compile_timeout_secs
    lsl x0, x0, #4
    bl _rt_alloc
    mov x23, x0                         ; bytes and length per option
    mov x0, x20
    mov x1, x21
    bl Ldup                             ; ends in NUL, for strtod
    mov x28, x0
    mov x20, x0
    add x21, x20, x21
1:  cmp x20, x21
    b.hs 5f
    ; one line: x20 to x24, colon at x25
    mov x24, x20
    mov x25, #0
2:  cmp x24, x21
    b.hs 3f
    ldrb w9, [x24]
    cmp w9, #10
    b.eq 3f
    cmp w9, #13
    b.eq 3f
    cmp w9, #':'
    b.ne 21f
    cbnz x25, 21f
    mov x25, x24
21: add x24, x24, #1
    b 2b
3:  cbz x25, 45f
    mov w26, #0
4:  sub x1, x25, x20
    mov x0, x20
    cmp w26, w22
    b.hs 42f
    ODP x9, w26
    ldr x2, [x9, #OD_NAME]
41: bl Lkey_is
    b.eq 44f
    add w26, w26, #1
    add w9, w22, #2
    cmp w26, w9
    b.lo 4b
    b 45f
42: b.ne 43f
    CSTR x2, "fullscreenResolution"
    b 41b
43: CSTR x2, "wasm.compile_timeout_secs"
    b 41b
44: add x9, x25, #1
    sub x10, x24, x9
    add x11, x23, w26, uxtw #4
    stp x9, x10, [x11]
45: add x20, x24, #1
    b 1b                                ; the \n of \r\n is an empty line, which has no colon
5:  add x24, x23, w22, uxtw #4
    ldp x0, x1, [x24, #16]
    cbz x0, 51f
    bl Ldup
    str x0, [x19, #OPT_WASM]
51: mov w26, #0
6:  add x9, x23, w26, uxtw #4
    ldp x2, x3, [x9]
    cbz x2, 7f
    mov x0, x19
    mov w1, w26
    bl Lapply
    cbnz w0, 8f
7:  add w26, w26, #1
    cmp w26, w22
    b.lo 6b
    ldp x0, x1, [x24]
    cbz x0, 8f
    bl Ldup
    str x0, [x19, #OPT_FSRES]
8:  mov x0, x23
    bl _rt_free
    mov x0, x28
    bl _rt_free
    LEAVE

; _opt_text(x0 OPT*, x1 u64 *len) -> x0 malloc'd text. OptionsFile::serialize
FN _opt_text
    ENTER 80
    mov x19, x0
    mov x20, x1
    stp xzr, xzr, [sp]
    str xzr, [sp, #16]
    mov x0, sp
    CSTR x1, "version:"
    bl Lsb_z
    mov w1, #DATA_VERSION
    bl Lsb_num
    bl Lsb_nl
    ldr x21, [x19, #OPT_WASM]
    cbz x21, 1f
    mov x0, sp
    CSTR x1, "wasm.compile_timeout_secs:"
    bl Lsb_z
    mov x0, sp
    mov x1, x21
    bl Lsb_z
    bl Lsb_nl
1:  COUNT w22, 0
    mov w21, #0
2:  ODP x23, w21
    ldr x24, [x23, #OD_NAME]
    ; Horizon's own options stay out while they have their default
    MOV64 x9, 0x006e6f7a69726f68        ; "horizon"
    ldr x10, [x24]
    and x10, x10, #0x00ffffffffffffff
    cmp x9, x10
    b.ne 3f
    mov x0, x19
    mov w1, w21
    bl _opt_is_default
    cbnz w0, 9f
3:  mov x0, sp
    mov x1, x24
    bl Lsb_z
    mov x0, sp
    mov w1, #':'
    bl Lsb_c
    ldr w24, [x23, #OD_KIND]
    add x9, x19, #OPT_VALS
    ldr x25, [x9, w21, uxtw #3]
    mov w9, #1
    lsl w9, w9, w24
    MOV32 w10, (1<<OK_BOOL)|(1<<OK_PBOOL)
    tst w9, w10
    b.ne 4f
    MOV32 w10, (1<<OK_PSTR)|(1<<OK_LIST)|(1<<OK_KEY)
    tst w9, w10
    b.ne 5f
    MOV32 w10, DBL_KINDS|(1<<OK_FOV)
    tst w9, w10
    b.ne 6f
    MOV32 w10, (1<<OK_NAMED)|(1<<OK_CLOUDS)|(1<<OK_TUT)
    tst w9, w10
    b.ne 7f
    cmp w24, #OK_ANYSTR
    b.eq 71f
    mov x1, x25
    bl Lsb_num
    b 8f
4:  CSTR x9, "false"
    CSTR x10, "true"
    cmp x25, #0
    csel x25, x9, x10, eq
5:  mov x0, sp
    mov x1, x25
    bl Lsb_z
    b 8f
6:  fmov d0, x25
    cmp w24, #OK_USQI
    b.ne 61f
    fsqrt d0, d0
61: cmp w24, #OK_FOV
    b.ne 62f
    scvtf d0, w25
    mov w9, #70
    scvtf d1, w9
    fsub d0, d0, d1
    mov w9, #40
    scvtf d1, w9
    fdiv d0, d0, d1
62: add x0, sp, #32
    bl _num_dtoa
    mov x2, x0
    mov x0, sp
    add x1, sp, #32
    bl Lsb_put
    b 8f
7:  ldr x9, [x23, #OD_NAMES]
    ldr x25, [x9, w25, uxtw #3]
    cmp w24, #OK_TUT
    b.eq 5b
71: mov x0, x25
    bl _strlen
    mov x2, x0
    mov x1, x25
    mov x0, sp
    bl Lgson
8:  bl Lsb_nl
9:  add w21, w21, #1
    cmp w21, w22
    b.lo 2b
    ldr x21, [x19, #OPT_FSRES]
    cbz x21, 10f
    mov x0, sp
    CSTR x1, "fullscreenResolution:"
    bl Lsb_z
    mov x0, sp
    mov x1, x21
    bl Lsb_z
    bl Lsb_nl
10: ldp x0, x9, [sp]
    cbz x20, 11f
    str x9, [x20]
11: LEAVE
; The number x1, or a line end, to the SB at the caller's sp. Uses the caller's sp+32
Lsb_num:
    mov x0, sp
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x0, [sp, #16]
    add x0, x0, #32
    bl _rt_itoa
    mov x2, x0
    ldr x0, [sp, #16]
    add x1, x0, #32
    bl Lsb_put
    ldp x29, x30, [sp], #32
    ret
Lsb_nl:
    mov x0, sp
    mov w1, #10
    b Lsb_c

; Lforeign(x0 path) -> w0 1 when it lies in a Minecraft folder: .../minecraft/... or .../.minecraft/...
; Those are the player's. We never read or write them
Lforeign:
    ENTER
    mov x19, x0
    CSTR x1, "/minecraft/"
    bl _strcasestr
    cbnz x0, 1f
    mov x0, x19
    CSTR x1, ".minecraft/"
    bl _strcasestr
1:  cmp x0, #0
    cset w0, ne
    LEAVE
; _opt_load(x0 OPT*, x1 path) -> w0 0, or -1 when there is nothing to read
FN _opt_load
    ENTER 16
    mov x19, x0
    mov x20, x1
    mov x0, x1
    bl Lforeign
    cbnz w0, 8f
    mov x0, x20
    mov x1, sp
    bl _rt_read_file
    cbz x0, 8f
    mov x20, x0
    mov x1, x0
    ldr x2, [sp]
    mov x0, x19
    bl _opt_parse
    mov x0, x20
    bl _free
    mov w0, #0
    LEAVE
8:  mov w0, #-1
    LEAVE
; _opt_save(x0 OPT*, x1 path) -> w0 0 or -1. The write is atomic
FN _opt_save
    ENTER 16
    mov x19, x0
    mov x20, x1
    mov x0, x1
    bl Lforeign
    cbnz w0, 8f
    mov x0, x19
    mov x1, sp
    bl _opt_text
    mov x21, x0
    mov x1, x0
    ldr x2, [sp]
    mov x0, x20
    bl _rt_write_file
    mov w22, w0
    mov x0, x21
    bl _free
    mov w0, w22
    LEAVE
8:  mov w0, #-1
    LEAVE

; ---------------------------------------------------------------- game rules
.macro RLP r, i
    adrp x9, Lrl_tab@PAGE
    add x9, x9, Lrl_tab@PAGEOFF
    add x9, x9, \i, uxtw #4
    add \r, x9, \i, uxtw #4
.endm
FN _rule_count
    COUNT w0, 4
    ret
FN _rule_info
    RLP x0, w0
    ret
; _rule_find(x0 cstr) -> x0 idx or -1. minecraft: may be left out
FN _rule_find
    ENTER
    mov x19, x0
    CSTR x1, "minecraft:"
    mov x2, #10
    bl _strncmp
    add x9, x19, #10
    cmp w0, #0
    csel x19, x9, x19, eq
    COUNT w21, 4
    mov x20, #0
1:  RLP x9, w20
    ldr x0, [x9]
    mov x1, x19
    bl _strcmp
    cbz w0, 2f
    add x20, x20, #1
    cmp w20, w21
    b.lo 1b
    mov x20, #-1
2:  mov x0, x20
    LEAVE
; _rules_init(x0 i32 *vals)
FN _rules_init
    COUNT w1, 4
    RLP x2, wzr
1:  ldr w3, [x2, #RL_DEF]
    str w3, [x0], #4
    add x2, x2, #RL_SIZE
    subs w1, w1, #1
    b.ne 1b
    ret
; _rule_set(x0 i32 *vals, w1 idx, x2 value) -> w0 0, or -1 and unchanged
FN _rule_set
    RLP x3, w1
    ldpsw x4, x5, [x3, #RL_MIN]
    cmp x2, x4
    b.lt 1f
    cmp x2, x5
    b.gt 1f
    str w2, [x0, w1, uxtw #2]
    mov w0, #0
    ret
1:  mov w0, #-1
    ret
