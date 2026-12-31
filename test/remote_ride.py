"""ridewire.s: who sits on what (packet 110), the seats, and the boat and the horse that this client moves; no server, no
window. The numbers are those of AbstractBoat, AbstractHorse and the seats of the entity types, worked out here.

    python3 -B test/remote_ride.py          (after build/t_remote/build.sh)
"""
import math, shutil, struct

import remote_live as live
from remote_attrs import IDS
from remote_tags import add, data, string, var

FOLDER = live.ROOT / 'build/t_remote/ride'
ME = 7
FWD, BACK, LEFT, RIGHT, JUMP = 1, 2, 4, 8, 16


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

    def num(kind): return int(c.do('type minecraft:' + kind, quiet=True)[1][0].split()[1])
    def item(name): return int(c.do('itemid minecraft:' + name, quiet=True)[1][0].split()[1])
    def sits(on, *who): send(110, var(on) + var(len(who)) + b''.join(map(var, who)))
    def tick(n=1): return c.do(f'rtick {n}', quiet=True)[1][-1] == 'rides 1'
    def keys(n): c.do(f'input {n}', quiet=True)

    def ride():
        """(vehicle, driven, paddles, id, bar, has one, busy), {who: on what} in the order of the list"""
        out = c.do('ride', quiet=True)[1]
        return tuple(map(int, out[0].split()[1:])), [tuple(map(int, l.split()[1:])) for l in out[1:]]

    def where(i): return [float(v) for v in c.do(f'where {i}', quiet=True)[1][0].split()[1:]]
    def me():
        w = c.do('pos', quiet=True)[1][0].split()
        return [float(v) for v in w[1:6]]

    def near(what, got, want, by=2e-4):
        check(what, len(got) == len(want) and all(abs(a - b) <= by for a, b in zip(got, want)), (got, want))

    def turned(yaw, x, z):
        a = math.radians(-yaw)
        return x * math.cos(a) + z * math.sin(a), z * math.cos(a) - x * math.sin(a)

    send(51, struct.pack('>i', ME) + b'\0' + var(0) + var(20) + var(10) + var(8) + b'\0\1\0'
         + var(0) + string('minecraft:overworld') + var(0) + var(0) + b'\0\0' + var(0) + var(63) + b'\0\0')
    KINDS = dict(cow=100, pig=101, oak_boat=102, horse=103, minecart=104, happy_ghast=105, chicken=106, oak_chest_boat=107,
                 camel=108, zombie=109, villager=110)
    COW, PIG, BOAT, HORSE, CART, GHAST, CHICKEN, CHEST, CAMEL, ZOMBIE, VILLAGER = KINDS.values()
    for i, (kind, ident) in enumerate(KINDS.items()):
        send(*add(ident, num(kind), 20 * i, 100, 0))
    at = {ident: (20 * i, 100, 0) for i, ident in enumerate(KINDS.values())}

    # ---- who sits on what
    sits(PIG, COW)
    check('a cow on a pig', ride() == ((-1, 0, 0, 0, 0, 0, 0), [(COW, PIG)]), ride())
    sits(COW, PIG)
    check('nobody sits on what sits on them', ride()[1] == [(COW, PIG)], ride())
    sits(999, COW)
    check('an unknown vehicle changes nothing', ride()[1] == [(COW, PIG)], ride())
    sits(PIG, 998, CHICKEN, COW)
    check('unknown riders are left out, the rest keep their order', ride()[1] == [(CHICKEN, PIG), (COW, PIG)], ride())
    sits(ZOMBIE, COW)
    check('who sits down elsewhere gets up', ride()[1] == [(CHICKEN, PIG), (COW, ZOMBIE)], ride())
    send(79, var(1) + var(ZOMBIE))
    check('its vehicle is gone', ride()[1] == [(CHICKEN, PIG)], ride())
    sits(PIG)
    check('all get off', ride()[1] == [], ride())
    check('on foot there is nothing to do', not tick())

    # ---- a boat
    send(129, var(BOAT) + struct.pack('>dddddd', 40, 100, 0, 0, 0, 0) + struct.pack('>ffi', 90, 0, 0) + b'\0')
    tick(); keys(0)
    c.do('look 10 5', quiet=True)
    sits(BOAT, ME)
    check('in a boat', ride()[0][:2] == (BOAT, 0), ride())
    x, y, z, yaw, pitch = me()
    check('the look is the boat\'s', yaw % 360 == where(BOAT)[3] % 360, (yaw, where(BOAT)))
    check('and rides', tick())
    check('this client moves it, oars at rest', ride()[0][:4] == (BOAT, 1, 4, BOAT), ride())
    b, p = where(BOAT), me()
    near('the seat: a third of its height up, less 0.6', p[:3], (b[0], b[1] + .5625 / 3 - .6, b[2]))

    def boat_from(yaw):
        send(59, struct.pack('>dddff', 0, 200, 0, yaw, 0)); return where(BOAT)
    sits(BOAT); check('off again', ride()[0][:3] == (-1, 0, 0), ride())
    near('and it lies still', where(BOAT)[6:], (0, 0, 0))
    sits(BOAT, ME); tick()
    b = boat_from(0)
    near('the server puts it elsewhere', b[:4], (0, 200, 0, 0))
    vy = b[7]
    keys(FWD); tick()
    near('the keys of this tick count in the next', where(BOAT)[6:], (0, vy - .04, 0))
    check('hands at the oars', ride()[0][6] == 1, ride())
    tick()
    near('0.04 ahead', where(BOAT)[6:], (0, vy - .08, .04), 1e-5)
    check('both oars', ride()[0][2] == 7, ride())
    tick()
    near('0.9 of it in the air and 0.04 more', where(BOAT)[6:], (0, vy - .12, .076), 1e-5)
    b = where(BOAT)
    send(59, struct.pack('>dddff', 5, 300, 6, 0, 0))
    a = where(BOAT)
    near('corrected: there at once, the motion stays', a[:3] + a[6:], [5, 300, 6] + b[6:])
    send(55, var(BOAT) + var(1) + struct.pack('>hhh', 4096, 0, 0)); a2 = where(BOAT)
    near('what the server repeats of it does not count', a2, a)
    send(129, var(BOAT) + struct.pack('>dddddd', 1, 250, 2, 0, 0, 0) + struct.pack('>ffi', 45, 0, 0) + b'\0')
    near('a teleport does', where(BOAT)[:4], (1, 250, 2, 45))
    # turning: a degree a tick more, 0.9 of it kept in the air
    keys(LEFT); tick()
    sits(BOAT); sits(BOAT, ME); keys(RIGHT); tick()
    y0, l0 = where(BOAT)[3], me()[3]
    turn, sum_ = 0, 0
    for _ in range(5):
        turn = turn * .9 + 1; sum_ += turn
        tick()
    near('five ticks to the right', [where(BOAT)[3] - y0, me()[3] - l0], [sum_, sum_], .02)
    check('one oar', ride()[0][2] == 5, ride())
    keys(LEFT); tick(); tick()
    check('the other', ride()[0][2] == 6, ride())
    keys(0)

    # two in it, and who sits in front
    for name, boat, front in (('boat', BOAT, .2), ('chest boat', CHEST, .15)):
        sits(boat, ME); tick()
        b = where(boat)
        if boat == CHEST:
            near('alone in a chest boat', me()[:3], (b[0] + turned(b[3], 0, front)[0], b[1] + .5625 / 3 - .6, b[2] + turned(b[3], 0, front)[1]))
    sits(BOAT, ME, ZOMBIE)                                  # gone: only the player
    check('one that is gone does not sit', ride()[1] == [(ME, BOAT)], ride())
    sits(BOAT, ME, VILLAGER); tick()
    b = where(BOAT)
    near('in front 0.2', me()[:3:2], [b[0] + turned(b[3], 0, .2)[0], b[2] + turned(b[3], 0, .2)[1]])
    near('behind -0.6', where(VILLAGER)[:3:2], [b[0] + turned(b[3], 0, -.6)[0], b[2] + turned(b[3], 0, -.6)[1]])
    sits(BOAT, COW, ME); tick()
    check('behind a cow nobody steers', ride()[0][:3] == (BOAT, 0, 0), ride())
    b = where(BOAT)
    near('and sits behind', me()[:3:2], [b[0] + turned(b[3], 0, -.6)[0], b[2] + turned(b[3], 0, -.6)[1]])
    near('an animal 0.2 further ahead', where(COW)[:3:2], [b[0] + turned(b[3], 0, .4)[0], b[2] + turned(b[3], 0, .4)[1]])
    near('and across', [(where(COW)[3] - b[3]) % 360], [90 if COW % 2 == 0 else 270], .01)
    send(79, var(1) + var(BOAT))
    check('the boat breaks', ride() == ((-1, 0, 0, BOAT, 0, 0, 0), []) or ride()[0][:3] == (-1, 0, 0) and not ride()[1], ride())
    check('on foot', not tick())

    # ---- a cart: the server moves it
    sits(CART, ME); tick()
    check('in a cart', ride()[0][:2] == (CART, 0), ride())
    b = where(CART); near('its seat', me()[:3], (b[0], b[1] + .1875 - .6, b[2]))
    sits(CART, VILLAGER); tick()
    b = where(CART); w = where(VILLAGER)
    print('     a villager in a cart sits', round(w[1] - b[1], 4))
    sits(CART)

    # ---- a horse
    sits(HORSE, ME); tick()
    check('without a saddle it goes where it wants, without a bar', ride()[0][:2] == (HORSE, 0) and ride()[0][5] == 0, ride())
    b = where(HORSE); near('its seat', me()[:3], (b[0], b[1] + 1.44375 - .6, b[2]))
    send(105, var(HORSE) + b'\x07' + var(1) + var(item('saddle')) + b'\0\0'); tick()
    send(102, var(HORSE) + b'\x09\x03' + struct.pack('>f', 17) + b'\xff'); tick()
    hearts = lambda: c.do('hearts', quiet=True)[1]
    check("the mount's hearts are there to draw", hearts()[0].split()[1] == '17000' and int(hearts()[0].split()[2]) >= 17000, hearts())
    check('with a saddle this client moves it', ride()[0][:3] == (HORSE, 1, 0) and ride()[0][5] == 1, ride())
    keys(JUMP); bars = []
    for _ in range(12):
        tick(); bars.append(ride()[0][4])
    want = [0] + [min(1000, i * 100) if i < 10 else round(1000 * (.8 + 2 / (i - 9) * .1)) for i in range(1, 12)]
    check('the bar of its jump', all(abs(a - b) <= 1 for a, b in zip(bars, want)), (bars, want))
    keys(0); tick()
    check('let go', ride()[0][1] == 1, ride())
    c.do('look 30 10', quiet=True); tick()
    near('it looks where the player looks', [where(HORSE)[3] % 360, where(HORSE)[4]], [30, 5], .01)
    sits(HORSE, COW, ME); tick()
    check('not behind another rider', ride()[0][:2] == (HORSE, 0), ride())
    sits(HORSE)
    send(105, var(HORSE) + b'\x07' + var(0)); sits(HORSE, ME); tick()
    check('the saddle is taken off', ride()[0][1] == 0, ride())
    sits(HORSE)

    # ---- the other seats
    for name, v, (sx, sy, sz) in (('chicken', CHICKEN, (0, .7, -.1)), ('pig', PIG, (0, .86875, 0)), ('cow', COW, (0, 1.36875, 0))):
        sits(v, ME); tick()
        b = where(v); dx, dz = turned(b[3], sx, sz)
        near('on a ' + name, me()[:3], (b[0] + dx, b[1] + sy - .6, b[2] + dz))
        sits(v)
    sits(GHAST, COW, PIG, CHICKEN, ME); tick()
    b = where(GHAST); dx, dz = turned(b[3], 1.7, 0)
    near('fourth on a happy ghast', me()[:3], (b[0] + dx, b[1] + 4 - .6, b[2] + dz))
    sits(CAMEL, ME, VILLAGER); tick()
    b = where(CAMEL); dx, dz = turned(b[3], 0, .5)
    near('in front on a camel', me()[:3], (b[0] + dx, b[1] + 2.375 - .375 - .6, b[2] + dz))
    dx, dz = turned(b[3], 0, -.7); w = where(VILLAGER)
    near('and behind', w[:3:2], (b[0] + dx, b[2] + dz))
    # one on another on a third: at the right place in the same tick
    sits(CAMEL); sits(PIG, CHICKEN); sits(COW, PIG); tick()
    a, b, d = where(COW), where(PIG), where(CHICKEN)
    print('     tower: pig', round(b[1] - a[1], 4), 'chicken', round(d[1] - b[1], 4))
    check('a tower', a[1] < b[1] < d[1] and abs(b[1] - a[1] - 1.36875) < .3, (a, b, d))
    c.do('leave', quiet=True)
    check('after leaving nobody rides', ride()[1] == [] and ride()[0][:2] == (-1, 0) or not ride()[1], ride())
    check('ends', c.stop() == 0)
    err = (FOLDER / 'stderr.txt').read_text()
    check('nothing on stderr', not err, err[-400:])
    print('all passed' if not live.bad else f'{len(live.bad)} failed')
    return bool(live.bad)


if __name__ == '__main__':
    raise SystemExit(main())
