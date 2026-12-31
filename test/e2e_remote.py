"""The whole game on a real local server, played with mouse and keys: what only src/remote.s, play.s and itemwire.s do.

    E2E_BIN=... tools/mpserver/start.sh --name remote --seed 5 --distance 6 -- python3 -B test/e2e_remote.py [OUTDIR/] [PART..]

Everything stays on 127.0.0.1 and in OUTDIR (build/e2e_remote). The workstations have test/e2e_station.py."""
import math, os, pathlib, shutil, sys, time

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT / 'tools/mpserver'), str(ROOT / 'test')]
from server import Server, Failed
from e2e_play import Game, ESC, KEY_E, LEFT, RIGHT, SHIFT
from remote_items import snbt

PARTS = sys.argv[1:]                                        # a folder first, if one is given: everything goes there, it is emptied
OUT = pathlib.Path(PARTS.pop(0)).resolve() if PARTS and '/' in PARTS[0] else ROOT / 'build/e2e_remote'
assert 'build' in OUT.parts
ME = 'Player'
W, H = 427, 240                                             # GUI pixels of 854 x 480
INVENTORY, CREATIVE, SIGN = 22, 23, 33                                # SC_* of ui.inc
MOUNT = 22                                                  # MK_MOUNT of parity.inc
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

    def until(self, test, limit=6):
        end = time.time() + limit
        while time.time() < end:
            if test():
                return True
            self.g.wait(2)
        return False

    def start(self):
        g, s = self.g, self.s
        g.ready(); g.wait(5)
        g.send(f'connect 127.0.0.1:{os.environ["MP_PORT"]}')
        while (a := g.readline(90)) != 'connected':
            if a.startswith('not connected'):
                raise SystemExit('FAIL ' + a)
        g.wait(20)
        for c in ('fill -4 149 -4 12 149 12 minecraft:stone', 'fill -4 150 -4 12 156 12 minecraft:air',
                  'gamerule minecraft:spawn_mobs false', 'time set day'):
            s.command(c)
        s.command(f'tp {ME} 4.5 150 2.5'); g.wait(40)

    # ---- the own inventory's screens
    def mouse(self, x, y, size=(176, 166)):
        self.g.send(f'mouse {((W - size[0]) // 2 + x) * 2} {((H - size[1]) // 2 + y) * 2}'); self.g.wait(1)

    def press(self, x, y, button=0, mods=0, size=(176, 166)):
        self.mouse(x, y, size)
        self.g.send(f'mdown {button} {mods}'); self.g.wait(1)
        self.g.send(f'mup {button} {mods}'); self.g.wait(2)

    @staticmethod
    def place(slot):                                        # of inventory slot 0..35, in the survival screen
        return (16 + 18 * slot, 150) if slot < 9 else (16 + (slot - 9) % 9 * 18, 92 + (slot - 9) // 9 * 18)

    def slots(self):
        return {e['Slot'][1]: e for e in snbt(self.s.data(f'entity {ME}', 'Inventory'))}

    def all(self):                                          # with what is worn
        worn = snbt(self.s.data(f'entity {ME}')).get('equipment', {})
        return {**self.slots(), **worn}

    def items(self):
        g, s = self.g, self.s
        print('-- items')
        s.command(f'gamemode survival {ME}'); s.command(f'clear {ME}')
        given = ['diamond_sword[custom_name={text:"Käse",color:"gold"},lore=["one",{text:"two",color:"red"}],enchantments={sharpness:5,mending:1},damage=100]',
                 'leather_chestplate[dyed_color=16711935]', 'potion[potion_contents={potion:"minecraft:strong_healing"}]',
                 'enchanted_book[stored_enchantments={protection:4}]',
                 'written_book[written_book_content={title:"My title",author:"Me",pages:["first page"]}]',
                 'diamond_pickaxe[enchantments={efficiency:5}]', 'bundle[bundle_contents=[{id:"minecraft:stone",count:12}]]']
        for i, it in enumerate(given):
            s.command(f'item replace entity {ME} hotbar.{i} with minecraft:{it}')
        g.wait(10)
        before = self.all()
        check('seven items arrive', len(before) == 7 and len(g.inv()) == 7, g.inv())
        g.tap(KEY_E); g.wait(3)
        check('E opens the inventory', g.screen() == INVENTORY, g.screen())
        for i, name in enumerate(('sword', 'chestplate', 'potion', 'book', 'written', 'pickaxe', 'bundle')):
            self.mouse(*self.place(i)); g.wait(2)
            g.shot('tip_' + name)
        for i in range(7):                                  # with shift to the main part; by hand back into the hotbar
            self.press(*self.place(i), 0, SHIFT)
        check('shift moves them all up, the tunic onto the body', self.until(lambda: 'chest' in self.all() and all(k >= 9 for k in self.slots())), self.all().keys())
        up = self.all()
        plain = lambda all: sorted(repr(sorted((k, repr(v)) for k, v in e.items() if k != 'Slot')) for e in all.values())
        same = lambda a, b: plain(a) == plain(b)
        check('with everything they had', same(before, up), up)
        self.press(*self.place(min(self.slots()))); self.press(*self.place(8))
        check('one is carried down', self.until(lambda: 8 in self.slots()), self.slots().keys())
        check('and stays what it was', same(before, self.all()), self.all())
        g.tap(ESC); g.wait(3)

        s.command(f'gamemode creative {ME}'); g.wait(10)
        g.tap(KEY_E); g.wait(3)
        check('E opens the creative screen', g.screen() == CREATIVE, g.screen())
        size = 195, 136
        self.press(196 - 27 + 12, 132 + 12, size=size); g.wait(3)            # the tab of the own inventory
        g.shot('creative_inventory')
        old = self.slots()
        at = min(k for k in old if k >= 9)
        self.press(9 + 8 + (at - 9) % 9 * 18, 54 + 8 + (at - 9) // 9 * 18, size=size)
        self.press(9 + 8, 112 + 8, size=size)
        check('a creative player says so themselves', self.until(lambda: 0 in self.slots()), self.slots().keys())
        check('and nothing of it is lost', same(before, self.all()), self.all())
        g.tap(ESC); g.wait(3)

        print('-- digging')
        s.command(f'gamemode survival {ME}'); s.command(f'clear {ME}')
        took = {}
        for name, item in (('efficiency', 'diamond_pickaxe[enchantments={efficiency:5}]'), ('plain', 'diamond_pickaxe')):
            s.command('setblock 4 150 4 minecraft:obsidian')
            s.command(f'item replace entity {ME} hotbar.0 with minecraft:{item}')
            g.send('slot 0'); g.wait(10); g.aim(4.5, 150.5, 4.5); g.wait(2)
            solid, t = g.state(4, 150, 4), 0
            g.buttons(LEFT)
            while g.state(4, 150, 4) == solid and t < 220:
                g.wait(1); t += 1
            g.buttons(0); g.wait(10)
            took[name] = t
            check(f'{name}: the server broke it too', s.is_block((4, 150, 4), 'minecraft:air') and g.state(4, 150, 4) == 0, took)
        # Player.getDestroySpeed: 8, with Efficiency V 8 + 26; hardness 50, 30 ticks for the right tool
        # The five ticks of rest after a block count at the next one
        check('45 ticks with Efficiency V', abs(took['efficiency'] - 45) <= 1, took)
        check('188 + 5 ticks without', abs(took['plain'] - 193) <= 1, took)

    def there(self): return self.s.numbers(f'entity {ME}', 'Pos')
    def agrees(self, what, near=0.02):
        """at rest both have the player in the same place: the server moved nobody back"""
        self.g.input(0); self.g.wait(25)
        a, b = self.g.pos(), self.there()
        check(what, max(abs(x - y) for x, y in zip(a, b)) < near, (a, b))

    def walk(self, ticks):
        """blocks a tick, eastwards, once the speed is steady"""
        g = self.g
        g.look(-90, 0); g.input(1); g.wait(15)
        a = g.pos()[0]
        g.wait(ticks)
        v = (g.pos()[0] - a) / ticks
        g.input(0)
        return v

    def attributes(self):
        g, s = self.g, self.s
        print('-- attributes')
        def attribute(name, value): s.command(f'attribute {ME} minecraft:{name} base set {value}')
        def home():
            g.input(0); s.command(f'tp {ME} -2.5 150 0.5 -90 0'); g.wait(30)
        s.command(f'gamemode survival {ME}'); s.command(f'clear {ME}'); s.command(f'effect clear {ME}')
        home(); plain = self.walk(20)
        self.agrees('walking: the server has us where we are')
        s.command(f'effect give {ME} minecraft:speed 60 1 true'); home(); fast = self.walk(15)
        check('Speed II is 1.4 times as fast', abs(fast / plain - 1.4) < .01, (plain, fast))
        self.agrees('and the server agrees')
        s.command(f'effect clear {ME}')
        attribute('movement_speed', .2); home(); fast = self.walk(12)
        check('movement_speed 0.2 is twice as fast', abs(fast / plain - 2) < .01, (plain, fast))
        self.agrees('and the server agrees')
        attribute('movement_speed', .1)

        s.command('fill 2 150 -2 6 150 3 minecraft:stone')
        home(); self.walk(30)
        check('a whole block stops a walker', g.pos()[1] == 150 and g.pos()[0] < 2, g.pos())
        attribute('step_height', 1); home(); self.walk(30)
        check('with step_height 1 it does not', g.pos()[1] == 151, g.pos())
        self.agrees('and the server agrees')
        attribute('step_height', .6); s.command('fill 2 150 -2 6 150 3 minecraft:air')

        def jump():
            top, t = 0, 0
            g.input(16); g.wait(1); g.input(0)
            while t < 200 and (g.pos()[1] > 150 or t < 3):
                g.wait(1); t += 1
                top = max(top, g.pos()[1] - 150)
            return top, t
        home(); low = jump()
        check('a jump is 1.2522 high', abs(low[0] - 1.2522) < .001, low)
        attribute('jump_strength', .84); home(); high = jump()
        v, y = .84, 0
        while v > 0:
            y += v; v = (v - .08) * .98
        check('with jump_strength 0.84 it is %.3f' % y, abs(high[0] - y) < .001, high)
        self.agrees('and the server agrees')
        attribute('jump_strength', .42); attribute('gravity', .02); home(); slow = jump()
        v, y = .42, 0
        while v > 0:
            y += v; v = (v - .02) * .98
        check('with gravity 0.02 it is %.3f' % y, abs(slow[0] - y) < .001, slow)
        self.agrees('and the server agrees')
        attribute('gravity', .08)

        s.command('setblock 5 151 0 minecraft:gold_block'); home()
        g.aim(5.5, 151.5, .5); g.wait(2)
        check('a block 7.5 away is out of reach', g.hit()['hit'] == 0, g.hit())
        attribute('block_interaction_range', 9); g.wait(8)
        check('with a range of 9 it is not', g.hit()['hit'] == 1 and g.hit()['at'] == (5, 151, 0), g.hit())
        s.command('setblock 5 151 0 minecraft:air'); attribute('block_interaction_range', 4.5)

        s.command('fill 1 152 -2 6 152 3 minecraft:stone'); home(); self.walk(20)
        check('two blocks of air are enough for a player', g.pos()[0] > 2, g.pos())
        attribute('scale', 2); home()
        g.shot('scale2')
        self.walk(20)
        check('but not for one of twice the size', g.pos()[0] < 1, g.pos())
        self.agrees('and the server agrees')
        s.command('fill 1 152 -2 6 152 3 minecraft:air')
        attribute('scale', .4); s.command('fill 1 150 -2 6 154 3 minecraft:stone'); s.command('fill 1 150 0 6 150 0 minecraft:air')
        home(); self.walk(20)
        check('one of 0.4 fits under one block', g.pos()[0] > 2, g.pos())
        self.agrees('and the server agrees')
        g.shot('scale04')
        s.command('fill 1 150 -2 6 154 3 minecraft:air'); attribute('scale', 1)

        attribute('max_health', 30); s.command(f'effect give {ME} minecraft:instant_health 1 5'); g.wait(10)
        check('30 health', g.vit()['health'] == 30, g.vit())
        g.shot('health30')
        attribute('max_health', 20); home()

    def cooldowns(self):
        g, s = self.g, self.s
        print('-- cooldowns')
        s.command(f'gamemode survival {ME}'); s.command(f'clear {ME}'); s.command(f'tp {ME} 4.5 150 4.5 0 -90')
        s.command(f'item replace entity {ME} hotbar.0 with minecraft:ender_pearl[use_cooldown={{seconds:3}}] 16')
        s.command(f'item replace entity {ME} weapon.offhand with minecraft:snowball 16')
        g.send('slot 0'); g.wait(20); g.look(0, -90)
        def click():
            g.buttons(RIGHT); g.wait(1); g.buttons(0); g.wait(6)
            off = snbt(s.data(f'entity {ME}', 'equipment'))['offhand']
            return self.slots()[0]['count'][1], off['count'][1]
        check('a pearl flies, the other hand does nothing', (a := click()) == (15, 16), a)
        g.shot('cooldown')
        check('on cooldown the other hand has its turn', (a := click()) == (15, 15), a)
        g.wait(65)
        check('and after three seconds the pearl again', (a := click()) == (14, 15), a)
        g.wait(80)

    def spears(self):
        """the left button with a spear: the server takes a stab for it, an ordinary attack it would not"""
        g, s = self.g, self.s
        print('-- spears')
        s.command(f'gamemode survival {ME}'); s.command(f'clear {ME}'); s.command('kill @e[type=!minecraft:player]')
        for c in ('fill -4 149 -4 12 149 12 minecraft:stone', 'fill -4 150 -4 12 156 12 minecraft:air', 'setblock 7 150 2 minecraft:dirt',
                  f'tp {ME} 4.5 150 2.5 0 0', 'summon minecraft:cow 4.5 150 5.5 {NoAI:1b}', f'item replace entity {ME} hotbar.0 with minecraft:iron_spear'):
            s.command(c)
        g.send('slot 0'); g.wait(40)
        health = lambda: s.numbers('entity @e[type=minecraft:cow,limit=1]', 'Health')[0]
        full = health()
        g.aim(4.5, 150.8, 5.5); g.wait(2); g.click(LEFT); g.wait(3); g.shot('jab')
        check('a jab hurts the cow three blocks away', self.until(lambda: health() < full), (full, health()))
        g.aim(7, 150.5, 2.5); g.wait(30); dirt = g.state(7, 150, 2)
        g.buttons(LEFT); g.wait(40); g.buttons(0); g.wait(5)
        check('and breaks no dirt', g.state(7, 150, 2) == dirt and s.is_block((7, 150, 2), 'minecraft:dirt'), g.state(7, 150, 2))
        s.command(f'item replace entity {ME} hotbar.0 with minecraft:stick'); g.wait(5)
        g.buttons(LEFT); g.wait(40); g.buttons(0); g.wait(5)
        check('a stick does', s.is_block((7, 150, 2), 'minecraft:air'))
        s.command('kill @e[type=!minecraft:player]')

    # ---- boat, cart and horse
    def ridden(self, kind, what='Pos'): return self.s.numbers(f'entity @e[type=minecraft:{kind},limit=1]', what)
    def on(self): return 'has the following' in ' '.join(self.s.command(f'execute on vehicle run data get entity @s Pos'.replace('execute', f'execute as {ME}')))
    def same(self, what, near=.02):
        """at rest: the seat worked out here is the server's"""
        a, b = self.g.pos(), self.there()
        check(what, max(abs(x - y) for x, y in zip(a, b)) < near, (a, b))
    def refused(self): return [l for l in self.s.log().splitlines()[self.lines:] if 'moved wrongly' in l or 'too quickly' in l]
    def get_on(self, kind, up=.3):
        x, y, z = self.ridden(kind)
        self.g.aim(x, y + up, z); self.g.wait(2)
        self.g.buttons(RIGHT); self.g.wait(1); self.g.buttons(0)
        check('on the ' + kind, self.until(self.on), (self.g.pos(), self.ridden(kind)))
        self.g.wait(5)
    def get_off(self, what):
        self.g.input(32); self.g.wait(4); self.g.input(0)
        check('sneaking gets off the ' + what, self.until(lambda: not self.on()))
        self.agrees('and stands where the server says')

    def riding(self):
        g, s = self.g, self.s
        print('-- riding')
        self.lines = len(s.log().splitlines())
        s.command(f'gamemode survival {ME}'); s.command(f'clear {ME}'); s.command(f'effect clear {ME}')
        s.command(f'tp {ME} 0.5 150 0.5 -90 0'); g.wait(10)
        for c in ('fill -4 147 -4 70 149 30 minecraft:stone', 'fill -4 150 -4 70 156 30 minecraft:air', 'fill 4 148 -3 66 149 7 minecraft:water'):
            s.command(c)
        g.wait(30)

        s.command('kill @e[type=!minecraft:player]')
        # a boat: 0.04 a tick, 0.9 of the motion stays in water
        s.command('summon minecraft:oak_boat 5.5 150 2.5 {Rotation:[-90f,0f]}'); s.command(f'tp {ME} 3 150 2.5 -90 0'); g.wait(40)
        self.get_on('oak_boat')
        self.same('the seat in the boat')
        g.shot('boat')
        g.input(1); g.wait(45)
        a = g.pos(); g.wait(20); b = g.pos()
        check('0.4 blocks a tick', abs((b[0] - a[0]) / 20 - .4) < .002, (a, b))
        g.input(1 | 8); g.wait(12); g.shot('boat_turns'); g.input(1 | 4); g.wait(12); g.input(4); g.wait(10); g.input(0); g.wait(70)
        self.same('the boat lies where the server has it')
        check('nothing was put back', not self.refused(), self.refused())
        s.command('summon minecraft:cow 60.5 151 20.5 {Tags:["mate"],NoAI:1b}')
        s.command('ride @e[tag=mate,limit=1] mount @e[type=minecraft:oak_boat,limit=1]'); g.wait(20)
        # AbstractBoat's seats: 0.2 ahead, and 0.6 behind but 0.2 less for an animal. tools/mpserver runs Horizon's server, which
        # leaves both in the middle; the clients, Horizon's and this one, have them apart
        def ahead(at):
            yaw = math.radians(self.ridden('oak_boat', 'Rotation')[0]); b = self.ridden('oak_boat')
            return (at[0] - b[0]) * -math.sin(yaw) + (at[2] - b[2]) * math.cos(yaw)
        me, cow = ahead(g.pos()), [ahead(e['pos']) for e in g.ents('cow')]
        check('with a cow behind it sits further ahead', abs(me - .2) < .03, me)
        check('and the cow further back', any(abs(c + .4) < .03 for c in cow), cow)
        self.get_off('boat')
        s.command('kill @e[type=minecraft:cow]'); s.command('kill @e[type=minecraft:oak_boat]')

        # a cart: the server moves it
        for c in ('fill 4 148 -3 66 149 7 minecraft:stone', 'fill 5 149 12 40 149 12 minecraft:redstone_block', 'fill 5 150 12 40 150 12 minecraft:powered_rail[shape=east_west,powered=true]',
                  'setblock 41 150 12 minecraft:stone', 'setblock 4 150 12 minecraft:stone', 'summon minecraft:minecart 6.5 150.1 12.5'):
            s.command(c)
        s.command(f'tp {ME} 6.5 150 10.5 0 0'); g.wait(30)
        self.get_on('minecart')
        self.same('the seat in the cart')
        # Horizon's move_along_track adds 0.001 per server tick and keeps
        # 0.997 of it. Ten pushes leave the cart below the rail's >0.01
        # boost threshold. Get it going, then measure with the key released.
        g.look(-90, 0); g.input(1); g.wait(20); g.input(0)
        a, start = g.pos(), self.ridden('minecart')
        g.wait(25)
        b, end = g.pos(), self.ridden('minecart')
        check('the server drives the cart after release', end[0] - start[0] > 5, (start, end))
        check('it drives off with us', b[0] - a[0] > 5, (a, b))
        s.command('fill 5 149 12 40 149 12 minecraft:stone'); s.command('fill 5 150 12 40 150 12 minecraft:powered_rail[shape=east_west,powered=false]'); g.wait(60)
        self.same('and stops where the server has it', .1)
        self.get_off('cart'); s.command('kill @e[type=minecraft:minecart]')
        s.command('fill 4 150 12 41 150 12 minecraft:air')

        # a horse of 0.25 and 0.7: 0.98 * 0.25 / (1 - 0.546) blocks a tick on stone
        s.command('summon minecraft:horse 6.5 150 20.5 {Tame:1b,Rotation:[-90f,0f],equipment:{saddle:{id:"minecraft:saddle",count:1}},'
                  'attributes:[{id:"minecraft:movement_speed",base:0.25},{id:"minecraft:jump_strength",base:0.7}]}')
        x, y, z = self.ridden('horse'); s.command(f'tp {ME} {x} 150 {z - 1.8} 0 0'); g.wait(12)
        self.get_on('horse', 1)
        self.same('the seat on the horse')
        g.look(-90, 0); g.wait(3); start = g.pos()
        g.input(1); g.wait(20)
        a = g.pos(); g.wait(20); b = g.pos(); g.input(0)
        check('%.4f blocks a tick' % (.98 * .25 / .454), abs(math.dist(a, b) / 20 - .98 * .25 / .454) < .002, (a, b, math.dist(a, b) / 20))
        g.wait(25); self.same('the horse stands where the server has it')
        ground = g.pos()[1]
        g.input(16); g.wait(8); g.shot('jump_bar'); g.wait(3); g.input(0)
        top = 0
        for i in range(40):
            g.wait(1); top = max(top, g.pos()[1] - ground)
            if i == 5: g.shot('horse_jumps')
        # the rider sits where the horse stands, but a rearing horse lifts it: compared with the server only
        v, y = .7, 0
        while v > 0:
            y += v; v = (v - .08) * .98
        check('a full jump is about %.2f high' % y, abs(top - y) < .35, top)
        self.same('and lands where the server has it')
        x = g.pos()[0]; s.command(f'fill {int(x) + 6} 150 14 {int(x) + 9} 150 28 minecraft:stone'); g.wait(8)
        g.look(-90, 0); g.input(1); g.wait(14); g.input(0); g.wait(25)
        check('it steps up a block', abs(g.pos()[1] - ground - 1) < .01, (ground, g.pos()))
        self.same('so does the server\'s')
        check('nothing was put back', not self.refused(), self.refused())
        self.get_off('horse'); s.command('kill @e[type=minecraft:horse]')

    def border(self):
        g, s = self.g, self.s
        print('-- the world border')
        s.command(f'gamemode survival {ME}'); s.command(f'clear {ME}'); s.command(f'effect clear {ME}')
        for c in ('fill -10 149 -10 30 149 10 minecraft:stone', 'fill -10 150 -10 30 156 10 minecraft:air', 'fill 12 150 2 12 152 2 minecraft:gold_block',
                  f'tp {ME} 4.5 150 0.5 -90 0',
                  'worldborder center 0.5 0.5', 'worldborder set 20', 'worldborder damage amount 1', 'worldborder damage buffer 1'):
            s.command(c)
        g.wait(30)
        self.lines = len(s.log().splitlines())
        g.shot('border')                                    # blue, 6 blocks away
        g.look(-90, 0); g.input(1); g.wait(40); g.input(0)
        check('it stops us at the block it cuts through', abs(g.pos()[0] - 10.7) < 1e-3, g.pos())
        g.shot('border_near')                               # and the edge of the screen is red
        self.agrees('and the server has us there')
        check('nothing was put back', not self.refused(), self.refused())
        # beyond it nothing is broken or built
        s.command(f'tp {ME} 9.5 150 2.5 -90 0'); s.command(f'gamemode creative {ME}'); g.wait(20)
        g.aim(12.5, 151.5, 2.5); g.wait(2)
        check('a block behind it can be looked at', g.hit()['at'] == (12, 151, 2), g.hit())
        gold = g.state(12, 151, 2); g.click(LEFT); g.wait(10)
        check('but not broken', g.state(12, 151, 2) == gold and s.is_block((12, 151, 2), 'minecraft:gold_block'), g.state(12, 151, 2))
        s.command('worldborder set 60 2'); g.wait(8); g.shot('border_grows'); g.wait(45)
        g.click(LEFT); g.wait(10)
        check('until it has moved on', g.state(12, 151, 2) == 0 and s.is_block((12, 151, 2), 'minecraft:air'), g.state(12, 151, 2))
        s.command(f'gamemode survival {ME}')
        s.command(f'tp {ME} 6.5 150 0.5 -90 0'); s.command('worldborder set 20'); g.wait(10)
        s.command('worldborder set 8 4'); g.wait(20); g.shot('border_shrinks'); g.wait(80)
        check('who is left outside is hurt', g.vit()['health'] < 20, g.vit())
        s.command('worldborder set 59999968'); s.command(f'effect give {ME} minecraft:instant_health 1 5'); g.wait(10)
        g.shot('border_gone')

    @staticmethod
    def dark(shot, half=60):
        """how many dark pixels are in the middle of a picture: cracks on a bright block"""
        w, h, px = shot
        n = len(px) // (w * h)
        return sum(sum(px[(y * w + x) * n:(y * w + x) * n + 3]) < 300 for y in range(h // 2 - half, h // 2 + half) for x in range(w // 2 - half, w // 2 + half)
                   if abs(x - w // 2) > 12 or abs(y - h // 2) > 12)

    @staticmethod
    def shades(shot, x0, y0, x1, y1):
        """how many pixels of a part of the picture are green or blue: land and water on a map, not its paper"""
        w, h, px = shot
        n = len(px) // (w * h)
        at = lambda x, y: px[(y * w + x) * n:(y * w + x) * n + 3]
        return sum(max(at(x, y)[1:]) > at(x, y)[0] + 12 for y in range(y0, y1) for x in range(x0, x1))

    def maps(self):
        g, s = self.g, self.s
        print('-- maps')
        s.command(f'gamemode survival {ME}'); s.command(f'clear {ME}')
        for c in ('worldborder set 59999968', 'fill -10 149 -10 20 149 10 minecraft:stone', 'fill -10 150 -10 20 156 10 minecraft:air',
                  'fill 7 150 -3 7 155 4 minecraft:smooth_quartz', f'tp {ME} 4.5 150 0.5 -90 0',
                  f'item replace entity {ME} hotbar.0 with minecraft:filled_map[map_id=999]'):
            s.command(c)
        g.send('slot 0'); g.wait(20); g.look(-90, 60); g.wait(20)
        empty = self.shades(g.shot('map_unknown'), 254, 200, 600, 480)
        s.command(f'item replace entity {ME} hotbar.0 with minecraft:map 1'); g.wait(10)
        g.look(-90, -60); g.buttons(RIGHT); g.wait(1); g.buttons(0)
        has = lambda: self.slots().get(0, {})
        check('an empty map becomes a filled one', self.until(lambda: has().get('id') == 'minecraft:filled_map'), has())
        g.wait(60); g.look(-90, 60); g.wait(20)
        full = self.shades(g.shot('map_hand'), 254, 200, 600, 480)
        check('the server\'s picture is on it', full > empty + 5000, (empty, full))
        number = has().get('components', {}).get('minecraft:map_id')
        number = number[1] if isinstance(number, tuple) else number
        s.command(f'summon minecraft:item_frame 6.96875 151.5 0.5 {{Facing:4b,Item:{{id:"minecraft:filled_map",count:1,components:{{"minecraft:map_id":{number}}}}}}}')
        s.command(f'clear {ME}'); g.wait(60); g.look(-90, 0); g.wait(10)
        framed = self.shades(g.shot('map_frame'), 327, 140, 527, 340)
        check('and in an item frame', framed > 5000, framed)
        s.command('kill @e[type=minecraft:item_frame]'); g.wait(5)

    def others(self):
        from player import Player
        g, s = self.g, self.s
        print('-- what others do')
        self.lines = len(s.log().splitlines())
        s.command(f'gamemode survival {ME}'); s.command(f'clear {ME}')
        for c in ('worldborder set 59999968', 'fill -10 149 -10 20 149 10 minecraft:stone', 'fill -10 150 -10 20 156 10 minecraft:air',
                  'setblock 6 151 0 minecraft:quartz_block', f'tp {ME} 4 150 0.5 -90 0'):
            s.command(c)
        g.wait(30)
        g.aim(6, 151.5, .5); g.wait(2); clean = self.dark(g.shot('uncracked'))
        p = Player(s, 'Other')
        try:
            s.command('tp Other 8.5 150 2.5'); s.command('item replace entity Other weapon.mainhand with minecraft:air'); g.wait(15)
            p.look_at(6.5, 151.5, .5); p.settle()
            p.c.dig(0, [6, 151, 0]); g.wait(55); some = self.dark(g.shot('cracks'))
            check('cracks another player makes show', some > clean + 100, (clean, some))
            p.c.dig(2, [6, 151, 0]); g.wait(15); none = self.dark(g.shot('cracks_gone'))
            check('and go when they stop', none <= clean + 20, (clean, none))
        finally:
            p.leave()

        s.command('setblock 6 150 0 minecraft:note_block[note=12]'); s.command('setblock 6 151 0 minecraft:air'); g.wait(10)
        g.aim(6, 150.5, .5); g.click(RIGHT); g.wait(6); g.shot('note')
        check('the note block is tuned', s.is_block((6, 150, 0), 'minecraft:note_block[note=13]'))

        # pistons: this client moves the blocks and itself, the server hears where it ended
        stone = g.state(0, 149, 0)
        # on obsidian: slime would take a floor of stone along
        for c in ('setblock 6 150 0 minecraft:air', 'fill 4 149 5 9 149 5 minecraft:obsidian', 'setblock 8 150 5 minecraft:sticky_piston[facing=west]', 'setblock 7 150 5 minecraft:slime_block',
                  'setblock 6 150 5 minecraft:stone', 'setblock 7 151 5 minecraft:stone', f'tp {ME} 5.6 150 5.5 -90 0'):
            s.command(c)
        g.wait(20)
        cells = [(x, y, 5) for x in range(3, 9) for y in range(150, 153)]
        rest, moved = [(7, 150, 5, 'slime_block'), (6, 150, 5, 'stone'), (7, 151, 5, 'stone')], [(6, 150, 5, 'slime_block'), (5, 150, 5, 'stone'), (6, 151, 5, 'stone')]
        slime = g.state(7, 150, 5)
        def lies(what, where):
            g.wait(12)
            mine = {(x, y, z): g.state(x, y, z) for x, y, z in cells}
            check(what, all(mine[c[:3]] == (slime if c[3] == 'slime_block' else stone) for c in where) and all(s.is_block(c[:3], 'minecraft:' + c[3]) for c in where)
                  and all(v == 0 or c[0] > 6 or any(c == w[:3] for w in where) for c, v in mine.items()), mine)
        g.shot('piston_in')
        s.command('setblock 9 150 5 minecraft:redstone_block')
        self.until(lambda: g.state(7, 150, 5) != slime, 3); g.shot('piston_moves')
        lies('a piston pushes blocks where the server has them', moved)
        x = g.pos()[0]
        check('and the player out of the way', abs(x - 4.69) < .03, g.pos())
        self.agrees('the server has us there')
        g.shot('piston_out')
        s.command('setblock 9 150 5 minecraft:air')
        lies('the sticky one takes them back', rest)
        for c in ('fill 5 150 4 9 152 6 minecraft:air', 'setblock 6 149 5 minecraft:slime_block', 'setblock 6 148 5 minecraft:piston[facing=up]', f'tp {ME} 6.5 150 5.5 -90 0'):
            s.command(c)
        g.wait(20); s.command('setblock 6 147 5 minecraft:redstone_block')
        top = max(g.wait(1) or g.pos()[1] for _ in range(40))
        check('slime on a piston throws the player up', top > 151.5, top)
        self.agrees('and the server has us where we land', .05)
        # the server only warns when a block it still moves cuts our way short: where both have us is checked above
        print('     warnings', self.refused())

    def mobs(self):
        """what a server says of its mobs, for the eye: dancing, admiring, saddled, shaking the head; a cloud"""
        g, s = self.g, self.s
        print('-- mobs')
        s.command(f'gamemode survival {ME}'); s.command(f'clear {ME}'); s.command('kill @e[type=!minecraft:player]')
        for c in ('worldborder set 59999968', 'time set noon', 'fill -10 149 -10 20 149 10 minecraft:stone', 'fill -10 150 -10 20 156 10 minecraft:air',
                  f'tp {ME} 0.5 150 0.5 -90 0',
                  'summon minecraft:piglin 4.5 150 -2.5 {IsImmuneToZombification:1b,Rotation:[90f,0f],Brain:{memories:{"minecraft:dancing":{value:1b,ttl:2000L}}}}',
                  'summon minecraft:piglin 4.5 150 -0.5 {IsImmuneToZombification:1b,NoAI:1b,Rotation:[90f,0f],equipment:{offhand:{id:"minecraft:gold_ingot",count:1}}}',
                  'summon minecraft:pig 4.5 150 1.5 {NoAI:1b,Rotation:[180f,0f],equipment:{saddle:{id:"minecraft:saddle",count:1}}}',
                  'summon minecraft:horse 5.5 150 3.5 {Tame:1b,NoAI:1b,Rotation:[180f,0f],equipment:{saddle:{id:"minecraft:saddle",count:1}}}'):
            s.command(c)
        g.wait(30); g.look(-90, 8); g.wait(3); g.shot('mobs')
        seen = lambda kind: len(g.ents(kind))
        check('two piglins, a pig and a horse', (seen('piglin'), seen('pig'), seen('horse')) == (2, 1, 1), g.ents())
        s.command('kill @e[type=!minecraft:player]')
        s.command('summon minecraft:area_effect_cloud 5.5 150 -1.5 {Radius:2f,Duration:2000,potion_contents:{potion:"minecraft:poison"}}')
        s.command('summon minecraft:area_effect_cloud 5.5 150 3.5 {Radius:1.5f,Duration:2000,custom_particle:{type:"minecraft:flame"}}')
        s.command('summon minecraft:villager 2.8 150 0.5 {NoAI:1b,Rotation:[90f,0f],VillagerData:{type:"minecraft:plains",profession:"minecraft:nitwit",level:1}}')
        g.wait(40); g.look(-90, 0); g.wait(2); g.shot('cloud')
        g.click(RIGHT); g.wait(9); g.shot('shakes')
        check('two clouds', seen('area_effect_cloud') == 2, g.ents())
        s.command('kill @e[type=!minecraft:player]')
        # the void's green is not the plains': left of us the void, right of us plains, chunks this client has not seen before
        s.command('forceload add 3000 3000 3047 3047'); g.wait(40)
        for c in ('fill 3000 199 3000 3031 199 3031 minecraft:grass_block', 'fillbiome 3000 190 3000 3031 210 3015 minecraft:the_void', 'fillbiome 3000 190 3016 3031 210 3031 minecraft:plains',
                  f'gamemode creative {ME}', f'tp {ME} 3010 200 3016 -90 40'):
            print('    ', s.command(c))
        g.wait(80); w, h, px = g.shot('void'); n = len(px) // (w * h)
        at = lambda x: [sum(px[(y * w + x + i) * n + k] for y in range(h // 2 - 40, h // 2 + 40) for i in range(80)) / 6400 for k in range(3)]
        left, right = at(0), at(w - 80)      # the two blocks around the border are a blend
        print('     void', left, 'plains', right)
        check('the void is bluer than the plains', left[2] / left[1] > right[2] / right[1] + .08, (left, right))
        # and now the plains become the void under our eyes: a packet with biomes only
        print('    ', s.command('fillbiome 3000 190 3016 3031 210 3031 minecraft:the_void'))
        g.wait(40); w, h, px = g.shot('void_all'); n = len(px) // (w * h)
        new = at(w - 80)
        print('     the plains now', new)
        check('new biomes are drawn at once', abs(new[2] / new[1] - left[2] / left[1]) < .04, (left, right, new))
        s.command('forceload remove all'); s.command(f'tp {ME} 0.5 150 0.5 -90 0'); g.wait(40)

    def screens(self):
        g, s = self.g, self.s
        print('-- screens')
        self.lines = len(s.log().splitlines())
        s.command(f'gamemode survival {ME}'); s.command(f'clear {ME}')
        for c in ('worldborder set 59999968', 'fill -10 149 -10 20 149 10 minecraft:stone', 'fill -10 150 -10 20 156 10 minecraft:air',
                  'setblock 6 150 0 minecraft:oak_sign[rotation=4]', f'tp {ME} 4 150 0.5 -90 0'):
            s.command(c)
        g.wait(30)
        # signs: test/e2e_sign.py has the rest
        g.aim(6.5, 150.8, .5); g.wait(2); g.click(RIGHT)
        check('the server opens the sign editor', self.until(lambda: g.screen() == SIGN), g.screen())
        g.send('type Hello'); g.wait(3); g.shot('sign'); g.tap(ESC)
        text = lambda: str(snbt(s.data('block 6 150 0', 'front_text')).get('messages'))
        check('and has what was written', self.until(lambda: 'Hello' in text()), text())

        # The player and mount inventories share a screen number.
        def mount_open():
            if g.screen() != INVENTORY: return False
            menu = g.menu()
            return menu['open'] == 1 and menu['kind'] == MOUNT

        # a horse with a saddle in the player's hands, a donkey with a chest
        s.command('setblock 6 150 0 minecraft:air')
        for kind, more, size in (('horse', '', (176, 166)), ('donkey', ',ChestedHorse:1b', (176, 166))):
            # A saddle picked up after /clear equips the donkey on the first click
            # instead of mounting it. Remove drops before emptying the player's hands.
            s.command('kill @e[type=minecraft:item]'); s.command(f'clear {ME}')
            s.command(f'summon minecraft:{kind} 6.5 150 2.5 {{Tame:1b,NoAI:1b,Rotation:[-90f,0f]{more}}}')
            s.command(f'tp {ME} 4 150 2.5 -90 0'); g.wait(30)
            check('empty hands before mounting the ' + kind, not g.inv() and not self.slots(), g.inv())
            self.get_on(kind)
            for i, it in enumerate(('saddle', 'golden_horse_armor', 'stone 7')):
                s.command(f'item replace entity {ME} hotbar.{i} with minecraft:{it}')
            g.wait(10); g.tap(KEY_E); g.wait(3)
            if not check(f'E opens the inventory of the {kind}', self.until(mount_open), (g.screen(), g.menu())):
                g.shot('wrong_' + kind)
                if g.screen(): g.tap(ESC)
                s.command(f'kill @e[type=minecraft:{kind}]'); g.wait(25)
                continue
            data = lambda: snbt(s.data(f'entity @e[type=minecraft:{kind},limit=1]'))
            g.wait(5); g.shot(kind + '_menu')
            self.press(*self.place(0)); self.press(16, 26)
            check('a saddle goes on', self.until(lambda: data().get('equipment', {}).get('saddle', {}).get('id') == 'minecraft:saddle'), data().get('equipment'))
            self.press(*self.place(1), 0, SHIFT); g.wait(10)
            worn = data().get('equipment', {}).get('body', {}).get('id')
            check('armor with shift, where it has a place', worn == ('minecraft:golden_horse_armor' if kind == 'horse' else None), worn)
            if kind == 'donkey':
                self.press(*self.place(2)); self.press(88, 26)
                items = lambda: [(e['id'], e['count'][1] if isinstance(e['count'], tuple) else e['count']) for e in data().get('Items', [])]
                check('seven stones into its chest', self.until(lambda: ('minecraft:stone', 7) in items()), items())
            g.wait(5); g.shot(kind + '_filled')
            check('ours and the server\'s inventory are the same', self.until(lambda: {k: e['id'] for k, e in self.slots().items()} == {k: v[0] if ':' in str(v[0]) else 'minecraft:' + str(v[0]) for k, v in g.inv().items()}), (self.slots().keys(), g.inv()))
            g.tap(ESC); g.wait(5)
            check('Escape closes it', g.screen() == 0, g.screen())
            self.get_off(kind); s.command(f'kill @e[type=minecraft:{kind}]'); g.wait(25)
        check('nothing was put back', not self.refused(), self.refused())


ALL = ['items', 'attributes', 'cooldowns', 'spears', 'riding', 'border', 'screens', 'mobs', 'maps', 'others']
if __name__ == '__main__':
    r, t = Run(), time.time()
    try:
        r.start()
        for p in PARTS or ALL:
            try:
                getattr(r, p)()
            except Failed as e:
                check(p + ' ran', False, e)
        err = (OUT / 'Own.err').read_text()
        check('nothing on stderr', not err.strip(), err[-300:])
    finally:
        r.g.kill()
    if not bad: shutil.rmtree(OUT / 'home', ignore_errors=True)
    print('e2e_remote: %d failures, %.0f s' % (len(bad), time.time() - t))
    sys.exit(bool(bad))
