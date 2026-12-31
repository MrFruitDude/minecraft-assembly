"""The recipe book in the game itself: learn recipes and craft with the book in a world of our own, then the same on
a real local server, which knows, places and refuses for itself.

    E2E_BIN=... tools/mpserver/start.sh --name book --seed 5 --distance 6 -- python3 -B test/e2e_book.py [OUTDIR]

E2E_PACK names a pack with the row mcasm/recipe_unlocks. Everything stays on 127.0.0.1 and in build/e2e_book."""
import gzip, os, pathlib, shutil, sys, time

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT / 'tools/mpserver'), str(ROOT / 'test')]
from server import Server
from e2e_play import Game, ESC

OUT = pathlib.Path(sys.argv[1]).resolve() if sys.argv[1:] else ROOT / 'build/e2e_book'
assert 'build' in OUT.parts                                 # it is emptied first
ME = 'Player'
INVENTORY = 14                                              # the key E: on a server the test command openinv opens a menu of our own world
W, H = 427, 240                                             # GUI pixels of 854 x 480
bad = []


def check(what, ok, more=''):
    print(('ok   ' if ok else 'FAIL ') + what + ('' if ok else f'   seen: {more}'), flush=True)
    if not ok:
        bad.append(what)


def click(g, x, y, mods=0):
    g.send(f'mouse {x * 2} {y * 2}'); g.wait(1)
    g.send(f'mdown 0 {mods}'); g.wait(1)
    g.send(f'mup 0 {mods}'); g.wait(1)


def until(g, test, limit=5):
    end = time.time() + limit
    while time.time() < end:
        if test():
            return True
        g.wait(2)
    return False


BOOK = (W - 147) // 2 - 86, (H - 166) // 2                  # recipe_book.rs: the panel beside the inventory
def button(g, n=0): click(g, BOOK[0] + 11 + 25 * (n % 5) + 12, BOOK[1] + 31 + 25 * (n // 5) + 12)
def toggle(g, opened): click(g, (177 + (W - 376) // 2 if opened else (W - 176) // 2) + 104 + 10, H // 2 - 22 + 9)
def grid(g): return {i: s for i, s in g.menu()['slots'].items() if i < 5}


def main():
    shutil.rmtree(OUT, ignore_errors=True)
    (OUT / 'home/saves').mkdir(parents=True)
    s = Server(os.environ.get('MP_NAME', 'server'))
    s.attach()
    pack = os.environ.get('E2E_PACK')
    g = Game(str(OUT), str(OUT / 'home/saves/Own'), '--seed', '7', '--radius', '5', *(['--pack', pack] if pack else []), size=(854, 480))
    try:
        g.ready(); g.wait(5)
        g.send('give minecraft:oak_log 4'); g.wait(3)
        g.send('openinv'); g.wait(2)
        g.shot('own_closed')
        toggle(g, False); g.wait(5)
        g.shot('own_open')
        button(g)
        check('own world: the first recipe goes into the grid', any(1 <= i < 5 for i in grid(g)) and 0 in grid(g), grid(g))
        g.shot('own_placed')
        toggle(g, True)
        g.tap(ESC); g.wait(2)
        g.send('save'); g.wait(5)
        files = [p for p in (OUT / 'home/saves/Own').rglob('*.dat') if b'recipeBook' in (gzip.open(p).read() if p.read_bytes()[:2] == b'\x1f\x8b' else b'')]
        check('own world: the recipes are saved', files, 'no file')

        g.send(f'connect 127.0.0.1:{os.environ["MP_PORT"]}')
        while (a := g.readline(90)) != 'connected':
            if a.startswith('not connected'):
                raise SystemExit('FAIL ' + a)
        s.command(f'gamemode survival {ME}'); s.command(f'clear {ME}')
        g.wait(20)
        s.command(f'give {ME} minecraft:oak_log 4')
        check('server: the logs arrive', until(g, lambda: sum(n for _, n, _ in g.inv().values()) == 4), g.inv())
        g.tap(INVENTORY); g.wait(5)
        toggle(g, False); g.wait(10)
        g.shot('server_open')
        button(g)
        check('server: it puts the log into the grid', until(g, lambda: any(1 <= i < 5 for i in grid(g)) and 0 in grid(g)), grid(g))
        g.shot('server_placed')
        g.tap(ESC); g.wait(10)
        s.command(f'clear {ME}'); g.wait(10)
        g.tap(INVENTORY); g.wait(10)
        g.shot('server_again')                              # the book is still open: its settings stayed
        button(g); g.wait(10)
        check('server: nothing to place', not grid(g), grid(g))
        g.shot('server_ghost')
        g.tap(ESC); g.wait(2)
        s.command(f'recipe take {ME} *'); g.wait(10)
        g.tap(INVENTORY); g.wait(5)
        g.shot('server_taken')
        g.tap(ESC); g.wait(2)
        # not the book: the sidebar and the player list with a real server's scores and teams (src/tablist.s). To look at
        for c in ('scoreboard objectives add points dummy {"text":"Points","color":"gold"}', 'scoreboard objectives setdisplay sidebar points',
                  f'scoreboard players set {ME} points 7', 'scoreboard players set Somebody points 12',
                  'team add reds', 'team modify reds color red', 'team modify reds prefix "[R] "', f'team join reds {ME}'):
            s.command(c)
        g.wait(20)
        g.shot('server_sidebar')
        s.command('scoreboard objectives setdisplay list points'); g.wait(10)
        g.send('hold 48 1'); g.wait(5)
        g.shot('server_list')
        s.command('scoreboard objectives modify points rendertype hearts'); g.wait(10)
        g.shot('server_list_hearts')
        g.send('hold 48 0'); g.wait(2)
    finally:
        g.p.kill()
    print('e2e_book: %d failures' % len(bad))
    sys.exit(bool(bad))


main()
