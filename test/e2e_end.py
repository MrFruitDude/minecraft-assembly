"""The End in the real test build: in through an End portal, the dragon, saved in the middle of the fight and opened again, home.
usage: E2E_BIN=<copy of the test build> e2e_end.py OUTDIR     exit 0 when every check passed. About ten seconds
The dimensions are opened for this test with DIM_OPEN=1, which only the test build reads (dimension.s)."""
import glob, gzip, math, os, shutil, sys
for d in (os.path.dirname(os.path.abspath(__file__)), os.path.join(os.getcwd(), 'test')): sys.path.append(d)
from e2e_play import *
import nbtfile

OUT = os.path.abspath(sys.argv[1]); W = os.path.join(OUT, 'world'); bad = []
FIGHT = W + '/dimensions/minecraft/the_end/data/minecraft/ender_dragon_fight.dat'
names = Blocks()
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT); os.environ['DIM_OPEN'] = '1'


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)


def play(name, *args):                       # 8 chunks: the dragon waits in a chunk that is not loaded, and with fewer it flies into one
    g = Game(OUT, W, '--radius', '8', *args, size=(160, 90), name=name); g.ready(); g.send('fly 1'); g.send('spawning 0'); return g


def cmd(line): G.send('chat /' + line)
def block(x, y, z): return names.name(G.state(int(x // 1), int(y // 1), int(z // 1)))
def stand(x, y, z, n=5): cmd('tp @s %s %s %s' % (x, y, z)); G.wait(n); G.ready(); G.send('fly 1')
def where(): return nbtfile.read(gzip.open(glob.glob(W + '/players/data/*.dat')[0]).read())['Dimension'][1]
def fight(): return {k: v[1] for k, v in nbtfile.read(gzip.open(FIGHT).read())['data'][1].items()}
def near(a, b, d): return all(abs(x - y) <= d for x, y in zip(a, b))
def dragons(): return len(G.ents('ender_dragon'))
def hit(n): cmd('damage @e[type=minecraft:ender_dragon,limit=1] %d minecraft:player_attack by @s' % n)


def until(what, n=60, t=10):                 # as long as it takes: how long depends on where the dragon is
    for _ in range(n):
        if what(): return True
        G.wait(t)
    return False


G = play('one', '--seed', '7', '--creative')
cmd('gamerule spawn_mobs false'); stand(100.5, 170, 100.5)
cmd('fill 126 90 126 134 90 134 minecraft:stone'); cmd('setworldspawn 130 100 130'); cmd('setblock 100 160 100 minecraft:end_portal')
stand(100.5, 160.1, 100.5); check('through an End portal: on the platform', near(G.pos(), (100.5, 49, .5), .02) and block(100, 48, 0) == 'obsidian', G.pos())
stand(.5, 90, -20.5); check('one dragon flies there', until(lambda: dragons() == 1, 20), dragons()); hit(100); G.wait(5)
check('closed in the middle of the fight', G.quit() == 0); check('the file says so', where() == 'minecraft:the_end', where())
f = fight(); gates = list(f['gateways']); P = list(f.get('exit_portal_location', (0, 0, 0))); check('the fight is saved', sorted(gates) == list(range(20)) and not f['dragon_killed'], f)
G = play('two'); stand(.5, 90, -20.5); check('opened there: the dragon is back', until(lambda: dragons() == 1, 20), dragons()); G.wait(60); check('and it is one', dragons() == 1, dragons())
hit(1000); check('won: the exit portal opens', until(lambda: block(P[0] + 1, P[1], P[2]) == 'end_portal' and not dragons()), (P, block(P[0] + 1, P[1], P[2]), dragons()))
check('the egg stands on it', [block(P[0], y, P[2]) for y in range(P[1], P[1] + 9)].count('dragon_egg') == 1)
a = 2 * (gates[-1] * math.pi / 20 - math.pi); gate = math.floor(96 * math.cos(a)), 75, math.floor(96 * math.sin(a))
stand(gate[0], 85, gate[2]); check('the first gateway stands', until(lambda: block(*gate) == 'end_gateway', 20), (gate, block(*gate)))
check('closed after it', G.quit() == 0); f = fight(); check('the win is saved', list(f['gateways']) == gates[:19] and f['dragon_killed'] and f['previously_killed'], f)
G = play('three'); stand(.5, 90, -20.5); G.wait(200); check('opened: no new dragon', dragons() == 0, dragons())
stand(P[0] + 1.5, P[1] + .5, P[2] + .5)
if G.screen(): G.tap(ESC); G.wait(5); G.ready()       # the End poem, where there is one: test/e2e_credits.py
check("home through the exit portal, at the world's spawn", near(G.pos(), (130.5, 91, 130.5), .02), G.pos())
check('ends well', G.quit() == 0); check('and saved there', where() == 'minecraft:overworld', where())
print('%d failed' % len(bad) if bad else 'all ok')
sys.exit(bool(bad))
