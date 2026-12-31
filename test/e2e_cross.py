"""Things through a portal while the player stays, in the real test build: the other dimension is loaded for them, they come out there at once,
and it is all in the saved world. usage: E2E_BIN=<test build> e2e_cross.py OUTDIR     exit 0 when every check passed. About a minute"""
import glob, gzip, os, shutil, struct, sys, zlib
for d in (os.path.dirname(os.path.abspath(__file__)), os.path.join(os.getcwd(), 'test')): sys.path.append(d)
from dimgame import *

OUT = os.path.abspath(sys.argv[1]); W = os.path.join(OUT, 'world')
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)


def things(dim, kind='minecraft:diamond'):
    """count and age of the items of that kind in a saved dimension"""
    out = []
    for f in glob.glob(W + '/dimensions/minecraft/%s/entities/*.mca' % dim):
        b = open(f, 'rb').read()
        for i in range(min(1024, len(b) // 4)):
            o, = struct.unpack_from('>I', b, 4 * i)
            if not o: continue
            p = (o >> 8) * 4096; n, how = struct.unpack_from('>IB', b, p); d = b[p + 5:p + 4 + n]
            for _, e in read(zlib.decompress(d) if how == 2 else gzip.decompress(d))['Entities'][1]:
                if e['id'][1] == 'minecraft:item' and e['Item'][1]['id'][1] == kind: out.append((e['Item'][1]['count'][1], e['Age'][1], [v for _, v in e['Pos'][1]]))
    return sorted(out)


def waiting():
    p = W + '/data/horizon_portal_arrivals.dat'
    return len(read(gzip.open(p).read())['arrivals'][1]) if os.path.exists(p) else 0


def throw(n): g('chat /summon minecraft:item 100.5 160.5 100.5 {Item:{id:"minecraft:diamond",count:%d},PickupDelay:32767}' % n)



def here():
    """items around the portal: others may lie in caves"""
    return [o for o in g.ents('item') if all(abs(float(v) - p) < 8 for v, p in zip(o.split()[3:6], (100, 160, 100)))]


g = Game(OUT, W, seed=42)
g('ready', 'fly 1', 'spawning 0', 'chat /tp @s 100.5 172 100.5', 'ready')
for i in range(-1, 3):
    for j in range(-1, 4):
        if i in (-1, 2) or j in (-1, 3): g.put(100 + i, 160 + j, 100, 'obsidian')
g.put(100, 160, 100, 'fire'); g('wait 3')
throw(3); g('wait 5'); check(not here(), 'it is gone at home', here())
g('wait 280'); check(g.end() == 0, 'closed, and the player was never away')
a = things('the_nether'); check([n for n, _, _ in a] == [3] and waiting() == 0, 'it is in the Nether, once', a, waiting())
check(a and 60 < a[0][1] <= 290, 'and has aged there', a); check(a and max(abs(a[0][2][0] - 12.5), abs(a[0][2][2] - 12.5)) < 20, 'where the portal leads', a)

g = Game(OUT, W); g('ready', 'fly 1', 'spawning 0', 'wait 20'); throw(5); throw(7); g('wait 700'); check(g.end() == 0, 'two more, and a long wait')
b = things('the_nether'); check([n for n, _, _ in b] == [3, 5, 7] and waiting() == 0, 'all three are there', b, waiting())
check(len(b) == 3 and all(250 < x[1] < 420 for x in b[1:]), 'and it went on for the 300 ticks of a portal, and no longer', b)

g = Game(OUT, W); g('ready', 'fly 1', 'spawning 0', 'wait 20'); throw(9); g('wait 3', 'save', 'wait 3'); g.p.kill(); g.p.wait()
g = Game(OUT, W); g('ready', 'fly 1', 'spawning 0', 'wait 60'); check(not here(), 'killed on the way: not back at home', here()); g('wait 60'); check(g.end() == 0, 'opened again')
c = things('the_nether'); check([n for n, _, _ in c] == [3, 5, 7, 9] and waiting() == 0 and not things('overworld'), 'and there once', c, waiting())
done(OUT)
