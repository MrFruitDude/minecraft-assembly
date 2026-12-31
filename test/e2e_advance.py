"""Advancements in the real test build: deeds on a stone platform in the sky, then the world's advancements file. Which criterion
each deed meets was read off the install's own advancements by hand (docs/PARITY-advance.md).
usage: e2e_advance.py OUTDIR     exit 0 when every check passed. E2E_BIN names another build, E2E_PACK another pack.
Runs the two halves in order in OUTDIR/a and OUTDIR/b. PART=a or b runs only that half."""
import glob, json, os, re, shutil, subprocess, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *

PART = os.environ.get('PART')
require_game_slot()
if not PART:
    codes, checks, failures = [], 0, 0
    for part in 'ab':
        run = subprocess.run([sys.executable, '-B', os.path.abspath(__file__), sys.argv[1]],
                             env=dict(os.environ, PART=part), stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        print(run.stdout, end='', flush=True)
        codes.append(run.returncode)
        checks += sum(line.startswith('ok  ') for line in run.stdout.splitlines())
        failures += sum(line.startswith('FAIL') for line in run.stdout.splitlines())
    print('advance e2e: %d checks, %d failed%s' % (checks, failures, '' if not any(codes) else '   exit codes %s' % codes))
    sys.exit(1 if any(codes) else 0)
OUT = os.path.join(os.path.abspath(sys.argv[1]), PART)
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
WORLD = os.path.join(OUT, 'world')
B = Blocks()
X, Y, Z = 0, 200, 0
bad = []
os.environ['DIM_OPEN'] = '1'           # test builds open the Nether only then
PACK = ['--pack', os.environ['E2E_PACK']] if os.environ.get('E2E_PACK') else []


def check(name, seen, want):
    ok = seen == want
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen %s, not %s' % (seen, want)), flush=True)
    if not ok:
        bad.append(name)


def first(name): return B.named[name]['first']
def say(text): G.send('chat ' + text); G.wait(1)


def file():
    G.send('save'); G.screen()
    f = glob.glob(os.path.join(WORLD, 'players', 'advancements', '*.json'))
    return json.load(open(f[0])) if len(f) == 1 else {}


def adv(name): return file().get('minecraft:' + name, {'criteria': {}, 'done': False})
def done(name): return adv(name)['done']
def crit(name): return sorted(c.replace('minecraft:', '') for c in adv(name)['criteria'])


def hold(item):
    s = next(s for s, v in G.inv().items() if v[0] == item and s < 9)
    G.tap(DIGITS[s]); G.wait(3)


def stand(): G.send('tp %f %f %f' % (X + .5, Y + 1, Z + .5)); G.wait(5)
def block(dx, dy, dz, name): G.send('setstate %d %d %d %d' % (X + dx, Y + dy, Z + dz, first(name)))


def start(name, *more):
    return Game(OUT, WORLD, *more, '--radius', '3', '--no-audio', *PACK, size=(960, 540), name=name)


G = start('life1', '--seed', '42', '--creative')
G.ready()
G.send('tp %f %f %f' % (X + .5, Y + 1, Z + .5))
for x in range(-4, 5):
    for z in range(-4, 5):
        block(x, 0, z, 'stone')
G.ready(); stand(); G.wait(10)
say('/gamerule spawn_mobs false')
say('/clear'); say('/gamemode survival')
G.wait(25)

if PART == 'a':
    print('-- what one has')
    check('nothing of the story yet', done('story/root'), False)
    G.send('give minecraft:crafting_table 1'); G.wait(3)
    check('a crafting table', (done('story/root'), crit('story/root')), (True, ['crafting_table']))
    check('in the way of vanilla: a date', bool(re.fullmatch(r'\d{4}-\d\d-\d\d \d\d:\d\d:\d\d [+-]\d{4}', adv('story/root')['criteria']['crafting_table'])), True)
    G.send('give minecraft:cobblestone 1'); G.wait(3)
    check('a cobblestone', done('story/mine_stone'), True)
    check('it teaches recipes', done('recipes/decorations/furnace') or bool(crit('recipes/decorations/furnace')), True)
    G.wait(5); G.shot('announced')
    G.wait(16); G.shot('toasts')          # two advancements and the recipes, slid in
    G.send('give minecraft:lava_bucket 1'); G.wait(3)
    check('a lava bucket', done('story/lava_bucket'), True)
    check('no steel', done('story/smelt_iron'), False)

    print('-- where one is')
    G.wait(20)
    b = crit('adventure/adventuring_time')
    check('one biome', len(b), 1)

    print('-- eating')
    say('/clear'); check('nothing eaten', done('husbandry/root'), False)
    G.send('give minecraft:golden_apple 1'); hold('golden_apple'); G.look(180, -60)
    G.buttons(RIGHT); G.wait(20); check('not before it is eaten', done('husbandry/root'), False)
    G.wait(18); G.buttons(0); G.wait(2)
    check('a golden apple', (done('husbandry/root'), crit('husbandry/balanced_diet')), (True, ['golden_apple']))
    say('/effect clear')

    print('-- placing')
    say('/clear'); block(2, 0, 0, 'farmland'); G.send('give minecraft:wheat_seeds 1'); hold('wheat_seeds')
    G.aim(X + 2.5, Y + .93, Z + .5); G.click(RIGHT); G.wait(3)
    check('it is planted', B.name(G.state(X + 2, Y + 1, Z)), 'wheat')
    check('a seed', crit('husbandry/plant_seed'), ['wheat'])

    print('-- a chest nobody opened yet')
    say('/setblock %d %d %d minecraft:chest{LootTable:"minecraft:chests/bastion_bridge"}' % (X, Y + 1, Z + 2))
    check('not yet', done('nether/loot_bastion'), False)
    G.aim(X + .5, Y + 1.5, Z + 2.5); G.click(RIGHT); G.wait(3); G.tap(KEY_E); G.wait(2)
    check('its loot', crit('nether/loot_bastion'), ['loot_bastion_bridge'])
    block(0, 1, 2, 'air')

    print('-- damage')
    say('/clear'); G.send('give minecraft:shield 1'); hold('shield')
    say('/summon minecraft:pig %f %d %f {NoAI:1b,Tags:["n"]}' % (X + .5, Y + 1, Z - 2.5)); G.wait(3)
    stand(); G.look(180, 0); G.buttons(RIGHT); G.wait(12)
    say('/damage @s 4 minecraft:mob_attack by @e[tag=n,limit=1]'); G.wait(25)
    check('a blow on the shield is no arrow', done('story/deflect_arrow'), False)
    say('/damage @s 4 minecraft:arrow by @e[tag=n,limit=1]'); G.wait(25)
    check('an arrow on the shield', done('story/deflect_arrow'), True)
    G.buttons(0); G.wait(2)
    say('/clear'); G.send('give minecraft:totem_of_undying 1'); hold('totem_of_undying')
    say('/damage @s 50 minecraft:generic'); G.wait(5)
    check('a totem', (done('adventure/totem_of_undying'), G.vit()['dead']), (True, 0))
    say('/effect clear')

    print('-- blows and shots')
    say('/kill @e[type=pig]'); G.wait(30); say('/clear'); stand()
    check('a command kills for nobody', done('adventure/root'), False)
    say('/time set midnight')                # by day the zombie may burn before the blow
    G.send('give minecraft:diamond_sword 1'); hold('diamond_sword')
    say('/summon minecraft:zombie %f %d %f {NoAI:1b,Health:1f,Silent:1b}' % (X + .5, Y + 1, Z - 1.5)); G.wait(20)
    G.aim(X + .5, Y + 1.5, Z - 1.5); G.wait(2); G.click(LEFT); G.wait(5)
    check('a zombie', (done('adventure/root'), done('adventure/kill_a_mob'), crit('adventure/kill_all_mobs')), (True, True, ['zombie']))
    check('no arrow yet', done('adventure/shoot_arrow'), False)
    say('/clear'); G.send('give minecraft:bow 1'); G.send('give minecraft:arrow 3'); hold('bow')
    say('/summon minecraft:pig %f %d %f {NoAI:1b}' % (X + .5, Y + 1, Z - 3.5)); G.wait(25)
    G.aim(X + .5, Y + 1.5, Z - 3.5); G.buttons(RIGHT); G.wait(25); G.buttons(0); G.wait(15)
    check('an arrow', done('adventure/shoot_arrow'), True)
    say('/kill @e[type=!player]'); G.wait(30)

    print('-- clicks')
    say('/clear'); say('/setblock %d %d %d minecraft:copper_trapdoor[half=top]' % (X, Y + 1, Z - 2)); G.send('give minecraft:honeycomb 1'); hold('honeycomb')
    was = G.state(X, Y + 1, Z - 2)
    G.aim(X + .5, Y + 1.9, Z - 1.5); G.click(RIGHT); G.wait(3)
    check('a trapdoor opens and takes no wax', (G.state(X, Y + 1, Z - 2) != was, B.name(G.state(X, Y + 1, Z - 2)), done('husbandry/wax_on')), (True, 'copper_trapdoor', False))
    say('/clear'); block(0, 1, -2, 'copper_block'); G.send('give minecraft:honeycomb 1'); hold('honeycomb')
    G.aim(X + .5, Y + 1.5, Z - 1.5); G.click(RIGHT); G.wait(3)
    check('waxed', (B.name(G.state(X, Y + 1, Z - 2)), done('husbandry/wax_on'), done('husbandry/wax_off')), ('waxed_copper_block', True, False))
    say('/clear'); G.send('give minecraft:diamond_axe 1'); hold('diamond_axe')
    G.aim(X + .5, Y + 1.5, Z - 1.5); G.click(RIGHT); G.wait(3)
    check('and scraped', (B.name(G.state(X, Y + 1, Z - 2)), done('husbandry/wax_off')), ('copper_block', True))
    block(0, 1, -2, 'air')
    say('/clear'); G.send('give minecraft:water_bucket 1'); hold('water_bucket')     # armadillos are not in the game yet
    say('/summon minecraft:cod %f %d %f {NoAI:1b,PersistenceRequired:1b}' % (X + .5, Y + 1, Z - 1.5)); G.wait(5)
    check('no fish yet', done('husbandry/tactical_fishing'), False)
    G.aim(X + .5, Y + 1.15, Z - 1.5); G.click(RIGHT); G.wait(3)
    check('a cod in a bucket', ('cod_bucket' in [v[0] for v in G.inv().values()], done('husbandry/tactical_fishing')), (True, True))
    say('/kill @e[type=!player]'); G.wait(30)
    check('the game ends well', G.quit(), 0)

if PART == 'b':
    print('-- what is made')
    FRONT = '%d %d %d' % (X, Y + 1, Z + 2)
    def station(block, *items):
        """That block in front of the player, only these items in the hotbar, and a click on it"""
        say('/clear'); say('/setblock %s minecraft:air' % FRONT); say('/setblock %s minecraft:%s' % (FRONT, block)); stand()
        for i, item in enumerate(items):
            say('/item replace entity @s hotbar.%d with minecraft:%s' % (i, item))
        G.tap(DIGITS[8]); G.aim(X + .5, Y + 1.4, Z + 2.5); G.click(RIGHT); G.wait(2)
        check('%s opens' % block.split('{')[0], G.menu()['open'], 1)
    def at(x, y, mods=0):
        """A click on a station's slot, by its place in the panel"""
        s = G.gui_scale(); w, h = -(-960 // s), -(-540 // s)
        G.send('mouse %d %d' % (((w - 176) // 2 + x + 8) * s, ((h - 166) // 2 + y + 8) * s)); G.wait(1)
        G.send('press 0 %d' % mods); G.wait(1)
    def close(): G.tap(KEY_E); G.wait(2)


    station('crafting_table', 'angler_pottery_sherd 4')
    G.press('table', 37)
    for s in (2, 4, 6, 8):
        G.press('table', s, 1)
    check('no pot before it is taken', done('adventure/craft_decorated_pot_using_only_sherds'), False)
    G.press('table', 0); check('a pot of sherds', done('adventure/craft_decorated_pot_using_only_sherds'), True); close()
    station('smithing_table', 'coast_armor_trim_smithing_template', 'iron_chestplate', 'diamond')
    for i in range(3):
        at(8 + 18 * i, 142, 1)
    check('no trim before it is taken', done('adventure/trim_with_any_armor_pattern'), False)
    at(98, 48); check('a trim', done('adventure/trim_with_any_armor_pattern'), True); close()
    POTION = 'minecraft:potion[potion_contents="minecraft:water"]'
    station('chest')
    for i in range(2):
        say('/item replace block %s container.%d with %s' % (FRONT, i, POTION))
    G.press('chest', 0); G.press('chest', 30); G.press('chest', 1, 0, 1)
    check('two potions out of a chest', [v[0] for v in G.inv().values()].count('potion'), 2); close()
    check('are not brewed', done('nether/brew_potion'), False)
    say('/clear'); say('/item replace entity @s hotbar.0 with ' + POTION)
    G.tap(KEY_E); G.wait(2); G.press('inventory', 36); G.press('inventory', 1); G.press('inventory', 1); G.press('inventory', 9); G.press('inventory', 9, 0, 1); close()
    check('nor one moved about', done('nether/brew_potion'), False)
    station('brewing_stand')
    say('/item replace block %s container.0 with minecraft:glass_bottle' % FRONT)
    say('/item replace block %s container.1 with minecraft:potion[potion_contents="minecraft:water"]' % FRONT)
    at(56, 51, 1); check('a bottle is no potion', done('nether/brew_potion'), False)
    at(79, 58, 1); check('a potion', done('nether/brew_potion'), True); close()
    GLASS = 'recipes/building_blocks/glass'
    station('furnace{Items:[{Slot:2b,id:"minecraft:glass",count:3}],RecipesUsed:{"minecraft:glass":3}}')
    check('glass is not known', 'has_the_recipe' in crit(GLASS), False)
    G.press('furnace', 2); check('taken out of the furnace it is', 'has_the_recipe' in crit(GLASS), True); close()
    block(0, 1, 2, 'air')

    print('-- honey')
    for y in range(1, 24):
        block(3, y, -3, 'honey_block')
    G.send('tp %f %f %f' % (X + 2.7, Y + 20, Z - 2.5)); G.look(-90, 0); G.input(FWD); G.wait(45); G.input(0)
    check('slid down', (done('adventure/honey_block_slide'), G.vit()['dead']), (True, 0))

    print('-- the effect that lifts')
    stand(); xp = G.vit()
    say('/effect give @s minecraft:levitation 30 30'); G.wait(60)
    check('fifty blocks up', (G.pos()[1] > Y + 51, done('end/levitate')), (True, True))
    now = G.vit()
    check('and its experience', (now['level'], now['xp'] > 0) > (xp['level'], False), True)
    say('/effect clear'); stand()

    print('-- by command')
    say('/advancement grant @s only minecraft:story/smelt_iron')
    check('granted', done('story/smelt_iron'), True)
    print('-- the screen')
    KEY_L, SC_ADV = 37, 28                  # kVK_ANSI_L, ui.inc
    G.wait(20); G.tap(KEY_L); G.wait(2)
    check('its key opens it', G.screen(), SC_ADV); G.shot('screen')
    G.tap(KEY_L); G.wait(2); check('and closes it', G.screen(), 0)
    say('/advancement revoke @s only minecraft:story/smelt_iron')
    check('revoked', 'minecraft:story/smelt_iron' in file(), False)

    print('-- another dimension')
    say('/gamemode creative')
    check('not there yet', (done('nether/root'), done('story/enter_the_nether')), (False, False))
    say('/execute in minecraft:the_nether run tp @s %d 120 %d' % (X, Z)); G.ready(); G.wait(25)
    check('the Nether', (done('nether/root'), done('story/enter_the_nether')), (True, True))
    check('its biome', len(crit('nether/explore_nether')), 1)
    check('no long way yet', done('nether/fast_travel'), False)
    before = file()
    check('the game ends well', G.quit(), 0)

    print('-- the next day')
    G = start('life2'); G.ready(); G.wait(5)
    check('everything is still there', {k: v for k, v in file().items() if v == before.get(k)} == before, True)
    say('/execute in minecraft:overworld run tp @s 7200 200 0'); G.ready(); G.wait(5)
    check('the place he left is remembered: a long way', done('nether/fast_travel'), True)
    say('/gamemode survival'); say('/effect clear')
    say('/advancement revoke @s only minecraft:adventure/root')     # done, it would not count anything more
    G.send('tp 7200 250 0'); G.wait(2)
    say('/summon minecraft:pig 7202 250 0 {NoAI:1b,NoGravity:1b,Tags:["n"]}'); G.wait(2)
    say('/damage @s 100 minecraft:mob_attack by @e[tag=n,limit=1]'); G.wait(5)
    check('killed by a pig', (G.vit()['dead'], crit('adventure/root')), (1, ['killed_by_something']))
    G.quit()

sys.exit(1 if bad else 0)
