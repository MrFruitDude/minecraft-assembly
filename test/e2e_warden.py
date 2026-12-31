"""The warden in the real test build: called by a shrieker, hit, its blow, a shield, the sonic boom through a wall, saved and opened again,
digs away.     usage: E2E_BIN=<copy of the test build> e2e_warden.py OUTDIR     exit 0 when every check passed; the world is deleted then"""
import os, shutil, sys
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *

OUT = os.path.abspath(sys.argv[1]); W = os.path.join(OUT, 'world'); bad = []; Y = 150; names = Blocks()
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
ONE = '@e[type=minecraft:warden,limit=1]'


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)


def play(name, *args):
    g = Game(OUT, W, '--radius', '6', *args, size=(160, 90), name=name); g.ready(); g.send('spawning 0'); return g


def cmd(*lines):
    for l in lines: G.send('chat /' + l)
def wardens(): return G.ents('warden')
def health(): return G.vit()['health']
def heal(): cmd('effect give @s minecraft:instant_health 1 7'); G.wait(2); return health()
def until(what, n, t=1):
    for i in range(n):
        if what(): return True
        G.wait(t)
    return False
def has(path):                               # whether the warden's own data have this
    cmd('setblock 30 %d 30 minecraft:air' % Y, 'execute if data entity %s %s run setblock 30 %d 30 minecraft:stone' % (ONE, path, Y)); G.wait(1)
    return names.name(G.state(30, Y, 30)) == 'stone'
def loses(n=400):                            # the next loss of health, and after how many ticks
    h = health(); t = G.ticks
    return (round(h - health(), 2), G.ticks - t) if until(lambda: health() < h - 1, n) else (0, n)


G = play('one', '--seed', '42', '--creative'); cmd('gamerule spawn_mobs false', 'gamerule natural_health_regeneration false', 'difficulty normal', 'tp @s 0.5 %d 0.5' % (Y + 5)); G.send('fly 1'); G.wait(20); G.ready()
cmd('fill -16 %d -16 16 %d 16 minecraft:air' % (Y, Y + 12), 'fill -16 %d -16 16 %d 16 minecraft:stone' % (Y - 1, Y - 1)); G.wait(3)
cmd('setblock 0 %d 0 minecraft:sculk_shrieker[can_summon=true]' % Y, 'gamemode survival', 'attribute @s minecraft:max_health base set 200'); G.send('fly 0'); G.wait(2)
cmd('tp @s 0.5 %d 0.5' % (Y + 1)); check('200 health', heal() == 200, health()); t = G.ticks
check('called by the shrieker', until(wardens, 300, 5) and len(wardens()) == 1, wardens()); t = G.ticks - t; check('at the fourth warning', t >= 600, t)
cmd('damage %s 50 minecraft:player_attack by @s' % ONE); G.wait(2); check('nothing hurts it while it emerges', wardens()[0]['health'] == 500 and has('Brain.memories."minecraft:is_emerging"'), wardens())
cmd('setblock 0 %d 0 minecraft:air' % Y, 'tp @s 8.5 %d 8.5' % Y); G.wait(150); check('it is out', not has('Brain.memories."minecraft:is_emerging"'))

cmd('damage %s 50 minecraft:player_attack by @s' % ONE); G.wait(2); check('hit', wardens()[0]['health'] == 450, wardens()); check('and angry', has('anger.suspects[0]'))
d = loses(); check('its blow takes 30', d[0] == 30, d)
cmd('clear @s', 'item replace entity @s weapon.offhand with minecraft:shield', 'tp @s 4.5 %d 4.5' % Y); G.wait(2); heal()


def face():
    p = wardens()[0]['pos']; G.aim(p[0], p[1] + 1.6, p[2])


G.buttons(RIGHT); h = health(); worn = lambda: next((s[2] for s in G.inv().values() if s[0] == 'shield'), None)
for _ in range(200):
    face(); G.wait(1)
    if worn() or health() < h: break
check('a shield stops one', health() == h and worn() == 31, (h, health(), worn()))
for _ in range(90):                                    # that one took 31 off the shield, and put it out of use for 100 ticks
    face(); G.wait(1)
    if health() < h: break
check('but not the next', health() == h - 30, (h, health())); G.buttons(0); cmd('clear @s')

cmd('fill 7 %d 7 9 %d 9 minecraft:obsidian' % (Y, Y + 8), 'setblock 8 %d 8 minecraft:air' % (Y + 6), 'setblock 8 %d 8 minecraft:air' % (Y + 7), 'tp @s 8.5 %d 8.5' % (Y + 6)); G.wait(2); heal()
d = loses(); check('its boom takes 10 through the wall', d[0] == 10, d); d = loses(); check('and again', d[0] == 10, d)
h = wardens()[0]['health']; at = wardens()[0]['pos']; check('closed', G.quit() == 0)
G = play('two'); check('opened: it is there', until(wardens, 40) and len(wardens()) == 1 and wardens()[0]['health'] == h, (h, wardens())); check('still angry', has('anger.suspects[0]'))
d = loses(); check('and booms on', d[0] == 10, d)
cmd('gamemode creative'); t = G.ticks
check('left alone it digs away', until(lambda: not wardens(), 400, 10), wardens()); t = G.ticks - t; check('after a minute and more', t >= 1200, t)
check('ends well', G.quit() == 0)
if not bad: shutil.rmtree(W, ignore_errors=True)
print('%d failed' % len(bad) if bad else 'all ok'); sys.exit(bool(bad))
