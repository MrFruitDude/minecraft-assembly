"""Piglins, piglin brutes and hoglins in the real test build, with the commands and clicks of a player: who they are after,
trades by hand and from the ground, a child of two hoglins, the change into a zombified piglin, and all of it after a save.
usage: E2E_BIN=<test build> e2e_piglin.py OUTDIR     exit 0 when every check passed. Numbers: Horizon's mobs/piglin.rs."""
import os, shutil, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *

OUT = os.path.abspath(sys.argv[1])
bad, Y, T0 = [], 150, time.time()
S = Y + 1
STAY = 'IsImmuneToZombification:1b,PersistenceRequired:1b'
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)


def check(name, ok, seen=''):
    print('%5.1f %s  %s%s' % (time.time() - T0, 'ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % str(seen)[:400]), flush=True)
    if not ok: bad.append(name)
def cmd(line, n=2): G.send('chat /' + line); G.wait(n)
def ents(kind): return [e for e in G.ents(kind) if e['pos'][1] > Y - 8]
def target(kind): return [int(e['rest'][1]) for e in ents(kind)]
def items(): return ents('item')
def clean(): cmd('kill @e[type=!player]', 25); cmd('kill @e[type=!player]', 5)
def start(): return Game(OUT, os.path.join(OUT, 'world'), '--seed', '42', '--creative', name='piglin')
def until(ok, limit, step=2):
    """Ticks until ok() is true, or None"""
    for t in range(0, limit, step):
        if ok(): return t
        G.wait(step)
    return limit if ok() else None
def click(kind, up, button=RIGHT):
    """One click at a mob from two blocks away"""
    p = ents(kind)[0]['pos']; G.send('tp %f %d %f' % (p[0], S, p[2] - 2 if p[2] > 2 else p[2] + 2)); G.wait(1)
    p = ents(kind)[0]['pos']; G.aim(p[0], p[1] + up, p[2]); G.click(button)
def gold(on): cmd('item replace entity @s armor.head with minecraft:%s' % ('golden_helmet' if on else 'air'))


G = start(); G.ready(); G.send('spawning 0'); G.send('tp 0.5 %d 0.5' % (Y + 12)); G.ready()
for c in ('gamerule advance_time false', 'time set midnight', 'difficulty easy'): cmd(c)
cmd('fill -9 %d -9 9 %d 9 minecraft:glass' % (Y, Y + 4), 3); cmd('fill -8 %d -8 8 %d 8 minecraft:air' % (S, Y + 4), 3)
cmd('fill -9 %d -9 9 %d 9 minecraft:stone' % (Y, Y), 3)
clean(); G.send('tp 0.5 %d -6.5' % S); cmd('gamemode survival'); cmd('effect give @s minecraft:resistance infinite 4 true')

# who they are after
gold(True); cmd('summon minecraft:piglin 0.5 %d 5.5 {%s}' % (S, STAY)); G.wait(100)
check('a player in gold is left alone', target('piglin') == [0], ents('piglin'))
gold(False); t = until(lambda: target('piglin') == [1], 100); check('one without gold is not', t is not None, ents('piglin')); G.shot('angry')
print('       after %s ticks' % t); clean()
gold(True); cmd('summon minecraft:piglin_brute 0.5 %d 5.5 {%s}' % (S, STAY))
t = until(lambda: target('piglin_brute') == [1], 100); check('a brute goes for gold wearers too', t is not None, ents('piglin_brute')); G.shot('brute')
clean()

# their gold: mined, a chest opened, a chest boat opened, each before the eyes of one that does not mind the player yet
def robbed(name, act, t=30):
    cmd('kill @e[type=!player]', 25); G.send('tp 0.5 %d -6.5' % S); gold(True); cmd('summon minecraft:piglin 0.5 %d 1.5 {%s}' % (S, STAY)); G.wait(5)
    if name == 'a chest boat': cmd('summon minecraft:oak_chest_boat 0.5 %d -4.5' % S, 5)
    was = target('piglin'); act(); n = until(lambda: target('piglin') == [1], t); check('%s is theirs' % name, was == [0] and n is not None, (was, ents('piglin')))
    G.buttons(0)
    if G.screen(): G.tap(ESC)
def mine():
    G.aim(.5, S + .5, -4.5); G.buttons(LEFT); until(lambda: G.state(0, S, -5) == 0, 200)
def use(): G.aim(.5, S + .4, -4.5); G.click(RIGHT)
def use_low():                               # a boat only opens for one that sneaks
    G.input(SNEAK); G.wait(2); use(); G.input(0)
cmd('setblock 0 %d -5 minecraft:gold_block' % S); cmd('clear'); cmd('give @s minecraft:diamond_pickaxe'); G.tap(DIGITS[0]); robbed('a gold block', mine)
cmd('setblock 0 %d -5 minecraft:stone' % S); cmd('kill @e[type=!player]', 25); cmd('summon minecraft:piglin 0.5 %d 1.5 {%s}' % (S, STAY)); G.send('tp 0.5 %d -6.5' % S); G.wait(3)
mine(); G.buttons(0); G.wait(20); check('stone is not', target('piglin') == [0] and G.state(0, S, -5) == 0, ents('piglin')); cmd('clear @s minecraft:diamond_pickaxe')
cmd('setblock 0 %d -5 minecraft:chest' % S); robbed('a chest', use); cmd('setblock 0 %d -5 minecraft:air' % S)
robbed('a chest boat', use_low); clean()

# a trade from the ground, then one by hand; the loot is random but never gold
G.send('tp 0.5 %d -6.5' % S); cmd('summon minecraft:piglin 0.5 %d 5.5 {%s}' % (S, STAY)); G.wait(5)
cmd('summon minecraft:item 0.5 %d 3.5 {Item:{id:"minecraft:gold_ingot",count:1}}' % S, 1)
t = until(lambda: not items(), 200, 1); check('it fetches an ingot', t is not None, (items(), ents('piglin'))); G.wait(10); G.shot('admires')
t = until(items, 160, 1); check('and throws something back about 119 ticks later', t is not None and 100 <= t + 10 <= 125, t); print('       %s ticks, %d stacks' % (t and t + 10, len(items())))
cmd('kill @e[type=item]', 3); cmd('clear'); gold(True); cmd('give @s minecraft:gold_ingot 3'); G.tap(DIGITS[0])
t = until(lambda: click('piglin', 1.2) or G.count('gold_ingot') == 2, 40); check('it takes one ingot from the hand', G.count('gold_ingot') == 2, G.inv())
G.send('tp 0.5 %d -6.5' % S)
click('piglin', 1.2); check('and no second one while it admires', G.count('gold_ingot') == 2, G.inv()); G.send('tp 0.5 %d -6.5' % S)
t = until(items, 160, 1); check('a trade comes from that too', t is not None, t); clean()

# two hoglins and their child
cmd('clear'); gold(True); cmd('gamemode creative')
for x in (-1.5, 1.5): cmd('summon minecraft:hoglin %.1f %d 5.5 {%s}' % (x, S, STAY))
cmd('give @s minecraft:crimson_fungus 8'); G.tap(DIGITS[0])
def feed():
    for e in ents('hoglin'):
        p = e['pos']; G.send('tp %f %d %f' % (p[0], S, p[2] - 2.2 if p[2] > 0 else p[2] + 2.2)); G.wait(1)
        p = [q for q in ents('hoglin') if q['id'] == e['id']][0]['pos']; G.aim(p[0], p[1] + .7, p[2]); G.click(RIGHT)
    return len(ents('hoglin')) == 3
t = until(feed, 300, 4); check('two fed hoglins have a child', len(ents('hoglin')) == 3, ents('hoglin')); G.shot('hoglins'); clean()

# outside the nether for 300 ticks
cmd('summon minecraft:piglin 0.5 %d 5.5 {PersistenceRequired:1b}' % S); t = until(lambda: ents('zombified_piglin'), 340)
check('without the tag it is a zombified piglin after 300 ticks', t is not None and 294 <= t <= 310, t); clean()

# saved and loaded: what it holds to look at comes back. How long it looks is not saved, as in Horizon: it keeps the ingot until it is hit or dies
G.send('tp 0.5 %d -6.5' % S)
cmd('summon minecraft:piglin 0.5 %d 5.5 {%s}' % (S, STAY)); cmd('summon minecraft:piglin_brute 4.5 %d 5.5 {%s}' % (S, STAY))
cmd('summon minecraft:item 0.5 %d 4.5 {Item:{id:"minecraft:gold_ingot",count:1}}' % S, 1)
t = until(lambda: not items(), 200, 1); check('it has the ingot before the save', t is not None, items()); check('the game quits', G.quit() == 0)
G = start(); G.ready(); G.send('spawning 0'); G.wait(5)
check('both are there again', len(ents('piglin')) == 1 and len(ents('piglin_brute')) == 1, G.ents())
G.shot('loaded'); cmd('kill @e[type=minecraft:piglin]', 25); check('and the ingot is not lost', len(items()) == 1, (items(), ents('piglin')))
check('it quits cleanly', G.quit() == 0)
print('%d checks failed: %s' % (len(bad), bad) if bad else 'all passed')
sys.exit(bool(bad))
