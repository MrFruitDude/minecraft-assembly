# Input methods: ime.s

Text that is composed before it is typed: accents made of two keys, Chinese, Japanese, Korean, the system's list of emoji.
After Horizon's `crates/horizon-client/src/game/interface/ime.rs` and `crates/horizon-client-render/src/preedit.rs`. What
winit does there for the window, `ime.s` does with AppKit's `NSTextInputContext` and a client of its own (`NSTextInputClient`).

## Functions

| Function | Who calls it |
|---|---|
| `_ime_draw()` | `client.s` after `_ui_draw`, before `_toast_draw`: turns the input method on while a text field has the focus, draws the composition |
| `_ime_caret(w0 x, w1 y, w2 height)` | `text.s`, `screens.s`, `bookedit.inc` where the field with the focus has its caret, in the coordinates being drawn in |
| `_ime_key(x0 NSEvent) -> w0` | `win.s` for each key down: 0 not ours, 1 the composition's, nobody else sees it, 2 note the key, then `_ime_flush` for its characters |
| `_ime_flush()` | `win.s` |

It needs `_win_char(w0 code point)` of `win.s` and `_ui_text_focus() -> w0` of `screens.s`. Everybody has weak stand-ins for
the others' functions, so each part links and works as before without the rest.

## Ported

- An input method is asked for only while `_ui_char` would give a character to a field: chat, searches, names, signs, books. Keys of the game are never composed.
- The composition stands under the caret in the box `widget/preedit`, moved left at the right edge and above the field at the bottom. The part being converted is underlined, or all of it. Its caret blinks every 300 ms.
- The system's list of candidates keeps off the composition, or off the caret when there is none.
- Keys that belong to a composition are not seen by the screen: Return takes the text and does not send the chat, Escape drops it and does not close the screen.
- Losing the focus drops the composition. Control characters are left out of what is typed.

## Different on purpose

- Horizon swallows one key within 50 ms after a composition ended. Here it is the same key, for as long as it is held.
- The list of accents that macOS opens for a held key is off in the game (`ApplePressAndHoldEnabled`, for this process only), so a held letter repeats as before.
- A composition longer than 255 units is cut in the display. What is typed is not cut before 256 characters.

## Missing

- Mod hooks (`ScreenEvent.Preedit`): there are no mods here.
- The text around the caret is not told to the input method, so it cannot convert text that is already typed. Horizon does not do it either.

## Tested

- `sh build/t_entmodel/ime/t.sh` (`test/t_ime.s`, about 90 checks, no window is shown): what is swallowed and what is typed, the seven compositions of `preedit.rs`'s tests, the box at the edges, the place on the screen. The input method is a made-up one. At the end AppKit's own: a letter, Return, and Option+E then E, which gives one accented letter and no key (SKIP on a keyboard without that accent). 16 of 18 planted mistakes are caught; the other two change nothing, the composition is dropped twice there.
- `sh build/t_entmodel/ime/screens.sh`: `t_screens`, `t_sign` and `t_bookedit` with the hooks, and which screens take text and where their carets are.
- **Not tested**: a real Chinese or Japanese input method with its list of candidates. That needs the game's window in front and a person at the keyboard.
