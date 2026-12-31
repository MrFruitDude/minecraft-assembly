"""The game itself (the test build, its own main loop) on a real local server: joins, walks, breaks, places, chats, sees
another player, fights, dies, comes back, leaves to the title and joins again.

    tools/mpserver/start.sh --name game --seed 5 --distance 8 -- python3 -B test/e2e_server.py

Everything stays on 127.0.0.1 and in build/e2e_server by default. E2E_BIN selects the build. E2E_SERVER_ROOT selects the parent of e2e_server."""
import math, os, pathlib, queue, shutil, subprocess, sys, threading, time

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / 'tools/mpserver'))
from server import Server
from e2e_play import require_game_slot

OUT = pathlib.Path(os.environ.get('E2E_SERVER_ROOT') or ROOT / 'build').resolve() / 'e2e_server'
ME = 'Player'
bad = []


def check(what, ok, more=''):
    print(('ok   ' if ok else 'FAIL ') + what + (f'  [{more}]' if more != '' and not ok else ''), flush=True)
    if not ok:
        bad.append(what)


class Game:
    """Plays a script that is written while it runs."""
    def __init__(self):
        pipe = OUT / 'script'
        os.mkfifo(pipe)
        env = dict(os.environ, MCASM_HOME=str(OUT / 'home'))
        self.err = (OUT / 'stderr.txt').open('w')
        game = OUT / 'game'             # a copy: a build may go on meanwhile
        shutil.copy2(os.environ.get('E2E_BIN') or ROOT / 'build/minecraft-asm-harness', game)
        self.p = subprocess.Popen([game, '--offscreen', '854x480', '--script', pipe,
                                   '--world', OUT / 'home/saves/Own', '--seed', '7', '--radius', '8'],
                                  env=env, stdout=subprocess.PIPE, stderr=self.err, text=True, bufsize=1)
        self.w = pipe.open('w', buffering=1)
        self.lines = queue.Queue()
        threading.Thread(target=self.read, daemon=True).start()
        self.n = 0

    def read(self):
        for line in self.p.stdout:
            self.lines.put(line.rstrip('\n'))
        self.lines.put(None)

    def do(self, text, limit=60):
        """Its answer; `screen` marks the end, for every command may print nothing."""
        self.w.write(text + '\nscreen\n')
        out, end = [], time.time() + limit
        while True:
            try:
                line = self.lines.get(timeout=max(0.01, end - time.time()))
            except queue.Empty:
                raise SystemExit(f'FAIL the game does not answer to {text!r}: {out}')
            if line is None:
                raise SystemExit(f'FAIL the game ended with {self.p.wait()} at {text!r}: {out} {(OUT / "stderr.txt").read_text()[-800:]}')
            if line.startswith('screen '):
                self.top = int(line.split()[1])
                return out
            out.append(line)

    def pos(self):
        return [float(v) for v in self.do('pos')[0].split()[1:4]]

    def state(self, x, y, z):
        return self.do(f'state {x} {y} {z}')[0]

    def lookat(self, x, y, z):
        px, py, pz = self.pos()
        dx, dy, dz = x - px, y - py - 1.62, z - pz
        self.do(f'look {math.degrees(math.atan2(-dx, dz)):.3f} {-math.degrees(math.atan2(dy, math.hypot(dx, dz))):.3f}')
        self.do('wait 2')

    def shot(self, name):
        self.do(f'shot {OUT}/{name}.bmp')


def until(limit, test, g=None):
    end = time.time() + limit
    while time.time() < end:
        if test():
            return True
        g.do('wait 2') if g else time.sleep(0.1)
    return False


def main():
    require_game_slot()
    if (ROOT / 'build').resolve() not in OUT.parents or OUT.is_symlink():
        raise SystemExit('Expected a disposable directory under build/')
    shutil.rmtree(OUT, ignore_errors=True)
    (OUT / 'home/saves').mkdir(parents=True)
    s = Server(os.environ.get('MP_NAME', 'server'))
    s.attach()
    ax, ay, az = [int(float(v)) for v in os.environ['MP_ARENA'].split(',')]
    g = Game()
    try:
        g.do('ready')
        g.do('wait 5')
        own = g.pos()
        start = time.time()
        out = g.do(f'connect 127.0.0.1:{os.environ["MP_PORT"]}', 90)
        check('joins from its own world', out[-1:] == ['connected'], out)
        if bad:
            return
        print('     after %.1f s' % (time.time() - start))
        check('the server lists us', ME in s.online(), s.online())
        g.do('sounds')
        s.command(f'gamemode survival {ME}')
        s.command('time set noon')
        s.command(f'tp {ME} {ax + .5} {ay} {az + .5} 0 0')
        check('goes where the server says', until(4, lambda: abs(g.pos()[0] - ax - .5) + abs(g.pos()[2] - az - .5) < .1, g), g.pos())
        g.do('look 0 10')
        g.do('wait 40')
        g.shot('join')

        g.do('input 1')
        g.do('wait 20')
        g.do('input 0')
        g.do('wait 10')
        here, there = g.pos(), s.player(ME)['position']
        check('walks, and the server agrees', here[2] > az + 3 and max(abs(a - b) for a, b in zip(here, there)) < .05, f'{here} {there}')
        s.command(f'tp {ME} {ax + .5} {ay} {az + .5} 0 0')
        g.do('wait 10')

        at = ax + 2, ay, az + 2
        s.command('setblock %d %d %d minecraft:dirt' % at)
        g.do('wait 10')
        g.lookat(at[0] + .5, at[1] + .5, at[2] + .5)
        g.shot('dirt')
        g.do('buttons 1')
        g.do('wait 10')
        g.shot('mining')
        g.do('wait 15')
        g.do('buttons 0')
        check('breaks a block', until(3, lambda: s.is_block(at, 'minecraft:air'), g))
        s.command(f'clear {ME}')
        s.command(f'give {ME} minecraft:stone 5')
        g.do('slot 0')
        g.do('wait 10')
        g.lookat(at[0] + .5, ay, at[2] + .5)
        g.do('buttons 2')
        g.do('wait 1')
        g.do('buttons 0')
        check('places a block', until(3, lambda: s.is_block(at, 'minecraft:stone'), g))
        g.do('wait 5')
        g.shot('placed')

        steps = f'goto {ax - 2} {ay} {az + 5}', 'wait 4', 'chat hello from the other one', 'wait 5'
        def other():
            t = Server(s.name)          # its own connection to the console
            t.attach()
            t.act_player(*steps)
        thread = threading.Thread(target=other)
        thread.start()
        seen = lambda: [l for l in g.do('ents') if 'minecraft:player' in l]
        check('sees another player', until(15, seen, g))
        g.do('wait 60')
        g.lookat(ax - 1.5, ay + 1, az + 5.5)
        g.do('chat hello from assembly')
        check('its chat arrives', until(4, lambda: 'hello from assembly' in s.log(), g))
        g.do('wait 60')
        g.shot('other')
        g.do('hold 48 1')               # Tab: the player list
        g.do('wait 2')
        g.shot('tab')
        g.do('hold 48 0')
        g.do('wait 2')
        g.shot('untab')
        thread.join()
        check('and sees them leave', until(6, lambda: not seen(), g))

        s.command(f'summon minecraft:cow {ax + .5} {ay} {az + 2.5} {{NoAI:1b}}')
        g.do('wait 10')
        g.lookat(ax + .5, ay + .7, az + 2.5)
        g.do('attack')
        g.do('wait 5')
        check('hurts a cow', until(3, lambda: s.numbers('entity @e[type=minecraft:cow,sort=nearest,limit=1]', 'Health')[0] < 10, g))
        g.shot('cow')
        s.command(f'kill {ME}')
        check('dies', until(4, lambda: any(l.endswith('dead 1') for l in g.do('vit')), g))
        g.do('wait 25')
        g.shot('dead')
        g.do('respawn')
        check('and lives again', until(5, lambda: any(l.endswith('dead 0') for l in g.do('vit')), g))
        g.do('wait 10')

        g.do('leave')
        g.do('wait 2')
        check('leaves to the title', g.top in (1, 4), g.top)
        g.shot('left')
        check('the server saw it leave', until(5, lambda: ME not in s.online()))
        for time_ in ('again', 'a third time'):
            out = g.do(f'connect 127.0.0.1:{os.environ["MP_PORT"]}', 90)
            check(f'joins {time_}', out[-1:] == ['connected'], out)
            g.do('wait 10')
            check(f'stays when it joined {time_}', ME in s.online(), s.online())
            g.shot(time_.split()[-1])
            g.do('leave')
            check(f'leaves when it joined {time_}', until(5, lambda: ME not in s.online()))
    finally:
        g.w.close()
        try:
            check('ends well', g.p.wait(20) == 0, g.p.returncode)
        except subprocess.TimeoutExpired:
            g.p.kill()
            check('ends well', False, 'killed')
        err = (OUT / 'stderr.txt').read_text().strip()
        check('nothing on stderr', not err, err[-400:])
        print(f'{len(bad)} failed: {bad}' if bad else 'all passed')


main()
sys.exit(bool(bad))
