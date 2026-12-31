#!/usr/bin/env python3
"""The local multiplayer server: the prebuilt horizon-server on 127.0.0.1, in offline mode.

  server.py start [--name N] [--seed S] [--mode MODE] [--port P] [--distance D] [-- COMMAND...]
  server.py stop [--name N]
  server.py do [--name N] ACTION [ARGS...]     (server.py do help lists the actions)

Its folder is build/mpserver/<name> (wiped at each start): server/ with server.toml and the world,
server.log, and homes of its own. The supervisor and the game run under sandbox-exec: they may write
only to that folder and the system's temporary folders, may not read the Minecraft launcher's account
files, and reach nothing outside this machine. Web panel, backups and update checks are off.
Python 3.9, standard library only."""
import argparse
import json
import os
import re
import shutil
import signal
import socket as sockets
import subprocess
import sys
import time
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from host import RELEASE, RESOURCES, ROOT, WORK, Failed, alive  # noqa: E402

PROFILE = '''(version 1)
(allow default)
(deny file-write*)
(allow file-write* (subpath "{own}") (subpath "/private/tmp") (subpath "/private/var/folders") (subpath "/dev"))
(deny file-read* (regex #"/minecraft/launcher_[^/]*$"))
(deny network*)
(allow network* (local unix-socket))
(allow network-outbound (remote unix-socket))
(allow network-bind (local ip "localhost:*"))
(allow network-inbound (local ip "localhost:*"))
(allow network-outbound (remote ip "localhost:*"))
(deny network-outbound (literal "/private/var/run/mDNSResponder"))
'''
NUMBER = re.compile(r'(?<![\w.])-?\d+(?:\.\d+)?(?:[eE]-?\d+)?(?=[dfbsL]?\b)')


def free_port():
    with sockets.socket() as s:
        s.bind(('127.0.0.1', 0))
        return s.getsockname()[1]


def children(pid):
    out = subprocess.run(['pgrep', '-P', str(pid)], capture_output=True, text=True).stdout
    return [int(p) for p in out.split()]


class Server:
    def __init__(self, name='server'):
        self.name = name
        self.dir = WORK / name
        self.folder = self.dir / 'server'
        self.control = self.folder / '.horizon/engine.json'
        self.info_file = self.dir / 'server.json'
        self.info = None
        self.floor = None
        self.link = None

    # ---- the game's control endpoint: horizon-server/src/engine.rs, Control
    def ask(self, line, timeout=30):
        if '\n' in line or '\r' in line:
            raise Failed('a request is one line')
        if self.link is None:
            at = json.loads(self.control.read_text())
            sock = sockets.create_connection(('127.0.0.1', at['port']), timeout)
            self.link = sock, sock.makefile('r', encoding='utf-8')
            if self.ask(f'auth {at["token"]}').get('ok') is not True:
                raise Failed('the game refused the control token')
        sock, lines = self.link
        sock.settimeout(timeout)
        try:
            sock.sendall(line.encode() + b'\n')
            reply = lines.readline()
        except OSError as e:
            self.link = None
            raise Failed(f'{line}: {e}')
        if not reply:
            self.link = None
            raise Failed(f'{line}: the game closed the control connection')
        return json.loads(reply)

    def command(self, text):
        """One console command; the lines it printed."""
        reply = self.ask(f'console {text}')
        if 'error' in reply:
            raise Failed(f'{text}: {reply["error"]}')
        return reply['output'] if isinstance(reply.get('output'), list) else [json.dumps(reply)]

    def data(self, what, path=''):
        """`data get`: the SNBT text behind 'has the following ... data: '."""
        out = '\n'.join(self.command(f'data get {what} {path}'.strip()))
        if ' data: ' not in out:
            raise Failed(f'data get {what} {path}: {out[:300]}')
        return out.split(' data: ', 1)[1]

    def numbers(self, what, path):
        return [float(n) for n in NUMBER.findall(self.data(what, path))]

    def ticks(self):
        return int(re.findall(r'\d+', self.command('time query gametime')[-1])[-1])

    def wait(self, ticks):
        """Until the world is this many ticks older."""
        end, limit = self.ticks() + int(ticks), time.time() + 20 + int(ticks) / 5
        while self.ticks() < end:
            if time.time() > limit:
                raise Failed(f'{ticks} ticks did not pass')
            time.sleep(0.02)

    def is_block(self, pos, block):
        """`execute if block`: the server's own word on what stands there."""
        x, y, z = pos
        out = ' '.join(self.command(f'execute if block {x} {y} {z} {block}'))
        if 'passed' not in out and 'failed' not in out:
            raise Failed(f'execute if block {pos} {block}: {out}')
        return 'passed' in out

    def player(self, name):
        """What the server has for a player, by `data get entity`."""
        return {'position': self.numbers(f'entity {name}', 'Pos'), 'rotation': self.numbers(f'entity {name}', 'Rotation'),
                'health': self.numbers(f'entity {name}', 'Health')[0],
                'food': int(self.numbers(f'entity {name}', 'foodLevel')[0]),
                'game_mode': int(self.numbers(f'entity {name}', 'playerGameType')[0])}

    def online(self):
        return [p['name'] for p in self.ask('server-status')['players']]

    def entities(self, kind, limit=8, more=''):
        """Every entity of a type: where the server has it. `more` narrows the selector."""
        found = []
        out = self.command(f'execute as @e[type={kind},limit={limit}{more}] run data get entity @s Pos')
        for line in out:
            if ' data: ' in line:
                found.append({'type': kind, 'position': [float(n) for n in NUMBER.findall(line.split(' data: ', 1)[1])]})
        return found

    def log(self):
        return (self.dir / 'server.log').read_text(errors='replace')

    # ---- start and stop
    def env(self):
        # Nothing of the caller's own Horizon (home, session files, account lists) reaches the server.
        env = {k: v for k, v in os.environ.items() if not k.startswith(('HORIZON_', 'XDG_'))}
        for key, folder in (('HOME', 'user'), ('HORIZON_HOME', 'home'), ('HORIZON_LAUNCHER_HOME', 'launcher'),
                            ('XDG_DATA_HOME', 'data'), ('XDG_CONFIG_HOME', 'config')):
            env[key] = str(self.dir / folder)
        env.update(HORIZON_NO_AUDIO='1', HORIZON_LAUNCHER_NO_SELF_UPDATE='1', HORIZON_NO_UPDATE_CHECK='1')
        return env

    def tool(self, *words):
        """horizon-server in this folder, under the sandbox."""
        r = subprocess.run(['sandbox-exec', '-f', str(self.dir / 'sandbox.sb'), str(RELEASE / 'horizon-server'),
                            '--dir', str(self.folder), *map(str, words)], cwd=self.dir, env=self.env(),
                           stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=60)
        if r.returncode:
            raise Failed(f'horizon-server {" ".join(map(str, words))}: {(r.stderr or r.stdout).strip()}')
        return r.stdout

    def start(self, seed=5, mode='survival', port=0, distance=6, detach=False):
        if self.info_file.exists() and alive(json.loads(self.info_file.read_text())['pid']):
            raise Failed(f'{self.name} is already running; stop it first')
        if not (RESOURCES / 'horizon-resources.json').is_file():
            raise Failed(f'no prepared Horizon in {RELEASE}')
        port = port or free_port()
        with sockets.socket() as s:
            s.setsockopt(sockets.SOL_SOCKET, sockets.SO_REUSEADDR, 1)
            try:
                s.bind(('127.0.0.1', port))
            except OSError as e:
                raise Failed(f'port {port}: {e}')
        shutil.rmtree(self.dir, ignore_errors=True)
        for sub in ('user', 'home', 'launcher', 'data', 'config', 'server'):
            (self.dir / sub).mkdir(parents=True)
        (self.dir / 'sandbox.sb').write_text(PROFILE.format(own=self.dir.resolve()))
        # Mojang's server EULA (aka.ms/MinecraftEULA) is yours to accept: MC_EULA=1 says that you have.
        self.tool('init', *(['--eula'] if os.environ.get('MC_EULA') == '1' else []), '--offline', '--no-whitelist', '--world', 'world', '--seed', seed,
                  '--port', port, '--yes')
        self.tool('config', 'set', 'server.bind=127.0.0.1', f'server.view_distance={distance}',
                  f'server.simulation_distance={distance}', f'world.game_mode={mode}', 'world.difficulty=normal',
                  f'engine.resources={RESOURCES}', 'engine.restart_on_crash=false', 'backups.every=0', 'panel.bind=',
                  'properties.spawn-protection=0', 'properties.pause-when-empty-seconds=-1')
        began = time.time()
        with open(self.dir / 'server.log', 'wb') as log:
            child = subprocess.Popen(['sandbox-exec', '-f', str(self.dir / 'sandbox.sb'),
                                      str(RELEASE / 'horizon-server'), '--dir', str(self.folder), 'run'],
                                     cwd=self.dir, env=self.env(), stdin=subprocess.DEVNULL, stdout=log,
                                     stderr=subprocess.STDOUT, start_new_session=detach)
        self.info = {'pid': child.pid, 'port': port, 'control': str(self.control)}
        self.info_file.write_text(json.dumps(self.info))
        try:
            while True:
                if child.poll() is not None:
                    raise Failed(f'the server ended with {child.returncode}:\n{self.log()[-3000:]}')
                if time.time() - began > 240:
                    raise Failed(f'the server is not up after 240 s:\n{self.log()[-3000:]}')
                try:
                    if 'players' in self.ask('server-status'):
                        break
                except (Failed, OSError, ValueError, KeyError):
                    self.link = None
                time.sleep(0.2)
            for line in ('gamerule spawn_mobs false', 'gamerule respawn_radius 0', 'gamerule advance_weather false',
                         'gamerule advance_time false', 'time set noon'):
                self.command(line)
            self.arena()
            with sockets.create_connection(('127.0.0.1', port), 10):
                pass
        except BaseException:
            self.stop()
            raise
        self.info.update(engine_pids=children(child.pid), seed=seed, mode=mode, distance=distance, arena=self.floor,
                         started_in_s=round(time.time() - began, 1))
        self.info_file.write_text(json.dumps(self.info) + '\n')
        return self.info

    def arena(self):
        """A stone floor of 25 x 25 at (8, 8) with free air above, the world spawn on its middle."""
        x, z = 8, 8
        self.command(f'forceload add {x - 16} {z - 16} {x + 16} {z + 16}')
        mark = 'type=minecraft:marker,tag=mpserver,limit=1'
        end = time.time() + 60
        while True:
            self.command(f'execute positioned {x} 0 {z} positioned over motion_blocking run '
                         'summon minecraft:marker ~ ~ ~ {Tags:["mpserver"]}')
            try:
                y = int(self.numbers(f'entity @e[{mark}]', 'Pos')[1])
                break
            except Failed:
                if time.time() > end:
                    raise
                time.sleep(0.5)
        self.command('kill @e[type=minecraft:marker,tag=mpserver]')
        self.floor = [x, y, z]
        jobs = ((y - 1, y - 1, 'stone'), (y, y + 7, 'air'))
        for low, high, block in jobs:
            self.command(f'fill {x - 12} {low} {z - 12} {x + 12} {high} {z + 12} minecraft:{block}')
        for cx in (x - 12, x + 12):
            for cz in (z - 12, z + 12):
                if not self.is_block((cx, y - 1, cz), 'minecraft:stone'):
                    raise Failed(f'the floor is not there: {self.log()[-1500:]}')
        self.command(f'setworldspawn {x} {y} {z}')
        self.wait(5)
        self.command('kill @e[type=minecraft:item]')

    def attach(self):
        if not self.info_file.exists():
            raise Failed(f'no server called {self.name}; start one first')
        self.info = json.loads(self.info_file.read_text())
        self.floor = self.info.get('arena')
        return self.info

    def stop(self):
        """TERM to the supervisor, which saves and stops the game; KILL if one stays. Returns how it ended."""
        if self.info is None:
            if not self.info_file.exists():
                return 'not running'
            self.attach()
        self.link = None
        pid = self.info['pid']
        if 'horizon' not in alive(pid) and 'sandbox' not in alive(pid):
            left, how = [p for p in self.info.get('engine_pids', []) if 'horizon' in alive(p)], 'was gone'
        else:
            left, how = [*children(pid), pid], 'stopped'
            os.kill(pid, signal.SIGTERM)
            end = time.time() + 40
            while any(map(alive, left)) and time.time() < end:
                try:
                    os.waitpid(pid, os.WNOHANG)
                except ChildProcessError:
                    pass
                time.sleep(0.1)
        for p in left:
            if 'horizon' in alive(p):
                os.kill(p, signal.SIGKILL)
                how = 'killed'
        self.info_file.unlink(missing_ok=True)
        self.info = None
        return how

    # ---- scripted actions
    def act_command(self, *text):
        """command TEXT: any console command, for example: command setblock 8 90 8 stone"""
        return self.command(' '.join(text))

    def act_say(self, *text):
        """say TEXT: a chat line of the server"""
        return self.command('say ' + ' '.join(text))

    def act_zombie(self, x, y, z):
        """zombie X Y Z: summon one by command"""
        self.command(f'summon minecraft:zombie {x} {y} {z} {{PersistenceRequired:1b}}')
        return self.entities('minecraft:zombie')

    def act_item(self, x, y, z, item='minecraft:diamond', count='1'):
        """item X Y Z [ITEM [COUNT]]: an item lying there"""
        self.command(f'summon minecraft:item {x} {y} {z} {{Item:{{id:"{item}",count:{count}}},PickupDelay:10}}')
        return self.items(item)

    def items(self, item):
        """The item entities that hold this item."""
        return self.entities('minecraft:item', more=f',nbt={{Item:{{id:"{item}"}}}}')

    def act_chest(self, x, y, z, *stacks):
        """chest X Y Z [ITEM COUNT...]: put a chest there, filled"""
        self.command(f'setblock {x} {y} {z} minecraft:chest')
        for i in range(0, len(stacks) - 1, 2):
            self.command(f'item replace block {x} {y} {z} container.{i // 2} with {stacks[i]} {stacks[i + 1]}')
        return {'items': self.data(f'block {x} {y} {z}', 'Items')}

    def act_player(self, *steps):
        """player STEP...: a second player called Other joins, does the steps in order and leaves. Steps, each quoted:
             "goto X Y Z" "place X Y Z ITEM" "break X Y Z" "chat TEXT" "drop ITEM" "open X Y Z" "jump" "sneak" "wait SECONDS" """
        from player import Player
        p = Player(self, 'Other')
        try:
            return [{'step': s, 'result': p.step(s)} for s in steps]
        finally:
            p.leave()

    def act_info(self):
        """info: the server's status and players"""
        return {'server': self.info, 'status': self.ask('server-status')}


def main():
    argv = sys.argv[1:]
    command = argv[argv.index('--') + 1:] if '--' in argv else []
    argv = argv[:argv.index('--')] if '--' in argv else argv
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    # The verb is taken off first: argparse's REMAINDER behind it would swallow every option.
    what = argv.pop(0) if argv and argv[0] in ('start', 'stop', 'do') else None
    p.add_argument('--name', default='server')
    p.add_argument('--seed', type=int, default=5)
    p.add_argument('--mode', default='survival', choices=['survival', 'creative', 'adventure', 'spectator'])
    p.add_argument('--port', type=int, default=0)
    p.add_argument('--distance', type=int, default=6)
    if what == 'do':
        p.add_argument('action', nargs=argparse.REMAINDER)
    a = p.parse_args(argv)
    if what is None:
        p.error('start, stop or do?')
    server = Server(a.name)
    if what == 'stop':
        print(f'{a.name}: {server.stop()}')
        return 0
    if what == 'do':
        verbs = {n[4:]: getattr(server, n) for n in dir(server) if n.startswith('act_')}
        if not a.action or a.action[0] not in verbs:
            print('\n'.join(v.__doc__ for v in verbs.values()))
            return 0 if a.action[:1] == ['help'] else 2
        server.attach()
        print(json.dumps(verbs[a.action[0]](*a.action[1:])))
        return 0
    info = server.start(a.seed, a.mode, a.port, a.distance, detach=not command)
    print(f'port={info["port"]}\ncontrol={info["control"]}\npid={info["pid"]}\n'
          f'arena={",".join(map(str, info["arena"]))}', flush=True)
    if not command:
        return 0
    try:
        env = dict(os.environ, MP_PORT=str(info['port']), MP_CONTROL=info['control'], MP_NAME=a.name,
                   MP_ARENA=','.join(map(str, info['arena'])))
        return subprocess.run(command, env=env).returncode
    finally:
        print(f'{a.name}: {server.stop()}', flush=True)


if __name__ == '__main__':
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(143))
    try:
        sys.exit(main())
    except Failed as e:
        sys.exit(f'mpserver: {e}')
