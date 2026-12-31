# GUI: text.s, gui.s, screens.s

Text, GUI drawing, all screens but the sign-in gate, and the HUD. Ported from `reference/horizon` (files are named in the headers). **The interface is frozen**: `_ui` (UI_*), UF_*, UA_*, SC_*, WE/SV/CW and every `_ui_*` signature. Nothing there has to change. `UI_JUMP` is unused; offset 152 (`UI_SKIN`) is `UI_NOTE` for lists.s and screens.s: a cstr, or 0, shown in red under the world and server lists.

`build/patches/gui.patch` holds every change outside my files: `patch -p1 < build/patches/gui.patch`. It also adds `src/inc/ui.inc` with the constants above for main.s. If gfx.s, world.metal, win.s or contract.inc change before it is applied, `python3 build/t_gui/mkpatch.py` makes it again.

## What main.s must do

### Start
1. `_assets_open`, `_pack_open`, `_recipe_init`, `_model_init`, `_gfx_init`.
2. **Do not call `_assets_close`** any more: pictures are read from the jar when first shown. It is a file mapping, not 42 MB of memory.
3. `_opt_new`, `_opt_load(OPT*, path)`, put the OPT* into `_ui+UI_OPT`.
4. `_gui_open`, `_text_open`, `_ui_open`, in this order. All work without the pack and models (keys and empty slots are shown instead).
5. Fill `_ui`: UI_ACTION, UI_INV, UI_VIT, UI_NAME, UI_VERSION, UI_FLAGS (UF_WORLD while a world is there), UI_MAXHP (20.0), UI_ATTACK (1.0), UI_PROGRESS (-1.0).
6. An HV buffer of 8192 quads (786,432 bytes). The fullest test frame had 1,502; `_gui+24` (u32) counts quads that did not fit.

### Every frame
```
_win_poll -> _gui_begin -> Lui_events -> the game's own input -> ticks -> set UI_PART, UI_ATTACK
-> _ui_hud (only with a world) -> _ui_draw -> w0 = _gui_end -> FP_HUD = buffer, FP_HUDQUADS = w0 -> _gfx_frame
```
- `_gui_begin(HV*, w1 8192, w2 px w, w3 px h, w4 scale, w5 mouse x, w6 mouse y (i32 px), x7 _rt_time_ns)`; scale = `_gui_scale(px w, px h, option guiScale, option forceUnicodeFont)`, 0 = auto.
- `_gui_end` uploads new pictures, so it must come before `_gfx_frame`.
- Mouse: `_win_grab(_ui_top() == 0 && focus)` every frame; it is idempotent. UA_RESUME is then only a hint.
- `_ui_top() != 0`: no walking, looking, mining or using, whatever IS_KEYS and IS_BUTTONS say. The world goes on unless `_ui_paused()`.
- **A mouse button that is down while a screen is open must not mine, attack or use after it closes**: buttons act on the press, so Back to Game and Respawn leave it held. Keep a mask: while `_ui_top() != 0`, `held |= IS_BUTTONS`; every frame `held &= IS_BUTTONS`; the game uses `IS_BUTTONS & ~held`.
- Focus lost with `_ui_top() == 0`: `_ui_show(SC_PAUSE)`.

### Every tick
Set UI_TICK, UI_FLAGS, UI_ARMOR (`_vit_attr` 8), UI_MAXHP (`_vit_attr` 3), then `_ui_tick()`. Health, food, air, XP and effects are read from UI_VIT, the hotbar and UI selection from UI_INV (IV_SELECTED). Furnace open: `_menu_changed(MN*)` after its tick, it refreshes flame and arrow.

### Every input event
Screens get events in order; what they do not take becomes the game's IS_PRESSED, IS_BPRESSED and IS_SCROLL. So E closes an inventory without opening it again in the same frame. Assembled and run with stand-ins (`build/t_gui/glue.sh`); x19 = main's state:
```
Lui_events:                             ; after _win_poll and _gui_begin
    ENTER 32
    stp xzr, xzr, [x19, #G_IS+IS_PRESSED]
    stp xzr, xzr, [x19, #G_IS+IS_PRESSED+16]
    str wzr, [x19, #G_IS+IS_BPRESSED]
    str wzr, [x19, #G_IS+IS_SCROLL]
1:  mov x0, sp
    bl _win_event
    cbz w0, 9f
    ldp w20, w21, [sp, #IE_TYPE]        ; type, code
    ldp w2, w3, [sp, #IE_MODS]          ; mods, x
    ldr w4, [sp, #IE_Y]
    cmp w20, #IE_REPEAT
    b.hi 2f
    mov w0, w21                         ; key down
    mov w1, w2
    bl _ui_key
    cbnz w0, 1b
    cmp w20, #IE_KEY
    b.ne 1b
    lsr w9, w21, #3
    add x10, x19, #G_IS+IS_PRESSED
    and w11, w21, #7
    mov w12, #1
    lsl w12, w12, w11
    ldrb w11, [x10, w9, uxtw]
    orr w11, w11, w12
    strb w11, [x10, w9, uxtw]
    b 1b
2:  cmp w20, #IE_CHAR
    b.ne 3f
    mov w0, w21
    bl _ui_char
    b 1b
3:  cmp w20, #IE_DOWN
    b.lo 1b                             ; key up
    cmp w20, #IE_SCROLL
    b.eq 4f
    mov w0, w21                         ; mouse button
    cmp w20, #IE_DOWN
    cset w1, eq
    bl _ui_mouse
    cbnz w0, 1b
    cmp w20, #IE_DOWN
    b.ne 1b
    mov w9, #1
    lsl w9, w9, w21
    ldr w10, [x19, #G_IS+IS_BPRESSED]
    orr w10, w10, w9
    str w10, [x19, #G_IS+IS_BPRESSED]
    b 1b
4:  ldr s0, [sp, #IE_LINES]
    bl _ui_scroll
    cbnz w0, 1b
    ldr s0, [sp, #IE_LINES]
    ldr s1, [x19, #G_IS+IS_SCROLL]
    fadd s0, s0, s1
    str s0, [x19, #G_IS+IS_SCROLL]
    b 1b
9:  LEAVE
```
Then with `_ui_top() == 0`, by bound key (`_opt_key(OPT*, _opt_find("key_key.inventory"))`, looked up once): Escape `_ui_show(SC_PAUSE)`; `key_key.inventory` opens MK_INVENTORY; `key_key.chat` `_ui_chat_open("")`; `key_key.command` `_ui_chat_open("/")`; hotbar keys and wheel set IV_SELECTED.

`_opt_key` returns 0..255 = virtual key code (bit in IS_KEYS, IS_PRESSED), 256 + n = mouse button n (bit n in IS_BUTTONS, IS_BPRESSED), -1 = not bound. Any action can be on a mouse button and attack or use on a key, so test through one function that knows all three. While a screen is open `_ui_key` returns 1 for every key.

### Opening a container
```
_ui_only(0)                                     ; closes an open one first (UA_CLOSED), before MN is reused
_menu_open(MN*, MK_*, IV*, BE* or 0, LVL*)      ; 0 = could not
_menu_set_drop(MN*, fn, ctx); MN_FLAGS = creative; MN_ID
_ui_container(MN*, title or 0)
```
| Kind | Block entity | |
|---|---|---|
| MK_INVENTORY | 0 | with UF_CREATIVE this becomes the creative screen by itself |
| MK_CRAFTING | 0 | set MN_POS |
| MK_CHEST | BE, 27 slots | double: `_menu_open_pair`; ender chest, minecart, server: `_menu_open_items` |
| MK_FURNACE, BLAST, SMOKER | BE, 3 | `_menu_changed` after each of its ticks |
| MK_DISPENSER, HOPPER, SHULKER | BE, 9, 5, 27 | a dropper passes `_gui_tr("container.dropper")` as title |
Title 0 = BE_NAME, else vanilla's word for the kind. Slot positions come from MN_SLOTS only. The workstations (MK_STONECUTTER to MK_MERCHANT) are described below.

- **`_menu_click` is called by the screen, never by main.** Before it: UA_SLOT (x1 slot, x2 button, x3 mode); return 0. A server client that sends the click itself returns 1 and the screen does nothing. After it: UA_CLICKED with its bits (2 = cooking starts over, 4 = equip sound; then `_menu_taken` for furnace XP).
- **`_menu_close` is called by main**, on UA_CLOSED: `_menu_close(MN*, fn, ctx)`. It comes for every way of closing (Escape, E, `_ui_only`, death, disconnect). Block broken or too far away: `_ui_only(0)`.
- Creative: UA_PICK (x1 slot, x2 SK*) tells which inventory slot changed; only a server client needs it.

### UI_ACTION(w0 UA_*, x1, x2, x3) -> x0, return 0 when in doubt
Needed first: UA_CLICK `ui.button.click`; UA_QUIT; UA_SLOT, UA_CLICKED, UA_CLOSED as above; UA_RESPAWN `_vit_respawn` (the screen closes itself); UA_LEAVE save, close the world, then `_ui_only(SC_TITLE)`; UA_OPTION apply option x1; UA_SAVE `_opt_save`; UA_CHAT x1 text; UA_BUBBLE `ui.hud.bubble_pop`. The others belong to the title, world and server screens and are explained in `ui.inc`.

Death: UI_CAUSE = message, `_ui_only(0)`, `_ui_show(SC_DEATH)`, UF_HARDCORE if so; its buttons wake after a second, as in vanilla. Overlays: `_ui_action(cstr)`, `_ui_title`, `_ui_title_times`, `_ui_boss`, `_ui_chat(cstr, w1 1 = system)`.

### What goes away
- `hud.s`: `_hud_build` and HS are replaced by `_ui_hud`. F3 has no replacement: draw its lines after `_ui_hud` with `_gui_fill(x, y, w, h, 0x90505050)` and `_text_draw(cstr, x, y, 0xffe0e0e0, 0)`, 9 pixels apart.
- The block picker (G_PICKER, HS_OPEN, HS_HOVER, `Lselect` from it): the creative screen. PL_HOTBAR: IV_SLOTS 0..8.
- `_font_build`, `_assets_font`, `_gfx_set_font`: only the gate still uses them.

## The patch
- **contract.inc**: `HL_GUI 0x40000`, `HL_INVERT 0x80000`, `HL_GLINT 0x100000`; IE_* (24-byte input event), IM_SHIFT 1, IM_CMD 2 (Command or Control). HV stays 24 bytes: x, y f32 px, u, v f32, color 0xAABBGGRR, layer u32; corners TL, BL, BR, TR.
- **gfx.s**: `_gfx_set_gui(rgba, w, h)`, `_gfx_gui_rect(rgba base, x, y, w, h)`, `G_GUI`, fragment texture 2 in the HUD pass. Draw order, blending and passes stay: the HUD is last, quads in list order.
- **world.metal**: `hud_vs` keeps texel coordinates for HL_GUI. `hud_fs` gets `texture(2)` and `[[color(0)]]`: HL_GUI reads the texel times color; + HL_INVERT is vanilla's inverting crosshair; + HL_GLINT the glint; HL_SOLID + HL_INVERT marks selected text.
- **win.s**: `_win_event(IE*)` -> 1 or 0: key, repeat, up, character, button down and up, wheel, in order, each with modifiers and mouse pixel. 256 per poll. IS is unchanged. Not checked: dead keys (´ then e) and input methods; `characters` of the key event may not compose them.

## Tests
With the patch applied (they need `_gfx_set_gui`):
```
mkdir -p build/t_gui
tools/t.sh screens gui text assets font json pack item menu recipe options nbt rng model gfx ime ../test/stub_gui
tools/t.sh gui text assets font json pack item model nbt gfx
```
- screens: 47 pictures each at 854x480 and 1281x722 (GUI 427x240 and 641x361); clicks, drags, keys, typing, rebinding, pause, death and respawn: 0 failures. With `ASFLAGS="-Wa,-defsym,BARE=1"` (no pack, no models): 0 failures.
- gui: GUI scale, glyph widths, wrapping, text field, sprites: 0 failures.
- `build/t_gui/wine.sh`: the patched win.s with made-up events and no window: 0 failures. `test/t_win.s` opens a window, so it was not run with the patch.
- `build/t_gui/glue.sh`: the event loop above: 0 failures.

The pictures were compared by eye with the layout in Horizon's source, not pixel by pixel with Horizon or vanilla. Since then the title, world, server, create, pause and loading screens have run in the test build of the game by script (640x360).

## Simplified
Glint pattern scale; creative search does not know `#tag`; some creative tab icons were chosen without a source; effect icons blink with libm's cos; the player figure has no held items, cape or trims and uses the default skin; the shield icon looks narrow and was not compared with vanilla.

## Missing
- Greyed out: Realms, friends, re-create, customize, game rules, experiments, data packs, telemetry, credits, font settings.
- Warning of a world border; saved hotbars; subtitles; the narrator.
- Tooltips: the spawn egg that does not work in Peaceful, the warning about commands for operators, items a level's features leave out, how many components a stack has (advanced), a stack without its `potion_contents` or `rarity`, trims with a pattern of their own.
- Chat: signatures, suggestions on a server.
What each newer screen leaves out stands in its section below.

## Effects beside the inventory
In screens.s, nothing to call: `eff_panels` draws them from UI_VIT beside the survival and creative inventories (inventory_effects.rs). At least 32 GUI pixels must be free there, from 120 on with names; more than five move together; what is cut off or left out is in a tooltip. While they show, the HUD leaves its own effect icons out.

## Panorama, blur and saving indicator
The screens ask through `_gfx_back` (GB in ui.inc), the renderer does it (`backdrop.patch`: gfx.s, world.metal, main.s). Without the patch the screens keep their plain background. From Horizon's title_screen, gui_render and hud; numbers in the functions' headers.

- **Panorama:** six pictures of the player's own install, decoded on six threads after the title is up, so it appears a few frames later; the memory goes back when a world opens. Pictures of resource packs are not used. Grey when the install has none.
- **Blur:** behind every screen that is not marked SF_CLEAR, radius from menuBackgroundBlurriness. What was drawn before the screen (world, HUD, panorama) is blurred, the screen itself is not.
- **Saving indicator:** `_ui_saving` (u32), set while the background save runs; follows showAutosaveIndicator and fades as in Horizon.
- Tests: `TN=back` of test/t_back.s with the patched renderer, then test/back_ref.py, which works the pictures out independently: panorama at most 0.87 of 255 off over all six faces, blur 5 and 10 the same. A real window and a change of its size: read, not run. In the whole game: test/e2e_back.py.

## Workstations
All ten screens are in screens.s ("workstations"): stonecutter, anvil, enchanting table, brewing stand, grindstone, smithing table, loom, cartography table, beacon, merchant. Layout, order and colours: Horizon's stations.rs, trading.rs and the vanilla screens named in the functions' headers. Rules are elsewhere: work.s and villager.s.

- **In:** slots from MN_SLOTS in vanilla's order, numbers from MN_DATA, the rest from UI_WORK (WV in ui.inc). A merchant's offers come from villager.s when `_ui_trades` = {`_vil_ts`, `_vil_cost_a`} is set.
- **Out:** UA_BUTTON x1 (vanilla's button numbers; 0 back = refused, no sound), UA_NAME x1 text as shown, UA_BEACON x1, x2 effect id + 1 (UA_CLOSED follows), UA_TRADE x1 offer.
- The anvil's name field takes the keys while there is something to name. Lists scroll with the wheel and by their handle; the repeat key (R) takes the last trade again.
- gui.s: `_gui_book`, `_gui_banner`, `_gui_stand` (armor stand with a piece on it), `_gui_runes`.
- The cartography table shows the map itself (`map_at`, `map_pic`: maps.s, six places in the atlas) with the marks and names an item frame shows. test/tablemap_ref.py works the preview out again from a made-up map: 0 pixels wrong at both sizes; the marks were looked at.
- Test: `TN=station tools/t.sh screens gui text assets font json pack item menu recipe options nbt rng model gfx ../test/stub_gui`: 37 pictures each at 854x480 and 1281x722 in `build/t_station`, and clicks, keys, typing, wheel and dragging on all of them.
- The enchanting table's runes spell the game's own list, read from `EnchantmentNames` in the player's jar while the game runs (`_ui_rune`, test/t_rune.s, test/rune_ref.py: 62 words and 3000 rows, 0 wrong); without it words of our own.
- Simplified: the smithing table's stand shows armor only, without trims. The mouse pointer keeps its shape.

## Signs
`_ui_sign(LVL*, w1 x, w2 y, w3 z, w4 1 = back)` opens the editor (screens.s, SC_SIGN; Horizon's sign_edit.rs): standing, wall and hanging signs, both sides, the sign's colour, four lines with vanilla's width limit, Done or Escape. What was written goes into the sign through `_be_sign_line` and, on a server, out through `_rm_sign`. The editor closes by itself when the sign is gone or the player is four blocks beyond their reach.

- Who opens it: blkgame.s after placing one and on a click (`sign-block.patch`), remote.s when the server says so (`sign-wire.patch`). A client never opens it by itself on a server.
- Tests: `TN=sign` of test/t_sign.s; test/e2e_sign.py plays it in the game, in a world of our own and on a local server.
- Simplified: text sits on whole GUI pixels; lines with styles or translations lose them when edited; clicks on commands in a sign are not run; Tab does not reach Done.

## The creative tabs and tooltips
`cv_begin` and `cv_make` in screens.s make the stacks with components: potions, tipped arrows, enchanted books, paintings (`_hang_presets`), goat horns, suspicious stews, ominous bottles, rockets, the ominous banner. `own_lines`, `song_line`, `last_lines` and `fx_mods` are what the tooltips say beyond names, enchantments and attributes. `_ui_creative(w0 tab) -> x0 SK*, w1 n` and `_ui_tip_lines(SK*, w1 picker) -> x0 lines, w1 n` are for tests.

- src/inc/tiplines.inc (in screens.s) has the rest: names and lore with their own colours and parts (`styled`, through `_sb_comp` of score.s), tropical fish, unknown loot, loaded crossbows with what their arrows say, stars of rockets, dynamic heads, the sulfur cube's block, both sides of a sign, spawners, `can_break` and `can_place_on`, and attributes from the stack, the item and its enchantments by slot group. `tip_body` is a tooltip without its name, `tip_get` a component unless `tooltip_display` hides it.
- An item's lines are wrapped at 170 pixels and the gap follows the whole name (`tl_wrap`), unless `tooltip_display` has `split_lines` off; a trade offer's and those of an item in the chat stay whole. A bundle's contents stand under its name (`tip_of`, `bdl_draw`, `_gui_tooltip_image`): the cells, `+N`, the bar, the empty one's words, the chosen stack's name above; also with something in the hand. bundle.s does the rest: `_bdl_scroll` from `_ui_scroll`, `_bdl_hover` every tick and at closing, `_bdl_unselect` before a Shift click or a swap. The sideways wheel does not arrive (client.s hands on one number). Test: `TN=bundletip`, then test/bundletip_ref.py (81 places against Horizon's layout, 0 wrong); in the game e2e_bundletip.py, which needs the test command `wheel`.
- Not as Horizon: a base value with nothing added is told (diamond hoe), because the game's own list has its heading.
- Test: `python3 -I test/tips_ref.py make`, `TN=tips` of test/t_tips.s, `python3 -I test/tips_ref.py`: 50 stacks written as in a command, 174 lines letter by letter with colour and slant against lines worked out from the language file.
- Test: `TN=creative` of test/t_creative.s, then `python3 -I test/creative_ref.py CREATIVE-INVENTORY.JSON` with the list Horizon takes from the game itself: all 14 tabs, 4266 stacks (743 with components) in order, 2069 tooltips, all the same. That list was made without a player, so the lines for attack damage and speed are left out of the comparison, as are colours and empty lines; those were only looked at.
- Without snbt.s or hanging.s in the program the plain items stand there.

## tablist.s: the player list and the sidebar
| Call | |
|---|---|
| `_side_init()` | once, after `_sb_init`. `_ui_hud` then draws the sidebar through `_ui_side`, between the title and the chat, as hud.rs does. client.s needs no call |
| `_side_draw()` | the sidebar alone |
| `_tab_draw(w0 1 while the key is held)` | after `_ui_hud`, before `_ui_draw`, in every frame, also with 0: the hearts forget. Draws nothing with F1 or with a screen open; in a world of our own only while an objective is in the slot `list` |
| `_tab_text(cstr or 0, w1 PT_HEADER or PT_FOOTER)` | the two texts of packet 126 |
| `_tab_login(ctx, fields)` | PCB_ON[51]: takes `online_mode` (field 25); only then heads are shown. A world of our own always shows them |
| `_tab_clear()` | when a connection ends |

- Players come from `_play_info_each`, teams and scores from score.s (`_sb_team_of`, `_sb_name`, `_sb_list_kind`, `_sb_list`, `_sb_sidebar`). Order, 80 at most, columns of 20, colors, bars, scores, hearts: tab_list.rs. Sidebar: hud_overlays.rs `sidebar_draws`.
- Everybody has the default skin of their uuid. Dinnerbone and Grumm are upside down even when they are too far away to be in the world (Horizon: only when near).
- A spectator's name is italic all through; Horizon leaves parts upright that say so themselves.
- Missing: the narrator. Names keep only the 16 colors.
- Teams, scores, the sidebar and the list ran in the game on a local server (`test/e2e_book.py`, pictures looked at); the list in a world of our own has no test in the game.
- Test: `TN=tablist tools/t.sh tablist screens gui text assets font json pack item menu recipe options nbt rng model gfx score netbuf ../test/stub_gui`: order with and without teams, the first 80 of 100, when nothing is drawn, numbers, hearts and their blinking by the number of quads, the sidebar's edges for widths worked out by hand; pictures `build/t_gui/tab_*.bmp`.

## lists.s: worlds and servers

Fills UI_WORLDS and UI_SERVERS. Main thread only; the pings run on net.s's threads and are taken over in `_lists_poll`. Rules from title.rs, title/world_folder.rs, title/world_management.rs, multiplayer.rs and horizon-protocol/src/servers.rs.

| Function | |
|---|---|
| `_lists_init(cstr data folder)` -> 0/-1 | once, before the title; reads nothing yet |
| `_lists_poll()` | once a frame |
| `_lists_action(w0 UA_*, x1, x2, x3)` -> 1 handled | UA_WORLDS, UA_SERVERS, UA_REFRESH, UA_DELETE, UA_RENAME, UA_SV_* |
| `_lists_worlds(cstr saves or 0)` -> count | newest first |
| `_lists_world_path(x0 index or WE*)` -> cstr or 0 | 0: locked, damaged or with a link inside; UI_NOTE says why |
| `_lists_create(const CW*, char *path, x2 cap)` -> 0/-1 | makes the empty folder with a free, safe name; save.s fills it |
| `_lists_name(cstr typed, char *out, x2 cap)` | the name for `_save_new`: trimmed, or the translated "New World" |
| `_lists_seed(cstr, i64 *out)` -> 1, or 0 for a random one | number, else Java's String.hashCode |
| `_lists_rename(x0, cstr)`, `_lists_delete(x0)` -> 0/-1 | |
| `_lists_server_addr(x0 index or SV*)` -> cstr | as typed |
| `_lists_addr(cstr typed, char *host, x2 cap, u32 *port)` -> 1/0 | for UA_JOIN and UA_CONNECT; 25565 without a port |

- WE_FLAGS has two more bits: 4 open in another game, 8 no usable level.dat. Such a world is listed in red; it can be selected and (when not open) deleted, not played or renamed.
- The lock is flock on `session.lock`, as in save.s. The world this process has open counts as open too, so after leaving a world save.s must let go of it.
- Delete and rename work on folder descriptors below our own `saves`, never through a symbolic link; links inside a deleted world are removed, not followed. Rename changes only the bytes of LevelName.
- `servers.dat` is read again before each change. It is not written when it is a link, cannot be understood in full, or was changed by someone else since it was read. Written to a new file, then renamed over.
- A ping that takes longer than 5 s counts as unreachable. 32 at once. New server pictures are written once, after all have answered.
- Limits: 800 worlds (the newest) and 800 servers, 64 worlds with a picture, 256 hidden servers.
- Missing: `?query` and `id@` parts are dropped, names outside ASCII are refused (no IDN), no ping of servers before 1.7, no list of players on hover, one text for every failed connection, server text colors go to the nearest of the 16, unknown extra keys of a server's entry are dropped (as Horizon does), no recovery from level.dat_old, no backup, no re-create, no upgrade or downgrade warning.

Games of the local network (`lan_poll`, `draw_lan` in screens.s; multiplayer.rs): below the servers the line that says they are looked for, then a row for each that lanfind.s heard, at most 64. The search runs only while the list is the screen shown; Refresh starts it again. Return, Join Server or a second press joins through UA_CONNECT at the address the announcement came from, never at the one in its text; without a port the address is empty and refused. Edit and Delete stay off. Not spoken by the narrator. Test: `TN=lanrows` of test/t_lanrows.s, with a made-up lanfind.s (never link the real one there); in the game test/e2e_lan.py, on the loopback interface.

Tests, all on 127.0.0.1 and in build/t_lists, about 7 seconds each:

```
tools/t.sh lists net netbuf netcrypt nbt rng json http pack assets font
ASFLAGS="-Wa,-defsym,SAVE=1" tools/t.sh lists net netbuf netcrypt nbt rng json http pack assets font save \
    blockent blocks gfx item jmath jobs level light mesher recipe stream world
```

## book.s and bookwire.s: the recipe book

Ported from `game/items/recipe_book.rs`, `recipe_book.rs`, `menu/place.rs` and `horizon-protocol/src/packets/recipes.rs`. The inventory, the crafting table and the three furnaces have the button; screens.s asks the book through the pointer `_ui_book`, so without `_book_init` everything is as before.

| Call | Meaning |
|---|---|
| `_book_init()` -> displays | once, after `_pack_open`, `_recipe_init` and `_ui_open` |
| `_book_reset()` | nothing known, books closed: before a world is read and after a server is left |
| `_book_tick(const IV*, w1 in water)` -> learned | once a tick in a world of our own. Needs the pack row `mcasm/recipe_unlocks`; without it nothing is learned this way |
| `_book_learn(w0 recipe)`, `_book_forget(w0 recipe)` -> 1 changed | for /recipe and the like |
| `_book_nbt_write(NW*)`, `_book_nbt_read(const NV* player)` | compound `recipeBook` of the player |
| `_bw_on_add`, `_bw_on_remove`, `_bw_on_settings`, `_bw_on_ghost` | listeners of play.s for packets 76, 77, 78, 65 |
| `_bw_place(w0 display, w1 all)`, `_bw_changed(w0 book, w1 open, w2 filter)` | send place_recipe and recipe_book_change_settings |
| `_book_known` u8[4096], `_book_open` u8[4], `_book_filter` u8[4] | by recipe: 1 known, 2 new, 4 told to the list; by book: crafting, furnace, blast furnace, smoker |

Actions: UA_RECIPE 28 (x1 display, x2 all; 1 = a server does it, 0 = the book does), UA_BOOK 29 (x1 book, x2 open, x3 filter), UA_PLACED 30 (x1 BE* or 0, x2 const SK* the furnace's input before: `_be_input_changed`, `_lvl_be_changed`, `_sv_hotbar`).

Wiring: `build/patches/book-wire.patch` (Makefile, ui.inc, main.s, survive.s, remote.s) and `build/patches/book-pack.patch` (tools/pack: the unlock row, read from the install's advancements; the pack has to be built again).

- The list's order is that of Java's hash map, as in Horizon. On a server the order comes from the packets.
- A server's entry is shown with our recipe of the same number when result and category agree, else with another of the same result and category, else not at all. So recipes of a data pack or plugin that make something new are missing, and one with other ingredients shows ours (what is placed is always the server's).
- Simplified: search looks at the tooltip lines and ignores case only for ASCII. Potions and dyed things show the plain item. Whether something can be made is asked per recipe, not per number of maps copied.
- Entries a server wants told (flag 1) show the recipe toast, each recipe once per packet (`_toast_recipes`, toast.s). A recipe no tab shows goes by its number and only when it makes the same item.
- Missing: learning what a furnace has cooked when its result is taken; the button's joke in Pirate Speak.

Tests:
- `TN=book tools/t.sh book screens gui text assets font json pack item menu recipe options nbt rng model gfx ../test/stub_gui`, then `python3 -I test/book_ref.py`, which works out every tab from the install by itself: 1798 displays, 27 tabs, 60 recipes learned one by one, 0 wrong.
- test/t_bookwire.s (its command is in the file): the recorded sessions' packets, 24 recipes, every one is ours of the same number; made-up packets with every slot display; packets cut or changed at every byte.
- test/e2e_book.py: the game itself, in its own world and on a local server.

## suggest.s: what the chat shows while a command is typed
The list above the line, the gray rest of the chosen completion, the line's colors, what may follow and what is wrong. From chat.rs (ChatScreen, SuggestionList) and horizon-command/src/lib.rs.
- `_sugg_init(TE*)`: once, after `_gc_init` and `_ui_open`; `_ui_chat_field() -> TE*` gives the field. It sets `_ui_sugg`, through which screens.s asks; without it the chat works as before.
- Needs `_cmd_look`, `_cmd_error_at` and `_cmd_node` in command.s and `_gc_suggest`, `_gc_suggestion`, `_gc_suggest_start`.
- `_textedit_style(TE*, const {u32 end byte, u32 color}[], w2 n, cstr rest or 0)` in text.s: colors for a text field and gray text behind its end. The arrays must stay.
- For tests: `_sugg_shown`, `_sugg_text`, `_sugg_hint`, `_sugg_runs`, `_sugg_rect`, `_sugg_place`.
- Keys: up and down choose, Tab takes and then goes on to the next (shift: the one before), Escape hides the list, Tab shows it again. A click takes, the wheel scrolls, a moved mouse chooses. Option autoSuggestions off: only on Tab. Plain chat completes the player's own name, on Tab.
- Not there: anything on a server (no list, no colors, no hints), names of other players in plain chat, the pointing hand over the list, narration, "messages not allowed" lines of the chat option. At most 4096 completions and 8 hints.
- After `/tp Player ` there is no list and an error: both `<destination>` and `<targets>` fit and lib.rs parse_nodes takes the first, which ends there.
- Errors: one line for each argument that could stand there and does not fit, as update_usage_info.
- Test: `test/t_suggest.s`, in the game `test/e2e_suggest.py`; pictures `build/t_gui/sugg_*.bmp`.

## overlay.s: what lies over the whole screen
Block at the eyes, water, vignette, pumpkin, powder snow, portal, nausea, spyglass, from screen_effects.rs and hud_overlays.rs. The fire is entmodel.s's. Only with `_view_mode` 0; sounds always.
- With the HUD hidden (F1) all of them stay as in Horizon, except the spyglass's frame.
- The world border's warning comes from border.s (`_ov_border`). Left out: the view's wobble in a portal. Nausea shows nothing at the default settings. Entering a portal does not close a container.
- Tests: `TN=over` with test/over_ref.py; in the game test/e2e_over.py.

## Loading screen, player data, statistics
- The loading screen with its map of chunks closes once the player's own chunk is lit. Only five states of a chunk are told apart.
- Statistics (test/t_statscreen.s, e2e_statscreen.py): asked again every 500 ms; names are sorted by bytes; the chosen tab clicks again.

## language.s: the languages
`_lng_open()` once, after `_ui_open` and the options; the header has the rest. The list and the texts come from the player's own install.
- Left out: right-to-left shaping, the font screen. Languages that only a pack adds are not in the list, and a pack's file has to be valid JSON (rplang.s reads the English ones leniently). Names that other modules remembered keep the old language until a restart; labels do not. The search ignores case only for ASCII.
- `_lng_reload` (rpload.s calls it after `_lang_reload`): the chosen language again from every active pack and name space, and every remembered label is asked for again, also in English. The same files give the same table, so changing packs back and forth takes no new memory.
- Fonts (text.s): `font/<name>.json` of every pack, the highest first, then the game's own; the first provider that has a character counts. At most 512 files and 256 providers of one file; a sheet in another name space than `minecraft` is looked for in `minecraft`; one refused provider does not refuse its file.
- Tests: test/t_language.s with language_ref.py: all 145 languages, 365638 texts, 0 wrong. Packs and fonts there come from stand-ins for respack.s. In the game: test/e2e_horse.py, its last part.

## advui.s, advown.s, advwire.s: advancements
The screen, a world of our own, a server. `_av_open()` after `_ui_open`; `_ao_open()` and `_aw_open()` after it.
- Left out: dates, the horizontal wheel. Siblings stand in the order of the list.
- An icon gets its components' saved names (`_iw_item`) after it is read: glint, banner patterns and colours show.
- Tests: t_advui.s with adv_ref.py (100 states, 12700 compared, 0 wrong), t_advwire.s with advwire_ref.py (483 packets, 0 wrong), e2e_adv.py.

## chatlink.s: hover and click in the chat
A link is opened only by the button of the question that names it, a command from a server is run only after a question.
- Shift and a click put an insertion into the field where its cursor is; no other click counts then.
- Left out: `custom` and `show_dialog` (build/patches/dialogs-2.patch), the style of a chat type; colors go to the nearest of 16. Every clicked command asks, as the server's command tree is not kept.
- Tests: t_chatlink.s with chatlink_ref.py (160 messages, 0 wrong), e2e_chatlink.py.

## Books in the hand (src/inc/bookedit.inc, part of screens.s)
`_ui_book_use(SK*, w1 slot 0..8 or 40) -> w0 1` opens the written book or the book and quill in that slot; `_ui_book_read(const SK*)` and `_ui_book_edit(const SK*, w1 slot)` are what remote.s calls. Model: Horizon's books.rs. Up to 100 pages of 1024 characters and 14 rows, with the mouse, Shift, double click, copy and paste; signing asks for a title of up to 15. Escape saves nothing. Done and signing go to a server through `_rm_book`; in our own world the stack in the slot is changed, if it is still the same book.

- In a local world, `survive.s` passes the held stack and selected slot to `_ui_book_use`, including slot 40 for the off hand.
- `_text_wrap` with 0x10000 in w2 breaks rows as Horizon's font.rs `split` does; the lectern uses it too.
- Tests: `TN=bookedit` of test/t_bookedit.s: 0 failures. test/e2e_bookedit.py plays it in our own world and on a local server.
- Simplified: the caret and the selection sit on whole GUI pixels; the limits count characters, not UTF-16 units; selectors in a page are not resolved when the book is opened; the `filtered` texts of pages go when a book is edited; a clicked command always asks.

## Needles, the totem, the bed's chat
**Item pictures that follow the player** (`screens.s` `own_items` fills `_gui_own` before each frame, layout in `src/inc/ui.inc`; `gui.s` `own`; Horizon: `game/interface/item_draw.rs` `player_owner`, `horizon-assets/src/item_model.rs`). In every slot: the rod whose hook is out (selected slot, else the other hand), a bow or crossbow being drawn, a crossbow loaded with an arrow or a rocket, and "selected" for packs that ask for it. Tests: `test/t_inuse.s`; in the game `test/e2e_inuse.py` (9 checks, 0 failures; needs `fishing` in MODS).
Simplified: a stack is known by its address, so an equal second bow does not move with the one being drawn, as it does in Horizon.

**Compass, clock, recovery compass** (`gui.s` `needle`; `overlay.s` `world_of` fills `_gui_world` once a tick; layout in `src/inc/needle.inc`). Horizon's wobble and its clock of the sun, spawn, lodestone (`lodestone_tracker`) and last death; without a target, or in another dimension, the needle spins. In our own world the spawn is `_save_ws`'s, the death `_vit_lastdeath`; on a server both come from `_play_dims` (`needle-play.patch`). `needle-vitals.patch` keeps the place of the last death and saves it as `LastDeathLocation`. Items held by others, in frames and on the ground point from where they are.
Tests: `test/t_needle.s` with `test/needle_ref.py` (4000 cases, 0 differ by more than 1e-6), `test/t_over.s`, `test/e2e_needle.py` in the game.
Simplified: spinning needles are the same for everybody; a frame counts from its position, not the middle of its box; an item with a compass's model but another name has no needle; guests in a shared world are not handled.

**Totem** (`overlay.s`): `_ov_totem(const SK* or 0)` when one saved the player (0: a server said so, entity event 35; it looks at the hands and plays the sound), `_ov_totem_of(EN*)` for others (particles and sound), `_ov_shown` appends the picture to the hands' quads. 40 ticks on the screen, 30 of particles. The pose is `entmodel.s` `_entm_build_shown`. The calls are in `client.s`, `vitals.s` and `remote.s`.
Tests: `test/t_shown.s` with `test/shown_ref.py` (40 poses against Horizon's formula, at most 0.000014 of a block off, light within 1.5 of 255), `test/t_over.s`, `test/e2e_totem.py` in the game.
Simplified: only `totem_of_undying`, not every item with `death_protection`; no rumble.

**Leave Bed** (`screens.s` `bed_tick`, `bed_up`): falling asleep opens the chat with the button. The button and Escape get the player up, a line that is sent leaves the chat open, waking closes it unless something was typed. On a server, the client requests waking with `_play_command` 0. The server controls the sleeping position and wake time through `_bg_rbed` and `_bg_rsleep_tick`.
Tests: `test/t_screens.s`, `test/e2e_bed.py` in the game. Simplified: on a server the player's yaw is turned to the bed while it sleeps; drafts of the chat are not kept.

On 2026-12-29 the offscreen client passed the book, bed and totem checks in a local world and on a loopback Horizon server. The book test checks both hands, cancellation, page contents and signing. The totem test waits for setup chat to fade before comparing the center of the frame.

## Lectern and horse (mountmenu.s)
- Lectern: a page ends at 8192 bytes; selectors in it are not resolved; Tab does not reach the page buttons. Tests: t_read.s, e2e_read.py.
- Horse, donkey, mule, llama, camel, nautilus, chest boat. The animal's figure is missing in its black window. From a server 17 columns at most. Our own world has only `horse`. Tests: t_mmenu.s (40000 random clicks: nothing lost or doubled), e2e_horse.py.

## packui.s and the question of a server: resource packs
`_pku_open()` once, after `_ui_open`. It sets `_ui_packs`, through which screens.s asks (AQ_* in ui.inc); without it the option stays grey. Model: Horizon's pack_screen.rs; the packs are respack.s's, reading them rpload.s's.
- Folder looked at once a second; a pack for another version asks first; Done and Escape both keep the choice.
- While `_rl_state()` is not 0 the picture is covered and no input is taken.
- Left out: dropping files on the window (win.s has no such event, so the line about it is not shown), arrow keys in the lists, Horizon's pack browser. The cover is there at once and fades for half a second; its bar shows no real progress.
- The question of a server (SC_PACKASK) comes over whatever is open. Escape is no. A text of the server over 1 MiB is left out, one over 4096 bytes is cut. The answer is not remembered per server.
- Tests: `python3 -I test/packui_make.py build/t_packui/home` and `TN=packui` (its command is in the file): what every click, the wheel and the search do, 150 broken descriptions, 12000 random inputs with no pack lost; `TN=packask`; in the game e2e_packs.py and e2e_packask.py.
