"""The menus of the real test build, with keys and the mouse only: a world with a name, a mode and a seed, play, Esc,
Save and Quit, open it again, and dragging stacks in the inventory. Run by e2e_menus.sh.
Buttons are pressed where Horizon draws them (title/preset_buttons.rs, title/create_world.rs, title.rs,
game/interface/screens.rs), so a button in another place fails too.
usage: e2e_menus.py OUTDIR     exit 0 when every check passed"""
import glob, gzip, os, shutil, struct, sys, traceback
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *

OUT = os.path.abspath(sys.argv[1])
SAVES = os.path.join(OUT, 'home/saves')
CMD, KEY_A = 2, 0                       # IM_CMD of contract.inc; the A key
TITLE, WORLDS, CREATE, PAUSE, CONTAINER, CREATIVE = 1, 2, 3, 19, 22, 23     # SC_* of ui.inc
bad = []
G = None


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok:
        bad.append(name)
    return ok


def nbt(path):
    """A gzip NBT file as dicts and lists"""
    d, at = gzip.open(path).read(), 0
    def take(f):
        nonlocal at
        v = struct.unpack_from('>' + f, d, at); at += struct.calcsize('>' + f)
        return v[0]
    def text():
        nonlocal at
        n = take('H'); at += n
        return d[at - n:at].decode()
    def val(t):
        if t < 7: return take(' bhiqfd'[t])
        if t in (7, 11, 12): return [take({7: 'b', 11: 'i', 12: 'q'}[t]) for _ in range(take('i'))]
        if t == 8: return text()
        if t == 9:
            k = take('b')
            return [val(k) for _ in range(take('i'))]
        r = {}
        while (k := take('b')):
            n = text(); r[n] = val(k)
        return r
    t = take('b'); text()
    return val(t)


def level(folder): return nbt(os.path.join(SAVES, folder, 'level.dat'))['Data']
def generator(folder): return nbt(os.path.join(SAVES, folder, 'data/minecraft/world_gen_settings.dat'))['data']


def java_hash(s):
    h = 0
    for c in s:
        h = (h * 31 + ord(c)) & 0xffffffff
    return h - (1 << 32) if h >> 31 else h


# ---- the places of buttons, in GUI pixels: x, y, width
def gui():
    s = G.gui_scale()
    return -(-G.size[0] // s), -(-G.size[1] // s)
def button(place):
    w, h = gui()
    cx, y = w // 2, h // 4 + 48
    gx, gy = (w - 210) // 2, 24 + int((h - 57 - 117) / 6)           # GridLayoutTab, Game
    wx, foot = (w - 310) // 2, (w - 308) // 2                       # World; the footer
    px, py = (w - 212) // 2, (h - 166) // 4
    tw = min(w, 400) - 28
    tx, each = -(-((w - tw) // 2) // 2) * 2, -(-(tw // 3) // 2) * 2  # MenuTabBar
    return {'singleplayer': (cx - 100, y, 200), 'multiplayer': (cx - 100, y + 24, 200),
            'play': (cx - 154, h - 52, 150), 'new': (cx + 4, h - 52, 150), 'back': (cx + 83, h - 28, 71),
            'name': (gx + 1, gy + 13, 208), 'mode': (gx, gy + 41, 210), 'difficulty': (gx, gy + 69, 210),
            'cheats': (gx, gy + 97, 210), 'type': (wx, gy, 150), 'seed': (wx, gy + 41, 308),
            'structures': (wx + 266, gy + 73, 44), 'chest': (wx + 266, gy + 97, 44),
            'create': (foot, h - 27, 150), 'cancel': (foot + 158, h - 27, 150),
            'game tab': (tx, 2, each), 'world tab': (tx + each, 2, each), 'more tab': (tx + 2 * each, 2, each),
            'resume': (px + 4, py + 50, 204), 'save and quit': (px + 4, py + 146, 204)}[place]
def move(x, y):
    s = G.gui_scale()
    G.send('mouse %d %d' % (x * s, y * s)); G.wait(1)
def press(place, times=1):
    x, y, w = button(place)
    move(x + w // 2, y + 10)
    for _ in range(times):
        G.send('mdown 0 0'); G.wait(1)
        G.send('mup 0 0'); G.wait(1)
def row(n):
    """A world in the list: LIST_TOP 49, rows of 36; right of its picture"""
    move(gui()[0] // 2 + 20, 49 + 4 + 36 * n + 14)
    G.send('mdown 0 0'); G.wait(1); G.send('mup 0 0'); G.wait(1)


def typed(text):
    """As far as `type` can: it takes one word, so spaces come by themselves"""
    G.send('type ' + text); G.wait(1)


def folders(): return sorted(os.path.basename(os.path.dirname(p)) for p in glob.glob(SAVES + '/*/level.dat'))


def to_title(what):
    G.tap(ESC)
    check('%s: Escape opens the game menu' % what, G.screen() == PAUSE, G.screen())
    press('save and quit'); G.wait(3)
    check('%s: Save and Quit leads to the title' % what, G.screen() == TITLE, G.screen())


def new_world(name, seed, modes, picture):
    """From the title to the first tick in the new world"""
    press('singleplayer')
    if G.screen() == WORLDS:
        press('new')
    check('%s: the create screen opens' % name, G.screen() == CREATE, G.screen())
    G.tap(KEY_A, CMD); typed(name)                                  # the name box has the keyboard from the start
    press('mode', modes)
    G.shot(picture + '_1')
    press('world tab'); press('seed'); typed(seed)
    G.shot(picture + '_2')
    press('create')
    ms = G.ready(); G.wait(5)
    check('%s: the world opens' % name, G.screen() == 0, G.screen())
    return ms


def play():
    global G
    shutil.rmtree(OUT, ignore_errors=True)
    os.makedirs(SAVES)
    print('-- to the title')
    G = Game(OUT, os.path.join(SAVES, 'First'), '--seed', '7', name='menus')
    G.ready(); G.wait(3)
    to_title('the first world')
    G.shot('title')

    print('-- a creative world from a word')
    new_world('Kate.s_World', 'Herobrine', 2, 'creative')
    check('its folder is named as vanilla names it', folders() == ['First', 'Kate_s_World'], folders())
    at = G.pos()
    G.tap(KEY_E); G.wait(1)
    check('E opens the creative inventory', G.screen() == CREATIVE, G.screen())
    G.tap(KEY_E); G.wait(1)
    check('E closes it', G.screen() == 0, G.screen())
    first = G.ask('hash')
    to_title('creative')
    d, g = level('Kate_s_World'), generator('Kate_s_World')
    check('level.dat has the name as typed', d['LevelName'] == 'Kate.s_World', d['LevelName'])
    check('level.dat has Creative', d['GameType'] == 1, d['GameType'])
    check('Creative allows cheats by itself', d['allowCommands'] == 1, d['allowCommands'])
    check('the seed is the hash of the word', g['seed'] == java_hash('Herobrine'), (g['seed'], java_hash('Herobrine')))
    check('structures are on, the bonus chest off', (g['generate_structures'], g['bonus_chest']) == (1, 0), g)

    print('-- back into it')
    press('singleplayer')
    check('Singleplayer shows the worlds', G.screen() == WORLDS, G.screen())
    G.shot('worlds')
    row(0)                                                          # the last one played is on top
    check('a click selects a world and opens nothing', G.screen() == WORLDS, G.screen())
    press('play'); G.ready(); G.wait(2)
    check('Play opens it', G.screen() == 0, G.screen())
    again = G.pos()
    check('the player stands where they left', max(abs(a - b) for a, b in zip(at, again)) < 0.01, (at, again))
    check('it is the same world', G.ask('hash') == first, (first, G.ask('hash')))
    to_title('creative again')

    print('-- a survival world from a number')
    new_world('Drag', '42', 0, 'survival')
    check('the third folder is there', folders() == ['Drag', 'First', 'Kate_s_World'], folders())
    drag()
    kept = G.inv()
    to_title('survival')
    d, g = level('Drag'), generator('Drag')
    check('level.dat has Survival without cheats, normal',
          (d['GameType'], d['allowCommands'], d['difficulty_settings']['difficulty'], d['difficulty_settings']['hardcore'])
          == (0, 0, 'normal', 0), d)
    check('a number is the seed itself', g['seed'] == 42, g['seed'])
    press('singleplayer'); row(0); row(0)                           # the second click on a selected world plays it
    G.ready(); G.wait(2)
    check('a second click on the world opens it', G.screen() == 0, G.screen())
    check('the inventory came back', G.inv() == kept, (kept, G.inv()))
    to_title('survival again')

    print('-- a hardcore world')
    new_world('Hard', '-5', 1, 'hardcore')
    to_title('hardcore')
    d, g = level('Hard'), generator('Hard')
    check('level.dat has Hardcore: Survival, hard, no cheats',
          (d['GameType'], d['allowCommands'], d['difficulty_settings']['difficulty'], d['difficulty_settings']['hardcore'])
          == (0, 0, 'hard', 1), d)
    check('a negative number is the seed', g['seed'] == -5, g['seed'])
    check('the script ends cleanly', G.quit() == 0)


# ---- the inventory. Slots are the menu's: 9-35 the bag, 36-44 the hotbar
def over(slot): G.point('inventory', slot)
def down(b=0, mods=0): G.send('mdown %d %d' % (b, mods)); G.wait(1)
def up(b=0, mods=0): G.send('mup %d %d' % (b, mods)); G.wait(1)
def click(slot, b=0, mods=0): over(slot); down(b, mods); up(b, mods)
def bag():
    m = G.menu()
    return m['carried'][1], {k: v[:2] for k, v in m['slots'].items() if k > 8}
def dragged(slots, b):
    over(slots[0]); down(b)
    for s in slots[1:]:
        over(s)
    up(b)


def drag():
    print('-- dragging')
    G.send('give minecraft:cobblestone 64'); G.send('give minecraft:oak_planks 10'); G.wait(1)
    G.tap(KEY_E); G.wait(1)
    check('E opens the inventory', G.screen() == CONTAINER, G.screen())
    C, P = 'cobblestone', 'oak_planks'
    n, s = bag()
    check('two stacks in the hotbar', (n, s) == (0, {36: (C, 64), 37: (P, 10)}), (n, s))
    click(36)
    n, s = bag()
    check('a click takes the stack', (n, s) == (64, {37: (P, 10)}), (n, s))
    dragged([9, 10, 11], 0)
    G.shot('dragged')
    n, s = bag()
    check('left drag over three slots: 21 each, one stays on the cursor',
          (n, s) == (1, {9: (C, 21), 10: (C, 21), 11: (C, 21), 37: (P, 10)}), (n, s))
    click(9)
    click(9, 1)
    n, s = bag()
    check('right click takes the bigger half', (n, s.get(9)) == (11, (C, 11)), (n, s))
    dragged([18, 19, 20, 21], 1)
    n, s = bag()
    check('right drag over four slots: one each', (n, [s.get(i) for i in range(18, 22)]) == (7, [(C, 1)] * 4), (n, s))
    dragged([18, 10, 37, 22], 0)                                    # 37 has planks and is left out
    n, s = bag()
    check('a drag fills up its own kind and leaves out another',
          (n, s.get(18), s.get(10), s.get(37), s.get(22)) == (1, (C, 3), (C, 23), (P, 10), (C, 2)), (n, s))
    over(23); down(); up(); down(); up()                            # the second press within 250 ms
    n, s = bag()
    check('a double click gathers the whole kind', (n, s) == (64, {37: (P, 10)}), (n, s))
    click(37)
    n, s = bag()
    check('a click on another kind changes places', (n, s) == (10, {37: (C, 64)}), (n, s))
    click(44)
    click(37, 0, SHIFT)
    n, s = bag()
    check('Shift and a click sends the stack to the bag', (n, s) == (0, {9: (C, 64), 44: (P, 10)}), (n, s))
    over(9); G.tap(DIGITS[2])
    n, s = bag()
    check('3 over a stack puts it in the third slot', (n, s) == (0, {38: (C, 64), 44: (P, 10)}), (n, s))
    over(38); G.tap(KEY_Q)
    n, s = bag()
    check('Q over a stack drops one', (n, s) == (0, {38: (C, 63), 44: (P, 10)}), (n, s))
    click(44)
    move(5, 5); down(1); up(1)
    n, s = bag()
    check('a right click outside drops one', (n, s) == (9, {38: (C, 63)}), (n, s))
    down(); up()
    n, s = bag()
    check('a left click outside drops the rest', (n, s) == (0, {38: (C, 63)}), (n, s))
    x, _, z = G.pos()                                 # a new world has loose items of its own, further off
    items = [e for e in G.ents('item') if abs(e['pos'][0] - x) < 12 and abs(e['pos'][2] - z) < 12]
    check('three stacks lie in the world', len(items) == 3, items)
    click(38)
    G.tap(ESC); G.wait(1)
    check('Escape closes it', G.screen() == 0, G.screen())
    check('what was on the cursor goes back', G.count(C) >= 63, G.inv())
    G.wait(60)                                                      # what was dropped may be picked up again


try:
    play()
except Exception as e:
    traceback.print_exc()
    bad.append('the script broke off: %s' % e)
finally:
    if G:
        G.kill()
print('menus: %s' % ('all passed' if not bad else '%d failed: %s' % (len(bad), '; '.join(bad))))
sys.exit(1 if bad else 0)
