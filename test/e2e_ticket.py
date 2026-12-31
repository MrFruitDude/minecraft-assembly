"""A portal's ticket in the real test build (ticket.s): whoever comes out of a portal leaves its surroundings going for 300 ticks, also when he
goes back at once, and also when the game is closed and opened in between. An item's age, in the saved Nether, says how long that was.
With MCASM_WORMHOLES=1 as well: there a throw into the portal is no way through it, so he flies through the mouth.
usage: E2E_BIN=<test build> e2e_ticket.py OUTDIR     exit 0 when every check passed. About a minute"""
import glob, gzip, math, os, shutil, struct, sys, time, zlib
for d in (os.path.dirname(os.path.abspath(__file__)), os.path.join(os.getcwd(), 'test')): sys.path.append(d)
from dimgame import *

OUT = os.path.abspath(sys.argv[1]); W = os.path.join(OUT, 'world')
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)


def ages():
    """of the diamonds in the saved Nether"""
    out = []
    for f in glob.glob(W + '/dimensions/minecraft/the_nether/entities/*.mca'):
        b = open(f, 'rb').read()
        for i in range(min(1024, len(b) // 4)):
            o, = struct.unpack_from('>I', b, 4 * i)
            if not o: continue
            p = (o >> 8) * 4096; n, kind = struct.unpack_from('>IB', b, p); d = b[p + 5:p + 4 + n]
            for _, e in read(zlib.decompress(d) if kind == 2 else gzip.decompress(d))['Entities'][1]:
                if e['id'][1] == 'minecraft:item' and e['Item'][1]['id'][1] == 'minecraft:diamond': out.append(e['Age'][1])
    return out


def tickets(dim):
    p = glob.glob(W + '/dimensions/minecraft/%s/data/**/chunk_tickets.dat' % dim, recursive=True)
    return [t for _, t in read(gzip.open(p[0]).read())['data'][1]['tickets'][1]] if p else None


def said(what): return sum(what in o for o in g.log)


def through(p):
    """into the portal at p, and out of it again on the other side"""
    g('chat /tp @s %s %s %s' % tuple(p), 'wait 5', 'ready'); q = g.pos()
    if os.environ.get('MCASM_WORMHOLES') == '1' and math.dist(p, q) < 3:
        n = said('wormhole crossed')
        for _ in range(200):                                        # until the mouth is there: it needs real time, not ticks
            if said('wormhole shown') > said('wormhole closing') or said('wormhole crossed'): break
            g('wait 1'); time.sleep(.02)
        g('fly 0', 'chat /tp @s %s %s %s 180 0' % tuple(p), 'wait 1', 'input 1')      # thrown into the ball on foot he is at the near end of the throat: 9 blocks to its middle
        for _ in range(60):
            if said('wormhole crossed') > n: break
            g('wait 1')
        g('input 0')
        check(said('wormhole crossed') == n + 1, 'through the mouth', p, g.pos()); q = g.pos()
    g('chat /tp @s %s %s %s' % (q[0], q[1] + 8, q[2]), 'fly 1', 'wait 15'); return q


A = 100.5, 160, 100.5
g = Game(OUT, W, seed=42)
g('ready', 'fly 1', 'spawning 0', 'chat /tp @s 100.5 172 100.5', 'ready')
for i in range(-1, 3):
    for j in range(-1, 4):
        if i in (-1, 2) or j in (-1, 3): g.put(100 + i, 160 + j, 100, 'obsidian')
g.put(100, 160, 100, 'fire'); g('wait 3')
N = through(A); check(abs(N[0] - 12) < 20 and abs(N[2] - 12) < 20, 'in the Nether', N)
g('chat /summon minecraft:item %s %s %s {Item:{id:"minecraft:diamond",count:5},PickupDelay:32767,NoGravity:1b}' % (N[0], N[1] + 6, N[2]), 'wait 2')
H = through(N); check(all(abs(a - b) < 4 for a, b in zip(H, A)), 'and back', H)
g('wait 500'); check(g.end() == 0, 'closed at home')
a = ages(); check(len(a) == 1 and 200 <= a[0] <= 310, 'the Nether went on for the rest of 300 ticks, and no longer', a)
check(tickets('the_nether') == [], 'its ticket is over', tickets('the_nether'))

g = Game(OUT, W); g('ready', 'fly 1', 'spawning 0', 'wait 300')
through(A); through(N); g('wait 60'); check(g.end() == 0, 'there and back again, and closed at once')
b, t = ages(), tickets('the_nether'); check(len(b) == 1 and a[0] < b[0] < a[0] + 200, 'it went on until then', a, b)
check(t and all(x['type'][1] == 'minecraft:portal' and x['level'][1] == 30 and 0 < x['ticks_left'][1] < 290 for x in t), 'the ticket is in the file with what is left', t)
g = Game(OUT, W); g('ready', 'fly 1', 'spawning 0', 'wait 500'); check(g.end() == 0, 'opened, waited, closed')
c = ages(); left = max([x['ticks_left'][1] for x in t] or [0]); check(len(c) == 1 and abs(c[0] - b[0] - left) <= 3, 'it went on for exactly what was left', b, c, left)
check(tickets('the_nether') == [], 'and is over', tickets('the_nether'))

g = Game(OUT, W); g('ready', 'fly 1', 'spawning 0', 'wait 20'); through(A); through(N); g('wait 600'); check(g.end() == 0, 'there and back, and he stays near the portal')
b = c; c = ages(); check(len(c) == 1 and 290 <= c[0] - b[0] <= 320, 'the level he left goes on for 300 ticks after he came there, and no longer', b, c)

g = Game(OUT, W); g('ready', 'fly 1', 'spawning 0', 'wait 20'); through(A); through(N); g('wait 100'); g.p.kill(); g.p.wait()
g = Game(OUT, W); g('ready', 'wait 400'); check(g.end() == 0, 'killed meanwhile, opened, closed'); d = ages(); check(len(d) == 1 and d[0] >= c[0], 'nothing twice, nothing lost', c, d)
done(OUT)
