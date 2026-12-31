"""Soul Speed, its boots' wear and Swift Sneak in the real test build: how far one walks in a tick on soul sand, soul soil and stone.
usage: E2E_BIN=<copy of the test build> e2e_soul.py OUTDIR     exit 0 when every check passed"""
import os, shutil, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *

OUT = os.path.abspath(sys.argv[1])
bad = []
Y = 200
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
G = Game(OUT, os.path.join(OUT, 'world'), '--seed', '42', '--radius', '3', '--creative', name='soul', size=(640, 360))


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)
def cmd(line): G.send('chat /' + line)
def wear(slot, item='air'): cmd('item replace entity @s armor.%s with minecraft:%s' % (slot, item)); G.wait(2)


def walk(x, held=FWD, ticks=30):
    """Blocks a tick once the speed is even. living_air.rs: a tick adds 0.98 of the speed, 0.6 * 0.91 of the last way stays"""
    G.input(0); G.send('tp %s %d 1.5' % (x, Y + 1)); G.ready(); G.look(0, 0); G.wait(3); G.input(held); G.wait(ticks)
    a = G.pos()[2]; G.wait(1); b = G.pos()[2]; G.input(0)
    return b - a


def way(speed, factor=1.0): return .98 * speed / (1 - .6 * .91 * factor)


def even(name, got, want): check('%s: %.4f blocks a tick' % (name, want), abs(got - want) < .004, got)


try:
    G.ready(); G.send('spawning 0'); G.send('fly 1'); G.send('tp 5.5 %d -3.5' % (Y + 20)); G.ready()
    for c in ('gamerule send_command_feedback false', 'time set noon', 'fill -1 %d -1 12 %d 30 minecraft:stone' % (Y, Y), 'fill 0 %d 0 2 %d 30 minecraft:soul_sand' % (Y, Y),
              'fill 4 %d 0 6 %d 30 minecraft:soul_soil' % (Y, Y), 'gamemode survival'): cmd(c)
    G.send('fly 0'); G.send('tp 1.5 %d 1.5' % (Y + 1)); G.ready(); G.wait(3)
    even('soul sand', walk(1.5), way(.1, .4)); even('soul soil', walk(5.5), way(.1)); even('sneaking on stone', walk(9.5, FWD | SNEAK), way(.03))
    for level in (1, 3):
        wear('feet', 'diamond_boots[enchantments={"minecraft:soul_speed":%d}]' % level); fast = .1 + .0405 + .0105 * (level - 1)
        even('Soul Speed %d, soul sand' % level, walk(1.5), way(fast)); even('Soul Speed %d, soul soil' % level, walk(5.5), way(fast))
        even('Soul Speed %d, stone' % level, walk(9.5), way(.1))
    # souls behind one who walks there
    G.input(0); G.look(180, 40); G.send('tp 1.5 %d 26' % (Y + 1)); G.ready(); G.wait(2); G.input(BACK); G.send('tp 1.5 %d 3' % (Y + 1)); G.ready(); G.wait(40); G.shot('souls'); G.input(0)
    # the boots wear by chance, 4 in 100 blocks: what 200 blocks did is told, not checked
    for _ in range(4): walk(1.5, ticks=75)
    print('      boots after the walks:', [v for v in G.inv().values() if 'boots' in v[0]])
    wear('feet'); even('without the boots again', walk(1.5), way(.1, .4))
    for level in (1, 3):
        wear('legs', 'diamond_leggings[enchantments={"minecraft:swift_sneak":%d}]' % level)
        even('Swift Sneak %d' % level, walk(9.5, FWD | SNEAK), way(.1 * (.3 + .15 * level)))
    wear('legs'); even('without the leggings again', walk(9.5, FWD | SNEAK), way(.03))
except Dead as e:
    check('the game runs', False, e)
finally:
    G.kill()
print('e2e_soul: %d failures' % len(bad))
sys.exit(bool(bad))
