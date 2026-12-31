"""Mobs outside the picture are not drawn (client.s Lunseen): the picture must stay the same byte for byte. One game, one tick:
every view is drawn with all mobs (`sight 100000`), as the game does it (`sight 4`) and with all mobs once more. Mobs of every
kind in t_plain stand all round, some burning, armed, named, glowing, leashed, young or falling over dead.
usage: E2E_BIN=<copy of the test build> e2e_entsight.py OUTDIR [bench]     exit 0 when every check passed
bench: five turns of two seconds each way with 220 mobs all round, no ticks, median frame in ms"""
import math, os, shutil, statistics, sys
for d in (os.path.dirname(os.path.abspath(__file__)), os.path.join(os.getcwd(), 'test')): sys.path.append(d)
from e2e_play import *

OUT = os.path.abspath(sys.argv[1])
BENCH = 'bench' in sys.argv[2:]
Y = 200
KINDS = 'pig cow sheep chicken zombie husk skeleton stray creeper spider cave_spider'.split()
EXTRA = ['', 'Fire:2000s', 'IsBaby:1b,Age:-24000', 'CustomName:"far",CustomNameVisible:1b', 'Glowing:1b',
         'leash:[I;0,%d,12]' % Y,
         'equipment:{mainhand:{id:"minecraft:iron_sword",count:1},head:{id:"minecraft:iron_helmet",count:1}}']
ALL = 100000
bad = []
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
G = Game(OUT, os.path.join(OUT, 'world'), '--seed', '42', '--radius', '4', '--creative', '--no-audio', name='entsight', size=(854, 480))


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)


def picture(sight):
    G.send('sight %g' % sight)
    px = G.shot('now')[2]
    return px, int(G.ask('stats').split()[-1])


def views(name, todo, faults=False):
    """Every view three ways. -> how many of them change with a margin of -1.95: that leaves
    only the point between a zombie's or skeleton's feet to go by, so those that stand half in the picture are missing"""
    differ, moved, less, wrong = [], [], 0, 0
    for yaw, pitch in todo:
        G.look(yaw, pitch)
        full, n = picture(ALL)
        cut, m = picture(4)
        again, _ = picture(ALL)
        if full != again: moved.append((yaw, pitch))
        elif full != cut: differ.append((yaw, pitch))
        less += m < n
        if faults: wrong += picture(-1.95)[0] != full
    check(name + ': two pictures of one tick are equal', not moved, moved)
    check(name + ': the same without the mobs out of sight', not differ, differ)
    check(name + ': fewer quads in most views', less > len(todo) // 2, '%d of %d' % (less, len(todo)))
    return wrong


try:
    G.ready(); G.send('spawning 0'); G.send('fly 1'); G.send('tp 0.5 %d 0.5' % (Y + 3)); G.ready()
    say = lambda c: G.send('chat /' + c)
    for c in ('time set noon', 'fill -24 %d -24 24 %d 24 minecraft:stone' % (Y - 1, Y - 1),
              'setblock 0 %d 12 minecraft:oak_fence' % Y): say(c)
    G.wait(3)
    for i in range(220 if BENCH else 66):
        a, r = i * 2.399963, 2.5 + (i % 11) * 1.9
        nbt = ','.join(x for x in ('NoAI:1b,PersistenceRequired:1b,Silent:1b,Rotation:[%df,0f]' % (i * 47 % 360), EXTRA[i % 7 if not BENCH else 0]) if x)
        say('summon minecraft:%s %.2f %d %.2f {%s}' % (KINDS[i % 11], .5 + r * math.cos(a), Y, .5 + r * math.sin(a), nbt))
        if i % 8 == 7: G.wait(1)
    G.wait(5); G.send('fly 0'); G.send('tp 0.5 %d 0.5' % Y); G.wait(20)
    check('the mobs are there', len(G.ents()) >= (200 if BENCH else 60), len(G.ents()))
    if BENCH:
        ms = {ALL: [], 4: []}
        G.send('flight 0.5 %d 0.5 0.5 %d 0.501 1 5' % (Y, Y)); G.readline()
        for turn in range(5):
            for s in ((ALL, 4) if turn % 2 else (4, ALL)):
                G.send('sight %g' % s)
                a = G.ask('flight 0.5 %d 0.5 0.5 %d 0.501 2 5' % (Y, Y)).split()
                ms[s].append(float(a[a.index('p50_ms') + 1]))
        for s, v in ms.items():
            print('%s  median frame %.3f ms (%.3f to %.3f)' % ('all mobs ' if s == ALL else 'in sight ', statistics.median(v), min(v), max(v)))
    else:
        wrong = views('standing', [(y, p) for y in range(0, 360, 15) for p in (-35, 0, 40)], True)
        check('a margin that is too small is found', wrong > 3, wrong)
        say('kill @e[type=minecraft:cow]'); say('kill @e[type=minecraft:spider]'); G.wait(9)
        views('dying', [(y, 0) for y in range(0, 360, 7)])
        G.send('fly 1'); G.send('tp 0.5 %d 0.5' % (Y + 6)); G.wait(5)
        views('from above', [(y, p) for y in range(0, 360, 20) for p in (30, 60, 90)])
except Dead as e:
    check('the game runs', False, e)
finally:
    G.p.kill()
shutil.rmtree(os.path.join(OUT, 'world'), ignore_errors=True); shutil.rmtree(os.path.join(OUT, 'home'), ignore_errors=True)
print('e2e_entsight: %d failures' % len(bad))
sys.exit(bool(bad))
