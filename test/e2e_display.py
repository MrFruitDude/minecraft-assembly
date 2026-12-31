"""Block, item and text displays in the real test build, made with /summon as an operator does: seen at the place and in the
colours they must have, moved and grown by /data, gone after /kill, there again after the world was closed and opened.
usage: E2E_BIN=<copy of the test build> e2e_display.py OUTDIR     exit 0 when every check passed. Pictures in OUTDIR"""
import math, os, shutil, sys
for d in (os.path.dirname(os.path.abspath(__file__)), os.path.join(os.getcwd(), 'test')): sys.path.append(d)
from e2e_play import *

OUT = os.path.abspath(sys.argv[1])
bad = []
Y, W, H = 200, 854, 480
EYE = (.5, Y + 1.62, .5)
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)


def start(name): return Game(OUT, os.path.join(OUT, 'world'), '--seed', '42', '--radius', '4', '--creative', name=name, size=(W, H))
def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)
def cmd(line): G.send('chat /' + line)
def summon(kind, x, y, z, tags):                      # with a point: a whole number without one means the middle of the block
    cmd('summon minecraft:%s_display %.3f %.3f %.3f {%s}' % (kind, x, y, z, tags))
def kinds(): return sorted(e['type'] for e in G.ents() if e['type'].endswith('_display'))


def at(x, y, z):
    """The pixel of a place: the player looks south (yaw 0), straight ahead, 70 degrees high"""
    f = H / 2 / math.tan(math.radians(35)); d = z - EYE[2]
    return round(W / 2 - (x - EYE[0]) / d * f), round(H / 2 - (y - EYE[1]) / d * f)


def colour(pic, x, y, z, r=2):
    w, h, px = pic; cx, cy = at(x, y, z)
    s = [px[(j * w + i) * 4:(j * w + i) * 4 + 3] for j in range(cy - r, cy + r + 1) for i in range(cx - r, cx + r + 1)]
    return [sum(c[k] for c in s) / len(s) for k in range(3)]


apart = lambda a, b: max(abs(x - y) for x, y in zip(a, b))
red = lambda c: c[0] > 1.6 * max(c[1], c[2])
green = lambda c: c[1] > 1.25 * max(c[0], c[2])
blue = lambda c: c[2] > 1.6 * c[0]
G = start('display')
try:
    G.ready(); G.send('fly 1'); G.send('tp 0.5 %d 0.5' % (Y + 3)); G.ready()
    for rule in ('send_command_feedback', 'show_advancement_messages'): cmd('gamerule %s false' % rule)      # no text over the picture
    cmd('time set noon'); cmd('fill -8 %d -8 8 %d 8 minecraft:stone' % (Y - 1, Y - 1)); cmd('fill -8 %d -8 8 %d 8 minecraft:air' % (Y, Y + 8))
    cmd('fill -8 %d 8 8 %d 8 minecraft:stone' % (Y, Y + 8))
    G.send('fly 0'); G.send('tp 0.5 %d 0.5' % Y); G.look(0, 0); G.wait(230)            # the first lines of the chat and the toasts are gone
    B, I, T, M = (2.5, Y + 1.5, 5), (.5, Y + 1.5, 5.5), (-2, Y + 1.5, 5.5), (.5, Y + 3.5, 5)     # where each is looked at
    empty = G.shot('empty')
    # a block's corner is its place; an item's middle is; a text stands on it, 0.25 high for a line, here four times as large
    summon('block', 2, Y + 1, 5, 'block_state:{Name:"minecraft:red_concrete"}')
    summon('item', *I, 'item:{id:"minecraft:lime_concrete",count:1},item_display:"none"')
    summon('text', -2, Y + 1, 5.5, 'text:"MMMM",background:-16776961,Rotation:[180f,0f],transformation:{left_rotation:[0f,0f,0f,1f],right_rotation:[0f,0f,0f,1f],translation:[0f,0f,0f],scale:[4f,4f,4f]}')
    G.wait(10); full = G.shot('three')
    check('three displays', kinds() == ['block_display', 'item_display', 'text_display'], kinds())
    c = colour(full, *B); check('the block: red', red(c), c)
    c = colour(full, *I); check('the item: green', green(c), c)
    edge = [colour(full, -2 + s * 1.2, Y + 1.03, 5.5, 0) for s in (-1, 1)]       # between the letters and the rim: the background
    check("the text's background: blue", any(blue(c) for c in edge), edge)
    x0, y0 = at(-1, Y + 2, 5.5); x1, y1 = at(-3, Y + 1, 5.5)
    white = sum(min(full[2][(j * W + i) * 4:(j * W + i) * 4 + 3]) > 150 for j in range(y0, y1) for i in range(x0, x1))
    check('and white letters on it', white > 300, white)
    check('nothing beside them', apart(colour(full, *M), colour(empty, *M)) < 3, colour(full, *M))
    # twice as large, two blocks up, over 20 ticks
    cmd('data merge entity @e[type=minecraft:block_display,limit=1] {start_interpolation:0,interpolation_duration:20,transformation:{left_rotation:[0f,0f,0f,1f],right_rotation:[0f,0f,0f,1f],translation:[-2f,2f,0f],scale:[1f,1f,1f]}}')
    G.wait(30); moved = G.shot('moved')
    c = colour(moved, *M); check('the block has moved', red(c), c)
    c = colour(moved, *B); check('and left its place', apart(c, colour(empty, *B)) < 3, c)
    cmd('data merge entity @e[type=minecraft:item_display,limit=1] {item:{id:"minecraft:red_concrete",count:1}}')
    G.wait(5); c = colour(G.shot('other'), *I); check('another item', red(c), c)
    G.quit(); G = start('again'); G.ready(); G.look(0, 0); G.wait(5)
    again = G.shot('again')
    check('all three after the world was closed', kinds() == ['block_display', 'item_display', 'text_display'], kinds())
    c = colour(again, *M); check('the block where it was moved to', red(c), c)
    cmd('kill @e[type=minecraft:text_display]'); cmd('kill @e[type=minecraft:item_display]'); cmd('kill @e[type=minecraft:block_display]')
    G.wait(5); gone = G.shot('gone')
    check('killed', kinds() == [], kinds())
    for n, p in (('block', M), ('item', I), ('text', T)):
        c = colour(gone, *p); check('no %s to be seen' % n, max(c) - min(c) < 5, c)       # grey stone, darker at the edges after a start
except Dead as e:
    check('the game runs', False, e)
finally:
    G.kill()
print('e2e_display: %d failures' % len(bad))
sys.exit(bool(bad))
