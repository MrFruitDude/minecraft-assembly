"""remote.s against a real server: gives build/t_remote/run its commands and asks the server what became of them.

    tools/mpserver/start.sh --seed 5 --distance 8 -- python3 -B test/remote_live.py [first|mobs|all]

Everything stays on 127.0.0.1 and in build/t_remote/live (a temporary home and a throwaway world of our own).
"""
import hashlib, os, pathlib, queue, shutil, subprocess, sys, threading, time

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / 'tools/mpserver'))
from server import Server

LIVE = ROOT / 'build/t_remote/live'
bad = []


def check(what, ok, more=''):
    print(('ok   ' if ok else 'FAIL ') + what + (f'  [{more}]' if more != '' else ''), flush=True)
    if not ok:
        bad.append(what)


class Client:
    def __init__(self):
        env = dict(os.environ, T_REMOTE_HOME=str(LIVE / 'home'))
        self.p = subprocess.Popen([os.environ.get('RUN') or ROOT / 'build/t_remote/run'], cwd=ROOT, env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                                  stderr=(LIVE / 'stderr.txt').open('w'), text=True, bufsize=1)
        self.lines = queue.Queue()      # select() would not see what readline() has buffered
        threading.Thread(target=self.read, daemon=True).start()
        self.answer(60, 'ready')

    def read(self):
        for line in self.p.stdout:
            self.lines.put(line)
        self.lines.put('')

    def answer(self, limit, end=None):
        out, until = [], time.time() + limit
        while True:
            try:
                line = self.lines.get(timeout=max(0, until - time.time()))
            except queue.Empty:
                raise SystemExit(f'the client does not answer; so far {out}')
            if not line:
                raise SystemExit(f'the client stopped with {self.p.wait()}: {out} {(LIVE / "stderr.txt").read_text()[-2000:]}')
            line = line.rstrip('\n')
            if line in ('ok', 'fail') or line == end:
                return line != 'fail', out
            out.append(line)

    def do(self, text, limit=90, quiet=False):
        self.p.stdin.write(text + '\n')
        ok, out = self.answer(limit)
        if not quiet:
            print(f'  {text}: {"ok" if ok else "fail"} {out if len(out) < 14 else out[:14] + ["..."]}', flush=True)
        return ok, out

    def line(self, text):
        return self.do(text)[1][0].split()

    def pos(self):
        return [float(v) for v in self.line('pos')[1:4]]

    def stop(self):
        self.p.stdin.close()
        try:
            return self.p.wait(20)
        except subprocess.TimeoutExpired:
            self.p.kill()
            return 'killed'


def drawn(text):
    """Each letter with its color and styles: codes may be repeated or stand before nothing."""
    out, color, styles, i = [], '', '', 0
    while i < len(text):
        if text[i] == '\u00a7' and i + 1 < len(text):
            code = text[i + 1].lower()
            if code in 'klmno':
                styles = ''.join(sorted(set(styles + code)))
            else:                       # a color ends the styles, as in the game's font
                color, styles = '' if code == 'r' else code, ''
            i += 2
        else:
            out.append((text[i], color, styles))
            i += 1
    return out


def tree(folder):
    return {str(f.relative_to(folder)): hashlib.sha256(f.read_bytes()).hexdigest() for f in sorted(folder.rglob('*')) if f.is_file()}


def main():
    what = sys.argv[1] if len(sys.argv) > 1 else 'all'
    shutil.rmtree(LIVE, ignore_errors=True)
    (LIVE / 'home').mkdir(parents=True)
    s = Server(os.environ.get('MP_NAME', 'server'))
    s.attach()
    ax, ay, az = [int(float(v)) for v in os.environ['MP_ARENA'].split(',')]
    print('arena', ax, ay, az, flush=True)
    c = Client()
    try:
        run(what, s, c, ax, ay, az)
    finally:
        print('client ended with', c.stop())
    err = (LIVE / 'stderr.txt').read_text()
    check('nothing on stderr', not err.strip(), err[-300:])
    print(f'{len(bad)} failed: {bad}' if bad else 'all passed')
    sys.exit(bool(bad))


def join(s, c):
    began = time.time()
    c.do(f'connect 127.0.0.1:{os.environ["MP_PORT"]} AsmRemote')
    ok, out = c.do('play', 70)
    check('joined', ok, out)
    if not ok:
        sys.exit(1)
    print('   in the world after %.1f s' % (time.time() - began))
    for _ in range(4):                  # how fast they come
        c.do('wait 20', quiet=True)
        c.do('stats')
    ok, _ = c.do('settle', 70)
    check('chunks settle', ok)
    print('   settled after %.1f s' % (time.time() - began))
    c.do('stats')
    check('the server has us', 'AsmRemote' in s.online(), s.online())


def run(what, s, c, ax, ay, az):
    world = LIVE / 'world'
    if what == 'all':
        ok, out = c.do(f'local {world} 1234')
        check('a world of our own is made and left', ok)
        before = tree(world)
    join(s, c)
    c.do('clock')
    me, theirs = c.pos(), s.player('AsmRemote')['position']
    check('same position on both sides', all(abs(a - b) < 0.01 for a, b in zip(me, theirs)), f'{me} {theirs}')
    c.do('look 30 15')
    c.do('wait 2')
    c.do('stats')
    c.do('holes')
    c.do('shot build/t_remote/live/join.bmp')
    if what == 'first':
        c.do('leave')
        return
    if what == 'mobs':
        s.command('gamemode creative AsmRemote')
        moods(s, c, ax, ay, az)
        mobs(s, c, ax, ay, az)
        modes(s, c, ax, ay, az)
        c.do('leave')
        return
    play(s, c, ax, ay, az)
    c.do('leave')
    time.sleep(0.5)
    check('the server saw us leave', 'AsmRemote' not in s.online(), s.online())
    check('the local world is untouched', tree(world) == before)
    join(s, c)
    c.do('holes')
    c.do('leave')
    ok, out = c.do(f'local {world} 1234')
    check('the local world opens again with its block', ok and out[0] != 'local block 0', out)
    mode, body = c.line('gm'), c.line('body')
    check('nothing of the server is left in it: mode, rights, camera, gliding', mode[1] == '0' and mode[8] == mode[10] == '0' and body[1] == '0', f'{mode} {body}')


def second(name, steps):
    """Another player does these steps, on a thread of its own."""
    s = Server(name)                    # its own control connection: the first one is in use
    s.attach()
    print('   the other player:', s.act_player(*steps), flush=True)


def until(limit, test):
    end = time.time() + limit
    while time.time() < end:
        if test():
            return True
        time.sleep(0.1)
    return False


def close(a, b, by):
    return all(abs(p - q) <= by for p, q in zip(a, b))


def off_track(s, c, me):
    """How far the server's place for us is from the way we really went, and by how much we are ahead.

    We go on while the server is asked, so comparing two places would measure the load of the machine."""
    def here():
        return [float(v) for v in c.do('pos', quiet=True)[1][0].split()[1:4]]

    track, end, there = [here()], time.time() + 0.4, None
    while time.time() < end or there is None:
        if there is None and time.time() > end - 0.1:
            there = s.player(me)['position']
            now = here()
        track.append(here())
    best = 1e9
    for a, b in zip(track, track[1:]):
        d = [q - p for p, q in zip(a, b)]
        n = sum(v * v for v in d)
        t = max(0, min(1, sum((w - p) * v for w, p, v in zip(there, a, d)) / n)) if n else 0
        best = min(best, sum((p + t * v - w) ** 2 for p, v, w in zip(a, d, there)) ** .5)
    return best, sum((p - q) ** 2 for p, q in zip(now, there)) ** .5


def play(s, c, ax, ay, az):
    def block(x, y, z):
        return c.line(f'block {x} {y} {z}')[1].removeprefix('minecraft:')

    def inventory():
        return {int(w[1]): (w[2].removeprefix('minecraft:'), int(w[3])) for w in map(str.split, c.do('inv')[1]) if w[0] == 'slot'}

    def ents(kind):
        return [[float(v) for v in w[3:6]] for w in map(str.split, c.do('ents', quiet=True)[1]) if w[1] == 'minecraft:' + kind]

    me = 'AsmRemote'
    s.command(f'gamemode survival {me}')
    s.command('time set noon')
    s.command(f'tp {me} {ax + .5} {ay} {az + .5} 0 0')
    check('a teleport by the server', until(3, lambda: close(c.pos(), (ax + .5, ay, az + .5), 0.01)))

    print('- breaking and placing')
    at = ax + 2, ay, az
    s.command('setblock %d %d %d minecraft:dirt' % at)
    check('a block of the server arrives', until(3, lambda: block(*at) == 'dirt'))
    c.do(f'lookat {at[0] + .5} {at[1] + .5} {at[2] + .5}')
    c.do('hit')
    ok, _ = c.do('mine 80')
    check('broken here', ok and block(*at) == 'air')
    check('broken on the server', until(2, lambda: s.is_block(at, 'minecraft:air')))
    s.command(f'clear {me}')
    s.command(f'give {me} minecraft:stone 5')
    c.do('select 0')
    check('an item given arrives', until(3, lambda: inventory().get(0) == ('stone', 5)))
    c.do(f'lookat {at[0] + .5} {ay} {at[2] + .5}')
    check('placing is predicted', c.do('use')[1] == ['did 1'] and block(*at) == 'stone')
    check('placed on the server', until(2, lambda: s.is_block(at, 'minecraft:stone')))
    c.do('wait 10')
    check('and stays, one stone less', block(*at) == 'stone' and inventory().get(0) == ('stone', 4))
    c.do('drop 0')
    check('a dropped item exists on the server', until(3, lambda: s.items('minecraft:stone')))
    check('and here', until(3, lambda: ents('item')))

    print('- light')
    s.command(f'setblock {ax - 5} {ay} {az - 5} minecraft:glowstone')
    check('our light engine follows', until(3, lambda: c.line(f'light {ax - 5} {ay + 1} {az - 5}')[4] == '14'))

    print('- walking')
    s.command(f'tp {me} {ax + .5} {ay} {az - 3.5} 0 0')
    c.do('wait 5')
    c.do('look 0 0')
    c.do('input 1')
    c.do('wait 20')
    c.do('input 0')
    c.do('wait 10')
    here, there = c.pos(), s.player(me)['position']
    check('walked, and the server agrees', here[2] > az - 1 and close(here, there, 0.05), f'{here} {there}')

    for text in ('add t:bar "A boss bar"', f'set t:bar players {me}', 'set t:bar max 100', 'set t:bar color red',
                 'set t:bar style notched_10', 'set t:bar value 30', 'set t:bar name "Renamed"'):
        s.command('bossbar ' + text)    # to be seen in other.bmp

    print('- another player')
    steps = f'goto {ax - 2} {ay} {az + 4}', 'wait 2', 'chat hello from the other one', 'wait 2'
    other = threading.Thread(target=lambda: second(s.name, steps))
    other.start()
    check('its EN is there', until(8, lambda: ents('player')))
    check('where it says', until(5, lambda: any(close(p, (ax - 2, ay, az + 4), 1.1) for p in ents('player'))), ents('player'))
    c.do(f'lookat {ax - 1.5} {ay + 1} {az + 4.5}')
    c.do('chat hello from assembly')
    check('our chat arrives', until(3, lambda: 'hello from assembly' in s.log()))
    c.do('wait 10')
    c.do('shot build/t_remote/live/other.bmp')
    other.join()
    check('and it is gone again', until(5, lambda: not ents('player')))

    print('- a chest')
    chest = ax + 2, ay, az + 3
    s.act_chest(*chest, 'minecraft:diamond', '3')
    s.command(f'tp {me} {ax + .5} {ay} {az + 1.5}')
    c.do('wait 10')
    c.do(f'lookat {chest[0] + .5} {chest[1] + .5} {chest[2] + .5}')
    check('using it', c.do('use')[1] == ['did 2'])
    check('its menu opens', until(3, lambda: any('diamond 3' in line for line in c.do('menu')[1])))
    c.do('shot build/t_remote/live/chest.bmp')
    c.do('click 0 0 1')
    check('moved to us', until(2, lambda: ('diamond', 3) in inventory().values()))
    check('on the server too', until(2, lambda: 'diamond' in s.data(f'entity {me}', 'Inventory')))
    c.do('close')
    c.do('wait 5')
    check('closed', c.line('menu')[1:4] == ['0', 'open', '0'])

    tags(s, c, ax, ay, az)

    print('- a fight and a death')
    s.command(f'tp {me} {ax + .5} {ay} {az + .5}')
    s.command(f'summon minecraft:cow {ax + .5} {ay} {az - 1.5} {{NoAI:1b}}')
    check('a cow', until(3, lambda: ents('cow')))
    c.do(f'lookat {ax + .5} {ay + .7} {az - 1.5}')
    c.do('attack')
    check('is hurt on the server', until(3, lambda: s.numbers('entity @e[type=minecraft:cow,sort=nearest,limit=1]', 'Health')[0] < 10))
    s.command(f'kill {me}')
    check('dead', until(3, lambda: c.do('inv')[1][-1].endswith('dead 1')))
    c.do('respawn')
    check('alive again', until(5, lambda: c.do('inv')[1][-1].split()[1] == '20.00' and c.do('inv')[1][-1].endswith('dead 0')))

    print('- far away and back')
    s.command(f'gamemode creative {me}')
    for x in ax + 600, ax:
        s.command(f'tp {me} {x} 120 {az}')
        c.do('wait 10')
        check('chunks settle', c.do('settle', 70)[0])
        left = c.line('holes')
        check('no holes', left[4] == '0', left)
        c.do('stats')


def hangs(s, c, ax, ay, az):
    """Item frames, paintings and a guardian's beam."""
    me = 'AsmRemote'

    def facts(kind):                    # words 0..4, target, EN_FLAGS, item or variant
        return [([int(v) for v in w[3:8]], int(w[8]), int(w[9]), w[10].removeprefix('minecraft:'))
                for w in map(str.split, c.do('data', quiet=True)[1]) if w[1] == 'minecraft:' + kind]

    def one(kind, test, limit=4):
        return until(limit, lambda: any(test(*f) for f in facts(kind)))

    print('- frames and paintings')
    z = az - 5
    s.command(f'fill {ax - 3} {ay} {z} {ax + 4} {ay + 3} {z} minecraft:oak_planks')
    s.command(f'tp {me} {ax + .5} {ay} {az - .5} 180 -5')
    s.command(f'summon minecraft:item_frame {ax - 2} {ay + 1} {z + 1} {{Facing:3b,Item:{{id:"minecraft:diamond_sword",count:1}},ItemRotation:3b,Tags:["h"]}}')
    s.command(f'summon minecraft:glow_item_frame {ax - 1} {ay + 1} {z + 1} {{Facing:3b,Item:{{id:"minecraft:clock",count:1}},Tags:["h"]}}')
    s.command(f'summon minecraft:item_frame {ax} {ay + 1} {z + 1} {{Facing:3b,Invisible:1b,Item:{{id:"minecraft:apple",count:1}},Tags:["h"]}}')
    s.command(f'summon minecraft:painting {ax + 2} {ay + 1} {z + 1} {{facing:0b,variant:"minecraft:wanderer",Tags:["h"]}}')
    s.command(f'summon minecraft:painting {ax + 3} {ay + 1} {z + 1} {{facing:0b,variant:"minecraft:graham",Tags:["h"]}}')
    check('a frame with its item', one('item_frame', lambda w, t, f, n: w == [ax - 2, ay + 1, z + 1, 3, 3] and n == 'diamond_sword'), facts('item_frame'))
    check('an invisible one', one('item_frame', lambda w, t, f, n: w[0] == ax and f & 8192 and n == 'apple'), facts('item_frame'))
    check('a glowing one', one('glow_item_frame', lambda w, t, f, n: w[3] == 3 and n == 'clock'), facts('glow_item_frame'))
    check('two paintings', until(4, lambda: {f[3] for f in facts('painting')} == {'wanderer', 'graham'}), facts('painting'))
    check('  and where', all(f[0][1:4] == [ay + 1, z + 1, 3] for f in facts('painting')), facts('painting'))
    c.do('wait 10')
    c.do('shot build/t_remote/live/hangs.bmp')
    s.command(f'data merge entity @e[type=minecraft:item_frame,tag=h,limit=1,x={ax - 2},y={ay + 1},z={z + 1},sort=nearest] {{ItemRotation:6b}}')
    check('it turns', one('item_frame', lambda w, *_: w[0] == ax - 2 and w[4] == 6), facts('item_frame'))
    s.command('kill @e[tag=h]')
    s.command('kill @e[type=minecraft:item]')
    s.command(f'fill {ax - 3} {ay} {z} {ax + 4} {ay + 3} {z} minecraft:air')

    print('- a guardian')
    s.command(f'effect give {me} minecraft:resistance 60 4 true')
    s.command(f'summon minecraft:guardian {ax + .5} {ay} {az - 7.5} {{Tags:["h"]}}')
    check('it aims at us', one('guardian', lambda w, t, f, n: t == 1 and w[2] & 1, 20), facts('guardian'))
    began = [f[0][1] for f in facts('guardian')]
    c.do('wait 20')
    check('and charges', one('guardian', lambda w, t, f, n: t == 1 and w[1] > began[0], 2), f'{began} {facts("guardian")}')
    c.do('shot build/t_remote/live/beam.bmp')
    s.command(f'gamemode creative {me}')
    check('nobody left to aim at', one('guardian', lambda w, t, f, n: t == 0 and not w[2] & 1, 8), facts('guardian'))
    s.command(f'gamemode survival {me}')
    s.command('kill @e[tag=h]')
    s.command(f'effect clear {me}')
    s.command(f'tp {me} {ax + .5} {ay} {az + .5} 180 0')


def moods(s, c, ax, ay, az):
    """Small, silent, angry: what a server says about its own mobs, with sizes from the server's own hit boxes."""
    me = 'AsmRemote'

    def words(what):                    # EN_FLAGS, silent, height, EN_DATA0; each kind is there once with its name
        ids = {line.split()[2]: line.split()[1] for line in c.do('data', quiet=True)[1]}
        return [(w[2], bool(w[3] & 32768), w[5] / 10000, w[7:]) for w in
                ([int(v) for v in line.split()[1:]] for line in c.do('words', quiet=True)[1])
                if ids.get(str(w[0])) == 'minecraft:' + what]

    def one(what, test, limit=5):
        return until(limit, lambda: any(test(*w) for w in words(what)))

    print('- small, silent, angry')
    s.command(f'gamemode creative {me}')
    s.command(f'tp {me} {ax + .5} {ay} {az + .5} 180 0')
    s.command('kill @e[type=!minecraft:player]')
    for i, (kind, more) in enumerate((('pig', 'Age:-24000,Silent:1b'), ('zombie', 'IsBaby:1b'), ('piglin', 'IsBaby:1b,IsImmuneToZombification:1b'), ('sniffer', 'Age:-24000'),
                                      ('bee', 'anger_end_time:99999999L'), ('wolf', 'anger_end_time:99999999L'), ('armor_stand', 'Small:1b,ShowArms:1b'))):
        s.command(f'summon minecraft:{kind} {ax - 3 + 1.5 * i} {ay} {az - 4.5} {{NoAI:1b,Tags:["m"],{more}}}')
    for kind, height in ('pig', .45), ('zombie', .98), ('piglin', .98), ('sniffer', .875), ('armor_stand', .9875):
        check(f'a small {kind}', one(kind, lambda f, q, h, w: f & 128 and abs(h - height) < 1e-3), words(kind))
    # Silent is not asked for: horizon-server never sends it (nothing for entry 4 in game/network/lan). remote_tags.py does
    check('an angry bee', one('bee', lambda f, q, h, w: w[9] & 4096), words('bee'))
    check('an angry wolf', one('wolf', lambda f, q, h, w: w[9] > 0), words('wolf'))
    c.do('wait 10')
    c.do('shot build/t_remote/live/moods.bmp')
    s.command('data merge entity @e[type=minecraft:pig,tag=m,limit=1] {Age:0,Silent:0b}')
    check('grown and loud', one('pig', lambda f, q, h, w: not f & 128 and not q and abs(h - .9) < 1e-3), words('pig'))
    s.command('kill @e[tag=m]')
    s.command('kill @e[type=minecraft:item]')
    s.command(f'gamemode survival {me}')


def mobs(s, c, ax, ay, az):
    """What a server says about coats, clothes and sizes; the names of its own registries above all."""
    me = 'AsmRemote'
    print('- coats, clothes, sizes')
    s.command('kill @e[type=!minecraft:player]')
    s.command(f'tp {me} {ax + .5} {ay} {az + .5} 180 0')

    def words(what):                    # EN_FLAGS, height, EN_DATA0
        ids = {line.split()[2]: line.split()[1] for line in c.do('data', quiet=True)[1]}
        return [(w[2], w[5] / 10000, w[7:]) for w in ([int(v) for v in line.split()[1:]] for line in c.do('words', quiet=True)[1])
                if ids.get(str(w[0])) == 'minecraft:' + what]

    coat, color = (lambda w: w[0] >> 8 & 255), (lambda w: w[1] & 255)
    rows = [
        [('pig', 'variant:"minecraft:cold"', lambda f, h, w: coat(w) == 2), ('cow', 'variant:"minecraft:warm"', lambda f, h, w: coat(w) == 1),
         ('chicken', 'variant:"minecraft:cold"', lambda f, h, w: coat(w) == 2), ('cat', 'variant:"minecraft:siamese",CollarColor:3b,Owner:[I;1,2,3,4],Sitting:1b', lambda f, h, w: coat(w) == 3 and color(w) == 3 and w[2] & 10 == 10),
         ('wolf', 'variant:"minecraft:ashen",CollarColor:11b,Owner:[I;1,2,3,4]', lambda f, h, w: coat(w) == 4 and color(w) == 11 and w[2] & 2),
         ('frog', 'variant:"minecraft:warm"', lambda f, h, w: w[0] == 1), ('sheep', 'Color:5b', lambda f, h, w: color(w) == 5 and not w[2] & 1)],
        [('villager', 'VillagerData:{type:"minecraft:snow",profession:"minecraft:farmer",level:3}', lambda f, h, w: coat(w) == 4 and w[0] >> 16 & 255 == 5 and color(w) == 3),
         ('piglin', '', lambda f, h, w: w[0] == 1 and not w[2] >> 20 & 1), ('creeper', 'powered:1b', lambda f, h, w: w[2] & 1), ('slime', 'Size:2', lambda f, h, w: w[0] == 3 and abs(h - 1.56) < 1e-3),
         ('shulker', 'Color:5b', lambda f, h, w: w[0] == 5), ('fox', 'Type:"snow",Sitting:1b', lambda f, h, w: w[0] == 1 and w[9] >> 7 & 1), ('horse', 'Variant:515,Tame:1b', lambda f, h, w: w[0] >> 8 == 0x203)],
        [('armor_stand', 'ShowArms:1b,Pose:{RightArm:[-100f,0f,0f],LeftArm:[0f,0f,-90f]}', lambda f, h, w: w[9] >> 13 & 1), ('oak_boat', 'Rotation:[90f,0f]', lambda f, h, w: w[1] == 1),
         ('chest_minecart', '', lambda f, h, w: w[1] == 1), ('llama', 'Variant:2,ChestedHorse:1b,Tame:1b', lambda f, h, w: w[0] == 2 and w[9] >> 10 & 1), ('end_crystal', 'ShowBottom:0b', lambda f, h, w: not w[9] >> 13 & 1),
         ('axolotl', 'Variant:4', lambda f, h, w: w[0] == 4), ('mooshroom', 'Type:"brown"', lambda f, h, w: w[0] == 1)]]
    for n, row in enumerate(rows):
        for i, (kind, more, _) in enumerate(row):
            s.command(f'summon minecraft:{kind} {ax - 3 + 1.5 * i} {ay} {az - 5} {{NoAI:1b,Invulnerable:1b,Tags:["k"]{"," + more if more else ""}}}')
        for kind, more, test in row:
            check(f'{kind} {more[:40]}', until(5, lambda: any(test(*w) for w in words(kind))), words(kind))
        c.do('wait 10')
        c.do(f'shot build/t_remote/live/kinds{n}.bmp')
        s.command('kill @e[tag=k]')
        until(3, lambda: not words(row[0][0]))
    s.command(f'fill {ax - 1} {ay} {az - 5} {ax + 1} {ay} {az - 5} minecraft:water')
    s.command(f'summon minecraft:axolotl {ax + .5} {ay} {az - 4.5} {{NoAI:1b,Tags:["k"]}}')
    check('an axolotl in water', until(5, lambda: any(f >> 4 & 1 for f, h, w in words('axolotl'))), words('axolotl'))
    s.command(f'fill {ax - 6} {ay} {az - 8} {ax + 6} {ay} {az - 2} minecraft:air replace minecraft:water')
    s.command('kill @e[tag=k]')
    s.command(f'gamemode survival {me}')


def modes(s, c, ax, ay, az):
    """Game modes both ways, a spectator's camera, clicks and menu, adventure's item rules."""
    me = 'AsmRemote'

    def gm():                           # mode, before, flies, may, watches, camera
        w = c.do('gm', quiet=True)[1][0].split()
        return tuple(int(w[i]) for i in (1, 2, 4, 6, 8, 10))

    def server_mode():
        return s.player(me)['game_mode']

    def block(x, y, z):
        return c.line(f'block {x} {y} {z}')[1].removeprefix('minecraft:')

    def id_of(kind):
        return next((int(w[2]) for w in map(str.split, c.do('data', quiet=True)[1]) if w[1] == 'minecraft:' + kind), 0)

    print('- game modes')
    s.command('kill @e[type=!minecraft:player]')
    s.command(f'tp {me} {ax + .5} {ay} {az + .5} 180 0')
    s.command(f'gamemode survival {me}')
    until(3, lambda: gm()[0] == 0)
    before = 0
    for number, name in (1, 'creative'), (2, 'adventure'), (3, 'spectator'), (0, 'survival'):
        s.command(f'gamemode {name} {me}')
        check(f'the server says {name}', until(3, lambda: gm()[:3] == (number, before, number == 3)) and server_mode() == number, gm())
        before = number
    check('no operator', gm()[3] == 0, gm())
    c.do('ask 1')
    c.do('wait 10')
    check('and refused', gm()[0] == 0 == server_mode(), gm())
    s.command(f'op {me}')
    check('an operator', until(3, lambda: gm()[3] == 1), gm())
    for number in 1, 2, 0, 3:
        c.do(f'ask {number}')
        check(f'asked for {number}', until(3, lambda: gm()[0] == number == server_mode()), gm())

    print('- an End gateway')
    gate = ax + 4, ay, az + 4
    s.command('setblock %d %d %d minecraft:end_gateway' % gate)
    where = '%d %d %d' % gate
    check('is there', until(3, lambda: block(*gate) == 'end_gateway' and c.line(f'gate {where}')[1] == '1'), c.line(f'gate {where}'))
    at = (gate[0] & 0x3ffffff) << 38 | (gate[2] & 0x3ffffff) << 12 | gate[1] & 0xfff
    kind = int(c.line('blockid minecraft:end_gateway')[1])
    until(5, lambda: c.line(f'gate {where}')[2] == '0')
    event = lambda a: 'packet 8 ' + (at.to_bytes(8, 'big') + bytes([a, 0, kind & 127 | 128, kind >> 7])).hex()
    c.do(event(2))
    check('another event is not for it', c.line(f'gate {where}')[2] == '0')
    c.do(event(1))
    check('something went through: its beam', c.line(f'gate {where}')[2] == '40', c.line(f'gate {where}'))
    s.command('setblock %d %d %d minecraft:air' % gate)

    print('- a spectator')
    c.do('wait 5')
    c.do('look 0 0')
    c.do(f'input {1 | 16}')             # forward and up
    c.do('wait 20')
    c.do('input 0')
    c.do('wait 80')                     # it glides on for a while
    here, there = c.pos(), s.player(me)['position']
    check('flies, and the server agrees', here[1] > ay + 1 and here[2] > az + 2 and close(here, there, 0.05), f'{here} {there}')
    s.command(f'tp {me} {ax + .5} {ay} {az + .5} 180 0')
    s.command(f'summon minecraft:cow {ax + .5} {ay} {az - 2.5} {{NoAI:1b,Tags:["g"],Rotation:[90f,20f]}}')
    s.command(f'summon minecraft:creeper {ax - 3.5} {ay} {az - 2.5} {{NoAI:1b,Tags:["g"]}}')
    until(4, lambda: id_of('cow') and id_of('creeper'))
    c.do('wait 5')
    c.do(f'lookat {ax + .5} {ay + .7} {az - 2.5}')
    c.do('spectate')
    cow = id_of('cow')
    check('a click: through the eyes of a cow', until(3, lambda: gm()[4:] == (cow, cow)), f'{gm()} {cow}')
    c.do('wait 5')
    check('where it is', close(c.pos(), (ax + .5, ay, az - 2.5), 0.05), c.pos())
    c.do('shot build/t_remote/live/eyes_cow.bmp')
    s.command(f'tp @e[type=minecraft:cow,tag=g] {ax + 3.5} {ay} {az - 2.5} 0 0')
    check('it moves, we with it', until(4, lambda: close(c.pos(), (ax + 3.5, ay, az - 2.5), 0.05)), c.pos())
    check('so does the server', until(3, lambda: close(s.player(me)['position'], (ax + 3.5, ay, az - 2.5), 0.05)), s.player(me)['position'])
    c.do('input 32')
    check('sneaking ends it', until(3, lambda: gm()[4:] == (0, 0)), gm())
    c.do('input 0')
    c.do('wait 10')
    here, there = c.pos(), s.player(me)['position']
    check('both at the same place after it', close(here, there, 0.05), f'{here} {there}')
    s.command(f'spectate @e[type=minecraft:creeper,tag=g,limit=1] {me}')
    creeper = id_of('creeper')
    check('/spectate', until(3, lambda: gm()[4:] == (creeper, creeper)), f'{gm()} {creeper}')
    c.do('wait 5')
    c.do('shot build/t_remote/live/eyes_creeper.bmp')
    s.command('kill @e[tag=g]')
    check('it dies: our own eyes again', until(5, lambda: gm()[4:] == (0, 0)), gm())
    chest = ax + 2, ay, az + 2
    s.act_chest(*chest, 'minecraft:diamond', '3')
    s.command(f'tp {me} {ax + .5} {ay} {az + .5} 0 0')
    c.do('wait 10')
    c.do(f'lookat {chest[0] + .5} {chest[1] + .5} {chest[2] + .5}')
    c.do('use')
    check('looks into a chest', until(3, lambda: any('diamond 3' in line for line in c.do('menu')[1])))
    c.do('close')
    s.command('setblock %d %d %d minecraft:air' % chest)
    steps = f'goto {ax - 4} {ay} {az + 4}', 'wait 4'
    other = threading.Thread(target=lambda: second(s.name, steps))
    other.start()
    until(8, lambda: any(close([float(v) for v in w[3:6]], (ax - 4, ay, az + 4), 1.1) for w in map(str.split, c.do('ents', quiet=True)[1]) if w[1] == 'minecraft:player'))
    c.do('goto Other')
    check('the menu takes us to another player', until(3, lambda: close(c.pos(), (ax - 4, ay, az + 4), 1.1)), c.pos())
    here, there = c.pos(), s.player(me)['position']
    check('the server too', close(here, there, 0.05), f'{here} {there}')
    other.join()

    print('- adventure')
    c.do('ask 2')
    until(3, lambda: gm()[0] == 2)
    s.command(f'tp {me} {ax + .5} {ay} {az + .5} 0 0')
    s.command(f'clear {me}')
    s.command(f'give {me} minecraft:stone[can_place_on={{blocks:"minecraft:dirt"}},can_break=[{{blocks:"#minecraft:logs"}},{{blocks:"minecraft:oak_leaves"}}]] 5')
    dirt, log = (ax + 2, ay, az), (ax - 2, ay, az)
    s.command('setblock %d %d %d minecraft:dirt' % dirt)
    s.command('setblock %d %d %d minecraft:oak_log' % log)
    c.do('select 0')
    check('all three are here', until(3, lambda: block(*dirt) == 'dirt' and block(*log) == 'oak_log' and 'stone' in ' '.join(c.do('inv', quiet=True)[1])))
    c.do('wait 5')
    c.do(f'lookat {dirt[0] + .5} {ay + .5} {az + .5}')
    c.do('hit')
    c.do('mine 25')
    check('dirt may not be broken', block(*dirt) == 'dirt' and s.is_block(dirt, 'minecraft:dirt'))
    side = dirt[0] - 1, ay, az
    check('but built on', c.do('use')[1] == ['did 1'] and block(*side) == 'stone')
    check('the server agrees', until(2, lambda: s.is_block(side, 'minecraft:stone')))
    s.command('setblock %d %d %d minecraft:air' % side)
    until(3, lambda: block(*side) == 'air')
    c.do(f'lookat {log[0] + .5} {ay + .5} {az + .5}')
    check('nothing on a log', c.do('use')[1] == ['did 0'] and block(log[0] + 1, ay, az) == 'air')
    c.do('hit')
    c.do('mine 80')
    check('which may be broken', until(3, lambda: block(*log) == 'air' and s.is_block(log, 'minecraft:air')))
    s.command('setblock %d %d %d minecraft:air' % dirt)
    s.command('kill @e[type=minecraft:item]')
    s.command(f'clear {me}')

    print('- one hand a click')
    s.command(f'gamemode survival {me}')
    s.command(f'clear {me}')
    s.command(f'give {me} minecraft:egg 5')
    s.command(f'item replace entity {me} weapon.offhand with minecraft:snowball 5')
    slots = lambda: sorted(' '.join(line.split()[2:4]) for line in c.do('inv', quiet=True)[1] if line.startswith('slot'))
    until(3, lambda: slots() == ['minecraft:egg 5', 'minecraft:snowball 5'])
    c.do('look 0 -60')
    c.do('use')
    check('an egg flies, no snowball', until(3, lambda: slots() == ['minecraft:egg 4', 'minecraft:snowball 5']), slots())
    c.do('wait 10')
    check('nor later', slots() == ['minecraft:egg 4', 'minecraft:snowball 5'], slots())
    s.command(f'clear {me}')

    print('- gliding')
    def body():                         # glides, play.s knows, height, speed and its y in 1/1000
        return [int(v) for v in c.do('body', quiet=True)[1][0].split()[1:]]

    def server_glides():
        return s.data(f'entity {me}', 'FallFlying').strip() == '1b'

    s.command(f'gamemode survival {me}')
    until(3, lambda: gm()[0] == 0)
    s.command(f'effect give {me} minecraft:resistance 60 4 true')
    s.command(f'item replace entity {me} armor.chest with minecraft:elytra')
    s.command(f'give {me} minecraft:firework_rocket 3')
    s.command(f'tp {me} {ax + .5} {ay + 40} {az - 10.5} 0 0')
    c.do('wait 8')
    check('falls, does not glide', body()[0] == 0 and not server_glides(), body())
    c.do('input 16')
    c.do('wait 2')
    c.do('input 0')
    c.do('wait 5')
    check('a jump: glides', body()[:3] == [1, 1, 600] and server_glides(), body())
    z = c.pos()[2]
    c.do('wait 30')
    here = c.pos()
    check('forward', here[2] > z + 5 and body()[0] == 1, f'{z} {here}')
    off, ahead = off_track(s, c, me)
    check('the server has us on the way we went', off < 0.05, f'{off:.4f} off, {ahead:.2f} blocks ahead of it')
    slow = body()
    c.do('use')
    c.do('wait 10')
    check('a rocket pulls', body()[3] > slow[3] + 500 and body()[3] > 1200, f'{slow} {body()}')
    off, ahead = off_track(s, c, me)
    check('and the server still has us on it', body()[0] == 1 and off < 0.05, f'{off:.4f} off, {ahead:.2f} blocks ahead of it')
    s.command('kill @e[type=minecraft:firework_rocket]')
    s.command(f'tp {me} {ax + .5} {ay + 1} {az - 10.5} 0 30')
    check('on the ground it ends', until(5, lambda: body()[0] == 0 and not server_glides()), body())
    c.do('wait 5')
    check('stands again', body()[:3] == [0, 0, 1800], body())
    s.command(f'effect clear {me}')
    s.command(f'clear {me}')
    s.command(f'deop {me}')
    check('no operator any more', until(3, lambda: gm()[3] == 0), gm())
    s.command(f'gamemode survival {me}')
    s.command(f'tp {me} {ax + .5} {ay} {az + .5} 180 0')


def tags(s, c, ax, ay, az):
    """Names over heads, teams, scores, poses, a lid that somebody else opens."""
    me = 'AsmRemote'

    def names(kind):                    # name, flags, height, swim amount, EN_FLAGS, line below
        out = []
        for line in c.do('names', quiet=True)[1]:
            head, name, below = line.split('|')
            _, what, flags, height, swim, bits = head.split()
            if what == 'minecraft:' + kind:
                out.append((name, int(flags), float(height), float(swim), int(bits), below))
        return out

    def one(kind, test, limit=4):
        return until(limit, lambda: any(test(*n) for n in names(kind)))

    print('- names')
    s.command(f'tp {me} {ax + .5} {ay} {az + .5} 180 0')
    for text in ('team add red', 'team modify red color red', 'team modify red prefix {"text":"[R] ","color":"gold"}',
                 'team modify red suffix " !"', 'scoreboard objectives add pts dummy "Points"',
                 'scoreboard objectives setdisplay below_name pts',
                 f'summon minecraft:cow {ax - 2.5} {ay} {az - 3.5} {{NoAI:1b,Tags:["t"],CustomName:{{text:"Bessie",bold:true}},CustomNameVisible:1b}}',
                 f'summon minecraft:pig {ax + 3.5} {ay} {az - 3.5} {{NoAI:1b,Tags:["t"],CustomName:"Plain"}}',
                 f'summon minecraft:sheep {ax + 5.5} {ay} {az - 3.5} {{NoAI:1b,Tags:["t"]}}'):
        s.command(text)
    check('a name with a style, always visible', one('cow', lambda n, f, *_: n == '\u00a7lBessie\u00a7r' and f == 2), names('cow'))
    check('a plain one, only when looked at', one('pig', lambda n, f, *_: n == 'Plain' and f == 0), names('pig'))
    check('none', one('sheep', lambda n, f, *_: n == '-'), names('sheep'))
    s.command('team join red @e[type=minecraft:cow,tag=t]')
    red = '\u00a7c\u00a76[R] \u00a7r\u00a7c\u00a7c%s\u00a7c !'
    check('its team: prefix, suffix, color', one('cow', lambda n, f, *_: drawn(n) == drawn(red % '\u00a7lBessie\u00a7r\u00a7c') and f == 10), names('cow'))
    s.command('scoreboard players set @e[type=minecraft:cow,tag=t] pts 7')
    check('a score below', one('cow', lambda *n: n[5] == '7 Points'), names('cow'))
    s.command('scoreboard objectives modify pts numberformat fixed "many"')
    check('its number format', one('cow', lambda *n: n[5] == 'many Points'), names('cow'))
    s.command('scoreboard objectives modify pts numberformat styled {"color":"green"}')
    check('and a styled one', one('cow', lambda *n: n[5] == '\u00a7a7\u00a7r Points'), names('cow'))
    c.do('wait 5')
    c.do('shot build/t_remote/live/names.bmp')
    c.do('tagquads')
    # where does the plate behind names go: a chest in the world, or what is behind the name?
    s.command(f'summon minecraft:cow {ax - 1.5} {ay} {az + 4.5} {{NoAI:1b,Tags:["s"],CustomName:"South",CustomNameVisible:1b}}')
    for name, yaw, chest in ('chest_north', 180, True), ('chest_south', 0, True), ('bare_north', 180, False), ('bare_south', 0, False):
        if not chest:
            s.command(f'setblock {ax + 2} {ay} {az + 3} minecraft:air')
        c.do(f'look {yaw} 0')
        c.do('wait 20')
        c.do(f'shot build/t_remote/live/plate_{name}.bmp')
        c.do('tagquads')
    s.command('kill @e[tag=s]')
    c.do('look 180 0')
    until(3, lambda: len(names('cow')) == 1)
    s.command('ride @e[type=minecraft:pig,tag=t,limit=1] mount @e[type=minecraft:cow,tag=t,limit=1]')
    check('ridden', one('cow', lambda n, f, *_: f & 4), names('cow'))
    s.command('ride @e[type=minecraft:pig,tag=t,limit=1] dismount')
    check('and no more', one('cow', lambda n, f, *_: not f & 4), names('cow'))
    s.command('team modify red nametagVisibility never')
    check('a team without names', one('cow', lambda n, *_: n == '-'), names('cow'))
    s.command('team modify red nametagVisibility hideForOtherTeams')
    check('shown to someone without a team', one('cow', lambda n, *_: n != '-'), names('cow'))
    s.command('team add blue')
    s.command(f'team join blue {me}')
    check('hidden from another team', one('cow', lambda n, *_: n == '-'), names('cow'))
    s.command(f'team join red {me}')
    check('not from its own', one('cow', lambda n, *_: n != '-'), names('cow'))
    s.command('team modify red nametagVisibility hideForOwnTeam')
    check('hidden from its own', one('cow', lambda n, *_: n == '-'), names('cow'))
    s.command('team remove red')
    s.command('team remove blue')
    check('the team is gone', one('cow', lambda n, f, *_: n == '\u00a7lBessie\u00a7r' and f == 2), names('cow'))
    s.command('scoreboard objectives remove pts')
    check('the score too', one('cow', lambda *n: n[5] == '-'), names('cow'))
    s.command('data remove entity @e[type=minecraft:cow,tag=t,limit=1] CustomName')
    check('the name too', one('cow', lambda n, *_: n == '-'), names('cow'))
    s.command('kill @e[tag=t]')

    print('- poses')
    s.command(f'summon minecraft:mannequin {ax - 1.5} {ay} {az - 3.5} {{Tags:["t"],immovable:1b}}')
    check('standing', one('mannequin', lambda n, f, h, *_: h == 1.8), names('mannequin'))
    for pose, height, sneaks in ('crouching', 1.5, True), ('swimming', 0.6, False), ('sleeping', 0.2, False), ('fall_flying', 0.6, False), ('standing', 1.8, False):
        s.command(f'data merge entity @e[type=minecraft:mannequin,tag=t,limit=1] {{pose:"{pose}"}}')
        check(pose, one('mannequin', lambda n, f, h, swim, bits, _: h == height and bool(bits & 2048) == sneaks), names('mannequin'))
        if pose in ('swimming', 'fall_flying'):     # the pose without the flag of a glider lies as well
            check('  lies down', one('mannequin', lambda n, f, h, swim, *_: swim == 1), names('mannequin'))
        if pose in ('swimming', 'crouching'):
            c.do(f'shot build/t_remote/live/{pose}.bmp')
    check('up again', one('mannequin', lambda n, f, h, swim, *_: swim == 0), names('mannequin'))
    s.command('kill @e[tag=t]')

    hangs(s, c, ax, ay, az)
    moods(s, c, ax, ay, az)
    mobs(s, c, ax, ay, az)
    modes(s, c, ax, ay, az)

    print('- another player sneaks and opens a chest')
    chest = ax - 1, ay, az - 3
    s.act_chest(*chest)
    c.do(f'lookat {chest[0] + .5} {chest[1] + .5} {chest[2] + .5}')
    c.do('wait 10')
    c.do('shot build/t_remote/live/lid0.bmp')
    steps = f'goto {ax + 2} {ay} {az - 3}', 'sneak 3', f'open {chest[0]} {chest[1]} {chest[2]} 5'
    other = threading.Thread(target=lambda: second(s.name, steps))
    other.start()
    check('sneaking', one('player', lambda n, f, h, swim, bits, _: h == 1.5 and bits & 2048, 12), names('player'))
    check('a player\'s name', all(n[1] == 1 and n[0] != '-' for n in names('player')), names('player'))
    check('standing up', one('player', lambda n, f, h, swim, bits, _: h == 1.8 and not bits & 2048, 6), names('player'))
    shut = (LIVE / 'lid0.bmp').read_bytes()
    time.sleep(2)                       # the lid takes half a second
    c.do('wait 15')
    c.do('shot build/t_remote/live/lid1.bmp')
    seen = (LIVE / 'lid1.bmp').read_bytes()
    check('the picture changed', sum(a != b for a, b in zip(shut, seen)) > 500)
    other.join()
    s.command('setblock %d %d %d minecraft:air' % chest)


if __name__ == '__main__':
    main()
