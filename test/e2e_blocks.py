"""Blocks that do something when they are used, in the real test build: with the keys and buttons of a player, on a
stone floor in the air. usage: e2e_blocks.py OUTDIR [PART..]     exit 0 when every check passed
Parts: bed fill hold hives power dispense adventure basic steps odds crafter trees bigtrees grow sculk spawner command structure campfire geyser handy eggs; all of them without a name. Parts may run side by side in their own OUTDIR"""
import os, shutil, sys
from collections import Counter
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *

OUT = os.path.abspath(sys.argv[1])
B, bad = Blocks(), []
PARTS = sys.argv[2:]
def part(n): return not PARTS or n in PARTS
Y = 150                                 # the floor; x 0..16, z 0..16
shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
G = Game(OUT, os.path.join(OUT, 'world'), '--seed', '42', '--creative', name='blocks')


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok:
        bad.append(name)


def cmd(line): G.send('chat /' + line)
def at(*c): s = G.state(*c); return B.name(s), B.props(s)
def stand(x, z): G.send('tp %f %f %f' % (x + .5, Y + 1, z + .5)); G.wait(3)


def hold(item, n=1):
    cmd('clear'); cmd('give @s minecraft:%s %d' % (item, n)); G.tap(DIGITS[0]); G.wait(2)


def use(x, y, z, wait=6): G.aim(x, y, z); G.wait(1); G.click(RIGHT); G.wait(wait)


def ents(kind=None): return [e for e in G.ents(kind) if e['pos'][1] > Y - 8]     # not what lies in the caves below
def left(): return [(i, n) for i, n, _ in G.inv().values()]


G.ready()
G.send('spawning 0')
G.send('tp 8.5 %d 8.5' % (Y + 12)); G.ready()
F = Y + 1

def reopen():
    global G
    check('saved and closed', G.quit() == 0)
    G = Game(OUT, os.path.join(OUT, 'world'), name='blocks2'); G.ready(); G.send('spawning 0')


def fresh():
    """what every part begins with: the bare floor, noon, nothing in hand, a healthy player in the middle of it"""
    if G.screen(): G.tap(ESC); G.wait(2)
    cmd('gamerule advance_time false'); cmd('time set noon'); cmd('gamemode creative')
    cmd('gamerule random_tick_speed 0')     # dry farmland without a crop may turn back to dirt at any moment
    G.send('tp 8.5 %d 8.5' % (F + 8)); G.ready()
    cmd('fill 0 %d 0 16 %d 16 minecraft:air' % (F, F + 6)); cmd('fill 0 %d 0 16 %d 16 minecraft:stone' % (Y - 1, Y))
    cmd('kill @e[type=!player]'); cmd('clear'); cmd('effect clear @s'); cmd('spawnpoint @s 8 %d 8' % F)
    stand(8, 8); G.look(0, 30); cmd('gamemode survival'); G.wait(5)


def basic():
    print('-- doors and switches')
    hold('oak_door'); G.look(0, 30); use(8.5, F, 10.5)
    check('a door has two halves', at(8, F, 10)[1].get('half') == 'lower' and at(8, F + 1, 10)[1].get('half') == 'upper', (at(8, F, 10), at(8, F + 1, 10)))
    check('and is used up', left() == [], left())
    d = at(8, F, 10)[1]; use(8.5, F + .7, 10.1)
    check('a click opens both', at(8, F, 10)[1].get('open') == at(8, F + 1, 10)[1].get('open') == 'true' and d.get('open') == 'false', at(8, F, 10))
    G.shot('door')
    cmd('setblock 11 %d 8 minecraft:redstone_lamp' % F); hold('lever'); use(11, F + .5, 8.5)
    check('a lever on the lamp', at(10, F, 8)[0] == 'lever', at(10, F, 8))
    use(10.9, F + .5, 8.5)
    check('lights it', at(11, F, 8)[1].get('lit') == 'true', at(11, F, 8))
    use(10.9, F + .5, 8.5); G.wait(6)
    check('and puts it out', at(11, F, 8)[1].get('lit') == 'false', at(11, F, 8))
    hold('stone_button'); use(8.5, F, 6.5); use(8.5, F + .1, 6.5, 2)
    check('a button goes in', at(8, F, 6)[1].get('powered') == 'true', at(8, F, 6))
    G.wait(22); check('and comes out', at(8, F, 6)[1].get('powered') == 'false', at(8, F, 6))
    hold('note_block'); use(6.5, F, 8.5)
    n = at(6, F, 8)[1].get('note'); use(6.5, F + .5, 8.5)
    check('a note block is tuned', (n, at(6, F, 8)[1].get('note')) == ('0', '1'), at(6, F, 8))

    print('-- buckets and tools')
    cmd('fill 0 %d 0 16 %d 16 minecraft:air' % (F, F + 3))
    hold('water_bucket'); use(8.5, F, 10.5)
    check('water is poured', at(8, F, 10)[0] == 'water' and left() == [('bucket', 1)], (at(8, F, 10), left()))
    G.wait(12); G.shot('water')
    use(8.5, F + .3, 10.5)
    check('and scooped up', left() == [('water_bucket', 1)], left())
    G.wait(60); cmd('fill 0 %d 0 16 %d 16 minecraft:air' % (F, F + 3))
    cmd('setblock 8 %d 10 minecraft:dirt' % F); hold('iron_hoe'); use(8.5, F + 1, 10.5)
    check('a hoe makes farmland', at(8, F, 10)[0] == 'farmland', at(8, F, 10))
    check('and wears', [v[2] for v in G.inv().values()] == [1], G.inv())
    hold('wheat_seeds', 3); use(8.5, F + .9, 10.5); check('seeds are sown', at(8, F + 1, 10)[0] == 'wheat', at(8, F + 1, 10))
    hold('bone_meal', 3); use(8.5, F + 1.1, 10.5)
    check('bone meal helps', int(at(8, F + 1, 10)[1].get('age', 0)) >= 2 and left() == [('bone_meal', 2)], (at(8, F + 1, 10), left()))
    cmd('setblock 10 %d 8 minecraft:oak_log' % F); hold('iron_axe'); use(10, F + .5, 8.5)
    check('an axe strips a log', at(10, F, 8)[0] == 'stripped_oak_log', at(10, F, 8))

    print('-- TNT'); stand(8, 8)              # the water pushed the player away
    cmd('fill 0 %d 0 16 %d 16 minecraft:air' % (F, F + 3))
    hold('tnt'); use(8.5, F, 11.5); check('TNT is placed', at(8, F, 11)[0] == 'tnt', at(8, F, 11))
    hold('flint_and_steel'); use(8.5, F + .5, 11.1)
    check('flint and steel light it', at(8, F, 11)[0] == 'air' and len(ents('tnt')) == 1, (at(8, F, 11), ents()))
    G.shot('tnt'); stand(1, 1); G.wait(90)
    gone = sum(at(x, Y, z)[0] == 'air' for x in range(4, 13) for z in range(7, 16))
    check('it blows a hole', gone > 4 and not ents('tnt'), (gone, ents('tnt')))
    stand(4, 8); G.look(-60, 30); G.wait(3); G.shot('hole')


def clear(): cmd('fill 0 %d 0 16 %d 16 minecraft:air' % (F, F + 3)); cmd('kill @e[type=!player]'); stand(8, 8); G.look(0, 30)
def put(x, y, z, block): cmd('setblock %d %d %d minecraft:%s' % (x, y, z, block))
def near(p, q, d=.05): return all(abs(a - b) <= d for a, b in zip(p, q))
def dropped(): return sorted(e['type'] for e in ents('item'))


def bed():
    print('-- a bed')
    clear(); hold('red_bed'); use(8.5, F, 10.5); cmd('clear')
    check('a bed has two parts', (at(8, F, 10)[1].get('part'), at(8, F, 11)[1].get('part')) == ('foot', 'head'), (at(8, F, 10), at(8, F, 11)))
    use(8.5, F + .4, 10.5)
    check('nobody sleeps by day', at(8, F, 11)[1]['occupied'] == 'false', at(8, F, 11))
    cmd('gamerule advance_time true')
    def night(): cmd('time set 14000'); G.wait(2); use(8.5, F + .4, 10.5)
    night(); G.wait(40)
    check('the player lies in it', near(G.pos(), (8.5, F + .6875, 11.5)) and at(8, F, 11)[1]['occupied'] == at(8, F, 10)[1]['occupied'] == 'true', (G.pos(), at(8, F, 11)))
    G.shot('asleep'); G.input(FWD); G.wait(10); G.input(0)
    check('and cannot walk', near(G.pos(), (8.5, F + .6875, 11.5)), G.pos())
    G.wait(60)
    t = [int(v) for v in G.ask('clock').split() if v.isdigit()]
    check('the night is slept away', t[1] < 1000, t)
    check('the player stands beside the bed', near(G.pos(), (7.5, F, 11.5)) and at(8, F, 11)[1]['occupied'] == 'false', (G.pos(), at(8, F, 11)))
    G.wait(12); G.shot('awake')
    stand(8, 8); night(); G.wait(10); G.input(SNEAK); G.wait(2); G.input(0)
    check('sneaking gets up', near(G.pos(), (7.5, F, 11.5)), G.pos())
    stand(8, 8); night(); G.wait(10); G.tap(ESC)
    check('Escape gets up, without a menu', near(G.pos(), (7.5, F, 11.5)) and G.screen() == 0, (G.pos(), G.screen()))
    t = [int(v) for v in G.ask('clock').split() if v.isdigit()]
    check('it is still night', t[1] > 14000, t)
    print('-- a new life beside the bed')
    cmd('gamerule advance_time false'); cmd('time set noon'); G.send('tp 100.5 200 100.5'); G.ready()
    G.send('hurt 1000'); G.wait(5); check('dead', G.vit()['dead'], G.vit())
    G.send('respawn'); G.ready(); G.wait(5)
    check('back beside the bed', near(G.pos(), (7.5, F, 11.5)), G.pos())
    put(8, F, 11, 'air'); G.send('hurt 1000'); G.wait(5); G.send('respawn'); G.ready(); G.wait(5)
    p = G.pos(); check('without a bed at the world spawn', abs(p[0] - 7.5) > 1 or abs(p[1] - F) > 5, p)
    print('-- the bed is remembered in the saved world')
    fresh(); hold('red_bed'); use(8.5, F, 10.5); use(8.5, F + .4, 10.5); reopen()
    G.send('tp 100.5 200 100.5'); G.ready(); G.send('hurt 1000'); G.wait(5); G.send('respawn'); G.ready(); G.wait(5)
    check('back beside the bed after a restart', near(G.pos(), (7.5, F, 11.5)), G.pos())


def fill():
    print('-- things to fill')
    clear(); put(8, F, 10, 'cauldron'); hold('water_bucket'); use(8.5, F + .6, 10.1)
    check('a bucket fills a cauldron', at(8, F, 10) == ('water_cauldron', {'level': '3'}) and left() == [('bucket', 1)], (at(8, F, 10), left()))
    hold('glass_bottle'); use(8.5, F + .6, 10.1)
    check('a bottle takes a third', at(8, F, 10)[1].get('level') == '2' and left() == [('potion', 1)], (at(8, F, 10), left()))
    put(8, F, 10, 'composter'); hold('pumpkin_pie', 8)
    for _ in range(7): use(8.5, F + .5, 10.05)
    G.wait(25); check('a composter gets full', at(8, F, 10)[1].get('level') == '8' and left() == [('pumpkin_pie', 1)], (at(8, F, 10), left()))
    cmd('clear'); use(8.5, F + .5, 10.05)
    check('and gives bone meal', at(8, F, 10)[1].get('level') == '0' and (len(dropped()) == 1 or G.count('bone_meal') == 1), (at(8, F, 10), dropped(), left()))
    clear(); put(8, F - 1, 10, 'water'); hold('lily_pad', 2); use(8.5, F - .12, 10.5)
    check('a lily pad lies on the water', at(8, F, 10)[0] == 'lily_pad' and at(8, F - 1, 10)[0] == 'water' and left() == [('lily_pad', 1)], (at(8, F, 10), at(8, F - 1, 10), left()))
    put(8, F, 10, 'air'); put(8, F - 1, 10, 'grass_block')
    clear(); put(8, F, 10, "oak_sign[rotation=8]{is_waxed:1b,allow_op_features:1b,front_text:{messages:['',{text:'go',click_event:{action:'run_command',command:'setblock ~ ~1 ~ gold_block'}},'','']}}"); use(8.5, F + .6, 10.45)
    check('a sign runs its command', at(8, F + 1, 10)[0] == 'gold_block' and at(8, F, 10)[0] == 'oak_sign', (at(8, F + 1, 10), at(8, F, 10)))
    put(8, F + 1, 10, 'air'); put(8, F, 10, 'air')


def keep():
    print('-- blocks that hold something')
    clear(); put(8, F, 10, 'jukebox'); hold('music_disc_13'); use(8.5, F + .5, 10.05)
    check('a jukebox takes a record', at(8, F, 10)[1].get('has_record') == 'true' and left() == [], (at(8, F, 10), left()))
    G.shot('jukebox'); use(8.5, F + .5, 10.05); G.wait(25)
    check('and gives it back', at(8, F, 10)[1].get('has_record') == 'false' and (dropped() or left()), (at(8, F, 10), dropped(), left()))
    clear(); put(8, F, 10, 'lectern[facing=north]'); hold('writable_book'); use(8.5, F + .5, 10.4)
    check('a lectern takes a book', at(8, F, 10)[1].get('has_book') == 'true' and left() == [], (at(8, F, 10), left()))
    clear(); put(8, F, 10, 'chiseled_bookshelf[facing=north]'); hold('book', 2); use(8.8, F + .7, 10.02)
    full = [k for k, v in at(8, F, 10)[1].items() if v == 'true']
    check('a bookshelf takes one book', len(full) == 1 and left() == [('book', 1)], (at(8, F, 10), left()))
    G.shot('bookshelf'); cmd('clear'); use(8.8, F + .7, 10.02)
    check('and gives it back', 'true' not in at(8, F, 10)[1].values() and left() == [('book', 1)], (at(8, F, 10), left()))
    clear(); put(8, F, 10, 'decorated_pot[facing=north]'); hold('stick', 3); use(8.5, F + .5, 10.1); use(8.5, F + .5, 10.1)
    check('a pot takes one at a time', left() == [('stick', 1)], left())
    G.aim(8.5, F + .5, 10.1); G.wait(20); G.click(RIGHT); G.wait(1); G.shot('pot')     # it wobbles for 7 ticks
    put(8, F, 10, 'air')
    print('-- what a block carries')
    clear(); cmd('clear'); cmd('give @s minecraft:shulker_box[container=[{slot:0,item:{id:"minecraft:diamond",count:5}}],custom_name="Loot"]')
    cmd('give @s minecraft:white_banner[banner_patterns=[{pattern:"minecraft:creeper",color:"red"}]]'); G.wait(5)
    before = G.inv(); G.tap(DIGITS[0]); use(8.5, F, 9.5); use(8.5, F + .5, 9.05)
    m = G.menu(); check('a placed shulker box has its diamonds', m['open'] and m['slots'].get(0, ('', 0))[:2] == ('diamond', 5), m)
    G.tap(ESC); G.wait(15); G.aim(8.5, F + .5, 9.05); G.buttons(LEFT); G.wait(80); G.buttons(0); G.input(FWD); G.wait(15); G.input(0); G.wait(20)
    check('broken by hand it is one item again', G.count('shulker_box') == 1 and G.count('diamond') == 0, G.inv())
    stand(8, 8); slot = [k for k, v in G.inv().items() if v[0] == 'shulker_box'][0]; G.tap(DIGITS[slot]); use(8.5, F, 10.5); use(8.5, F + .5, 10.05)
    m = G.menu(); check('with everything in it', m['slots'].get(0, ('', 0))[:2] == ('diamond', 5), m); G.tap(ESC)
    G.tap(DIGITS[1]); use(6.5, F, 9.5); check('a banner stands', at(6, F, 9)[0] == 'white_banner', at(6, F, 9)); G.shot('banner')


def hives():
    print('-- shears and bottles')
    clear(); put(8, F, 10, 'beehive[facing=north,honey_level=5]'); hold('shears'); use(8.5, F + .5, 10.05)
    check('shears empty a hive', at(8, F, 10)[1].get('honey_level') == '0' and len(ents('item')) + G.count('honeycomb') >= 1, (at(8, F, 10), ents('item'), left()))
    clear(); put(8, F, 10, 'beehive[facing=north,honey_level=5]'); hold('glass_bottle'); use(8.5, F + .5, 10.05)
    check('a bottle takes honey', at(8, F, 10)[1].get('honey_level') == '0' and left() == [('honey_bottle', 1)], (at(8, F, 10), left()))
    clear(); put(8, F, 10, 'pumpkin'); hold('shears'); use(8.5, F + .5, 10.05)
    check('shears carve a pumpkin', at(8, F, 10) == ('carved_pumpkin', {'facing': 'north'}), at(8, F, 10))
    check('its seeds fall out', len(ents('item')) + G.count('pumpkin_seeds') >= 1, (ents(), left())); G.shot('pumpkin')
    clear(); put(8, F, 10, 'respawn_anchor'); hold('glowstone', 2); use(8.5, F + .5, 10.05)
    check('glowstone charges an anchor', at(8, F, 10)[1].get('charges') == '1' and left() == [('glowstone', 1)], (at(8, F, 10), left()))
    cmd('gamemode creative'); cmd('clear'); use(8.5, F + .5, 10.05); G.wait(5)
    check('which blows up in the overworld', at(8, F, 10)[0] in ('air', 'fire') and at(8, Y, 10)[0] in ('air', 'fire'), (at(8, F, 10), at(8, Y, 10)))
    cmd('fill 0 %d 0 16 %d 16 minecraft:stone' % (Y, Y)); stand(8, 8); cmd('gamemode survival')


def power():
    print('-- pistons, plates and dispensers')
    clear(); put(8, F, 11, 'sticky_piston[facing=up]'); put(8, F + 1, 11, 'gold_block'); put(9, F, 11, 'redstone_block'); G.wait(6)
    check('a piston pushes', at(8, F + 1, 11)[0] == 'piston_head' and at(8, F + 2, 11)[0] == 'gold_block', (at(8, F + 1, 11), at(8, F + 2, 11))); G.shot('piston')
    put(9, F, 11, 'air'); G.wait(6)
    check('a sticky one pulls', at(8, F + 1, 11)[0] == 'gold_block' and at(8, F, 11)[1].get('extended') == 'false', (at(8, F, 11), at(8, F + 1, 11)))
    clear(); put(8, F, 8, 'piston[facing=up]'); G.send('tp 8.5 %f 8.5' % (F + 1)); G.wait(3); put(9, F, 8, 'redstone_block'); G.wait(8)
    check('it lifts the player', abs(G.pos()[1] - F - 2) < .02, G.pos())
    # from the side: the head's face ends at x 10, everything in its way with it (the push leaves 0.01 of room)
    for who, half in (('player', .3), ('item', .125), ('pig', .45)):
        clear(); put(8, F, 4, 'piston[facing=east]')
        if who == 'player': stand(9, 4)
        elif who == 'pig': cmd('summon minecraft:pig 9.5 %d 4.5 {NoAI:1b}' % F)
        else: cmd('summon minecraft:item 9.5 %d 4.5 {Item:{id:"minecraft:stone",count:1},PickupDelay:200}' % F)
        G.wait(4); put(8, F, 5, 'redstone_block'); G.wait(8)
        p = G.pos() if who == 'player' else (ents(who) or [{'pos': (0, 0, 0)}])[0]['pos']
        check('it shoves the %s aside' % who, near(p, (10 + half, F, 4.5), .03), (p, ents()))
    clear(); put(5, F, 5, 'stone_pressure_plate'); cmd('summon minecraft:pig 5.5 %d 5.5 {NoAI:1b}' % F); G.wait(4)
    check('a pig holds a plate down', at(5, F, 5)[1].get('powered') == 'true', (at(5, F, 5), ents()))
    cmd('kill @e[type=minecraft:pig]'); G.wait(45)
    check('without it the plate comes up', at(5, F, 5)[1].get('powered') == 'false', (at(5, F, 5), ents()))
    put(12, F, 8, 'stone_pressure_plate'); stand(12, 8); G.wait(3)
    check('so does the player', at(12, F, 8)[1].get('powered') == 'true', at(12, F, 8))
    clear(); put(8, F, 11, 'dispenser[facing=north]{Items:[{Slot:0b,id:"minecraft:water_bucket",count:1}]}'); put(9, F, 11, 'redstone_block'); G.wait(8)
    check('a dispenser pours', at(8, F, 10)[0] == 'water', (at(8, F, 11), at(8, F, 10)))
    clear(); put(8, F, 13, 'dispenser[facing=west]{Items:[{Slot:0b,id:"minecraft:arrow",count:2}]}'); put(9, F, 13, 'redstone_block'); G.wait(6)
    check('and shoots', len(ents('arrow')) == 1, ents())


def dispense():
    """the dispensers that do more than throw: one shot each, looking north at 8,F,10"""
    print('-- dispensers with vehicles, stands and heads')
    def shoot(item, n=1, wait=8):
        put(9, F, 11, 'air'); put(8, F, 11, 'air'); G.wait(2)
        put(8, F, 11, 'dispenser[facing=north]{Items:[{Slot:0b,id:"minecraft:%s",count:%d}]}' % (item, n)); put(9, F, 11, 'redstone_block'); G.wait(wait)
    def clean():                        # out of the line of fire; what was killed drops its things 20 ticks later
        clear(); stand(2, 2); G.wait(24); cmd('kill @e[type=!player]'); G.wait(3)
    clean(); shoot('armor_stand'); e = ents('armor_stand')
    check('an armor stand stands in front', len(e) == 1 and near(e[0]['pos'], (8.5, F, 10.5)), ents())
    shoot('iron_helmet'); check('it puts a helmet on', not ents('item'), ents())
    shoot('iron_helmet'); check('a second one falls', dropped() == ['item'], ents()); G.shot('stand')
    clean(); stand(8, 10); shoot('iron_chestplate')
    check('the player gets a chestplate', G.count('iron_chestplate') == 1 and not ents('item'), (G.inv(), ents())); cmd('clear')
    clean(); put(8, Y, 10, 'water'); shoot('oak_boat'); e = ents('oak_boat')
    check('a boat goes onto the water', len(e) == 1 and not ents('item'), ents()); G.shot('boat'); put(8, Y, 10, 'stone')
    clean(); shoot('oak_boat'); check('on land it falls out', not ents('oak_boat') and dropped() == ['item'], ents())
    clean(); put(8, F, 10, 'iron_block'); put(8, F + 1, 10, 'iron_block'); put(7, F + 1, 10, 'iron_block'); put(9, F + 1, 10, 'iron_block')
    put(8, F + 2, 11, 'dispenser[facing=north]{Items:[{Slot:0b,id:"minecraft:carved_pumpkin",count:1}]}'); put(9, F + 2, 11, 'redstone_block'); G.wait(8)
    check('a pumpkin on an iron body makes a golem', len(ents('iron_golem')) == 1 and at(8, F, 10)[0] == at(8, F + 1, 10)[0] == 'air', (ents(), at(8, F + 1, 10))); G.shot('golem')
    clean(); cmd('summon minecraft:snow_golem 8.5 %d 10.5 {NoAI:1b}' % F); G.wait(2); shoot('shears')
    check('shears take a snow golem\'s pumpkin', dropped() == ['item'], ents())
    clean(); cmd('summon minecraft:sheep 8.5 %d 10.5 {NoAI:1b}' % F); G.wait(2); shoot('shears'); n = len(ents('item'))
    check('and a sheep\'s wool, once', 1 <= n <= 3, ents())
    # The first drops can merge while the second pulse is pending. Isolate each pulse.
    cmd('kill @e[type=minecraft:item]'); G.wait(3)
    check('the same sheep remains without loose wool', len(ents('sheep')) == 1 and not ents('item'), ents())
    shoot('shears')
    check('a bare one gives nothing', len(ents('sheep')) == 1 and not ents('item'), ents())
    clean(); cmd('summon minecraft:sheep 8.5 %d 10.5 {NoAI:1b,Age:-24000}' % F); G.wait(2); shoot('shears')
    check('a lamb keeps its wool', len(ents('sheep')) == 1 and not ents('item'), ents())
    clean(); cmd('summon minecraft:armadillo 8.5 %d 10.5 {NoAI:1b}' % F); G.wait(2); shoot('brush'); check('a brush gets a scute off an armadillo', dropped() == ['item'], ents())
    clean(); put(8, F, 10, 'rail'); shoot('minecart'); e = ents('minecart')
    check('a cart goes onto the rail', len(e) == 1 and not ents('item'), ents()); G.shot('cart')
    clean(); shoot('wither_skeleton_skull', 2)
    check('a skull nobody wants stays in', at(8, F, 10)[0] == 'air' and not ents('item'), (at(8, F, 10), ents()))


def adventure():
    """adventure mode: only what the stack names in can_place_on and can_break"""
    print('-- adventure mode')
    clear(); put(8, F, 10, 'oak_log'); cmd('gamemode adventure')
    hold('iron_axe'); use(8.5, F + .5, 10.05)
    check('an axe strips nothing', at(8, F, 10)[0] == 'oak_log', at(8, F, 10))
    hold('iron_axe[can_place_on={blocks:"minecraft:oak_log"}]'); use(8.5, F + .5, 10.05)
    check('unless it is meant for logs', at(8, F, 10)[0] == 'stripped_oak_log', at(8, F, 10))
    hold('stone'); use(8.5, F + .5, 10.05)
    check('a block is not placed', at(8, F, 9)[0] == 'air' and left() == [('stone', 1)], (at(8, F, 9), left()))
    hold('stone[can_place_on={blocks:"minecraft:stripped_oak_log"}]'); use(8.5, F + .5, 10.05)
    check('unless it may stand there', at(8, F, 9)[0] == 'stone' and left() == [], (at(8, F, 9), left()))
    put(8, F, 9, 'air'); put(8, F, 10, 'oak_door[half=lower,facing=north]'); put(8, F + 1, 10, 'oak_door[half=upper,facing=north]'); cmd('clear'); use(8.5, F + .5, 10.9)
    check('doors open as ever', at(8, F, 10)[1].get('open') == 'true', at(8, F, 10))


def steps():
    """what happens under somebody's feet, and what mining a block leaves behind"""
    print('-- steps')
    def lit(x, z, y=Y): return at(x, y, z)[1].get('lit')
    clear(); put(5, Y, 5, 'redstone_ore'); put(11, Y, 5, 'redstone_ore'); stand(5, 5); G.wait(4)
    check('ore lights up under the feet', lit(5, 5) == 'true' and lit(11, 5) == 'false', (at(5, Y, 5), at(11, Y, 5)))
    stand(9, 5); G.input(SNEAK); G.wait(3); G.send('tp 11.5 %d 5.5' % F); G.wait(6)
    check('not under a sneaking player', lit(11, 5) == 'false', at(11, Y, 5)); G.input(0); G.wait(4)
    check('until they stand up', lit(11, 5) == 'true', at(11, Y, 5)); stand(8, 8)
    put(8, F, 10, 'deepslate_redstone_ore'); cmd('clear'); use(8.5, F + .5, 10.05)
    check('a hand lights ore', lit(8, 10, F) == 'true', at(8, F, 10))
    put(8, F, 10, 'redstone_ore'); hold('stone'); use(8.5, F + .5, 10.05)
    check('a block is placed on it and lights it', lit(8, 10, F) == 'true' and at(8, F, 9)[0] == 'stone' and left() == [], (at(8, F, 10), at(8, F, 9), left()))
    clear(); put(8, F, 10, 'redstone_ore'); hold('stick'); use(8.5, F + .5, 10.05)
    check('anything else only lights it', lit(8, 10, F) == 'true' and left() == [('stick', 1)], (at(8, F, 10), left()))
    clear(); put(5, F, 5, 'brittle_ice'); G.send('tp 5.5 %d 5.5' % (F + 1)); G.wait(6); a = at(5, F, 5)
    check('brittle ice cracks', a[0] == 'brittle_ice' and a[1].get('age', '0') > '0', a); G.wait(110)
    check('and breaks', at(5, F, 5)[0] == 'air', at(5, F, 5))
    clear(); put(5, F, 5, 'turtle_egg[eggs=4]')
    for x, z in ((4, 5), (6, 5), (5, 4), (5, 6)): cmd('fill %d %d %d %d %d %d minecraft:glass' % (x, F, z, x, F + 1, z))
    cmd('summon minecraft:pig 5.5 %f 5.5' % (F + .5))
    for i in range(40):
        G.wait(20)
        if at(5, F, 5)[1].get('eggs') != '4': break
    e = at(5, F, 5)
    check('a pig breaks turtle eggs', e[1].get('eggs') in ('3', '2') or e[0] == 'air', (e, ents()))
    clear(); put(5, F, 5, 'redstone_ore'); cmd('summon minecraft:pig 5.5 %d 5.5' % (F + 1)); G.wait(8)
    check('ore lights up under a pig', lit(5, 5, F) == 'true', (at(5, F, 5), ents()))

    print('-- mined')
    def mine(x, y, z, ticks=60):
        was = G.state(x, y, z); G.aim(x + .5, y + .5, z + .5); G.wait(1); G.buttons(LEFT)
        for i in range(ticks):
            G.wait(1)
            if G.state(x, y, z) != was: break
        G.buttons(0); G.wait(2); return at(x, y, z)
    clear(); hold('diamond_pickaxe'); put(8, F, 10, 'ice'); a = mine(8, F, 10); check('ice melts when it is mined', a[0] == 'water', a)
    clear(); put(8, F + 1, 10, 'ice'); a = mine(8, F + 1, 10); check('over air it leaves nothing', a[0] == 'air', a)
    clear(); put(8, F, 10, 'ice'); cmd('clear'); cmd('give @s minecraft:diamond_pickaxe[enchantments={"minecraft:silk_touch":1}]'); G.wait(3); a = mine(8, F, 10)
    check('silk touch takes it whole', a[0] == 'air' and len(ents('item')) + G.count('ice') >= 1, (a, ents(), left()))
    clear(); hold('diamond_pickaxe'); put(8, F, 10, 'turtle_egg[eggs=3]'); a = at(8, F, 10); G.aim(8.5, F + .2, 10.5); G.wait(1); G.buttons(LEFT)
    for i in range(60):
        G.wait(1)
        if at(8, F, 10) != a: break
    G.buttons(0); check('one turtle egg at a time', at(8, F, 10)[1].get('eggs') == '2', at(8, F, 10))
    clear(); put(8, F, 10, 'infested_stone'); a = mine(8, F, 10);
    hid = [c for c in ((8, F - 1, 10), (7, F, 10), (9, F, 10), (8, F, 9), (8, F, 11), (7, F - 1, 10), (9, F - 1, 10), (8, F - 1, 9), (8, F - 1, 11)) if at(*c)[0].startswith('infested')]
    # it may crawl into the stone next to it at once (SilverfishMergeWithStoneGoal)
    check('infested stone lets a silverfish out', a[0] == 'air' and len(ents('silverfish')) + len(hid) == 1, (a, ents(), hid))
    clear()


def odds():
    """what the other parts leave out: the brush, the portal to the End, chests that give power, and blocks after a restart"""
    print('-- a brush')
    SAND = 'suspicious_sand{item:{id:"minecraft:diamond",count:1}}'
    def brush(ticks): G.buttons(RIGHT); G.wait(ticks); a = at(8, F, 10); G.buttons(0); G.wait(1); return a
    clear(); put(8, F, 10, SAND); hold('brush'); G.aim(8.5, F + .5, 10.02); G.wait(1); a = brush(48)
    check('the sand shows more under the brush', a[0] == 'suspicious_sand' and a[1].get('dusted') in ('2', '3'), a); G.shot('brush')
    G.wait(60); check('left alone it fills up again', at(8, F, 10) == ('suspicious_sand', {'dusted': '0'}), at(8, F, 10))
    a = brush(110); G.wait(10)
    check('ten strokes free the diamond', at(8, F, 10)[0] == 'sand' and (dropped() or G.count('diamond')) and len(ents('item')) + G.count('diamond') == 1, (at(8, F, 10), dropped(), left()))
    check('and wear the brush', [v[2] for v in G.inv().values() if v[0] == 'brush'] == [1], G.inv())
    clear(); put(8, F, 10, SAND); hold('brush'); cmd('summon minecraft:pig 8.5 %d 9.4 {NoAI:1b}' % F); G.aim(8.5, F + .5, 10.02); G.wait(2); a = brush(60)
    check('not through a pig', a == ('suspicious_sand', {'dusted': '0'}), a)
    clear(); put(8, F, 10, 'stone'); hold('brush'); G.aim(8.5, F + .5, 10.02); G.wait(1); a = brush(30)
    check('plain stone stays and wears nothing', a == ('stone', {}) and [v[2] for v in G.inv().values() if v[0] == 'brush'] == [0], (a, G.inv()))

    print('-- the portal to the End')
    clear(); cmd('clear'); ring = [(x, 4, 'south') for x in (7, 8, 9)] + [(x, 8, 'north') for x in (7, 8, 9)] + [(6, z, 'east') for z in (5, 6, 7)] + [(10, z, 'west') for z in (5, 6, 7)]
    stand(8, 11)
    for x, z, f in ring: put(x, F, z, 'end_portal_frame[facing=%s,eye=%s]' % (f, 'false' if (x, z) == (8, 8) else 'true'))
    hold('ender_eye', 2); check('eleven eyes open nothing', at(8, F, 6)[0] == 'air', at(8, F, 6)); use(8.5, F + .5, 8.98)
    check('the twelfth opens the portal', all(at(x, F, z)[0] == 'end_portal' for x in (7, 8, 9) for z in (5, 6, 7)) and at(8, F, 8)[1].get('eye') == 'true' and left() == [('ender_eye', 1)], (at(8, F, 6), at(8, F, 8), left())); G.shot('portal')

    print('-- power and wax')
    clear(); cmd('clear'); put(8, F, 10, 'trapped_chest[facing=north]'); put(9, F, 10, 'redstone_wire'); G.wait(3)
    check('a closed trapped chest gives no power', at(9, F, 10)[1].get('power') == '0', at(9, F, 10)); use(8.5, F + .5, 10.1, 8)
    check('an open one does', G.menu()['open'] and at(9, F, 10)[1].get('power') == '1', (G.menu(), at(9, F, 10))); G.tap(ESC); G.wait(10)
    check('until it is shut', at(9, F, 10)[1].get('power') == '0', at(9, F, 10))
    clear(); put(8, F, 10, 'copper_block'); put(8, F, 11, 'dispenser[facing=north]{Items:[{Slot:0b,id:"minecraft:honeycomb",count:2}]}'); put(9, F, 11, 'redstone_block'); G.wait(8)
    check('a dispenser waxes copper', at(8, F, 10)[0] == 'waxed_copper_block', at(8, F, 10))
    clear(); put(8, F, 10, 'copper_block'); hold('honeycomb', 2); use(8.5, F + .5, 10.05)
    check('so does a hand', at(8, F, 10)[0] == 'waxed_copper_block' and left() == [('honeycomb', 1)], (at(8, F, 10), left()))

    print('-- signs')
    clear(); hold('oak_sign'); use(8.5, F, 10.5); G.wait(2)
    if G.screen(): G.tap(ESC); G.wait(2)
    check('a sign stands and faces the player', at(8, F, 10) == ('oak_sign', {'rotation': '8', 'waterlogged': 'false'}) and left() == [], (at(8, F, 10), left()))
    hold('red_dye', 3); use(8.5, F + .8, 10.5); check('no colour without a text', left() == [('red_dye', 3)], left())
    if G.screen(): G.tap(ESC); G.wait(2)
    put(8, F, 10, 'air'); put(8, F, 10, 'oak_sign[rotation=8]{front_text:{messages:["one","two","",""]}}'); use(8.5, F + .8, 10.5)
    check('a dye colours it once', left() == [('red_dye', 2)], left()); use(8.5, F + .8, 10.5); check('not twice', left() == [('red_dye', 2)], left())
    if G.screen(): G.tap(ESC); G.wait(2)
    hold('glow_ink_sac', 2); use(8.5, F + .8, 10.5); check('ink makes it glow', left() == [('glow_ink_sac', 1)], left()); G.shot('sign')
    hold('honeycomb', 2); use(8.5, F + .8, 10.5); check('wax seals it', left() == [('honeycomb', 1)], left())
    hold('blue_dye', 2); use(8.5, F + .8, 10.5); check('then no dye takes', left() == [('blue_dye', 2)] and not G.screen(), (left(), G.screen()))

    print('-- after a restart')
    clear(); cmd('clear'); cmd('time set noon'); put(5, F, 10, 'daylight_detector'); put(8, F, 10, 'barrel[facing=north]{Items:[{Slot:3b,id:"minecraft:emerald",count:7}]}'); G.wait(45)
    day = at(5, F, 10)[1].get('power'); check('a daylight detector sees noon', day == '15', day)
    reopen(); cmd('time set midnight'); G.wait(45)
    check('and midnight in the saved world', at(5, F, 10)[1].get('power') == '0', at(5, F, 10))
    stand(8, 8); use(8.5, F + .5, 10.05); m = G.menu(); check('the barrel kept its emeralds', m['open'] and m['slots'].get(3, ('', 0))[:2] == ('emerald', 7), m); G.tap(ESC); G.wait(8)
    G.aim(8.5, F + .5, 10.05); G.buttons(LEFT); G.wait(120); G.buttons(0); G.wait(5)
    check('broken it spills them', at(8, F, 10)[0] == 'air' and sum(e['type'] == 'item' for e in ents()) + (G.count('emerald') > 0) + G.count('barrel') >= 2, (at(8, F, 10), ents(), left()))


def crafter():
    print('-- the crafter')
    def pulse(x, z): put(x, F - 1, z, 'redstone_block'); G.wait(9); put(x, F - 1, z, 'stone'); G.wait(8)
    def items(*l): return 'Items:[%s]' % ','.join('{Slot:%db,id:"minecraft:%s",count:%d}' % i for i in l)
    def look_in(x, y, z):
        stand(8, 8); use(x, y, z); m = G.menu(); G.tap(ESC); G.wait(3); return m
    def signal(x, z): return at(x, F, z)[1].get('power')
    clear(); put(8, F, 11, 'crafter[orientation=west_up]{%s}' % items((0, 'oak_log', 2))); put(8, F - 1, 11, 'redstone_block'); G.wait(5)
    check('a pulse makes it craft', at(8, F, 11)[1].get('crafting') == 'true' and at(8, F, 11)[1].get('triggered') == 'true', at(8, F, 11)); G.shot('crafter'); G.wait(8)
    e = ents('item'); check('the planks fly out to the west', len(e) == 1 and e[0]['pos'][0] < 7.8, e)
    check('then it rests, still powered', at(8, F, 11)[1].get('crafting') == 'false' and at(8, F, 11)[1].get('triggered') == 'true', at(8, F, 11))
    m = look_in(8.5, F + .5, 11.05); check('one log is left and the result shows', m['kind'] == 20 and m['slots'].get(0, ())[:2] == ('oak_log', 1) and m['slots'].get(45, ())[:2] == ('oak_planks', 4), m)
    put(8, F - 1, 11, 'stone'); clear(); put(8, F, 11, 'crafter[orientation=east_up]{%s}' % items((0, 'oak_log', 1), (1, 'stick', 1))); pulse(8, 11)
    m = look_in(8.5, F + .5, 11.05); check('without a recipe nothing happens', not ents('item') and len([k for k in m['slots'] if k < 9]) == 2 and 45 not in m['slots'], (ents('item'), m))
    clear(); put(8, F, 11, 'crafter[orientation=east_up]{%s}' % items(*[(i, 'honey_bottle', 2) for i in (0, 1, 3, 4)])); put(9, F, 11, 'chest[facing=north]'); pulse(8, 11)
    m = look_in(9.5, F + .5, 11.1); got = Counter(); [got.update({v[0]: v[1]}) for k, v in m['slots'].items() if k < 27]
    check('result and bottles go into a chest', got == {'honey_block': 1, 'glass_bottle': 4} and not ents('item'), (m, ents('item')))
    clear(); put(8, F, 11, 'crafter[orientation=east_up]{%s}' % items((0, 'oak_log', 1))); put(9, F, 11, 'crafter[orientation=up_north]{disabled_slots:[I;1,2,3,4,5]}'); pulse(8, 11)
    m = look_in(9.5, F + .5, 11.05); check('into a crafter one by one, past slots that are off', {k: v[1] for k, v in m['slots'].items() if k < 9} == {0: 1, 6: 1, 7: 1, 8: 1} and m['data'] == [0, 1, 1, 1], m)
    # a hopper fills it evenly, the comparator counts slots
    clear(); put(8, F, 11, 'crafter[orientation=up_north]{disabled_slots:[I;0,1,2,3,4,5]}'); put(9, F, 11, 'comparator[facing=west]'); put(10, F, 11, 'redstone_wire'); G.wait(6)
    check('a comparator counts what is off', signal(10, 11) == '6', at(10, F, 11))
    put(8, F + 1, 11, 'hopper[facing=down]{%s}' % items((0, 'stone', 5))); G.wait(60)
    check('and what is filled', signal(10, 11) == '9', at(10, F, 11))
    put(8, F + 1, 11, 'air'); m = look_in(8.5, F + .5, 11.05)
    check('a hopper fills it evenly', {k: v[1] for k, v in m['slots'].items() if k < 9} == {6: 2, 7: 2, 8: 1}, m)
    clear(); put(8, F, 11, 'chest[facing=north]'); put(9, F, 11, 'comparator[facing=west]'); put(10, F, 11, 'redstone_wire'); put(8, F + 1, 11, 'hopper[facing=down]{%s}' % items((0, 'stone', 1))); G.wait(16)
    check('a comparator sees a hopper fill a chest', signal(10, 11) == '1', at(10, F, 11))
    # its menu
    clear(); put(8, F, 11, 'crafter[orientation=up_north]'); hold('oak_log', 8); use(8.5, F + .5, 11.05)
    m = G.menu(); check('its menu opens', m['open'] == 1 and m['kind'] == 20, m)
    def click(slot, button=0, how=0): G.send('click %d %d %d' % (slot, button, how)); G.wait(2); return G.menu()
    m = click(1); check('a click with an empty hand switches a slot off', m['data'] == [0, 1, 0, 0], m)
    m = click(2); G.shot('crafter_menu')
    m = click(1); check('another one switches it on', m['data'] == [0, 0, 1, 0], m)
    m = click(36, 0, 1); check('shift moves the logs past it', m['slots'].get(0, ())[:2] == ('oak_log', 8) and m['slots'].get(45, ())[:2] == ('oak_planks', 4), m)
    m = click(45); m = click(45, 0, 1); check('the result cannot be taken', m['carried'][1] == 0 and m['slots'].get(0, ())[:2] == ('oak_log', 8), m)
    m = click(0, 0, 1); check('shift takes the logs back', 0 not in m['slots'] and 45 not in m['slots'] and G.count('oak_log') == 8, m)
    slot = [k for k, v in G.inv().items() if v[0] == 'oak_log'][0]; m = click(2, slot, 2)
    check('a number key switches a slot on and fills it', m['data'] == [0, 0, 0, 0] and m['slots'].get(2, ())[:2] == ('oak_log', 8), m) if slot < 9 else None
    m = click(0); m = click(3); check('two slots off', m['data'] == [1, 0, 0, 1], m); G.tap(ESC); G.wait(3)
    reopen(); use(8.5, F + .5, 11.05); m = G.menu()
    check('all of it is saved', m['kind'] == 20 and m['data'] == [1, 0, 0, 1] and m['slots'].get(2, ())[:2] == ('oak_log', 8), m); G.tap(ESC); G.wait(3)
    cmd('clear'); G.aim(8.5, F + .5, 11.05); cmd('give @s minecraft:iron_pickaxe'); G.tap(DIGITS[0]); G.wait(2); G.buttons(LEFT); G.wait(14); G.buttons(0); G.wait(3)     # 8 ticks for the crafter; longer digs a hole behind it that things fall into
    stand(8, 11); G.wait(25)
    check('broken it drops itself and the logs', at(8, F, 11)[0] == 'air' and sorted(left()) == [('crafter', 1), ('iron_pickaxe', 1), ('oak_log', 8)], (at(8, F, 11), ents('item'), left()))


def heard():
    """What modules of others tell a sculk sensor: food, things in flight, explosions (build/patches/ge-*.patch)"""
    print('-- a sensor hears food, projectiles and blasts')
    def fresh(): clear(); put(5, F, 12, 'sculk_sensor'); put(5, F, 13, 'comparator[facing=north]'); put(5, F, 14, 'redstone_wire')
    def felt(name, want, act, ticks=16):
        G.wait(48); act(); seen = 0
        for _ in range(ticks): G.wait(1); seen = max(seen, int(at(5, F, 14)[1]['power']))
        G.buttons(0); check('%s: %d' % (name, want), seen == want, seen)
    def held(): G.buttons(RIGHT)
    fresh(); stand(8, 8); hold('golden_apple'); G.look(0, -30)
    felt('an apple eaten', 8, held, 44); check('it is gone', G.count('golden_apple') == 0, left())
    hold('milk_bucket'); felt('milk drunk', 8, held, 44)
    hold('snowball'); G.look(180, -40); felt('a snowball thrown', 3, held)
    cmd('kill @e[type=!player]')
    felt('an arrow lands', 2, lambda: cmd('summon minecraft:arrow 5.5 %d 9.5 {HasBeenShot:1b,Motion:[0d,-1d,0d]}' % (F + 3)))
    # summoned: a sensor that has heard the launch is deaf for the 40 ticks in which the rocket goes off
    felt('a rocket goes off', 15, lambda: cmd('summon minecraft:firework_rocket 5.5 %d 9.5 {LifeTime:10,HasBeenShot:1b}' % (F + 1)), 50)
    stand(8, 14); felt('TNT', 15, lambda: cmd('summon minecraft:tnt 5.5 %d 5.0 {fuse:1s}' % F))
    fresh(); felt('a creeper swells', 10, lambda: cmd('summon minecraft:creeper 5.5 %d 5.5 {ignited:1b,Fuse:60s,NoAI:0b}' % F))
    clear()


def sculk():
    """A comparator behind a sensor gives the frequency of what it heard, and the wire behind that shows it"""
    print('-- a sculk sensor hears the player')
    clear(); put(5, F, 12, 'sculk_sensor'); put(5, F, 13, 'comparator[facing=north]'); put(5, F, 14, 'redstone_wire')
    def wire(): return int(at(5, F, 14)[1]['power'])
    def heard(name, want, act):
        G.wait(48)                          # active for 30, at rest for 10, and the longest way
        act(); seen = 0
        for _ in range(16): G.wait(1); seen = max(seen, wire())
        check('%s: %d' % (name, want), seen == want, seen)
    def use1(x, y, z): return lambda: (G.click(RIGHT), G.wait(1))
    def ready(x, y, z, item=None, n=1):
        if item: hold(item, n)
        G.aim(x, y, z); G.wait(2)
        return lambda: G.click(RIGHT)
    def walk(keys):
        stand(8, 6); G.look(0, 30); G.wait(45); G.input(keys); G.wait(3)
        return lambda: (G.input(keys | FWD), G.wait(8), G.input(0))
    heard('steps', 1, walk(0))
    heard('no steps when sneaking', 0, walk(SNEAK))
    stand(8, 8); put(8, F, 10, 'chest[facing=north]')
    heard('a chest opens', 10, ready(8.5, F + .5, 10.1))
    heard('and closes', 9, lambda: G.tap(ESC))
    put(8, F, 10, 'cauldron')
    heard('water into a cauldron', 13, ready(8.5, F + .5, 10.05, 'water_bucket'))
    check('it is full', at(8, F, 10) == ('water_cauldron', {'level': '3'}), at(8, F, 10))
    heard('a bottle filled there', 12, ready(8.5, F + .5, 10.05, 'glass_bottle'))
    put(8, F, 10, 'oxidized_copper')
    heard('copper scraped', 11, ready(8.5, F + .5, 10.05, 'iron_axe'))
    put(8, F, 10, 'lever[face=floor]')
    heard('a lever', 10, ready(8.5, F + .2, 10.5))
    put(8, F, 10, 'stone')
    heard('a block placed', 13, ready(8.5, F + .5, 10.05, 'dirt'))
    put(8, F, 9, 'air'); put(8, F, 10, 'jukebox')
    heard('a record put in', 11, ready(8.5, F + .5, 10.05, 'music_disc_13'))
    put(8, F, 10, 'tnt')
    heard('TNT lit', 10, ready(8.5, F + .5, 10.05, 'flint_and_steel'))
    clear(); put(5, F, 12, 'sculk_sensor'); put(5, F, 13, 'comparator[facing=north]'); put(5, F, 14, 'redstone_wire')
    put(8, F, 10, 'lever[face=floor]')
    for y in range(F, F + 3):
        for z in range(8, 14): put(6, y, z, 'white_wool')
    heard('wool in between', 0, ready(8.5, F + .2, 10.5))

    print('-- a shrieker and a catalyst')
    clear(); put(5, F, 12, 'sculk_sensor'); put(5, F, 14, 'sculk_shrieker[can_summon=true]'); put(8, F, 10, 'stone')
    go = ready(8.5, F + .5, 10.05, 'dirt'); G.wait(48); go(); G.wait(20)
    check('the sensor wakes the shrieker', at(5, F, 14)[1]['shrieking'] == 'true', at(5, F, 14)); G.shot('shriek')
    G.wait(90); check('for 90 ticks', at(5, F, 14)[1]['shrieking'] == 'false', at(5, F, 14))
    clear(); put(8, Y, 12, 'sculk_catalyst')
    cmd('summon minecraft:cow 9 %d 12' % F); G.wait(5); cmd('kill @e[type=cow]'); G.wait(3)
    check('the catalyst blooms', at(8, Y, 12)[1]['bloom'] == 'true', at(8, Y, 12))
    G.wait(60); n = box(Y - 1, F + 2)
    check('sculk spreads', n['sculk'] + n['sculk_vein'] > 0, dict(n)); check('and takes the experience', not ents('experience_orb'), ents()); G.shot('spread')


def spawner():
    """Spawners, vaults and trial spawners (src/trial.s), each left alone and found again in the middle of its work"""
    print('-- a spawner')
    def until(ok, limit=200, step=5):
        for i in range(0, limit, step):
            if ok(): return i
            G.wait(step)
        return -1
    def n(kind): return len(ents(kind))
    def state(x, z, key): return at(x, F, z)[1].get(key)
    clear(); cmd('difficulty normal'); cmd('gamemode survival'); cmd('effect give @s resistance 600 4')
    put(8, F, 12, "spawner{Delay:20,MinSpawnDelay:40,MaxSpawnDelay:40,SpawnCount:4,SpawnRange:3,MaxNearbyEntities:6,SpawnData:{entity:{id:pig,NoAI:1b},custom_spawn_rules:{}}}")
    G.wait(12); check('nothing before its delay', n('pig') == 0, n('pig'))
    check('then pigs', until(lambda: n('pig') > 0) >= 0, n('pig')); G.shot('pigs')
    reopen(); check('they are still there', until(lambda: n('pig') > 0, 20, 1) >= 0, n('pig'))
    cmd('kill @e[type=pig]'); G.wait(25)
    check('and it goes on after the world was closed', until(lambda: n('pig') > 0) >= 0, n('pig'))
    stand(8, 10); hold('cow_spawn_egg', 2)
    cmd('kill @e[type=pig]'); until(lambda: n('pig') == 0, 40, 1); use(8.5, F + .5, 12.05, 2)       # no pig in the way
    check('an egg goes into it', ('cow_spawn_egg', 1) in left(), left())
    cmd('kill @e[type=pig]'); check('now it makes cows', until(lambda: n('cow') > 0) >= 0, [e['type'] for e in ents()]); G.shot('cows')

    print('-- a vault')
    clear(); put(8, F, 11, "vault{config:{key_item:{id:'minecraft:stick',count:2}}}")
    stand(8, 9); G.wait(25); check('it wakes', state(8, 11, 'vault_state') == 'active', at(8, F, 11)); G.shot('vault')
    hold('stick', 5); use(8.5, F + .5, 11.05, 2)
    check('it takes its key', [c for _, c in left()][:1] == [3], left())
    check('and opens', until(lambda: state(8, 11, 'vault_state') == 'ejecting') >= 0, at(8, F, 11))
    cmd('clear'); got = lambda: n('item') + len(left())
    check('something comes out', until(lambda: got() > 0) >= 0, got()); G.shot('vault_open')
    check('it closes again', until(lambda: state(8, 11, 'vault_state') == 'inactive', 600) >= 0, at(8, F, 11))
    reopen(); cmd('kill @e[type=item]'); hold('stick', 5); use(8.5, F + .5, 11.05, 30)
    check('nobody opens it twice', [c for _, c in left()] == [5], left())

    print('-- a trial spawner')
    clear(); cmd('clear')
    # a script line has room for 512 bytes
    wave = "{total_mobs:%d,simultaneous_mobs:1,ticks_between_spawn:20,spawn_potentials:[{weight:1,data:{entity:{id:%s,NoAI:1b,Pos:[11.5d,%dd,12.5d]}}}]%s}"
    key = ",loot_tables_to_eject:[{weight:1,data:'spawners/trial_chamber/key'}]"
    put(8, F, 12, 'trial_spawner{target_cooldown_length:300,normal_config:%s,ominous_config:%s}' % (wave % (2, 'zombie', F, key), wave % (2, 'husk', F, '')))
    ts = lambda: state(8, 12, 'trial_spawner_state')
    check('it sees the player', until(lambda: ts() == 'active') >= 0, ts())
    check('a zombie comes', until(lambda: n('zombie') == 1) >= 0, n('zombie')); G.shot('trial')
    G.wait(30); check('one at a time', n('zombie') == 1, n('zombie'))
    reopen(); G.wait(60); check('the same one after the world was closed', (n('zombie'), ts()) == (1, 'active'), (n('zombie'), ts()))
    cmd('kill @e[type=zombie]'); until(lambda: n('zombie') == 0, 40, 1)      # it falls over first
    check('then the second', until(lambda: n('zombie') == 1) >= 0, n('zombie'))
    cmd('kill @e[type=zombie]'); cmd('kill @e[type=item]')
    check('the fight is over', until(lambda: ts() == 'waiting_for_reward_ejection') >= 0, ts())
    check('a reward', until(lambda: n('item') == 1) >= 0, ents('item')); G.shot('reward')
    check('then it rests', until(lambda: ts() == 'cooldown') >= 0, ts())
    check('and starts over', until(lambda: ts() == 'active', 500) >= 0, ts())
    cmd('effect give @s bad_omen 100 0')
    check('bad omen makes it ominous', until(lambda: state(8, 12, 'ominous') == 'true') >= 0, at(8, F, 12))
    check('with husks', until(lambda: n('husk') == 1 and n('zombie') == 0) >= 0, [e['type'] for e in ents()])
    check('and an item over the fight', until(lambda: n('ominous_item_spawner') == 1, 300) >= 0, [e['type'] for e in ents()]); G.shot('ominous')
    check('that comes down', until(lambda: n('ominous_item_spawner') == 0, 200) >= 0, [e['type'] for e in ents()])
    clear(); cmd('effect clear @s'); cmd('gamemode creative')


def eggs():
    """Spawn eggs with entity data, and a trial spawner whose configuration is in a data pack (itemuse.s, blkgame.s, trial.s, func.s)"""
    import json
    print('-- eggs with data')
    def fits(sel):                          # is there a mob like that? The command block of the question is gold
        put(0, F + 3, 0, 'air'); cmd('execute as @e[%s] run setblock 0 %d 0 minecraft:gold_block' % (sel, F + 3)); G.wait(2)
        return at(0, F + 3, 0)[0] == 'gold_block'
    def until(ok, limit=200, step=5):
        for i in range(0, limit, step):
            if ok(): return i
            G.wait(step)
        return -1
    clear(); cmd('difficulty normal'); cmd('gamemode survival'); stand(8, 8)
    hold('pig_spawn_egg[custom_name="Bo",entity_data={id:"minecraft:pig",NoAI:1b,Tags:["egg"]}]', 2); use(8.5, F, 11.5)
    check('one pig, one egg left', (len(ents('pig')), [c for _, c in left()]) == (1, [1]), (len(ents('pig')), left()))
    check('it stands still, is marked and has its name', fits('type=pig,tag=egg,name=Bo,nbt={NoAI:1b}'), ents('pig')); G.shot('egg')
    cmd('kill @e[type=pig]'); hold('cow_spawn_egg[entity_data={id:"minecraft:pig"}]'); G.wait(25); use(8.5, F, 11.5)
    check('an egg for another kind', (len(ents('pig')), len(ents('cow'))) == (1, 0), [e['type'] for e in ents()])
    clear(); G.wait(25); cmd('kill @e[type=item]')     # until the pig has gone it stands in front of the spawner
    put(8, F, 12, "spawner{Delay:60,MinSpawnDelay:40,MaxSpawnDelay:40,SpawnCount:2,SpawnRange:3,SpawnData:{entity:{id:pig},custom_spawn_rules:{}}}"); stand(8, 10)     # the floor is stone: by its own rules no cow comes
    hold('cow_spawn_egg[entity_data={id:"minecraft:cow",NoAI:1b,Tags:["egg"]}]', 2); use(8.5, F + .5, 12.05, 2)
    check('one goes into a spawner', [c for _, c in left()] == [1], left())
    check('its cows have the data', until(lambda: len(ents('cow')) > 0) >= 0 and fits('type=cow,tag=egg,nbt={NoAI:1b}'), [e['type'] for e in ents()])

    print('-- a trial spawner of a data pack')
    clear(); cmd('clear'); d = os.path.join(OUT, 'world', 'datapacks', 'own')
    os.makedirs(os.path.join(d, 'data', 'own', 'trial_spawner'))
    with open(os.path.join(d, 'pack.mcmeta'), 'w') as f: json.dump({'pack': {'description': '', 'min_format': 101, 'max_format': 101}}, f)
    with open(os.path.join(d, 'data', 'own', 'trial_spawner', 'one.json'), 'w') as f:
        json.dump({'total_mobs': 1, 'simultaneous_mobs': 1, 'ticks_between_spawn': 20, 'spawn_potentials': [{'weight': 1, 'data': {'entity': {'id': 'minecraft:husk'}}}]}, f)
    reopen(); put(8, F, 12, "trial_spawner{normal_config:'own:one'}")
    check('its husk comes', until(lambda: len(ents('husk')) > 0, 300) >= 0, [e['type'] for e in ents()]); G.shot('pack')
    clear(); cmd('gamemode creative')


def command():
    """Command blocks (src/cmdblock.s): signals, clocks, chains, conditions, what a comparator reads, saving"""
    def stands(): return len(ents('armor_stand'))
    def cb(x, z, kind, line, more='', state='', y=F): put(x, y, z, "%s%s{Command:'%s'%s}" % (kind, state, line, more))
    def signal(x, z): return int(at(x, F, z)[1]['power'])
    new = 'summon armor_stand 12 %d 12' % F
    print('-- a command block'); clear(); cmd('gamemode creative')
    stand(8, 5); hold('command_block', 1); use(8.5, F, 7.5, 3)
    check('an operator places one', at(8, F, 7)[0] == 'command_block', at(8, F, 7))
    cmd('data merge block 8 %d 7 {Command:"%s"}' % (F, new)); G.wait(3)
    check('it waits for a signal', stands() == 0, stands())
    put(9, F, 7, 'redstone_block'); G.wait(4); check('a signal runs it', stands() == 1, stands())
    put(9, F, 7, 'air'); G.wait(3); put(9, F, 7, 'lever[face=floor]'); use(9.5, F + .2, 7.5, 5)
    check('so does a lever', stands() == 2, stands()); G.shot('command')
    reopen(); G.wait(5); check('the world comes back without running it', stands() == 2, stands())
    use(9.5, F + .2, 7.5, 3); use(9.5, F + .2, 7.5, 5); check('and it still works', stands() == 3, stands())

    print('-- a clock and its chain'); clear()
    cb(4, 8, 'chain_command_block', 'execute if entity @e[type=pig]', ',auto:1b', '[facing=east]')
    cb(5, 8, 'chain_command_block', 'setblock 5 %d 10 gold_block' % F, ',auto:1b', '[facing=east,conditional=true]')
    cb(6, 8, 'chain_command_block', 'execute as @e[type=armor_stand] run data get entity @s Pos', ',auto:1b', '[facing=east]')
    put(6, F, 9, 'comparator[facing=north]'); put(6, F, 10, 'redstone_wire')
    cb(3, 8, 'repeating_command_block', 'scoreboard players add #n clock 1', ',auto:1b', '[facing=east]')
    cmd('scoreboard objectives add clock dummy'); G.wait(5)
    check('nobody in the fork', signal(6, 10) == 0, at(6, F, 10))
    for i in range(3): cmd('summon armor_stand %d %d 13' % (10 + i, F))
    G.wait(8); check('a comparator counts the successes', signal(6, 10) == 3, at(6, F, 10))
    check('the condition does not hold', at(5, F, 10)[0] == 'air', at(5, F, 10))
    cmd('summon pig 12 %d 5' % F); G.wait(3); check('until there is a pig', at(5, F, 10)[0] == 'gold_block', at(5, F, 10)); G.shot('chain')
    reopen(); G.wait(10); n = stands(); cmd('kill @e[type=armor_stand]'); G.wait(30)
    check('the clock goes on after the world was closed', signal(6, 10) == 0, (n, stands(), at(6, F, 10)))
    cmd('scoreboard players set #n clock 0'); G.wait(20)
    cb(12, 3, 'command_block', 'execute if score #n clock matches 18..24', ',auto:1b'); G.wait(3)
    put(12, F, 4, 'comparator[facing=north]'); put(12, F, 5, 'redstone_wire'); cmd('data merge block 12 %d 3 {auto:0b}' % F); cmd('scoreboard players set #n clock 0'); G.wait(19)
    cmd('data merge block 12 %d 3 {auto:1b}' % F); G.wait(6)
    check('once in every tick', signal(12, 5) == 1, at(12, F, 5))
    cmd('data merge block 3 %d 8 {auto:0b}' % F); G.wait(2); put(5, F, 10, 'air'); G.wait(5)
    check('and stops', at(5, F, 10)[0] == 'air', at(5, F, 10))
    clear()


def campfire():
    """Food on campfires (src/blkgame.s, blockent.s)"""
    def beef(slot, done, item='beef'): return "{Items:[{Slot:%db,id:'minecraft:%s',count:1}],CookingTimes:[I;%s],CookingTotalTimes:[I;600,600,600,600]}" % (slot, item, ','.join(str(done if i == slot else 0) for i in range(4)))
    def fire(x, z): G.aim(x + .5, F + .4, z + .5); G.wait(1); G.click(RIGHT); G.wait(4)
    print('-- campfires'); clear(); put(8, F, 11, 'campfire'); hold('beef', 6); stand(8, 9)
    for n in range(5): fire(8, 11)
    check('four pieces of beef fit, the fifth stays in the hand', G.count('beef') == 2 and not G.menu()['open'], left()); G.shot('campfire')
    put(12, F, 11, 'campfire' + beef(1, 560)); G.wait(30); check('beef needs its time', not ents('item'), ents('item')); G.wait(20)
    e = ents('item'); check('then it falls off, cooked', len(e) == 1 and 11.5 < e[0]['pos'][0] < 13.5, e); G.wait(10); e = ents('item') or e; stand(int(e[0]['pos'][0]), int(e[0]['pos'][2])); G.wait(25); check('and can be eaten', G.count('cooked_beef') == 1, left())
    clear(); put(8, F, 11, 'campfire[lit=false]' + beef(0, 560)); G.wait(60); check('a cold one cooks nothing', not ents('item'))
    hold('flint_and_steel'); stand(8, 9); fire(8, 11); check('lit again', at(8, F, 11)[1].get('lit') == 'true', at(8, F, 11))
    hold('iron_shovel'); fire(8, 11); check('a shovel puts it out', at(8, F, 11)[1].get('lit') == 'false', at(8, F, 11))
    clear(); put(8, F, 11, 'campfire'); put(8, F + 1, 11, "hopper[facing=down]{Items:[{Slot:0b,id:'minecraft:beef',count:5}]}"); put(8, F - 1, 11, 'hopper[facing=down]'); G.wait(40); put(8, F + 1, 11, 'air'); put(8, F - 1, 11, 'stone')
    put(8, F, 11, 'air'); e = ents('item'); check('hoppers do not see it', len(e) == 0 or all(i['type'] != 'beef' for i in e), e)
    clear(); put(8, F, 11, 'campfire' + beef(2, 100)); reopen(); hold('iron_axe'); stand(8, 9); G.aim(8.5, F + .3, 11.5); G.buttons(LEFT); G.wait(40); G.buttons(0); G.wait(3)
    stand(8, 11); G.wait(25); check('saved with its beef, which falls down when it is broken', at(8, F, 11)[0] == 'air' and G.count('beef') == 1, (at(8, F, 11), left(), ents('item')))
    clear()


def handy():
    """Shelves, conduits, locks, a compass on a lodestone, the debug stick (src/blkuse.s)"""
    def face(x, z, dx=0): use(x + .5 + dx, F + .5, z + .05)          # of a shelf that looks north: its left is east
    def holds(place, what):                                          # an item with its components, asked as a command does
        put(1, F, 1, 'air'); cmd('execute if items %s %s run setblock 1 %d 1 minecraft:gold_block' % (place, what, F)); G.wait(2); return at(1, F, 1)[0] == 'gold_block'
    def shelf(x, i, what): return holds('block %d %d 11 container.%d' % (x, F, i), what)
    print('-- shelves'); clear(); put(8, F, 11, 'oak_shelf[facing=north]'); hold('apple', 5); stand(8, 8); face(8, 11)
    check('a stack in the middle', shelf(8, 1, 'apple') and left() == [], left()); hold('stone', 3); face(8, 11, .35)
    check('another on the left', shelf(8, 0, 'stone') and left() == [], left()); hold('dirt', 2); face(8, 11); check('and one for the other', shelf(8, 1, 'dirt') and G.count('apple') == 5, left()); G.shot('shelf')
    put(9, F, 11, 'oak_shelf[facing=north]{Items:[{Slot:0b,id:"minecraft:dirt",count:1}]}'); put(9, F, 11, 'air'); G.wait(5); check('/setblock drops nothing', dropped() == [], dropped())
    cmd('clear'); hold('iron_axe'); G.aim(8.5, F + .5, 11.1); G.buttons(LEFT); G.wait(40); G.buttons(0); G.wait(3); stand(8, 11); G.wait(25)
    check('broken it gives all back', at(8, F, 11)[0] == 'air' and [G.count(i) for i in ('dirt', 'stone', 'oak_shelf')] == [2, 3, 1], (at(8, F, 11), left(), ents('item')))
    clear()
    for x in (7, 8, 9): put(x, F, 11, 'oak_shelf[facing=north]')
    for x in (7, 8, 9): put(x, F, 12, 'redstone_block')
    G.wait(4); hold('stick', 1); cmd('item replace entity @s hotbar.8 with minecraft:apple 9'); face(8, 11)
    check('with power the hotbar goes onto three', shelf(9, 0, 'stick') and shelf(7, 2, 'apple') and left() == [], (left(), at(7, F, 11), at(8, F, 11), at(9, F, 11))); G.shot('shelves')
    face(8, 11); check('and comes back', G.count('apple') == 9 and G.count('stick') == 1, left())
    reopen(); check('saved', at(8, F, 11)[1].get('powered') == 'true', at(8, F, 11))
    print('-- a conduit'); clear(); cmd('fill 6 %d 9 10 %d 13 minecraft:prismarine' % (F, F + 4)); cmd('fill 7 %d 10 9 %d 12 minecraft:water' % (F + 1, F + 3)); put(8, F + 2, 11, 'conduit')
    put(3, Y, 4, 'water'); G.send('tp 3.5 %d 4.5' % Y); G.wait(50); cmd('execute if entity @s[nbt={active_effects:[{id:"minecraft:conduit_power"}]}] run setblock 1 %d 1 minecraft:gold_block' % F); G.wait(2)
    check('gives power to who is in water', at(1, F, 1)[0] == 'gold_block', G.vit()); cmd('fill 6 %d 9 10 %d 9 minecraft:glass' % (F, F + 4)); G.look(-45, -5); G.wait(5); G.shot('conduit')
    cmd('fill 0 %d 0 16 %d 16 minecraft:air' % (F, F + 6)); put(3, Y, 4, 'stone'); cmd('effect clear @s')
    print('-- a lock'); clear(); put(8, F, 11, "chest[facing=north]{lock:{items:'minecraft:stick'}}"); hold('stone'); use(8.5, F + .4, 11.1); check('keeps a stone out', not G.menu()['open'], G.menu()); G.shot('locked')
    hold('stick'); use(8.5, F + .4, 11.1); check('and lets a stick in', G.menu()['open'], G.menu())
    if G.menu()['open']: G.tap(ESC); G.wait(3)
    print('-- a lodestone'); clear(); put(8, F, 11, 'lodestone'); hold('compass', 2); use(8.5, F + .5, 11)
    check('one of two compasses is bound', sorted(n for _, n in left()) == [1, 1], left())
    check('to that block', holds('entity @s container.*', 'compass[lodestone_tracker={target:{pos:[I;8,%d,11],dimension:"minecraft:overworld"},tracked:true}]' % F), left())
    G.tap(DIGITS[1]); G.wait(3); G.shot('compass'); put(8, F, 11, 'air'); G.wait(4)
    check('without it no target', not holds('entity @s container.*', 'compass[lodestone_tracker={target:{pos:[I;8,%d,11],dimension:"minecraft:overworld"},tracked:true}]' % F), left())
    print('-- the debug stick'); clear(); cmd('gamemode creative'); put(8, F, 11, 'oak_stairs[facing=north]'); hold('debug_stick'); use(8.5, F + .3, 11)
    check('changes the first property', at(8, F, 11)[1].get('facing') == 'south', at(8, F, 11)); G.shot('stick')
    G.click(LEFT); G.wait(8); G.click(LEFT); G.wait(8); check('breaks nothing', at(8, F, 11)[0] == 'oak_stairs', at(8, F, 11))
    use(8.5, F + .3, 11.9 if at(8, F, 11)[1].get('facing') == 'north' else 11); check('and now the half', at(8, F, 11)[1].get('half') == 'top', at(8, F, 11))
    cmd('gamemode survival'); clear()


def geyser():
    """Potent sulfur (src/sulfur.s): dormant, erupting, dormant again; who is in the water goes up; the gas makes sick"""
    def pool(sulfur, below):
        clear(); cmd('fill 7 %d 7 9 %d 9 stone' % (F, F + 1)); put(8, F - 1, 8, below); put(8, F, 8, sulfur); put(8, F + 1, 8, 'water'); G.wait(5)
    def state(): return at(8, F, 8)[1].get('potent_sulfur_state')
    def top(what, n):
        y = 0
        for _ in range(n): G.wait(1); y = max([y] + what())
        return y - F
    print('-- potent sulfur'); cmd('gamemode survival'); pool('potent_sulfur[potent_sulfur_state=dormant]{countdown:2}', 'magma_block'); stand(8, 3)
    cmd("summon pig 8.5 %d 8.5" % (F + 1)); G.look(0, -5); seen = []
    for n in range(100):
        G.wait(1); seen.append((state(), max([e['pos'][1] - F for e in ents('pig')] + [0])))
        if n and seen[-1][0] == 'erupting' and seen[-2][0] != 'erupting': G.wait(4); G.shot('geyser')
    kinds = [k for i, (k, _) in enumerate(seen) if not i or seen[i - 1][0] != k]
    check('two seconds dormant, erupting for one or two, dormant again', kinds == ['dormant', 'erupting', 'dormant'], kinds)
    check('it throws the pig', max(y for _, y in seen) > 3, max(y for _, y in seen)); cmd('kill @e[type=pig]')
    pool('potent_sulfur', 'lava'); check('over lava it never stops', state() == 'continuous', state())
    G.send('tp 8.5 %f 8.5' % (F + 1)); y = top(lambda: [G.pos()[1]], 40); check('and throws the player', y > 3, y)
    pool('potent_sulfur', 'stone'); check('over stone there is only gas', state() == 'wet', state())
    G.send('tp 8.5 %f 8.5' % (F + 1)); G.wait(30); G.shot('gas')
    put(2, F, 2, 'air'); cmd('execute if entity @s[nbt={active_effects:[{id:"minecraft:nausea"}]}] run setblock 2 %d 2 gold_block' % F); G.wait(2); check('which makes sick', at(2, F, 2)[0] == 'gold_block', at(2, F, 2))
    put(8, F - 1, 8, 'stone'); cmd('effect clear @s'); cmd('gamemode creative'); clear()


def structure():
    """Structure blocks (src/strblock.s): by a signal, one of the game's own, a file of the world, saving"""
    import gzip, zipfile, structure_file as sf
    def sb(x, z, mode, name, size=(0, 0, 0), pos=(0, 0, 2), more=''):
        put(x, F, z, "structure_block[mode=%s]{mode:'%s',name:'%s',posX:%d,posY:%d,posZ:%d,sizeX:%d,sizeY:%d,sizeZ:%d%s}" % ((mode, mode.upper(), name) + pos + size + (more,)))
    def pulse(x, z): put(x, F, z, 'redstone_block'); G.wait(3); put(x, F, z, 'air'); G.wait(3)
    print("-- one of the game's own"); clear(); cmd('gamemode creative'); jar = os.environ.get('MC_JAR', os.path.expanduser('~/Library/Application Support/minecraft/versions/neoforge-26.4.1.4-beta/neoforge-26.4.1.4-beta.jar'))
    if os.path.exists(jar):
        r = sf.Reader(gzip.decompress(zipfile.ZipFile(jar).read('data/minecraft/structure/igloo/top.nbt'))); r.i = 3; t = r.get(10)
        sb(4, 4, 'load', 'igloo/top', more=',strict:1b'); pulse(4, 3)
        want = {tuple(b['pos']): t['palette'][b['state']] for b in t['blocks']}; got, n = [], 0
        for (x, y, z), w in want.items():
            name = (w.get('id') or w['Name']).split(':')[1]; have = at(4 + x, F + y, 6 + z); n += name != 'air'
            if name == 'structure_void': continue
            if have[0] != name or any(have[1].get(k) != v for k, v in (w.get('properties') or w.get('Properties') or {}).items()): got.append(((x, y, z), w, have))
        check('an igloo, every one of its %d cells' % len(want), n > 50 and not got, (n, got[:4])); stand(14, 2); G.look(45, 10); G.wait(10); G.shot('igloo')
    else: print('SKIP  the jar with the templates is not there')
    print('-- saved by a signal'); clear()
    put(5, F, 6, 'gold_block'); put(6, F, 6, "chest[facing=south]{Items:[{Slot:0b,id:'minecraft:stick',count:5}]}"); cmd("summon armor_stand 5.5 %d 7.5" % F)
    sb(5, 4, 'save', 'e2e:mem', (2, 1, 2), more=',ignoreEntities:0b'); pulse(5, 3)
    check('that writes no file', not os.path.exists(os.path.join(OUT, 'world/generated/e2e')))
    sb(11, 4, 'load', 'e2e:mem', more=',ignoreEntities:0b,rotation:\'CLOCKWISE_180\''); pulse(11, 3)
    check('and turned half around', (at(11, F, 6)[0], at(10, F, 6)[0], at(10, F, 6)[1].get('facing')) == ('gold_block', 'chest', 'north'), (at(11, F, 6), at(10, F, 6)))
    e = sorted(tuple(round(v, 2) for v in e['pos']) for e in ents('armor_stand')); check('with its armor stand', len(e) == 2 and e[1] == (11.5, F, 5.5), e); G.shot('saved')
    print('-- after the world was closed'); d = os.path.join(OUT, 'world/generated/e2e/structures'); check('saved and closed', G.quit() == 0)
    os.makedirs(d); root = {'size': [3, 1, 1], 'entities': [], 'DataVersion': 5141, 'palette': [{'id': 'minecraft:oak_fence'}, {'id': 'minecraft:redstone_block'}],
        'blocks': [{'pos': [0, 0, 0], 'state': 0}, {'pos': [1, 0, 0], 'state': 0}, {'pos': [2, 0, 0], 'state': 1}]}
    with open(os.path.join(d, 'row.nbt'), 'wb') as f: f.write(gzip.compress(b'\x0a\0\0' + sf.put(root)[1]))
    globals()['G'] = Game(OUT, os.path.join(OUT, 'world'), name='blocks2'); G.ready(); G.send('spawning 0'); G.wait(10)
    check('what was only in memory is gone', cmd('fill 10 %d 5 11 %d 6 air' % (F, F)) is None and (pulse(11, 3) or at(11, F, 6)[0] == 'air'), at(11, F, 6))
    put(12, F, 12, 'redstone_lamp'); sb(9, 10, 'load', 'e2e:row'); pulse(9, 9); f = at(10, F, 12)
    check('a file of the world is read', f[0] == 'oak_fence' and at(11, F, 12)[0] == 'redstone_block', f)
    check('its fence joins on both sides', (f[1].get('west'), f[1].get('east')) == ('true', 'true'), f)
    check('the lamp beside it goes on', at(12, F, 12)[1].get('lit') == 'true', at(12, F, 12)); G.look(-30, 20); G.wait(5); G.shot('row')
    clear()


def box(y0=F, y1=F + 34): return Counter(B.name(s) for s in G.states((x, y, z) for y in range(y0, y1) for z in range(-1, 18) for x in range(-1, 18)))
def bare(soil='grass_block'):
    cmd('gamemode creative'); stand(2, 8)
    cmd('fill -8 %d -8 24 %d 24 minecraft:air' % (F, F + 14)); cmd('fill -8 %d -8 24 %d 24 minecraft:air' % (F + 15, F + 34))
    cmd('kill @e[type=!player]'); cmd('fill 0 %d 0 16 %d 16 minecraft:%s' % (Y, Y, soil)); G.wait(2)
def meal(x, z, gone, n=64, y=F + .2):
    """bone meal on the plant until it is no longer there"""
    cmd('gamemode survival'); stand(x - 2, z); hold('bone_meal', 64)
    for i in range(n):
        if at(x, F, z)[0] != gone: return i
        use(x + .5, y, z + .5, 2)
    return -1
def plant(name, cells):
    for x, z in cells: put(x, F, z, name)
ONE, FOUR = [(8, 8)], [(8, 8), (9, 8), (8, 9), (9, 9)]


def trees(rows=(('oak_sapling', ONE, 'oak_log', 'oak_leaves'), ('birch_sapling', ONE, 'birch_log', 'birch_leaves'),
        ('spruce_sapling', ONE, 'spruce_log', 'spruce_leaves'), ('jungle_sapling', ONE, 'jungle_log', 'jungle_leaves'),
        ('acacia_sapling', ONE, 'acacia_log', 'acacia_leaves'), ('cherry_sapling', ONE, 'cherry_log', 'cherry_leaves'),
        ('mangrove_propagule', ONE, 'mangrove_log', 'mangrove_leaves'), ('azalea', ONE, 'oak_log', 'azalea_leaves'))):
    """saplings under bone meal: the trees are made by the world generator's features"""
    print('-- saplings')
    for what, cells, log, leaf in rows:
        bare('dirt' if what != 'azalea' else 'moss_block'); plant(what, cells); n = meal(8, 8, what); c = box()
        check('%d %s grow%s' % (len(cells), what, 's' if len(cells) == 1 else ''), n > 0 and c[log] >= 4 * len(cells) and c[leaf] > 15 and at(8, F, 8)[0] != what, (n, c))
        if what in ('oak_sapling', 'dark_oak_sapling', 'cherry_sapling'): G.look(-60, -20); G.wait(20); G.shot(what)
    bare(); cmd('gamemode creative')


def bigtrees():
    trees((('dark_oak_sapling', FOUR, 'dark_oak_log', 'dark_oak_leaves'), ('pale_oak_sapling', FOUR, 'pale_oak_log', 'pale_oak_leaves'),
        ('spruce_sapling', FOUR, 'spruce_log', 'spruce_leaves'), ('jungle_sapling', FOUR, 'jungle_log', 'jungle_leaves')))


def grow():
    """mushrooms, fungi and the ground under bone meal, and saplings that cannot grow"""
    print('-- things that grow')
    bare('dirt'); plant('dark_oak_sapling', ONE); n = meal(8, 8, 'dark_oak_sapling', 20)
    check('one dark oak alone stays small', n == -1 and at(8, F, 8)[0] == 'dark_oak_sapling', (n, at(8, F, 8)))
    bare('dirt'); plant('oak_sapling', ONE); put(8, F + 2, 8, 'stone'); n = meal(8, 8, 'oak_sapling', 20); c = box()
    check('a sapling under a stone stays one', n == -1 and at(8, F, 8) == ('oak_sapling', {'stage': '1'}) and set(c) == {'air', 'oak_sapling', 'stone'}, (n, c, at(8, F, 8)))
    for what in ('red_mushroom', 'brown_mushroom'):
        bare('mycelium'); plant(what, ONE); n = meal(8, 8, what); c = box()
        check('%s grows' % what, n > 0 and c['mushroom_stem'] >= 4 and c[what + '_block'] >= 20, (n, c))
    for what, soil, stem, cap in (('crimson_fungus', 'crimson_nylium', 'crimson_stem', 'nether_wart_block'), ('warped_fungus', 'warped_nylium', 'warped_stem', 'warped_wart_block')):
        bare(soil); plant(what, ONE); n = meal(8, 8, what); c = box()
        check('%s grows' % what, n > 0 and c[stem] >= 4 and c[cap] > 10, (n, c))
    def ground(soil):
        bare(soil); cmd('gamemode survival'); stand(7, 8); hold('bone_meal', 1); G.aim(8.5, F, 9.5); G.wait(1); G.click(RIGHT); G.wait(3); return box(Y - 1, F + 4)
    c = ground('grass_block'); check('grass takes bone meal', c['short_grass'] >= 5 and left() == [], c); G.look(-90, 30); G.wait(5); G.shot('grass')
    c = ground('moss_block'); check('moss spreads', c['moss_carpet'] + c['short_grass'] + c['azalea'] >= 3, c)
    flowers = {'dandelion', 'poppy', 'azure_bluet', 'oxeye_daisy', 'cornflower', 'allium', 'orange_tulip', 'pink_tulip', 'red_tulip', 'white_tulip', 'lily_of_the_valley', 'blue_orchid', 'wildflowers'}
    seen = Counter()
    for i in range(5):
        seen += ground('grass_block')
        if flowers & set(seen): break
    check('with the flowers of the biome', flowers & set(seen), seen)
    c = ground('crimson_nylium'); check('nylium takes bone meal', c['crimson_roots'] + c['crimson_fungus'] >= 1, c)
    bare('dirt'); put(8, F, 8, 'birch_sapling'); cmd('gamerule random_tick_speed 300')
    for i in range(200):                              # two steps, each 1 in 7 of about 15 random ticks per 200: a few hundred ticks, by luck more
        G.wait(5)
        if at(8, F, 8)[0] != 'birch_sapling': break
    cmd('gamerule random_tick_speed 0'); c = box()
    check('a sapling grows by itself', c['birch_log'] >= 4 and c['birch_leaves'] > 15, c)
    bare(); cmd('gamemode creative')


fresh()
ALL = [('bed', bed), ('fill', fill), ('hold', keep), ('hives', hives), ('power', power), ('dispense', dispense), ('adventure', adventure), ('basic', basic), ('steps', steps), ('odds', odds), ('crafter', crafter), ('trees', trees), ('bigtrees', bigtrees), ('grow', grow), ('sculk', sculk), ('spawner', spawner), ('command', command), ('structure', structure), ('campfire', campfire), ('geyser', geyser), ('handy', handy), ('heard', heard), ('eggs', eggs)]
for n in PARTS:
    if n not in dict(ALL): check('there is a part ' + n, False)      # else a wrong name would pass without a test
for n, f in ALL:
    if part(n):
        try: f()
        except Exception as e: check('part ' + n, False, repr(e))
        fresh()
check('alive', not G.vit()['dead'], G.vit())
check('it quits cleanly', G.quit() == 0)
print('blocks: %s' % ('%d failed' % len(bad) if bad else 'all passed'))
sys.exit(1 if bad else 0)
