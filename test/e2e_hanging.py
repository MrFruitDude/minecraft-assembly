"""Item frames and paintings in the real test build, with the buttons of a player: hung up, filled, turned, read by a
comparator, taken off, blown up, shot at, saved and loaded.
usage: E2E_BIN=<copy of the test build> e2e_hanging.py OUTDIR     exit 0 when every check passed. Pictures in OUTDIR."""
import os, shutil, sys
for d in (os.path.dirname(os.path.abspath(__file__)), os.path.join(os.getcwd(), 'test')): sys.path.append(d)
from e2e_play import *

OUT = os.path.abspath(sys.argv[1])
bad = []
Y, MIDDLE = 200, 4
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
B = Blocks()
start = lambda name: Game(OUT, os.path.join(OUT, 'world'), '--seed', '42', '--radius', '4', '--creative', name=name, size=(854, 480))
G = start('one')


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)


def cmd(line): G.send('chat /' + line)
def has(): return {i.replace('minecraft:', ''): n for i, n, _ in G.inv().values()}
def hold(item, n=1): cmd('clear'); cmd('item replace entity @s weapon.mainhand with minecraft:%s %d' % (item, n)); G.wait(3)
def click(button, x=.5, up=1.5, z=3.95): G.aim(x, Y + up, z); G.wait(1); G.click(button); G.wait(5)
def kinds(): return sorted(e['type'] for e in G.ents() if e['type'] != 'item' and abs(e['pos'][0]) < 9 and abs(e['pos'][1] - Y) < 9)
def lying(): return [e['type'] for e in G.ents('item') if abs(e['pos'][0]) < 9 and abs(e['pos'][1] - Y) < 9 and abs(e['pos'][2]) < 9]
def clean(): cmd('kill @e[type=!player]'); cmd('clear'); G.wait(4)
def power(): G.wait(6); return int(B.props(G.state(0, Y + 1, 6)).get('power', -1))
def wall(block): cmd('fill -4 %d 4 4 %d 4 minecraft:%s' % (Y, Y + 5, block)); G.wait(2)


try:
    G.ready(); G.send('fly 1'); G.send('tp 0.5 %d 0.5' % (Y + 3)); G.ready()
    cmd('time set noon'); cmd('gamerule spawn_mobs false')
    cmd('fill -8 %d -8 8 %d 8 minecraft:air' % (Y, Y + 8)); cmd('fill -8 %d -8 8 %d 8 minecraft:stone' % (Y - 1, Y - 1)); wall('stone')
    G.send('fly 0'); G.send('tp 0.5 %d 1.5' % Y); cmd('gamemode survival'); clean(); G.wait(15)

    # a comparator behind the wall, a wire behind that
    cmd('fill 0 %d 5 0 %d 6 minecraft:stone' % (Y, Y))
    cmd('setblock 0 %d 5 minecraft:comparator[facing=north]' % (Y + 1)); cmd('setblock 0 %d 6 minecraft:redstone_wire' % (Y + 1))
    hold('item_frame', 2); click(RIGHT)
    check('a frame hangs', kinds() == ['item_frame'], kinds()); check('one is used up', has() == {'item_frame': 1}, has())
    click(RIGHT)                                                    # the frame takes the second frame as its item
    check('it holds the other one', kinds() == ['item_frame'] and has() == {}, (kinds(), has())); check('comparator 1', power() == 1, power())
    for _ in range(3): click(RIGHT)
    check('comparator 4 after three turns', power() == 4, power()); G.shot('frame')
    click(MIDDLE); G.wait(2); check('pick block needs one in the inventory', has() == {}, has())
    click(LEFT); check('the first blow takes the item', kinds() == ['item_frame'], kinds()); check('comparator 0', power() == 0, power())
    click(LEFT); check('the second the frame', kinds() == [], kinds())
    G.send('tp 0.5 %d 3.4' % Y); G.wait(30); check('both can be picked up', has() == {'item_frame': 2}, has()); G.send('tp 0.5 %d 1.5' % Y)

    # the wall goes
    clean(); hold('glow_item_frame'); click(RIGHT); wall('air'); G.wait(105)
    got = (kinds(), lying(), has())                                 # the drop flies at random: it may reach the player
    check('off with the wall, one drop', got in (([], ['item'], {}), ([], [], {'glow_item_frame': 1})), got)
    if got[2]: print('note: the drop was picked up')
    wall('stone')

    # paintings: 9 by 6 of wall give a big one
    clean(); hold('painting', 2); click(RIGHT, up=2.5)
    check('a painting', kinds() == ['painting'] and has() == {'painting': 1}, (kinds(), has())); G.shot('painting')
    click(RIGHT, up=2.5); check('none on top of it', kinds() == ['painting'] and has() == {'painting': 1}, (kinds(), has()))
    click(LEFT, up=2.5); check('one blow', kinds() == [] and lying() == ['item'], (kinds(), lying()))
    clean(); cmd('give @s minecraft:painting[painting/variant="minecraft:match"]'); G.wait(3); click(RIGHT)
    click(LEFT, x=-.5, up=2.5); check('a match is two by two', kinds() == [], kinds())

    # an arrow, a blast
    clean(); hold('item_frame'); click(RIGHT)
    cmd('summon minecraft:arrow 0.5 %.2f 2.0 {Motion:[0.0,0.0,1.5]}' % (Y + 1.5)); G.wait(15)
    check('an arrow shoots it down', 'item_frame' not in kinds() and ('item' in lying() or has() == {'item_frame': 1}), (kinds(), lying(), has()))
    clean(); hold('item_frame'); click(RIGHT); hold('apple'); click(RIGHT)
    cmd('gamemode creative'); cmd('summon minecraft:tnt 0.5 %d 2.5 {fuse:1}' % (Y + 1)); G.wait(8); cmd('gamemode survival')
    check('a blast too', 'item_frame' not in kinds(), kinds())
    cmd('fill -8 %d -8 8 %d 8 minecraft:stone' % (Y - 1, Y - 1)); wall('stone'); clean(); G.send('tp 0.5 %d 1.5' % Y); G.wait(5)

    # in creative the middle button takes what it holds, and a blow drops nothing
    cmd('gamemode creative'); hold('item_frame'); click(RIGHT); hold('diamond_sword'); click(RIGHT); cmd('clear'); G.wait(2); click(MIDDLE)
    check('pick block', has() == {'diamond_sword': 1}, has())
    click(LEFT); click(LEFT); check('nothing falls', kinds() == [] and lying() == [], (kinds(), lying()))

    # what other rules might take first
    cmd('gamemode survival'); G.send('tp 0.5 %d 1.5' % Y)
    for name, item in (('a name tag', 'name_tag[custom_name="Bo"]'), ('a lead', 'lead'), ('a spawn egg', 'pig_spawn_egg'), ('shears', 'shears')):
        clean(); hold('item_frame'); click(RIGHT); hold(item); click(RIGHT)
        check(name + ' goes in', kinds() == ['item_frame'] and has() == {} and power() == 1, (kinds(), has(), power()))
    clean(); cmd('summon minecraft:item_frame 0.5 %d.5 3.5 {Facing:2b,Item:{id:"minecraft:apple"}}' % (Y + 1)); G.wait(2)
    check('one by command', power() == 1, power())
    cmd('tp @e[type=item_frame] 2.5 %d 3.5' % (Y + 1)); G.wait(2); hold('stick'); click(RIGHT, x=2.5)
    check('one that was teleported is clicked there', has() == {'stick': 1} and kinds() == ['item_frame'], (has(), kinds()))
    cmd('kill @e[type=item_frame]'); G.wait(3); check('/kill drops nothing', kinds() == [] and lying() == [], (kinds(), lying()))

    # the name of a named item, in white, only for who looks at the frame and only with the HUD
    def plate(name):
        w, h, px = G.shot('plate_' + name); n = 0
        for y in range(h // 5, h * 9 // 20):
            for x in range(w // 3, w * 2 // 3): p = px[(y * w + x) * 4:(y * w + x) * 4 + 3]; n += min(p) > 200 and max(p) - min(p) < 12
        return n
    clean(); cmd('gamemode creative'); held = 'Item:{id:"minecraft:apple",count:1,components:{"minecraft:custom_name":%s}}'
    cmd('summon minecraft:item_frame 0 %d 3 {Facing:2b,%s}' % (Y + 1, held % '{text:"Golden Fang",color:"gold"}'))
    cmd('summon minecraft:glow_item_frame 2 %d 3 {Facing:2b,%s}' % (Y + 1, held % '"Glow"'))
    cmd('summon minecraft:item_frame -2 %d 3 {Facing:2b,CustomName:"Not this",CustomNameVisible:1b,Item:{id:"minecraft:apple",count:1}}' % (Y + 1))
    cmd('summon minecraft:item_frame 0 %d 3 {Facing:2b,Invisible:1b,%s}' % (Y + 3, held % '"Ghost"')); G.wait(2)
    look = lambda x, up: (G.aim(x, Y + up, 3.95), G.wait(3))
    look(.5, 1.5); n = plate('named'); check('the name of a named item', n > 150, n)
    G.tap(122); n = plate('no_hud'); check('not without the HUD', n == 0, n); G.tap(122)
    look(.5, 2.5); n = plate('beside'); check('not from beside it', n == 0, n)
    look(-1.5, 1.5); n = plate('plain'); check('none without a named item', n == 0, n)
    look(2.5, 1.5); n = plate('glow'); check('in a glow frame too', n > 40, n)
    look(.5, 3.5); n = plate('ghost'); check('in an invisible one too', n > 40, n)
    look(.5, 1.5); click(LEFT); n = plate('taken'); check('gone with the item', n == 0, n); cmd('gamemode survival'); G.wait(2)

    # over a save: a turned apple, a sword, a painting
    cmd('gamemode creative'); clean()
    def fill(item, x, up): hold('item_frame'); click(RIGHT, x=x, up=up); hold(item); click(RIGHT, x=x, up=up)
    fill('apple', .5, 1.5); click(RIGHT); fill('diamond_sword', -1.5, .5)
    hold('painting[painting/variant="minecraft:match"]'); click(RIGHT, x=2.5, up=3.5)
    before = kinds(); G.shot('before'); check('three hang', before == ['item_frame', 'item_frame', 'painting'], before); check('comparator 2', power() == 2, power())
    check('saved', G.quit() == 0)
    G = start('two'); G.ready(); G.wait(10)
    check('all are back', kinds() == before, kinds()); G.wait(105); check('and stay', kinds() == before, kinds()); G.shot('after')
    cmd('clear'); G.wait(2); click(MIDDLE); check('with the apple', has() == {'apple': 1}, has())
    click(RIGHT); click(RIGHT); check('turned on to 4', power() == 4, power())
    click(LEFT, x=-1.5, up=.5); check('the sword is out', kinds() == before, kinds())
    check('saved again', G.quit() == 0)
    G = start('three'); G.ready(); G.wait(10)
    check('the same three', kinds() == before, kinds())
    cmd('setblock 0 %d 6 minecraft:air' % (Y + 1)); cmd('setblock 0 %d 6 minecraft:redstone_wire' % (Y + 1)); check('still turned', power() == 4, power())
    cmd('clear'); G.wait(2); click(MIDDLE, x=-1.5, up=.5); check('the sword did not come back', has() == {'item_frame': 1}, has())
except Dead as e:
    check('the game runs', False, e)
finally:
    G.kill()
print('e2e_hanging: %d failures' % len(bad))
sys.exit(bool(bad))
