"""The elder guardian in the real test build: its curse every 1200 ticks and only within 50 blocks, its beam (also from near by), its spikes,
its home saved, and swimming back there.     usage: E2E_BIN=<copy of the test build> e2e_elder.py OUTDIR
exit 0 when every check passed; the world is deleted then"""
import math, os, shutil, sys
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *

OUT = os.path.abspath(sys.argv[1]); W = os.path.join(OUT, 'world'); bad = []; Y = 150; names = Blocks()
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
ONE = '@e[type=minecraft:elder_guardian,limit=1]'
CURSE = 'active_effects[{id:"minecraft:mining_fatigue",amplifier:2b%s}]'
HOME = 8                                     # x of the block where it first thinks; the tank goes from 0 to 44


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)


def play(name, *args):
    g = Game(OUT, W, '--radius', '6', *args, size=(160, 90), name=name); g.ready(); g.send('spawning 0'); return g


def cmd(*lines):
    for l in lines: G.send('chat /' + l)
def elders(): return G.ents('elder_guardian')
def at(): return elders()[0]['pos']
def aims(): return elders()[0]['rest'][1] != '0'
def health(): return G.vit()['health']
def heal(): cmd('effect give @s minecraft:instant_health 1 7'); G.wait(2); return health()
def until(what, n, t=1):
    for i in range(n):
        if what(): return True
        G.wait(t)
    return False
def has(who, *paths):                        # whether the data of this one have one of these; takes a tick
    x, z = (int(v // 1) for v in G.pos()[::2])
    cmd('setblock %d %d %d minecraft:air' % (x, Y + 9, z), *('execute if data entity %s %s run setblock %d %d %d minecraft:stone' % (who, p, x, Y + 9, z) for p in paths)); G.wait(1)
    return names.name(G.state(x, Y + 9, z)) == 'stone'
def cursed(): return has('@s', CURSE % '')
def loses(n=400):                            # the next loss of health, and after how many ticks
    h = health(); t = G.ticks
    return (round(h - health(), 2), G.ticks - t) if until(lambda: health() < h - 1, n) else (0, n)
def off(p): return math.dist(p, at())
def outside(x, y=Y):                         # a floor in the air, and the player on it
    cmd('gamemode creative'); G.send('fly 1'); cmd('tp @s %d.5 %d 20.5' % (x, y + 1)); G.wait(5); G.ready()
    cmd('fill %d %d 18 %d %d 22 minecraft:stone' % (x - 2, y - 1, x + 2, y - 1)); G.wait(2); G.send('fly 0'); cmd('tp @s %d.5 %d 20.5' % (x, y)); G.wait(5)


G = play('one', '--seed', '42', '--creative')
cmd('gamerule spawn_mobs false', 'gamerule natural_health_regeneration false', 'difficulty normal', 'attribute @s minecraft:max_health base set 200'); outside(HOME)
cmd('fill -1 %d -6 45 %d 6 minecraft:stone' % (Y - 1, Y + 4), 'fill 0 %d -5 44 %d 5 minecraft:water' % (Y, Y + 3)); G.wait(5)
cmd('summon minecraft:elder_guardian %d.5 %d 0.5' % (HOME, Y + 1)); G.wait(5); check('80 health', len(elders()) == 1 and elders()[0]['health'] == 80, elders()); check('has a home', has(ONE, 'home_radius') and has(ONE, 'home_pos'))

# the curse goes through walls, the beam does not
G.wait(1200); check('none in creative', not cursed()); cmd('gamemode survival'); check('200 health', heal() == 200, health())
check('cursed within a minute', until(cursed, 1210)); T = G.ticks
check('for five minutes', has('@s', *(CURSE % (',duration:%d' % d) for d in range(5990, 6001))))
cmd('effect clear @s'); check('gone', not cursed()); G.wait(1100); check('again', until(cursed, 200)); check('after 1200 ticks', abs(G.ticks - T - 1200) <= 1, G.ticks - T); T = G.ticks
cmd('effect clear @s'); outside(-52); cmd('gamemode survival'); G.wait(1220 - (G.ticks - T)); check('not beyond 50 blocks', off(G.pos()) > 50 and not cursed(), off(G.pos()))
outside(HOME); cmd('gamemode survival'); G.wait(2340 - (G.ticks - T)); check('nor before its time', not cursed()); check('near again', until(cursed, 200)); check('its clock went on', abs(G.ticks - T - 2400) <= 1, G.ticks - T)
check('no beam through the wall', health() == 200, health())

# the beam: 60 ticks after 10 to begin with; 3 magic, and its own 8 take the place of them
cmd('effect give @s minecraft:water_breathing infinite 0 true')


def meet(gap):                               # into the water beside it, on the side with more room
    x, y, z = at(); cmd('tp @s %.2f %d %.2f' % (x + (gap if x < 22 else -gap), Y, z)); G.wait(1)


meet(8); d = loses(); check('its beam takes 8', d[0] == 8 and d[1] >= 69, d); d = loses(); check('and again', d[0] == 8 and d[1] >= 70, d)
cmd('difficulty hard'); heal(); d = loses(); d = loses(); check('12 on hard', d[0] == 12, d); cmd('difficulty normal'); d = loses(); heal()
meet(8); check('it aims', until(aims, 200)); meet(1.5); near = off(G.pos()); d = loses(80); check('its beam goes on when one is near', near < 3 and off(G.pos()) < 3 and d[0] == 8, (near, off(G.pos()), d))
heal(); meet(8); check('it aims again', until(aims, 200)); G.wait(5); h = elders()[0]['health']; mine = health(); cmd('damage %s 5 minecraft:player_attack by @s' % ONE); G.wait(2); d = mine - health()
check('its spikes take 2 from who hits it', d == 2 and elders()[0]['health'] == h - 5, (d, h, elders()))

# taken away from home just before the world closes: it swims back after it is opened again
outside(HOME); h = elders()[0]['health']; cmd('tp %s 38.5 %d 0.5' % (ONE, Y + 1)); G.wait(2); check('30 blocks away', at()[0] > 36, at()); check('closed', G.quit() == 0)
G = play('two'); check('opened: it is there', until(elders, 40) and len(elders()) == 1 and elders()[0]['health'] == h and at()[0] > 30, (h, elders()))
t = G.ticks; check('it swims home', until(lambda: at()[0] < HOME + 17, 300, 10), at()); print('      after %d ticks' % (G.ticks - t))
G.wait(600); check('and stays there', at()[0] < HOME + 19, at()); check('ends well', G.quit() == 0)
if not bad: shutil.rmtree(W, ignore_errors=True)
print('%d failed' % len(bad) if bad else 'all ok'); sys.exit(bool(bad))
