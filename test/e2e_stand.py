"""An armor stand in the real test build, with the right button of a player: on, swapped, off again.
usage: E2E_BIN=<copy of the test build> e2e_stand.py OUTDIR     exit 0 when every check passed
What the stand wears is told by what the hand has left and by taking it back; pictures in OUTDIR."""
import os, shutil, sys
for d in (os.path.dirname(os.path.abspath(__file__)), os.path.join(os.getcwd(), 'test')): sys.path.append(d)
from e2e_play import *

OUT = os.path.abspath(sys.argv[1])
bad = []
Y = 200
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
G = Game(OUT, os.path.join(OUT, 'world'), '--seed', '42', '--radius', '4', '--creative', name='stand', size=(854, 480))


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)


def cmd(line): G.send('chat /' + line)
def has(): return {i.replace('minecraft:', ''): n for i, n, _ in G.inv().values()}
def hold(item, n=1): cmd('clear'); cmd('item replace entity @s weapon.mainhand with minecraft:%s %d' % (item, n)); G.wait(3)
def click(up): G.aim(.5, Y + up, 3); G.wait(1); G.click(RIGHT); G.wait(5)
def stand(tags): cmd('kill @e[type=minecraft:armor_stand]'); G.wait(25); cmd('summon minecraft:armor_stand 0.5 %d 3.0 {%s}' % (Y, tags)); G.wait(5)
def gives(name, up, want): cmd('clear'); G.wait(3); click(up); check(name, has() == want, has())
def takes(name, item, up, left, n=1): hold(item, n); click(up); check(name, has() == left, has())


try:
    G.ready(); G.send('fly 1'); G.send('tp 0.5 %d 0.5' % (Y + 3)); G.ready()
    cmd('time set noon')
    cmd('fill -8 %d -8 8 %d 8 minecraft:stone' % (Y - 1, Y - 1)); cmd('fill -8 %d -8 8 %d 8 minecraft:air' % (Y, Y + 8))
    G.send('fly 0'); G.send('tp 0.5 %d 0.5' % Y); cmd('gamemode survival'); G.wait(20)
    stand('ShowArms:1b,Rotation:[180f,0f]')
    check('it stands there', len(G.ents('armor_stand')) == 1, G.ents('armor_stand'))
    takes('a helmet goes on', 'diamond_helmet', 1.2, {})
    takes('another one swaps with it', 'iron_helmet', 1.2, {'diamond_helmet': 1})
    takes('boots', 'golden_boots', 1.2, {})
    takes('a sword into its hand', 'diamond_sword', 1.2, {})
    takes('one of a stack does not swap', 'stick', 1.2, {'stick': 5}, 5)
    G.shot('dressed')
    gives('the head gives the helmet', 1.8, {'iron_helmet': 1})
    gives('the feet give the boots', .3, {'golden_boots': 1})
    gives('elsewhere it gives the sword', 1.2, {'diamond_sword': 1})
    gives('then it has nothing', 1.2, {})
    G.shot('bare')
    stand('Rotation:[180f,0f]')
    takes('no arms, no sword', 'diamond_sword', 1.2, {'diamond_sword': 1})
    stand('DisabledSlots:16,Rotation:[180f,0f]')
    takes('a locked head', 'diamond_helmet', 1.2, {'diamond_helmet': 1})
    cmd('gamemode creative'); stand('Rotation:[180f,0f]')
    takes('a creative player keeps the helmet', 'diamond_helmet', 1.2, {'diamond_helmet': 1})
    gives('and the stand has one too', 1.8, {'diamond_helmet': 1})

    # Pick up the stand itself in survival. Check the full name component, including its colour.
    stand('CustomName:{text:"Ruby",color:"red"}')
    cmd('gamemode survival'); cmd('clear'); cmd('kill @e[type=minecraft:item]')
    G.aim(.5, Y + 1.2, 3); G.wait(3)
    G.click(); G.click()
    G.send('tp 0.5 %d 3' % Y); G.wait(30)
    check('the broken stand is picked up', G.count('armor_stand') == 1 and not G.ents('armor_stand'), has())
    for x, colour in [(5, 'red'), (6, 'blue')]:
        cmd('execute if items entity @s container.* armor_stand[custom_name={text:"Ruby",color:"%s"}] run setblock %d %d 1 minecraft:gold_block' % (colour, x, Y))
    G.wait(2)
    blocks = Blocks()
    seen = [blocks.name(G.state(x, Y, 1)) for x in (5, 6)]
    check('the drop keeps its red name', seen == ['gold_block', 'air'], seen)
    check('closes cleanly', G.quit() == 0)
except Dead as e:
    check('the game runs', False, e)
finally:
    G.kill()
print('e2e_stand: %d failures' % len(bad))
sys.exit(bool(bad))
