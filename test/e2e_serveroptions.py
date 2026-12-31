"""World Options and the game rules of somebody else's server, with the mouse, in the real test build on a real local Horizon server:
a guest can change nothing; an operator changes the difficulty, rules and the lock, and the server has them; what is cancelled it
has not; its own changes are shown; without operator rights the screens close.

    E2E_BIN=... tools/mpserver/start.sh --name options --distance 3 -- python3 -B test/e2e_serveroptions.py OUTDIR

Everything stays on 127.0.0.1 and in OUTDIR. Exit 0 when every check passed."""
import gzip, os, pathlib, shutil, sys, time, traceback

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT / 'tools/mpserver'), str(ROOT / 'test')]
from server import Server
from e2e_play import Game, ESC
import nbtfile

OUT = pathlib.Path(sys.argv[1]).resolve()
assert 'build' in OUT.parts
ME, PAUSE = 'Player', 19                                            # SC_* of ui.inc
KEY_A, CMD = 0, 2
W, H = 427, 300                                                     # GUI pixels at scale 2
AT = dict(difficulty=(100, 70), lock=(199, 70), rules=(290, 70), restrictions=(100, 94), apply=(130, H - 17), cancel=(292, H - 17))
bad = []


def check(what, ok, seen=''):
    print(('ok   ' if ok else 'FAIL ') + what + ('' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(what)

def plain(v):
    if isinstance(v, tuple): v = v[1]
    if isinstance(v, dict): return {n: plain(x) for n, x in v.items()}
    return [plain(x) for x in v] if isinstance(v, list) else v


def play(g, s):
    def click(x, y):
        g.send('mouse %d %d' % (x * 2, y * 2)); g.wait(1)
        g.send('mdown 0 0'); g.wait(1); g.send('mup 0 0'); g.wait(1)
    def press(*names):
        for n in names: click(*AT[n])
    def typed(text): g.tap(KEY_A, CMD); g.send('type ' + text); g.wait(1)
    def until(test, limit=8):
        end = time.time() + limit
        while not (ok := test()) and time.time() < end: g.wait(2)
        return ok
    def options():
        if g.screen() != PAUSE: g.tap(ESC); g.wait(1)
        click(266, (H - 166) // 4 + 131)
        check('World Options opens on the server', g.screen() not in (0, PAUSE), g.screen())
        return g.screen()
    def difficulty(): return ' '.join(s.command('difficulty')).lower()
    def rule(name): return ' '.join(s.command('gamerule minecraft:' + name)).split()[-1].rstrip('.')
    def rules():
        press('rules'); g.wait(10)
        check('the rules open', g.screen() not in (0, PAUSE, own), g.screen())
    def find(name): click(W // 2, 24); typed(name)
    def shot(name): g.send('shot %s/%s.bmp' % (OUT, name)); g.wait(1)

    # a guest
    own = options()
    shot('guest')
    press('difficulty', 'apply'); g.wait(5)
    check('a guest cannot change the difficulty', 'normal' in difficulty() and g.screen() == own, (difficulty(), g.screen()))
    press('rules')
    check('nor open the rules', g.screen() == own, g.screen())
    press('restrictions')
    check('the restrictions are for everybody', g.screen() not in (own, PAUSE), g.screen())
    g.tap(ESC)
    check('and go back', g.screen() == own, g.screen())
    # an operator, while the screen is open
    s.command('op ' + ME); g.wait(20)
    check('it stays open', g.screen() == own, g.screen())
    shot('operator')
    press('difficulty', 'apply')
    check('Apply closes it', g.screen() == PAUSE, g.screen())
    check('the server is on hard', until(lambda: 'hard' in difficulty()), difficulty())
    # the rules
    options(); rules(); shot('rules')
    before = {n: rule(n) for n in ('pvp', 'keep_inventory', 'random_tick_speed', 'spawn_mobs', 'max_entity_cramming')}
    find('keep_inventory'); click(298, 75)
    find('random_tick_speed'); click(298, 75); typed('7')
    shot('number'); press('apply')                                  # Done is where Apply is
    check('Done goes back to the options', g.screen() == own, g.screen())
    want = dict(before, keep_inventory='true', random_tick_speed='7')
    now = lambda: {n: rule(n) for n in before}
    check('the server has these two and no others', until(lambda: now() == want), (before, now()))
    s.command('gamerule minecraft:pvp false'); s.command('gamerule minecraft:max_entity_cramming 31')
    rules(); find('pvp'); shot('pvp'); click(298, 75); press('apply'); g.wait(5)
    check('what it had changed itself was shown: a click turns it on again', until(lambda: rule('pvp') == 'true'), rule('pvp'))
    check('and the other is still its own', rule('max_entity_cramming') == '31', rule('max_entity_cramming'))
    rules(); find('keep_inventory'); click(298, 75); g.tap(ESC); g.wait(1)
    check('Escape asks', g.screen() not in (own, PAUSE), g.screen())
    shot('ask'); click(135, H // 2 + 34)
    check('Yes leads back', g.screen() == own, g.screen())
    g.wait(5)
    check('what is dropped is not sent', rule('keep_inventory') == 'true', rule('keep_inventory'))
    # the right is lost
    if g.screen() != own: g.tap(ESC); g.wait(1)
    rules(); s.command('deop ' + ME)
    check('without the right everything closes', until(lambda: g.screen() == PAUSE), g.screen())
    s.command('op ' + ME); g.wait(20)
    # the server's difficulty, then the lock
    options(); s.command('difficulty easy'); g.wait(10); shot('easy')
    press('difficulty', 'apply')
    check('one further than what the server said: normal', until(lambda: 'normal' in difficulty()), difficulty())
    options(); press('lock', 'apply'); shot('question')
    check('the lock is asked about', g.screen() == own, g.screen())
    click(155, H // 2 + 34)
    check('Yes closes it', g.screen() == PAUSE, g.screen())
    def locked():
        s.command('save-all flush')
        d = plain(nbtfile.read(gzip.open(next((s.dir / 'server').rglob('level.dat'))).read()))
        return d.get('Data', d)['difficulty_settings']
    check('the server is locked', until(lambda: locked()['locked'] == 1), locked())
    options(); press('difficulty', 'apply'); g.wait(5); shot('locked')
    check('and nobody changes it any more', 'normal' in difficulty() and g.screen() == own, (difficulty(), g.screen()))


def main():
    shutil.rmtree(OUT, ignore_errors=True)
    (OUT / 'home/saves').mkdir(parents=True)
    s = Server(os.environ.get('MP_NAME', 'server')); s.attach()
    g = Game(str(OUT), str(OUT / 'home/saves/Own'), '--seed', '7', '--radius', '4', size=(W * 2, H * 2))
    try:
        g.ready(); g.wait(5)
        g.send('connect 127.0.0.1:' + os.environ['MP_PORT'])
        while (a := g.readline(90)) != 'connected':
            if a.startswith('not connected'): raise SystemExit('FAIL ' + a)
        g.wait(20)
        play(g, s)
    except Exception:
        traceback.print_exc(); bad.append('it did not end')
    finally:
        g.p.kill(); g.p.wait()
        shutil.rmtree(OUT / 'home', ignore_errors=True)
    print('%d failures' % len(bad))
    sys.exit(bool(bad))


if __name__ == '__main__':
    main()
