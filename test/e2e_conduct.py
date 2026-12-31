"""A server's Code of Conduct in the game itself, against a small server of its own that stops there: the text scrolls, Escape does nothing,
Acknowledge tells the server, only the ticked box is remembered in servers.dat, another text is shown again, and Disconnect leaves.
src/conduct.s, src/lists.s, src/net.s, src/remote.s.   E2E_BIN=... python3 -B test/e2e_conduct.py [FOLDER]    127.0.0.1 only"""
import os, pathlib, re, shutil, socket, sys, threading, time

ROOT = pathlib.Path(__file__).resolve().parent.parent
while not (ROOT / 'Makefile').exists() or not (ROOT / 'tools').exists(): ROOT = ROOT.parent
sys.path[:0] = [str(ROOT / 'test')]
import nbtfile
from e2e_play import Game, ESC, ENTER

OUT = pathlib.Path(sys.argv[1]).resolve() if sys.argv[1:] else ROOT / 'build/e2e_conduct'
TITLE, DIRECT, LOST, LOADING, DIALOG = 1, 6, 8, 24, int(os.environ.get('SC_DIALOG') or re.search(r'SC_DIALOG, (\d+)', (ROOT / 'src/inc/ui.inc').read_text())[1])
RULES = 'Be kind. Gr\u00fc\u00dfe \U0001f600\n' + '\n'.join(f'Rule {i}: do not take what is not yours, and leave the place as you have found it.' for i in range(1, 40))
OTHER = 'One new rule.'
bad = []


def check(what, ok, more=''):
    print(('ok   ' if ok else 'FAIL ') + what + ('' if ok else f'   seen: {more}'), flush=True)
    if not ok: bad.append(what)
def java(s):
    h = 0; b = s.encode('utf-16-be')
    for i in range(0, len(b), 2): h = (h * 31 + (b[i] << 8 | b[i + 1])) & 0xffffffff
    return h - (h >> 31 << 32)
def varint(n):
    r = b''
    while n > 127: r += bytes([n & 127 | 128]); n >>= 7
    return r + bytes([n])


class Rules(threading.Thread):
    """Sends its rules to everyone who comes and counts who agrees"""
    def __init__(self):
        super().__init__(daemon=True)
        self.s = socket.create_server(('127.0.0.1', 0)); self.port = self.s.getsockname()[1]; self.text, self.yes, self.why, self.c = RULES, 0, '', None; self.start()
    def packet(self):
        n = i = 0
        while True:
            b = self.c.recv(1); assert b, 'closed'
            n |= (b[0] & 127) << i; i += 7
            if b[0] < 128: break
        d = b''
        while len(d) < n:
            b = self.c.recv(n - len(d)); assert b, 'closed'; d += b
        return d[0], d[1:]
    def put(self, i, body): body = varint(i) + body; self.c.sendall(varint(len(body)) + body)
    def run(self):
        while True:
            try:
                self.c = self.s.accept()[0]; self.c.settimeout(120)
                self.packet(); self.packet()
                self.put(2, bytes(16) + b'\x06Player\0' + bytes(17))
                i, d = self.packet(); assert i == 3, i
                t = self.text.encode(); self.put(20, varint(len(t)) + t)
                while True:
                    i, d = self.packet()
                    if i == 9: self.yes += 1
            except Exception as e: self.why = repr(e)
    def hang_up(self): self.c.shutdown(socket.SHUT_RDWR)


def main():
    shutil.rmtree(OUT, ignore_errors=True); (OUT / 'home/saves').mkdir(parents=True)
    g = Game(str(OUT), str(OUT / 'home/saves/Own'), '--seed', '7', '--radius', '3', size=(854, 480), name='conduct')
    def click(x, y): g.send(f'mouse {x * 2} {y * 2}'); g.wait(2); g.send('mdown 0 0'); g.wait(1); g.send('mup 0 0'); g.wait(2)
    def until(ok, limit=20):
        t = time.time()
        while time.time() - t < limit:
            if ok(): return True
            g.wait(1); time.sleep(.02)
        return False
    def join():
        if g.screen() == LOST: g.tap(ESC); g.wait(2)
        if g.screen() == TITLE: click(213, 142)
        click((427 - 308) // 2 + 154, 240 - 42); check('  the address', g.screen() == DIRECT, g.screen())
        g.send('tap 0 2'); g.wait(1); g.send(f'type 127.0.0.1:{r.port}'); g.wait(1); g.tap(ENTER)
        if g.screen() == DIRECT: click(213, 178)
    def shown(): return until(lambda: g.screen() == DIALOG, 15)
    def kept():
        f = OUT / 'home/servers.dat'
        if not f.exists(): return None
        return [{k: v[1] for k, v in row[1].items()} for row in nbtfile.read(f.read_bytes())['servers'][1]]
    r = Rules(); YES, NO, BOX = (134, 227), (292, 227), (213, 200)
    try:
        g.ready(); g.wait(3); g.tap(ESC); g.wait(2)
        click((427 - 212) // 2 + 100, (240 - 166) // 4 + 156); check('the title', until(lambda: g.screen() == TITLE), g.screen())
        join(); check('the rules show', shown(), (g.screen(), r.why)); a = g.shot('rules')
        g.tap(ESC); g.wait(2); check('Escape does nothing', g.screen() == DIALOG and not r.yes, g.screen())
        g.send('scroll -3'); g.wait(2); b = g.shot('scrolled'); check('the wheel moves the text', a != b)
        click(*YES); check('the server hears it', until(lambda: r.yes == 1, 5), r.yes); check('the screen is gone', g.screen() == LOADING, g.screen())
        check('without the box nothing is kept', not kept(), kept())
        r.hang_up(); check('left', until(lambda: g.screen() == LOST), g.screen())
        join(); check('it asks again', shown(), g.screen()); click(*BOX); g.shot('ticked'); click(*YES); until(lambda: r.yes == 2, 5)
        k = kept(); check('with the box it is kept', r.yes == 2 and k and len(k) == 1 and k[0]['ip'] == f'127.0.0.1:{r.port}' and k[0].get('hidden') == 1
                          and k[0].get('acceptedCodeOfConduct') == java(RULES), (r.yes, k, java(RULES)))
        r.hang_up(); until(lambda: g.screen() == LOST)
        join(); check('now nobody is asked', until(lambda: r.yes == 3, 10) and g.screen() != DIALOG, (r.yes, g.screen()))
        r.hang_up(); until(lambda: g.screen() == LOST)
        r.text = OTHER; join(); check('other rules are shown', shown(), g.screen()); g.shot('other')
        click(292, 165); check('Disconnect leaves', until(lambda: g.screen() == LOST, 5) and r.yes == 3, (g.screen(), r.yes)); g.shot('left')
        k = kept(); check('and forgets', k and len(k) == 1 and 'acceptedCodeOfConduct' not in k[0], k)
    finally: g.p.kill()
    print('e2e_conduct: %d failures' % len(bad)); sys.exit(bool(bad))


main()
