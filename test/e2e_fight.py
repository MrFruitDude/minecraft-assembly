"""The fight in the End and the dragon reach the disk together: the game is killed at chosen moments and opened again.
usage: E2E_BIN=<copy of the test build> e2e_fight.py OUTDIR     exit 0 when every check passed. About half a minute"""
import gzip, os, shutil, sys, time
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import nbtfile

OUT = os.path.abspath(sys.argv[1]); bad = []; os.environ['DIM_OPEN'] = '1'
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
W = os.path.join(OUT, 'world'); FIGHT = W + '/dimensions/minecraft/the_end/data/minecraft/ender_dragon_fight.dat'


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)


def play(name, *args):
    g = Game(OUT, W, '--radius', '8', *args, size=(160, 90), name=name); g.ready(); g.send('fly 1'); g.send('spawning 0'); return g


def fight():
    if not os.path.exists(FIGHT): return None
    return {k: v[1] for k, v in nbtfile.read(gzip.open(FIGHT).read())['data'][1].items()}


def stamp(): return os.stat(FIGHT).st_mtime_ns if os.path.exists(FIGHT) else 0
def dragons(g): return [e['health'] for e in g.ents('ender_dragon')]
def hit(g, n): g.send('chat /damage @e[type=minecraft:ender_dragon,limit=1] %d minecraft:player_attack by @s' % n)


def until(g, what, n=60, t=10):
    for _ in range(n):
        if what(): return True
        g.wait(t)
    return False


def end(g):
    g.send('chat /execute in minecraft:the_end run tp @s 0.5 90 -20.5'); g.wait(20); g.ready(); g.send('fly 1')


def keep(name):                                   # this state again later
    shutil.rmtree(W + '.' + name, ignore_errors=True); shutil.copytree(W, W + '.' + name)
def back(name): shutil.rmtree(W); shutil.copytree(W + '.' + name, W)


g = play('one', '--seed', '7', '--creative'); g.send('chat /gamerule spawn_mobs false'); end(g)
check('one dragon', until(g, lambda: len(dragons(g)) == 1, 30), dragons(g))
hit(g, 100); g.wait(20); h = dragons(g); g.send('save'); g.wait(2)
check('hurt', h and h[0] < 200, h)
f = fight(); check('a save has the fight, not won', f and not f['dragon_killed'] and 'dragon_uuid' in f, f)
g.kill(); keep('hurt')

g = play('two'); check('killed after a save: the same dragon', until(g, lambda: len(dragons(g)) == 1, 30) and abs(dragons(g)[0] - h[0]) <= 20, (h, dragons(g)))   # a crystal heals it meanwhile
g.wait(100); check('and only one', len(dragons(g)) == 1, dragons(g))
hit(g, 1000); g.wait(60); s = dragons(g); check('it is dying', s == [0.0] or (s and s[0] <= 1), s)
g.send('save'); g.wait(2); f = fight(); check('saved while it dies: not won yet', not f['dragon_killed'], f); g.kill()

g = play('three'); check('opened again it is still dying', until(g, lambda: dragons(g), 40, 2) and dragons(g)[0] <= 1, dragons(g)); t = g.ticks
check('and dies', until(g, lambda: not dragons(g), 60)); print('      after %d ticks' % (g.ticks - t), flush=True); g.wait(5); g.send('save'); g.wait(2); f = fight()
check('which is the win', f['dragon_killed'] and f['previously_killed'], f); g.kill()

back('hurt'); g = play('four'); until(g, lambda: len(dragons(g)) == 1, 30); hit(g, 1000); t = stamp()
check('won', until(g, lambda: not dragons(g), 60)); w = stamp() != t; g.kill()
print('      a batch came in between' if w else '      no batch since the win', flush=True)
g = play('five'); g.wait(200); s = dragons(g); g.send('save'); g.wait(2); f = fight()
check('killed right after the win: both old or both new', (len(s), f['dragon_killed']) in ((0, 1), (1, 0)), (s, f)); g.kill()

back('hurt'); g = play('six'); until(g, lambda: len(dragons(g)) == 1, 30); hit(g, 1000); until(g, lambda: not dragons(g), 60)
g.send('save'); g.wait(2); g.kill(); f = fight(); check('a save after the win has it', f['dragon_killed'] and f['previously_killed'], f)
g = play('seven'); g.wait(200); check('and no dragon comes', dragons(g) == [], dragons(g)); check('closed', g.quit() == 0)

back('hurt'); g = play('eight'); until(g, lambda: len(dragons(g)) == 1, 30); hit(g, 1000); until(g, lambda: not dragons(g), 60)
g.send('chat /execute in minecraft:overworld run tp @s 0.5 150 0.5'); g.wait(20); g.ready(); f = fight()
check('leaving the End saves the win', f['dragon_killed'], f)
end(g); g.wait(150); check('back there: no dragon', dragons(g) == [], dragons(g)); check('closed again', g.quit() == 0)
f = fight(); check('still won', f['dragon_killed'], f)
for n in ('', '.hurt') if not bad else (): shutil.rmtree(W + n, ignore_errors=True)
print('%d failed' % len(bad) if bad else 'all ok')
sys.exit(bool(bad))
