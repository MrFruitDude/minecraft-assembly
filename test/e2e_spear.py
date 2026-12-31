"""Spears in the real test build, with the keys and buttons of a player: the jab with its reach and pierce, Lunge, the charge
by speed, a rider thrown off, and a zombie that charges the player.
usage: E2E_BIN=<test build> e2e_spear.py OUTDIR     exit 0 when every check passed. Numbers: Horizon's spear.rs, iron spear: reach
2 to 4.5, 12 ticks until it is down, damage from 4.6 blocks a second on, throws riders off from 11 on, 1 + floor(speed * 0.95)."""
import os, shutil, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *

OUT = os.path.abspath(sys.argv[1])
bad, Y, T0 = [], 150, time.time()
S = Y + 1
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)


def check(name, ok, seen=''):
    print('%5.1f %s  %s%s' % (time.time() - T0, 'ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % str(seen)[:400]), flush=True)
    if not ok: bad.append(name)
def cmd(line, n=2): G.send('chat /' + line); G.wait(n)
def ents(kind): return sorted((e for e in G.ents(kind) if e['pos'][1] > Y - 8), key=lambda e: e['pos'][2])
def health(kind): return [e['health'] for e in ents(kind)]
def clean(): cmd('kill @e[type=!player]', 25); cmd('kill @e[type=!player]', 5)
def still(kind, z, more=''): cmd('summon minecraft:%s 0.5 %d %.2f {NoAI:1b%s}' % (kind, S, z, more))
def spear(more=''): cmd('clear'); cmd('give @s minecraft:iron_spear' + more); G.tap(DIGITS[0]); G.wait(25)      # full strength again
def stand(z, at, up): G.send('tp 0.5 %d %.2f' % (S, z)); G.wait(2); G.aim(.5, S + up, at); G.wait(1)
def worn(): return [v[2] for v in G.inv().values() if v[0] == 'iron_spear']


G = Game(OUT, os.path.join(OUT, 'world'), '--seed', '42', '--creative', name='spear')
G.ready(); G.send('spawning 0'); G.send('tp 0.5 %d 0.5' % (Y + 12)); G.ready()
for c in ('gamerule advance_time false', 'time set midnight', 'difficulty easy'): cmd(c)
cmd('fill -6 %d -13 6 %d 13 minecraft:glass' % (Y, Y + 5), 3); cmd('fill -5 %d -12 5 %d 12 minecraft:air' % (S, Y + 5), 3)
cmd('fill -6 %d -13 6 %d 13 minecraft:stone' % (Y, Y), 3)
clean(); stand(-6.5, 0, 1.62); cmd('gamemode survival'); spear()

# a jab: two cows in a row, both within 4.5 blocks and further than an arm reaches; the third is too far
still('cow', -3.0); still('cow', -1.9); still('cow', .5); stand(-6.5, -1.9, .9); G.click(LEFT); G.shot('jab')
check('a jab goes through both cows, not to the third', health('cow') == [7, 7, 10], ents('cow'))
check('it wears the spear', worn() and worn()[0] > 0, G.inv())
G.wait(8); G.click(LEFT); check('without its strength back it does nothing', health('cow') == [7, 7, 10], ents('cow'))
G.wait(25); G.click(LEFT); check('with it back it does', health('cow') == [4, 4, 10], ents('cow')); clean()
still('cow', -5.4); G.wait(25); stand(-6.5, -5.4, .9); G.click(LEFT); check('a cow right in front is too near', health('cow') == [10], ents('cow')); clean()
cmd('setblock 0 %d -5 minecraft:dirt' % S); dirt = G.state(0, S, -5); stand(-6.5, -4.5, .5); G.buttons(LEFT); G.wait(60); G.buttons(0)
check('it breaks no block', dirt != 0 and G.state(0, S, -5) == dirt, (dirt, G.state(0, S, -5))); cmd('setblock 0 %d -5 minecraft:air' % S)

# Lunge: a jab into the air pulls the player along
stand(-6.5, 12, 1.62); G.wait(25); z = G.pos()[2]; G.click(LEFT); G.wait(10); check('without Lunge one stays', abs(G.pos()[2] - z) < .01, G.pos())
spear('[enchantments={"minecraft:lunge":3}]'); G.click(LEFT); G.wait(10); d = G.pos()[2] - z; check('Lunge III pulls ahead', d > 1, d); print('       %.2f blocks' % d)

# the charge: use held, running at a cow from ten blocks away. A sprint is 5.6 blocks a second: 1 + 5
def charge(kind, keys, first, up=.7, limit=80):
    """Until the first one's health changes: health of all then, blocks between the eyes and it"""
    stand(-11.5, 5.5, up); G.buttons(RIGHT); G.wait(14); G.input(keys)
    for t in range(limit):
        e = ents(kind); p = G.pos()
        if not e or e[0]['health'] != first or p[2] > e[0]['pos'][2] - 1.6: break
        G.aim(.5, S + up, e[0]['pos'][2]); G.wait(1)
        if t == 12: G.shot('charge')
    G.input(0); G.buttons(0); G.wait(1); return [q['health'] for q in ents(kind)], e and e[0]['pos'][2] - p[2]
spear(); still('cow', 5.5); h, d = charge('cow', FWD | SPRINT, 10); check('a sprint with the spear down', h == [4], (h, d))
check('hits from 4.5 blocks away', d and 4.6 < d < 5.4, d); print('       at %.2f blocks' % (d or 0)); clean()          # to its middle: half a cow, the margin and one step more
still('cow', 5.5); h, d = charge('cow', FWD, 10); check('a walk is too slow', h == [10], (h, d)); clean()
stand(-11.5, 5.5, .7); still('cow', -8.5); G.buttons(RIGHT); G.wait(40); G.buttons(0); check('and standing does nothing', health('cow') == [10], ents('cow')); clean()

# at 12 blocks a second riders come off; the pig has health enough to live on
cmd('effect give @s minecraft:speed infinite 5 true')
still('pig', 5.5, ',attributes:[{id:"minecraft:max_health",base:200.0d}],Health:200.0f,Passengers:[{id:"minecraft:husk",NoAI:1b,PersistenceRequired:1b}]'); G.wait(5); r = ents('husk')
check('a husk rides a pig', len(r) == 1 and abs(r[0]['pos'][1] - S - .16875) < .01, r)          # a pig's seat 0.86875, a husk sits 0.7 lower
h, d = charge('husk', FWD | SPRINT, 20, 1.5); G.wait(5); r, p = ents('husk'), ents('pig')
check('the charge hurts it', h and h[0] < 14, (h, d))
check('and throws it off', len(r) == 1 and len(p) == 1 and (abs(r[0]['pos'][1] - S) < .01 or abs(r[0]['pos'][0] - p[0]['pos'][0]) > .3), (r, p))
print('       %s health left, at %.2f blocks' % (h, d or 0)); G.shot('off'); clean(); cmd('effect clear @s')

# a zombie with a spear: it hits from further than an arm's length and backs off to come again
cmd('clear'); G.send('tp 0.5 %d -8.5' % S); G.look(0, 0); cmd('effect give @s minecraft:instant_health 1 10 true'); G.wait(5)
cmd('summon minecraft:zombie 0.5 %d 8.5 {equipment:{mainhand:{id:"minecraft:iron_spear",count:1}},PersistenceRequired:1b,IsBaby:0b}' % S)
full, hits, back, was = G.vit()['health'], [], 0, None
def gap(): p, z = G.pos(), ents('zombie'); return ((p[0] - z[0]['pos'][0]) ** 2 + (p[2] - z[0]['pos'][2]) ** 2) ** .5 if z else 0
for t in range(400):
    G.wait(1); n = G.vit()['health']
    if was is not None and n < was - .5: hits.append((t, gap(), was - n)); G.shot('stabbed') if len(hits) == 1 else None
    was = n
    if hits: back = max(back, gap())
    if n < 6: cmd('effect give @s minecraft:instant_health 1 10 true', 1); was = G.vit()['health']
    if len(hits) > 1 and back > 6: break
check('a zombie charges the player', len(hits) >= 1, (full, was, ents('zombie'))); check('from a distance', hits and hits[0][1] > 1.2, hits)
check('and backs off', back > 6, back); print('       hits (tick, blocks, damage): %s, then %.1f blocks away' % ([(a, round(b, 2), round(c, 1)) for a, b, c in hits], back))
clean(); check('it quits cleanly', G.quit() == 0)
print('%d checks failed: %s' % (len(bad), bad) if bad else 'all passed')
sys.exit(bool(bad))
