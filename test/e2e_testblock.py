"""The test block's edit screen in the real test build, with the mouse and the keys: mode and message are in the world and in its
file after Done, and stay as they were after Cancel and Escape.
usage: e2e_testblock.py OUTDIR     exit 0 when every check passed (the world is deleted then)"""
import glob, os, shutil, struct, sys, traceback, zlib
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import nbtfile

OUT = os.path.abspath(sys.argv[1]); WORLD = os.path.join(OUT, 'world')
CMD, KEY_A, RETURN = 2, 0, 36
M, Y = 240, 150                                     # the middle in GUI pixels at 960 x 540, scale 2; the floor
bad, B = [], Blocks()


def check(name, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', name, '' if ok else '   seen: %s' % (seen,)), flush=True)
    if not ok: bad.append(name)
def plain(v):
    if isinstance(v, tuple): v = v[1]
    if isinstance(v, dict): return {n: plain(x) for n, x in v.items()}
    return [plain(x) if isinstance(x, tuple) else x for x in v] if isinstance(v, list) else v
def saved():
    """the block entities of the file, by place"""
    r = {}
    for f in glob.glob(os.path.join(WORLD, '**/overworld/region/*.mca'), recursive=True):
        d = open(f, 'rb').read()
        for i in range(1024 if len(d) >= 8192 else 0):
            at = struct.unpack_from('>I', d, 4 * i)[0] >> 8
            if at:
                n, = struct.unpack_from('>I', d, at * 4096)
                b = d[at * 4096 + 5:at * 4096 + 4 + n]
                if d[at * 4096 + 4] != 3: b = zlib.decompress(b, 47)
                for e in plain(nbtfile.read(b)).get('block_entities', []): r[e['x'], e['y'], e['z']] = e
    return r
def at(x, y, button=0):
    G.send('mouse %d %d' % (x * 2, y * 2)); G.wait(1)
    G.send('mdown %d 0' % button); G.wait(1); G.send('mup %d 0' % button); G.wait(1)
def button(dx, y): at(M + dx + 10, y + 10)          # as the layout gives them: from the middle
def field(dx, y, text):
    button(dx, y); G.tap(KEY_A, CMD); typed(text)
def typed(text): G.send('type %s' % text); G.wait(1)
def cmd(line): G.send('chat /' + line); G.wait(2)
def put(x, block): cmd('setblock %d %d 4 minecraft:%s' % (x, Y + 1, block)); G.wait(1)
def place(x):
    """by hand: only then does it take the mode of its state, start. One from /setblock fails until it gets a mode (Horizon's
    containers.rs and test_block_placed)"""
    cmd('item replace entity @s weapon.mainhand with minecraft:test_block'); G.send('tp %.1f %d 1.5' % (x + .5, Y + 1)); G.wait(2)
    G.aim(x + .5, Y + 1.0, 4.5); G.wait(1); G.click(RIGHT); G.wait(2); cmd('item replace entity @s weapon.mainhand with minecraft:air')
    check('placed by hand', block(x)[0].split(':')[-1] == 'test_block' and G.screen() == 0, (block(x), G.screen()))
def visit(x):
    """stands before the block and opens it"""
    G.send('tp %.1f %d 1.5' % (x + .5, Y + 1)); G.wait(2); G.aim(x + .5, Y + 1.5, 4.0); G.wait(1); G.click(RIGHT); G.wait(2)
    return G.screen()
def block(x): return B.name(G.state(x, Y + 1, 4)), B.props(G.state(x, Y + 1, 4))


def mode(x): return block(x)[1].get('mode')
def cycle(): button(-154, 185)
def done(): button(-154, 210); G.wait(2); check('Done closes', G.screen() == 0, G.screen())


def play():
    place(2); s = visit(2); check('the test block opens', s != 0, s); G.shot('start')
    cycle(); G.shot('log'); field(-152, 80, 'hello you'); G.shot('typed')
    G.tap(RETURN); check('Enter does nothing', G.screen() == s, G.screen())
    button(4, 210); G.wait(2); check('Cancel closes', G.screen() == 0, G.screen()); check('and changes nothing', mode(2) == 'start', block(2))
    visit(2); cycle(); field(-152, 80, 'hello you'); done(); check('the block shows its mode', mode(2) == 'log', block(2))
    visit(2); G.shot('again'); cycle(); G.tap(ESC); G.wait(2); check('Escape closes', G.screen() == 0, G.screen()); check('and changes nothing', mode(2) == 'log', block(2))
    place(4); visit(4); cycle(); cycle(); cycle(); G.shot('accept'); done(); check('accept', mode(4) == 'accept', block(4))
    place(6); visit(6); cycle(); cycle(); field(-152, 80, 'broken'); G.shot('fail'); done(); check('fail', mode(6) == 'fail', block(6))
    visit(6); cycle(); cycle(); done(); check('around to start', mode(6) == 'start', block(6))
    put(10, 'test_block'); visit(10); G.shot('command'); check('one from a command shows start', mode(10) == 'start', block(10)); done(); check('but its screen has fail', mode(10) == 'fail', block(10))
    put(8, 'test_block'); check('one more opens', visit(8) == s); cmd('setblock 8 %d 4 minecraft:air' % (Y + 1)); G.wait(3); check('it closes with the block', G.screen() == 0, G.screen())
    cmd('gamemode survival'); check('nobody opens it in survival', visit(2) == 0, G.screen()); cmd('gamemode creative')


def files():
    f = saved()
    for x, m, t in ((2, 'log', 'hello you'), (4, 'accept', ''), (6, 'start', 'broken'), (10, 'fail', '')):
        a = f.get((x, Y + 1, 4), {}); check('%s is in the file' % m, (a.get('mode'), a.get('message')) == (m, t), a)


shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
G = Game(OUT, WORLD, '--seed', '42', '--creative', name='testblock')
try:
    G.ready(); G.send('spawning 0'); G.send('tp 8.5 %d 1.5' % (Y + 5)); G.ready()
    cmd('fill 0 %d 0 16 %d 9 minecraft:stone' % (Y, Y)); cmd('kill @e[type=!player]'); play()
    check('saved and closed', G.quit() == 0); files()
except Exception: traceback.print_exc(); bad.append('the script')
finally:
    if G.p.poll() is None: G.kill()
print('testblock: %s' % ('%d failed' % len(bad) if bad else 'all passed'))
if not bad: shutil.rmtree(WORLD)
sys.exit(bool(bad))
