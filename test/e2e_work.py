"""The workstations in the real test build, with the mouse and keys of a player on a stone floor in the air.
usage: e2e_work.py OUTDIR [PART..]     exit 0 when every check passed
Parts: enchant anvil brewing others beacon maps. The expected offers are vanilla's own: build/t_work/oracle/ench_out.txt (see test/t_work.s)."""
import glob, gzip, os, shutil, struct, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *

OUT = os.path.abspath(sys.argv[1])
WORLD = os.path.join(OUT, 'world')
ORACLE = os.path.join(ROOT, 'build/t_work/oracle/ench_out.txt')
PARTS = sys.argv[2:]
B, bad = Blocks(), []
MK_ENCHANT = 11
Y = 150
F = Y + 1
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
G = Game(OUT, WORLD, '--seed', '42', '--creative', name='work')


def part(n): return not PARTS or n in PARTS
def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok:
        bad.append(name)
    return ok


def cmd(line): G.send('chat /' + line)
def put(x, y, z, block): cmd('setblock %d %d %d minecraft:%s' % (x, y, z, block))
def stand(x, z): G.send('tp %f %f %f' % (x + .5, F, z + .5)); G.wait(3)
def use(x, y, z, wait=4): G.aim(x, y, z); G.wait(1); G.click(RIGHT); G.wait(wait)


def nbt(path):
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


KEY = b'\x03\x00\x06XpSeed'
def player_file():
    """the file the player is saved in"""
    for p in [os.path.join(WORLD, 'level.dat')] + glob.glob(os.path.join(WORLD, '**/*.dat'), recursive=True):
        if KEY in gzip.open(p).read():
            return p
def player():
    d = nbt(player_file())
    return d.get('Data', {}).get('Player', d)
def seed(n):
    p = player_file(); d = gzip.open(p).read(); at = d.index(KEY) + len(KEY)
    with gzip.open(p, 'wb') as f:
        f.write(d[:at] + struct.pack('>i', n) + d[at + 4:])


def reopen(change=None):
    global G
    check('saved and closed', G.quit() == 0)
    if change:
        change()
    G = Game(OUT, WORLD, name='work2'); G.ready(); G.send('spawning 0'); G.wait(3)


# the panel is 176 x 166 in the middle of the window
def at(x, y):
    s = G.gui_scale()
    w, h = -(-G.size[0] // s), -(-G.size[1] // s)
    return ((w - 176) // 2 + x) * s, ((h - 166) // 2 + y) * s
def press(x, y, button=0, mods=0):
    G.send('mouse %d %d' % at(x, y)); G.wait(1)
    G.send('press %d %d' % (button, mods)); G.wait(2)
def hot(n): return 16 + n * 18, 150             # the middle of hotbar slot n


def offers(sd, shelves, item):
    """vanilla's three offers: cost, clue, what it gives"""
    r = []
    for line in open(ORACLE):
        f = line.split()
        if f[:5] == [str(sd), str(shelves), 'minecraft:' + item, '0', '-']:
            r.append((int(f[6]), f[7], {} if f[8] == '-' else {e.rsplit(':', 1)[0]: int(e.rsplit(':', 1)[1]) for e in f[8].split(',')}))
    return r


def shelves(n):
    """n bookshelves around the table at 8 F 8, from the ones vanilla counts"""
    k = 0
    for y in (0, 1):
        for z in range(-2, 3):
            for x in range(-2, 3):
                if max(abs(x), abs(z)) == 2 and (x, z) not in ((0, -2), (-1, -2), (1, -2)):
                    put(8 + x, F + y, 8 + z, 'bookshelf' if k < n else 'air'); k += 1


def enchant():
    print('-- the enchanting table')
    shelves(15); put(8, F, 8, 'enchanting_table')
    cmd('clear'); cmd('give @s minecraft:diamond_sword'); cmd('give @s minecraft:lapis_lazuli 20'); cmd('give @s minecraft:book 3')
    cmd('gamemode survival'); cmd('experience set @s 30 levels'); G.wait(4)
    stand(8, 6)
    check('30 levels', G.vit()['level'] == 30, G.vit())
    reopen(lambda: seed(1))
    use(8.5, F + .7, 8.2)
    m = G.menu()
    check('the table opens', m['open'] == 1 and m['kind'] == MK_ENCHANT, m)
    check('with the saved seed and no offers', m['data'] == [0, 0, 0, 1], m['data'])
    press(*hot(0), 0, SHIFT); press(*hot(1), 0, SHIFT)
    m, want = G.menu(), offers(1, 15, 'diamond_sword')
    check('Shift puts sword and lapis in', m['slots'].get(0) == ('diamond_sword', 1, 0) and m['slots'].get(1) == ('lapis_lazuli', 20, 0), m)
    check("the costs are vanilla's", m['data'][:3] == [w[0] for w in want], (m['data'], want))
    G.shot('offers')
    G.tap(ESC); G.wait(2)
    check('closing gives both back', sorted(G.inv().values()) == [('book', 3, 0), ('diamond_sword', 1, 0), ('lapis_lazuli', 20, 0)], G.inv())
    use(8.5, F + .7, 8.2)
    for i in range(9):                          # they may have come back to other slots
        if G.inv().get(i, ('',))[0] in ('diamond_sword', 'lapis_lazuli'):
            press(*hot(i), 0, SHIFT)
    check('the offers are the same again', G.menu()['data'][:3] == [w[0] for w in want], G.menu())
    press(100, 14 + 2 * 19 + 9)                 # the third
    m = G.menu()
    check('it takes three levels', G.vit()['level'] == 27, G.vit())
    check('and three lapis', m['slots'].get(1) == ('lapis_lazuli', 17, 0), m)
    check('the seed is another', m['data'][3] != 1, m['data'])
    check('an enchanted sword has no offers', m['data'][:3] == [0, 0, 0], m['data'])
    G.shot('enchanted')
    s = m['data'][3]
    G.tap(ESC); G.wait(2)
    reopen()
    p = player()
    sword = [i for i in p['Inventory'] if i['id'] == 'minecraft:diamond_sword']
    check("the sword has vanilla's enchantments", len(sword) == 1 and sword[0].get('components', {}).get('minecraft:enchantments') == want[2][2],
          (sword, want[2][2]))
    check('the new seed is saved', p['XpSeed'] == s, (p['XpSeed'], s))
    shelves(0); G.wait(3)
    print('-- no shelves, a book')
    check('saved', G.quit() == 0); seed(1)
    start_again()
    use(8.5, F + .7, 8.2)
    i = [k for k, v in G.inv().items() if v[0] == 'book'][0]
    press(*hot(i), 0, SHIFT)
    m, want = G.menu(), offers(1, 0, 'book')
    check('one book goes in', m['slots'].get(0) == ('book', 1, 0) and G.count('book') == 2, m)
    check("the costs without shelves are vanilla's", m['data'][:3] == [w[0] for w in want], (m['data'], want))
    press(100, 14 + 9)
    check('without lapis nothing happens', G.menu()['slots'].get(0) == ('book', 1, 0) and G.vit()['level'] == 27, G.menu())
    G.tap(ESC); G.wait(2)


MK_ANVIL, MK_BREWING = 10, 12
def give(*items):
    """into the hotbar, from the first slot on"""
    cmd('clear')
    for i in items: cmd('give @s minecraft:' + i)
    G.wait(4)
def find(item): return [k for k, v in sorted(G.inv().items()) if v[0] == item][0]
def shift(item): press(*hot(find(item)), 0, SHIFT)
def slot(i): return G.menu()['slots'].get(i, ('', 0, 0))
def saved(item): return [i for i in player()['Inventory'] if i['id'] == 'minecraft:' + item]


def anvil():
    print('-- the anvil')
    put(8, F, 8, 'anvil'); cmd('gamemode survival'); cmd('experience set @s 30 levels')
    give('iron_sword', 'enchanted_book[stored_enchantments={"minecraft:sharpness":3}]'); stand(8, 6)
    use(8.5, F + .5, 8.5)
    check('the anvil opens', G.menu()['kind'] == MK_ANVIL and G.menu()['open'] == 1, G.menu())
    shift('iron_sword'); shift('enchanted_book')
    check('three levels for sharpness III', G.menu()['data'][0] == 3 and slot(2)[0] == 'iron_sword', G.menu())
    for _ in range(12): G.send('key 51 0')
    G.send('type Blade'); G.wait(2)
    check('and one for the name', G.menu()['data'][0] == 4, G.menu())
    G.shot('anvil')
    press(134 + 8, 47 + 8, 0, SHIFT)
    check('paid and taken', G.vit()['level'] == 26 and G.count('iron_sword') == 1 and not slot(0)[1] and not slot(1)[1], (G.vit(), G.menu()))
    G.tap(ESC); G.wait(2)
    reopen()
    c = saved('iron_sword')[0].get('components', {})
    check('sharpness, name and earlier work are saved', c.get('minecraft:enchantments') == {'minecraft:sharpness': 3} and
          'Blade' in str(c.get('minecraft:custom_name')) and c.get('minecraft:repair_cost') == 1, c)
    # it wears out, 12 in 100 each time: chipped, and still open
    put(8, F, 8, 'anvil[facing=west]'); cmd('experience set @s 500 levels'); give('dirt')
    use(8.5, F + .5, 8.5)
    n = 0
    while B.name(G.state(8, F, 8)) == 'anvil' and n < 90:
        shift('dirt'); G.send('type x'); G.wait(1); press(134 + 8, 47 + 8, 0, SHIFT); n += 1
    st = G.state(8, F, 8)
    check('an anvil chips after a while', B.name(st) == 'chipped_anvil' and B.props(st).get('facing') == 'west', (n, B.name(st), B.props(st)))
    shift('dirt'); G.send('type y'); G.wait(2)
    check('and stays open and works on', G.menu()['open'] == 1 and G.menu()['data'][0] > 0, (n, G.menu()))
    G.tap(ESC); G.wait(2)
    check('the dirt is back', G.count('dirt') == 1, G.inv())


def brewing():
    print('-- the brewing stand')
    put(8, F, 8, 'air'); put(8, F, 8, 'brewing_stand'); cmd('gamemode survival'); stand(8, 6)
    water = 'potion[potion_contents="minecraft:water"]'
    give('blaze_powder', 'nether_wart 2', water, water)
    use(8.5, F + .3, 8.5)
    check('the stand opens', G.menu()['kind'] == MK_BREWING and G.menu()['open'] == 1, G.menu())
    shift('blaze_powder'); shift('nether_wart'); shift('potion'); shift('potion')
    m = G.menu()
    check('all goes where it belongs', slot(0)[0] == slot(1)[0] == 'potion' and slot(3)[:2] == ('nether_wart', 2) and not slot(4)[1], m)
    check('it brews, 19 of 20 left', 300 < m['data'][0] <= 400 and m['data'][1:] == [19, 400, 20], m)
    G.wait(100); G.shot('brewing')
    G.tap(ESC); G.wait(2)
    p = B.props(G.state(8, F, 8))
    check('the block shows two bottles', [p.get('has_bottle_%d' % i) for i in range(3)] == ['true', 'true', 'false'], p)
    reopen()
    use(8.5, F + .3, 8.5)
    a = G.menu()['data'][0]
    check('after loading it goes on', 50 < a < m['data'][0] - 100 and slot(0)[0] == 'potion', G.menu())
    G.wait(a + 5)
    check('one wart is used', slot(3)[:2] == ('nether_wart', 1) and G.menu()['data'][0] == 0, G.menu())
    x, y = 56 + 8, 51 + 8
    press(x, y, 0, SHIFT); press(79 + 8, 58 + 8, 0, SHIFT)
    G.tap(ESC); G.wait(3)
    p = B.props(G.state(8, F, 8))
    check('the bottles are gone from the block', p.get('has_bottle_0') == 'false' == p.get('has_bottle_1'), p)
    cmd('setblock 8 %d 8 minecraft:air destroy' % F); G.wait(2)      # without `destroy` the command throws the contents away
    stand(8, 8); G.wait(25)
    check('broken, it drops the wart and itself', G.count('nether_wart') == G.count('brewing_stand') == 1, G.inv())
    reopen()
    got = [i.get('components', {}).get('minecraft:potion_contents') for i in saved('potion')]
    check('two awkward potions', len(got) == 2 and all(g in ('minecraft:awkward', {'potion': 'minecraft:awkward'}) for g in got), got)


def others():
    def open_(block, kind, *items):
        print('-- ' + block.split('[')[0])
        put(8, F, 8, 'air'); put(8, F, 8, block); give(*items); stand(8, 6)
        use(8.5, F + .3, 8.5)
        return check('it opens', G.menu()['open'] == 1 and G.menu()['kind'] == kind, G.menu())
    def close(): G.tap(ESC); G.wait(2)
    cmd('gamemode survival')
    if open_('stonecutter', 9, 'stone 4'):
        shift('stone'); G.wait(2); press(52 + 8, 14 + 9)
        check('the first recipe makes something', slot(1)[1] > 0, G.menu())
        G.shot('stonecutter')
        press(143 + 8, 33 + 8)
        check('taking it uses one stone', slot(0)[:2] == ('stone', 3), G.menu()); close()
        check('the rest comes back', G.count('stone') == 3, G.inv())
    if open_('grindstone[face=floor]', 13, 'iron_sword[enchantments={"minecraft:sharpness":2}]'):
        shift('iron_sword')
        check('a result', slot(2)[0] == 'iron_sword', G.menu())
        G.shot('grindstone')
        press(129 + 8, 34 + 8, 0, SHIFT); close(); G.wait(30)
        check('one sword is left', G.count('iron_sword') == 1, G.inv())
        reopen(); s = saved('iron_sword')
        check('without the enchantment', len(s) == 1 and 'minecraft:enchantments' not in s[0].get('components', {}), s)
    if open_('smithing_table', 14, 'netherite_upgrade_smithing_template', 'diamond_chestplate', 'netherite_ingot'):
        for i in ('netherite_upgrade_smithing_template', 'diamond_chestplate', 'netherite_ingot'): shift(i)
        check('it makes netherite', slot(3)[0] == 'netherite_chestplate', G.menu())
        G.shot('smithing')
        press(98 + 8, 48 + 8, 0, SHIFT)
        check('all three are used', not any(slot(i)[1] for i in range(4)), G.menu()); close()
    if open_('loom', 15, 'white_banner', 'red_dye 2'):
        shift('white_banner'); shift('red_dye'); G.wait(2)
        press(60 + 14 + 7, 13 + 7)
        check('a pattern makes a banner', slot(3)[0] == 'white_banner', G.menu())
        G.shot('loom')
        press(143 + 8, 57 + 8, 0, SHIFT)
        check('it used banner and dye', not slot(0)[1] and slot(1)[:2] == ('red_dye', 1), G.menu()); close()
        reopen(); b = saved('white_banner')
        check('the banner is saved with its pattern', len(b) == 1 and 'minecraft:banner_patterns' in b[0].get('components', {}), b)
    if open_('cartography_table', 16, 'paper 2'):
        shift('paper')
        check('paper goes into the second slot', slot(1)[:2] == ('paper', 2), G.menu())
        G.shot('cartography'); close()
        check('and comes back', G.count('paper') == 2, G.inv())


def beacon():
    print('-- the beacon')
    def bpress(x, y, button=0, mods=0):         # its window is 230 x 219
        s = G.gui_scale(); w, h = -(-G.size[0] // s), -(-G.size[1] // s)
        G.send('mouse %d %d' % (((w - 230) // 2 + x) * s, ((h - 219) // 2 + y) * s)); G.wait(1)
        G.send('press %d %d' % (button, mods)); G.wait(2)
    def effects():
        r = player().get('active_effects', [])
        return {e['id']: (e.get('amplifier', 0), e.get('duration'), e.get('ambient', 0)) for e in r}
    cmd('gamemode survival'); put(8, F, 8, 'air')
    for n in range(1, 5):
        cmd('fill %d %d %d %d %d %d minecraft:iron_block' % (8 - n, F - n, 8 - n, 8 + n, F - n, 8 + n))
    put(8, F, 8, 'beacon'); give('emerald 5'); stand(8, 6); G.wait(170)
    use(8.5, F + .5, 8.5)
    m = G.menu()
    check('it opens with four layers', m['open'] == 1 and m['kind'] == 17 and m['data'][:3] == [4, 0, 0], m)
    bpress(36 + 8, 195 + 8, 0, SHIFT)
    check('shift-click leaves a whole stack out', slot(0)[1] == 0, G.menu())
    # it went from the hotbar to the first row above: take it from there, leave one, put the rest back
    bpress(36 + 8, 137 + 8); bpress(136 + 8, 110 + 8); bpress(36 + 8, 137 + 8)
    check('one emerald as payment', slot(0)[:2] == ('emerald', 1), G.menu())
    bpress(53 + 11, 22 + 11); G.wait(2)         # speed
    bpress(144 + 11 + 24, 47 + 11); G.wait(2)   # and more of it
    G.shot('beacon')
    bpress(164 + 11, 107 + 11); G.wait(4)
    check('confirming closes it', G.menu()['open'] == 0, G.menu())
    check('and takes the emerald', G.count('emerald') == 4, G.inv())
    G.wait(90); G.shot('beacon_on')
    def beam(name):                             # from the edge of the floor, looking at the middle of the beam
        stand(8, 0); G.aim(8.5, F + 7, 8.5); G.wait(2); G.shot(name)
    beam('beam')
    put(8, F + 2, 8, 'red_stained_glass'); put(8, F + 6, 8, 'blue_stained_glass'); G.wait(170); beam('beam_glass')
    put(8, F + 4, 8, 'stone'); G.wait(170); beam('beam_blocked')
    for y in (2, 4, 6): put(8, F + y, 8, 'air')
    G.wait(170); stand(8, 6)
    reopen()
    e = effects().get('minecraft:speed')
    check('speed II for 17 seconds, saved', bool(e) and e[0] == 1 and 200 < e[1] <= 340 and e[2] == 1, player().get('active_effects'))
    use(8.5, F + .5, 8.5); G.wait(170)
    m = G.menu()
    check('the block kept both powers', m['open'] == 1 and m['data'][0] == 4 and m['data'][1] == m['data'][2] > 0, m)
    G.tap(ESC); G.wait(2)
    put(8, F - 1, 8, 'dirt'); G.wait(400)
    use(8.5, F + .5, 8.5)
    check('without its base it has no layers', G.menu()['data'][0] == 0, G.menu())
    G.tap(ESC); G.wait(2)
    reopen()
    check('and the speed ran out', 'minecraft:speed' not in effects(), player().get('active_effects'))


def maps():
    print('-- maps')
    def mapfile(i): return nbt(os.path.join(WORLD, 'data/minecraft/maps/%d.dat' % i))['data']
    def painted(i): return sum(1 for c in mapfile(i)['colors'] if c)
    def ids(): return sorted((i['components']['minecraft:map_id'], i.get('count', 1)) for i in saved('filled_map'))
    def last(): return nbt(os.path.join(WORLD, 'data/minecraft/maps/last_id.dat'))['data']['map']
    def hold(item): G.tap(DIGITS[find(item)]); G.wait(2)           # a number key
    cmd('fill 7 %d 7 9 %d 9 minecraft:stone' % (F - 1, F - 1))     # what the beacon stood on
    put(8, F, 8, 'air'); cmd('gamemode survival'); give('map'); stand(8, 8); hold('map')
    G.look(0, -60); G.wait(1); G.click(RIGHT); G.wait(40)
    check('the empty map became a filled one', G.count('filled_map') == 1 and G.count('map') == 0, G.inv())
    G.look(0, 40); G.wait(3); G.shot('map_in_hand')
    reopen()
    m = mapfile(0); px = [c & 255 for c in m['colors']]
    check('number 0, around the origin', last() == 0 and ids() == [(0, 1)] and (m['xCenter'], m['zCenter'], m.get('scale', 0)) == (0, 0, 0), (last(), ids(), m['xCenter'], m['zCenter']))
    floor = [px[(64 + z) * 128 + 64 + x] >> 2 for z in range(1, 16) for x in range(1, 16)]
    check('the stone floor is stone', floor.count(11) >= 220, floor)
    a = painted(0)
    check('land around it is painted', a > 5000, a)
    b = [px[z * 128 + x] for x, z in ((0, 0), (127, 0), (0, 127), (127, 127))]
    check('and its corners too: all within 128 blocks', all(b), b)
    # a banner is noted, and forgotten with a second click
    cmd('gamemode survival'); put(8, F, 11, 'white_banner'); stand(8, 8); hold('filled_map')
    use(8.5, F + 1, 11.5); reopen()
    n = mapfile(0).get('banners', [])
    check('the banner is on the map', [(q['pos'], q.get('color', 'white')) for q in n] == [([8, F, 11], 'white')], n)
    put(8, F, 11, 'air')
    # the cartography table: larger, copied, locked
    put(8, F, 8, 'cartography_table'); stand(8, 6)
    cmd('give @s paper 1'); cmd('give @s map 1'); cmd('give @s glass_pane 1'); G.wait(4)
    use(8.5, F + .5, 8.5)
    shift('filled_map'); shift('paper')
    check('paper makes a larger map', slot(2)[:2] == ('filled_map', 1), G.menu()); G.shot('cartography_map')
    press(145 + 8, 39 + 8, 0, SHIFT)
    check('both are used', not slot(0)[1] and not slot(1)[1] and G.count('filled_map') == 1, (G.menu(), G.inv()))
    shift('filled_map'); shift('map')
    press(145 + 8, 39 + 8, 0, SHIFT)
    check('an empty map makes two', G.count('filled_map') == 2, G.inv())
    G.tap(ESC); G.wait(2); reopen()
    check('number 1, two of it', ids() == [(1, 2)] and last() == 1, (ids(), last()))
    m = mapfile(1)
    check('one scale up, and empty', m.get('scale') == 1 and (m['xCenter'], m['zCenter']) == (64, 64) and not any(m['colors']), (m.get('scale'), m['xCenter'], m['zCenter']))
    stand(8, 6); hold('filled_map'); G.wait(40); reopen(); a = mapfile(1)['colors']
    check('held, it is painted, but not to its far corner', sum(map(bool, a)) > 4000 and not a[-1], sum(map(bool, a)))
    use(8.5, F + .5, 8.5); shift('filled_map'); shift('glass_pane')
    press(145 + 8, 39 + 8); press(8 + 8, 84 + 8); G.wait(2)       # taken with the mouse and put into the bag
    G.tap(ESC); G.wait(2); reopen()
    check('glass locks a copy, number 2', ids() == [(1, 1), (2, 1)] and mapfile(2).get('locked') == 1 and last() == 2, (ids(), last()))
    check('with the picture of the first', sum(p != q for p, q in zip(mapfile(2)['colors'], a)) < 100, (painted(2), sum(p != q for p, q in zip(mapfile(2)['colors'], a))))
    # eight sheets of paper around a map on the crafting table
    put(8, F, 8, 'crafting_table'); cmd('clear'); cmd('give @s filled_map[map_id=1]'); cmd('give @s paper 8'); G.wait(4)
    stand(8, 6); use(8.5, F + .5, 8.5)
    def cell(s, button=0, mods=0): G.press('table', s, button, mods); G.wait(1)
    cell(37 + find('filled_map')); cell(5); cell(37 + find('paper'))
    for c in (1, 2, 3, 4, 6, 7, 8, 9): cell(c, 1)
    check('a larger map can be made', slot(0)[:2] == ('filled_map', 1), G.menu())
    cell(0, 0, SHIFT)
    check('the table is empty', G.count('filled_map') == 1 and G.count('paper') == 0, (G.menu(), G.inv()))
    G.tap(ESC); G.wait(2); reopen()
    check('Shift-click takes two numbers, as in vanilla', ids() == [(3, 1)] and last() == 4 and mapfile(3).get('scale') == 2, (ids(), last()))


def start_again():
    global G
    G = Game(OUT, WORLD, name='work3'); G.ready(); G.send('spawning 0'); G.wait(3)


try:
    G.ready(); G.send('spawning 0'); G.send('tp 8.5 %d 8.5' % (Y + 12)); G.ready()
    cmd('gamerule advance_time false'); cmd('time set noon')
    cmd('fill 0 %d 0 16 %d 16 minecraft:air' % (F, F + 6)); cmd('fill 0 %d 0 16 %d 16 minecraft:stone' % (Y - 1, Y))
    stand(8, 5)
    for f in (enchant, anvil, brewing, others, beacon, maps):
        if part(f.__name__):
            f()
    check('the end is saved', G.quit() == 0)
finally:
    G.kill()
print('%d failed' % len(bad) if bad else 'all passed')
sys.exit(bool(bad))
