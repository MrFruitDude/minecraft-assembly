"""Books in the hand in the game itself, with the mouse and keys of a player, in a world of our own and on a real local server: a book and quill is
written, left without saving, written on, signed, read, also from the off hand; what the book then is is asked with commands.
src/inc/bookedit.inc, src/survive.s, src/remote.s.

    E2E_BIN=... tools/mpserver/start.sh --name game --seed 5 --distance 6 -- python3 -B test/e2e_bookedit.py [OUTDIR]

Everything stays on 127.0.0.1 and in OUTDIR (build/e2e_bookedit). A world that passed is deleted."""
import os, pathlib, shutil, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT / 'tools/mpserver'), str(ROOT / 'test')]
from server import Server
from e2e_play import Blocks, Game, ESC, ENTER, RIGHT

OUT = pathlib.Path(sys.argv[1]).resolve() if sys.argv[1:] else ROOT / 'build/e2e_bookedit'
assert 'build' in OUT.parts                                 # it is emptied first
BOOK, EDIT = 34, 35                                         # SC_* of ui.inc
PAGE_UP, PAGE_DOWN = 116, 121
SIGN, DONE = (320, 412), (540, 412)                         # the two buttons, at a scale of 2 in 854 by 480
AT = (4, 148, 4)                                            # this block turns to gold when a command says yes
bad = []


def check(what, ok, more=''):
    print(('ok   ' if ok else 'FAIL ') + what + ('' if ok else f'   seen: {more}'), flush=True)
    if not ok: bad.append(what)


def part(where, g, cmd, wait):
    me = 'Player' if where == 'server' else '@s'; blocks = Blocks()
    do = lambda line: (cmd(line.replace('@s', me)), g.wait(wait))
    at = lambda: blocks.name(g.state(*AT))
    def mouse(p): g.send('mouse %d %d' % p); g.wait(1); g.send('mdown 0 0'); g.wait(1); g.send('mup 0 0'); g.wait(wait)
    def ok(what, good, more=''): check(f'{where}: {what}', good, more)
    def on(what, screen):
        seen = g.screen()
        ok(what, seen == screen, seen)
        return seen == screen
    def write(*lines):                                      # one word each: the command type ends at a space
        for i, l in enumerate(lines):
            if i: g.tap(ENTER)
            g.send('type ' + l); g.wait(2)
    def use(): g.aim(AT[0] + .5, 190, AT[2] + .6); g.wait(2); g.click(RIGHT); g.wait(wait)
    def has(what, item, comps):
        do('setblock %d %d %d minecraft:stone' % AT)
        do('execute if data entity @s Inventory[{Slot:0b,id:"minecraft:%s",components:{%s}}] run setblock %d %d %d minecraft:gold_block' % ((item, comps) + AT))
        ok(what, at() == 'gold_block', (item, comps))
    raw = lambda *pages: '{pages:[%s]}' % ','.join('{raw:"%s"}' % p for p in pages)
    if g.screen() == 20: g.send('respawn'); g.wait(20)      # the test before this one may have left the player dead
    do('gamemode creative @s')
    for _ in range(30):
        do('fill 0 148 0 8 149 8 minecraft:stone'); do('fill 0 150 0 8 154 8 minecraft:air')
        if at() == 'stone' and blocks.name(g.state(AT[0], 149, AT[2])) == 'stone': break
        g.wait(10)
    else:
        ok('the ground is there', False, (at(), g.pos()))
        return
    # Moving above the arena before building it let the player fall below the new floor
    # and die when survival began. Stand on the completed floor while still in creative.
    do(f'tp @s {AT[0]}.5 150 {AT[2]}.5')
    pos = g.pos()
    ok('the ground is there', pos == [AT[0] + .5, 150, AT[2] + .5], pos)
    do('time set day'); do('gamemode survival @s'); do('effect give @s minecraft:resistance infinite 4 true'); do('clear @s'); do('give @s minecraft:writable_book[custom_name="Diary"]')
    use()
    if not on('a book and quill opens', EDIT): g.shot(where + '_wrong'); return
    g.tap(ESC); g.wait(wait); g.look(0, 90); g.wait(2); g.click(RIGHT); g.wait(wait)
    if not on('it opens with a block in front', EDIT): g.shot(where + '_block')
    else: g.tap(ESC); g.wait(wait)
    do('fill 3 150 3 5 152 5 minecraft:stone'); use()       # stuck in stone
    if not on('it opens inside a block', EDIT): g.shot(where + '_inside')
    else: g.tap(ESC); g.wait(wait)
    do('fill 3 150 3 5 152 5 minecraft:air'); do(f'tp @s {AT[0]}.5 150 {AT[2]}.5'); use(); on('and again under the sky', EDIT)
    write('gone'); g.tap(ESC); g.wait(wait); on('Escape closes it', 0)
    do('execute unless data entity @s Inventory[{Slot:0b}].components."minecraft:writable_book_content".pages[0] run setblock %d %d %d minecraft:gold_block' % AT)
    ok('and nothing is written', at() == 'gold_block', at())
    use(); on('it opens again', EDIT); write('Dear_diary,', 'today'); g.tap(PAGE_DOWN); g.wait(2); write('page_two'); g.tap(PAGE_DOWN); g.wait(2)
    g.tap(PAGE_UP); g.wait(2); g.shot(where + '_write'); mouse(DONE); on('Done closes it', 0)
    has('the pages are in the book', 'writable_book', '"minecraft:writable_book_content":%s,"minecraft:custom_name":"Diary"' % raw('Dear_diary,\\ntoday', 'page_two'))
    use(); on('it opens a third time', EDIT); g.shot(where + '_again'); write('_again'); mouse(SIGN); g.wait(2); on('it can be signed', EDIT)
    write('My_life'); g.shot(where + '_sign'); mouse(SIGN); on('signing closes it', 0)
    has('it is a written book', 'written_book', '"minecraft:custom_name":"Diary"')
    has('its title, author and pages', 'written_book', '"minecraft:written_book_content":{title:{raw:"My_life"},author:"Player",pages:[{raw:"Dear_diary,\\ntoday_again"},{raw:"page_two"}],resolved:1b}')
    use(); on('a written book is read', BOOK); g.shot(where + '_read'); g.tap(PAGE_DOWN); g.wait(2); g.shot(where + '_read2'); mouse((426, 412)); on('Done closes that too', 0)
    do('clear @s'); do('item replace entity @s weapon.offhand with minecraft:writable_book'); use(); on('one in the off hand opens', EDIT)
    write('left'); mouse(DONE); do('setblock %d %d %d minecraft:stone' % AT)
    do('execute if items entity @s weapon.offhand minecraft:writable_book[writable_book_content=%s] run setblock %d %d %d minecraft:gold_block' % ((raw('left'),) + AT))
    ok('and is written', at() == 'gold_block', at())


def main():
    shutil.rmtree(OUT, ignore_errors=True); (OUT / 'home/saves').mkdir(parents=True)
    g = Game(str(OUT), str(OUT / 'home/saves/Own'), '--seed', '7', '--radius', '4', '--creative', size=(854, 480), name='own')
    s = Server(os.environ.get('MP_NAME', 'server')); s.attach()
    try:
        g.ready(); g.send('spawning 0')
        g.send('chat /tp @s 4.5 150 4.5'); g.wait(3); g.ready()    # the land there first: he starts far from it
        part('own', g, lambda c: (g.send('chat /' + c), g.wait(2)), 4)
        g.send(f'connect 127.0.0.1:{os.environ["MP_PORT"]}')
        while (a := g.readline(90)) != 'connected':
            if a.startswith('not connected'): raise SystemExit('FAIL ' + a)
        g.wait(20); part('server', g, s.command, 12)
    finally:
        g.kill()
    if not bad: shutil.rmtree(OUT / 'home/saves', ignore_errors=True)
    print('e2e_bookedit: %d failures' % len(bad)); sys.exit(bool(bad))


main()
