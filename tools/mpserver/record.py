#!/usr/bin/env python3
"""Records real server traffic from the local horizon-server.

  record.py [--sessions stand,chest,...] [--seed S] [--attach NAME] [--out DIR]

Starts its own server (server.py) and stops it at the end, or uses a running one with --attach.
Per session, in build/fixtures2:
  session_<name>.bin        every clientbound packet: {u32 state, u32 id, u32 length, bytes}, little-endian,
                            state 2 login, 3 configuration, 4 play; bytes are the body after the id, inflated
  session_<name>.txt        the index: number, file offset of the record, ms since connecting, state, id, name, length
  session_<name>.json       the expected facts, all from the server's console and log
  session_<name>.sent.bin   what this client sent, in the same record format
  session_<name>.wire       the server's TCP bytes as they came (frames, compressed)"""
import argparse
import json
import signal
import struct
import sys
import time
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from host import ROOT, Failed  # noqa: E402
from player import Player  # noqa: E402
from proto import STATES, Refused, name_of, offline_uuid  # noqa: E402
from server import Server  # noqa: E402


def quiet(server):
    """Remove the animals and monsters the world came with, so that only the scenario's own entities act."""
    server.command('kill @e[type=!minecraft:player]')
    server.wait(25)                       # a dead mob stays for 20 ticks
    server.command('kill @e[type=minecraft:item]')          # what chest minecarts spilled
    server.wait(2)


def stand(server, p, facts):
    time.sleep(20)


def full_registries(server, p, facts):
    time.sleep(2)


def other_player(server, p, facts):
    """Another client walks, jumps, sneaks, places, breaks, chats, drops and leaves; both are recorded."""
    x, y, z = server.floor
    quiet(server)
    o = Player(server, 'RecOther')
    try:
        facts['other'] = {'name': 'RecOther', 'uuid': offline_uuid('RecOther').hex(),
                          'joined_at': server.player('RecOther')['position']}
        path = facts['other_path'] = []
        for to in ((x + 3.5, y, z + 0.5), (x + 3.5, y, z + 3.5), (x + 0.5, y, z + 3.5)):
            path.append(o.do_goto(*to)['position'])
        facts['other_jump'] = o.do_jump()
        o.do_sneak()
        blocks = facts['blocks_changed'] = []
        blocks.append(dict(o.do_place(x - 1, y, z + 5, 'minecraft:dirt'), by='place'))
        blocks.append(dict(o.do_place(x + 1, y, z + 5, 'minecraft:oak_planks'), by='place'))
        blocks.append(dict(o.do_break(x - 1, y, z + 5), by='break'))
        # One command that changes many blocks of a section at once.
        low, high = [x + 6, y, z + 4], [x + 8, y + 1, z + 6]
        server.command(f'fill {low[0]} {low[1]} {low[2]} {high[0]} {high[1]} {high[2]} minecraft:glass')
        server.wait(4)
        if not server.is_block(low, 'minecraft:glass') or not server.is_block(high, 'minecraft:glass'):
            raise Failed('the glass was not filled')
        blocks.append({'from': low, 'to': high, 'after': 'minecraft:glass', 'by': 'fill'})
        facts['chat'] = [o.do_chat('hello from the other player')]
        server.command('say hello from the server')
        facts['chat'].append({'text': 'hello from the server'})
        facts['dropped'] = o.do_drop('minecraft:diamond')
        facts['other_end'] = server.player('RecOther')
        server.wait(10)
    finally:
        o.leave()
        facts['_other'] = o.c
    server.wait(10)
    server.command(f'fill {x - 2} {y} {z + 4} {x + 8} {y + 1} {z + 6} minecraft:air')
    server.command('kill @e[type=minecraft:item]')


def zombie_item(server, p, facts):
    x, y, z = server.floor
    quiet(server)
    server.command('time set midnight')
    at = [x + 9.5, y, z + 0.5]
    facts['zombie_summoned_at'] = at
    facts['zombie_at_start'] = server.act_zombie(*at)
    facts['item_summoned_at'] = [x - 4.5, y, z + 0.5]
    facts['item_at_start'] = server.act_item(x - 4.5, y, z + 0.5, 'minecraft:diamond', 2)
    server.wait(30)
    facts['zombie_later'] = server.entities('minecraft:zombie')
    facts['item_later'] = server.items('minecraft:diamond')
    server.command('kill @e[type=minecraft:zombie]')
    # An item at the client's feet, which it picks up.
    server.act_item(x + 1.2, y, z + 0.5, 'minecraft:apple', 3)
    server.wait(40)
    inventory = server.data(f'entity {p.name}', 'Inventory')
    if 'minecraft:apple' not in inventory:
        raise Failed(f'the apple was not picked up: {inventory}')
    facts['item_picked_up'] = {'item': 'minecraft:apple', 'count': 3, 'inventory': inventory}
    server.command('kill @e[type=minecraft:item]')
    server.command('time set noon')
    server.wait(5)


def chest(server, p, facts):
    x, y, z = server.floor
    quiet(server)
    pos = [x + 2, y, z]
    facts['chest_at'] = pos
    facts['chest'] = server.act_chest(*pos, 'minecraft:diamond', 5, 'minecraft:oak_log', 32, 'minecraft:iron_sword', 1)
    p.look_at(pos[0] + .5, pos[1] + .5, pos[2] + .5)
    p.settle()
    p.c.use_block(pos)
    p.c.until('the chest screen', lambda: p.c.container is not None, 10)
    server.wait(15)
    # Something changes in the open chest.
    server.command(f'item replace block {pos[0]} {pos[1]} {pos[2]} container.26 with minecraft:bread 7')
    server.wait(10)
    facts['chest_contents_at_end'] = server.data(f'block {pos[0]} {pos[1]} {pos[2]}', 'Items')
    p.c.close_container()
    server.wait(20)
    server.command(f'setblock {pos[0]} {pos[1]} {pos[2]} minecraft:air')
    server.command('kill @e[type=minecraft:item]')
    server.wait(5)


def death(server, p, facts):
    x, y, z = server.floor
    quiet(server)
    server.command('time set midnight')
    server.command('difficulty hard')
    facts['health_before'] = server.player(p.name)['health']
    facts['zombie_at_start'] = server.act_zombie(x + 3.5, y, z + 0.5)
    samples = facts['health_samples'] = []
    end = time.time() + 60
    while True:
        health = server.player(p.name)['health']
        if not samples or samples[-1] != health:
            samples.append(health)
        if health <= 0:
            break
        if time.time() > end:
            raise Failed(f'the zombie did not kill the client in 60 s: {samples}')
        time.sleep(0.05)
    server.wait(20)
    facts['death_in_server_log'] = [l for l in server.log().splitlines() if f'{p.name} was ' in l][-1:]
    server.command('kill @e[type=minecraft:zombie]')
    p.c.respawn()
    p.c.until('loading after the respawn', lambda: p.c.loaded and p.c.health and p.c.health > 0, 30)
    server.wait(40)
    facts['after_respawn'] = server.player(p.name)
    server.command('difficulty normal')
    server.command('time set noon')
    server.wait(5)


# name -> (player, scenario, client options). A player of its own per session: nobody brings items or wounds along.
SESSIONS = {
    'stand': ('RecStand', stand, {}),
    'other_player': ('RecWatcher', other_player, {}),
    'zombie_item': ('RecZombie', zombie_item, {}),
    'chest': ('RecChest', chest, {}),
    'death': ('RecDeath', death, {}),
    'full_registries': ('RecFull', full_registries, {'known_packs': False}),
}


def write(path, packets, index=None):
    with open(path, 'wb') as f:
        for n, (ms, state, ident, body) in enumerate(packets):
            if index is not None:
                index.append(f'{n}\t{f.tell()}\t{ms}\t{STATES[state]}\t{ident}\t{name_of(state, ident)}\t{len(body)}')
            f.write(struct.pack('<III', state, ident, len(body)) + body)


def save(name, out, client, facts):
    with client.lock:
        received, sent, wire = list(client.received), list(client.sent), bytes(client.wire)
    index = ['# number\toffset\tms\tstate\tid\tname\tlength']
    write(out / f'session_{name}.bin', received, index)
    write(out / f'session_{name}.sent.bin', sent)
    (out / f'session_{name}.wire').write_bytes(wire)
    (out / f'session_{name}.txt').write_text('\n'.join(index) + '\n')
    (out / f'session_{name}.json').write_text(json.dumps(facts, indent=1) + '\n')
    print(f'{name}: {len(received)} packets, {len(wire)} bytes on the wire, {facts.get("failed", "ok")}', flush=True)


def record(server, name, out):
    player, scenario, options = SESSIONS[name]
    p = Player(server, player, **options)
    x, y, z = server.floor
    facts = {'session': name, 'source': 'the console of horizon-server', 'seed': server.info['seed'],
             'arena_middle': server.floor}
    error = None
    try:
        facts['player'] = dict(server.player(player), name=player, uuid=offline_uuid(player).hex())
        facts['floor_is_stone'] = server.is_block((x, y - 1, z), 'minecraft:stone')
        scenario(server, p, facts)
        facts['player_at_end'] = server.player(player)
    except (Failed, Refused) as e:
        error = f'{type(e).__name__}: {e}'
    error = error or p.c.error
    p.leave()
    if error:
        name += '_failed'
        facts['failed'] = error
    other = facts.pop('_other', None)
    save(name, out, p.c, facts)
    if other:
        save(name + '_by_other', out, other, {'session': name + '_by_other', 'see': f'session_{name}.json'})
    return error is None


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument('--sessions', default=','.join(SESSIONS))
    p.add_argument('--seed', type=int, default=5)
    p.add_argument('--attach', metavar='NAME', help='a server started by start.sh')
    p.add_argument('--out', type=Path, default=ROOT / 'build/fixtures2')
    a = p.parse_args()
    names = a.sessions.split(',')
    if set(names) - set(SESSIONS):
        p.error(f'sessions are {", ".join(SESSIONS)}')
    a.out.mkdir(parents=True, exist_ok=True)
    server = Server(a.attach or 'record')
    if a.attach:
        server.attach()
    else:
        server.start(seed=a.seed)
    good = 0
    try:
        for name in names:
            try:
                good += record(server, name, a.out)
            except (Failed, Refused, OSError) as e:
                print(f'{name}: FAILED {type(e).__name__}: {e}', flush=True)
    finally:
        if not a.attach:
            print(f'server: {server.stop()}')
    print(f'{good} of {len(names)} sessions recorded')
    return good != len(names)


if __name__ == '__main__':
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(143))
    sys.exit(main())
