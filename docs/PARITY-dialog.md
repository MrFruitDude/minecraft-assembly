# Dialogs, code of conduct, social screen: dialog.s, dialogui.s, dlgcmd.s, conduct.s, social.s

A server's own windows (vanilla 1.21.6 and later). Horizon: `dialog.rs`, `dialog_screen.rs`, `game/interface/dialogs.rs`,
`quick_actions.rs`, `game/network/server_links.rs`, `administration/commands/extra.rs`, `game/interface/code_of_conduct.rs`,
`social_screen.rs`, `game/network/social.rs`.

| Module | What it does |
|---|---|
| `dialog.s` | Reads a dialog from NBT, lays it out, works out what a button sends. Draws, sends and opens nothing |
| `dialogui.s` | The screen: drawing, mouse, keys, waiting for the server, the warning about leaving. `screens.s` hands on through `_dlgui(DQ_*)` |
| `dlgcmd.s` | `/dialog show` and `/dialog clear` in one's own world |
| `conduct.s` | A server's Code of Conduct, which has to be accepted before play |
| `social.s` | The players of the server in three tabs, with a search box; hiding what somebody says |

All of them share the screen `SC_DIALOG`. What is seen first: the code of conduct, then dialogs, then the social screen.

Signatures stand at the top of each file; records and `DQ_*` in `src/inc/dialog.inc`.

## Ways in

| From | Through |
|---|---|
| Server in play, packets 143, 144 | `remote.s` -> `_dlgui_clear`, `_dlgui_holder` |
| Server while it configures | `net.s` keeps the last one; `remote.s` asks `_net_dialog` each frame |
| A click in chat, book or another dialog | `screens.s` `follow` -> `_dlgui_link` |
| Pause menu | `_dlgui_pause_label`, `_dlgui_pause`: the tag `pause_screen_additions`, else the server's links |
| Key for quick actions (G) | `_dlgui_quick`: the tag `quick_actions` |
| `/dialog` in one's own world | `gamecmd.s` -> `_dlgc_run` |

A server leaves out what the game's own data pack has too. `_dlg_own` reads those from the player's jar.

## Code of conduct

`remote.s` hands the text to `_ui_conduct` and gets the answer through `_rm_conduct`. With the box ticked, `lists.s` keeps the
text's hash in `servers.dat` (`acceptedCodeOfConduct`), for a server that is not in the list as a hidden entry, the newest 16.
The same text is then accepted without asking. The keyboard does nothing on this screen, as in Horizon.

## Reset chat, report details

`net.s` notes a `reset_chat` only when the configuration interrupts play, and `remote.s` empties the chat once play goes on
(`_net_chat_reset`), with the lines the player has typed (`_ui_chat_reset`), as in Horizon. Report details are read past:
Horizon does nothing with them either.

## Social screen

Opened by the key for it (P) or from the pause menu, both only on a server. Hiding lasts until the program ends. `remote.s` asks
`_soc_drops` before a line goes into the chat: what a hidden player says is left out, and with "Hide Matched Names" on also a line
of the server that starts with `<Name>`.

- "Blocked" stays empty: that list is in the player's account, which nothing here asks. The button to report is always off, as in Horizon.
- Not for one's own world while it is open to the LAN.
- Upper and lower case count as the same only for A to Z, in the search and in the order.

## Different from Horizon

- In one's own world a button or link that runs a command runs it at once, as vanilla does. In Horizon a dialog's command button does
  nothing there (`send_unattended_command` returns without a server).
- An input of several lines is edited like one of a single line.
- A link in a text answers over the whole height of its line, not only where its letters are.
- A text input holds at most 8192 characters.
- A `server_links` dialog that the server itself shows lists the links too. Horizon shows them only from the pause menu. Vanilla lists
  them in both, as far as I know; there is no source here to check that against.
- `/dialog show` with a dialog written into the line that cannot be read says it worked and opens nothing. Horizon refuses the line
  (`argument.resource_or_id.failed_to_parse`).

## Missing

- `/dialog` for guests of a world that is open to LAN: only the player of the window sees it.
- Clicks on a sign that show a dialog.
- Dialogs and tags from a data pack in one's own world (`func.s` reads no such files yet).
- The bug report link on the screen after a lost connection. The narrator.

## Tests

- `test/t_dialog.s` with `test/dialog_ref.py`, a second implementation in Python: 4000 made-up dialogs, 72790 placed parts and
  9576 clicks, none differ. The links and the lookup in the jar have checks of their own.
- `test/t_command.s`: five lines for `/dialog` (`build/patches/dialog-command-test.patch`).
- `test/t_net.s` with `tools/mock_mc_server.py` (`build/patches/reset-chat-test.patch`): the chat is reset once after the second
  configuration and not in the first. 0 failures; with a server that does not ask for it the check fails, as it should.
- `test/e2e_dialog.py`: the real game, one's own world, a server that only configures, a real local server. 0 failures.
- `test/e2e_conduct.py`: the real game against a small server that stops at its rules. 0 failures.
- `test/e2e_social.py`: the real game and two other players on a real local server. 0 failures.
- Not played: the chat that reset chat empties, and the key for quick actions.
