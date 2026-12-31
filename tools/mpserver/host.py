#!/usr/bin/env python3
"""The fallback host: the prebuilt Horizon game, offscreen and silent, with a world opened to LAN (server.py is the default).

  host.py start [--name N] [--seed S] [--mode MODE] [--port P] [--distance D] [-- COMMAND...]
  host.py stop [--name N]
  host.py do [--name N] ACTION [ARGS...]     (host.py do help lists the actions)

The host is not signed in, so Horizon itself runs the LAN world in offline mode
(crates/horizon-client/src/lan/mod.rs, OnlineMode::lan). HORIZON_TEST_LOOPBACK=1 binds the port
to 127.0.0.1 and stops the LAN announcement (same file, Lan::bind). The game runs under
sandbox-exec, which refuses writes to the benchmark's folder, reads of the Minecraft launcher's
account files, and any network traffic that is not on this machine.
Python 3.9, standard library only."""
import argparse
import json
import os
import shutil
import signal
import socket as sockets
import subprocess
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
RELEASE = ROOT / 'build/bench/horizon/horizon-macos-arm64'
RESOURCES = RELEASE / '.local/horizon-client/26.4.1'
WORK = ROOT / 'build/mpserver'

PROFILE = '''(version 1)
(allow default)
(deny file-write* (subpath "{bench}"))
(deny file-read* (regex #"/minecraft/launcher_[^/]*$"))
(deny network*)
(allow network* (local unix-socket))
(allow network-outbound (remote unix-socket))
(allow network-bind (local ip "localhost:*"))
(allow network-inbound (local ip "localhost:*"))
(allow network-outbound (remote ip "localhost:*"))
(deny network-outbound (literal "/private/var/run/mDNSResponder"))
'''


class Failed(Exception):
    pass


def alive(pid):
    """The command of a live process, or '' (a zombie counts as gone)."""
    out = subprocess.run(['ps', '-o', 'stat=,comm=', '-p', str(pid)], capture_output=True, text=True).stdout.strip()
    return '' if not out or out.startswith('Z') else out


class Host:
    def __init__(self, name='host'):
        self.name = name
        self.dir = WORK / name
        self.socket = self.dir / 's/c'
        self.info_file = self.dir / 'host.json'
        self.pid = None

    # ---- horizon-ctl
    def env(self):
        # Nothing of the caller's own Horizon (home, session files, account lists) reaches the game.
        env = {k: v for k, v in os.environ.items() if not k.startswith(('HORIZON_', 'XDG_'))}
        for key, folder in (('HORIZON_HOME', 'home'), ('HORIZON_LAUNCHER_HOME', 'launcher'),
                            ('XDG_DATA_HOME', 'data'), ('XDG_CONFIG_HOME', 'config')):
            env[key] = str(self.dir / folder)
        env.update(HORIZON_NO_AUDIO='1', HORIZON_LAUNCHER_NO_SELF_UPDATE='1', HORIZON_TEST_LOOPBACK='1',
                   RUST_MIN_STACK='16777216')
        return env

    def ctl(self, *words, timeout=120, prefix=(), check=True):
        """One horizon-ctl command; its JSON reply. Raises Failed on an error reply."""
        cmd = [*prefix, str(RELEASE / 'horizon-ctl'), '--socket', str(self.socket), *map(str, words)]
        try:
            r = subprocess.run(cmd, cwd=self.dir, env=self.env(), capture_output=True, text=True, timeout=timeout)
        except subprocess.TimeoutExpired:
            raise Failed(f'{words}: no answer in {timeout} s')
        lines = r.stdout.strip().splitlines()
        try:
            reply = json.loads(lines[-1])
        except (IndexError, ValueError):
            reply = {'error': (r.stderr or r.stdout).strip() or f'exit {r.returncode}'}
        if check and (r.returncode or 'error' in reply):
            raise Failed(f'{" ".join(map(str, words))}: {json.dumps(reply)[:1500]}')
        return reply

    def command(self, text):
        return self.ctl('command', text)

    def wait(self, ticks):
        return self.ctl('wait', ticks)

    # ---- start and stop
    def start(self, seed=5, mode='survival', port=0, distance=6):
        if self.info_file.exists() and alive(json.loads(self.info_file.read_text())['pid']):
            raise Failed(f'{self.name} is already running; stop it first')
        if not (RESOURCES / 'horizon-resources.json').is_file():
            raise Failed(f'no prepared Horizon in {RELEASE}')
        if port:
            with sockets.socket() as s:
                s.setsockopt(sockets.SOL_SOCKET, sockets.SO_REUSEADDR, 1)
                try:
                    s.bind(('127.0.0.1', port))
                except OSError as e:
                    raise Failed(f'port {port}: {e}')
        shutil.rmtree(self.dir, ignore_errors=True)
        for sub in ('home', 'launcher', 'data', 'config', 'game', 's'):
            (self.dir / sub).mkdir(parents=True)
        (self.dir / 's').chmod(0o700)
        profile = self.dir / 'sandbox.sb'
        profile.write_text(PROFILE.format(bench=(ROOT / 'build/bench').resolve()))
        began = time.time()
        reply = self.ctl('launch', '--offscreen', '--no-pause', '--name', 'Host', '--game-dir', self.dir / 'game',
                         '--resources', RESOURCES, '--render-distance', distance,
                         prefix=['sandbox-exec', '-f', str(profile)], timeout=330)
        self.pid = reply['pid']
        self.info_file.write_text(json.dumps({'pid': self.pid, 'socket': str(self.socket)}))
        try:
            # A creative world is the one that allows commands; the players' mode is set below.
            self.ctl('open', 'mp', seed, 'creative')
            self.ctl('wait-ready', 240, timeout=260)
            for line in (f'defaultgamemode {mode}', 'gamerule spawn_mobs false', 'gamerule respawn_radius 0',
                         'gamerule advance_weather false', 'difficulty normal', 'time set noon'):
                self.command(line)
            self.arena()
            port = self.ctl('lan', 'open', port)['port']
            with sockets.create_connection(('127.0.0.1', port), 10):
                pass
        except BaseException:
            self.stop()
            raise
        info = {'pid': self.pid, 'port': port, 'socket': str(self.socket), 'seed': seed, 'mode': mode,
                'distance': distance, 'arena': self.floor, 'started_in_s': round(time.time() - began, 1)}
        self.info_file.write_text(json.dumps(info) + '\n')
        return info

    def arena(self):
        """A stone floor of 25 x 25 with free air above, the world spawn on its middle, the host 4 blocks west."""
        x, y, z = (int(v // 1) for v in self.position())
        self.floor = [x, y, z]
        self.command(f'fill {x - 12} {y - 1} {z - 12} {x + 12} {y - 1} {z + 12} minecraft:stone')
        self.command(f'fill {x - 12} {y} {z - 12} {x + 12} {y + 7} {z + 12} minecraft:air')
        self.command(f'setworldspawn {x} {y} {z}')
        self.command(f'tp @s {x - 3.5} {y} {z + 0.5} -90 0')
        self.wait(20)
        self.command('kill @e[type=minecraft:item]')

    def attach(self):
        if not self.info_file.exists():
            raise Failed(f'no host called {self.name}; start one first')
        info = json.loads(self.info_file.read_text())
        self.pid, self.floor = info['pid'], info.get('arena')
        return info

    def stop(self):
        """Save and quit; TERM, then KILL if it does not leave. Returns how it ended."""
        if self.pid is None:
            if not self.info_file.exists():
                return 'not running'
            self.pid = json.loads(self.info_file.read_text())['pid']
        how = 'was gone'
        if 'horizon' in alive(self.pid):
            how = 'quit'
            try:
                self.ctl('quit', timeout=20, check=False)
            except Failed:
                pass
            for step, sig in (('quit', None), ('terminated', signal.SIGTERM), ('killed', signal.SIGKILL)):
                if sig and 'horizon' in alive(self.pid):
                    os.kill(self.pid, sig)
                    how = step
                end = time.time() + 20
                while alive(self.pid) and time.time() < end:
                    time.sleep(0.1)
                if not alive(self.pid):
                    break
            else:
                raise Failed(f'process {self.pid} is still there')
        self.info_file.unlink(missing_ok=True)
        self.pid = None
        return how

    # ---- scripted actions
    def position(self):
        return self.ctl('state')['player']['position']

    def block(self, x, y, z):
        return self.ctl('block', x, y, z)

    def guest(self, name):
        """The server's own record of a guest (`lan status`), or None."""
        return next((g for g in self.ctl('lan', 'status').get('guests', []) if g['name'] == name), None)

    def act_move(self, direction='forward', seconds='1'):
        """move forward|back|left|right SECONDS"""
        self.ctl('move', direction, seconds)
        return {'position': self.position()}

    def act_goto(self, x, y, z):
        """goto X Y Z: walk there"""
        self.ctl('goto', x, y, z, '--direct')
        return {'position': self.position()}

    def act_place(self, x, y, z, item='minecraft:stone'):
        """place X Y Z [ITEM]: put ITEM in the hand and place it"""
        self.command(f'item replace entity @s weapon.mainhand with {item} 16')
        self.wait(4)
        before = self.block(x, y, z)['state']
        self.ctl('place', x, y, z)
        self.wait(4)
        return {'pos': [int(x), int(y), int(z)], 'before': before, 'after': self.block(x, y, z)['state']}

    def act_break(self, x, y, z):
        """break X Y Z: mine it by hand"""
        before = self.block(x, y, z)['state']
        self.ctl('break', x, y, z)
        self.wait(4)
        return {'pos': [int(x), int(y), int(z)], 'before': before, 'after': self.block(x, y, z)['state']}

    def act_chat(self, *text):
        """chat TEXT"""
        self.ctl('chat', *text)
        self.wait(4)
        return self.ctl('chat-log', 3)

    def act_drop(self, item='minecraft:diamond'):
        """drop [ITEM]: hold ITEM and throw one"""
        self.command(f'item replace entity @s weapon.mainhand with {item} 3')
        self.wait(4)
        self.ctl('drop')
        self.wait(4)
        return self.ctl('entities', 24, 'minecraft:item')

    def act_chest(self, x, y, z, *stacks):
        """chest X Y Z [ITEM COUNT...]: put a chest there, filled"""
        self.command(f'setblock {x} {y} {z} minecraft:chest')
        self.wait(2)
        for i in range(0, len(stacks) - 1, 2):
            self.command(f'item replace block {x} {y} {z} container.{i // 2} with {stacks[i]} {stacks[i + 1]}')
        self.wait(2)
        return {'block': self.block(x, y, z)['state'], 'container': self.ctl('container', x, y, z)}

    def act_open(self, x, y, z):
        """open X Y Z: the host opens the chest, looks for a second and closes it"""
        self.ctl('interact', x, y, z)
        self.wait(20)
        screen = self.ctl('menu')
        self.ctl('close')
        return screen

    def act_zombie(self, x, y, z):
        """zombie X Y Z: summon one by command"""
        self.command(f'summon minecraft:zombie {x} {y} {z}')
        self.wait(2)
        return self.ctl('entities', 32, 'minecraft:zombie')

    def act_command(self, *text):
        """command TEXT: any command"""
        return self.command(' '.join(text))

    def act_ctl(self, *words):
        """ctl WORDS: any horizon-ctl command"""
        return self.ctl(*words)

    def act_info(self):
        """info: the host's state and what the server knows about the guests"""
        return {'state': self.ctl('state'), 'lan': self.ctl('lan', 'status')}


def main():
    argv = sys.argv[1:]
    command = argv[argv.index('--') + 1:] if '--' in argv else []
    argv = argv[:argv.index('--')] if '--' in argv else argv
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    # The verb is taken off first: argparse's REMAINDER behind it would swallow every option.
    what = argv.pop(0) if argv and argv[0] in ('start', 'stop', 'do') else None
    p.add_argument('--name', default='host')
    p.add_argument('--seed', type=int, default=5)
    p.add_argument('--mode', default='survival', choices=['survival', 'creative', 'adventure', 'spectator'])
    p.add_argument('--port', type=int, default=0)
    p.add_argument('--distance', type=int, default=6)
    if what == 'do':
        p.add_argument('action', nargs=argparse.REMAINDER)
    a = p.parse_args(argv)
    if what is None:
        p.error('start, stop or do?')
    host = Host(a.name)
    if what == 'stop':
        print(f'{a.name}: {host.stop()}')
        return 0
    if what == 'do':
        verbs = {n[4:]: getattr(host, n) for n in dir(host) if n.startswith('act_')}
        if not a.action or a.action[0] not in verbs:
            print('\n'.join(v.__doc__ for v in verbs.values()))
            return 0 if a.action[:1] == ['help'] else 2
        host.attach()
        print(json.dumps(verbs[a.action[0]](*a.action[1:])))
        return 0
    info = host.start(a.seed, a.mode, a.port, a.distance)
    print(f'port={info["port"]}\nsocket={info["socket"]}\npid={info["pid"]}\narena={",".join(map(str, info["arena"]))}',
          flush=True)
    if not command:
        return 0
    try:
        env = dict(os.environ, MP_PORT=str(info['port']), MP_SOCKET=info['socket'], MP_NAME=a.name,
                   MP_ARENA=','.join(map(str, info['arena'])))
        return subprocess.run(command, env=env).returncode
    finally:
        print(f'{a.name}: {host.stop()}')


if __name__ == '__main__':
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(143))
    try:
        sys.exit(main())
    except Failed as e:
        sys.exit(f'mpserver: {e}')
