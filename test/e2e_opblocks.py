"""The edit screens of command, structure and jigsaw blocks in the real test build, with the mouse and the keys: what is typed
and clicked is in the world and in its file afterwards, what is cancelled is not.
usage: e2e_opblocks.py OUTDIR [command|structure|jigsaw|transfer|running|generate]     exit 0 when every check passed (the world is deleted then)
Without a part: the first three. transfer, running and generate use the same places, so they get a run of their own."""
import glob, os, shutil, struct, sys, traceback, zlib
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
import nbtfile

NAMES = ['command', 'structure', 'jigsaw', 'transfer', 'running', 'generate']
OUT = os.path.abspath(sys.argv[1]); WORLD = os.path.join(OUT, 'world')
PARTS = [a for a in sys.argv[2:] if a in NAMES] or NAMES[:3]
CMD, KEY_A, TAB, RETURN = 2, 0, 48, 36
M, H, Y = 240, 270, 150                             # the middle and the height in GUI pixels at 960 x 540, scale 2; the floor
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
def visit(x):
    """stands before the block and opens it"""
    G.send('tp %.1f %d 1.5' % (x + .5, Y + 1)); G.wait(2); G.aim(x + .5, Y + 1.5, 4.0); G.wait(1); G.click(RIGHT); G.wait(2)
    return G.screen()
def block(x): return B.name(G.state(x, Y + 1, 4)), B.props(G.state(x, Y + 1, 4))


def command():
    put(2, 'command_block'); s = visit(2)
    check('the command block opens', s != 0, s); G.shot('command'); global OPS; OPS = s
    typed('setbl'); G.shot('suggest'); G.tap(TAB); G.wait(1); G.shot('chosen'); G.tap(ESC); G.wait(1)
    check('Escape closes the list first', G.screen() == s, G.screen())
    G.tap(KEY_A, CMD); typed('say 1'); button(-154, 165)                                  # impulse -> chain
    button(-50, 165); button(54, 165); G.shot('clicked')
    typed('2'); G.tap(RETURN); G.wait(3)                                                    # it still has the keyboard
    check('Enter is Done', G.screen() == 0, G.screen()); n, p = block(2)
    check('a conditional chain block', n.endswith('chain_command_block') and p.get('conditional') == 'true', (n, p))
    check('it opens again', visit(2) == s); G.shot('again')
    typed('3'); button(-154, 165); button(4, H // 4 + 132)
    check('Cancel closes', G.screen() == 0, G.screen()); check('and changes nothing', block(2)[0].endswith('chain_command_block'), block(2))
    visit(2); typed('4'); G.tap(ESC); G.wait(2); check('Escape closes', G.screen() == 0, G.screen())
    put(4, 'command_block'); visit(4); typed('/setblock 4 %d 7 minecraft:gold_block' % (Y + 1)); G.tap(ESC) if G.screen() != s else None
    button(54, 165); G.shot('auto'); button(-154, H // 4 + 132); G.wait(10)
    check('Done closes', G.screen() == 0, G.screen()); n = B.name(G.state(4, Y + 1, 7)); check('the command ran', n.endswith('gold_block'), n)
    visit(4); G.shot('output'); button(130, 135); G.shot('untracked'); G.tap(RETURN); G.wait(2)
    put(6, 'command_block'); visit(6); at(M - 140, 71 + 12 + 6); G.tap(RETURN); G.wait(2)      # the second of all commands
    visit(6); G.tap(KEY_A, CMD); typed('gamem'); G.tap(TAB); G.tap(RETURN); G.wait(2); visit(6); G.shot('tabbed'); G.tap(ESC); G.tap(ESC) if G.screen() else None
    put(14, 'command_block'); visit(14)
    for i in range(12): typed('say ' + 'abcdefghi ' * 20)                                   # over 2000 characters
    G.shot('long'); G.tap(RETURN); G.wait(2); check('a long command is taken', G.screen() == 0, G.screen())
    visit(6); cmd('setblock 6 %d 4 minecraft:air' % (Y + 1)); G.wait(3)
    check('it closes with the block', G.screen() == 0, G.screen())
    cmd('gamemode survival'); check('nobody opens it in survival', visit(2) == 0, G.screen()); cmd('gamemode creative')
    if G.screen(): G.tap(ESC)


def structure():
    put(8, 'structure_block[mode=save]'); s = visit(8); check('the structure block opens', s != 0, s); G.shot('save')
    field(-152, 40, 'My:House/a b:c'); G.shot('name')
    for i, v in enumerate((1, '-2', '+3')): field(-152 + 80 * i, 80, v)
    for i, v in enumerate((4, 5, '6x')): field(-152 + 80 * i, 120, v)
    button(104, 160); button(104, 80); G.shot('filled'); button(-154, 210); G.wait(2)
    check('Done closes', G.screen() == 0, G.screen())
    visit(8); G.shot('save2'); button(-154, 185); G.shot('load')                            # save -> load
    field(-152, 120, ' 0.12345 '); field(-72, 120, '-77'); button(21, 185); button(-20, 185); button(104, 120); button(104, 80)
    G.shot('load2'); G.tap(TAB); typed('1'); G.tap(RETURN); G.wait(2)                       # around from the seed to the name
    check('the block shows its mode', block(8)[1].get('mode') == 'load', block(8))
    visit(8); G.shot('load3'); button(-154, 185); G.shot('corner'); button(4, 210); G.wait(1)
    check('Cancel keeps it', block(8)[1].get('mode') == 'load', block(8))
    put(10, 'structure_block[mode=data]'); visit(10); field(-152, 120, 'chest'); G.shot('data'); G.tap(RETURN); G.wait(2)


def jigsaw():
    put(12, 'jigsaw[orientation=up_east]'); s = visit(12); check('the jigsaw block opens', s != 0, s); G.shot('jigsaw')
    field(-153, 20, 'village/plains/houses'); field(-153, 55, 'my:door'); field(-153, 90, 'No Good'); G.shot('invalid')
    button(-154, 210); check('Done waits for a good name', G.screen() == s, G.screen()); G.tap(RETURN); check('Enter too', G.screen() == s, G.screen())
    field(-153, 90, 'street'); field(-153, 125, 'minecraft:stone'); field(-153, 160, '12345'); field(-50, 160, '-7'); button(54, 160)
    at(M - 154 + 50, 195); button(-50, 185); G.shot('jigsaw2'); G.send('mouse %d %d' % ((M - 40) * 2, 340)); G.wait(2); G.shot('tip')
    button(-154, 210); G.wait(2); check('Done closes', G.screen() == 0, G.screen())
    put(0, 'jigsaw[orientation=north_up]'); visit(0); G.shot('level'); G.tap(ESC); G.wait(1)


def transfer():
    """Save, Load and Detect, each with its button"""
    cmd('fill 0 %d 3 16 %d 9 minecraft:air' % (Y + 1, Y + 6))
    name = lambda x, z, y=1: B.name(G.state(x, Y + y, z))
    cmd('setblock 2 %d 6 minecraft:gold_block' % (Y + 1)); cmd('setblock 3 %d 7 minecraft:oak_stairs[facing=west]' % (Y + 1))
    put(2, 'structure_block[mode=save]'); visit(2); field(-152, 40, 'test:box')
    for i, v in enumerate((0, 0, 2)): field(-152 + 80 * i, 80, v)
    for i, v in enumerate((2, 1, 2)): field(-152 + 80 * i, 120, v)
    button(104, 185); G.wait(3); G.shot('saved'); check('Save closes', G.screen() == 0, G.screen())
    f = glob.glob(os.path.join(WORLD, '**/box.nbt'), recursive=True); check('Save writes the file', len(f) == 1, f)
    put(6, 'structure_block[mode=load]')
    for n in range(2):                                                                      # the first time it only takes the size
        visit(6); field(-152, 40, 'test:box')
        for i, v in enumerate((0, 0, 2)): field(-152 + 80 * i, 80, v)
        button(104, 185); G.wait(3); check('Load closes', G.screen() == 0, G.screen())
        if not n: check('the first Load places nothing', name(6, 6) == 'air', name(6, 6))
    G.shot('loaded'); check('Load places the blocks', (name(6, 6), name(7, 7), name(7, 6)) == ('gold_block', 'oak_stairs', 'air')
                            and B.props(G.state(7, Y + 1, 7)).get('facing') == 'west', (name(6, 6), name(7, 7), name(7, 6)))
    for x, y, z in ((11, 1, 5), (15, 4, 9)): cmd('setblock %d %d %d minecraft:structure_block[mode=corner]{name:"test:room",mode:"CORNER"}' % (x, Y + y, z))
    put(10, 'structure_block[mode=save]'); visit(10); field(-152, 40, 'test:room'); button(104, 120); G.wait(3)
    check('Detect closes', G.screen() == 0, G.screen()); visit(10); G.shot('detected'); G.tap(ESC); G.wait(1)
    put(0, 'jigsaw[orientation=north_up]'); visit(0); field(-153, 55, 'my:gen'); button(54, 185); G.wait(2)
    check('Generate closes', G.screen() == 0, G.screen())
    put(13, 'structure_block[mode=data]{author:"Someone Else",mode:"DATA",metadata:"old",powered:1b}'); visit(13); field(-152, 120, 'new'); G.tap(RETURN); G.wait(1)
def said(p):
    """the pixels of the last output's box"""
    w, h, px = p; return [px[(y * w + 2 * (M - 148)) * 4:(y * w + 2 * (M + 124)) * 4] for y in range(2 * 137, 2 * 153)]
def running():
    """the block's command runs again and again behind its screen; then the chat is the chat again"""
    cmd('gamerule command_block_output false'); put(4, 'repeating_command_block{auto:1b,Command:"time query gametime"}'); G.wait(10); s = visit(4); first = G.shot('run1')
    for i in range(10):
        G.wait(20); button(130, 135)
        if i == 1: check('the output stays as it was on opening', said(G.shot('run2')) == said(first))
    G.shot('run3'); check('it is still open', G.screen() == s, G.screen())
    for t in ('', 'say ', 'nothing '): typed(t + 'x' * 100); G.wait(5)
    G.tap(ESC); G.tap(ESC) if G.screen() else None
    G.tap(17); G.wait(2); G.tap(KEY_A, CMD); typed('/'); G.wait(1); G.shot('chat'); G.tap(TAB); G.wait(1); G.shot('chat2'); G.tap(ESC); G.tap(ESC) if G.screen() else None
    check('back in the game', G.screen() == 0, G.screen())


def generate():
    """Generate builds from the block in front of the jigsaw block, whichever way it looks. The pool is the player's own: one piece
    of 1 x 3 x 1 with its jigsaw at the bottom and an iron golem"""
    name = lambda x, y, z: B.name(G.state(x, Y + 1 + y, z))
    pool, target = 'village/common/iron_golem', 'bottom'
    golems = lambda: [e for e in G.ents('iron_golem') if e['health'] > 0]                  # one that was killed stays for 20 ticks
    def gen(x, front, pool, target, keep=True):
        cmd('fill 0 %d 0 16 %d 9 minecraft:air' % (Y + 1, Y + 6)); cmd('fill 0 %d 0 16 %d 9 minecraft:stone' % (Y, Y)); cmd('kill @e[type=!player]')
        put(x, 'jigsaw[orientation=%s]' % front); visit(x); field(-153, 20, pool); field(-153, 90, target)
        if not keep: button(-50, 185)
        G.shot('gen_' + front); button(54, 185); G.wait(3); check('Generate closes', G.screen() == 0, G.screen())
        return [(a, b, c) for a in range(x - 1, x + 2) for b in range(-2, 3) for c in range(3, 6) if name(a, b, c) == 'jigsaw' and (a, b, c) != (x, 0, 4)]
    for x, front, d in ((1, 'down_north', (0, -1, 0)), (4, 'up_east', (0, 1, 0)), (7, 'north_up', (0, 0, -1)), (9, 'south_up', (0, 0, 1)), (12, 'west_up', (-1, 0, 0)), (14, 'east_up', (1, 0, 0))):
        # the first piece goes down by its ground_level_delta of 1 (piece_limited.rs); above the block that is the block itself
        want = [(x + d[0], d[1] - 1, 4 + d[2])] if front != 'up_east' else []; seen = gen(x, front, pool, target); G.shot('built_' + front)
        check('%s: the piece is in front' % front, seen == want, (seen, want)); b = block(x); check('the block stays' if want else 'the piece took its place', b[0] == 'jigsaw' and (want or b[1].get('orientation') != front), b)
        g = golems(); check('the golem of the piece is there', len(g) == 1, g)
    check('without its jigsaw blocks', gen(4, 'south_up', pool, target, False) == [], '')
    check('no jigsaw of that name: nothing', gen(4, 'south_up', pool, 'nobody') == [] and not golems(), '')
    check('no such pool: nothing', gen(4, 'south_up', 'village/nothing', target) == [], '')
def files():
    e = saved()
    c = lambda x: e.get((x, Y + 1, 4), {})
    if 'command' in PARTS:
        a = c(2); check('the command is in the file', a.get('Command') == 'say 12' and a.get('auto') == 1, a)
        a = c(4); check('the last output is not kept', a.get('TrackOutput') == 0 and a.get('Command', '').startswith('/setblock 4'), a)
        a = c(14); check('all of the long one is in the file', a.get('Command') == ('say ' + 'abcdefghi ' * 20) * 12, len(a.get('Command', '')))
    if 'transfer' in PARTS:
        a = c(10); check('Detect found the box between the corners', [a.get(k) for k in ('posX', 'posY', 'posZ', 'sizeX', 'sizeY', 'sizeZ')] == [2, 1, 2, 3, 2, 3], a)
        check('Generate saved the block', c(0).get('name') == 'my:gen', c(0)); a = c(13)
        check('another author stays', (a.get('author'), a.get('metadata'), a.get('powered')) == ('Someone Else', 'new', 1), a)
    if 'structure' in PARTS:
        a = c(8)
        check('the structure block is in the file', [a.get(k) for k in ('name', 'posX', 'posY', 'posZ', 'sizeX', 'sizeY', 'sizeZ', 'mode', 'rotation', 'mirror', 'seed')]
              == ['y:ouse/abc1', 1, -2, 3, 4, 5, 0, 'LOAD', 'CLOCKWISE_180', 'LEFT_RIGHT', -77], a)
        check('its switches too', (a.get('ignoreEntities'), a.get('strict'), a.get('showair'), a.get('showboundingbox')) == (0, 1, 1, 0) and abs(a.get('integrity', 0) - .12345) < 1e-6, a)
        a = c(10); check('the data block is in the file', a.get('metadata') == 'chest' and a.get('mode') == 'DATA', a)
    if 'jigsaw' in PARTS:
        a = c(12)
        check('the jigsaw block is in the file', [a.get(k) for k in ('pool', 'name', 'target', 'final_state', 'joint', 'selection_priority', 'placement_priority')]
              == ['minecraft:village/plains/houses', 'my:door', 'minecraft:street', 'minecraft:stone', 'aligned', 123, -7], a)


shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
G = Game(OUT, WORLD, '--seed', '42', '--creative', name='ops')
try:
    G.ready(); G.send('spawning 0'); G.send('tp 8.5 %d 1.5' % (Y + 5)); G.ready()
    cmd('fill 0 %d 0 16 %d 9 minecraft:stone' % (Y, Y)); cmd('kill @e[type=!player]')
    for p in PARTS:
        print('-- ' + p); globals()[p]()
        for _ in range(3):
            if G.screen(): G.tap(ESC); G.wait(1)
    check('saved and closed', G.quit() == 0); files()
except Exception: traceback.print_exc(); bad.append('the script')
finally:
    if G.p.poll() is None: G.kill()
print('opblocks: %s' % ('%d failed' % len(bad) if bad else 'all passed'))
if not bad: shutil.rmtree(WORLD)
sys.exit(bool(bad))
