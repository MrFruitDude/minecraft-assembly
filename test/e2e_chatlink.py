"""Colors, hover text and links in the chat of the game itself, from a real local server: what it says keeps its colors, a clicked command is
asked about and then runs, a link is asked about and then opened (a test build only prints it).

    E2E_BIN=... tools/mpserver/start.sh --name book --seed 5 --distance 6 -- python3 -B test/e2e_chatlink.py [OUTDIR]

Everything stays on 127.0.0.1 and in OUTDIR (build/e2e_chatlink)."""
import json, os, pathlib, shutil, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT / 'tools/mpserver'), str(ROOT / 'test')]
from server import Server
from e2e_play import Game, ESC, require_game_slot

OUT = pathlib.Path(sys.argv[1]).absolute() if sys.argv[1:] else ROOT / 'build/e2e_chatlink'
assert 'build' in OUT.parts                                 # it is emptied first
ME, T = 'Player', 17
LOWEST = 195                                                # the middle of the chat's lowest line, GUI pixels of 854 x 480
bad = []


def check(what, ok, more=''):
    print(('ok   ' if ok else 'FAIL ') + what + ('' if ok else f'   seen: {more}'), flush=True)
    if not ok: bad.append(what)
def point(g, x, y): g.send(f'mouse {x * 2} {y * 2}'); g.wait(2)
def click(g, x, y):
    point(g, x, y)
    g.send('mdown 0 0'); g.wait(1)
    g.send('mup 0 0'); g.wait(2)


def main():
    require_game_slot()
    if OUT.is_symlink() or (ROOT / 'build').resolve() not in OUT.resolve().parents:
        raise SystemExit('Use a test output folder inside build/')
    shutil.rmtree(OUT, ignore_errors=True)
    (OUT / 'home/saves').mkdir(parents=True)
    s = Server(os.environ.get('MP_NAME', 'server')); s.attach()
    pack = os.environ.get('E2E_PACK')
    g = Game(str(OUT), str(OUT / 'home/saves/Own'), '--seed', '7', '--radius', '4', *(['--pack', pack] if pack else []), size=(854, 480), name='chat')
    try:
        g.ready()
        g.send(f'connect 127.0.0.1:{os.environ["MP_PORT"]}')
        while (a := g.readline(90)) != 'connected':
            if a.startswith('not connected'): raise SystemExit('FAIL ' + a)
        g.wait(10)
        s.command(f'gamemode survival {ME}'); s.command(f'op {ME}')
        def say(**c): s.command(f'tellraw {ME} ' + json.dumps(c)); g.wait(8)
        say(text='red ', color='red', extra=[{'text': 'green and bold ', 'color': 'green', 'bold': True}, {'text': 'plain red'}], hover_event={'action': 'show_text', 'value': {'text': 'what it says', 'color': 'gold'}})
        g.tap(T); g.wait(3)
        point(g, 12, LOWEST)
        g.shot('hover')
        say(text='gives creative mode', click_event={'action': 'run_command', 'command': f'/gamemode creative {ME}'})
        mode = lambda: str(s.command(f'execute if entity @a[name={ME},gamemode=creative]'))
        before = mode()
        click(g, 12, LOWEST)
        g.shot('command')
        check('nothing runs before the answer', mode() == before, mode())
        click(g, 80, 154)                                   # the left one of two buttons: 61 to 211
        g.shot('command_done'); g.wait(10)
        check('the clicked command ran', mode() != before, mode())
        say(text='a page', click_event={'action': 'open_url', 'url': 'https://example.com/page'})
        click(g, 12, LOWEST)
        g.shot('link')
        said = []
        point(g, 80, 149)
        for c in ('mdown 0 0', 'wait 1', 'mup 0 0', 'wait 1', 'screen'): g.send(c)
        while not said or not said[-1].startswith('screen'): said.append(g.readline())
        check('yes opens exactly that link', 'link https://example.com/page' in said, said)
        s.command(f'title {ME} actionbar ' + json.dumps({'text': 'over the hotbar', 'color': 'aqua'}))
        s.command(f'title {ME} title ' + json.dumps({'text': 'Title', 'color': 'gold', 'bold': True})); g.wait(15)
        g.tap(ESC); g.wait(5)
        g.shot('title')
    finally:
        g.kill()
    print('e2e_chatlink: %d failures' % len(bad)); sys.exit(bool(bad))


main()
