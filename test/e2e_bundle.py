"""Bundles in the real test build with a player's mouse and keys, and the select sounds of the stonecutter and the loom.
usage: E2E_BIN=<copy of the test build> e2e_bundle.py OUTDIR [once]     once: a single game start. exit 0 when every check passed.
The rules one by one are in test/bundle_model.py; here is whether the game asks for them at the right moments."""
import glob, gzip, os, re, shutil, sys
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import nbtfile

OUT = os.path.abspath(sys.argv[1]); WORLD = os.path.join(OUT, 'world'); Y, bad = 200, []
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
start = lambda name: Game(OUT, WORLD, '--seed', '23', '--radius', '4', '--creative', name=name, size=(854, 480))
G = start('one')


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)
def cmd(line): G.send('chat /' + line)
def near(): return [e for e in G.ents('item') if abs(e['pos'][1] - Y) < 6 and abs(e['pos'][0]) < 10 and abs(e['pos'][2]) < 10]
def lying(): return len(near())
def slots(): return {k: v[:2] for k, v in G.menu()['slots'].items()}
def carried():
    c = G.menu()['carried']; return c[1] if c[0] else 0
def heard(name): return re.search(r'heard minecraft:' + re.escape(name) + ' ', ''.join(open(p, errors='replace').read() for p in glob.glob(os.path.join(OUT, '*.log')))) is not None
def until_heard(name, *acts):
    """The test build names only the last sound of a tick, so another one (a toast, a bee) can hide ours: do it again then."""
    for k in range(12):
        if heard(name): return
        acts[k % len(acts)](); G.wait(7)
def pixel(px, w, x, y): i = (y * w + x) * 4; return tuple(px[i:i + 3])


try:
    G.ready(); G.send('sounds'); G.send('fly 1'); G.send('tp 0.5 %d 0.5' % (Y + 3)); G.ready()
    cmd('gamerule spawn_mobs false'); cmd('fill -8 %d -8 8 %d 8 minecraft:air' % (Y, Y + 8))
    cmd('fill -8 %d -8 8 %d 8 minecraft:stone' % (Y - 1, Y - 1)); G.wait(2)
    G.send('fly 0'); G.send('tp 0.5 %d 0.5' % Y); cmd('gamemode survival'); cmd('clear'); G.wait(10)
    for i in ('bundle', 'stone 16', 'dirt 16', 'ender_pearl 4', 'iron_sword'): cmd('give @s minecraft:' + i)
    G.wait(3); G.look(0, 0)
    check('five things in the hotbar', len(G.inv()) == 5, G.inv())

    # in the inventory: menu slots 36..44 are the hotbar
    G.tap(KEY_E); G.wait(2); I = 'inventory'
    G.press(I, 36); check('the bundle is in the hand', carried() == 1 and 36 not in slots(), G.menu())
    G.press(I, 37); check('a click on the stone puts it in', 37 not in slots() and carried() == 1, G.menu())
    G.press(I, 9, 1); check('a right click on a free slot lays it out again', slots().get(9) == ('stone', 16), slots())
    G.press(I, 9); G.press(I, 37); check('and back, and the bundle down', slots().get(37) == ('bundle', 1) and not carried() and 9 not in slots(), G.menu())
    for s in (38, 39): G.press(I, s); G.press(I, 37)
    check('dirt and pearls into the bundle that lies there', slots() == {37: ('bundle', 1), 40: ('iron_sword', 1)} and not carried(), G.menu())
    G.press(I, 40); G.press(I, 37); check('no room for a sword', carried() == 1 and slots().get(37) == ('bundle', 1), G.menu())
    G.press(I, 40); G.point(I, 0); w, h, px = G.shot('bar')
    x, y = G.slot_at(I, 37); s = G.gui_scale(); bar = [pixel(px, w, x + (k - 8 + 2) * s, y + (13 - 8) * s) for k in range(13)]
    blue = [abs(p[0] - 0x70) < 12 and abs(p[1] - 0x87) < 12 and p[2] > 240 for p in bar]
    check('its bar is 10 of 13 wide (three quarters)', blue == [True] * 10 + [False] * 3, bar)
    G.press(I, 37, 1); check('a right click takes the last one out first', carried() == 4 and slots().get(37) == ('bundle', 1), G.menu())
    G.press(I, 37); check('and it goes back', not carried(), G.menu())
    def out_and_in(): G.press(I, 37, 1); G.press(I, 37)
    def too_big(): G.press(I, 40); G.press(I, 37); G.press(I, 40)
    until_heard('item.bundle.remove_one', out_and_in); until_heard('item.bundle.insert', out_and_in); until_heard('item.bundle.insert_fail', too_big)
    G.tap(ESC); G.wait(2)

    # by the hand: 200 ticks of use, the first stack at once, then every second tick from the 11th on
    G.send('slot 1'); G.look(0, -20); G.wait(5); G.buttons(RIGHT); G.wait(3); n = [lying()]
    G.wait(5); n.append(lying()); G.wait(12); n.append(lying()); G.wait(10); n.append(lying()); G.buttons(0); G.wait(3)
    check('one stack at once, the others later, no more than three', n == [1, 1, 3, 3], n)
    check('the bundle stays', G.inv() == {1: ('bundle', 1, 0), 4: ('iron_sword', 1, 0)}, G.inv())
    G.wait(20); check('nothing more comes', lying() == 3, near())
    for e in near(): G.walk_to(e['pos'][0], e['pos'][2])
    G.wait(45); inv = sorted(v[:2] for v in G.inv().values())
    check('picked up again', inv == [('bundle', 1), ('dirt', 16), ('ender_pearl', 4), ('iron_sword', 1), ('stone', 16)], inv)

    # one that burns
    cmd('clear'); cmd('kill @e[type=item]'); cmd('tp @s -5.5 %d -5.5' % Y); G.wait(3)
    cmd('fill 3 %d 3 5 %d 5 minecraft:stone' % (Y - 2, Y - 2)); cmd('setblock 4 %d 4 minecraft:lava' % (Y - 1)); G.wait(2)
    cmd('summon minecraft:item 4.5 %d 4.5 {Item:{id:"minecraft:bundle",count:1,components:{"minecraft:bundle_contents":[{id:"minecraft:netherite_scrap",count:3},{id:"minecraft:netherite_ingot",count:2}]}}}' % Y)
    G.wait(40); check('a bundle that burns leaves what lava does not burn', lying() == 2, near())
    cmd('kill @e[type=item]'); G.wait(2)
    cmd('summon minecraft:item 4.5 %d 4.5 {Item:{id:"minecraft:shulker_box",count:1,components:{"minecraft:container":[{slot:3,item:{id:"minecraft:netherite_scrap",count:3}},{slot:0,item:{id:"minecraft:netherite_ingot",count:2}},{slot:9,item:{id:"minecraft:ancient_debris",count:1}}]}}}' % Y)
    G.wait(40); check('so does a shulker box', lying() == 3, near())
    cmd('kill @e[type=item]'); cmd('setblock 4 %d 4 minecraft:stone' % (Y - 1)); G.wait(2)

    # saved with what is inside
    cmd('give @s minecraft:red_bundle[bundle_contents=[{id:"minecraft:stone",count:7},{id:"minecraft:dirt",count:3}]]'); G.wait(3)

    # the select sounds
    cmd('setblock -5 %d -3 minecraft:stonecutter' % Y); cmd('setblock -7 %d -3 minecraft:loom' % Y)
    cmd('give @s minecraft:stone 4'); cmd('give @s minecraft:white_banner 2'); cmd('give @s minecraft:red_dye 2'); G.wait(3); G.send('slot 8')
    S = G.gui_scale(); W, H = -(-G.size[0] // S), -(-G.size[1] // S)
    def gui(px, py, button=0, mods=0):
        G.send('mouse %d %d' % (((W - 176) // 2 + px) * S, ((H - 166) // 2 + py) * S)); G.wait(1); G.send('press %d %d' % (button, mods)); G.wait(2)
    hot = lambda i: (16 + i * 18, 150)
    names = [G.inv()[i][0] for i in sorted(G.inv())]
    G.send('tp -4.5 %d -4.5' % Y); G.aim(-4.5, Y + .5, -2.9); G.wait(2); G.click(RIGHT); G.wait(3)
    gui(*hot(names.index('stone')), 0, 1); gui(52 + 24, 14 + 9); until_heard('ui.stonecutter.select_recipe', lambda: gui(52 + 8, 14 + 9), lambda: gui(52 + 24, 14 + 9)); G.shot('stonecutter'); cut = G.menu(); G.tap(ESC); G.wait(2)
    names = [G.inv()[i][0] if i in G.inv() else '' for i in range(9)]
    G.send('tp -6.5 %d -4.5' % Y); G.aim(-6.5, Y + .5, -2.9); G.wait(2); G.click(RIGHT); G.wait(3)
    for i in ('white_banner', 'red_dye'): gui(*hot(names.index(i)), 0, 1)
    gui(60 + 14 + 7, 13 + 7); until_heard('ui.loom.select_pattern', lambda: gui(60 + 7, 13 + 7), lambda: gui(60 + 14 + 7, 13 + 7)); G.shot('loom'); loom = G.menu(); G.tap(ESC); G.wait(2)
    print('stonecutter', cut); print('loom', loom)
    check('saved', G.quit() == 0)
    for n in ('item.bundle.insert', 'item.bundle.insert_fail', 'item.bundle.remove_one', 'item.bundle.drop_contents', 'ui.stonecutter.select_recipe', 'ui.loom.select_pattern'):
        check('heard ' + n, heard(n))
    files = [p for p in glob.glob(os.path.join(WORLD, '**/*.dat'), recursive=True) if b'bundle_contents' in gzip.open(p).read()]
    check('the red bundle is saved with its contents', bool(files), files)

    if 'once' in sys.argv: raise SystemExit(bool(bad))
    G = start('two'); G.ready(); cmd('gamemode survival'); G.wait(5); at = [k for k, v in G.inv().items() if v[0] == 'red_bundle']
    G.tap(KEY_E); G.wait(2); G.press('inventory', 36 + at[0], 1)
    check('and gives the first of it back', carried() == 7, G.menu()); G.tap(ESC)
    check('closed', G.quit() == 0)
except Exception as e:
    check('played to the end', False, repr(e)); G.kill()
print('%d failed' % len(bad)); sys.exit(bool(bad))
