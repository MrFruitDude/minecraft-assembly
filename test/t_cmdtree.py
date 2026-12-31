#!/usr/bin/env python3
"""The command tree a guest's client gets (gamecmd.s, _cmd_packet), as t_gamecmd writes it to build/t_gamecmd/tree<level>.bin.

Read with a reader of its own and compared with the tree Horizon sent a guest without rights (build/fixtures2/session_lan_stand.bin),
with vanilla's order of children (horizon-client/src/lan/command_order.rs), the arguments that ask the server for completions
(command_suggestions.rs) and the argument types of Horizon's own tree (horizon-command/src)."""
import pathlib, re, struct, sys
import serve_client as S
from serve_client import Reader

ROOT = S.ROOT
H = ROOT / 'reference/horizon/crates'
bad = tests = 0


def check(name, ok, more=''):
    global bad, tests
    tests += 1
    if not ok:
        bad += 1
        print('FAIL', name, str(more)[:1500])


def names(const):
    text = (H / 'horizon-protocol/src/packets/play/commands.rs').read_text()
    return re.findall(r'"minecraft:(\w+)"', re.search(const + r': &\[&str\] = &\[(.*?)\];', text, re.S)[1])


TYPES, SUGGESTS = names('ARGUMENT_TYPES'), names('SUGGESTION_TYPES')
KEYS = {'context_float_provider', 'context_int_provider', 'loot_modifier', 'loot_predicate', 'loot_table', 'slot_source'}
BOUNDS = {'integer': '>i', 'time': '>i', 'long': '>q', 'float': '>f', 'double': '>d'}


def tree(data):
    """{path: (kind, runs, restricted, type, properties, suggestions, path it leads to)}, {path: children in order}"""
    r, nodes = Reader(data), []
    for _ in range(r.varint()):
        flags = r.take(1)[0]
        kids = [r.varint() for _ in range(r.varint())]
        to = r.varint() if flags & 8 else None
        name = r.string() if flags & 3 else ''
        ty = props = by = None
        if flags & 3 == 2:
            ty = TYPES[r.varint()]
            if ty in BOUNDS:
                has = r.take(1)[0]
                props = tuple(struct.unpack(BOUNDS[ty], r.take(struct.calcsize(BOUNDS[ty])))[0] if has & b else None for b in (1, 2))
            elif ty in ('entity', 'score_holder', 'vec2', 'vec3'):
                props = r.take(1)[0]
            elif ty.startswith('resource') and ty != 'resource_location':
                props = r.string()
            elif ty in KEYS:
                props = r.varint()
            if flags & 16:
                by = SUGGESTS[r.varint()]
                if by == 'literal':
                    by = by, tuple(r.string() for _ in range(r.varint()))
        nodes.append((flags, kids, to, name, ty, props, by))
    root = r.varint()
    r.end()
    path, queue = {root: ()}, [root]
    for i in queue:                                 # breadth first, as they are numbered
        for k in nodes[i][1]:
            assert k not in path, 'a node with two parents'
            path[k] = path[i] + (nodes[k][3],)
            queue.append(k)
    order, seen, queue = [], set(), [root]
    for i in queue:
        if i not in seen:
            seen.add(i)
            order.append(i)
            queue += nodes[i][1] + ([nodes[i][2]] if nodes[i][2] is not None else [])
    assert order == list(range(len(nodes))), 'numbered in another order'
    out = {path[i]: (n[0] & 3, bool(n[0] & 4), bool(n[0] & 32), n[4], n[5], n[6], None if n[2] is None else path[n[2]])
           for i, n in enumerate(nodes)}
    return out, {path[i]: [nodes[k][3] for k in n[1]] for i, n in enumerate(nodes)}


def main():
    ours = {}
    for level in 0, 2, 4:
        file = ROOT / f'build/t_gamecmd/tree{level}.bin'
        if not file.exists():
            print('SKIP', file.name, 'is not there: run t_gamecmd with guests first')
            return
        ours[level] = tree(file.read_bytes())
    if not (ROOT / 'build/fixtures2/session_lan_stand.bin').exists():
        print('SKIP Horizon\'s recording session_lan_stand.bin is not there')
        return
    ident = S.IDS['play', 'c']['commands']
    theirs, kids = tree(next(d for state, i, d in S.recording() if state == 4 and i == ident))
    mine, mykids = ours[0]
    missing = {p[0] for p in theirs if p and p not in mine}
    print('without rights:', len(mine), 'nodes, Horizon', len(theirs), '; commands we do not have:', ', '.join(sorted(missing)))
    check('nothing Horizon does not send', not set(mine) - set(theirs), set(mine) - set(theirs))
    for p in mine:
        check(' '.join(p), mine[p] == theirs.get(p), (mine[p], theirs.get(p)))
        check('children of ' + ' '.join(p), mykids[p] == [k for k in kids.get(p, []) if p + (k,) in mine], (mykids[p], kids.get(p)))

    mine, mykids = ours[2]
    print('with rights:', len(mine), 'nodes', len(mykids[()]), 'commands')
    check('level 4 has them all', set(mine) <= set(ours[4][0]))
    text = (H / 'horizon-client/src/lan/command_order.rs').read_text()
    order = {tuple(a.split()): b.split() for a, b in re.findall(r'\(\s*"([^"]*)",\s*"([^"]*)",?\s*\)', text)}
    for p, k in mykids.items():
        if p in order:
            want = [x for x in order[p] if x in k]
            check('order of ' + ' '.join(p), [x for x in k if x in order[p]] == want, (k, want))
            check('children of ' + ' '.join(p), set(k) <= set(order[p]), set(k) - set(order[p]))
    print('  not there of vanilla:', ', '.join(' '.join(p + (x,)) for p, o in order.items() if p in mykids for x in o
                                                 if x not in mykids[p])[:3000])
    text = (H / 'horizon-client/src/lan/command_suggestions.rs').read_text()
    ask = {tuple(a.split()): b for a, b in re.findall(r'\(\s*"([^"]*)",\s*"minecraft:(\w+)"', text)}
    for p, n in mine.items():
        if n[0] == 2:
            check('completions of ' + ' '.join(p), n[5] == ask.get(p), (n[5], ask.get(p)))
    # argument types by the argument's name: every one Horizon's tree gives that name
    text = '\n'.join(f.read_text() for f in sorted((H / 'horizon-command/src').glob('tree_*.rs'))) + (H / 'horizon-command/src/vanilla.rs').read_text()
    net = (H / 'horizon-command/src/network.rs').read_text()
    back = {}
    for name, ty in re.findall(r'"minecraft:(\w+)" => (?:match p \{.*?=> |\{\s*)?ArgType::(\w+(?:\("[^"]*"\))?)', net, re.S):
        back.setdefault(ty, name)
    kinds = {}
    for name, ty in re.findall(r'\(\s*\w+,\s*"([\w/]+)",\s*ArgType::(\w+(?:\("[^"]*"\))?)', text):
        kinds.setdefault(name, set()).add(ty)
    odd = {}
    for p, n in mine.items():
        if n[0] == 2 and p[-1] in kinds:
            want = {back.get(t) or back.get(t.split('(')[0]) for t in kinds[p[-1]]}
            if None not in want and n[3] not in want:
                odd[p[-1], n[3]] = want, ' '.join(p)
    print('  types that differ from the only ones Horizon has under that name:')
    for k, v in odd.items():
        print('   ', *k, *v)


main()
print(tests, 'tests,', bad, 'failures')
sys.exit(bad != 0)
