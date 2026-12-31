"""What commands leave behind when the real test build closes a world and opens it again: tags of a mob through its chunk's
file, rate and pause of the clocks through world_clocks.dat.
usage: e2e_keep.py OUTDIR     exit 0 when every check passed. E2E_BIN names another build. About 20 seconds, no slot needed"""
import gzip, os, shutil, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import nbtfile

OUT = os.path.abspath(sys.argv[1])
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
WORLD = os.path.join(OUT, 'world')
B = Blocks()
bad = []


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen %s' % (seen,)), flush=True)
    if not ok:
        bad.append(name)


def say(text): G.send('chat ' + text); G.wait(1)
def dat(name): return nbtfile.read(gzip.open(os.path.join(WORLD, name)).read())
def clock(which): return dat('data/minecraft/world_clocks.dat')['data'][1]['minecraft:' + which][1]
def save(): G.send('save'); G.screen()
def has(item): return any(v[0] == item for v in G.inv().values())


def life(name, *more):
    g = Game(OUT, WORLD, *more, '--radius', '3', '--no-audio', size=(960, 540), name=name)
    g.ready(); return g


G = life('life1', '--seed', '42', '--creative')
G.send('tp 0.5 201 0.5')
stone = B.named['stone']['first']
for x in range(-4, 5):
    for z in range(-4, 5):
        G.send('setstate %d 200 %d %d' % (x, z, stone))
G.ready(); G.send('tp 0.5 201 0.5'); G.wait(5)
say('/gamerule spawn_mobs false'); say('/clear')
say('/summon pig 2.5 201 2.5 {NoAI:1b,Tags:["born"]}'); say('/tag @e[type=pig] add kept')
say('/time rate 2.5'); say('/time pause'); say('/time of minecraft:the_end set 400'); say('/time of minecraft:the_end pause')
check('the game ends well', G.quit() == 0)
first = clock('overworld')
check('rate and pause are in the file', (first.get('rate'), first.get('paused')) == (('f', 2.5), ('b', 1)), first)
end = clock('the_end')   # a tick or two may pass between "set" and "pause"
check('and the End\'s clock', end['paused'] == ('b', 1) and 400 <= end['total_ticks'][1] <= 410 and set(end) == {'total_ticks', 'paused'}, end)

G = life('life2')
G.wait(20)
for tag, item in ('born', 'diamond'), ('kept', 'emerald'), ('never', 'apple'):
    say('/execute if entity @e[type=pig,tag=%s] run give @s %s' % (tag, item))
G.wait(2)
check('the tag it was summoned with', has('diamond'), G.inv())
check('the tag that was added', has('emerald'), G.inv())
check('no other', not has('apple'), G.inv())
save(); check('the clock still stands', clock('overworld') == first, clock('overworld'))
check('the End\'s too', clock('the_end') == end, clock('the_end'))
say('/time resume'); save()
a, t = clock('overworld')['total_ticks'][1], dat('level.dat')['Data'][1]['Time'][1]
G.wait(40); save()
b, u = clock('overworld')['total_ticks'][1], dat('level.dat')['Data'][1]['Time'][1]
check('it goes on at two and a half', u - t >= 40 and abs((b - a) - 2.5 * (u - t)) < 1, (b - a, u - t))
G.quit()
print('keep e2e: %d failed' % len(bad))
sys.exit(1 if bad else 0)
