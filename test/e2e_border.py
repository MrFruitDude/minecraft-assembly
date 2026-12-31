"""The world border in a world of our own: /worldborder, the wall and the warning, what stands in the way, the damage outside,
nothing broken or built beyond it, a border for each dimension, world_border.dat.
usage: e2e_border.py OUTDIR     exit 0 when every check passed. E2E_BIN names another build. About a minute"""
import gzip, os, shutil, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *

OUT = os.path.abspath(sys.argv[1])
shutil.rmtree(OUT, ignore_errors=True)
WORLD = os.path.join(OUT, 'world')
B = Blocks()
bad = []


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen %s' % (seen,)), flush=True)
    if not ok: bad.append(name)
def say(text, n=1): G.send('chat ' + text); G.wait(n)
def gives(command, want, what='result'):
    """the command's result or success is that number: read back as a stack of paper"""
    say('/scoreboard players set v n -99'); say('/execute store %s score v n run %s' % (what, command)); say('/clear')
    say('/execute if score v n matches %d run give @s paper' % want, 2)
    ok = G.count('paper') == 1; say('/clear'); check('%s: %s %d' % (command, what, want), ok, 'another number')
def fails(command): gives(command, 0, 'success')
def life(name, *more):
    g = Game(OUT, WORLD, *more, '--radius', '3', '--no-audio', size=(854, 480), name=name); g.ready(); return g
def files(): return [os.path.join(d, f) for d, _, n in os.walk(WORLD) for f in n if f == 'world_border.dat']


G = life('life1', '--seed', '42', '--creative')
s = B.named['stone']['first']
G.send('tp 0.5 201 0.5')
for x in range(-3, 15):
    for z in range(-3, 4): G.send('setstate %d 200 %d %d' % (x, z, s))
for y in (201, 202, 203): G.send('setstate 12 %d 2 %d' % (y, B.named['gold_block']['first']))
G.ready(); G.send('tp 4.5 201 0.5'); G.wait(5)
say('/gamerule spawn_mobs false'); say('/time set noon'); say('/scoreboard objectives add n dummy')
G.look(-90, 0); G.wait(3); G.shot('without')
gives('worldborder get', 59999968)
G.send('save'); G.wait(5); check('vanilla\'s border needs no file', not files(), files())
say('/worldborder center 0.5 0.5'); say('/worldborder set 20'); G.wait(3); G.shot('set')          # with both messages
gives('worldborder get', 20); fails('worldborder set 20'); fails('worldborder center 0.5 0.5'); fails('worldborder set 0.5')
gives('worldborder add 4', 4); gives('worldborder add -4', -4)
gives('worldborder warning distance 3', 3); gives('worldborder warning time 10s', 200); fails('worldborder warning time 200')
gives('worldborder damage amount 1.5', 1); gives('worldborder damage buffer 2', 2); fails('worldborder damage buffer 2')
fails('worldborder center 30000000 0')
gives('worldborder center ~-3 ~0.5', 0); gives('worldborder center 0 0', 0, 'result')            # whole numbers are a block's middle
fails('worldborder center 0.5 0.5')
G.send('tp 4.5 201 0.5'); G.look(-90, 0); G.wait(90); G.shot('wall')
G.input(FWD); G.wait(45); G.input(0); G.wait(3)
check('it stops us at the block it cuts through', abs(G.pos()[0] - 10.7) < 1e-3, G.pos())
G.shot('near')
G.send('tp 9.5 201 2.5'); G.wait(2); G.aim(12.5, 202.5, 2.5); G.wait(2)
gold = G.state(12, 202, 2); G.click(LEFT); G.wait(8)
check('nothing is broken beyond it', G.hit()['at'] == (12, 202, 2) and G.state(12, 202, 2) == gold, G.hit())
say('/give @s stone'); G.click(RIGHT); G.wait(5)
check('nothing is built there', G.state(11, 202, 2) == 0, G.state(11, 202, 2))
say('/clear')
say('/worldborder set 60 2s'); G.wait(15); G.shot('grows'); G.wait(40)
gives('worldborder get', 60)
G.click(LEFT); G.wait(8)
check('until it has moved on', G.state(12, 202, 2) == 0, G.state(12, 202, 2))
G.send('tp 6.5 201 0.5'); G.look(-90, 0); say('/worldborder set 20'); say('/worldborder set 14 60s'); G.wait(20); G.shot('shrinks')
say('/worldborder set 20'); say('/gamemode survival'); G.send('tp 12.5 201 0.5'); G.wait(30)           # 2 outside, within the buffer
check('a player within the buffer is not hurt', G.vit()['health'] == 20, G.vit())
G.send('tp 14.5 201 0.5'); G.wait(1); a = G.vit()['health']; G.wait(3); b = G.vit()['health']          # 4 outside: (4 - 2) * 1.5
check('three points for four blocks too far', 17 in (a, b), (a, b))
G.wait(12); check('and again half a second later', 14 <= G.vit()['health'] < 15.5, G.vit())        # it heals a little meanwhile
say('/gamemode creative'); G.send('tp 4.5 201 0.5'); G.wait(3)
say('/execute in minecraft:the_nether run tp @s 0.5 120 0.5', 5); G.ready(); G.wait(5)
gives('worldborder get', 59999968)
say('/worldborder set 500'); say('/execute in minecraft:overworld run tp @s 4.5 201 0.5', 5); G.ready(); G.wait(5)
gives('worldborder get', 20)
say('/worldborder set 100 600s'); G.wait(10)
check('the game ends', G.quit() == 0)
f = files(); check('each dimension that has one has a file', len(f) == 2, f)
raw = [gzip.open(p).read() for p in f]
check('with vanilla\'s names', all(all(k in r for k in (b'center_x', b'center_z', b'size', b'damage_per_block', b'safe_zone', b'warning_blocks', b'warning_time', b'lerp_target', b'lerp_time', b'DataVersion')) for r in raw))
G = life('life2')
gives('worldborder warning distance 3', 0, 'success'); fails('worldborder damage buffer 2'); fails('worldborder center 0.5 0.5')
gives('worldborder get', 20); G.wait(150); gives('worldborder get', 21)                               # it goes on: 80 blocks in 12000 ticks
check('the game ends again', G.quit() == 0)
for n in ('life1', 'life2'):
    err = open(os.path.join(OUT, n + '.err')).read(); check(n + ' was silent', not err.strip(), err[-300:])
if not bad: shutil.rmtree(WORLD, ignore_errors=True)
print('e2e_border: %d failures' % len(bad))
sys.exit(bool(bad))
