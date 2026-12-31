"""The inventory of an animal in the game itself, with the mouse and keys of a player: a horse in a world of our own, then a horse, a donkey with a
chest, a llama, a nautilus and a chest boat on a real local server. At the end the list of languages. src/mountmenu.s, src/screens.s, src/language.s.

    E2E_BIN=... tools/mpserver/start.sh --name book --seed 5 --distance 6 -- python3 -B test/e2e_horse.py [OUTDIR]

Everything stays on 127.0.0.1 and in OUTDIR (build/e2e_horse). A world that passed is deleted."""
import os, pathlib, shutil, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT / 'tools/mpserver'), str(ROOT / 'test')]
from server import Server
from e2e_play import Game, ESC, KEY_E, RIGHT, SNEAK, SHIFT

OUT = pathlib.Path(sys.argv[1]).resolve() if sys.argv[1:] else ROOT / 'build/e2e_horse'
assert 'build' in OUT.parts                                 # it is emptied first
ME = 'Player'
TITLE, BOX, LANG = 1, 22, 27                                # SC_* of ui.inc
MOUNT = 22                                                  # MK_* of parity.inc
X, Y, Z = 4, 150, 5                                         # where the animal stands, the player 2.5 in front of it
LEFT, TOP = (427 - 176) // 2, (240 - 166) // 2
bad = []


def check(what, ok, more=''):
    print(('ok   ' if ok else 'FAIL ') + what + ('' if ok else f'   seen: {more}'), flush=True)
    if not ok: bad.append(what)


class Part:
    def __init__(self, where, g, cmd, wait):
        self.where, self.g, self.wait, self.server = where, g, wait, where == 'server'
        self.cmd = cmd
    def ok(self, what, ok, more=''): check(f'{self.where}: {what}', ok, more)
    def me(self, line, *a):
        self.cmd(line.replace('@me', ME if self.server else '@s')); self.g.wait(self.wait)
    def press(self, x, y, button=0, mods=0):
        self.g.send(f'mouse {(LEFT + x + 8) * 2} {(TOP + y + 8) * 2}'); self.g.wait(1)
        self.g.send(f'mdown {button} {mods}'); self.g.wait(1); self.g.send(f'mup {button} {mods}'); self.g.wait(self.wait)
    def bar(self, n, **k): self.press(8 + 18 * n, 142, **k)
    def fresh(self):
        self.g.input(0)
        if self.g.screen(): self.g.tap(ESC); self.g.wait(2)
        self.me('kill @e[type=!player]'); self.g.wait(25)
        self.me('kill @e[type=item]'); self.me('clear @me'); self.me(f'tp @me {X}.5 {Y} {Z - 2}.5'); self.g.wait(self.wait)
    def animal(self, kind, nbt=''):
        self.fresh(); self.me(f'summon minecraft:{kind} {X}.5 {Y} {Z}.5 {{Tame:1b,NoAI:1b,PersistenceRequired:1b{nbt}}}'); self.g.wait(self.wait)
    def use(self, sneak=True, up=.7):
        g = self.g
        g.aim(X + .5, Y + up, Z + .5); g.wait(2)
        if sneak: g.input(SNEAK); g.wait(3)
        g.click(RIGHT); g.input(0); g.wait(self.wait)
    def slot(self, n): return self.g.menu()['slots'].get(n, ('air', 0, 0))[:2]
    def is_open(self): m = self.g.menu(); return m['open'] == 1 and m['kind'] == MOUNT and self.g.screen() == BOX
    def close(self): self.g.tap(ESC); self.g.wait(self.wait)


def horse(p):
    g = p.g
    p.me('gamemode survival @me')
    p.animal('horse'); p.me('give @me minecraft:saddle'); p.me('give @me minecraft:diamond_horse_armor'); p.me('give @me minecraft:apple 5')
    p.use(); p.ok('sneaking and a click open its inventory', p.is_open(), (g.screen(), g.menu()))
    g.shot(p.where + '_horse_empty')
    p.bar(0, mods=SHIFT); p.ok('Shift puts the saddle on', p.slot(0) == ('saddle', 1), g.menu())
    p.bar(1, mods=SHIFT); p.ok('and the armour', p.slot(1) == ('diamond_horse_armor', 1), g.menu())
    p.bar(2, mods=SHIFT); p.ok('an apple goes to the rows', p.slot(2) == ('apple', 5), g.menu())
    g.wait(5); g.shot(p.where + '_horse_full')
    p.press(8, 36); p.ok('the armour comes off by hand', p.slot(1)[1] == 0 and g.menu()['carried'][1] == 1, g.menu())
    p.press(8, 18); p.ok('it is no saddle', p.slot(0) == ('saddle', 1) and g.menu()['carried'][1] == 1, g.menu())
    p.press(8, 36); p.ok('and goes back', p.slot(1) == ('diamond_horse_armor', 1) and g.menu()['carried'][1] <= 0, g.menu())
    p.close(); p.ok('Escape closes it', g.screen() == 0 and g.menu()['open'] == 0, (g.screen(), g.menu()))
    p.use(); p.ok('it kept both', p.slot(0) == ('saddle', 1) and p.slot(1) == ('diamond_horse_armor', 1), g.menu())
    p.me(f'tp @me {X}.5 {Y} {Z - 13}.5'); g.wait(p.wait); p.ok('too far away it closes', g.screen() == 0, g.screen())
    p.me(f'tp @me {X}.5 {Y} {Z - 2}.5'); g.wait(p.wait)
    p.use(sneak=False); g.wait(5); a = g.pos(); p.ok('a click gets on', abs(a[2] - Z - .5) < .3 and a[1] > Y + .3, a)
    g.shot(p.where + '_aboard')
    g.tap(KEY_E); g.wait(p.wait); p.ok('E aboard opens its inventory, not one\'s own', p.is_open(), (g.screen(), g.menu()))
    p.press(8, 18, mods=SHIFT); p.ok('the saddle comes to the end of the hotbar', p.slot(0)[1] == 0 and g.count('saddle') == 1, (g.menu(), g.inv()))
    p.me('kill @e[type=minecraft:horse]'); g.wait(30); p.ok('it closes when the horse dies', g.screen() == 0, g.screen())
    p.ok('one saddle is left, no more', g.count('saddle') == 1, g.inv())


def others(p):
    g = p.g
    p.animal('donkey', ',ChestedHorse:1b,CustomName:"Grey",Items:[{Slot:0b,id:"minecraft:apple",count:3},{Slot:14b,id:"minecraft:stone",count:64}]')
    p.use(); p.ok('a donkey with a chest', p.is_open() and g.menu()['data'][0] == 5, g.menu()); g.shot(p.where + '_donkey')
    s = g.menu()['slots']; p.ok('what is in its chest', sorted(v[:2] for n, v in s.items() if 2 <= n < 17) == [('apple', 3), ('stone', 64)], s)
    p.press(80, 18, mods=SHIFT); p.ok('taken out', g.count('apple') == 3, (g.menu(), g.inv()))
    p.close()
    p.animal('llama', ',ChestedHorse:1b,Strength:3,Variant:0,equipment:{body:{id:"minecraft:red_carpet",count:1}}')
    p.use(); p.ok('a llama of strength three', p.is_open() and g.menu()['data'][0] == 3 and p.slot(1) == ('red_carpet', 1), g.menu()); g.shot(p.where + '_llama'); p.close()
    p.animal('nautilus', ',Owner:[I;1,2,3,4],equipment:{saddle:{id:"minecraft:saddle",count:1}}')
    p.use(up=.4); p.ok('a nautilus', p.is_open() and p.slot(0) == ('saddle', 1), g.menu()); g.shot(p.where + '_nautilus'); p.close()
    p.fresh(); p.me(f'summon minecraft:oak_chest_boat {X}.5 {Y} {Z}.5 {{Items:[{{Slot:0b,id:"minecraft:apple",count:3}}]}}'); g.wait(p.wait)
    p.use(sneak=False, up=.3); g.wait(p.wait); g.tap(KEY_E); g.wait(p.wait); m = g.menu()
    p.ok('E in a chest boat opens its chest', g.screen() == BOX and m['kind'] != MOUNT and m['slots'].get(0, ('',))[0] == 'apple', (g.screen(), m)); p.close()
    p.fresh()


def language(g):
    def click(x, y): g.send(f'mouse {x * 2} {y * 2}'); g.wait(1); g.send('mdown 0 0'); g.wait(1); g.send('mup 0 0'); g.wait(3)
    g.send('leave'); g.wait(10)
    if g.screen() == 4: g.tap(ESC); g.wait(2)           # the list of servers
    g.wait(60); check('the title', g.screen() == TITLE, g.screen()); g.shot('title_before')
    click(213, 190); check('its globe opens the languages', g.screen() == LANG, g.screen()); g.shot('languages')
    click(213, 25); g.send('type de_de'); g.wait(3); g.shot('languages_search')
    click(213, 48); click(291, 222); g.wait(10); check('Done goes back', g.screen() == TITLE, g.screen()); g.shot('title_after')
    f = [p for p in (OUT / 'home').rglob('options*') if p.is_file()]; t = ' '.join(p.read_text(errors='replace') for p in f)
    check('the choice is saved', 'de_de' in t, f)
    click(213, 190); g.shot('languages_after'); g.tap(ESC); g.wait(2)


def main():
    shutil.rmtree(OUT, ignore_errors=True); (OUT / 'home/saves').mkdir(parents=True)
    g = Game(str(OUT), str(OUT / 'home/saves/Own'), '--seed', '7', '--radius', '4', '--creative', size=(854, 480), name='own')
    floor = ['fill 0 150 -10 8 156 9 minecraft:air', 'fill 0 149 -10 8 149 9 minecraft:stone', 'time set noon']
    s = Server(os.environ.get('MP_NAME', 'server')); s.attach()
    try:
        g.ready(); g.send('spawning 0')
        g.send(f'tp {X}.5 {Y + 8} {Z - 2}.5'); g.ready()
        p = Part('own', g, lambda c: (g.send('chat /' + c), g.wait(2)), 4)
        for c in floor: p.me(c)
        g.send('fly 0'); horse(p); p.fresh()
        g.send(f'connect 127.0.0.1:{os.environ["MP_PORT"]}')
        while (a := g.readline(90)) != 'connected':
            if a.startswith('not connected'): raise SystemExit('FAIL ' + a)
        p = Part('server', g, s.command, 12)
        for c in ['gamerule spawn_mobs false', f'gamemode creative {ME}', f'tp {ME} {X}.5 {Y + 8} {Z - 2}.5'] + floor: p.me(c)
        g.wait(40); horse(p); others(p)
        language(g)
    finally:
        g.kill()
    if not bad: shutil.rmtree(OUT / 'home/saves', ignore_errors=True)
    print('e2e_horse: %d failures' % len(bad)); sys.exit(bool(bad))


main()
