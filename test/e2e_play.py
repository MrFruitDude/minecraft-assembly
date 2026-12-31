"""Plays the test build like a person: sends script commands (see "scripts" in src/main.s) through a pipe
and reads the answers, so a test can aim, walk and wait for what really happens. Standard library only."""
import bisect, json, math, os, pty, re, select, shutil, struct, subprocess, sys, time, zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LEFT, RIGHT = 1, 2
FWD, BACK, STRAFE_L, STRAFE_R, JUMP, SNEAK, SPRINT = 1, 2, 4, 8, 16, 32, 64
ESC, KEY_E, KEY_Q, ENTER, TAB, BACKSPACE = 53, 14, 12, 36, 48, 51     # virtual key codes
DIGITS = (18, 19, 20, 21, 23, 22, 26, 28, 25)                   # 1 to 9
SHIFT, CTRL = 1, 2                                              # MOD_* of ui.inc


class Blocks:
    """Names of the state ids, from the data the pack is made of"""
    def __init__(self):
        core = json.load(open(os.path.join(ROOT, 'build/pack/export/core.json')))
        self.blocks = core['blocks']
        self.first = [b['first'] for b in self.blocks]
        self.named = {b['name'][10:]: b for b in self.blocks}
    def name(self, state):
        return self.blocks[bisect.bisect_right(self.first, state) - 1]['name'][10:]
    def props(self, state):
        b = self.blocks[bisect.bisect_right(self.first, state) - 1]
        n, r = state - b['first'], {}
        for p in reversed(b['props'] or []):
            n, v = divmod(n, len(p['values']))
            r[p['name']] = p['values'][v]
        return r


class Dead(Exception):
    pass


class Game:
    def __init__(self, out, world, *args, size=(960, 540), name=None, binary=None):
        self.out, self.size = out, size
        os.makedirs(out, exist_ok=True)
        name = name or os.path.basename(world)
        fifo = os.path.join(out, name + '.pipe')
        if os.path.exists(fifo):
            os.unlink(fifo)
        os.mkfifo(fifo)
        env = dict(os.environ, MCASM_HOME=os.path.join(out, 'home'))
        self.log = open(os.path.join(out, name + '.log'), 'w')     # every command and answer, to replay by hand
        self.err = open(os.path.join(out, name + '.err'), 'w')
        master, slave = pty.openpty()                               # a terminal: the game flushes every line
        self.p = subprocess.Popen(
            [binary or os.environ.get('E2E_BIN') or os.path.join(ROOT, 'build/minecraft-asm-harness'), '--offscreen', '%dx%d' % size,
             '--script', fifo, '--world', world, *args],
            stdout=slave, stderr=self.err, stdin=subprocess.DEVNULL, env=env, cwd=ROOT)
        os.close(slave)
        self.fd, self.buf, self.ticks = master, b'', 0
        t = time.time()
        while True:                                                 # the game opens it when it is up
            try:
                self.w = os.open(fifo, os.O_WRONLY | os.O_NONBLOCK)
                break
            except OSError:
                if self.p.poll() is not None or time.time() - t > 60:
                    raise Dead('the game did not start, exit %s' % self.p.poll())
                time.sleep(0.02)
        os.set_blocking(self.w, True)

    def send(self, line):
        self.log.write('> ' + line + '\n'); self.log.flush()
        try:
            os.write(self.w, (line + '\n').encode())
        except BrokenPipeError:
            raise Dead('the game ended before "%s", exit %s' % (line, self.p.wait()))

    def readline(self, limit=150, log=True):
        t = time.time()
        while b'\n' not in self.buf:
            r, _, _ = select.select([self.fd], [], [], 0.5)
            if r:
                try:
                    d = os.read(self.fd, 65536)
                except OSError:
                    d = b''
                if not d:
                    raise Dead('the game ended, exit %s' % self.p.wait())
                self.buf += d
            elif time.time() - t > limit:
                self.p.kill()
                raise Dead('no answer in %d s' % limit)
        line, self.buf = self.buf.split(b'\n', 1)
        line = line.decode(errors='replace').rstrip('\r')
        if log:
            self.log.write('< ' + line + '\n')
        return line

    def ask(self, line, word=None):
        """The answer whose first word is the command's"""
        word = word or line.split()[0]
        self.send(line)
        while True:
            a = self.readline()
            if a.split(' ')[0] == word:
                return a

    def num(self, line):
        return int(self.ask(line).split()[1])

    # ---- the clock and the hands
    def ready(self): return float(self.ask('ready').split()[1])
    def wait(self, n=1):
        self.send('wait %d' % n); self.ticks += n
        self.num('screen')
    def look(self, yaw, pitch): self.send('look %.6f %.6f' % (yaw, pitch))
    def buttons(self, m): self.send('buttons %d' % m)
    def input(self, m): self.send('input %d' % m)
    def tap(self, code, mods=0):
        """A key goes down, first for the open screen, then for the world"""
        self.send('tap %d %d' % (code, mods)); self.wait(1)
    def click(self, button=LEFT):
        self.buttons(button); self.wait(1); self.buttons(0); self.wait(1)

    # ---- what a player sees
    def pos(self): return [float(v) for v in self.ask('pos').split()[1:4]]
    def flags(self): return int(self.ask('pos').split()[5], 16)
    def hit(self):
        a = self.ask('hit').split()
        return dict(hit=int(a[1]), id=int(a[3]), at=tuple(int(v) for v in a[5:8]), face=int(a[9]))
    def state(self, x, y, z): return self.num('state %d %d %d' % (x, y, z))
    def states(self, cells):
        """Many states at once"""
        cells, r = list(cells), []
        for i in range(0, len(cells), 100):
            part = cells[i:i + 100]
            os.write(self.w, ''.join('state %d %d %d\n' % c for c in part).encode())
            while len(r) < i + len(part):
                a = self.readline(log=False).split()
                if a[0] == 'state':
                    r.append(int(a[1]))
        return r
    def screen(self): return self.num('screen')
    def vit(self):
        a = self.ask('vit').split()
        return dict(health=float(a[2]), food=int(a[4]), sat=float(a[6]), level=int(a[8]), xp=float(a[10]), dead=int(a[12]))
    @staticmethod
    def stacks(words):
        d = {}
        for w in words:
            m = re.fullmatch(r'(\d+):(\w+)\*(-?\d+)/(-?\d+)', w)
            d[int(m[1])] = (m[2], int(m[3]), int(m[4]))
        return d
    def inv(self): return self.stacks(self.ask('inv').split()[1:])
    def menu(self):
        head, tail = self.ask('menu').split(':', 1)
        a = head.split()
        return dict(open=int(a[2]), kind=int(a[4]), carried=(int(a[6]), int(a[7][1:])), data=[int(v) for v in a[9:13]],
                    slots=self.stacks(tail.split()))
    def ents(self, kind=None):
        self.send('ents')
        r = []
        while True:
            a = self.readline().split()
            if a[0] == 'ents':
                return r
            if a[0] == 'ent' and (kind is None or a[2] == 'minecraft:' + kind):
                r.append(dict(id=int(a[1]), type=a[2][10:], pos=[float(v) for v in a[3:6]], health=float(a[7]), rest=a[8:]))
    def count(self, item): return sum(n for i, n, _ in self.inv().values() if i == item)

    # ---- pictures
    def shot(self, name):
        bmp = os.path.join(self.out, name + '.bmp')
        self.send('shot ' + bmp)
        self.screen()
        w, h, px = read_bmp(bmp)
        write_png(os.path.join(self.out, name + '.png'), w, h, px)
        os.unlink(bmp)
        return w, h, px

    # ---- screens: slots by the place vanilla draws them at, in GUI pixels from the window's corner
    def gui_scale(self): return max(1, min(self.size[0] // 320, self.size[1] // 240))
    def slot_at(self, kind, slot):
        """x, y of a slot's middle and the window's size. kind: inventory table furnace chest"""
        def rows(first, x, y, cols):
            n = slot - first
            return x + n % cols * 18, y + n // cols * 18
        def own(first, y):                                          # the player's part: three rows and the hotbar
            return rows(first, 8, y, 9) if slot < first + 27 else rows(first + 27, 8, y + 58, 9)
        h = 168 if kind == 'chest' else 166
        if kind == 'inventory':
            at = ((154, 28) if slot == 0 else rows(1, 98, 18, 2) if slot < 5 else rows(5, 8, 8, 1) if slot < 9
                  else own(9, 84) if slot < 45 else (77, 62))
        elif kind == 'table':
            at = (124, 35) if slot == 0 else rows(1, 30, 17, 3) if slot < 10 else own(10, 84)
        elif kind == 'furnace':
            at = ((56, 17), (56, 53), (116, 35))[slot] if slot < 3 else own(3, 84)
        else:
            at = rows(0, 8, 18, 9) if slot < 27 else own(27, 85)
        s = self.gui_scale()
        w, hh = -(-self.size[0] // s), -(-self.size[1] // s)
        return ((w - 176) // 2 + at[0] + 8) * s, ((hh - h) // 2 + at[1] + 8) * s
    def point(self, kind, slot):
        x, y = self.slot_at(kind, slot)
        self.send('mouse %d %d' % (x, y)); self.wait(1)
    def press(self, kind, slot, button=0, mods=0):
        self.point(kind, slot)
        self.send('press %d %d' % (button, mods)); self.wait(1)

    # ---- moving about
    def aim(self, x, y, z):
        """Looks at a point, from the eyes 1.62 above the feet"""
        p = self.pos()
        dx, dy, dz = x - p[0], y - p[1] - 1.62, z - p[2]
        self.look(math.degrees(math.atan2(-dx, dz)), -math.degrees(math.atan2(dy, math.hypot(dx, dz))))
    def walk_to(self, x, z, near=0.3, limit=200, sprint=False, jump=True):
        """Forward with the head turned to the place, jumping when it gets stuck"""
        last, hop = None, 0
        for _ in range(limit):
            p = self.pos()
            if math.hypot(x - p[0], z - p[2]) < near:
                self.input(0); return True
            self.look(math.degrees(math.atan2(-(x - p[0]), z - p[2])), 0)
            stuck = last and math.hypot(p[0] - last[0], p[2] - last[2]) < 0.02
            hop = 3 if stuck and jump else max(0, hop - 1)
            self.input(FWD | (SPRINT if sprint else 0) | (JUMP if hop else 0))
            last = p
            self.wait(1)
        self.input(0)
        return False
    def quit(self):
        """The end of the script: the game saves and ends"""
        os.close(self.w)
        try:
            while True:
                self.readline()
        except Dead:
            pass
        code = self.p.wait()
        self.log.write('exit %d\n' % code); self.log.close()
        return code
    def kill(self):
        if self.p.poll() is None:
            self.p.kill(); self.p.wait()


def read_bmp(path):
    d = open(path, 'rb').read()
    at, = struct.unpack_from('<I', d, 10)
    w, h = struct.unpack_from('<ii', d, 18)
    rows = [d[at + y * w * 4:at + y * w * 4 + w * 4] for y in range(abs(h))]
    if h > 0:
        rows.reverse()
    px = bytearray(b''.join(rows))
    px[0::4], px[2::4] = px[2::4], px[0::4]                         # BGRA to RGBA
    px[3::4] = b'\xff' * (len(px) // 4)
    return w, abs(h), bytes(px)


def write_png(path, w, h, px):
    raw = b''.join(b'\0' + px[y * w * 4:(y + 1) * w * 4] for y in range(h))
    def part(k, b): return struct.pack('>I', len(b)) + k + b + struct.pack('>I', zlib.crc32(k + b))
    open(path, 'wb').write(b'\x89PNG\r\n\x1a\n' + part(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 6, 0, 0, 0))
                           + part(b'IDAT', zlib.compress(raw, 1)) + part(b'IEND', b''))
