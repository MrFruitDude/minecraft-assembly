#!/usr/bin/env python3
"""Turns recorded answers of a server (build/, they hold the game's language) into the rows t_datacmd.s replays.
   python3 -I test/data_rows.py [--game] OUT ANSWERS.json...
Each row: "C command", then an "A text" for every answer. What needs blocks or a scoreboard is left out and counted
(test:e holds what a block gave). With --game for t_gamecmd.s, which has a world: the rows with blocks are there too, but not the
one that shows a furnace a tick later."""
import json, sys
out, rows, left = [], 0, 0
game = sys.argv[1] == '--game'
if game: del sys.argv[1]
for name in sys.argv[2:]:
    for command, answers, *_ in json.load(open(name)):
        words = command.split()
        if game:
            skip = words[0] not in ('data', 'execute', 'setblock') or 'entity' in words or 'function' in words or words[-1] == 'lit_time_remaining'
        else:
            skip = words[0] not in ('data', 'execute') or 'block' in words or 'entity' in words or 'function' in words or 'test:e' in words
        if skip:
            left += 1
            continue
        assert not any('\n' in a for a in answers), command
        out.append('C ' + command)
        out += ['A ' + a for a in answers]
        rows += 1
open(sys.argv[1], 'w', encoding='utf-8').write('\n'.join(out) + '\n')
print(rows, 'rows,', left, 'left out')
