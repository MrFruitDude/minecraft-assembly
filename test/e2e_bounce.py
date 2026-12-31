"""Slime, beds, honey and Dolphin's Grace in the real test build: how high the player, an item and a cow come back up, and what
the falls cost. The player's heights are those of test/fixtures/bounce.bin (Horizon's own movement): from 9 blocks over the floor, a bed is 0.5625 high.
usage: E2E_BIN=<copy of the test build> e2e_bounce.py OUTDIR [PART..]     exit 0 when every check passed
Parts: slime sneak bed honey others grace"""
import os, shutil, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *

OUT = os.path.abspath(sys.argv[1])
PARTS = sys.argv[2:]
bad = []
Y = 200                                 # the floors' blocks lie at Y, one stands at Y + 1
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
G = Game(OUT, os.path.join(OUT, 'world'), '--seed', '42', '--radius', '3', '--creative', name='bounce', size=(640, 360))


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)
def cmd(line): G.send('chat /' + line)
def near(a, b, by=.002): return abs(a - b) < by
def heal(): cmd('effect give @s minecraft:instant_health 1 9'); G.wait(2)


def drop(x, z, up, ticks, held=0):
    """From rest `up` over the floors' top: the height over it after every tick"""
    heal(); G.input(held); G.send('tp %s %s %s' % (x, Y + 1 + up, z)); G.ready()
    r = []
    for _ in range(ticks): G.wait(1); r.append(G.pos()[1] - Y - 1)
    G.input(0)
    return r


def apex(ys):
    """The highest point after the first time it goes up again"""
    for i in range(1, len(ys)):
        if ys[i] > ys[i - 1] + 1e-4: return max(ys[i:])
    return None


def slime():
    y = drop(2.5, 2.5, 9, 45); G.shot('slime')
    check('slime throws the player back up', apex(y) is not None and near(apex(y), 5.96682), (apex(y), y))
    check('slime: the fall costs nothing', G.vit()['health'] == 20, G.vit())


def sneak():
    y = drop(2.5, 2.5, 9, 30, SNEAK)
    check('sneaking on slime: no way back up', apex(y) is None and near(y[-1], 0), y)
    check('sneaking on slime: costs nothing', G.vit()['health'] == 20, G.vit())


def bed():
    y = drop(12.5, 2.5, 9, 30); G.shot('bed')
    check('a bed throws the player back up, less far', apex(y) is not None and near(apex(y), 3.78186), (apex(y), y))
    # half of 9 blocks, less the 3 that are free: one half heart. Stone would take six
    check('a bed takes half of the fall', G.vit()['health'] == 19, G.vit())


def honey():
    # the wall is eight high; one falls beside it from 14 up and only then pushes against it. A slide is 0.1274 a tick
    heal(); G.look(0, 0); G.input(0); G.send('tp 22.5 %d 3.69' % (Y + 15)); G.ready(); y = [14.0]
    while y[-1] > 7.5: G.wait(1); y.append(G.pos()[1] - Y - 1)
    G.input(FWD)
    for i in range(45):
        G.wait(1); y.append(G.pos()[1] - Y - 1)
        if i == 25: G.shot('honey')
    steps = [a - b for a, b in zip(y, y[1:])]
    slow = [s for s in steps if near(s, .1274, .0002)]
    check('honey: the player slides down its side', len(slow) > 30, steps)
    G.input(0); n = 0
    while not G.flags() & 1 and n < 120: G.wait(1); n += 1
    G.wait(3); check('honey: down on the ground without harm', G.vit()['health'] == 20 and near(G.pos()[1], Y + 1), (G.vit(), G.pos()))


def others():
    """An item and a cow over the bed. A cow has ten points of health, a fall of 9 onto a bed takes one"""
    G.send('tp 12.5 %d -1.5' % (Y + 1)); G.ready(); G.look(0, 0)
    cmd('summon minecraft:item 11.5 %d 2.5 {Item:{id:"minecraft:stone",count:1},PickupDelay:200s}' % (Y + 6))
    cmd('summon minecraft:cow 13.5 %d 2.9' % (Y + 10)); item, cow, health = [], [], None
    for i in range(34):
        G.wait(1)
        for e in G.ents('item'):
            if e['pos'][1] > Y: item.append(e['pos'][1] - Y - 1)     # others lie on the ground far below
        for e in G.ents('cow'):
            if e['pos'][1] > Y: cow.append(e['pos'][1] - Y - 1); health = e['health']
        if i == 24: G.shot('others')
    a, b = apex(item), apex(cow)
    # On the ground without sideways speed an item moves only when (ticks + id) % 4 is 0, and gravity goes on pulling while
    # it waits (horizon-client/src/entities/item_move.rs): the ticks it lies there, 1 to 4, decide how high it comes.
    # The game tells heights with two decimals
    first = next((i for i, y in enumerate(item) if near(y, .5625, .0051)), None)
    lies = 0 if first is None else next((i for i, y in enumerate(item[first:]) if not near(y, .5625, .0051)), 0)
    want = {1: 1.640, 2: 1.386, 3: 1.163, 4: .972}.get(lies)
    check('an item comes back up from a bed', None not in (a, want) and near(a, want, .005), (a, want, lies, item))
    check('a cow comes back up from a bed', b is not None and near(b, 3.78, .02), (b, cow))
    check('the bed takes half of the cow\'s fall', health == 9, health)
    cmd('kill @e[type=!player]')


def swim():
    """Blocks a tick after 25 ticks of swimming along the pool"""
    G.input(0); G.send('tp 32.5 %s 1.5' % (Y + 2)); G.ready(); G.look(0, 0); G.wait(3); G.input(FWD | SPRINT); G.wait(25)
    a = G.pos()[2]; G.wait(1); b = G.pos()[2]; G.shot('swim'); G.input(0)
    return b - a


def grace():
    """living_fluid.rs: a tick adds 0.98 * 0.02; 0.9 of it all stays while sprinting, 0.96 with the effect. From rest, 26 ticks"""
    def after(keeps): return .98 * .02 * (1 - keeps ** 26) / (1 - keeps)
    heal(); cmd('effect clear @s'); a = swim(); cmd('effect give @s minecraft:dolphins_grace 30 0 true'); b = swim()
    print('      %.4f blocks a tick, with the effect %.4f' % (a, b))
    check('swimming without the effect', near(a, after(.9)), (a, after(.9)))
    check('Dolphin\'s Grace: faster', near(b, after(.96)), (b, after(.96)))
    cmd('effect clear @s'); c = swim(); check('and gone with it', near(a, c, .02), (a, c))
    # a real one: beside a swimming player it gives the effect for five seconds
    cmd('summon minecraft:dolphin 33.5 %s 5' % (Y + 2)); best = 0
    for i in range(6):
        G.input(FWD | SPRINT); G.look(0 if i % 2 == 0 else 180, 0); z = G.pos()[2]
        for _ in range(25):
            G.wait(1); n = G.pos()[2]; best = max(best, abs(n - z)); z = n
        if best > .3: break
    G.shot('dolphin'); G.input(0)
    check('a dolphin gives it', best > .3, best); cmd('kill @e[type=dolphin]')


try:
    G.ready(); G.send('spawning 0'); G.send('fly 1'); G.send('tp 15.5 %d -3.5' % (Y + 20)); G.ready()
    for c in ('gamerule send_command_feedback false', 'gamerule natural_health_regeneration false', 'time set noon', 'weather clear',
              'fill -1 %d -3 40 %d 6 minecraft:stone' % (Y, Y), 'fill 0 %d 0 5 %d 5 minecraft:slime_block' % (Y, Y),
              'fill 10 %d 2 14 %d 2 minecraft:red_bed[part=foot,facing=south]' % (Y + 1, Y + 1),
              'fill 10 %d 3 14 %d 3 minecraft:red_bed[part=head,facing=south]' % (Y + 1, Y + 1),
              'fill 20 %d 4 24 %d 4 minecraft:honey_block' % (Y + 1, Y + 8),
              'fill 30 %d -1 35 %d 40 minecraft:stone' % (Y, Y + 4), 'fill 31 %d 0 34 %d 39 minecraft:water' % (Y + 1, Y + 4),
              'gamemode survival'): cmd(c)
    G.send('fly 0'); G.send('tp 2.5 %d 2.5' % (Y + 1)); G.ready(); G.wait(3)
    check('the beds lie there', G.state(12, Y + 1, 2) != 0 and G.state(12, Y + 1, 3) != 0)
    for part in (slime, sneak, bed, honey, others, grace):
        if not PARTS or part.__name__ in PARTS: print('-- ' + part.__name__, flush=True); part()
except Dead as e:
    check('the game runs', False, e)
finally:
    G.kill()
print('e2e_bounce: %d failures' % len(bad))
sys.exit(bool(bad))
