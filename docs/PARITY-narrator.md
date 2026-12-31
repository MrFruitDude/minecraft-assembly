# Narrator

Source: `src/narrator.s`. Horizon: `horizon-narrator` (`lib.rs`, `speech.rs`, `speech/mac.rs`, `screen.rs`), `screen_narrator.rs`,
`game/interface/narrator.rs`.

## What it does

- Reads chat, system messages and the open screen aloud with macOS's own voice, on a thread of its own.
- Off until the player turns it on, in the options or with Command and B. Four settings: off, all, chat, system. Each change shows a
  toast and is saved.
- A player's message is read with the words its kind of chat has for reading ("Steve says ..."), from the server or the game's own data.
- Screens: title, what has the focus or lies under the mouse, its place among the others, how to use it. Horizon's delays apply.
- 32 sentences wait at most, as in Horizon. The volume is master times voice.
- Test builds (`HARNESS=1`) never speak: `_nar_recent` gives the last 32 sentences.

## Calls

| Call | When |
|---|---|
| `_nar_init(1 with sound, else 0)` | main.s, after `_audio_init` |
| `_nar_option(option)` | main.s, `Lui_options` at `UA_OPTION` |
| `_nar_quit()` | main.s, before `__exit` |
| `_ui_nar`, `_ui_nar_tab` | screens.s tells what happens and where its items are |
| `_nar_dec` | play.s, before and after a player's message |
| `_nar_entry` | remote.s, for each kind of chat |
| `_nar_next` = 1 or 2 | the next line above the hotbar is said at once, or not at all |

Wiring outside main.s and the Makefile: `build/patches/narrator.patch`. Without `narrator.s` the pointers stay 0.

## Tests

`sh test/narrator.sh` (about 12 s). `test/narrator_ref.py` is a second implementation in Python. Compared: 34,033 operations with
6,236 sentences, none wrong. They cover the four settings with every kind of line, the chat types of the game's data and of a server,
700 random screens, the queue, the hot key, and these real screens: title, new world, worlds, servers, options, controls,
accessibility, pause, loading, connecting, death, chat, book and quill. macOS's voice speaks into a file, so nothing is heard.

In the real game (29 December, offscreen, silent, a private build with the patch): an advancement, `/say`, a chat line, `/tellraw`, the
pause screen and Tab through its buttons were read with the right words; a title above the hotbar was not read.

## Not tested

- The voice through loudspeakers.
- A written book, a lectern, the language screen.
- Messages of a real server.

## Different from Horizon, or missing

- Not read: the recipe book, dialogs, the code of conduct, resource packs, advancements, the list of statistics.
- The hint with a new world's folder is not read.
- In a world of one's own `/say` is read as it is shown.
- Servers found on the local network and players in the server list are not read.
- Lines of the F3 keys count as system chat.

## Cost and memory

About 150 KB of zeroed tables and 20 KB of code. The voice and its thread exist only after the narrator is first needed.
