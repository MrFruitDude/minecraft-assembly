"""Lightning and the advancements that ask for it, in the real test build: who was near a bolt, whom it struck, and tridents with
Channeling. The rules are those of Horizon's game/entities/lightning.rs and game/items/trident.rs.
usage: E2E_BIN=<copy of the test build> e2e_lightning.py OUTDIR     exit 0 when every check passed."""
import glob, json, os, shutil, sys
for d in (os.path.dirname(os.path.abspath(__file__)), os.path.join(os.getcwd(), 'test')): sys.path.append(d)
from e2e_play import *

OUT = os.path.abspath(sys.argv[1]); WORLD = os.path.join(OUT, 'world')
Y = 200
FAR, STRUCK = 'adventure/lightning_rod_with_villager_no_fire', 'adventure/very_very_frightening'
bad = []
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
B = Blocks()
G = Game(OUT, WORLD, '--seed', '42', '--radius', '4', '--creative', '--no-audio', name='one', size=(854, 480))


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)


def cmd(line): G.send('chat /' + line)
def done(name):
    G.send('save'); G.screen()
    f = glob.glob(os.path.join(WORLD, 'players', 'advancements', '*.json'))
    return bool(f) and json.load(open(f[0])).get('minecraft:' + name, {}).get('done', False)
def clean():
    cmd('kill @e[type=!player]'); cmd('fill -20 %d -20 20 %d 20 minecraft:air' % (Y, Y + 3)); cmd('clear'); G.wait(4)
def villager(x, z, more=''): cmd('summon minecraft:villager %s %d %s {NoAI:1b,Silent:1b%s}' % (x, Y, z, more)); G.wait(2)
def bolt(x, y, z):                      # its last flash is over after 3 * (2 + 10) ticks at the latest
    cmd('summon minecraft:lightning_bolt %s %d %s' % (x, y, z)); G.wait(45)
    check('the bolt is over', not G.ents('lightning_bolt'), G.ents('lightning_bolt'))
def throw(item, x, y, z):               # -> the bolts it brought. The storm's own strike the middle of a block's top, these do not
    cmd('item replace entity @s weapon.mainhand with minecraft:' + item); G.wait(3)
    G.aim(x, y, z); G.buttons(RIGHT); G.wait(14); G.buttons(0)
    seen = set()
    for _ in range(12):
        G.wait(1); seen |= {tuple(e['pos']) for e in G.ents('lightning_bolt')}
    G.wait(40)
    storm = {p for p in seen if (p[0] % 1, p[1] % 1, p[2] % 1) == (.5, 0, .5)}
    if storm: print('note: the storm struck by itself at', sorted(storm))
    return sorted(seen - storm)
def none(name, *how): t = throw(*how); check(name, not t, t)
def one(name, *where):
    global at
    at = throw(CH, *where); check(name, len(at) == 1, at)
CH = 'trident[enchantments={"minecraft:channeling":1}]'

try:
    G.ready(); G.send('fly 1'); G.send('tp 0.5 %d 0.5' % (Y + 3)); G.ready()
    cmd('time set noon'); cmd('gamerule spawn_mobs false'); cmd('gamerule natural_health_regeneration true')
    for x in (-20, 0): cmd('fill %d %d -20 %d %d 20 minecraft:stone' % (x, Y - 1, x + 20, Y - 1))
    G.send('fly 0'); G.send('tp 0.5 %d 0.5' % Y); clean()

    print('-- bystanders')
    cmd('difficulty normal'); villager(8.5, 12.5); bolt(8.5, Y, .5)
    check('a bolt that sets fire does not count', not done(FAR))
    clean(); cmd('difficulty peaceful')
    cmd('setblock 8 %d 0 minecraft:lightning_rod' % Y)      # nothing burns on top of a rod
    villager(8.5, 16.0); bolt(8.5, Y + 1, .5); check('15.5 away is too far', not done(FAR))
    cmd('kill @e[type=villager]'); villager(9.5, 1.5, ',Health:20f'); bolt(8.5, Y + 1, .5)
    check('nor one that was struck', not done(FAR)); check('and it was no trident', not done(STRUCK))
    cmd('kill @e[type=villager]'); G.wait(25); villager(8.5, 15.5); bolt(8.5, Y + 1, .5); check('15 away is near', done(FAR))

    print('-- Channeling')
    clean(); cmd('gamemode survival'); villager(.4, 5.4)
    none('no storm, no bolt', CH, .5, Y + 1, 5.4)
    cmd('weather thunder 1000000'); G.wait(130)
    clean(); villager(.4, 5.4); none('nor from a plain trident', 'trident', .5, Y + 1, 5.4)
    clean(); villager(.4, 5.4); cmd('fill -2 %d 4 2 %d 7 minecraft:stone' % (Y + 3, Y + 3)); G.wait(10)
    none('nor under a roof', CH, .5, Y + 1, 5.4); check('nobody was frightened', not done(STRUCK))
    clean(); cmd('fill 0 %d 6 0 %d 6 minecraft:stone' % (Y, Y + 1)); none('nor from stone', CH, .5, Y + 1.5, 6)
    clean(); cmd('setblock 0 %d 5 minecraft:stone' % Y); cmd('setblock 0 %d 5 minecraft:lightning_rod' % (Y + 1)); G.wait(10)
    one('from a rod', .5, Y + 1.5, 5.5); check('it struck nobody', not done(STRUCK))
    clean(); cmd('difficulty normal'); villager(.4, 5.4)    # it is a witch afterwards, but was none before
    one('and from someone hit', .5, Y + 1, 5.4); check('where that one stood', at and max(abs(a - b) for a, b in zip(at[0], (.4, Y, 5.4))) < .01, at); check('a villager was struck', done(STRUCK))
    check('it is a witch', [e['type'] for e in G.ents('witch')] == ['witch'], G.ents('witch'))
finally:
    G.quit()
print('e2e_lightning: %d failures' % len(bad))
sys.exit(1 if bad else 0)
