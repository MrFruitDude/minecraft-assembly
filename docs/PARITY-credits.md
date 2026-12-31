# End poem and credits (src/credits.s)

Ported from Horizon's `horizon-client/src/win_screen.rs`, `game/interface/win.rs`, `seenCredits` of its player file, and
`fs_end_portal` of `horizon-client-render/src/hud.wgsl`.

The texts, the logo and the pictures are read from the player's own install when the screen opens (`_assets_read`, so a resource
pack can replace them) and are freed when it closes. None of them is in this repository or in a test; the data pack needs no change.

## Ported
- The first way out of the End opens the poem, with the credits behind it. Escape or the end of the text sends him home; every
  later way out goes home at once. A server's game event 4 opens it too, and closing it asks that server for the respawn.
- The world goes on during the poem (only the credits alone pause it, `win_screen_pauses`), but without its reader (`won_game` in
  server_travel.rs): no moving, hunger, effects or damage, and mobs, items and blasts take no notice. `_win_out` and `_win_in` stand
  around the tick in main.s, `_win_away` is asked by survive.s. The saved game mode stays the player's own.
  It lasts until the trip home has really begun: when `_port_home` cannot start yet it is asked again the next tick.
- `seenCredits` in the player's file. It is set when the poem opens, so somebody who quits in the middle is home without a
  second poem when he comes back.
- Lines: name in place of PLAYERNAME, hidden names from `LegacyRandom(8124371)`, wrapping at 256, sections, disciplines, titles
  and names with their colors. Scroll speeds with space, control and up; the last line stays in the middle.
- In the End the portal does not make the player wait for its cooldown (portal.s, credits-portal.patch). Otherwise somebody who
  quits during the poem comes back with a cooldown that never ends while they stand in the portal.
- Backgrounds: the End's sky and its 15 layers behind the poem, darkened at the edges; the menu's behind the credits alone,
  going up at half the speed. The music of the credits, which stops with the screen.
- Credits & Attribution in the options, with Credits. The two other buttons open web pages in Horizon and are greyed out here.

## Different or missing
- Horizon's player is in no level while they read. Ours stays at the portal, but every tick passes without them, see above. A command
  with `@s` or `@a` still finds them there.
- Guests of a LAN world go home without the poem; the host does not tell them (event 4).
- The line at the bottom of the title screen is no button to Credits & Attribution.
- The narrator says nothing, and there is no `horizon-ctl credits`.
- A held key is seen 20 times a second, not when it goes down.

## Exports
`_win_credits`, `_ui_win`, `_win_exit(PL*)`, `_win_remote`, `_win_frame(IS*, PL*)`, `_win_music`, `_win_seen`, `_win_reset`,
`_win_nbt_write(NW*)`, `_win_nbt_read(NV*)`, `_win_seat`, `_win_out(PL*)`, `_win_in(PL*)`, `_win_away`. `_win_init` is the window's (win.s), not this module's.

## Tests
- `sh test/credits_run.sh` (test/t_credits.s; `UI_DIR=folder` takes another ui.inc while the live one has no SC_WIN and SC_CREDITS): lines, colors, speeds and the end against the values of win_screen.rs's own tests,
  whose texts are made up; the way out, a guest, a server, the music and the file. With `MCASM_MINECRAFT_DIR` on an install
  also how many lines the real credits have, counted a second time in Python.
- `E2E_BIN=... python3 test/e2e_credits.py OUT` in the test build.
