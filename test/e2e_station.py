"""The workstations' screens on a real local server, with the mouse and keys of a player: the server lays out,
prices and makes; the client shows it and clicks. src/screens.s, _rm_station of src/remote.s.

    E2E_BIN=... tools/mpserver/start.sh --name station --seed 5 --distance 6 -- python3 -B test/e2e_station.py [OUTDIR, with a /] [PART..]

Everything stays on 127.0.0.1 and in build/e2e_station."""
import os, pathlib, shutil, sys, time

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT / 'tools/mpserver'), str(ROOT / 'test')]
from server import Server, Failed
from e2e_play import Game, ESC, SHIFT, RIGHT

OUTDIR = [a for a in sys.argv[1:] if '/' in a]
OUT = pathlib.Path(OUTDIR[0]).resolve() if OUTDIR else ROOT / 'build/e2e_station'
assert 'build' in OUT.parts                                 # it is emptied first
ME = 'Player'
W, H = 427, 240                                             # GUI pixels of 854 x 480
PARTS = [a for a in sys.argv[1:] if '/' not in a]
STONECUTTER, ANVIL, ENCHANT, BREWING, GRINDSTONE, SMITHING, LOOM, CARTOGRAPHY, BEACON, MERCHANT = range(9, 19)  # MK_*
bad = []


def check(what, ok, more=''):
    print(('ok   ' if ok else 'FAIL ') + what + ('' if ok else f'   seen: {more}'), flush=True)
    if not ok:
        bad.append(what)
    return ok


class Run:
    def __init__(self):
        shutil.rmtree(OUT, ignore_errors=True)
        (OUT / 'home/saves').mkdir(parents=True)
        self.s = Server(os.environ.get('MP_NAME', 'server')); self.s.attach()
        self.g = Game(str(OUT), str(OUT / 'home/saves/Own'), '--seed', '7', '--radius', '5', size=(854, 480))
        self.size = 176, 166

    def until(self, test, limit=6):
        end = time.time() + limit
        while time.time() < end:
            if test():
                return True
            self.g.wait(2)
        return False

    def press(self, x, y, button=0, mods=0):
        """x, y from the panel's corner"""
        px, py = (W - self.size[0]) // 2 + x, (H - self.size[1]) // 2 + y
        self.g.send(f'mouse {px * 2} {py * 2}'); self.g.wait(1)
        self.g.send(f'mdown {button} {mods}'); self.g.wait(1)
        self.g.send(f'mup {button} {mods}'); self.g.wait(2)

    def hot(self, n, mods=SHIFT):
        x, y = {176: (8, 142), 230: (36, 195), 276: (108, 142)}[self.size[0]]
        self.press(x + 18 * n + 8, y + 8, 0, mods)

    def slot(self, i): return self.g.menu()['slots'].get(i, ('', 0, 0))
    def has(self, i, name, n=None): return self.until(lambda: self.slot(i)[0] == name and n in (None, self.slot(i)[1]))

    def open(self, block, kind, items, size=(176, 166), before=()):
        """the block in front of the player, the items in the hotbar, and a click on it"""
        g, s = self.g, self.s
        print('-- ' + block.split('[')[0])
        self.size = size
        g.tap(ESC) if g.menu()['open'] else None
        s.command(f'clear {ME}'); s.command(f'gamemode survival {ME}')
        x, y, z = self.at
        for c in before:
            s.command(c.format(x=x, y=y, z=z, b=y - 1))
        s.command(f'setblock {x} {y} {z} minecraft:air'); s.command(f'setblock {x} {y} {z} minecraft:{block}')
        for i, it in enumerate(items):
            s.command(f'item replace entity {ME} hotbar.{i} with minecraft:{it}')
        g.send('slot 8'); g.wait(10)
        g.aim(x + .5, y + .4, z + .5); g.wait(2)
        g.click(RIGHT)
        ok = self.until(lambda: g.menu()['open'] == 1)
        return check('it opens', ok and g.menu()['kind'] == kind, g.menu())

    def close(self):
        self.g.tap(ESC); self.g.wait(4)

    def start(self):
        g, s = self.g, self.s
        g.ready(); g.wait(5)
        g.send(f'connect 127.0.0.1:{os.environ["MP_PORT"]}')
        while (a := g.readline(90)) != 'connected':
            if a.startswith('not connected'):
                raise SystemExit('FAIL ' + a)
        g.wait(20)
        for c in ('fill -4 149 -4 12 149 12 minecraft:stone', 'fill -4 150 -4 12 156 12 minecraft:air', 'gamerule minecraft:spawn_mobs false', 'time set day'):
            s.command(c)
        s.command(f'tp {ME} 4.5 150 2.5'); g.wait(40)
        self.at = 4, 150, 4

    # ---------------------------------------------------------------- the stations
    def anvil(self):
        self.s.command(f'experience set {ME} 10 levels')
        if not self.open('anvil', ANVIL, ['iron_sword']): return
        self.hot(0)
        check('the sword goes in', self.has(0, 'iron_sword'), self.g.menu())
        self.g.wait(6)
        check('its own name costs nothing', self.g.menu()['data'][0] == 0, self.g.menu())
        for _ in range(12): self.g.send('key 51 0')           # backspace
        self.g.send('type Blade'); self.g.wait(10)
        check('a new name has a price', self.until(lambda: self.g.menu()['data'][0] == 1), self.g.menu())
        check('and a result', self.has(2, 'iron_sword'), self.g.menu())
        self.g.shot('anvil')
        self.press(134 + 8, 47 + 8, 0, SHIFT)
        check('taking it costs a level', self.until(lambda: self.g.vit()['level'] == 9), self.g.vit())
        self.close()
        d = self.s.data(f'entity {ME}', 'Inventory')
        check('the server gave it that name', 'Blade' in d, d)

    def enchant(self):
        shelves = [f'setblock {{x}} {{y}} {{z}} minecraft:air'] + [
            'fill 2 150 6 6 151 6 minecraft:bookshelf', 'fill 2 150 3 2 151 5 minecraft:bookshelf', 'fill 6 150 3 6 151 5 minecraft:bookshelf']
        self.s.command(f'experience set {ME} 30 levels')
        if self.open('enchanting_table', ENCHANT, ['diamond_sword', 'lapis_lazuli 10'], before=shelves):
            self.hot(0); self.hot(1)
            ok = self.until(lambda: self.g.menu()['data'][2] > 0)
            m = self.g.menu()
            check('three offers', ok and all(0 < c <= 30 for c in m['data'][:3]), m)
            self.g.send(f'mouse {((W - 176) // 2 + 100) * 2} {((H - 166) // 2 + 14 + 38 + 9) * 2}'); self.g.wait(4)
            self.g.shot('enchanting')
            self.press(100, 14 + 38 + 9)
            check('the third takes three levels', self.until(lambda: self.g.vit()['level'] == 27), self.g.vit())
            check('and three lapis', self.has(1, 'lapis_lazuli', 7), self.g.menu())
            self.close()
            d = self.s.data(f'entity {ME}', 'Inventory')
            check('the server enchanted the sword', 'minecraft:enchantments' in d, d)
        self.s.command('fill 2 150 3 6 151 6 minecraft:air')

    def stonecutter(self):
        if not self.open('stonecutter', STONECUTTER, ['stone 4']): return
        self.hot(0)
        check('the stone goes in', self.has(0, 'stone', 4), self.g.menu())
        self.g.wait(6); self.g.shot('stonecutter_list')
        self.press(52 + 8, 14 + 9)
        ok = self.until(lambda: self.slot(1)[1] > 0)
        check('the first recipe makes something', ok, self.g.menu())
        self.g.shot('stonecutter')
        self.press(143 + 8, 33 + 8)
        check('taking it uses one stone', self.has(0, 'stone', 3), self.g.menu())

    def loom(self):
        if not self.open('loom', LOOM, ['white_banner', 'red_dye 2']): return
        self.hot(0); self.hot(1)
        check('banner and dye go in', self.has(0, 'white_banner') and self.has(1, 'red_dye', 2), self.g.menu())
        self.g.wait(6); self.g.shot('loom_list')
        self.press(60 + 14 + 7, 13 + 7)
        check('a pattern makes a banner', self.has(3, 'white_banner'), self.g.menu())
        self.g.shot('loom')
        self.press(143 + 8, 57 + 8, 0, SHIFT)
        self.close()
        d = self.s.data(f'entity {ME}', 'Inventory')
        check('the server drew the pattern', 'minecraft:banner_patterns' in d, d)

    def smithing(self):
        if not self.open('smithing_table', SMITHING, ['netherite_upgrade_smithing_template', 'diamond_chestplate', 'netherite_ingot']): return
        for i in range(3): self.hot(i)
        check('it makes netherite', self.has(3, 'netherite_chestplate'), self.g.menu())
        self.g.shot('smithing')
        self.press(98 + 8, 48 + 8, 0, SHIFT)
        check('all three are used', self.until(lambda: not any(self.slot(i)[1] for i in range(4))), self.g.menu())

    def grindstone(self):
        if not self.open('grindstone[face=floor]', GRINDSTONE, ['iron_sword[enchantments={"minecraft:sharpness":2}]']): return
        self.hot(0)
        check('a result', self.has(2, 'iron_sword'), self.g.menu())
        self.g.shot('grindstone')
        self.press(129 + 8, 34 + 8, 0, SHIFT); self.close()
        d = self.s.data(f'entity {ME}', 'Inventory')
        check('without the enchantment', 'iron_sword' in d and 'sharpness' not in d, d)

    def cartography(self):
        if not self.open('cartography_table', CARTOGRAPHY, ['paper 2']): return
        self.hot(0)
        check('paper goes into the second slot', self.has(1, 'paper', 2), self.g.menu())
        self.g.shot('cartography')

    def brewing(self):
        if not self.open('brewing_stand', BREWING, ['blaze_powder', 'nether_wart', 'potion[potion_contents="minecraft:water"]']): return
        self.hot(0); self.hot(1); self.hot(2)
        ok = self.until(lambda: self.g.menu()['data'][1] > 0 and self.g.menu()['data'][0] > 0)
        check('it burns and brews', ok, self.g.menu())
        self.g.wait(100); self.g.shot('brewing')

    def beacon(self):
        base = ['fill 3 149 3 5 149 5 minecraft:iron_block']
        if self.open('beacon', BEACON, ['iron_ingot'], (230, 219), before=base):
            check('the server counts one level', self.until(lambda: self.g.menu()['data'][0] == 1, 12), self.g.menu())
            self.hot(0)
            check('the ingot goes in', self.has(0, 'iron_ingot', 1), self.g.menu())
            self.press(SPEED[0] + 11, SPEED[1] + 11)
            self.g.shot('beacon')
            self.press(164 + 11, 107 + 11)
            check('confirming closes it', self.until(lambda: self.g.menu()['open'] == 0), self.g.menu())
            d = self.s.data('block 4 150 4')
            check('the server has the power', 'minecraft:speed' in d, d)
        self.s.command('fill 3 149 3 5 149 5 minecraft:stone')

    def merchant(self):
        print('-- villager')
        g, s = self.g, self.s
        self.size = 276, 166
        g.tap(ESC) if g.menu()['open'] else None
        s.command(f'clear {ME}'); s.command('setblock 4 150 4 minecraft:air')
        s.command(f'item replace entity {ME} hotbar.0 with minecraft:emerald 9')
        s.command('summon minecraft:villager 4.5 150 4.5 {NoAI:1b,VillagerData:{profession:"minecraft:farmer",level:2,type:"minecraft:plains"},Xp:20,Offers:{Recipes:['
                  '{buy:{id:"minecraft:emerald",count:3},sell:{id:"minecraft:bread",count:6},maxUses:12,rewardExp:1b,xp:2},'
                  '{buy:{id:"minecraft:wheat",count:20},buyB:{id:"minecraft:emerald",count:1},sell:{id:"minecraft:pumpkin_pie",count:4},maxUses:1,uses:1,rewardExp:1b,xp:2}]}}')
        g.send('slot 8'); g.wait(10); g.aim(4.5, 151.2, 4.5); g.wait(2); g.click(RIGHT)
        if check('it opens', self.until(lambda: g.menu()['open'] == 1) and g.menu()['kind'] == MERCHANT, g.menu()):
            g.wait(6); g.shot('merchant')
            self.press(5 + 40, 18 + 10)
            check('the offer fills the payment', self.has(0, 'emerald'), g.menu())
            check('and shows what it buys', self.has(2, 'bread', 6), g.menu())
            g.shot('merchant_chosen')
            self.press(220 + 8, 37 + 8, 0, SHIFT)
            check('trading until the emeralds are gone', self.until(lambda: g.count('bread') == 18), g.inv())
            self.close()
            d = s.data(f'entity {ME}', 'Inventory')
            check('the server agrees', 'bread' in d and 'emerald' not in d, d)
        s.command('kill @e[type=minecraft:villager]')


SPEED = 53, 22
ALL = 'anvil enchant stonecutter loom smithing grindstone cartography brewing beacon merchant'.split()
r = Run()
try:
    r.start()
    for p in PARTS or ALL:
        try:
            getattr(r, p)()
        except Failed as e:
            check(p + ' ran', False, e)
finally:
    r.g.p.kill()
print('e2e_station: %d failures' % len(bad))
sys.exit(bool(bad))
