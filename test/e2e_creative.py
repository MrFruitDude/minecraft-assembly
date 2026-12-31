"""The creative inventory in the game itself, in a world of our own and on a real local server: stacks with components are searched, taken with the
mouse and put into the hotbar; what the player then has is asked with commands. src/screens.s (cv_begin, cv_make), src/remote.s (_rm_picked).

    E2E_BIN=... tools/mpserver/start.sh --name game --seed 5 --distance 6 -- python3 -B test/e2e_creative.py [OUTDIR]

Everything stays on 127.0.0.1 and in OUTDIR (build/e2e_creative). A world that passed is deleted."""
import os, pathlib, shutil, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT / 'tools/mpserver'), str(ROOT / 'test')]
from server import Server
from e2e_play import Blocks, Game, ESC, KEY_E, BACKSPACE, RIGHT, SHIFT

OUT = pathlib.Path(sys.argv[1]).resolve() if sys.argv[1:] else ROOT / 'build/e2e_creative'
assert 'build' in OUT.parts                                 # it is emptied first
CREATIVE = 23                                               # SC_* of ui.inc
AT = (4, 148, 4)                                            # this block turns to gold when a command says yes
# what is typed, which of the stacks found is taken, what it has to be
WANT = (('swiftness', 0, 'tipped_arrow', '"minecraft:potion_contents":{potion:"minecraft:swiftness"}'),
        ('sharpness', 4, 'enchanted_book', '"minecraft:stored_enchantments":{"minecraft:sharpness":5}'),
        ('aztec', 0, 'painting', '"minecraft:painting/variant":"minecraft:aztec"'),
        ('seek', 0, 'goat_horn', '"minecraft:instrument":"minecraft:seek_goat_horn"'))
bad = []


def check(what, ok, more=''):
    print(('ok   ' if ok else 'FAIL ') + what + ('' if ok else f'   seen: {more}'), flush=True)
    if not ok: bad.append(what)


def part(where, g, cmd, wait):
    me = 'Player' if where == 'server' else '@s'; blocks = Blocks()
    do = lambda line: (cmd(line.replace('@s', me)), g.wait(wait))
    at = lambda: blocks.name(g.state(*AT))
    def mouse(x, y): g.send('mouse %d %d' % (x, y)); g.wait(1); g.send('mdown 0 0'); g.wait(1); g.send('mup 0 0'); g.wait(2)
    for _ in range(30):
        do(f'tp @s {AT[0]}.5 151 {AT[2]}.5'); do('fill 0 148 0 8 150 8 minecraft:stone')
        if at() == 'stone': break
        g.wait(10)
    do('gamemode creative @s'); do('clear @s')
    g.tap(KEY_E); g.wait(wait); check(f'{where}: E opens the creative inventory', g.screen() == CREATIVE, g.screen())
    mouse(595, 80); n = 0
    for i, (word, k, item, comp) in enumerate(WANT):
        for _ in range(n): g.tap(BACKSPACE)
        g.send('type ' + word); g.wait(2); n = len(word)
        g.send('mouse %d 155' % (267 + 36 * k)); g.wait(2); g.shot(f'{where}_{word}')
        mouse(267 + 36 * k, 155); mouse(267 + 36 * i, 343)
    g.wait(wait); have = g.inv()
    for i, (word, k, item, comp) in enumerate(WANT): check(f'{where}: {word}: it is in the hotbar', have.get(i, ('',))[0] == item, have)
    g.shot(where + '_full'); g.tap(ESC); g.wait(wait); check(f'{where}: Escape closes it', g.screen() == 0, g.screen())
    for i, (word, k, item, comp) in enumerate(WANT):
        do('setblock %d %d %d minecraft:stone' % AT)
        do('execute if data entity @s Inventory[{Slot:%db,id:"minecraft:%s",components:{%s}}] run setblock %d %d %d minecraft:gold_block' % ((i, item, comp) + AT))
        check(f'{where}: {word}: the world knows it as that', at() == 'gold_block', comp)


def table(g):
    """A map made by hand lies in the cartography table and is seen there"""
    do = lambda line: (g.send('chat /' + line), g.wait(4))
    do('clear @s'); do(f'tp @s {AT[0]}.5 151 {AT[2]}.5'); do(f'setblock {AT[0]} 152 {AT[2] + 2} minecraft:cartography_table'); do('give @s minecraft:map')
    g.aim(AT[0] + .5, 190, AT[2] + .6); g.wait(2); g.click(RIGHT); g.wait(40)
    at = [i for i, v in g.inv().items() if v[0] == 'filled_map']; check('own: a map was made', at and at[0] < 9, g.inv())
    if not at: return
    g.send('slot %d' % at[0]); g.wait(60)                     # only one that is held is drawn
    g.aim(AT[0] + .5, 152.5, AT[2] + 2.5); g.wait(2); g.click(RIGHT); g.wait(4)
    g.send('mouse %d 374' % ((125 + 16 + 18 * at[0]) * 2)); g.wait(1); g.send(f'press 0 {SHIFT}'); g.wait(4)
    m = g.menu(); check('own: it lies in the table', m['slots'].get(0, ('',))[0] == 'filled_map', m)
    w, h, px = g.shot('own_table')
    x, y = (125 + 71) * 2, (37 + 17) * 2                     # the preview, 57 pixels of the interface wide
    seen = {px[(j * w + i) * 4:(j * w + i) * 4 + 3] for j in range(y, y + 114, 3) for i in range(x, x + 114, 3)}
    check('own: its picture has the colours of the land', len(seen) > 3, len(seen))
    g.tap(ESC); g.wait(4)


def main():
    shutil.rmtree(OUT, ignore_errors=True); (OUT / 'home/saves').mkdir(parents=True)
    g = Game(str(OUT), str(OUT / 'home/saves/Own'), '--seed', '7', '--radius', '4', '--creative', size=(854, 480), name='own')
    s = Server(os.environ.get('MP_NAME', 'server')); s.attach()
    try:
        g.ready(); g.send('spawning 0')
        part('own', g, lambda c: (g.send('chat /' + c), g.wait(2)), 4); table(g)
        g.send(f'connect 127.0.0.1:{os.environ["MP_PORT"]}')
        while (a := g.readline(90)) != 'connected':
            if a.startswith('not connected'): raise SystemExit('FAIL ' + a)
        g.wait(20); part('server', g, s.command, 12)
    finally:
        g.kill()
    if not bad: shutil.rmtree(OUT / 'home/saves', ignore_errors=True)
    print('e2e_creative: %d failures' % len(bad)); sys.exit(bool(bad))


main()
