"""Distant terrain through a player's worlds: another resource pack while its workers run, the Nether, the title, another world with
another seed, a world on a server, and quitting in the middle of the work.
usage: E2E_BIN=<test build> e2e_farworlds.py OUTDIR     exit 0 when every check passed. About half a minute"""
import json, os, re, shutil, subprocess, sys, zipfile
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from e2e_play import *
OUT = os.path.abspath(sys.argv[1]); shutil.rmtree(OUT, ignore_errors=True); SAVES = os.path.join(OUT, 'home/saves'); os.makedirs(SAVES); bad = []
os.environ.update(MCASM_LOD='256', MCASM_LOD_LOG='1'); os.environ.pop('MCASM_LOD_WAIT', None)
def check(what, ok, seen=''):
    print('%s  %s%s' % ('ok  ' if ok else 'FAIL', what, '' if ok else '   seen: %s' % (seen,)), flush=True); ok or bad.append(what)
def game(name, world, seed, binary=None):
    g = Game(OUT, os.path.join(SAVES, world), '--seed', seed, '--radius', '4', '--creative', '--no-audio', name=name, size=(854, 480), binary=binary)
    for c in ('spawning 0', 'fly 1', 'time 6000'): g.send(c)
    return g
def said(g, what='LOD on'): return [l.strip() for l in open(g.err.name) if l.startswith(what)]
def full(g, n):                                              # until the n-th whole view is there
    for _ in range(3000):
        if len(said(g, 'LOD distance')) >= n: return True
        g.wait(1); time.sleep(.005)
def see(g, name):
    p = g.shot('p'); write_png(os.path.join(OUT, name + '.png'), *p); return p
def share(p, is_it):
    w, h, b = p; k = range(w * 4 * (h // 3), w * 4 * (h * 3 // 5), 4 * 7); return sum(is_it(*b[i:i + 3]) for i in k) / len(k)
def click(g, x, y):
    s = g.gui_scale(); g.send('mouse %d %d' % (x * s, y * s)); g.wait(1); g.send('mdown 0 0'); g.wait(1); g.send('mup 0 0'); g.wait(1)
red = lambda r, g, b: r > 60 and g < r * .5 and b < r * .6

packs = os.path.join(OUT, 'home/resourcepacks'); os.makedirs(packs); one = os.path.join(OUT, 'one.png'); write_png(one, 16, 16, b'\xff\0\0\xff' * 256)
with zipfile.ZipFile(os.path.join(packs, 'red.zip'), 'w') as z:
    z.writestr('pack.mcmeta', json.dumps({'pack': {'description': 'red', 'min_format': 104, 'max_format': 104}}))
    for n in ('grass_block_top', 'grass_block_side_overlay', 'dirt', 'grass_block_side'): z.write(one, 'assets/minecraft/textures/block/%s.png' % n)

b = game('other', 'Second', '77'); b.ready(); b.wait(3); check('quits while workers run', b.quit() == 0, b.p.poll())
g = game('first', 'First', '1234'); g.ready()
g.send('tp -400.5 170 1200.5'); g.look(90, 25); g.ready(); g.wait(2)
check('on in the overworld', said(g) == ['LOD on 1 seed 1234'], said(g))
for k in range(6): g.ask('packs file/red.zip' if k % 2 == 0 else 'packs ', 'packs'); g.wait(3)     # in the middle of the work
n = len(said(g, 'LOD distance')); g.ask('packs file/red.zip', 'packs'); g.ready(); check('whole again', full(g, n + 1)); far = share(see(g, 'red'), red)
check('far ground has the new pack', far > .4, far)
n = len(said(g, 'LOD distance')); g.ask('packs ', 'packs'); g.ready(); check('whole once more', full(g, n + 1)); far = share(see(g, 'plain'), red); check('and the old one again', far < .1, far)

port = int(g.ask('share 0 1').split()[1]); check('the world is open to others', port > 0, port)
twin = os.path.join(OUT, 'guest-bin')                        # the same program under another player's name: both have no account
b = open(os.environ.get('E2E_BIN') or os.path.join(ROOT, 'build/minecraft-asm-harness'), 'rb').read(); open(twin, 'wb').write(b.replace(b'\0Player\0', b'\0Guesty\0'))
os.chmod(twin, 0o755); subprocess.run(['codesign', '-f', '-s', '-', twin], check=True, capture_output=True)
c = game('guest', 'Third', '5', twin); c.ready(); c.wait(2); check('on in a world of its own', said(c) == ['LOD on 1 seed 5'], said(c))
g.p.poll(); c.send('connect 127.0.0.1:%d' % port)
for _ in range(400): g.wait(1); time.sleep(.01)              # the host's ticks
c.wait(5); check('the guest is in', c.screen() == 0, c.screen()); see(c, 'server'); check('off on a server', said(c)[-1:] == ['LOD on 0 seed 5'], said(c)); check('the guest ends', c.quit() == 0)

g.send('unshare'); g.wait(20)
g.send('chat /execute in minecraft:the_nether run tp @s 0 90 0'); g.wait(5); g.ready(); g.wait(3); see(g, 'nether')
check('off in the Nether', said(g)[-1:] == ['LOD on 0 seed 1234'], said(g))
g.send('chat /execute in minecraft:overworld run tp @s -400 170 1200'); g.wait(5); g.ready(); g.wait(3); see(g, 'back')
check('on again in the overworld', said(g)[-1:] == ['LOD on 1 seed 1234'], said(g))
g.send('leave'); g.wait(6); check('at the title', g.screen() == 1, g.screen()); see(g, 'title')
w, h = (-(-v // g.gui_scale()) for v in g.size); click(g, w // 2, h // 4 + 58); check('the worlds', g.screen() == 2, g.screen()); see(g, 'worlds')
for row in range(3):                                         # the one that is not the first: a click on its picture opens it
    if said(g)[-1].endswith('seed 77'): break
    if g.screen() != 2: g.send('leave'); g.wait(6); click(g, w // 2, h // 4 + 58)
    y = 49 + 4 + 36 * row + 14; click(g, w // 2 - 124, y); g.wait(3); g.ready() if g.screen() == 0 else None; g.wait(3)
check('another world, another seed', said(g)[-1].endswith('on 1 seed 77'), said(g)); g.wait(3); see(g, 'second')
check('it ends well', g.quit() == 0, g.p.poll())
print('farworlds: %d failures %s' % (len(bad), bad)); sys.exit(bool(bad))
