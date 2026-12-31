"""A small protocol 779 client in offline mode: joins, answers what a client must answer, keeps every packet.

Packet ids are read from reference/horizon/crates/horizon-protocol/src/ids.rs when it starts. The
layouts below are those of src/packets/{handshake,login,configuration,play}.rs, buf.rs and frame.rs in
the same crate; each writer names its struct. Standard library only."""
import hashlib
import re
import socket
import struct
import threading
import time
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
IDS_RS = ROOT / 'reference/horizon/crates/horizon-protocol/src/ids.rs'
PROTOCOL = 779
# The order of `enum State` in horizon-protocol/src/lib.rs.
HANDSHAKE, STATUS, LOGIN, CONFIGURATION, PLAY = range(5)
STATES = ['handshake', 'status', 'login', 'configuration', 'play']
BRAND = 'mpserver-recorder'


def load_ids():
    """{(state name, direction): [packet names by id]} from the NAMES tables."""
    out, state, direction = {}, None, None
    text = IDS_RS.read_text()
    if f'protocol {PROTOCOL} ' not in text:
        raise SystemExit(f'{IDS_RS} is not for protocol {PROTOCOL}')
    for m in re.finditer(r'pub mod (\w+) \{|NAMES: &\[&str\] = &\[(.*?)\];', text, re.S):
        if m.group(1) in ('clientbound', 'serverbound'):
            direction = m.group(1)
        elif m.group(1):
            state = m.group(1)
        else:
            out[state, direction] = re.findall(r'"([^"]+)"', m.group(2))
    return out


NAMES = load_ids()
CB = {s: {n: i for i, n in enumerate(NAMES.get((s, 'clientbound'), []))} for s in STATES}
SB = {s: {n: i for i, n in enumerate(NAMES.get((s, 'serverbound'), []))} for s in STATES}


def name_of(state, ident, direction='clientbound'):
    names = NAMES.get((STATES[state], direction), [])
    return names[ident] if ident < len(names) else f'unknown_{ident}'


# ---- buf.rs
def varint(v):
    v &= 0xFFFFFFFF
    out = bytearray()
    while v & ~0x7F:
        out.append(v & 0x7F | 0x80)
        v >>= 7
    out.append(v)
    return bytes(out)


def string(s):
    b = s.encode()
    return varint(len(b)) + b


def block_pos(p):
    """pack_block_pos"""
    x, y, z = p
    return struct.pack('>Q', (x & 0x3FFFFFF) << 38 | (z & 0x3FFFFFF) << 12 | y & 0xFFF)


class Reader:
    def __init__(self, data, pos=0):
        self.data, self.pos = data, pos

    def take(self, n):
        if self.pos + n > len(self.data):
            raise ValueError(f'needed {n} bytes, {len(self.data) - self.pos} left')
        self.pos += n
        return self.data[self.pos - n:self.pos]

    def f(self, fmt):
        v = struct.unpack('>' + fmt, self.take(struct.calcsize('>' + fmt)))
        return v[0] if len(v) == 1 else v

    def varint(self):
        v = 0
        for i in range(5):
            b = self.take(1)[0]
            v |= (b & 0x7F) << 7 * i
            if not b & 0x80:
                v &= 0xFFFFFFFF
                return v - (1 << 32) if v >> 31 else v
        raise ValueError('VarInt too big')

    def string(self):
        return self.take(self.varint()).decode('utf-8', 'replace')

    def block_pos(self):
        """unpack_block_pos"""
        v = self.f('q')
        z = (v >> 12) & 0x3FFFFFF
        y = v & 0xFFF
        return [v >> 38, y - 4096 if y >> 11 else y, z - (1 << 26) if z >> 25 else z]


def offline_uuid(name):
    """crypto.rs offline_uuid"""
    h = bytearray(hashlib.md5(f'OfflinePlayer:{name}'.encode()).digest())
    h[6] = h[6] & 0x0F | 0x30
    h[8] = h[8] & 0x3F | 0x80
    return bytes(h)


class Refused(Exception):
    pass


class Client:
    """One connection. A reader thread answers and records; a tick thread sends what a client sends each tick."""

    def __init__(self, port, name, known_packs=True, view_distance=6):
        self.name, self.port = name, port
        self.known_packs, self.view_distance = known_packs, view_distance
        self.received, self.sent = [], []   # (ms, state, id, body)
        self.wire = bytearray()             # the server's bytes as they came
        self.state = LOGIN
        self.threshold = None
        self.lock = threading.RLock()
        self.changed = threading.Condition(self.lock)
        self.position = None
        self.rotation = (0.0, 0.0)
        self.health = None
        self.entity_id = None
        self.chunks = set()
        self.loaded = False
        self.container = None
        self.sequence = 0
        self.path = []                      # (x, y, z, yaw, pitch, on ground), one a tick
        self.error = None
        self.closed = False
        self.sock = socket.create_connection(('127.0.0.1', port), 10)
        self.sock.settimeout(40)
        self.sock.setsockopt(socket.IPPROTO_TCP, socket.TCP_NODELAY, 1)
        self.start = time.monotonic()
        # handshake.rs Intention, then login.rs ServerHello.
        self.send(HANDSHAKE, 'intention', varint(PROTOCOL) + string('127.0.0.1') + struct.pack('>H', port) + varint(2))
        self.send(LOGIN, 'hello', string(name) + offline_uuid(name))
        threading.Thread(target=self._read, daemon=True).start()
        threading.Thread(target=self._tick, daemon=True).start()

    # ---- frame.rs
    def send(self, state, packet, payload=b''):
        ident = SB[STATES[state]][packet]
        body = varint(ident) + payload
        with self.lock:
            if self.closed:
                return
            self.sent.append((self.ms(), state, ident, payload))
            if self.threshold is not None:
                body = varint(0) + body if len(body) < self.threshold else varint(len(body)) + zlib.compress(body, 2)
            self.sock.sendall(varint(len(body)) + body)

    def ms(self):
        return int((time.monotonic() - self.start) * 1000)

    def _exact(self, n):
        out = b''
        while len(out) < n:
            part = self.sock.recv(n - len(out))
            if not part:
                raise EOFError('the server closed the connection')
            out += part
        self.wire += out
        return out

    def _frame(self):
        size = shift = 0
        while True:
            b = self._exact(1)[0]
            size |= (b & 0x7F) << shift
            if not b & 0x80:
                break
            shift += 7
            if shift > 14:
                raise ValueError('length wider than 21 bits')
        data = self._exact(size)
        if self.threshold is not None:
            r = Reader(data)
            full = r.varint()
            data = data[r.pos:]
            if full:
                data = zlib.decompress(data)
                if len(data) != full:
                    raise ValueError('wrong uncompressed length')
        return data

    def _read(self):
        try:
            while True:
                data = self._frame()
                r = Reader(data)
                ident = r.varint()
                with self.lock:
                    self.received.append((self.ms(), self.state, ident, data[r.pos:]))
                    self._handle(name_of(self.state, ident), Reader(data, r.pos))
                    self.changed.notify_all()
        except (OSError, EOFError, ValueError, Refused) as e:
            with self.lock:
                if not self.closed:
                    self.error = f'{type(e).__name__}: {e}'
                self.closed = True
                self.changed.notify_all()

    # ---- the answers
    def _handle(self, name, r):
        if self.state == LOGIN:
            self._login(name, r)
        elif self.state == CONFIGURATION:
            self._configuration(name, r)
        else:
            self._play(name, r)

    def _login(self, name, r):
        if name == 'login_disconnect':
            raise Refused(r.string())
        if name == 'key':
            raise Refused('the host asks for an account (online mode); this client has none and stops here')
        if name == 'setup_compression':
            self.pending_threshold = r.varint()
        elif name == 'login_finished':
            options = r.data[-1]            # LoginFinished: profile, session, options (UByte, last)
            self.send(LOGIN, 'login_acknowledged')
            if options & 2:                 # crypto/session.rs OPTION_COMPRESSION
                self.threshold = self.pending_threshold
            self.state = CONFIGURATION
            self.send(CONFIGURATION, 'custom_payload', string('minecraft:brand') + string(BRAND))
            self.send(CONFIGURATION, 'client_information', self.information())
        elif name == 'custom_query':
            self.send(LOGIN, 'custom_query_answer', varint(r.varint()) + b'\0')
        elif name == 'cookie_request':
            self.send(LOGIN, 'cookie_response', string(r.string()) + b'\0')

    def information(self):
        """configuration.rs ClientInformation, with ClientInformation::new's values."""
        return (string('en_us') + struct.pack('>b', self.view_distance) + varint(0) + b'\1' + b'\x7f'
                + varint(1) + b'\0' + b'\1' + varint(0))

    def _common(self, state, name, r):
        if name == 'keep_alive':
            self.send(state, 'keep_alive', r.take(8))
        elif name == 'ping':
            self.send(state, 'pong', r.take(4))
        elif name == 'cookie_request':
            self.send(state, 'cookie_response', string(r.string()) + b'\0')
        elif name == 'resource_pack_push':
            self.send(state, 'resource_pack', r.take(16) + varint(1))     # declined
        elif name == 'disconnect':
            raise Refused(f'disconnected: {r.data[r.pos:]!r}')

    def _configuration(self, name, r):
        self._common(CONFIGURATION, name, r)
        if name == 'select_known_packs':
            # Vanilla answers with the packs it has too: the core pack. None: the server sends every entry whole.
            self.send(CONFIGURATION, 'select_known_packs', r.data[r.pos:] if self.known_packs else varint(0))
        elif name == 'code_of_conduct':
            self.send(CONFIGURATION, 'accept_code_of_conduct')
        elif name == 'finish_configuration':
            self.send(CONFIGURATION, 'finish_configuration')
            self.state = PLAY

    def _play(self, name, r):
        self._common(PLAY, name, r)
        if name == 'login':
            self.entity_id = r.f('i')
        elif name == 'start_configuration':
            self.send(PLAY, 'configuration_acknowledged')
            self.state, self.loaded, self.position = CONFIGURATION, False, None
        elif name == 'chunk_batch_finished':
            self.send(PLAY, 'chunk_batch_received', struct.pack('>f', 20.0))
        elif name == 'level_chunk_with_light':
            self.chunks.add(r.f('ii'))
        elif name == 'forget_level_chunk':
            z, x = r.f('ii')                # buf.rs ChunkPos: x low, z high
            self.chunks.discard((x, z))
        elif name == 'respawn':
            self.chunks.clear()
            self.loaded, self.position = False, None
        elif name == 'set_health':
            self.health = r.f('f')
        elif name == 'player_position':
            # PlayerPosition: teleport, position, delta, yaw, pitch, relatives (X 1, Y 2, Z 4, Y_ROT 8, X_ROT 16)
            ident = r.varint()
            pos = list(r.f('ddd'))
            r.f('ddd')
            turn = list(r.f('ff'))
            rel = r.f('i')
            old = self.position or [0.0] * 3
            pos = [v + old[i] if rel >> i & 1 else v for i, v in enumerate(pos)]
            turn = [v + self.rotation[i] if rel >> 3 + i & 1 else v for i, v in enumerate(turn)]
            self.position, self.rotation, self.path = pos, tuple(turn), []
            self.send(PLAY, 'accept_teleportation', varint(ident) + struct.pack('>dddff', *pos, *turn))
        elif name == 'open_screen':
            self.container = r.varint()
        elif name == 'container_close':
            self.container = None

    def _tick(self):
        """Every 50 ms: loaded once the own chunk is there, the position every 20 ticks, the end of the tick."""
        tick, due = 0, time.monotonic()
        while not self.closed:
            try:
                with self.lock:
                    if self.state == PLAY and self.position:
                        x, y, z = self.position
                        if not self.loaded and (int(x // 16), int(z // 16)) in self.chunks:
                            self.loaded = True
                            self.send(PLAY, 'player_loaded')
                            self.changed.notify_all()
                        if self.loaded and self.path and self.health != 0:
                            *pos, yaw, pitch, ground = self.path.pop(0)
                            self.position, self.rotation = pos, (yaw, pitch)
                            self.send(PLAY, 'move_player_pos_rot', struct.pack('>dddffB', *pos, yaw, pitch, ground))
                            self.changed.notify_all()
                        elif self.loaded and tick % 20 == 0 and self.health != 0:
                            self.send(PLAY, 'move_player_pos', struct.pack('>dddB', x, y, z, 1))
                        self.send(PLAY, 'client_tick_end')
            except OSError:
                return
            tick += 1
            due += 0.05
            time.sleep(max(0.0, due - time.monotonic()))

    # ---- what a scenario does
    def until(self, what, test, seconds=30):
        """Wait until test() holds; the connection must stay open."""
        end = time.monotonic() + seconds
        with self.lock:
            while not test():
                if self.closed:
                    raise Refused(self.error or 'closed')
                left = end - time.monotonic()
                if left <= 0:
                    raise Refused(f'{what} did not happen in {seconds} s')
                self.changed.wait(left)

    def count(self, name, state=PLAY):
        ident = CB[STATES[state]][name]
        with self.lock:
            return sum(1 for p in self.received if p[1] == state and p[2] == ident)

    def use_block(self, pos, face=1):
        """play.rs UseItemOn, with the main hand on the middle of a face (Direction's 3D data value, 1 is up)."""
        self.sequence += 1
        self.send(PLAY, 'use_item_on', varint(0) + block_pos(pos) + varint(face) + struct.pack('>fff', .5, 1.0, .5)
                  + b'\0\0' + varint(self.sequence))

    def follow(self, path):
        """Positions to send, one each tick."""
        with self.lock:
            self.path = list(path)

    def input(self, flags):
        """play.rs PlayerInput: forward 1, backward 2, left 4, right 8, jump 16, shift 32, sprint 64."""
        self.send(PLAY, 'player_input', bytes([flags]))

    def punch(self):
        self.send(PLAY, 'punch')

    def dig(self, action, pos, face=1):
        """play.rs PlayerAction: 0 start, 2 abort, 3 stop destroying, 4 drop all, 5 drop one."""
        self.sequence += 1
        self.send(PLAY, 'player_action', varint(action) + block_pos(pos) + bytes([face]) + varint(self.sequence))

    def chat(self, text):
        """play.rs Chat, unsigned: message, time, salt, no signature, LastSeenUpdate of nothing (checksum 0: unchecked)."""
        self.send(PLAY, 'chat', string(text) + struct.pack('>qq', int(time.time() * 1000), 0) + b'\0'
                  + varint(0) + b'\0\0\0' + b'\0')

    def close_container(self):
        self.send(PLAY, 'container_close', varint(self.container))
        self.container = None

    def respawn(self):
        """play.rs ClientCommand, action 0."""
        self.send(PLAY, 'client_command', varint(0))

    def close(self):
        with self.lock:
            self.closed = True
        try:
            self.sock.shutdown(socket.SHUT_RDWR)
        except OSError:
            pass
        self.sock.close()
