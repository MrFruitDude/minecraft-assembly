"""The edit screen of a command block minecart in the real test build, with the mouse and the keys (command_minecarts.rs,
command_blocks.rs: the block's screen without its modes, the last output 15 lower). The cart's running is in e2e_mount.py command.
usage: e2e_cartcmd.py OUTDIR     exit 0 when every check passed (the world is deleted then)"""
import os, shutil, sys, traceback
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *

OUT = os.path.abspath(sys.argv[1]); bad, B = [], Blocks()
CMD, KEY_A, RETURN = 2, 0, 36
M, H, Y = 240, 270, 150                             # the middle and the height in GUI pixels at 960 x 540, scale 2; the floor
DONE, CANCEL, LOW = -154, 4, H // 4 + 132


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)
def button(dx, y):
    G.send('mouse %d %d' % ((M + dx + 10) * 2, (y + 10) * 2)); G.wait(1)
    G.send('mdown 0 0'); G.wait(1); G.send('mup 0 0'); G.wait(1)
def typed(text): G.send('type %s' % text); G.wait(1)
def cmd(line): G.send('chat /' + line); G.wait(2)
def click():
    """right click on the cart -> the screen that is open then"""
    G.send('tp 4.5 %d 1.5' % (Y + 1)); G.wait(2); G.aim(4.5, Y + 1.35, 4.5); G.wait(1); G.click(RIGHT); G.wait(3)
    return G.screen()
def has(nbt):
    """is there a cart with that data? a command answers with a block"""
    cmd('setblock 14 %d 14 minecraft:air' % (Y + 1))
    cmd('execute if entity @e[type=minecraft:command_block_minecart,nbt={%s}] run setblock 14 %d 14 minecraft:stone' % (nbt, Y + 1)); G.wait(2)
    return B.name(G.state(14, Y + 1, 14)).endswith('stone')
def closed(name): check(name, G.screen() == 0, G.screen())


def run():
    cmd('summon minecraft:command_block_minecart 4.5 %d 4.5 {Command:"say old"}' % (Y + 1)); G.wait(10)
    s = click(); check('an operator opens it', s != 0, s); G.shot('cart')
    G.tap(KEY_A, CMD); typed('execute at @s run setblock ~ ~3 ~ minecraft:gold_block'); G.tap(ESC) if G.screen() == s else None
    if G.screen() == 0: click(); G.tap(KEY_A, CMD); typed('execute at @s run setblock ~ ~3 ~ minecraft:gold_block')
    G.shot('typed'); button(DONE, LOW); G.wait(2); closed('Done closes')
    check('the cart has the command', has('Command:"execute at @s run setblock ~ ~3 ~ minecraft:gold_block",TrackOutput:1b'))
    # where a block has its modes there is nothing: a click there changes nothing and the screen stays
    check('it opens again', click() == s, G.screen()); button(-154, 165); button(-50, 165); button(54, 165)
    check('no modes', G.screen() == s, G.screen()); button(130, 150); G.shot('untracked'); G.tap(RETURN); G.wait(2); closed('Enter is Done')
    check('its output is not kept', has('TrackOutput:0b'))
    click(); G.tap(KEY_A, CMD); typed('say no'); button(CANCEL, LOW); G.wait(1); closed('Cancel closes')
    check('and changes nothing', not has('Command:"say no"'))
    # its last output, on an activator rail; then the screen shows it
    click(); button(130, 150); G.tap(RETURN); G.wait(2)
    cmd('setblock 4 %d 4 minecraft:redstone_block' % Y); cmd('setblock 4 %d 4 minecraft:activator_rail[shape=north_south]' % (Y + 1)); G.wait(12)
    check('the rail runs it', B.name(G.state(4, Y + 4, 4)).endswith('gold_block'), B.name(G.state(4, Y + 4, 4)))
    cmd('setblock 4 %d 4 minecraft:stone' % Y); G.wait(3); check('it opens on the rail', click() == s, G.screen()); G.shot('output')
    cmd('kill @e[type=minecraft:command_block_minecart]'); G.wait(4); closed('it closes when the cart is gone')
    cmd('summon minecraft:command_block_minecart 4.5 %.4f 4.5' % (Y + 1.0625)); G.wait(5); cmd('gamemode survival')
    check('nobody else opens it', click() == 0, G.screen()); cmd('gamemode creative')
    check('it still opens a block', open_block() == s, G.screen()); G.shot('block'); G.tap(ESC); G.wait(1)
def open_block():
    cmd('setblock 9 %d 4 minecraft:command_block' % (Y + 1)); G.send('tp 9.5 %d 1.5' % (Y + 1)); G.wait(2); G.aim(9.5, Y + 1.5, 4.0); G.wait(1); G.click(RIGHT); G.wait(2)
    return G.screen()


shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
G = Game(OUT, os.path.join(OUT, 'world'), '--seed', '42', '--creative', name='cart')
try:
    G.ready(); G.send('spawning 0'); G.send('tp 8.5 %d 8.5' % (Y + 12)); G.ready()
    cmd('gamerule advance_time false'); cmd('time set noon')
    cmd('fill 0 %d 0 16 %d 16 minecraft:air' % (Y + 1, Y + 6)); cmd('fill 0 %d 0 16 %d 16 minecraft:stone' % (Y, Y)); run()
except Exception: traceback.print_exc(); bad.append('exception')
finally:
    try: check('saved and closed', G.quit() == 0)
    except Exception: traceback.print_exc(); bad.append('quit')
print('all passed' if not bad else '%d failed' % len(bad))
if not bad: shutil.rmtree(os.path.join(OUT, 'world'), ignore_errors=True)
sys.exit(1 if bad else 0)
