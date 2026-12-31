"""The End poem and the credits in the real test build: the first way out of the End stops at them, Escape goes home, the second
way out goes straight; what the player's file keeps, also when the game is closed in the middle; Credits & Attribution.
usage: E2E_BIN=<copy of the test build> e2e_credits.py OUTDIR [keep]     exit 0 when every check passed. About ten seconds
The pictures show the player's own texts: they are deleted with everything else of OUTDIR when all is well. "keep" keeps them."""
import glob, gzip, os, re, shutil, sys
for d in (os.path.dirname(os.path.abspath(__file__)), os.path.join(os.getcwd(), 'test')): sys.path.append(d)
from e2e_play import *
import nbtfile

OUT = os.path.abspath(sys.argv[1]); bad = []; ESC = 53
INC = open(os.path.join(ROOT, os.environ.get('UI_INC', 'src/inc/ui.inc'))).read()
SC = {k: int(v) for k, v in re.findall(r'^\.set SC_(\w+), *(\d+)', INC, re.M)}
HOME = (130.5, 100, 130.5)
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT); os.environ['DIM_OPEN'] = '1'


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)


def play(world, name, *args):
    global W
    W = os.path.join(OUT, world)
    g = Game(OUT, W, '--radius', '3', *args, size=(640, 480), name=name); g.ready(); g.send('fly 1'); g.send('spawning 0'); return g


def cmd(line): G.send('chat /' + line)
def near(a, b, d=.6): return all(abs(x - y) <= d for x, y in zip(a, b))
def player(): return nbtfile.read(gzip.open(glob.glob(W + '/players/data/*.dat')[0]).read())
def flags(): return int(re.search(r'flags (\d+)', G.ask('music')).group(1))
def button(x, y): G.send('mouse %d %d' % (x * 2, y * 2)); G.wait(1); G.send('press 0 0'); G.wait(1)


def begin():
    cmd('gamerule spawn_mobs false'); cmd('tp @s 100.5 170 100.5'); G.wait(5); G.ready(); G.send('fly 1')
    cmd('fill 126 99 126 134 99 134 minecraft:stone'); cmd('fill 126 100 126 134 104 134 minecraft:air')
    cmd('setworldspawn 130 100 130'); cmd('setblock 100 160 100 minecraft:end_portal')


def end(first=False):                        # to the End, and into a way out of it
    G.wait(12)                               # a portal takes nobody for 10 ticks after the last one, and counts anew while he stands in it
    cmd('tp @s 100.5 160.1 100.5'); G.wait(5); G.ready(); G.send('fly 1')
    check('in the End', near(G.pos(), (100.5, 49, .5)), G.pos())
    if first: cmd('setblock 100 60 0 minecraft:end_portal')
    G.wait(12)
    cmd('tp @s 100.5 60.1 0.5'); G.wait(8)


G = play('one', 'one', '--seed', '7', '--creative'); begin(); end(True)
check('the poem', G.screen() == SC['WIN'], G.screen()); check('still in the End', near(G.pos(), (100.5, 60, .5), 1), G.pos())
check('the credits have their music', flags() & 256, flags())
G.wait(20); check('and he stays', G.screen() == SC['WIN'] and near(G.pos(), (100.5, 60, .5), 1), (G.screen(), G.pos()))
# while he reads he is out of the world, which goes on (server_travel.rs, won_game)
for c in ('difficulty hard', 'gamerule natural_health_regeneration false', 'gamemode survival', 'fill 98 59 -2 102 59 2 minecraft:obsidian', 'effect give @s minecraft:poison 60 1',
          'summon minecraft:zombie 101.3 60 0.5'): cmd(c)
G.wait(1); t = G.num('clock'); v = G.vit(); G.wait(100)
check('nothing hurts him', G.vit()['health'] == 20 == v['health'], (v, G.vit())); check('though a zombie stands there', len(G.ents('zombie')) == 1, G.ents('zombie'))
check('and time goes on', G.num('clock') >= t + 100, (t, G.num('clock')))
w, h, px = G.shot('poem'); n = len({bytes(px[i:i + 3]) for i in range(0, len(px), 4 * 7)}); check('the End is behind it', n > 60, n)
G.send('hold 49 1'); G.wait(150); G.shot('text'); G.send('hold 49 0')
G.tap(ESC); G.wait(5); G.ready(); G.wait(5)
check('Escape: home', near(G.pos(), HOME, 1.5), G.pos()); check('and nothing is open', G.screen() == 0, G.screen()); check('nor heard', not flags() & 256, flags())
h = G.vit()['health']; G.wait(40); check('the poison waited for him', G.vit()['health'] < h, (h, G.vit())); cmd('effect clear @s'); cmd('gamemode creative'); G.send('fly 1'); G.wait(2)
end(); G.ready(); G.wait(5); check('the second time straight home', near(G.pos(), HOME, 1.5) and G.screen() == 0, (G.pos(), G.screen()))
G.tap(ESC); check('the pause menu', G.screen() == SC['PAUSE'], G.screen()); button(100, 150); check('the options', G.screen() == SC['OPTIONS'], G.screen())
button(230, 193); check('Credits & Attribution', G.screen() == SC['ATTRIB'], G.screen()); G.shot('page')
button(160, 73); check('the credits', G.screen() == SC['CREDITS'], G.screen()); G.send('hold 49 1'); G.wait(200); G.shot('credits'); G.send('hold 49 0')
check('with their music', flags() & 256, flags()); G.tap(ESC); check('back to the page', G.screen() == SC['ATTRIB'], G.screen())
check('nobody went anywhere', near(G.pos(), HOME, 1.5), G.pos())
check('ends well', G.quit() == 0); p = player(); check('the file knows', p.get('seenCredits') == (1, 1) or p.get('seenCredits', (0, 0))[1] == 1, p.get('seenCredits'))
G = play('one', 'again'); end(); G.ready(); G.wait(5); check('opened again: straight home', near(G.pos(), HOME, 1.5) and G.screen() == 0, (G.pos(), G.screen())); G.quit()

G = play('two', 'two', '--seed', '7', '--creative'); begin(); end(True); check("another world's poem", G.screen() == SC['WIN'], G.screen())
check('closed in the middle', G.quit() == 0); p = player(); check('saved in the End, and seen', p['Dimension'][1] == 'minecraft:the_end' and p['seenCredits'][1] == 1, (p['Dimension'], p['seenCredits']))
check('free to go', p.get('PortalCooldown', (3, 0))[1] == 0, p.get('PortalCooldown'))
G = play('two', 'back')
for n in range(12):                          # the chunks at home are read first
    G.wait(5); G.ready()
    if near(G.pos(), HOME, 1.5): break
print('      after %d ticks' % (5 * n + 5)); G.wait(5); check('opened: home without a poem', near(G.pos(), HOME, 1.5) and G.screen() == 0, (G.pos(), G.screen())); check('ends well', G.quit() == 0)
print('%d failed' % len(bad) if bad else 'all ok')
if not bad:
    for w in ('one', 'two', 'home'): shutil.rmtree(os.path.join(OUT, w), ignore_errors=True)
    if len(sys.argv) < 3: shutil.rmtree(OUT)
sys.exit(bool(bad))
