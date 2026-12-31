"""The tutorial in the real test build: moving, the tree in front, breaking it, the inventory, planks, and what options.txt keeps.
Turning the head is not in it: a script sets where the player looks, so the test starts behind that step.
usage: E2E_BIN=<copy of the test build> e2e_tutorial.py OUTDIR [keep]     exit 0 when every check passed
The pictures show the game's own texts: they go with everything else of OUTDIR when all is well. "keep" keeps them."""
import os, shutil, sys
for d in (os.path.dirname(os.path.abspath(__file__)), os.path.join(os.getcwd(), 'test')): sys.path.append(d)
from e2e_play import *

OUT = os.path.abspath(sys.argv[1]); bad = []; OPT = os.path.join(OUT, 'home', 'options.txt')
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(os.path.join(OUT, 'home')); os.environ['MCASM_TUTORIAL'] = '1'


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)


def kept():
    try: return [l.split(':', 1)[1].strip().strip('"') for l in open(OPT) if l.startswith('tutorialStep:')][0]
    except (OSError, IndexError): return None


def begin(step, *args):
    global G
    old = [l for l in open(OPT) if not l.startswith('tutorialStep:')] if os.path.exists(OPT) else []
    open(OPT, 'w').writelines(old + ['tutorialStep:%s\n' % step])
    G = Game(OUT, os.path.join(OUT, 'w'), '--radius', '2', '--seed', '7', *args, size=(640, 480), name=step); G.ready()
    return G


def corner(name):                           # the toasts' corner: how much of it is the light grey of their background
    w, h, px = G.shot(name); n = 0
    for y in range(0, 60, 2):
        for x in range(w - 300, w, 4):
            r, g, b = px[(y * w + x) * 4:(y * w + x) * 4 + 3]; n += min(r, g, b) > 200 and max(r, g, b) - min(r, g, b) < 6
    return n


def cmd(line): G.send('chat /' + line); G.wait(1)


begin('none', '--creative'); cmd('gamerule spawn_mobs false')     # who is not in survival has no steps: the place is made without them
cmd('tp @s 100.5 170 100.5'); G.ready(); G.send('fly 1'); G.wait(2); cmd('fill 96 149 96 105 149 105 minecraft:stone'); cmd('fill 96 150 96 105 154 105 minecraft:air')
cmd('clear @s')                             # the test build's hotbar has planks, which end the steps
cmd('tp @s 100.5 150 100.5'); G.wait(2); G.send('fly 0'); cmd('gamemode survival'); G.wait(20); check('stands there', abs(G.pos()[1] - 150) < .01, G.pos()); check('done is done', kept() == 'none', kept()); G.quit()
begin('find_tree')
G.aim(100.5, 149.99, 102.5); G.wait(2); check('stone is no tree', kept() == 'find_tree', kept())
cmd('setblock 100 151 103 minecraft:oak_log'); G.aim(100.5, 151.5, 103); G.wait(2)
check('a log in front', G.hit()['at'] == (100, 151, 103), G.hit()); check('the tree is found', kept() == 'punch_tree', kept())
a = corner('before')
G.wait(620); G.wait(1); G.shot('x'); time.sleep(.8); b = corner('punch'); check('the hint is there', b > a + 200, (a, b))
G.buttons(LEFT); G.wait(20); check('half of it is not enough', kept() == 'punch_tree', kept()); G.shot('half')
G.wait(60); G.buttons(0); G.wait(1); check('broken: the inventory', kept() in ('open_inventory', 'craft_planks'), kept())
check('the log is gone', G.state(100, 151, 103) == 0, G.state(100, 151, 103))
G.tap(KEY_E); check('it opens', G.screen() != 0, G.screen()); check('now planks', kept() == 'craft_planks', kept()); G.tap(ESC)
cmd('give @s minecraft:oak_log 2'); G.wait(2); check('logs are none', kept() == 'craft_planks', kept())
check('ends well', G.quit() == 0)
begin('craft_planks'); G.wait(3); check('opened again: still planks', kept() == 'craft_planks', kept())
cmd('give @s minecraft:oak_planks'); G.wait(2); check('planks: done', kept() == 'none', kept())
check('ends well', G.quit() == 0)
del os.environ['MCASM_TUTORIAL']
begin('find_tree'); G.aim(100.5, 149.99, 102.5); cmd('setblock 100 151 103 minecraft:oak_log'); G.aim(100.5, 151.5, 103); G.wait(5)
check('test builds have none unless they ask', kept() == 'find_tree', kept()); check('ends well', G.quit() == 0)
print('%d failed' % len(bad) if bad else 'all ok')
if not bad:
    for d in ('w', 'home'): shutil.rmtree(os.path.join(OUT, d), ignore_errors=True)
    if len(sys.argv) < 3: shutil.rmtree(OUT)
sys.exit(bool(bad))
