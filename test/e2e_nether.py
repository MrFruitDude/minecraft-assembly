"""The Nether in the real test build: a portal there and back, things through it, saved and opened again on the other side.
usage: E2E_BIN=<copy of the test build> e2e_nether.py OUTDIR     exit 0 when every check passed. About a minute
With MCASM_WORMHOLES=1 as well: there a throw into the portal is no way through it, so he flies through the mouth and is put into the portal there.
The dimensions are opened for this test with DIM_OPEN=1 (0 closes them), which only the test build reads (dimension.s)."""
import glob, gzip, os, shutil, sys, time
for d in (os.path.dirname(os.path.abspath(__file__)), os.path.join(os.getcwd(), 'test')): sys.path.append(d)
from e2e_play import *
import nbtfile

OUT = os.path.abspath(sys.argv[1]); W = os.path.join(OUT, 'world'); bad = []
THINGS = b'horizon_portal_arrivals.dat' in open(os.environ.get('E2E_BIN') or os.path.join(ROOT, 'build/minecraft-asm-harness'), 'rb').read()     # with portalent.s: items and mobs go through as well
names = Blocks()
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)


def play(name, is_open, *args):
    os.environ['DIM_OPEN'] = '1' if is_open else '0'
    g = Game(OUT, W, *args, size=(160, 90), name=name); g.ready(); g.send('fly 1'); return g


def cmd(line): G.send('chat /' + line)
def block(x, y, z): return names.name(G.state(int(x // 1), int(y // 1), int(z // 1)))
def inside(): return block(*G.pos()) == 'nether_portal'
def stand(p, n=5): cmd('tp @s %s %s %s' % tuple(p)); G.wait(n); G.ready()
def off(p): stand((p[0], p[1] + 7, p[2])); G.send('fly 1'); G.wait(15)       # out of the portal until it takes one again
def crossed(): G.screen(); G.log.flush(); return open(G.log.name).read().count('wormhole crossed')
def mouth(): G.screen(); G.log.flush(); t = open(G.log.name).read(); return t.count('wormhole shown') > t.count('wormhole closing') or t.count('wormhole crossed') > 0
def go(p, to):
    """through the portal at p, which leads to the one at `to`"""
    stand(p)
    if os.environ.get('MCASM_WORMHOLES') != '1' or not near(G.pos(), p, 3): return
    n = crossed()
    for _ in range(200):
        if mouth(): break
        G.wait(1); time.sleep(.02)
    G.send('fly 0'); cmd('tp @s %s %s %s 180 0' % tuple(p)); G.wait(1); G.input(FWD)      # thrown into the ball on foot he is at the near end of the throat: 9 blocks to its middle
    for _ in range(60):
        if crossed() > n: break
        G.wait(1)
    G.input(0)
    check('through the mouth', crossed() == n + 1 and near(G.pos(), to, 4), G.pos()); G.wait(10); stand(to)
def where(): return nbtfile.read(gzip.open(glob.glob(W + '/players/data/*.dat')[0]).read())['Dimension'][1]
def near(a, b, d): return all(abs(x - y) <= d for x, y in zip(a, b))


A = (100.5, 160, 100.5)
G = play('one', True, '--seed', '42', '--creative')
G.send('spawning 0'); stand((100.5, 172, 100.5))
for i in range(-1, 3):
    for j in range(-1, 4):
        if i in (-1, 2) or j in (-1, 3): cmd('setblock %d %d 100 minecraft:obsidian' % (100 + i, 160 + j))
cmd('setblock 100 160 100 minecraft:fire'); G.wait(3)
check('fire lights the frame', all(block(x, y, 100) == 'nether_portal' for x in (100, 101) for y in (160, 161, 162)))
if THINGS:
    cmd('kill @e[type=!player,distance=..60]'); G.wait(2)
    cmd('summon minecraft:item 101 160 100.5 {Item:{id:"minecraft:diamond",count:5},PickupDelay:32767}')
    cmd('summon minecraft:cow 101 160 100.5 {NoAI:1b,PersistenceRequired:1b,CustomName:"Berta"}'); G.wait(5)
    check('an item and a cow leave through it', not [e for e in G.ents('item') + G.ents('cow') if near(e['pos'], A, 12)], G.ents('item') + G.ents('cow'))
stand(A); N = G.pos()
check('in the Nether, in a portal', inside() and near((N[0], N[2]), (12, 12), 20), N)
under = [block(N[0], N[1] - k, N[2]) for k in range(1, 4)]; check('which stands on obsidian', 'obsidian' in under, under)
G.wait(30)
if THINGS:
    i, c = G.ents('item'), [e for e in G.ents('cow') if near(e['pos'], N, 4)]
    check('the item and the cow came out there', any(near(e['pos'], N, 4) for e in i) and len(c) == 1, (i, c))
cmd('setblock %d %d %d minecraft:gold_block' % (N[0] // 1, N[1] // 1 + 6, N[2] // 1)); G.wait(2)
check('closed there', G.quit() == 0); check('the file says so', where() == 'minecraft:the_nether', where())
G = play('two', True); G.wait(30); check('opened there, at the same place, and there he stays', near(G.pos(), N, .1) and inside(), G.pos())
check('what was built there stands', block(N[0], N[1] + 6, N[2]) == 'gold_block'); cmd('setblock %d %d %d minecraft:air' % (N[0] // 1, N[1] // 1 + 6, N[2] // 1)); G.wait(20)
if THINGS: c = [e for e in G.ents('cow') if near(e['pos'], N, 4)]; check('one cow, no more', len(c) == 1, c)
off(N); go(N, A); check('back, out of the portal it began with', near(G.pos(), A, 4) if mouth() else near(G.pos(), A, 1.6) and inside(), G.pos())
check('closed at home', G.quit() == 0); check('and saved there', where() == 'minecraft:overworld', where())
G = play('three', False); off(A); stand(A, 20); check('closed to players: the portal leads nowhere', near(G.pos(), A, 1.6), G.pos())
check('ends well', G.quit() == 0 and where() == 'minecraft:overworld')
print('%d failed' % len(bad) if bad else 'all ok')
sys.exit(bool(bad))
