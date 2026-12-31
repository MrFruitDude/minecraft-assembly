"""What bosses and golems do is heard by sculk sensors, and the dragon's death by a catalyst: in the running game.
usage: E2E_BIN=<copy of the test build> e2e_bosshear.py OUTDIR     exit 0 when every check passed. A few seconds"""
import os, shutil, sys
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *

OUT = os.path.abspath(sys.argv[1]); bad = []
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
B = Blocks(); Y = 150                               # high up: cold enough for a snow golem, and nobody else near


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)


g = Game(OUT, os.path.join(OUT, 'world'), '--seed', '42', '--creative', '--radius', '6', size=(160, 90), name='hear')
g.ready(); g.send('fly 1'); g.send('spawning 0')
def cmd(c): g.send('chat /' + c)


def heard(x, z):
    """The frequency the sensor there heard last, found by asking for each; and forgets it"""
    for f in range(16):
        cmd('execute if data block %d %d %d {last_vibration_frequency:%d} run setblock %d %d 0 minecraft:stone' % (x, Y, z, f, f, Y - 9))
    g.wait(2)
    r = [f for f in range(16) if B.name(g.state(f, Y - 9, 0)) == 'stone']
    cmd('fill 0 %d 0 15 %d 0 minecraft:air' % (Y - 9, Y - 9)); g.wait(1)
    return r if r != [0] else []                    # a new one has none, or 0


def stage(*more):
    """An empty platform with a new sensor in the middle and what the check needs; quiet when it returns"""
    cmd('kill @e[type=!minecraft:player]'); cmd('fill -6 %d -6 6 %d 6 minecraft:air' % (Y, Y + 12))
    cmd('fill -6 %d -6 6 %d 6 minecraft:stone' % (Y - 1, Y - 1))
    for c in more: cmd(c)
    g.wait(60); cmd('setblock 0 %d 0 minecraft:air' % Y); g.wait(2); cmd('setblock 0 %d 0 minecraft:sculk_sensor' % Y); g.wait(3)


cmd('gamerule spawn_mobs false'); cmd('gamerule mob_griefing false'); cmd('tp @s 0.5 %d 12.5' % (Y + 3)); g.wait(30); g.ready()
stage(); before = heard(0, 0); check('silence first', not before, before)

stage('summon minecraft:snow_golem 3.5 %d 0.5 {NoAI:1b}' % Y); before = heard(0, 0)
cmd('gamerule mob_griefing true'); g.wait(25); h = heard(0, 0)
check('a snow golem lays snow: 13', not before and h == [13] and B.name(g.state(3, Y, 0)) == 'snow', (before, h, B.name(g.state(3, Y, 0))))
cmd('gamerule mob_griefing false')

cmd('clear @s'); cmd('give @s minecraft:shears'); g.send('slot 0'); cmd('tp @s 3.5 %d 3.5' % Y); g.wait(5)
stage('summon minecraft:snow_golem 3.5 %d 0.5 {NoAI:1b}' % Y); g.aim(3.5, Y + 1.4, 0.5); g.wait(3); before = heard(0, 0)
g.click(RIGHT); g.wait(12); h = heard(0, 0)
check('it is shorn: 6', not before and h == [6], (before, h))

cmd('clear @s'); cmd('give @s minecraft:end_crystal')
stage('setblock 3 %d 1 minecraft:obsidian' % Y); g.aim(3.5, Y + 1, 1.5); g.wait(3); before = heard(0, 0)
g.click(RIGHT); g.wait(12); h = heard(0, 0)
check('a crystal is put on obsidian: 14', not before and h == [14] and g.ents('end_crystal'), (before, h, g.ents('end_crystal')))

cmd('tp @s 0.5 %d 40.5' % (Y + 3)); g.wait(3)
stage('summon minecraft:ender_dragon 0.5 %d 5.5 {NoAI:1b}' % (Y + 2), 'setblock 0 %d 4 minecraft:sculk_catalyst' % Y)
before = heard(0, 0); cmd('kill @e[type=minecraft:ender_dragon]'); g.wait(3)
bloom = B.props(g.state(0, Y, 4)).get('bloom'); g.wait(12); h = heard(0, 0)
check('the dragon dies: 15', not before and h == [15], (before, h))
check('and the catalyst blooms', bloom == 'true', bloom)
g.quit()
if not bad: shutil.rmtree(os.path.join(OUT, 'world'), ignore_errors=True)
print('%d failed' % len(bad)); sys.exit(bool(bad))
