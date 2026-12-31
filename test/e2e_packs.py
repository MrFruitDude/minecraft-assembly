"""The list of resource packs in the game itself, with the mouse and keys of a player in a world of their own: a pack that paints stone pink is
chosen, used, written into the options, there again after a new start, and taken off. src/packui.s, src/screens.s, src/rpload.s.

    E2E_BIN=... python3 -B test/e2e_packs.py [OUTDIR]

Everything stays in OUTDIR (build/e2e_packs). A world that passed is deleted."""
import json, pathlib, shutil, sys, time, zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT / 'test')]
from e2e_play import Game, write_png, ESC

OUT = pathlib.Path(sys.argv[1]).resolve() if sys.argv[1:] else ROOT / 'build/e2e_packs'
assert 'build' in OUT.parts                                 # it is emptied first
PAUSE, OPTIONS, PACKS, ASK = 19, 10, 32, 9                              # SC_* of ui.inc, read below
PINK = (255, 60, 200)
# a button's text, and a font that makes its Q a wide gap: seen in menu_before.png and menu_pink.png
LABEL = {'lang/en_us.json': {'menu.returnToGame': 'oneQtwo'}, 'font/default.json': {'providers': [{'type': 'space', 'advances': {'Q': 40}}]}}
bad = []


def check(what, ok, more=''):
    print(('ok   ' if ok else 'FAIL ') + what + ('' if ok else f'   seen: {more}'), flush=True)
    if not ok: bad.append(what)


def number(name):
    frozen = ROOT.parent / 'tree/src/inc/ui.inc'            # test/round.sh: the source the game was built from, not today's
    for l in open(frozen if frozen.is_file() else ROOT / 'src/inc/ui.inc'):
        w = l.replace(',', ' ').split()
        if w[:2] == ['.set', name]: return int(w[2])
    raise KeyError(name)


def pack(folder, name, picture, more={}, **formats):
    write_png(str(OUT / 'one.png'), 16, 16, bytes(picture + (255,)) * 256)
    with zipfile.ZipFile(folder / name, 'w') as z:
        z.writestr('pack.mcmeta', json.dumps({'pack': {'description': 'Stone in one colour', **formats}}))
        for file, text in more.items(): z.writestr('assets/minecraft/' + file, json.dumps(text))
        z.write(OUT / 'one.png', 'assets/minecraft/textures/block/stone.png'); z.write(OUT / 'one.png', 'pack.png')


def main():
    global PAUSE, OPTIONS, PACKS, ASK
    PAUSE, OPTIONS, PACKS, ASK = (number('SC_' + n) for n in ('PAUSE', 'OPTIONS', 'PACKS', 'ASK'))
    shutil.rmtree(OUT, ignore_errors=True); (OUT / 'home/saves').mkdir(parents=True)
    folder = OUT / 'home/resourcepacks'; folder.mkdir()
    pack(folder, 'a pink.zip', PINK, LABEL, min_format=104, max_format=104)
    pack(folder, 'b old.zip', (40, 80, 255), pack_format=15)
    game = lambda name: Game(str(OUT), str(OUT / 'home/saves/Own'), '--seed', '7', '--radius', '4', '--creative', size=(854, 480), name=name)
    g = game('first')

    def click(x, y): g.send(f'mouse {x * 2} {y * 2}'); g.wait(1); g.send('mdown 0 0'); g.wait(1); g.send('mup 0 0'); g.wait(3)
    def part(is_it):
        w, h, px = g.shot('now')
        return sum(1 for i in range(0, len(px), 4 * 37) if is_it(*px[i:i + 3])) / (len(px) / 4 / 37)
    pink = lambda: part(lambda r, gr, b: r > 120 and gr < r * .5 and b > r * .5)
    blue = lambda: part(lambda r, gr, b: b > 100 and r < b * .5)
    def until(what, ok, limit=40):
        t = time.time(); seen = None
        while time.time() - t < limit:
            seen = ok()
            if seen: break
            g.wait(2); time.sleep(.05)
        check(what, bool(seen), seen)
    def world():
        for _ in range(4):
            if g.screen() == 0: return
            g.tap(ESC); g.wait(2)
        check('back in the world', g.screen() == 0, g.screen())
    def packs(name):
        """Through the pause menu and the options"""
        world(); g.tap(ESC); g.wait(2); check(f'{name}: the pause menu', g.screen() == PAUSE, g.screen())
        click(150, 150); check(f'{name}: the options', g.screen() == OPTIONS, g.screen())
        click(130, 169); check(f'{name}: the packs', g.screen() == PACKS, g.screen()); g.wait(8)
    def look(): world(); g.send('look 0 60'); g.wait(3)
    try:
        g.ready(); g.wait(5)
        grey = lambda: part(lambda r, gr, b: 60 < r < 200 and abs(r - gr) < 8 and abs(r - b) < 8)
        g.send('chat /time set noon'); g.wait(4)
        for _ in range(30):                                             # the ground is there once its chunks are
            for c in ('fill 0 149 0 16 149 16 minecraft:stone', 'fill 0 150 0 16 160 16 minecraft:air', 'tp 8.5 150 8.5'): g.send('chat /' + c); g.wait(3)
            look(); g.wait(10); p = grey()
            if p > .4: break
        check('stone, and it is grey', p > .4 and pink() < .01, p); g.shot('grey')
        world(); g.tap(ESC); g.wait(3); g.shot('menu_before')
        packs('choose'); g.shot('list')
        click(10, 74); g.shot('chosen'); check('nothing is loaded yet', g.screen() == PACKS, g.screen())
        click(290, 224); g.shot('loading')
        until('the loading ends', lambda: (g.tap(ESC), g.screen() != OPTIONS)[1])
        look(); until('stone is pink', lambda: pink() > .3); g.shot('pink')
        g.tap(ESC); g.wait(3); g.shot('menu_pink')
        options = (OUT / 'home/options.txt').read_text()
        check('the options name it', any(l.startswith('resourcePacks:') and 'file/a pink.zip' in l for l in options.splitlines()), options[-400:])
        packs('old one'); click(10, 74); check('it is asked', g.screen() == ASK, g.screen()); g.shot('asked')
        click(136, 149); check('yes', g.screen() == PACKS, g.screen()); g.shot('both')
        g.tap(ESC); g.wait(30); look(); until('the upper pack counts', lambda: blue() > .3); g.shot('blue')
        packs('off'); click(240, 74); g.wait(2); g.shot('off'); g.tap(ESC); g.wait(30)
        look(); until('pink again', lambda: pink() > .3)
        g.quit(); g = game('second'); g.ready(); g.wait(20); look()
        until('after a new start it is still there', lambda: pink() > .3)
        packs('none'); click(240, 74); g.wait(2); click(290, 224); g.wait(30)
        look(); until('stone is grey again', lambda: grey() > .4 and pink() < .01); g.shot('end')
    finally:
        g.kill()
        for n in ('now.png', 'one.png'): (OUT / n).unlink(missing_ok=True)
    if not bad: shutil.rmtree(OUT / 'home/saves', ignore_errors=True)
    print('e2e_packs: %d failures' % len(bad)); sys.exit(bool(bad))


main()
