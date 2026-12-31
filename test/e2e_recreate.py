"""Re-Create in the real test build, with the mouse: the new world has the name, seed, mode, difficulty, commands and game rules of
the old one though nobody opened Game Rules; Create New World after a Cancel starts from the defaults; a world that cannot be read
is said to be so. The buttons are pressed where Horizon draws them (title/preset_buttons.rs, title/create_world.rs).
usage: e2e_recreate.py OUTDIR     exit 0 when every check passed (the worlds are deleted then)"""
import gzip, os, shutil, sys, time, traceback
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
from nbtsmall import B, I, L, dat, gen, FLAT
import nbtfile

OUT = os.path.abspath(sys.argv[1]); SAVES = os.path.join(OUT, 'home', 'saves')
TITLE, WORLDS, CREATE, PAUSE = 1, 2, 3, 19           # SC_* of ui.inc
bad, G = [], None


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (str(seen)[:500],)), flush=True)
    if not ok: bad.append(name)
def gui():
    s = G.gui_scale(); return -(-G.size[0] // s), -(-G.size[1] // s)
def click(x, y):
    s = G.gui_scale(); G.send('mouse %d %d' % (x * s, y * s)); G.wait(1); G.send('mdown 0 0'); G.wait(1); G.send('mup 0 0'); G.wait(1)
def row(n): click(gui()[0] // 2 + 20, 49 + 4 + 36 * n + 14)
def recreate(): w, h = gui(); click(w // 2 + 4 + 35, h - 18)
def new(): w, h = gui(); click(w // 2 + 4 + 75, h - 42)
def foot(x): w, h = gui(); click((w - 308) // 2 + x + 75, h - 17)
def create(): foot(0); G.ready(); G.wait(5); check('the world opens', G.screen() == 0, G.screen())
def cancel(): foot(158); check('Cancel leads to the list', G.screen() == WORLDS, G.screen())
def tab(n):
    w = gui()[0]; all_ = min(w, 400) - 28; one = (all_ // 3 + 1) & ~1; click((((w - all_) // 2 + 1) & ~1) + one * n + one // 2, 12)
def worlds():
    G.tap(ESC); G.wait(1); w, h = gui(); check('the pause menu', G.screen() == PAUSE, G.screen()); click(w // 2, (h - 166) // 4 + 156); G.wait(3)
    check('at the title', G.screen() == TITLE, G.screen()); click(w // 2, h // 4 + 58); check('the worlds', G.screen() == WORLDS, G.screen())
def plain(v):
    if isinstance(v, tuple): v = v[1]
    if isinstance(v, dict): return {n: plain(x) for n, x in v.items()}
    return [plain(x) for x in v] if isinstance(v, list) else v
def read(world, file):
    d = plain(nbtfile.read(gzip.open(os.path.join(SAVES, world, file)).read())); return d.get('Data', d.get('data', d))
def level(world):
    d = read(world, 'level.dat'); s = d['difficulty_settings']
    return dict(name=d['LevelName'], mode=d['GameType'], commands=d['allowCommands'], difficulty=s['difficulty'], hardcore=s['hardcore'], seed=read(world, 'data/minecraft/world_gen_settings.dat')['seed'])
def rules(world): return read(world, 'data/minecraft/game_rules.dat')
def source(folder, name, later, mode, commands, difficulty, hardcore, seed, dims, saved):
    p = os.path.join(SAVES, folder)
    dat(p + '/level.dat', {'Data': {'version': I(19133), 'LevelName': name, 'GameType': I(mode), 'allowCommands': B(commands), 'LastPlayed': L(int(time.time() * 1000) + later * 3600000),
                                    'difficulty_settings': {'difficulty': difficulty, 'hardcore': B(hardcore), 'locked': B(0)}}})
    dat(p + '/data/minecraft/world_gen_settings.dat', {'data': {'seed': L(seed), 'generate_structures': B(0), 'bonus_chest': B(1), 'dimensions': dims}, 'DataVersion': I(5141)})
    dat(p + '/data/minecraft/game_rules.dat', {'data': saved, 'DataVersion': I(5141)})
def files(world):
    root = os.path.join(SAVES, world); return {os.path.relpath(os.path.join(d, f), root): open(os.path.join(d, f), 'rb').read() for d, _, fs in os.walk(root) for f in fs}


def play():
    global G
    shutil.rmtree(OUT, ignore_errors=True); os.makedirs(SAVES)
    source('Alt', 'Alte Welt', 30, 0, 1, 'hard', 0, -123456789012, gen(), {'minecraft:keep_inventory': B(1), 'minecraft:random_tick_speed': I(40)})
    source('Hart', 'Hart', 20, 0, 0, 'easy', 1, 77, gen('minecraft:amplified'), {'minecraft:fall_damage': B(0)})
    source('Kaputt', 'Kaputt', 10, 1, 1, 'normal', 0, 5, FLAT, {})
    was = files('Alt')
    G = Game(OUT, os.path.join(SAVES, 'Start'), '--seed', '7', name='recreate'); G.ready(); G.wait(3); worlds()

    print('-- a world again')
    row(0); recreate(); check('Create New World opens', G.screen() == CREATE, G.screen()); G.shot('game')
    tab(1); G.shot('world'); tab(2); G.shot('more'); tab(0); create()
    G.send('save'); G.wait(3); new_ = [d for d in os.listdir(SAVES) if d not in ('Alt', 'Hart', 'Kaputt', 'Start')]
    check('one new folder, named after the world', new_ == ['Alte Welt'], new_)
    have = level(new_[0]); want = dict(name='Alte Welt', mode=0, commands=1, difficulty='hard', hardcore=0, seed=-123456789012); check('its level.dat', have == want, have)
    r = rules(new_[0]); start = rules('Start')
    check('its rules, with Game Rules never opened', {k: v for k, v in r.items() if v != start.get(k)} == {'minecraft:keep_inventory': 1, 'minecraft:random_tick_speed': 40}, {k: v for k, v in r.items() if v != start.get(k)})
    check('the old one is untouched', files('Alt') == was)

    print('-- one that cannot be read')
    worlds(); open(os.path.join(SAVES, 'Kaputt', 'level.dat'), 'wb').write(b'nothing')
    row(2); recreate(); check('the screen that says so', G.screen() not in (WORLDS, CREATE, TITLE, 0), G.screen()); G.shot('alert')
    G.tap(ESC); G.wait(1); check('and back', G.screen() == WORLDS, G.screen())

    print('-- cancelled')
    row(1); recreate(); check('Create New World opens', G.screen() == CREATE, G.screen()); G.shot('hard_game'); tab(1); G.shot('hard_world'); cancel()
    new(); G.wait(3); check('Create New World', G.screen() == CREATE, G.screen()); G.shot('fresh'); tab(1); G.shot('fresh_world'); create(); G.send('save'); G.wait(3)
    new_ = [d for d in os.listdir(SAVES) if d not in ('Alt', 'Hart', 'Kaputt', 'Start', 'Alte Welt')]; check('one more folder', len(new_) == 1, new_)
    have = level(new_[0]); seed = have.pop('seed'); have.pop('name'); check('the defaults again', have == dict(mode=0, commands=0, difficulty='normal', hardcore=0), have)
    check('a seed of its own', seed not in (77, -123456789012, 0), seed); check('and the default rules', rules(new_[0]) == start, new_)

    print('-- hardcore')
    before = set(os.listdir(SAVES)); worlds(); row(0); row(1); recreate(); check('Create New World opens', G.screen() == CREATE, G.screen()); create(); G.send('save'); G.wait(3)
    new_ = sorted(set(os.listdir(SAVES)) - before); check('named after a world that is there: a number', new_ == ['Hart (1)'], new_)
    have = level(new_[0]); check('hardcore, hard, no commands', have == dict(name='Hart', mode=0, commands=0, difficulty='hard', hardcore=1, seed=77), have)
    check('no fall damage', rules(new_[0]).get('minecraft:fall_damage') == 0)
    check('it quits cleanly', G.quit() == 0)


try: play()
except Exception: traceback.print_exc(); bad.append('the script')
finally:
    if G and G.p.poll() is None: G.kill()
print('recreate: %s' % ('%d failed' % len(bad) if bad else 'all passed'))
if not bad: shutil.rmtree(os.path.join(OUT, 'home'), ignore_errors=True)
sys.exit(bool(bad))
