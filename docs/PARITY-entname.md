# entname.s and complink.s: names of mobs, hover and click in a line

## entname.s

One store for custom names. The name itself stays where entsave.s keeps an entity's extra tags (`CustomName`, `CustomNameVisible`), so it is saved, loaded and seen by `/data` without a second copy. Two bits of `EN_FLAGS` (`EF2_NAMED`, `EF2_NAMESHOWN`, set by entsave.s) say whether there is one: a mob without a name costs one test.

| | |
|---|---|
| `_name_init()` | once, after `_entsave_init` and `_sb_init` |
| `_name_get(const EN*)` -> `CT*` or 0 | the name ready for the font. Do not free; valid until the name changes |
| `_name_plain(const EN*, out, x2 cap)` -> x0 length | without codes, "" without a name |
| `_name_item(const SK*, out, x2 cap)` -> x0 length | the custom name of a stack, without codes; "" without one |
| `_name_display(const EN*, out, x2 cap)` -> x0 length | the own name, else what its type is called |
| `_name_shown(const EN*)` -> w0 | CustomNameVisible |
| `_name_set(EN*, const NV* or 0)`, `_name_show(EN*, w1)` | write or remove |
| `_name_from_item(EN*, const SK*)` -> w0 | name tag, spawn egg, bucket: 1 when the stack has a custom name |
| `_name_put(NW*, cstr key, const EN*)` | writes the component under that key (buckets) |
| `_name_copy(const EN *from, EN *to)` | conversions and slimes that split |
| `_name_comp(const NV*)` -> `CT*` or 0 | any component for the font; the caller frees it with `_sb_comp_free` |

A name is a whole text component (string, list or compound), as in vanilla. It goes through `score.s` for its styles, so it looks the same in the plate, in chat and in the death line.

Not here: a villager's profession as its name (`_name_display` says "Villager").

Test: `tools/t.sh entname entsave entity item pack rng nbt json jmath score netbuf ../test/stub_level`.

Played on 29 December (screenshots): plate of the aimed mob in its own color, none when looking away, always with CustomNameVisible, dimmed through a wall, team prefix, `nametagVisibility never`, all of it again after loading; a real name tag (with itemuse_names.patch); a death by a named zombie from a saved world.

Chest and other block titles do not come from here: blockent.s keeps them as plain text (`BE_NAME`), so a colored one loses its color. An armor stand that becomes an item takes its name through `_iu_name`, also plain (stand.s `Litself`; `_name_put(NW, "minecraft:custom_name", EN)` would keep the style). Slimes and magma cubes that split hand their name on (hostile.s `Lcube_split`). The boss bar takes its name from here too (boss.s, `_name_get`).

In the game: `test/e2e_names.py OUTDIR`, one's own world, with the distance limit of 64, armor stands and a named spawn egg among it. All pass.

`test/e2e_sneakname.py`, two players on a real local server: the plate of a standing and of a sneaking one, behind a wall and at 28 and 38 blocks. 0 failures. Not played: `/data` on a mob. The name of the item in the item frame one looks at: `docs/PARITY-hanging.md`.

## complink.s

`_link_at(const u8 *tag, x1 len, x2 at, LK *out)` -> w0: 1 a hover, 2 a click, 3 both. `tag` is a component as in a packet, `at` a byte of its text without section-sign codes. The layout of `LK` is in the file. It rests on `_nb_text_at` in netbuf.s, the same walk that makes the text, so inherited events, translations with arguments and `extra` count as they are drawn.

Bit 4 in the result is an insertion (Shift and click). It and the NBT that a click carries stand in `_link_extra` (`LX_*`): the dialog of
`show_dialog`, the payload of `custom`. Kinds of click: link, command, suggestion, copy, page of a book, dialog, custom. The older names
`clickEvent` and `hoverEvent` with `value` or `contents` are read too.

It only looks: nothing is opened, run or copied here. Links must begin with http:// or https://. `open_file` is never handed out, also not
from a server. Chat and books use it (`chatlink.s`, `screens.s`), dialogs too (`docs/PARITY-dialog.md`).

Test: `tools/t.sh complink entname entsave entity item pack rng nbt snbt json jmath score netbuf ../test/stub_level`.
