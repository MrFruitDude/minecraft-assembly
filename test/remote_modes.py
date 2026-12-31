"""Game modes, the operator's level and a spectator's camera of remote.s with packets written here: no server, no window.

    python3 -B test/remote_modes.py         (after build/t_remote/build.sh)
"""
import shutil, struct

import remote_live as live
from remote_tags import add, data, nbt, string, var

FOLDER = live.ROOT / 'build/t_remote/modes'


def main():
    shutil.rmtree(FOLDER, ignore_errors=True)
    live.LIVE = FOLDER
    (FOLDER / 'home').mkdir(parents=True)
    check = live.check
    c = live.Client()
    c.do('bare', quiet=True)

    def send(ident, body, want=0):
        ok, out = c.do(f'packet {ident} {body.hex()}', quiet=True)
        if out != [f'packet {want}']:
            check(f'packet {ident} is taken', False, out)

    def gm():                           # mode, before, flies, may, watches, camera
        w = c.do('gm', quiet=True)[1][0].split()
        return tuple(int(w[i]) for i in (1, 2, 4, 6, 8, 10))

    def mode(m):
        send(40, b'\3' + struct.pack('>f', m))

    def spawn(m, before):               # SpawnInfo: type 0, name, mode, previous, not flat, no death, cooldown, sea
        return var(0) + string('minecraft:overworld') + var(m) + var(before + 1) + b'\0\0' + var(0) + var(63)

    def login(m, before):
        send(51, struct.pack('>i', 7) + b'\0' + var(0) + var(20) + var(10) + var(8) + b'\0\1\0' + spawn(m, before) + b'\0\0')

    login(2, -1)
    check('login in adventure', gm()[:4] == (2, -1, 0, 0), gm())
    login(3, 1)
    check('login as a spectator, before in creative', gm()[:3] == (3, 1, 1), gm())
    login(0, -1)
    check('login in survival', gm()[:3] == (0, -1, 0), gm())
    before = 0
    for m in (1, 2, 3, 0, 3, 1, 0):
        mode(m)
        g = gm()
        check(f'from {before} to {m}', g[:2] == (m, before) and g[2] == (m == 3 or m == 1 and before == 3), g)
        before = m
    mode(0)
    check('the same mode again keeps the one before', gm()[:2] == (0, 1), gm())
    send(66, b'\6' + struct.pack('>ff', .05, .1))
    check('the abilities have the last word on flying', gm()[2] == 1, gm())
    send(66, b'\0' + struct.pack('>ff', .05, .1))
    check('and take it back', gm()[2] == 0, gm())

    for level in range(5):
        send(35, struct.pack('>ib', 7, 24 + level))
        check(f'operator level {level}', gm()[3] == (level >= 2), gm())
    send(35, struct.pack('>ib', 8, 24))
    send(35, struct.pack('>ib', 7, 29))
    check("another one's level and another event change nothing", gm()[3] == 1, gm())

    x, y, z = c.pos()
    cow = int(c.do('type minecraft:cow', quiet=True)[1][0].split()[1])
    send(*add(100, cow, x + 3, y + 2, z))
    send(*add(101, cow, x - 5, y, z))
    send(96, var(100))
    check('only a spectator looks through others', gm()[4] == 0, gm())
    send(96, var(7))
    mode(3)
    send(96, var(100))
    check('through the eyes of a cow', gm()[4:] == (100, 100), gm())
    p = c.pos()
    check('where it is', live.close(p, (x + 3, y + 2, z), 1e-3), p)
    send(96, var(999))
    check('an unknown entity changes nothing', gm()[4:] == (100, 100), gm())
    send(96, var(101))
    check('another cow', gm()[4:] == (101, 101) and live.close(c.pos(), (x - 5, y, z), 1e-3), gm())
    send(96, var(7))
    check('and its own again', gm()[4:] == (0, 0), gm())
    send(96, var(100))
    send(79, var(1) + var(100))
    c.do('camera', quiet=True)
    check('it goes away', gm()[4:] == (0, 0), gm())
    send(96, var(101))
    send(85, spawn(0, 3) + b'\0')
    check('a new life has its own eyes', gm() == (0, 3, 0, 1, 0, 0), gm())
    # what an adventure player's item may break and be placed on. ids by the client's own words
    def number(what, name):
        return int(c.do(f'{what} {name}', quiet=True)[1][0].split()[1])

    def rules(state):
        w = c.do(f'rules minecraft:{state}', quiet=True)[1][0].split()
        assert int(w[1]) >= 0, state
        return int(w[3]), int(w[5])

    def predicate(blocks=None, state=None, tag=False, exact=0, partial=0):
        out = b'\0'
        if isinstance(blocks, str):
            out = b'\1' + var(0) + string(blocks)
        elif blocks is not None:
            out = b'\1' + var(len(blocks) + 1) + b''.join(var(number('blockid', 'minecraft:' + b)) for b in blocks)
        if state is None:
            out += b'\0'
        else:
            out += b'\1' + var(len(state))
            for k, v in state.items():
                out += string(k)
                if isinstance(v, str):
                    out += b'\1' + string(v)
                else:
                    out += b'\0' + b''.join(b'\0' if x is None else b'\1' + string(x) for x in v)
        out += b'\1' + nbt({'a': 'b'}) if tag else b'\0'
        return out + var(exact) + var(partial) + (b'\1' + var(3) + nbt({'x': 'y'})) * partial

    stick = number('itemid', 'minecraft:stick')

    def give(on=None, breaks=None):     # each a list of predicates; 14 can_place_on, 15 can_break
        parts = [(i, p) for i, p in ((14, on), (15, breaks)) if p is not None]
        send(111, var(0) + var(1) + var(stick) + var(len(parts)) + var(0) + b''.join(var(i) + var(len(p)) + b''.join(p) for i, p in parts))

    mode(2)
    give()
    check('a plain stick', rules('stone') == (0, 0), rules('stone'))
    give(breaks=[predicate(['stone'])])
    check('may break stone', rules('stone') == (1, 0) and rules('dirt') == (0, 0), (rules('stone'), rules('dirt')))
    give(on=[predicate(['stone', 'dirt'])], breaks=[predicate(['sand'])])
    check('placed on two, breaks a third', [rules(b) for b in ('stone', 'dirt', 'sand', 'oak_log')] == [(0, 1), (0, 1), (1, 0), (0, 0)])
    give(breaks=[predicate('minecraft:logs'), predicate(['stone'])])
    check('a tag, or another one', [rules(b)[0] for b in ('oak_log', 'stone', 'dirt')] == [1, 1, 0])
    give(breaks=[predicate(['oak_log'], {'axis': 'x'})])
    check('a property', [rules(f'oak_log[axis={a}]')[0] for a in 'xyz'] == [1, 0, 0])
    give(breaks=[predicate(None, {'age': ('2', '5')})])
    check('a range', [rules(f'wheat[age={a}]')[0] for a in range(8)] == [0, 0, 1, 1, 1, 1, 0, 0])
    give(breaks=[predicate(None, {'age': (None, '5')})])
    check('an open one', [rules(f'wheat[age={a}]')[0] for a in range(8)] == [1] * 6 + [0, 0])
    give(breaks=[predicate(['stone'], tag=True), predicate(['dirt'], partial=2), predicate(['sand'])])
    check('NBT never holds, the rest is read past', [rules(b)[0] for b in ('stone', 'dirt', 'sand')] == [0, 1, 1])
    give(breaks=[predicate(['minecraft:stone'[10:]] * 40 + ['dirt'])])
    check('a long list', rules('dirt') == (1, 0) and rules('sand') == (0, 0))
    mode(0)
    check('in survival everything', rules('sand') == (1, 1))
    mode(3)
    check('as a spectator nothing', rules('dirt') == (0, 0))

    def body():
        return [int(v) for v in c.do('body', quiet=True)[1][0].split()[1:]]

    mode(0)
    c.do('tick', quiet=True)
    check('stands', body()[0] == 0 and body()[2] == 1800, body())
    send(*data(7, (0, 0, b'\x80')))
    check('the server says it glides', body()[0] == 1, body())
    rocket = int(c.do('type minecraft:firework_rocket', quiet=True)[1][0].split()[1])
    c.do('look 0 0', quiet=True)
    send(*add(200, rocket, 0, 0, 0))
    c.do('tick', quiet=True)
    check("another's rocket does not pull", body()[3] == 0, body())
    send(*data(200, (9, 19, var(8))))
    c.do('tick', quiet=True)
    check('its own does', body()[3] == 850, body())     # 0.1 + 1.5 / 2
    c.do('tick', quiet=True)
    check('and again', body()[3] == 1275, body())       # + 0.1 + (1.5 - 0.85) / 2
    send(*data(7, (0, 0, b'\0')))
    c.do('tick', quiet=True)
    check('it ends: no more pulling', body()[0] == 0 and body()[2:4] == [1800, 1275], body())
    send(*data(7, (0, 0, b'\x80')))
    send(85, spawn(0, 3) + b'\0')
    check('a new life does not glide', body()[0] == 0, body())
    # items.rs of Horizon knows what has a use; here by hand
    acts = '''apple potion honey_bottle milk_bucket water_bucket bucket cod_bucket shield elytra iron_chestplate leather_boots egg blue_egg snowball
        ender_pearl ender_eye oak_boat bamboo_raft oak_chest_boat bow crossbow trident iron_spear fishing_rod map written_book bundle red_bundle
        glass_bottle brush goat_horn spyglass wind_charge experience_bottle sweet_berries'''.split()
    passes = '''stick stone dirt diamond_sword iron_pickaxe flint_and_steel carved_pumpkin skeleton_skull bone_meal carrot_on_a_stick arrow
        filled_map saddle book paper bowl torch egg_spawn'''.split()[:-1]
    got = {i: c.do(f'ends minecraft:{i}', quiet=True)[1] for i in acts + passes}
    check('what acts ends the click', not [i for i in acts if got[i] != ['ends 1 1']], [i for i in acts if got[i] != ['ends 1 1']])
    check('what does not leaves it to the other hand', not [i for i in passes if got[i] != ['ends 0 0']], [(i, got[i]) for i in passes if got[i] != ['ends 0 0']])
    check('a rocket acts while gliding', c.do('ends minecraft:firework_rocket', quiet=True)[1] == ['ends 0 1'])
    check('client ends well', c.stop() == 0)
    err = (FOLDER / 'stderr.txt').read_text()
    check('nothing on stderr', not err.strip(), err[-300:])
    print(f'{len(live.bad)} failed: {live.bad}' if live.bad else 'all passed')
    raise SystemExit(bool(live.bad))


if __name__ == '__main__':
    main()
