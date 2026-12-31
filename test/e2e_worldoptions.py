"""World Options with the mouse and the keys in the real test build: every setting is in the world and in its file afterwards and
when it is opened again, what is cancelled is not; the lock and peaceful stay with their world; the world opened to the local
network takes a guest (on 127.0.0.1 only) with the mode chosen, moves to another port, and closes.
usage: e2e_worldoptions.py OUTDIR     exit 0 when every check passed (the worlds are deleted then)"""
import gzip, os, shutil, subprocess, sys, threading, time, traceback
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import nbtfile
import e2e_serve as V

OUT = os.path.abspath(sys.argv[1])
SAVES = os.path.join(OUT, 'home/saves')
CMD, KEY_A, RETURN = 2, 0, 36
TITLE, WORLDS, CREATE, PAUSE = 1, 2, 3, 19                          # SC_* of ui.inc
W, H = 427, 300                                                     # GUI pixels at scale 2: so high that no row is out of sight
AT = dict(mode=(100, 72), own=(100, 96), commands=(100, 120), difficulty=(250, 120), lock=(357, 120), rules=(100, 144),
          lan=(100, 209), port=(292, 209), guests=(100, 233), force=(292, 233), apply=(130, H - 17), cancel=(292, H - 17))
bad = []


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)
def plain(v):
    if isinstance(v, tuple): v = v[1]
    if isinstance(v, dict): return {n: plain(x) for n, x in v.items()}
    return [plain(x) for x in v] if isinstance(v, list) else v
def level(folder):
    d = plain(nbtfile.read(gzip.open(os.path.join(SAVES, folder, 'level.dat')).read()))
    d = d.get('Data', d)
    s = d['difficulty_settings']
    return dict(mode=d['GameType'], commands=d['allowCommands'], difficulty=s['difficulty'], locked=s['locked'])


def play(g):
    def click(x, y):
        g.send('mouse %d %d' % (x * 2, y * 2)); g.wait(1)
        g.send('mdown 0 0'); g.wait(1); g.send('mup 0 0'); g.wait(1)
    def typed(text): g.tap(KEY_A, CMD); g.send('type ' + text); g.wait(1)
    def pause():
        if g.screen() != PAUSE: g.tap(ESC); g.wait(1)
        check('the pause menu', g.screen() == PAUSE, g.screen())
    def options():
        pause(); click(266, (H - 166) // 4 + 131)
        check('World Options opens', g.screen() not in (0, PAUSE), g.screen())
    def press(*names):
        for n in names: click(*AT[n])
    def leave():
        pause(); click(207, (H - 166) // 4 + 156); g.wait(3)
        check('at the title', g.screen() == TITLE, g.screen())
    def reopen():
        click(W // 2, H // 4 + 58); click(W // 2, 60); click(W // 2 - 80, H - 42)
        g.ready(); g.wait(5); check('the world opens again', g.screen() == 0, g.screen())
    def level_now(): g.send('save'); g.wait(2); return level(FOLDER)
    def rule(name):
        level_now(); d = nbtfile.read(gzip.open(os.path.join(SAVES, FOLDER, 'data/minecraft/game_rules.dat')).read())
        return plain(d)['data']['minecraft:' + name]
    def give(want):
        n = g.count('apple'); g.send('chat /give @s minecraft:apple 1'); g.wait(3)
        check('commands %s' % ('work' if want else 'are refused'), (g.count('apple') == n + 1) == want, g.inv())
    def ports():
        r = subprocess.run(['lsof', '-nP', '-a', '-p', str(g.p.pid), '-iTCP', '-sTCP:LISTEN', '-Fn'], capture_output=True, text=True).stdout
        return [l[1:] for l in r.splitlines() if l.startswith('n')]
    def joins(port, name):
        """a guest comes while the game goes on: the mode it is told"""
        r = {}
        def run():
            try:
                c = r['c'] = V.Guest(V.Port(port), name)
                p = V.Reader(c.wait('login', 1, 20)); p.take(5)
                for i in range(p.varint()): p.take(p.varint())
                for i in range(3): p.varint()
                p.take(3); p.varint(); p.take(p.varint())
                r['mode'] = p.varint()
            except Exception as e: r['mode'] = repr(e)
        t = threading.Thread(target=run, daemon=True); t.start(); end = time.time() + 25
        while t.is_alive() and time.time() < end: g.wait(1); time.sleep(.02)
        return r.get('mode')

    global FOLDER
    FOLDER = 'First'
    g.ready(); g.wait(3)
    g.send('chat /gamemode creative'); g.wait(2)
    print('-- a creative world loses its commands and gets them back')
    first = level_now(); print('   ', first)
    options(); g.shot('options')
    if not first['commands']: press('commands', 'apply'); options()
    press('own', 'commands', 'apply')
    check('Apply goes back', g.screen() == PAUSE, g.screen())
    g.tap(ESC); g.wait(1); give(False)
    now = level_now(); check('still creative, no commands', now == dict(first, commands=0), now)
    options(); press('commands', 'cancel'); g.tap(ESC); g.wait(1); give(False)
    options(); press('commands', 'apply'); g.tap(ESC); g.wait(1); give(True)
    print('-- the game rules of the world')
    options(); here = g.screen(); press('rules'); rules = g.screen(); check('the rules open', rules not in (0, PAUSE, here), rules)
    click(W // 2, 24); typed('keep_inventory'); click(298, 75); g.shot('rules'); g.tap(ESC); g.wait(1)
    check('a question before the change is lost', g.screen() not in (0, here, rules), g.screen()); g.shot('dropped')
    click(135, H // 2 + 34); check('Yes leads back to World Options', g.screen() == here, g.screen())
    check('nothing has changed', rule('keep_inventory') == 0, rule('keep_inventory'))
    press('rules'); click(W // 2, 24); typed('keep_inventory'); click(298, 75); click(130, H - 17)
    check('Done leads back too', g.screen() == here, g.screen()); g.tap(ESC); g.wait(1)
    check('and the world has it', rule('keep_inventory') == 1, rule('keep_inventory')); g.tap(ESC); g.wait(1)
    print('-- everything at once, and the lock')
    options(); press('mode', 'mode', 'mode', 'own', 'difficulty', 'lock', 'apply')
    g.shot('question')
    check('nothing is applied before the question', level_now()['difficulty'] == first['difficulty'], level_now())
    click(290, H // 2 + 34); press('apply'); click(155, H // 2 + 34)
    check('Yes applies', g.screen() == PAUSE, g.screen())
    options(); g.shot('locked'); press('difficulty', 'lock')
    g.tap(ESC); g.wait(1)
    check('Escape goes back', g.screen() == PAUSE, g.screen())
    leave(); want = dict(mode=1, commands=1, difficulty='hard', locked=1)      # the player's own mode: save.rs writes it as the world's, too
    check('the file has it', level('First') == want, level('First'))
    reopen(); options(); g.shot('again')
    print('-- open to the local network')
    check('nothing listens yet', ports() == [], ports())
    press('lan'); g.shot('lan'); press('apply'); g.wait(2)
    p = ports(); check('it listens on this machine only', len(p) == 1 and p[0].startswith('127.0.0.1:'), p)
    g.tap(ESC); g.wait(1); g.shot('said')
    if p:
        old = int(p[0].split(':')[1])
        m = joins(old, 'Anna'); check('a guest gets the mode of the world', m == 1, m)
        options(); g.shot('open'); press('mode', 'port'); typed(str(old + 1 if old < 65535 else old - 1)); press('apply'); g.wait(2)
        p = ports(); check('on another port', p == ['127.0.0.1:%d' % (old + 1 if old < 65535 else old - 1)], p)
        g.tap(ESC); g.wait(1); g.shot('moved')
        m = joins(int(p[0].split(':')[1]), 'Bert'); check('the next guest gets the new mode', m == 2, m)
        options(); press('lan', 'apply'); g.wait(2)
        check('closed', ports() == [], ports()); g.tap(ESC); g.wait(1); g.shot('closed')
    leave(); check('the file is as it was', level('First') == want, level('First'))
    print('-- another world has no lock, and stays peaceful')
    FOLDER = 'Calm'
    click(W // 2, H // 4 + 58); click(W // 2 + 80, H - 42)
    check('the create screen', g.screen() == CREATE, g.screen())
    typed(FOLDER); click(130, H - 17); g.ready(); g.wait(5)
    options(); g.shot('calm')
    press('difficulty', 'difficulty', 'apply'); leave()
    calm = level(FOLDER); check('peaceful and not locked', (calm['difficulty'], calm['locked']) == ('peaceful', 0), calm)
    reopen(); g.wait(20); leave(); check('peaceful after a second visit', level(FOLDER) == calm, level(FOLDER))
    check('the script ends cleanly', g.quit() == 0)


shutil.rmtree(OUT, ignore_errors=True)
os.makedirs(SAVES)
g = Game(OUT, os.path.join(SAVES, 'First'), '--seed', '7', '--radius', '4', size=(854, 600), name='options')
try:
    play(g)
except Exception:
    traceback.print_exc(); bad.append('the script')
finally:
    if g.p.poll() is None: g.kill()
if not bad:
    shutil.rmtree(os.path.join(OUT, 'home'))
print('%d failed' % len(bad))
sys.exit(1 if bad else 0)
