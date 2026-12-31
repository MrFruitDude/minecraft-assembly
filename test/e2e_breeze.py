"""Breezes and shulkers in the real test build: a breeze shoots, leaps and turns arrows away; a shulker shoots and lifts the
player, can be hit where its lid is on every side, lets its rider off when it teleports, and is the same after a save.
usage: E2E_BIN=<test build> e2e_breeze.py OUTDIR [solid]     exit 0 when every check passed. "solid": with the part of
vehicle.s that lets nobody through a shulker. Numbers: Horizon's mobs/breeze.rs and mobs/shulker.rs."""
import os, shutil, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *

OUT = os.path.abspath(sys.argv[1])
SOLID = 'solid' in sys.argv[2:]
bad, Y, T0 = [], 150, time.time()
S = Y + 1
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)


def check(name, ok, seen=''):
    print('%5.1f %s  %s%s' % (time.time() - T0, 'ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % str(seen)[:400]), flush=True)
    if not ok: bad.append(name)
def cmd(line, n=2): G.send('chat /' + line); G.wait(n)
def ents(kind): return [e for e in G.ents(kind) if e['pos'][1] > Y - 8]
def clean(): cmd('kill @e[type=!player]', 25); cmd('kill @e[type=!player]', 5)
def start(): return Game(OUT, os.path.join(OUT, 'world'), '--seed', '42', '--creative', name='breeze')


G = start(); G.ready(); G.send('spawning 0'); G.send('tp 0.5 %d 0.5' % (Y + 12)); G.ready()
for c in ('gamerule advance_time false', 'time set midnight', 'difficulty easy'): cmd(c)
cmd('fill -10 %d -10 10 %d 10 minecraft:glass' % (Y, Y + 9), 3); cmd('fill -9 %d -9 9 %d 9 minecraft:air' % (S, Y + 8), 3)
cmd('fill -10 %d -10 10 %d 10 minecraft:stone' % (Y, Y), 3)
clean(); G.send('tp 0.5 %d -6.5' % S)

# a breeze against the player
cmd('gamemode survival'); cmd('effect give @s minecraft:resistance infinite 4 true')
cmd('summon minecraft:breeze 0.5 %d 3.5' % S)
high, shots, aims = 0, set(), 0
for t in range(400):                                 # it chooses by chance: at least 300 ticks, until it leapt
    G.wait(2)
    if t > 150 and high > 2: break
    for e in ents(None):
        if e['type'] == 'breeze': high = max(high, e['pos'][1] - S); aims += e['rest'][1] == '1'
        if e['type'] == 'breeze_wind_charge': shots.add(e['id'])
    if t == 60: G.shot('breeze')
check('a breeze is after the player', aims > 50, aims)
check('it leaps', high > 2, high)
check('it shoots', len(shots) >= 2, shots); print('       %d wind charges, %.1f blocks high' % (len(shots), high))
clean(); cmd('gamemode creative')
cmd('summon minecraft:breeze 0.5 %d 3.5 {NoAI:1b}' % S); cmd('summon minecraft:arrow 0.5 %.1f -1.5 {Motion:[0.0,0.1,1.5]}' % (S + 1), 1)
z = []
for t in range(12):
    z += [e['pos'][2] for e in ents('arrow')]; G.wait(1)
b = ents('breeze')
check('it turns an arrow away', len(b) == 1 and b[0]['health'] == 30 and z and max(z) < 5 and z[-1] < max(z) - .5, (b, z)); clean()

# a shulker against the player
cmd('gamemode survival'); cmd('effect clear @s'); cmd('effect give @s minecraft:resistance infinite 3 true')
G.send('tp 0.5 %d -5.5' % S); cmd('summon minecraft:shulker 0.5 %d 3.5 {AttachFace:0b}' % S)
shots, up = set(), 0
for t in range(200):
    G.wait(2); shots |= {e['id'] for e in ents('shulker_bullet')}; up = max(up, G.pos()[1] - S)
    if t == 60: G.shot('shulker')
    if up > 1.5 and len(shots) > 1: break
check('a shulker shoots', len(shots) >= 1, shots); check('who is hit floats up', up > 1.5, up)
print('       %d bullets, %.1f blocks up after %d ticks' % (len(shots), up, t * 2 + 2))
clean(); cmd('effect clear @s'); cmd('gamemode creative')

# wide open without a mind, on a pillar so that each face has something to hold on to: its lid is where the crosshair finds it
def lid(face, d):
    """d: the way it opens. The lid is hit 1.2 blocks from the middle that way, nothing is once it is shut"""
    x, y, z = 4, S + 3, 4
    cmd('setblock %d %d %d minecraft:stone' % (x - d[0], y - d[1], z - d[2]))
    got = []
    for peek in (100, 0):
        cmd('summon minecraft:shulker %.1f %d %.1f {NoAI:1b,AttachFace:%db,Peek:%db}' % (x + .5, y, z + .5, face, peek)); G.wait(30)
        at = (x + .5 + 1.2 * d[0], y + .5 + 1.2 * d[1], z + .5 + 1.2 * d[2])
        eye = (at[0] - 2.2, at[2]) if d[2] or d[1] else (at[0], at[2] - 2.2)          # from the side
        cmd('gamemode spectator', 1); G.send('tp %f %f %f' % (eye[0], at[1] - 1.62, eye[1])); G.wait(2)
        cmd('gamemode creative', 1); G.send('tp %f %f %f' % (eye[0], at[1] - 1.62, eye[1])); G.aim(*at); G.wait(1)
        G.click(LEFT); got.append([e['health'] for e in ents('shulker')])          # a fist takes something even off a shut one
        if peek and face == 4: G.shot('lid')
        clean()
    cmd('setblock %d %d %d minecraft:air' % (x - d[0], y - d[1], z - d[2]))
    check('open on face %d its lid is hit, shut it is not' % face, len(got[0]) == 1 and got[0][0] < 30 and got[1] == [30], got)
for face, d in enumerate(((0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1), (1, 0, 0), (-1, 0, 0))): lid(face, d)

# a lid that opens takes along what is in its way: a pig above it, then the player beside it. One that is loaded open is open at
# once and pushes nobody, so it has to go after the player; it opens in 20 ticks and only then shoots. Open it is two blocks long;
# the last push is at most what it opens in a tick, 0.5 * pi * 0.05 = 0.08
def opens(seen):
    """Until it shoots: what seen() says then"""
    for t in range(300):
        G.wait(1)
        if ents('shulker_bullet'): return seen()
    return None
cmd('gamemode survival'); cmd('effect give @s minecraft:resistance infinite 4 true'); G.send('tp 0.5 %d -5.5' % S)
cmd('summon minecraft:pig 0.5 %.1f 3.5 {NoAI:1b}' % (S + 1.2)); cmd('summon minecraft:shulker 0.5 %d 3.5 {AttachFace:0b}' % S)
p = opens(lambda: ents('pig')); check('an opening lid lifts a pig', p and len(p) == 1 and 1.99 < p[0]['pos'][1] - S < 2.09, p)
clean(); cmd('effect clear @s minecraft:levitation'); cmd('setblock -1 %d 3 minecraft:stone' % S); G.send('tp 1.4 %d 3.5' % S); G.wait(5)
cmd('summon minecraft:shulker 0.5 %d 3.5 {AttachFace:4b}' % S)
p = opens(G.pos); check('and pushes the player aside', p and 2.29 < p[0] < 2.39 and abs(p[2] - 3.5) < .01, p); G.shot('pushed')
cmd('gamemode creative'); clean(); cmd('effect clear @s'); cmd('setblock -1 %d 3 minecraft:air' % S)

# its floor goes, and it goes elsewhere; the chicken on it stays
G.send('tp -6.5 %d -6.5' % S)
cmd('setblock 0 %d 3 minecraft:stone' % S); cmd('summon minecraft:shulker 0.5 %d 3.5 {Passengers:[{id:"minecraft:chicken"}]}' % (S + 1), 5)
c, s = ents('chicken'), ents('shulker')
check('a chicken rides it', len(c) == 1 and len(s) == 1 and c[0]['pos'][1] > S + (1.8 if SOLID else 1.5), (c, s))
cmd('setblock 0 %d 3 minecraft:air' % S)
for t in range(200):
    s = ents('shulker')
    if s and s[0]['pos'] != [.5, S + 1., 3.5]: break
    G.wait(1)
G.wait(3); c, s = ents('chicken'), ents('shulker')
def far(a, b): return sum((p - q) ** 2 for p, q in zip(a, b)) ** .5
check('without a hold it goes elsewhere', t < 199, s)
check('and its rider stays', len(c) == 1 and far(c[0]['pos'], (.5, S + 1, 3.5)) < 2.5 and far(c[0]['pos'], s[0]['pos']) > 1, (c, s)); clean()

if SOLID:
    cmd('summon minecraft:shulker 0.5 %d 3.5 {NoAI:1b}' % S); cmd('summon minecraft:pig 0.5 %d 3.5 {NoAI:0b}' % (S + 3)); G.wait(12)
    p = ents('pig'); check('a pig lands on it', len(p) == 1 and abs(p[0]['pos'][1] - S - 1) < .01, p); cmd('kill @e[type=minecraft:pig]', 25)
    cmd('gamemode survival'); G.send('tp 0.5 %d 3.5' % (S + 2)); G.wait(20); check('the player stands on it', abs(G.pos()[1] - S - 1) < .01, G.pos())
    G.send('tp 0.5 %d 0.5' % S); G.look(0, 0); G.input(FWD); G.wait(30); G.input(0); check('and does not walk through it', 2.69 < G.pos()[2] < 2.71, G.pos())
    cmd('gamemode creative'); clean()

# saved and loaded, open to the east
G.send('tp 0.5 %d -6.5' % S); cmd('setblock 3 %d 3 minecraft:stone' % S)
cmd('summon minecraft:shulker 4.5 %d 3.5 {NoAI:1b,AttachFace:4b,Peek:100b,Color:3b}' % S); cmd('summon minecraft:breeze -4.5 %d 3.5 {NoAI:1b}' % S); G.wait(30)
check('the game quits', G.quit() == 0)
G = start(); G.ready(); G.send('spawning 0'); G.wait(30)
s = ents('shulker'); check('both are there again', len(s) == 1 and len(ents('breeze')) == 1, G.ents())
G.send('tp 5.7 %d 1.3' % S); G.aim(5.7, S + .5, 3.5); G.wait(1); G.shot('loaded'); G.click(LEFT); s = ents('shulker'); check('and the lid is where it was', len(s) == 1 and s[0]['health'] < 30, s)
check('it quits cleanly', G.quit() == 0)
print('%d checks failed: %s' % (len(bad), bad) if bad else 'all passed')
sys.exit(bool(bad))
