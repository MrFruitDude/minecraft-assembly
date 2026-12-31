"""Iron in a new world of the real test build: the ores the generator placed are found in the saved chunks, the nearest
iron ore is dug out with a stone pickaxe and drops raw iron. The pickaxe and the way there come from commands.
usage: e2e_iron.py OUTDIR [SEED]     E2E_BIN names the build. Exit 0 when every check passed"""
import math, os, shutil, sys
from collections import Counter
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_places import World
from e2e_play import *

OUT, SEED = os.path.abspath(sys.argv[1]), sys.argv[2] if len(sys.argv) > 2 else '42'
SOFT = ('air', 'cave_air')
bad = []


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok:
        bad.append(name)


shutil.rmtree(OUT, ignore_errors=True)
G = Game(OUT, os.path.join(OUT, 'world'), '--seed', SEED); B = Blocks()
G.ready(); G.send('spawning 0'); G.send('difficulty 0')
home = G.pos()
w = World(os.path.join(OUT, 'world'))
near = sorted(w.at, key=lambda c: (c[0] * 16 + 8 - home[0]) ** 2 + (c[1] * 16 + 8 - home[2]) ** 2)[:49]
ores, spots = Counter(), []
for c in near:
    for y, names in (w.chunk(c) or {}).items():
        for i, n in enumerate(names or ()):
            if n.endswith('_ore'):
                ores[n] += 1
                if n in ('iron_ore', 'deepslate_iron_ore'):
                    spots.append((c[0] * 16 + i % 16, y * 16 + i // 256, c[1] * 16 + i // 16 % 16))
print('      ores in %d chunks: %s' % (len(near), dict(ores)))
for kind in ('coal', 'iron', 'copper', 'gold', 'redstone', 'lapis', 'diamond'):
    check('there is %s' % kind, any(n in (kind + '_ore', 'deepslate_%s_ore' % kind) for n in ores), ores)
# one that can be seen: two free blocks beside it with ground to stand on
seen = [(math.dist(s, home), s, (s[0] + dx, s[1], s[2] + dz)) for s in spots for dx, dz in ((2, 0), (-2, 0), (0, 2), (0, -2))
        if all(w(s[0] + dx // d, s[1] + k, s[2] + dz // d) in SOFT for d in (1, 2) for k in (0, 1))
        and w(s[0] + dx, s[1] - 1, s[2] + dz) in ('stone', 'deepslate', 'andesite', 'granite', 'diorite', 'tuff', 'dirt')
        and w(s[0] + dx // 2, s[1] - 1, s[2] + dz // 2) not in SOFT + ('water', 'lava')]
check('some iron lies open in a cave', seen)
if seen:
    _, ore, stand = min(seen)
    G.send('give minecraft:stone_pickaxe 1'); G.wait(5)
    check('a stone pickaxe', G.count('stone_pickaxe') == 1, G.inv())
    G.tap(DIGITS[next(s for s, v in G.inv().items() if v[0] == 'stone_pickaxe')])
    G.send('tp %f %f %f' % (stand[0] + .5, stand[1], stand[2] + .5)); G.ready(); G.wait(20)
    G.aim(ore[0] + .5, ore[1] + .5, ore[2] + .5); G.wait(2); G.shot('iron')
    h = G.hit(); check('it is in sight', h['hit'] and h['at'] == ore, (h, ore))
    was, n = B.name(G.state(*ore)), 0
    G.buttons(LEFT)
    while B.name(G.state(*ore)) == was and n < 200:
        G.wait(); n += 1
    G.buttons(0)
    want = math.ceil((4.5 if was.startswith('deep') else 3.0) * 30 / 4)     # hardness, speed 4
    check('%s breaks in about %d ticks' % (was, want), abs(n - want) <= 1, n)
    G.walk_to(ore[0] + .5, ore[2] + .5, near=.6, limit=40); G.wait(20)
    for e in G.ents('item'):
        if G.count('raw_iron') == 0 and math.dist(e['pos'], ore) < 4:
            G.send('tp %f %f %f' % tuple(e['pos'])); G.wait(15)
    check('raw iron in the hands', G.count('raw_iron') >= 1, G.inv())
check('it quits cleanly', G.quit() == 0)
print('iron: %s' % ('%d failed' % len(bad) if bad else 'all passed'))
sys.exit(bool(bad))
