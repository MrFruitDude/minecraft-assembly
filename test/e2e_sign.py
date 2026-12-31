"""Signs in the game itself, with the mouse and keys of a player, in a world of our own and on a real local server: one is placed and written, written
again, on its back, dyed, waxed, one that hangs; what is in the world is asked with commands. src/screens.s, src/blkgame.s, src/remote.s.

    E2E_BIN=... tools/mpserver/start.sh --name game --seed 5 --distance 6 -- python3 -B test/e2e_sign.py [OUTDIR]

Everything stays on 127.0.0.1 and in OUTDIR (build/e2e_sign). A world that passed is deleted."""
import os, pathlib, shutil, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT / 'tools/mpserver'), str(ROOT / 'test')]
from server import Server
from e2e_play import Blocks, Game, ESC, ENTER, RIGHT

OUT = pathlib.Path(sys.argv[1]).resolve() if sys.argv[1:] else ROOT / 'build/e2e_sign'
assert 'build' in OUT.parts                                 # it is emptied first
ME = 'Player'
SIGN = 33                                                   # SC_* of ui.inc
UP, DOWN = 126, 125
X, Y, Z = 4, 150, 4                                         # where the sign stands, the player 2 in front of it
bad = []


def check(what, ok, more=''):
    print(('ok   ' if ok else 'FAIL ') + what + ('' if ok else f'   seen: {more}'), flush=True)
    if not ok: bad.append(what)


class Part:
    def __init__(self, where, g, cmd, wait):
        self.where, self.g, self.cmd, self.wait, self.server, self.blocks = where, g, cmd, wait, where == 'server', Blocks()
    def ok(self, what, ok, more=''): check(f'{self.where}: {what}', ok, more)
    def me(self, line): self.cmd(line.replace('@s', ME if self.server else '@s')); self.g.wait(self.wait)
    def at(self, x=X, y=Y, z=Z): s = self.g.state(x, y, z); return self.blocks.name(s), self.blocks.props(s)
    def hold(self, item): self.me('clear @s'); self.me(f'give @s minecraft:{item}') if item else None
    def stand(self, z): self.me(f'tp @s {X}.5 {Y} {z}.5'); self.g.wait(self.wait)
    def use(self, x=X + .5, y=Y + .8, z=Z + .5): self.g.aim(x, y, z); self.g.wait(2); self.g.click(RIGHT); self.g.wait(self.wait)
    def write(self, *lines):
        for i, l in enumerate(lines):
            if i: self.g.tap(ENTER)
            self.g.send('type ' + l); self.g.wait(2)
    def close(self): self.g.tap(ESC); self.g.wait(self.wait)
    def has(self, what, data, y=Y):
        """Asked with a command: the block below the floor turns to gold when the sign's data is like that"""
        self.me(f'setblock 0 148 0 minecraft:stone')
        self.me(f'execute if data block {X} {y} {Z} {data} run setblock 0 148 0 minecraft:gold_block')
        self.ok(what, self.at(0, 148, 0)[0] == 'gold_block', data)
    def closed(self, what): self.ok(what, self.g.screen() == 0, self.g.screen())
    def opened(self, what): self.ok(what, self.g.screen() == SIGN, self.g.screen()); return self.g.screen() == SIGN


def signs(p):
    g = p.g
    def msg(*l): return '{messages:[%s]}' % ','.join('"%s"' % t for t in (l + ('',) * 4)[:4])
    p.me('gamemode survival @s'); p.me(f'setblock {X} {Y} {Z} minecraft:air'); p.stand(Z - 2)
    p.hold('oak_sign'); p.use(y=Y)
    p.ok('a sign stands', p.at()[0] == 'oak_sign' and p.at()[1]['rotation'] == '8', p.at())
    if not p.opened('and can be written at once'): g.shot(p.where + '_wrong'); return
    p.write('Hello', 'World'); g.shot(p.where + '_editor'); p.close(); p.closed('Escape closes it')
    p.has('its front has the text', '{front_text:%s}' % msg('Hello', 'World')); g.shot(p.where + '_front')
    p.use(); p.opened('a click with an empty hand opens it again'); g.tap(UP); g.tap(DOWN); g.tap(DOWN)
    p.write('!'); g.send('mouse 426 428'); g.wait(1); g.send('mdown 0 0'); g.wait(1); g.send('mup 0 0'); g.wait(p.wait)
    p.closed('Done closes it'); p.has('the text went on', '{front_text:%s}' % msg('Hello', 'World!'))
    p.stand(Z + 2); p.use(); p.opened('from behind'); p.write('Back'); p.close()
    p.has('its back has another text, the front is as it was', '{front_text:%s,back_text:%s}' % (msg('Hello', 'World!'), msg('Back'))); g.shot(p.where + '_back')
    p.stand(Z - 2); p.hold('red_dye'); p.use(); p.closed('a dye opens nothing')
    p.has('it dyes', '{front_text:{color:"red"}}'); p.ok('and is used up', g.count('red_dye') == 0, g.inv())
    p.hold('red_dye'); p.use(); p.opened('the same dye again opens it'); p.ok('and stays', g.count('red_dye') == 1, g.inv()); g.shot(p.where + '_red')
    p.write('?'); p.stand(Z - 14); p.closed('too far away it closes'); p.stand(Z - 2)
    # who is put far away by the server may not write there any more when the text comes (SignBlockEntity.clearInvalidPlayerWhoMayEdit)
    p.has('which the server refuses' if p.server else 'with what was written', '{front_text:{messages:["%s","World!","",""],color:"red"}}' % ('Hello' if p.server else 'Hello?'))
    p.me('gamemode adventure @s'); p.hold(''); p.use(); p.closed('nothing opens in adventure mode'); p.me('gamemode survival @s')
    p.use(); p.opened('open once more'); p.me(f'setblock {X} {Y} {Z} minecraft:air'); g.wait(p.wait); p.closed('it closes when the sign is gone')
    p.me(f'setblock {X} {Y} {Z} minecraft:oak_sign[rotation=8]'); p.hold('honeycomb'); p.use(); p.closed('wax opens nothing')
    p.has('it is waxed', '{is_waxed:1b}'); p.use(); p.closed('nor does a waxed sign')
    p.me(f'setblock {X} {Y} {Z} minecraft:air'); p.me(f'setblock {X} {Y + 2} {Z} minecraft:stone')
    p.me(f'setblock {X} {Y + 1} {Z} minecraft:spruce_hanging_sign[rotation=8]'); p.use(y=Y + 1.3); p.opened('one that hangs')
    p.write('One', 'Two', 'Three', 'Four'); g.shot(p.where + '_hanging'); p.close()
    p.has('has its four lines', '{front_text:%s}' % msg('One', 'Two', 'Three', 'Four'), Y + 1); g.shot(p.where + '_hangs')


def main():
    shutil.rmtree(OUT, ignore_errors=True); (OUT / 'home/saves').mkdir(parents=True)
    game = lambda name: Game(str(OUT), str(OUT / 'home/saves/Own'), '--seed', '7', '--radius', '4', '--creative', size=(854, 480), name=name)
    g = game('own'); floor = ['fill 0 148 -12 8 149 8 minecraft:stone', 'fill 0 150 -12 8 156 8 minecraft:air', 'time set noon']
    s = Server(os.environ.get('MP_NAME', 'server')); s.attach()
    try:
        def start(g): g.ready(); g.send('spawning 0'); return Part('own', g, lambda c: (g.send('chat /' + c), g.wait(2)), 4)
        def ground(p):                                      # it is there once its chunks are
            for _ in range(30):
                for c in floor + [f'tp @s {X}.5 {Y} {Z - 2}.5']: p.me(c)
                if p.at(X, Y - 1, Z)[0] == 'stone' and p.at(0, 148, -12)[0] == 'stone' and abs(g.pos()[1] - Y) < .1: break
                g.wait(10)
            g.send('fly 0'); p.ok('the ground is there', p.at(X, Y - 1, Z)[0] == 'stone', (p.at(X, Y - 1, Z), g.pos()))
        p = start(g); ground(p); signs(p)
        g.quit(); g = game('again'); p = start(g); g.wait(20)
        p.has('after a restart the text is still there', '{front_text:{messages:["One","Two","Three","Four"]}}', Y + 1); g.shot('own_again')
        g.send(f'connect 127.0.0.1:{os.environ["MP_PORT"]}')
        while (a := g.readline(90)) != 'connected':
            if a.startswith('not connected'): raise SystemExit('FAIL ' + a)
        p = Part('server', g, s.command, 12); g.wait(20); ground(p); signs(p)
    finally:
        g.kill()
    if not bad: shutil.rmtree(OUT / 'home/saves', ignore_errors=True)
    print('e2e_sign: %d failures' % len(bad)); sys.exit(bool(bad))


main()
