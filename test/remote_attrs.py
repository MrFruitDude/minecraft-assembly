"""attrwire.s: attribute packets written here against AttributeInstance.calculateValue worked out here, and item cooldowns
(packet 23); no server, no window.

    python3 -B test/remote_attrs.py         (after build/t_remote/build.sh)
"""
import json, math, shutil, struct

import remote_live as live
from remote_tags import string, var

FOLDER = live.ROOT / 'build/t_remote/attrs'
f32 = lambda v: struct.unpack('>f', struct.pack('>f', v))[0]
REPORT = {k[10:]: {n: e['protocol_id'] for n, e in v['entries'].items()}
          for k, v in json.load(open(live.ROOT / 'build/pack/export/report_registries.json')).items()}
IDS = {n[10:]: i for n, i in REPORT['attribute'].items()}
# the order of the command `attrs`: name, a plain player's number, least, most
NAMES = [('step_height', f32(.6), 0, 10), ('gravity', .08, -1, 1), ('jump_strength', f32(.42), 0, 32), ('scale', 1, .0625, 16),
         ('sneaking_speed', f32(.3), 0, 1), ('friction_modifier', 1, 0, 2048), ('air_drag_modifier', 1, 0, 2048),
         ('movement_efficiency', 0, 0, 1), ('water_movement_efficiency', math.nan, 0, 1),
         ('movement_speed', 1, 0, 1024), ('attack_speed', 4, 0, 1024), ('attack_damage', 1, 0, 2048), ('max_health', 20, 1, 1024),
         ('max_absorption', 0, 0, 2048), ('safe_fall_distance', 3, -1024, 1024), ('luck', 0, -1024, 1024), ('', 1, 0, 0),
         ('armor', 0, 0, 30), ('armor_toughness', 0, 0, 20), ('knockback_resistance', 0, -2, 1),
         ('entity_interaction_range', 3, 0, 64), ('block_interaction_range', 4.5, 0, 64),
         ('mining_efficiency', math.nan, 0, 1024), ('submerged_mining_speed', math.nan, 0, 20), ('block_break_speed', math.nan, 0, 1024)]


def main():
    shutil.rmtree(FOLDER, ignore_errors=True)
    live.LIVE = FOLDER
    (FOLDER / 'home').mkdir(parents=True)
    check = live.check
    c = live.Client()
    c.do('bare', quiet=True)

    def send(ident, body):
        ok, out = c.do(f'packet {ident} {body.hex()}', quiet=True)
        if out != ['packet 0']:
            check(f'packet {ident} is taken', False, out)

    def spawn(mode=0):
        return var(0) + string('minecraft:overworld') + var(mode) + var(0) + b'\0\0' + var(0) + var(63)

    def login(mode=0):
        send(51, struct.pack('>i', 7) + b'\0' + var(0) + var(20) + var(10) + var(8) + b'\0\1\0' + spawn(mode) + b'\0\0')

    def attributes(who, **given):       # name=(base, [(id, amount, operation)..]); a few in each packet
        while len(given) > 4:
            attributes(who, **{n: given.pop(n) for n in list(given)[:4]})
        send(135, var(who) + var(len(given)) + b''.join(
            var(IDS[n]) + struct.pack('>d', b) + var(len(m)) + b''.join(string(i) + struct.pack('>d', a) + var(o) for i, a, o in m)
            for n, (b, m) in given.items()))

    def value(name, base, mods):
        add = base + sum(a for i, a, o in mods if o == 0)
        v = add
        for i, a, o in mods:
            if o == 1:
                v += add * a
        for i, a, o in mods:
            if o == 2 and not (name == 'movement_speed' and i == 'minecraft:sprinting'):
                v *= 1 + a
        lo, hi = next((lo, hi) for n, _, lo, hi in NAMES if n == name)
        v = min(max(v, lo), hi)
        return v / f32(.1) if name == 'movement_speed' else v

    def same(what, want):
        got = [float(v) for v in c.do('attrs', quiet=True)[1][0].split()]
        off = [(n[0] or 'dig', g, w) for n, g, w in zip(NAMES, got, want) if not (g == w or math.isnan(g) and math.isnan(w) or abs(g - w) <= 1e-7 * abs(w))]
        check(what, len(got) == len(NAMES) and not off, off)

    plain = [n[1] for n in NAMES]
    login()
    same('a plain player', plain)
    attributes(8, scale=(3, []))
    same("another's attributes change nothing", plain)
    given = {}
    for i, (n, _, lo, hi) in enumerate(NAMES):
        if n:
            given[n] = (max(lo, .1) + (hi - max(lo, .1)) * .01 * (i % 5 + 1),
                        [('a:one', .01 * i, 0), ('a:two', .5, 2), ('a:three', .25, 1), ('a:four', -.125, 1), ('a:five', -.2, 2), ('minecraft:sprinting', .3, 2)][:i % 7])
    attributes(7, **given)
    full = [value(n[0], *given[n[0]]) if n[0] else 1 for n in NAMES]
    same('all 24, with up to six modifiers, in any order', full)
    attributes(7, movement_speed=(f32(.1), [('minecraft:sprinting', f32(.3), 2)]))
    full[9] = 1
    same("the sprint in the speed is left to the player's own", full)
    attributes(7, scale=(99, []), gravity=(-5, []), step_height=(math.nan, []))
    full[3], full[1], full[0] = 16, -1, 0
    same('held to their limits, and what is no number is the least', full)
    given.update(movement_speed=(f32(.1), []), scale=(99, []), gravity=(-5, []), step_height=(math.nan, []))
    send(85, spawn() + b'\1')
    same('another world: everything stays', full)
    send(85, spawn() + b'\0')
    bases = [value(n[0], given[n[0]][0], []) if n[0] else 1 for n in NAMES]
    bases[0] = 0
    same('a new life: only the bases stay', bases)
    login()
    same('a new login: a plain player', plain)
    attributes(7, scale=(2, []), entity_interaction_range=(5, []))
    c.do('leave', quiet=True)
    same('and after leaving', plain)

    # item cooldowns: packet 23 and how much of one is left
    def slot(n, item, *cooldown):       # cooldown = (seconds, group or None)
        body = b''
        if cooldown:
            s, g = cooldown
            body = var(REPORT['data_component_type']['minecraft:use_cooldown']) + struct.pack('>f', s) + (b'\1' + string(g) if g else b'\0')
        send(21, var(0) + var(0) + struct.pack('>h', 36 + n) + var(1) + var(REPORT['item']['minecraft:' + item]) + var(len(cooldown) and 1) + var(0) + body)

    def cool(what, *want):
        got = [float(c.do(f'cool {n}', quiet=True)[1][0]) for n in range(len(want))]
        check(what, all(abs(a - b) < 1e-5 for a, b in zip(got, want)), (got, want))

    def ticks(n):
        for _ in range(n):
            c.do('tick', quiet=True)

    c.do('bare', quiet=True)
    login()
    slot(0, 'ender_pearl')
    slot(1, 'stick', 3, 'test:dash')
    slot(2, 'stick', 3, 'minecraft:ender_pearl')
    slot(3, 'stick', 3, None)
    cool('nothing cools down', 0, 0, 0, 0)
    send(23, string('minecraft:ender_pearl') + var(20))
    cool('a pearl, and what shares its group', 1, 0, 1, 0)
    ticks(5)
    send(23, string('test:dash') + var(10))
    cool('five ticks later, and a group that is no item', .75, 1, .75, 0)
    ticks(5)
    send(23, string('stick') + var(4))
    cool('three at once, one without its namespace', .5, .5, .5, 1)
    send(23, string('test:dash') + var(0))
    cool('0 ends one, the others go on', .5, 0, .5, 1)
    ticks(4)
    cool('one has run out', .3, 0, .3, 0)
    send(23, string('minecraft:ender_pearl') + var(100))
    ticks(10)
    cool('a second one begins anew', .9, 0, .9, 0)
    for i in range(60):
        send(23, string(f'x:{i}') + var(50))
    send(23, string('minecraft:ender_pearl') + var(2**31 - 1))
    send(23, string('minecraft:ender_pearl') + var(-5))
    cool('sixty groups, the longest time and a negative one', 0, 0, 0, 0)
    send(85, spawn() + b'\0')
    slot(1, 'stick', 3, 'x:3')
    cool('a new life has none', 0, 0)
    print('client ended with', c.stop())
    err = (FOLDER / 'stderr.txt').read_text()
    check('nothing on stderr', not err.strip(), err[-300:])
    print(f'{len(live.bad)} failed: {live.bad}' if live.bad else 'all passed')
    live.sys.exit(bool(live.bad))


if __name__ == '__main__':
    main()
