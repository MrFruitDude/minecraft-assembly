#!/usr/bin/env python3
"""Compares recordings with the facts the server gave, and counts the packets.

  check.py [NAME...]          every session in build/fixtures2 by default
  check.py --counts [NAME...] a table of how often each packet occurs"""
import json
import math
import re
import struct
import sys
from collections import Counter
from pathlib import Path

sys.dont_write_bytecode = True
sys.path.insert(0, str(Path(__file__).resolve().parent))
from host import RESOURCES, ROOT  # noqa: E402
from proto import CONFIGURATION, LOGIN, PLAY, STATES, Reader, name_of  # noqa: E402

FIXTURES = ROOT / 'build/fixtures2'


def load(name):
    data, at, out = (FIXTURES / f'session_{name}.bin').read_bytes(), 0, []
    while at < len(data):
        state, ident, size = struct.unpack_from('<III', data, at)
        assert at + 12 + size <= len(data), f'{name}: record at {at} runs past the end'
        out.append((state, name_of(state, ident), data[at + 12:at + 12 + size]))
        at += 12 + size
    return out


def states():
    """State id -> (block name, properties), from the prepared facts.json (a state's id is its index)."""
    if not hasattr(states, 'table'):
        states.table = json.loads((RESOURCES / 'facts.json').read_text())['states']
    return states.table


def block_name(ident):
    return states()[ident][0]


def entity_types():
    entries = json.loads((RESOURCES / 'registries.json').read_text())['minecraft:entity_type']['entries']
    return {v['protocol_id']: k for k, v in entries.items()}


def strings(body):
    """Whether a text stands in a body: NBT strings and protocol strings are both plain UTF-8 here."""
    return body.decode('utf-8', 'replace')


def uuid_at(body):
    """Where AddEntity's UUID starts: behind the VarInt id."""
    r = Reader(body)
    r.varint()
    return r.pos


def removed(body):
    r = Reader(body)
    return [r.varint() for _ in range(r.varint())]


def stacks(r, count):
    """[(slot, item, count)] of plain stacks (item.rs Slot: count, item, added and removed components)."""
    if not hasattr(stacks, 'names'):
        entries = json.loads((RESOURCES / 'registries.json').read_text())['minecraft:item']['entries']
        stacks.names = {v['protocol_id']: k for k, v in entries.items()}
    out = []
    for slot in range(count):
        n = r.varint()
        if n > 0:
            out.append((slot, stacks.names[r.varint()], n))
            if r.varint() or r.varint():
                raise ValueError('a stack with components: not read here')
    return out


def snbt_items(text):
    """The same from the server's `data get block ... Items`."""
    return [(int(s), i, int(c)) for c, s, i in re.findall(r'\{count: (\d+), Slot: (\d+)b, id: "([^"]+)"\}', text)]


def follow(play, ident, start):
    """An entity's positions from move_entity_pos(_rot) and entity_position_sync, as a client keeps them:
    deltas are steps of 1/4096 from the last position sent (play.rs MoveEntity, VecDelta, PositionPath)."""
    base, track = [round(v * 4096) for v in start], [list(start)]
    for n, b in play:
        if n not in ('move_entity_pos', 'move_entity_pos_rot', 'entity_position_sync', 'teleport_entity'):
            continue
        r = Reader(b)
        if r.varint() != ident:
            continue
        if n.startswith('move'):
            steps = r.varint() >> 1
            if steps:
                r.take(1)
            for _ in range(steps or 1):
                if steps:
                    r.varint()
                base = [v + d for v, d in zip(base, r.f('hhh'))]
                track.append([v / 4096 for v in base])
        else:
            stepped = n == 'entity_position_sync' and r.varint() == 1
            for _ in range(r.varint() if stepped else 1):
                track.append(list(r.f('ddd')))
                if stepped:
                    r.varint()               # its tick offset
            base = [round(v * 4096) for v in track[-1]]
    return track


def check(name):
    facts = json.loads((FIXTURES / f'session_{name}.json').read_text())
    if 'see' in facts:
        print(f'{name}: the other side, no facts of its own ({facts["see"]})')
        return True
    packets = load(name)
    play = [(n, b) for s, n, b in packets if s == PLAY]
    seen = Counter(n for n, _ in play)
    results = []

    def say(what, ok, detail=''):
        results.append(bool(ok))
        print(f'  {"ok  " if ok else "FAIL"} {what}{" " + str(detail) if detail != "" else ""}')

    print(name)
    say('ended well', 'failed' not in facts, facts.get('failed', ''))
    order = [s for i, (s, _, _) in enumerate(packets) if i == 0 or packets[i - 1][0] != s]
    say('login, configuration, play', order == [LOGIN, CONFIGURATION, PLAY])
    say('no disconnect', not seen['disconnect'])

    positions = []
    for n, b in play:
        if n == 'player_position':
            r = Reader(b)
            r.varint()
            positions.append(r.f('ddd'))
    want = facts['player']['position']
    say('join position', math.dist(positions[0], want) < 1e-6, f'{positions[0]} server has {want}')

    login = next(r for r in (Reader(b) for n, b in play if n == 'login'))
    own = login.f('i')

    updates = {}
    for n, b in play:
        r = Reader(b)
        if n == 'block_update':
            pos = tuple(r.block_pos())
            updates.setdefault(pos, []).append(r.varint())
        elif n == 'section_blocks_update':
            v = r.f('q')                 # buf.rs SectionPos
            sy = v & 0xFFFFF
            sx, sz = v >> 42, (v >> 20) & 0x3FFFFF
            sy, sz = sy - (1 << 20) if sy >> 19 else sy, sz - (1 << 22) if sz >> 21 else sz
            for _ in range(r.varint()):
                change = shift = 0       # VarLong: state << 12 | x << 8 | z << 4 | y
                while True:
                    byte = r.take(1)[0]
                    change |= (byte & 0x7F) << shift
                    shift += 7
                    if not byte & 0x80:
                        break
                pos = (sx * 16 + (change >> 8 & 15), sy * 16 + (change & 15), sz * 16 + (change >> 4 & 15))
                updates.setdefault(pos, []).append(change >> 12)
    for b in facts.get('blocks_changed', []):
        after = b['after'].split('[')[0]
        if 'pos' in b:
            got = [block_name(i) for i in updates.get(tuple(b['pos']), [])]
            say(f'{b["by"]} at {b["pos"]}: {after}', after in got, got)
        else:
            lo, hi = b['from'], b['to']
            cells = [(x, y, z) for x in range(lo[0], hi[0] + 1) for y in range(lo[1], hi[1] + 1)
                     for z in range(lo[2], hi[2] + 1)]
            good = sum(after in [block_name(i) for i in updates.get(c, [])] for c in cells)
            say(f'fill {lo} to {hi}: {after}', good == len(cells), f'{good} of {len(cells)}')

    kinds, spawned = entity_types(), []
    for n, b in play:
        if n == 'add_entity':
            r = Reader(b)
            ident = r.varint()
            r.take(16)
            spawned.append((ident, kinds[r.varint()], r.f('ddd'), b[uuid_at(b):][:16]))
    names = [k for _, k, _, _ in spawned]
    print(f'       entities added: {dict(Counter(names))}')
    for key, kind in (('zombie_at_start', 'minecraft:zombie'), ('item_at_start', 'minecraft:item')):
        if key in facts:
            near = min((math.dist(p, facts[key][0]['position']) for _, k, p, _ in spawned if k == kind), default=99)
            say(f'{kind}, within 1 block of the server\'s position', near < 1, round(near, 3))
    if 'item_picked_up' in facts:
        say('take_item_entity', seen['take_item_entity'] == 1, seen['take_item_entity'])
    if 'other' in facts:
        other = [(i, p) for i, k, p, u in spawned if k == 'minecraft:player' and u.hex() == facts['other']['uuid']]
        say('the other player, by its UUID, where it joined',
            len(other) == 1 and math.dist(other[0][1], facts['other']['joined_at']) < 1e-6, other)
        track = follow(play, other[0][0], other[0][1]) if other else []
        for at in facts['other_path'] + [facts['other_end']['position']]:
            near = min((math.dist(at, p) for p in track), default=99)
            say(f'the other player passes {at}', near < 1 / 2048, round(near, 6))
        top = max((p[1] for p in track), default=0)
        say('the jump\'s top', abs(top - facts['other_jump']['top']) < 0.1, [round(top, 3), round(facts['other_jump']['top'], 3)])
        end = facts['other_end']['position']
        say('its last position', track and math.dist(track[-1], end) < 1 / 2048, track[-1:])
        say('it leaves: remove_entities', any(other and other[0][0] in removed(b) for n, b in play if n == 'remove_entities'))
        near = min((math.dist(p, d['position']) for _, k, p, _ in spawned if k == 'minecraft:item'
                    for d in facts['dropped']['entities']), default=99)
        say('its dropped item, within 2 blocks of where the server has it 3 ticks later', near < 2, round(near, 3))
    for line in facts.get('chat', []):
        say(f'chat {line["text"]!r}', any(line['text'] in strings(b) for n, b in play
                                          if n in ('player_chat', 'disguised_chat', 'system_chat')))
    if 'chest_at' in facts:
        say('open_screen and contents', seen['open_screen'] == 1 and seen['container_set_content'] >= 1)
        # BlockEvent: position, 1 (lid), viewers
        lids = [b[9] for n, b in play if n == 'block_event' and Reader(b).block_pos() == facts['chest_at']]
        say('the lid opens and closes', lids[:1] == [1] and lids[-1:] == [0], lids)
        for n, b in play:
            if n == 'container_set_content':
                r = Reader(b)
                window, _, count = r.varint(), r.varint(), r.varint()
                if window:
                    say('63 slots (27 + 36)', count == 63, count)
                    say('the chest\'s items', stacks(r, 27) == snbt_items(facts['chest']['items']))
        late = [i for i in snbt_items(facts['chest_contents_at_end']) if i not in snbt_items(facts['chest']['items'])]
        for slot, item, count in late:
            got = []
            for n, b in play:
                if n == 'container_set_slot':
                    r = Reader(b)
                    if r.varint():
                        r.varint()
                        at = r.f('h')
                        got += [(at, i, c) for _, i, c in stacks(r, 1)]
            say(f'put in while open: {count} {item} in slot {slot}', (slot, item, count) in got, got)
    if 'health_samples' in facts:
        health = [Reader(b).f('f') for n, b in play if n == 'set_health']
        say('health falls to 0 and is full again', 0.0 in health and health[-1] == facts['after_respawn']['health'],
            [round(h, 2) for h in health])
        lows = [h for h in facts['health_samples'] if h != facts['health_before']]
        say('every health the server reported', all(any(abs(h - g) < 1e-3 for g in health) for h in lows), lows)
        killed = [Reader(b).varint() for n, b in play if n == 'player_combat_kill']
        say('player_combat_kill for the own entity', killed == [own], killed)
        say('respawn', seen['respawn'] == 1)
        say('damage_event', seen['damage_event'], seen['damage_event'])
        say('position after the respawn', math.dist(positions[-1], facts['after_respawn']['position']) < 1e-6)
    say('chunks', seen['level_chunk_with_light'], seen['level_chunk_with_light'])
    return all(results)


def counts(names):
    tables = {n: Counter((s, p) for s, p, _ in load(n)) for n in names}
    sizes = Counter()
    for n in names:
        for s, p, b in load(n):
            sizes[s, p] = max(sizes[s, p], len(b))
    print('| State | Packet | ' + ' | '.join(names) + ' | Largest body |\n|---|---|' + '---:|' * (len(names) + 1))
    for key in sorted(sizes, key=lambda k: (k[0], -sum(t[k] for t in tables.values()), k[1])):
        print(f'| {STATES[key[0]]} | {key[1]} | ' + ' | '.join(str(t[key] or '') for t in tables.values())
              + f' | {sizes[key]} |')


def main():
    args = [a for a in sys.argv[1:] if a != '--counts']
    names = args or sorted(p.name[8:-4] for p in FIXTURES.glob('session_*.bin')
                           if not p.name.endswith(('.sent.bin', '_failed.bin')))
    if '--counts' in sys.argv:
        counts(names)
        return 0
    good = [check(n) for n in names]
    print(f'{sum(good)} of {len(good)} sessions agree with the server')
    return not good or not all(good)


if __name__ == '__main__':
    sys.exit(main())
