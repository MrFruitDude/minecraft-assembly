"""The recorded replies of a real server to /advancement, for test/t_gamecmd.s: "command, reply" as texts that end with 0.
usage: adv_steps.py STEPS.json OUT     both stay in build/, as the replies are the game's words. The player of the test is @s, "Player" in the replies"""
import ast, json, sys

out = []
for step in json.load(open(sys.argv[1])):
    if len(step['commands']) != 1 or not step['commands'][0].startswith('advancement '):
        if out: break                                       # after these come things that are given, for the recipes
        continue
    if step['name'] == 'clean': 
        out.append((step['commands'][0], ''))               # there the server had given roots again by itself: no reply to compare
        continue
    said, = step['said']
    out.append((step['commands'][0], ast.literal_eval(said)[0]))
open(sys.argv[2], 'wb').write(b''.join((x + '\0').encode() for c, r in out for x in ('/' + c.replace('RecAdv', '@s'), r.replace('RecAdv', 'Player'))))
print(len(out), 'steps')
