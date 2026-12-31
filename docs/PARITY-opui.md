# Game rules, operator blocks, World Options: the screens

- `src/rulesui.s`: Edit Game Rules. From Horizon's `game_rules_screen.rs`.
- `src/opui.s`: command block (also the one in a minecart), structure block, jigsaw block, test block. From `gi/block_editor.rs`, `administration/command_blocks.rs`,
  `structure_edit.rs`, `jigsaw_edit.rs`. What a block is set to is read and written by `cmdblock.s` and `strblock.s`.
- `src/opbox.s`: the box around a structure block's area and the marks of invisible blocks in it. From `structure_blocks.rs`
  `bounding_box_gizmos` and `gizmos.rs`. Draws with `gizmos.s` (F3 screen), which calls it through `_gz_more_fn`.
- `src/worldui.s`: World Options and Restrictions, from the pause menu. From `game/network/lan_screen.rs`, `lan/mod.rs`.
- `src/worldman.s`: Edit World's Reset Icon, Open World Folder, Make Backup (its own zip writer, on a thread) and Open Backups
  Folder, with the waiting and the error screen. From `title/world_management.rs`, `title/missing_mods.rs`, `title/draw.rs`.
- `src/recreate.s`: Re-Create of the world list: reads a world's choices, `screens.s` opens Create New World with them. From
  `title/create_world.rs` (`of_world`), `save.rs`, `save/preset_generation.rs`.
- `src/dpsel.s`: Data Packs of Create New World: a folder of its own under `$TMPDIR` until the world is made, then the packs go into the
  world. The list is `packui.s`, which gets its packs through a table (`_pku_source`). From `datapack.rs`, `pack_screen.rs`.
- `screens.s` has a row for each and calls `_rui_*`, `_oui_*`, `_wui_*`, `_wre_*`, `_wm*`, `_rc_*` and `_dps_*`; without the modules weak
  functions answer 0.
- `suggest.s`: `_sugg_box(TE*)` gives a command field the completions of the chat, until its `SG_CLOSE`.

## Works in the game

- Data Packs of Create New World (`test/dpsel.sh`, `test/e2e_datapacks.py`): choosing, order, the question for a pack of another version,
  level.dat, the same after reopening and with Re-Create; Cancel leaves nothing behind.
- Game rules on the way to a new world (Create New World, More): rules by category, search, switches, numbers (a wrong one is
  red and turns Done off), tooltips. Escape and Cancel drop the changes. The next new world begins with the defaults.
- Command block: command with completions, colours and hints, last output and its switch, mode, condition, always active.
- Structure block: all four modes with their fields; Save, Load and Detect send the block and close. The data mode is reached
  with Option held, as in Horizon.
- Jigsaw block: all fields, joint (only where it stands upright), levels, keep jigsaws. Done waits for three valid names.
- World Options: default and own game mode, commands, difficulty with its lock (asked about first), the world's game rules,
  restrictions; open to the local network with a port, close, change the port. Every switch says what it does or why it is grey.
- Only a creative operator opens the operator blocks' screens. They close when the block is gone. Tab goes from field to field, Enter is Done.

## Tests

- `test/rulesui.sh OBJECTS`, with `pictures` also mouse, keys and pictures; `test/opui.sh OBJECTS`: identifiers, numbers,
  the integrity, the characters of a name, the mode button.
- `test/opbox.sh`: which lines the box and the marks are made of, who sees them and how far, against numbers from Horizon's source.
- `test/e2e_gamerules.py`, `test/e2e_opblocks.py`: played with mouse and keys, then read from the world's files. The parts
  `transfer` (Save, Load, Detect, Generate) and `running` (a repeating block behind its open screen) are a second run.
- `test/worldui.sh OBJECTS`: Horizon's own test cases for World Options, then mouse, wheel, keys and pictures.
  `test/e2e_worldoptions.py`: everything changed by mouse, read from the file, opened again; guests join on 127.0.0.1.
- `test/worldman.sh`: names, collisions, contents by Python's zip and `unzip`, large counts by a lowered limit, links, locked and
  unreadable worlds. `test/recreate.sh`: 49 worlds with every kind of generator, seed, difficulty, mode and rule.
  `test/e2e_worldman.py`, `test/e2e_recreate.py`: the same with the mouse in the game. All of it passed.
- The pictures were compared with the layout in Horizon's source, not with pictures of a running Horizon.

## Missing

- World Options and game rules of somebody else's server were played against a local `horizon-server`
  (`test/e2e_serveroptions.py`). A difficulty packet that repeats the old values does not undo what was just chosen.
- What guests may do: `serve.s` takes the world's game mode only. `_srv_settings`, `_srv_world_changed` and `_srv_port` are
  called and wait for it (weak in `worldui.s`).
  Until then a changed default mode does not reach guests who join later either: they get the mode the world was opened with
  (`HO_MODE`). A changed difficulty or lock is missed only by guests who are in the world already.
- Opening to the network with `make local` builds: they refuse to listen, and the chat says so.
- An empty port box takes the port it shows in grey; Horizon takes another free one.
- Tooltips follow the mouse only, not the keyboard. The narrator has no words for the switches.
- Generate of the jigsaw screen places its pieces with `sgplace.s`; without that module it only saves the block. Played in six
  directions (`test/e2e_opblocks.py`, part `generate`).
- The test block's screen passes in the game (`test/e2e_testblock.py`: four modes, message, saved file). A block from `/setblock` looks like
  start while its screen says fail, as in Horizon. Stepping back with Shift is not played. Test instance: none.
- Until the world is closed our default game mode stays what World Options chose; Horizon's goes back to the player's own mode
  with every autosave.
- Make Backup: more than 65,535 files and a file of 4 GB or more were tested only through a lowered limit and Horizon's source.
- Data Packs: the packs of the three experiments are not in the list and stay off. Files dropped on the window are not taken (nor for
  resource packs). A chosen pack does what our game reads from packs (functions; not advancements, dimensions or world generation),
  and Horizon's check of a pack's world generation with its message is missing. Zip packs only in the module test; Yes to the question
  for a pack of another version was not played.
- Re-Create leaves out the packs of experiments, the layers of a flat world, dimensions other than the presets' own and rules our
  game does not know. World type, structures and bonus chest are on the screen, but a new world does not follow them yet (gap 32).
- Still grey: Optimize World, Customize, Experiments.
- The box of a structure block shows once `gizmos.s` is in the game; it was not looked at in the game yet. Of the marks for invisible
  blocks at most 5,461 are drawn (a box of 17 x 17 x 17 full of air); Horizon draws all.
- Blocks on a server (packets). The command block in a minecart was not opened in the game.
- A command of 1,024 bytes or more gets no colours and no completions.
- After the window changes its size the open list of completions stays where it was until the next key.
- Option was tested by setting the key's bit, not with a real keyboard.
