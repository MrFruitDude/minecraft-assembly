#!/usr/bin/env python3
"""Turns a question file of cmd_server.py and what a server answered into the rows t_func.s replays. They hold the game's
language, so they stay in build/.
   python3 -I test/fn_rows.py OUT ASK.txt ANSWERS.json [ASK.txt ANSWERS.json ...]
  P folder   that folder is copied into the world's datapacks/
  T n        ticks until the game time is n: the server's own when it answered /schedule
  W n        n ticks
  C command  then what was said: "A text" by the command, "S text" in the chat (who says it, then the text)"""
import json, re, sys
out, rows, left = [], 0, 0
files = sys.argv[2:]
for ask, answers in zip(files[::2], files[1::2]):
    got = iter(json.load(open(answers)))
    for line in open(ask):
        line = line.rstrip('\n')
        if not line.strip() or line.startswith('#') or line.startswith('!seed'):
            continue
        if line.startswith('!wait'):
            out.append('W ' + line.split()[1])
            continue
        if line.startswith('!pack'):
            out.append('P ' + line.split()[1])
        command, said, _ = next(got)
        assert command == 'reload' or '{Y}' in line or command == line, (command, line)
        if 'notpred' in command:        # somebody of the server's world, who is not in the test's
            left += 1
            continue
        when = [re.search(r' in (\d+) tick\(s\) at gametime (\d+)$', s) for s in said]
        if when and when[0]:
            out.append('T %d' % (int(when[0][2]) - int(when[0][1])))
        out.append('C ' + command)
        for s in said:
            chat = s.startswith('[Not Secure] ')
            out.append('S ' + s[13:] if chat else 'A ' + s)
        if not command.startswith('schedule'):
            out.append('W 1')
        rows += 1
    assert next(got, None) is None
open(sys.argv[1], 'w', encoding='utf-8').write('\n'.join(out) + '\n')
print(rows, 'rows,', left, 'left out')
