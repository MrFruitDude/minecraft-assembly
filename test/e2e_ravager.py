"""A ravager in the real test build: what it hurts, breaks and throws, and what a shield does to it.
usage: e2e_ravager.py OUTDIR     exit 0 when every check passed.  E2E_BIN=... picks the test build.
Expected numbers: vanilla's 12 for a bite and 6 for a roar; on easy a player takes min(half + 1, all) of them: 7 and 4."""
import glob, os, shutil, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *

OUT = os.path.abspath(sys.argv[1])
bad, Y = [], 150
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
T0 = time.time()
B = Blocks()


def check(name, ok, seen=''):
    print('%5.1f %s  %s%s' % (time.time() - T0, 'ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)
def cmd(line, n=2): G.send('chat /' + line); G.wait(n)
def one(kind):
    e = G.ents(kind); return e[0] if e else None
def clean():
    cmd('gamemode creative', 1); cmd('kill @e[type=!player]', 25); cmd('kill @e[type=!player]', 25)
    cmd('tp @s 0.5 %d 0.5' % (Y + 1)); cmd('effect clear @s'); cmd('effect give @s minecraft:instant_health 1 10 true')
def name(x, y, z): return B.name(G.state(x, y, z))


G = Game(OUT, os.path.join(OUT, 'world'), '--seed', '42', '--creative', name='ravager'); G.ready(); G.send('spawning 0')
G.send('tp 0.5 %d 0.5' % (Y + 12)); G.ready()
cmd('gamerule advance_time false'); cmd('time set noon'); cmd('difficulty easy')
for x in range(-64, 64, 32):
    for z in range(-64, 64, 32): cmd('fill %d %d %d %d %d %d minecraft:stone' % (x, Y, z, x + 31, Y, z + 31), 1)
G.wait(10); clean()

# ---- the roar: it hurts and throws all but illagers
S = Y + 1
cmd('summon minecraft:pig 3.5 %d 0.5' % S, 1); cmd('summon minecraft:pillager 0.5 %d 4.5' % S, 1)
cmd('gamemode survival'); h0 = G.vit()['health']
p0, q0 = one('pig')['pos'], one('pillager')['pos']
cmd('summon minecraft:ravager 0.5 %d 2.9 {NoAI:1b,StunTick:2}' % S, 1)
G.wait(8); check('no roar before its tenth tick', G.vit()['health'] == h0 and one('pig')['health'] == 10, (G.vit(), one('pig')))
G.wait(8)
pig, pil = one('pig'), one('pillager')
check('a roar takes 6 from a pig', pig and pig['health'] == 4, pig)
check('and throws it', pig and math.dist(pig['pos'], p0) > 3, (p0, pig))
check('none from a pillager', pil and pil['health'] == 24, pil)
check('but throws it too', pil and math.dist(pil['pos'], q0) > 3, (q0, pil))
check('4 from the player on easy', abs(G.vit()['health'] - (h0 - 4)) < 0.01, G.vit())
check('and throws the player', math.dist(G.pos(), (0.5, S, 0.5)) > 3, G.pos())
G.shot('roar'); clean()

# ---- crops under its feet, NoAI or not
cmd('setblock 20 %d 0 minecraft:farmland' % Y); cmd('setblock 20 %d 0 minecraft:wheat[age=7]' % S)
check('wheat stands', name(20, S, 0) == 'wheat', name(20, S, 0))
cmd('summon minecraft:ravager 20.5 %d 0.5 {NoAI:1b}' % S, 4)
check('it tramples wheat', name(20, S, 0) == 'air', name(20, S, 0))
check('which drops', one('item') is not None, G.ents()); clean()

# ---- it bites, and leaves do not hold it
cmd('fill 7 %d -2 11 %d 2 minecraft:oak_leaves[persistent=true]' % (S, S + 3)); cmd('fill 8 %d -1 10 %d 1 minecraft:air' % (S, S + 2))
cmd('setblock 7 %d 0 minecraft:air' % (S + 1))                  # a hole at eye height: it must see whom it hunts
cmd('gamemode survival'); h0 = G.vit()['health']
cmd('summon minecraft:ravager 9.5 %d 0.5' % S)
n = 0
while G.vit()['health'] == h0 and n < 400: G.wait(1); n += 1
check('it breaks out of leaves', sum(name(7, y, z) == 'air' for y in (S, S + 1) for z in range(-1, 2)) > 2, n)
check('it bites for 7 on easy', abs(G.vit()['health'] - (h0 - 7)) < 0.01, (G.vit(), n))
G.wait(2); r = one('ravager'); G.shot('bite')
G.wait(5); check('it stands still while it bites', math.dist(one('ravager')['pos'][::2], r['pos'][::2]) < 0.6, (r, one('ravager'))); clean()

# ---- the shield: half of the bites stun it, the others throw the player
cmd('item replace entity @s weapon.offhand with minecraft:shield'); cmd('gamemode survival')
cmd('summon minecraft:ravager 0.5 %d 10.5' % S)
thrown = stunned = still = 0; last = None; at = G.pos(); low = 20
for k in range(400):
    r = one('ravager')
    if not r: break
    G.aim(r['pos'][0], r['pos'][1] + 1, r['pos'][2]); G.buttons(RIGHT); G.wait(4)
    p = G.pos(); low = min(low, G.vit()['health'])
    if math.dist(p, at) > 4:
        thrown += 1; G.wait(25); cmd('tp @s %f %d %f' % (r['pos'][0], S, r['pos'][2] - 6)); p = G.pos(); still = 0
    at = p
    still = still + 1 if last and math.dist(r['pos'], last) < 0.02 else 0
    if still == 8: stunned += 1; G.shot('stunned')
    last = r['pos']
    if thrown and stunned: break
check('a shield stuns it', stunned > 0, (thrown, stunned, k)); check('or it throws the player', thrown > 0, (thrown, stunned, k))
G.buttons(0); print('      %d rounds, lowest health %s' % (k, low)); clean()

# ---- experience
cmd('gamemode survival'); x0 = G.vit()
cmd('clear'); cmd('give @s minecraft:netherite_sword[enchantments={"minecraft:sharpness":255}]'); G.tap(DIGITS[0])
cmd('summon minecraft:ravager 0.5 %d 3.5 {NoAI:1b}' % S); G.aim(0.5, S + 1, 3.5); G.wait(12); G.click(LEFT); G.wait(60)
x1 = G.vit(); n = len(G.ents('experience_orb'))
check('20 experience for the player', x1['level'] == 2 and abs(x1['xp'] - 4 / 11) < 0.01, (x0, x1, n))
check('it is dead', one('ravager') is None, G.ents())
check('it quits cleanly', G.quit() == 0)
print('%d checks failed: %s' % (len(bad), bad) if bad else 'all passed'); sys.exit(bool(bad))
