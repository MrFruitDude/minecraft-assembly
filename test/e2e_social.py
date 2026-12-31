"""The Social Interactions screen in the game itself, on a real local server with two other players: the key and the pause menu's button, the
tabs, the search box, and that somebody hidden is not heard any more, neither in the chat nor in a line of the server that starts with <Name>.
src/social.s, src/dialogui.s, src/remote.s.

    E2E_BIN=... tools/mpserver/start.sh --name social --seed 5 --distance 6 -- python3 -B test/e2e_social.py [FOLDER]

What the chat has is read by comparing the open chat before and after. Everything stays on 127.0.0.1 and in FOLDER."""
import json, os, pathlib, re, shutil, sys, time

ROOT = pathlib.Path(__file__).resolve().parent.parent
while not (ROOT / 'Makefile').exists() or not (ROOT / 'tools').exists(): ROOT = ROOT.parent
sys.path[:0] = [str(ROOT / 'tools/mpserver'), str(ROOT / 'test')]
from server import Server
from player import Player
from e2e_play import Game, ESC

OUT = pathlib.Path(sys.argv[1]).resolve() if sys.argv[1:] else ROOT / 'build/e2e_social'
ME, Y, P, T, BACK = 'Player', 150, 35, 17, 51
PAUSE, DIALOG = 19, int(os.environ.get('SC_DIALOG') or re.search(r'SC_DIALOG, (\d+)', (ROOT / 'src/inc/ui.inc').read_text())[1])                                            # SC_* of ui.inc
LEFT = (427 - 220) // 2                                                                     # social_screen.rs row_left, for 854 x 480
bad = []


def check(what, ok, more=''):
    print(('ok   ' if ok else 'FAIL ') + what + ('' if ok else f'   seen: {more}'), flush=True)
    if not ok: bad.append(what)
def button(row): return LEFT + 180, 90 + 36 * row + 18
def tab(n): return LEFT + 74 * n + 36, 55
def differ(a, b, box):
    """Pixels in which two pictures differ, within x0, y0, x1, y1 in GUI pixels"""
    (w, h, a), (_, _, b) = a, b; x0, y0, x1, y1 = (2 * v for v in box)
    return sum(any(abs(a[(y * w + x) * 4 + c] - b[(y * w + x) * 4 + c]) > 24 for c in range(3)) for y in range(y0, y1) for x in range(x0, x1))


def main():
    shutil.rmtree(OUT, ignore_errors=True); (OUT / 'home/saves').mkdir(parents=True)
    (OUT / 'home/options.txt').write_text('renderClouds:"false"\n')
    s = Server(os.environ.get('MP_NAME', 'server')); s.attach()
    g = Game(str(OUT), str(OUT / 'home/saves/Own'), '--seed', '7', '--radius', '4', size=(854, 480), name='social'); others = []
    def point(x, y): g.send(f'mouse {x * 2} {y * 2}'); g.wait(2)
    def click(x, y): point(x, y); g.send('mdown 0 0'); g.wait(1); g.send('mup 0 0'); g.wait(2)
    def closed():
        for _ in range(3):
            if g.screen(): g.tap(ESC); g.wait(3)
        assert not g.screen(), g.screen()
    def chat(name): closed(); g.tap(T); g.wait(3); r = g.shot(name); closed(); return r
    def heard(name, say):
        """Whether a new line is in the chat after say()"""
        a = chat(name + '_0'); say(); g.wait(15); return differ(a, chat(name + '_1'), (2, 120, 220, 204))
    def line(text): return lambda: s.command(f'tellraw {ME} ' + json.dumps({'text': text}))
    def social(): closed(); g.tap(P); g.wait(3); return g.screen() == DIALOG
    def rows(shot, n):
        """Whether row n of the list is there: its name is white"""
        w, h, a = shot; x0, y0, x1, y1 = (2 * v for v in (LEFT + 34, 90 + 36 * n + 5, LEFT + 160, 90 + 36 * n + 22))
        return sum(min(a[(y * w + x) * 4:(y * w + x) * 4 + 3]) > 240 for y in range(y0, y1) for x in range(x0, x1)) > 40
    try:
        g.ready(); g.wait(5); a = g.shot('own_0'); g.tap(P); g.wait(3)
        check('own world: no screen', g.screen() == 0, g.screen()); check('own world: it says why', differ(a, g.shot('own_1'), (100, 150, 327, 200)) > 100)
        g.send(f'connect 127.0.0.1:{os.environ["MP_PORT"]}')
        while (a := g.readline(90)) != 'connected':
            if a.startswith('not connected'): raise SystemExit('FAIL ' + a)
        g.wait(20)
        for c in ('gamerule minecraft:spawn_mobs false', 'gamerule minecraft:advance_time false', 'time set noon', 'weather clear', f'gamemode creative {ME}',
                  f'fill 0 {Y - 1} 0 8 {Y - 1} 12 stone', f'fill 0 {Y} 4 8 {Y + 7} 4 stone', f'tp {ME} 4.5 {Y} 2.5 0 0'): s.command(c)
        bob = Player(s, 'Bobby'); others.append(bob); zoe = Player(s, 'zoe'); others.append(zoe)
        for p in others: s.command(f'gamemode creative {p.name}'); s.command(f'tp {p.name} 4.5 {Y} 10.5 0 0')
        g.wait(60)

        check('the key opens it', social(), g.screen()); g.wait(2); a = g.shot('all'); check('three rows at least begin', rows(a, 0) and rows(a, 1), '')
        point(*button(1)); g.wait(5); a = g.shot('early'); g.wait(20); b = g.shot('tooltip'); check('the tooltip waits', differ(a, b, (180, 100, 427, 170)) > 100, '')
        g.tap(ESC); g.wait(3); check('Escape closes it', g.screen() == 0, g.screen())
        g.tap(ESC); g.wait(3); check('the pause menu', g.screen() == PAUSE, g.screen()); g.shot('pause'); click(201, 126)
        check('its button opens it', g.screen() == DIALOG, g.screen()); click(213, 223); g.wait(2); check('Done leads back', g.screen() == PAUSE, g.screen())

        n = heard('bob', lambda: bob.do_chat('hello')); check('Bobby is heard', n > 100, n)
        n = heard('line', line('<Bobby> from the server')); check('and a line with his name', n > 100, n)
        n = heard('hide', lambda: (social(), click(*button(1)), g.shot('hidden'))); check('hiding him says so', n > 100, n)
        n = heard('bob_hidden', lambda: bob.do_chat('can you hear me')); check('now he is not heard', n < 20, n)
        n = heard('line_hidden', line('<Bobby> from the server')); check('nor a line with his name', n < 20, n)
        n = heard('line_color', line('\u00a7c<\u00a7lBobby\u00a7r> in colors')); check('nor one in colors', n < 20, n)
        n = heard('line_other', line('<Bobb> somebody else')); check('another name is', n > 100, n)
        n = heard('zoe', lambda: zoe.do_chat('hi')); check('zoe is heard', n > 100, n)

        social(); click(*tab(1)); a = g.shot('tab_hidden'); check('the second tab has one', rows(a, 0) and not rows(a, 1), '')
        others.remove(bob); bob.leave(); g.wait(20); b = g.shot('tab_offline'); check('he stays there after he left', rows(b, 0) and differ(a, b, (LEFT, 90, LEFT + 170, 125)) > 50, '')
        click(*tab(2)); a = g.shot('tab_blocked'); check('the third is empty', not rows(a, 0), '')
        click(*tab(0)); g.send('type ZO'); g.wait(2); a = g.shot('search'); check('the search leaves one', rows(a, 0) and not rows(a, 1), '')
        click(*button(0)); n = heard('zoe_hidden', lambda: zoe.do_chat('and now')); check('hidden from the search', n < 20, n)
        social(); g.send('type nobody'); g.wait(2); a = g.shot('search_none'); check('nobody is found', not rows(a, 0), '')
        for _ in range(6): g.tap(BACK)
        g.wait(2); a = g.shot('search_gone'); check('Backspace brings them back', rows(a, 0) and rows(a, 1), '')
        click(*tab(1)); click(*button(0)); a = g.shot('shown'); check('shown again', rows(a, 0) and not rows(a, 1), '')
        n = heard('line_shown', line('<Bobby> is back')); check('he counts again', n > 100, n)
        n = heard('zoe_still', lambda: zoe.do_chat('still not')); check('she does not', n < 20, n)
    finally:
        for p in others:
            try: p.leave()
            except Exception as e: print('leaving:', e)
        g.p.kill()
    print('e2e_social: %d failures' % len(bad)); sys.exit(bool(bad))


main()
