"""The book on a lectern and the crafter's screen in the game itself, with the mouse and keys of a player: in a world of our own, then on a
real local server. src/screens.s, _sv_lectern of src/survive.s, src/remote.s.

    E2E_BIN=... tools/mpserver/start.sh --name book --seed 5 --distance 6 -- python3 -B test/e2e_read.py [OUTDIR]

Everything stays on 127.0.0.1 and in build/e2e_read."""
import os, pathlib, shutil, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT / 'tools/mpserver'), str(ROOT / 'test')]
from server import Server
from e2e_play import Game, Blocks, ESC, RIGHT

OUT = pathlib.Path(sys.argv[1]).resolve() if sys.argv[1:] else ROOT / 'build/e2e_read'
assert 'build' in OUT.parts                                 # it is emptied first
ME, PGDN, E = 'Player', 121, 14
READ, BOX = 30, 22                                          # SC_* of ui.inc
CRAFTER, LECTERN = 20, 21                                   # MK_* of parity.inc
X, Y, Z = 4, 150, 5                                         # the block in front of the player
BOOK = ('{id:"minecraft:written_book",count:1,components:{"minecraft:written_book_content":{title:"T",author:"A",pages:['
        '{text:"First",color:"dark_red"},"Second",{text:"Back",click_event:{action:"change_page",page:1}}]}}}')
bad = []


def check(what, ok, more=''):
    print(('ok   ' if ok else 'FAIL ') + what + ('' if ok else f'   seen: {more}'), flush=True)
    if not ok: bad.append(what)


def both(where, g, cmd, props, wait):
    def click(x, y):
        g.send(f'mouse {x * 2} {y * 2}'); g.wait(1)
        g.send('mdown 0 0'); g.wait(1); g.send('mup 0 0'); g.wait(wait)
    def use():
        g.aim(X + .5, Y + .5, Z + .5); g.wait(2); g.click(RIGHT); g.wait(wait)
    def page(): return g.menu()['data'][0]
    def lay(): cmd(f'setblock {X} {Y} {Z} minecraft:air'); cmd(f'setblock {X} {Y} {Z} minecraft:lectern[facing=north,has_book=true]{{Book:{BOOK},Page:0}}'); g.wait(wait)
    def is_(what, ok, more=''): check(f'{where}: {what}', ok, more)
    cmd(f'gamemode survival {ME}' if where == 'server' else 'gamemode survival'); g.wait(wait)

    lay(); use(); m = g.menu()
    is_('the lectern opens', g.screen() == READ and m['open'] == 1 and m['kind'] == LECTERN, (g.screen(), m))
    g.shot(where + '_page1')
    click(240, 165); is_('the button turns the page', page() == 1, page()); g.shot(where + '_page2')
    g.tap(PGDN); g.wait(wait); is_('and the key', page() == 2, page()); g.shot(where + '_page3')
    g.tap(E); g.wait(2); is_('E leaves it open', g.screen() == READ, g.screen())
    click(156, 36); is_('a link goes to its page', page() == 0, page())
    click(240, 165); g.tap(ESC); g.wait(wait)
    is_('Escape closes it', g.screen() == 0 and g.menu()['open'] == 0, (g.screen(), g.menu()))
    use(); is_('it is still open at the second page', g.screen() == READ and page() == 1, (g.screen(), page()))
    cmd(f'tp {ME} {X}.5 {Y} {Z - 12}.5' if where == 'server' else f'tp @s {X}.5 {Y} {Z - 12}.5'); g.wait(wait + 5)
    is_('too far away it closes', g.screen() == 0, g.screen())
    cmd(f'tp {ME} {X}.5 {Y} {Z - 2}.5' if where == 'server' else f'tp @s {X}.5 {Y} {Z - 2}.5'); g.wait(wait + 5)

    cmd(f'gamemode adventure {ME}' if where == 'server' else 'gamemode adventure'); g.wait(wait + 5)
    use(); g.shot(where + '_adventure'); click(260, 206)
    is_('in adventure mode Done is all there is', g.screen() == 0 and props().get('has_book') == 'true' and g.count('written_book') == 0, (g.screen(), props(), g.inv()))
    cmd(f'gamemode survival {ME}' if where == 'server' else 'gamemode survival'); g.wait(wait + 5)
    use(); click(260, 206); g.wait(wait)
    is_('the book is taken', g.screen() == 0 and props().get('has_book') == 'false' and g.count('written_book') == 1, (g.screen(), props(), g.inv()))
    cmd(f'clear {ME}' if where == 'server' else 'clear'); g.wait(wait)
    use(); is_('an empty lectern opens nothing', g.screen() == 0, g.screen())

    cmd(f'setblock {X} {Y} {Z} minecraft:air'); cmd(f'setblock {X} {Y} {Z} minecraft:crafter'); g.wait(wait)
    use(); m = g.menu()
    is_('the crafter opens', g.screen() == BOX and m['kind'] == CRAFTER, (g.screen(), m))
    px, py = (427 - 176) // 2, (240 - 166) // 2
    click(px + 26 + 8, py + 17 + 8); is_('a click switches a slot off', page() == 1, g.menu()); g.shot(where + '_crafter')
    click(px + 26 + 8, py + 17 + 8); is_('and on again', page() == 0, g.menu())
    g.tap(ESC); g.wait(wait)


def main():
    shutil.rmtree(OUT, ignore_errors=True); (OUT / 'home/saves').mkdir(parents=True)
    g = Game(str(OUT), str(OUT / 'home/saves/Own'), '--seed', '7', '--radius', '4', '--creative', size=(854, 480), name='own')
    B = Blocks(); props = lambda: B.props(g.state(X, Y, Z))
    floor = ['fill 0 150 -10 8 156 8 minecraft:air', 'fill 0 149 -10 8 149 8 minecraft:stone']
    s = Server(os.environ.get('MP_NAME', 'server')); s.attach()
    try:
        g.ready(); g.send('spawning 0')
        def own(c): g.send('chat /' + c); g.wait(2)
        g.send(f'tp {X}.5 {Y + 8} {Z - 2}.5'); g.ready()
        for c in floor + ['time set noon', 'clear', f'tp @s {X}.5 {Y} {Z - 2}.5']: own(c)
        g.wait(10)
        both('own', g, own, props, 4)
        g.send(f'connect 127.0.0.1:{os.environ["MP_PORT"]}')
        while (a := g.readline(90)) != 'connected':
            if a.startswith('not connected'): raise SystemExit('FAIL ' + a)
        for c in floor + ['time set noon', f'clear {ME}', f'tp {ME} {X}.5 {Y} {Z - 2}.5']: s.command(c)
        g.wait(40)
        both('server', g, s.command, props, 12)
    finally:
        g.kill()
    print('e2e_read: %d failures' % len(bad)); sys.exit(bool(bad))


main()
