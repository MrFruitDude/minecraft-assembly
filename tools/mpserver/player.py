"""A visible second player: joins the local server and walks, places, breaks, chats, drops and opens.

Each step waits until the server itself (its console) confirms it, and returns what the server said.
Used by record.py and by `server.py do player`. Standard library only."""
import math
import time

from host import Failed
from proto import Client, Refused

WALK = 0.2                  # blocks per tick; vanilla walks 4.317 blocks a second, 0.216 a tick


class Player:
    def __init__(self, server, name, **options):
        self.server, self.name = server, name
        self.c = Client(server.info['port'], name, **options)
        try:
            self.c.until('loading the world', lambda: self.c.loaded, 60)
            server.wait(10)
            if name not in server.online():
                raise Refused(f'the server does not list {name}')
        except BaseException:
            self.c.close()
            raise

    def leave(self):
        self.c.close()
        end = time.time() + 10
        while self.name in self.server.online() and time.time() < end:
            time.sleep(0.1)

    def step(self, text):
        verb, *args = text.split(' ')
        if not hasattr(self, 'do_' + verb):
            raise Failed(f'no step called {verb}')
        return getattr(self, 'do_' + verb)(*args)

    def look_at(self, x, y, z):
        px, py, pz = self.c.position
        dx, dy, dz = x - px, y - (py + 1.62), z - pz
        yaw = math.degrees(math.atan2(-dx, dz))
        pitch = -math.degrees(math.atan2(dy, math.hypot(dx, dz)))
        self.c.follow([(*self.c.position, yaw, pitch, True)])

    def settle(self):
        """Until the path is walked and the server has the player at its end."""
        self.c.until('walking', lambda: not self.c.path, 60)
        want = self.c.position
        for _ in range(40):
            got = self.server.player(self.name)['position']
            if math.dist(got, want) < 1e-6:
                return got
            time.sleep(0.05)
        raise Failed(f'{self.name} stands at {want}, the server has {got}')

    def do_goto(self, x, y, z):
        """In a straight line on flat ground."""
        px, py, pz = self.c.position
        x, y, z = float(x), float(y), float(z)
        far = math.hypot(x - px, z - pz)
        steps = max(1, math.ceil(far / WALK))
        yaw = math.degrees(math.atan2(-(x - px), z - pz)) if far else self.c.rotation[0]
        self.c.follow([(px + (x - px) * i / steps, y, pz + (z - pz) * i / steps, yaw, 0.0, True)
                       for i in range(1, steps + 1)])
        return {'position': self.settle()}

    def do_jump(self):
        """Vanilla's jump: 0.42 up, then gravity 0.08 and drag 0.98 each tick."""
        x, floor, z = self.c.position
        y, v, path = floor, 0.42, []
        while True:
            y += v
            v = (v - 0.08) * 0.98
            if y <= floor:
                break
            path.append((x, y, z, *self.c.rotation, False))
        path.append((x, floor, z, *self.c.rotation, True))
        self.c.follow(path)
        return {'top': max(p[1] for p in path), 'position': self.settle()}

    def do_sneak(self, seconds='1'):
        self.c.input(32)
        self.server.wait(4)
        time.sleep(float(seconds))
        self.c.input(0)
        self.server.wait(4)

    def hold(self, item, count=16):
        self.server.command(f'item replace entity {self.name} weapon.mainhand with {item} {count}')
        self.server.wait(4)

    def do_place(self, x, y, z, item='minecraft:stone'):
        """On top of the block below."""
        pos = [int(x), int(y), int(z)]
        self.hold(item)
        if not self.server.is_block(pos, 'minecraft:air'):
            raise Failed(f'{pos} is not free')
        self.look_at(pos[0] + .5, pos[1], pos[2] + .5)
        self.settle()
        self.c.use_block([pos[0], pos[1] - 1, pos[2]])
        self.c.punch()
        self.server.wait(4)
        if not self.server.is_block(pos, item):
            raise Failed(f'{item} was not placed at {pos}')
        return {'pos': pos, 'after': item}

    def do_break(self, x, y, z, seconds='1.5'):
        """Mined by hand: start, swing, stop once it is through (dirt takes 0.75 s)."""
        pos = [int(x), int(y), int(z)]
        self.server.command(f'item replace entity {self.name} weapon.mainhand with minecraft:air')
        self.look_at(pos[0] + .5, pos[1] + .5, pos[2] + .5)
        self.settle()
        self.c.dig(0, pos)
        end = time.time() + float(seconds)
        while time.time() < end:
            self.c.punch()
            time.sleep(0.25)
        self.c.dig(3, pos)
        self.server.wait(4)
        if not self.server.is_block(pos, 'minecraft:air'):
            raise Failed(f'{pos} was not broken')
        return {'pos': pos, 'after': 'minecraft:air'}

    def do_chat(self, *words):
        text = ' '.join(words)
        self.c.chat(text)
        end = time.time() + 5
        while time.time() < end:
            for line in self.server.log().splitlines():
                if text in line and self.name in line:
                    return {'text': text, 'server_log': line}
            time.sleep(0.1)
        raise Failed(f'the server log has no {text!r}')

    def do_drop(self, item='minecraft:diamond'):
        self.hold(item, 3)
        self.c.dig(5, [0, 0, 0])
        self.server.wait(3)
        found = self.server.items(item)
        if not found:
            raise Failed(f'no {item} lies there')
        return {'item': item, 'entities': found}

    def do_open(self, x, y, z, seconds='1'):
        pos = [int(x), int(y), int(z)]
        self.look_at(pos[0] + .5, pos[1] + .5, pos[2] + .5)
        self.settle()
        self.c.use_block(pos)
        self.c.until('the screen', lambda: self.c.container is not None, 10)
        time.sleep(float(seconds))
        self.c.close_container()
        self.server.wait(4)
        return {'pos': pos}

    def do_wait(self, seconds):
        time.sleep(float(seconds))
