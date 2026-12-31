"""Spawners, trial spawners and vaults of a real local Horizon server, seen by this client: they turn and burn by the data the server
sends (src/trial.s _trial_client_tick, src/remote.s). Judged by pictures: what moves in the middle of the view between two ticks.

    E2E_BIN=... tools/mpserver/start.sh --name trialremote --seed 5 --distance 6 -- python3 -B test/e2e_trial_remote.py

Everything stays on 127.0.0.1 and in build/e2e_trial_remote."""
import os, pathlib, shutil, sys, time

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path[:0] = [str(ROOT / 'tools/mpserver'), str(ROOT / 'test')]
from server import Server
from e2e_play import Game

OUT = ROOT / 'build/e2e_trial_remote'
ME, W, H = 'Player', 854, 480
bad = []


def check(what, ok, more=''):
    print(('ok   ' if ok else 'FAIL ') + what + ('' if ok else f'   seen: {more}'), flush=True)
    if not ok: bad.append(what)


def moved(a, b, r=90):
    """pixels that differ clearly in the middle"""
    w, h, p = a; q = b[2]; n = len(p) // (w * h); k = w / W; r = int(r * k); m = 0
    for y in range(h // 2 - r, h // 2 + r, 2):
        for x in range(w // 2 - r, w // 2 + r, 2):
            i = (y * w + x) * n
            m += sum(abs(p[i + c] - q[i + c]) for c in range(3)) > 40
    return m


shutil.rmtree(OUT, ignore_errors=True); (OUT / 'home/saves').mkdir(parents=True)
s = Server(os.environ.get('MP_NAME', 'server')); s.attach()
g, t0 = Game(str(OUT), str(OUT / 'home/saves/Own'), '--seed', '7', '--radius', '5', size=(W, H)), time.time()
try:
    g.ready(); g.wait(5); g.send(f'connect 127.0.0.1:{os.environ["MP_PORT"]}')
    while (a := g.readline(90)) != 'connected':
        if a.startswith('not connected'): raise SystemExit('FAIL ' + a)
    g.wait(20)
    for c in ('fill -4 149 -4 12 149 12 stone', 'fill -4 150 -4 12 156 12 air', 'gamerule spawn_mobs false', 'time set noon', f'gamemode creative {ME}'): s.command(c)

    def see(name, block, far=False):
        s.command('setblock 4 151 4 air'); g.wait(5)
        a = s.command('setblock 4 151 4 ' + block)
        s.command(f'tp {ME} 4.5 150 {-20 if far else 2.2} 0 0'); g.wait(25)
        g.aim(4.5, 151.5, 4.5); g.wait(10)
        one = g.shot(name + '_1'); g.wait(5); two = g.shot(name + '_2')
        n = moved(one, two); print('     ', name, n, 'pixels', '' if a is None else str(a)[:70]); return n

    still = see('empty', 'spawner{SpawnPotentials:[]}')
    check('a spawner without a mob is still', still < 20, still)
    n = see('spawner', 'spawner{Delay:32000,SpawnData:{entity:{id:"minecraft:pig"}}}')
    check('the pig in a spawner turns', n > 60, n)
    n = see('trial', 'trial_spawner[trial_spawner_state=waiting_for_players]{spawn_data:{entity:{id:"minecraft:zombie"}}}')
    check('the zombie in a trial spawner turns', n > 60, n)
    # from its side: the lock in the middle of its front hides the item
    n = see('vault', 'vault[vault_state=active,facing=east]{shared_data:{display_item:{id:"minecraft:diamond_sword",count:1}}}')
    check('the item in a vault turns', n > 60, n)
    check('nothing has spawned here', not g.ents('pig') and not g.ents('zombie'), g.ents())
    s.command('setblock 4 151 4 air'); g.wait(40)
    err = (OUT / 'Own.err').read_text(); check('nothing on stderr', not err.strip(), err[-300:])
finally:
    g.kill()
print('e2e_trial_remote: %d failures, %.0f s' % (len(bad), time.time() - t0))
sys.exit(bool(bad))
