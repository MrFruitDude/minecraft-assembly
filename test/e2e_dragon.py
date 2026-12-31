"""One whole round with the dragon in the real test build: ten crystals, the win, a summoning that is broken off, one that is saved in the
middle and opened again, the second dragon, home.     usage: E2E_BIN=<copy of the test build> e2e_dragon.py OUTDIR
Exit 0 when every check passed; the world is deleted then. The way in, the file and gateways: e2e_end.py, e2e_fight.py, e2e_gateway.py"""
import gzip, math, os, shutil, sys
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import nbtfile

OUT = os.path.abspath(sys.argv[1]); W = os.path.join(OUT, 'world'); bad = []; os.environ['DIM_OPEN'] = '1'
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT); names = Blocks()
FIGHT = W + '/dimensions/minecraft/the_end/data/minecraft/ender_dragon_fight.dat'


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)


def play(name, *args):
    g = Game(OUT, W, '--radius', '8', *args, size=(160, 90), name=name); g.ready(); g.send('fly 1'); g.send('spawning 0'); return g


def cmd(line): G.send('chat /' + line)
def block(x, y, z): return names.name(G.state(x, y, z))
def stand(x, y, z, n=3): cmd('tp @s %s %s %s' % (x, y, z)); G.wait(n); G.ready(); G.send('fly 1')
def end(): cmd('execute in minecraft:the_end run tp @s 0.5 90 -20.5'); G.wait(20); G.ready(); G.send('fly 1')
def dragons(): return [e['health'] for e in G.ents('ender_dragon')]
def crystals(): return [tuple(e['pos']) for e in G.ents('end_crystal')]
def fight(): return {k: v[1] for k, v in nbtfile.read(gzip.open(FIGHT).read())['data'][1].items()}
def hit(who, n): cmd('damage @e[type=minecraft:%s,limit=1] %d minecraft:player_attack by @s' % (who, n))
def is_open(): return block(P[0] + 1, P[1], P[2]) == 'end_portal'
def eggs(): return [block(P[0], y, P[2]) for y in range(P[1], P[1] + 9)].count('dragon_egg')
def rim(): return [(P[0] + dx, P[1], P[2] + dz) for dx, dz in ((0, -3), (0, 3), (-3, 0), (3, 0))]
def ours(): return [c for c in crystals() if any(math.dist(c, (x + .5, y + 1, z + .5)) < .1 for x, y, z in rim())]


def until(what, n=60, t=10):
    for _ in range(n):
        if what(): return True
        G.wait(t)
    return False


def gates(f):                                # where the gateways of the wins so far stand: the end of the shuffled twenty goes first
    left = list(f['gateways']); used = [i for i in range(20) if i not in left]
    a = [2 * (i * math.pi / 20 - math.pi) for i in used]
    return len(left), [(math.floor(96 * math.cos(x)), 75, math.floor(96 * math.sin(x))) for x in a]


def put(x, y, z):                            # a crystal on the rim, by hand, from straight above: its two blocks have to be free
    stand(x + .5, y + 3.2, z + .5); G.look(0, 90); G.wait(2); G.click(RIGHT); G.wait(2)


def four():
    cmd('clear @s'); cmd('give @s minecraft:end_crystal 4'); G.send('slot 0'); G.wait(2)
    cmd('kill @e[type=minecraft:experience_orb]'); G.wait(2)                                      # one in the way counts as somebody there
    x, y, z = P; cmd('fill %d %d %d %d %d %d minecraft:air replace minecraft:fire' % (x - 6, y, z - 6, x + 6, y + 4, z + 6)); G.wait(2)      # a crystal needs air
    for p in rim(): put(*p)


G = play('one', '--seed', '7', '--creative'); cmd('gamerule spawn_mobs false'); end()
check('one dragon', until(lambda: len(dragons()) == 1, 30), dragons())
check('ten crystals on the spikes', until(lambda: len(crystals()) == 10, 20), crystals()); spikes = sorted(crystals())
for _ in range(10): hit('end_crystal', 1); G.wait(3)
check('all ten break', crystals() == [], crystals())
hit('ender_dragon', 60); G.wait(20); h = dragons(); G.wait(60); check('no crystal, no healing', h and dragons() and dragons()[0] <= h[0] < 200, (h, dragons()))
G.send('save'); G.wait(2); P = [int(v) for v in fight().get('exit_portal_location', (0, 0, 0))]
hit('ender_dragon', 1000); check('won: the exit portal opens', until(lambda: not dragons() and is_open()), (P, dragons(), is_open()))
check('with the egg', eggs() == 1, eggs()); G.send('save'); G.wait(2); n, at = gates(fight()); check('and one gateway', n == 19, n)

for y in range(P[1], P[1] + 9): cmd('execute if block %d %d %d minecraft:dragon_egg run setblock %d %d %d minecraft:air' % ((P[0], y, P[2]) * 2))
four(); check('four crystals close the portal', len(ours()) == 4 and until(lambda: not is_open(), 10, 2), (ours(), is_open()))
G.wait(40); cmd('execute positioned %d %d %d run damage @e[type=minecraft:end_crystal,distance=..3,limit=1] 1 minecraft:player_attack by @s' % (P[0] + 3, P[1] + 1, P[2])); G.wait(5)
check('one breaks: the portal is open again', until(is_open, 10, 2) and len(ours()) < 4, (ours(), is_open())); G.wait(700); check('and no dragon comes', dragons() == [], dragons())

cmd('kill @e[type=minecraft:end_crystal]'); G.wait(5); four(); t = G.ticks
check('four more', len(ours()) == 4 and until(lambda: not is_open(), 10, 2), (ours(), is_open())); stand(.5, 110, -30.5); G.wait(200)
some = len(crystals()) - 4; check('the spikes come back one by one', 0 < some < 10, some); check('closed in the middle', G.quit() == 0)
G = play('two'); check('opened: it goes on, no dragon yet', dragons() == [], dragons())
check('the second dragon', until(lambda: len(dragons()) == 1, 80), dragons()); G.wait(5)
check('at the ten crystals of the first', sorted(crystals()) == spikes, (len(crystals()), crystals())); check('the four are gone', ours() == [], ours())
hit('ender_dragon', 1000); check('it dies too: open again', until(lambda: not dragons() and is_open()), (dragons(), is_open()))
check('no second egg', eggs() == 0, eggs()); G.send('save'); G.wait(2); n, at = gates(fight()); check('but a second gateway', n == 18, n)
for x, y, z in at: stand(x, y + 12, z); check('gateway at %d %d %d' % (x, y, z), until(lambda: block(x, y, z) == 'end_gateway', 20), block(x, y, z))
stand(P[0] + 1.5, P[1] + .5, P[2] + .5, 20)
if G.screen(): G.tap(ESC); G.wait(5)       # the End poem, where there is one: test/e2e_credits.py
G.ready(); check('ends well', G.quit() == 0)
home = nbtfile.read(gzip.open(next(os.path.join(d, f) for d, _, fs in os.walk(W + '/players') for f in fs if f.endswith('.dat'))).read())['Dimension'][1]
check('home through the portal', home == 'minecraft:overworld', home)
if not bad: shutil.rmtree(W, ignore_errors=True)
print('%d failed' % len(bad) if bad else 'all ok'); sys.exit(bool(bad))
