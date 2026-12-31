"""A server's dialogs in the game itself. First a small server of its own shows one while it configures the player, reads the click that comes
back, closes a dialog and hangs up. Then a real local server: its inputs are filled in with mouse and keys, the button's command is asked about
and runs with the values in it, and the warning, a link in a text, Escape, the waiting screen and a list of dialogs do what they should.
src/dialogui.s, src/dialog.s, src/net.s, src/remote.s.

    E2E_BIN=... tools/mpserver/start.sh --name dialog --seed 5 --distance 6 -- python3 -B test/e2e_dialog.py [FOLDER]

Everything stays on 127.0.0.1 and in FOLDER, build/e2e_dialog without one. Where things are clicked comes from test/dialog_ref.py's model."""
import json, os, pathlib, re, shutil, socket, struct, sys, threading, time

ROOT = pathlib.Path(__file__).resolve().parent.parent
while not (ROOT / 'Makefile').exists() or not (ROOT / 'tools').exists(): ROOT = ROOT.parent
sys.path[:0] = [str(ROOT / 'tools/mpserver'), str(ROOT / 'test')]
import nbtfile
from server import Server
from e2e_play import Game, ESC, TAB, ENTER

OUT = pathlib.Path(sys.argv[1]).resolve() if sys.argv[1:] else ROOT / 'build/e2e_dialog'
ME, RIGHT_KEY = 'Player', 124
TITLE, SERVERS, DIRECT, LOST, PAUSE, ASK, DIALOG = 1, 4, 6, 8, 19, 29, int(os.environ.get('SC_DIALOG') or re.search(r'SC_DIALOG, (\d+)', (ROOT / 'src/inc/ui.inc').read_text())[1])     # SC_* of ui.inc
bad = []
# ---- the dialogs
FORM = {'type': 'minecraft:multi_action', 'title': {'text': 'Register', 'color': 'gold'}, 'pause': False, 'columns': 1,
        'body': [{'type': 'minecraft:plain_message', 'contents': {'text': 'Read the ', 'extra': [
                    {'text': 'rules', 'color': 'aqua', 'underlined': True, 'click_event': {'action': 'show_dialog', 'dialog': {
                        'type': 'minecraft:notice', 'title': 'Rules', 'body': {'type': 'minecraft:plain_message', 'contents': 'Be kind.'}}},
                     'hover_event': {'action': 'show_text', 'value': 'Shows the rules'}}]}},
                 {'type': 'minecraft:item', 'item': {'id': 'minecraft:diamond_sword', 'count': 1}, 'description': 'A sword'}],
        'inputs': [{'type': 'minecraft:text', 'key': 'name', 'label': 'Name', 'initial': 'Bo'},
                   {'type': 'minecraft:boolean', 'key': 'sure', 'label': 'Sure', 'on_true': 'yes', 'on_false': 'no'},
                   {'type': 'minecraft:single_option', 'key': 'team', 'label': 'Team', 'options': ['red', 'green', 'blue']},
                   {'type': 'minecraft:number_range', 'key': 'age', 'label': 'Age', 'start': 0, 'end': 10, 'step': 1, 'initial': 5}],
        'actions': [{'label': 'Send', 'tooltip': 'Sends it all', 'action': {'type': 'minecraft:dynamic/run_command',
                                                                         'template': 'tag @s add $(name)_$(sure)_$(team)_$(age)'}}]}
WAIT = {'type': 'minecraft:confirmation', 'title': 'Go on?', 'after_action': 'wait_for_response', 'pause': False,
        'yes': {'label': 'Yes', 'action': {'type': 'minecraft:custom', 'id': 'test:yes', 'payload': {'a': 1}}},
        'no': {'label': 'No', 'action': {'type': 'minecraft:run_command', 'command': 'tag @s add said_no'}}}
STAY = {'type': 'minecraft:notice', 'title': 'Stay', 'can_close_with_escape': False, 'pause': False,
        'action': {'label': 'Copy', 'action': {'type': 'minecraft:copy_to_clipboard', 'value': 'x'}}}
LIST = {'type': 'minecraft:dialog_list', 'title': 'All', 'dialogs': [WAIT, STAY], 'columns': 1, 'pause': False, 'exit_action': {'label': 'Leave'}}
LOGIN = {'type': 'minecraft:multi_action', 'title': 'Who are you?', 'can_close_with_escape': False, 'after_action': 'none',
         'inputs': [{'type': 'minecraft:text', 'key': 'name', 'label': 'Name'}, {'type': 'minecraft:boolean', 'key': 'ok', 'label': 'Fine', 'initial': True}],
         'actions': [{'label': 'Send', 'action': {'type': 'minecraft:dynamic/custom', 'id': 'test:login', 'additions': {'n': 7}}}]}
DIALOGS = dict(form=FORM, wait=WAIT, stay=STAY, all=LIST, login=LOGIN)
# ---- end


def check(what, ok, more=''):
    print(('ok   ' if ok else 'FAIL ') + what + ('' if ok else f'   seen: {more}'), flush=True)
    if not ok: bad.append(what)


def tag(v):
    if isinstance(v, bool): return 'b', int(v)
    if isinstance(v, int): return 'i', v
    if isinstance(v, str): return 's', v
    if isinstance(v, list): return 'L', [tag(x) for x in v]
    return 'C', {k: tag(x) for k, x in v.items()}
def netnbt(v): t = tag(v); return bytes([nbtfile.TAGS[t[0]]]) + nbtfile.write({'': t})[6:-1]
def varint(n):
    r = b''
    while n > 127: r += bytes([n & 127 | 128]); n >>= 7
    return r + bytes([n])


class Lobby(threading.Thread):
    """A server that never gets past the configuration"""
    def __init__(self):
        super().__init__(daemon=True)
        self.s = socket.create_server(('127.0.0.1', 0)); self.port = self.s.getsockname()[1]; self.clicks, self.why = [], None; self.start()
    def byte(self): b = self.c.recv(1); assert b, 'closed'; return b[0]
    def var(self):
        r = i = 0
        while True:
            b = self.byte(); r |= (b & 127) << i; i += 7
            if b < 128: return r
    def packet(self):
        n = self.var(); d = b''
        while len(d) < n: d += self.c.recv(n - len(d))
        assert d[0] < 128; return d[0], d[1:]
    def put(self, i, body): body = varint(i) + body; self.c.sendall(varint(len(body)) + body)
    def run(self):
        try:
            self.c = self.s.accept()[0]; self.c.settimeout(60)
            self.packet(); i, d = self.packet(); assert i == 0, i                       # the handshake, and who it is
            self.put(2, bytes(16) + varint(len(ME)) + ME.encode() + b'\0' + bytes(17))
            i, d = self.packet(); assert i == 3, i
            self.put(19, netnbt(LOGIN))
            while True:
                i, d = self.packet()
                if i == 8: self.clicks.append(d)
        except Exception as e: self.why = repr(e)


class Between(threading.Thread):
    """Passes everything on between the game and a server, and slips in the links a server may have before it ends the configuration"""
    LINKS = b'\x03' + b'\x01\x03' + b'\x15https://a.example/one' + b'\x00\x08\x00\x04Shop' + b'\x15https://b.example/two' + b'\x01\x00' + b'\x08file:///'
    def __init__(self, port):
        super().__init__(daemon=True)
        self.s = socket.create_server(('127.0.0.1', 0)); self.to = port; self.port = self.s.getsockname()[1]; self.told = False; self.start()
    def run(self):
        c = self.s.accept()[0]; d = socket.create_connection(('127.0.0.1', self.to))
        def up():
            try:
                while (b := c.recv(65536)): d.sendall(b)
            except OSError: pass
            d.close()
        threading.Thread(target=up, daemon=True).start()
        buf, state, packed = b'', 'login', False
        try:
            while (b := d.recv(65536)):
                buf += b
                while state != 'play':
                    n = i = 0
                    while i < len(buf) and i < 3:
                        n |= (buf[i] & 127) << 7 * i; i += 1
                        if buf[i - 1] < 128: break
                    if not i or buf[i - 1] > 127 or len(buf) < i + n: break
                    whole, body = buf[:i + n], buf[i:i + n]; buf = buf[i + n:]
                    if packed: body = body[1:] if body[0] == 0 else b'\xff'           # a large one is never one of those below
                    if state == 'login' and body[0] == 3: packed = True
                    elif state == 'login' and (packed or body[0] == 2): state = 'configuration'
                    elif state == 'configuration' and body == b'\x03':
                        x = b'\0' * packed + b'\x11' + self.LINKS; c.sendall(varint(len(x)) + x); self.told = True; state = 'play'
                    c.sendall(whole)
                if state == 'play': c.sendall(buf); buf = b''
        except OSError: pass
        c.close()


def main():
    shutil.rmtree(OUT, ignore_errors=True); (OUT / 'home/saves').mkdir(parents=True)
    s = Server(os.environ.get('MP_NAME', 'server')); s.attach()
    g = Game(str(OUT), str(OUT / 'home/saves/Own'), '--seed', '7', '--radius', '4', '--creative', size=(854, 480), name='dialog')

    def point(x, y): g.send(f'mouse {x * 2} {y * 2}'); g.wait(2)
    def click(x, y, mods=0): point(x, y); g.send(f'mdown 0 {mods}'); g.wait(1); g.send('mup 0 0'); g.wait(2)
    def write(t): g.send('type ' + t); g.wait(1)
    def until(ok, limit=20):
        t = time.time()
        while time.time() - t < limit:
            if ok(): return True
            g.wait(1); time.sleep(.02)
        return False
    def tagged(t): return 'passed' in str(s.command(f'execute if entity @a[name={ME},tag={t}]')).lower()
    def show(d): s.command(f'dialog show {ME} ' + json.dumps(d)); return until(lambda: g.screen() == DIALOG, 5)
    def join(port):
        if g.screen() == LOST: g.tap(ESC); g.wait(2)
        if g.screen() == TITLE: click(213, 142)
        click((427 - 308) // 2 + 154, 240 - 42); check('the address', g.screen() == DIRECT, g.screen())
        g.send('tap 0 2'); g.wait(1); write(f'127.0.0.1:{port}'); g.tap(ENTER)              # over what is there
        if g.screen() == DIRECT: click(213, 178)
    try:
        g.ready(); g.wait(5)
        # in a world of one's own: the command
        def own(line): g.send('chat /' + line); g.wait(2)
        own('dialog show @s quick_actions'); g.shot('own_none'); check('own world: one of the game itself', g.screen() == DIALOG, g.screen())
        g.tap(ESC); g.wait(1); check('own world: Escape closes it', g.screen() == 0, g.screen())
        own('dialog show @s nope:nothing'); check('own world: one that is not there', g.screen() == 0, g.screen())
        own('dialog show @s ' + json.dumps(STAY)); check('own world: one from the line', g.screen() == DIALOG, g.screen())
        own('dialog clear @s'); check('own world: closed by command', g.screen() == 0, g.screen())
        # nobody is asked there: Horizon's click_command
        own('clear @s')
        own('dialog show @s ' + json.dumps(WAIT)); click(*AT['no']); g.shot('own_clicked'); check('own world: its command is not asked about', g.screen() != ASK, g.screen())
        own('give @s[tag=said_no] paper'); check('own world: and has run', g.count('paper') == 1, g.inv())
        g.wait(110); g.tap(ESC); g.wait(1); check('own world: back in the world', g.screen() == 0, g.screen())
        own('tellraw @s ' + json.dumps({'text': 'take one', 'click_event': {'action': 'run_command', 'command': '/give @s emerald'}}))
        g.tap(17); g.wait(3); chat = g.screen(); click(8, 195); g.shot('own_chat')
        check('own world: a command in the chat runs at once', g.count('emerald') == 1, g.inv()); check('own world: the chat stays', chat and g.screen() == chat, (chat, g.screen()))
        g.tap(ESC); g.wait(3); check('own world: the chat is closed', g.screen() == 0, g.screen())
        own('kill @s'); g.wait(5); g.send('respawn'); g.wait(30); g.tap(17); g.wait(3)     # the line about a death: its name says more
        point(300, 100); a = g.shot('death_line'); point(8, 195); b = g.shot('death_name')
        check('own world: the name in a death message has a hover text', sum(x != y for x, y in zip(a[2], b[2])) > 1000, '')
        g.tap(ESC); g.wait(3); check('own world: alive again', g.screen() == 0, g.screen())
        g.tap(ESC); g.wait(2)
        click((427 - 212) // 2 + 100, (240 - 166) // 4 + 156); until(lambda: g.screen() == TITLE)
        # while a server configures
        l = Lobby(); join(l.port)
        def lobby():
            check('lobby: the dialog shows', until(lambda: g.screen() == DIALOG, 20), (g.screen(), l.why))
            g.shot('login'); g.tap(ESC); check('lobby: Escape is not allowed', g.screen() == DIALOG, g.screen())
            click(*AT['login name']); write('Ann'); click(*AT['login ok']); g.shot('login_filled'); click(*AT['login send'])
            until(lambda: l.clicks, 5)
            got = l.clicks[0] if l.clicks else b''
            ident = got[1:1 + got[0]] if got else b''
            check('lobby: one click came', len(l.clicks) == 1 and ident == b'test:login', l.clicks)
            if got:
                rest = got[1 + got[0]:]; n = rest[0]; t = rest[1:]
                v = nbtfile.read(b'\n\0\0' + t[:1] + b'\0\0' + t[1:] + b'\0')['']
                check('lobby: with the values', len(t) == n and {k: x[1] for k, x in v[1].items()} == {'n': 7, 'name': 'Ann', 'ok': 0}, v)
            check('lobby: it stays, as after_action says', g.screen() == DIALOG, g.screen())
            l.put(18, b''); check('lobby: the server closes it', until(lambda: g.screen() not in (0, DIALOG), 5), g.screen())
            l.put(19, netnbt(STAY)); check('lobby: another one', until(lambda: g.screen() == DIALOG, 5), g.screen())
            click(*AT['warning']); g.shot('warning'); g.tap(TAB); g.tap(ENTER)
            check('lobby: the warning lets the player leave', until(lambda: g.screen() == LOST, 5), g.screen()); g.shot('left')
        lobby()
        # in play
        b = Between(int(os.environ['MP_PORT'])); join(b.port); check('in the world', until(lambda: g.screen() == 0, 90), g.screen()); g.wait(10)
        s.command(f'gamemode creative {ME}'); s.command(f'op {ME}')
        check('the form shows', show(FORM), g.screen())
        g.tap(ESC); g.tap(ESC); g.wait(1); check('links: the pause menu', g.screen() == PAUSE and b.told, (g.screen(), b.told)); point(213, 144); g.shot('pause')
        click(213, 144); check('links: its row opens them', g.screen() == DIALOG, g.screen()); g.shot('links')
        click(213, 73); check('links: one is asked about', g.screen() == ASK, g.screen()); g.shot('link_asked')
        g.tap(ESC); g.wait(1); check('links: no leads back', g.screen() == DIALOG, g.screen())
        g.tap(ESC); g.wait(1); check('links: then the pause menu again', g.screen() == PAUSE, g.screen()); g.tap(ESC); g.wait(1)
        show(FORM); point(*AT['rules']); g.shot('form')
        click(*AT['rules']); g.shot('rules'); check('a link opens the other dialog', g.screen() == DIALOG, g.screen())
        g.tap(ESC); g.wait(1); check('Escape closes it', g.screen() == 0, g.screen())
        show(FORM)
        g.tap(TAB); write('b'); click(*AT['sure']); click(*AT['team']); click(*AT['team'], 1); click(*AT['team'], 1)
        point(*AT['team']); g.send('scroll 1'); g.wait(1)                                   # red, green, red, blue, and up: green
        click(*AT['age 8']); g.tap(RIGHT_KEY); point(*AT['send']); g.shot('filled')
        click(*AT['send']); check('the command is asked about', g.screen() == ASK, g.screen()); g.shot('asked')
        g.tap(ESC); g.wait(1); check('no leads back', g.screen() == DIALOG, g.screen()); g.shot('back')
        click(*AT['send']); click(80, 154); check('yes closes the dialog', until(lambda: g.screen() == 0, 5), g.screen())
        check('the command ran with the values', until(lambda: tagged('Bob_yes_green_9'), 5), s.command(f'tag {ME} list'))
        check('waiting: the question', show(WAIT), g.screen()); click(*AT['yes']); g.wait(30); g.shot('waiting')
        g.tap(ESC); check('waiting: not yet', g.screen() == DIALOG, g.screen())
        check('waiting: a new dialog comes in its place', show(STAY), g.screen()); g.wait(5); g.shot('stay')
        g.tap(ESC); check('no way out with Escape', g.screen() == DIALOG, g.screen())
        click(*AT['warning']); g.tap(ESC); check('back from the warning', g.screen() == DIALOG, g.screen())
        s.command(f'dialog clear {ME}'); check('the server closes it', until(lambda: g.screen() == 0, 5), g.screen())
        show(LIST); g.shot('list'); click(*AT['list wait']); g.shot('listed')
        click(*AT['no']); check('the one from the list asks', g.screen() == ASK, g.screen())
        click(80, 154); check('and runs', until(lambda: tagged('said_no'), 5), s.command(f'tag {ME} list')); g.wait(110); g.shot('waited')
        g.tap(ESC); check('after five seconds the player goes back', g.screen() == 0, g.screen())
    finally:
        g.p.kill()
    print('e2e_dialog: %d failures' % len(bad)); sys.exit(bool(bad))


AT = {'login name': (213, 86), 'login ok': (200, 114), 'login send': (213, 143), 'warning': (229, 16), 'rules': (238, 41), 'sure': (200, 138),
      'team': (213, 167), 'age 8': (271, 197), 'send': (213, 227), 'yes': (134, 223), 'no': (292, 223), 'list wait': (213, 73)}
main()
