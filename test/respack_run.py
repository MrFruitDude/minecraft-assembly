#!/usr/bin/env python3
"""Runs t_respack.s over packs made here. Usage: python3 -I test/respack_run.py [damage [rounds] | models [rounds] | colours | lang [rounds] | sounds]
Nothing of the game's own is used or needed, but for models (t_packmodel.s: the player's jar is read where it is, SKIP
without it). Everything is written below build/t_respack/."""
import io, json, os, random, re, shutil, struct, subprocess, sys, zipfile, zlib

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, 'build', 't_respack')
MODEL = os.environ.get('RP_MODEL', 'model')     # another src/<name>.s to try out
RUN = os.path.join(OUT, 'run')
T = 'assets/minecraft/textures/'


def png(w, h, colour=(255, 0, 0, 255)):
    def chunk(kind, data):
        return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data))
    rows = b''.join(b'\0' + bytes(colour) * w for _ in range(h))
    return b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 6, 0, 0, 0)) + \
        chunk(b'IDAT', zlib.compress(rows)) + chunk(b'IEND', b'')


def put(folder, files):
    for name, data in files.items():
        path = os.path.join(folder, name)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, 'wb') as f:
            f.write(data if isinstance(data, bytes) else data.encode())


def packed(files, method=zipfile.ZIP_DEFLATED):
    b = io.BytesIO()
    with zipfile.ZipFile(b, 'w', method) as z:
        for name, data in files.items():
            z.writestr(name, data)
    return b.getvalue()


def meta(pack, **more):
    return json.dumps({'pack': {'description': 'd', **pack}, **more})


class Home:
    def __init__(self, name):
        self.path = os.path.join(OUT, name)
        shutil.rmtree(self.path, ignore_errors=True)
        os.makedirs(os.path.join(self.path, 'resourcepacks'))

    def pack(self, name, files, zipped=None):
        path = os.path.join(self.path, 'resourcepacks', name)
        if zipped is None:
            zipped = name.endswith('.zip')
        if zipped:
            with open(path, 'wb') as f:
                f.write(files if isinstance(files, bytes) else packed(files))
        else:
            put(path, files)

    def options(self, packs, incompatible=()):
        put(self.path, {'options.txt': 'version:4000\nresourcePacks:%s\nincompatibleResourcePacks:%s\n' % (
            json.dumps(packs), json.dumps(list(incompatible)))})

    def run(self, lines, program=None, **env):
        r = subprocess.run([program or RUN], input='\n'.join(lines) + '\n', capture_output=True, text=True, errors='replace', timeout=300,
                           env={**os.environ, 'RP_HOME': self.path, **env})
        if r.returncode:
            print(r.stdout[-2000:], r.stderr[-2000:])
            raise SystemExit('the test program ended with %d' % r.returncode)
        out = {}
        for line in r.stdout.splitlines():
            if ' =' in line:
                k, v = line.split(' =', 1)
                out.setdefault(k, []).append(v.strip())
        return out


failures = 0


def check(name, got, want):
    global failures
    if got != want:
        failures += 1
        print('FAIL %s: %r, not %r' % (name, got, want))


def lists(answer):
    """-> (not chosen, chosen), each [(id, title, description, compat, flags)]"""
    rows = answer.split('\n')
    return rows


def ranges():
    """pack.mcmeta: what fits, and which are no packs"""
    h = Home('ranges')
    cases = {
        # name: (pack section, compat) with 0 fits, 1 old, 2 new, 3 unknown
        'a_plain64': ({'pack_format': 64}, 1), 'a_plain1': ({'pack_format': 1}, 1), 'a_plain65': ({'pack_format': 65}, 3),
        'a_none': ({}, 3), 'a_text': ({'pack_format': '7'}, 3),
        'b_new': ({'min_format': 104, 'max_format': 104}, 0), 'b_wide': ({'min_format': 70, 'max_format': 200}, 0),
        'b_old': ({'min_format': 70, 'max_format': 103}, 1), 'b_later': ({'min_format': 105, 'max_format': 200}, 2),
        'b_minor': ({'min_format': [104, 1], 'max_format': 104}, 2), 'b_minor0': ({'min_format': [104, 0], 'max_format': [104, 0]}, 0),
        'b_wrong': ({'min_format': 104, 'max_format': 103}, 3), 'b_wrongminor': ({'min_format': [104, 3], 'max_format': [104, 2]}, 3),
        'b_onlymin': ({'min_format': 104}, 3), 'b_onlymax': ({'max_format': 104}, 3),
        'b_lowerminor': ({'min_format': [80, 9], 'max_format': [104, 2]}, 0),
        'c_main': ({'min_format': 80, 'max_format': 110, 'pack_format': 104}, 0),
        'c_mainout': ({'min_format': 80, 'max_format': 110, 'pack_format': 70}, 3),
        'c_supported': ({'min_format': 80, 'max_format': 110, 'supported_formats': [80, 110]}, 3),
        'd_both': ({'min_format': 30, 'max_format': 110, 'pack_format': 40, 'supported_formats': [30, 64]}, 0),
        'd_both2': ({'min_format': 30, 'max_format': 110, 'pack_format': 40, 'supported_formats': [30, 110]}, 0),
        'd_bothbad': ({'min_format': 30, 'max_format': 110, 'pack_format': 40, 'supported_formats': [31, 64]}, 3),
        'd_nosupp': ({'min_format': 30, 'max_format': 110, 'pack_format': 40}, 3),
        'd_nomain': ({'min_format': 30, 'max_format': 110, 'supported_formats': [30, 64]}, 3),
        'e_supp': ({'pack_format': 20, 'supported_formats': {'min_inclusive': 18, 'max_inclusive': 40}}, 1),
        'e_suppbig': ({'pack_format': 20, 'supported_formats': [18, 104]}, 3),
        'e_supp15': ({'pack_format': 14, 'supported_formats': [10, 40]}, 3),
        'f_list0': ({'min_format': [], 'max_format': 104}, 3), 'f_neg': ({'min_format': -1, 'max_format': 104}, 3),
    }
    for name, (pack, _) in cases.items():
        h.pack(name, {'pack.mcmeta': meta(pack)})
    good = {'min_format': 104, 'max_format': 104}
    h.pack('g_bom', {'pack.mcmeta': b'\xef\xbb\xbf' + meta(good).encode() + b'\n// made by \xff'})
    h.pack('g_text', {'pack.mcmeta': json.dumps({'pack': {**good, 'description': {'text': 'a "b"', 'color': 'red'}}})})
    for name, text in {'n_empty': '', 'n_list': '[]', 'n_nopack': '{}', 'n_nodesc': '{"pack":{"pack_format":9}}', 'n_cut': '{"pack":{',
                       'n_null': '{"pack":{"description":null}}', 'n_deep': '[' * 100000, 'n_bin': b'\0\1\2'}.items():
        h.pack(name, {'pack.mcmeta': text})
    h.pack('n_file', {'readme': ''})
    h.pack('n_notzip.zip', b'no archive at all, but long enough to be looked at')
    h.pack('n_short.zip', b'')
    h.pack('z_folder.zip', {'pack.mcmeta/': meta(good)})
    h.pack('z_slash.ZIP', {'pack.mcmeta': meta(good)}, True)
    os.symlink(os.path.join(h.path, 'resourcepacks', 'g_bom'), os.path.join(h.path, 'resourcepacks', 'n_link'))
    h.pack('n_inlink', {'pack.mcmeta': meta(good), 'assets/a/b.txt': 'x'})
    os.symlink('/etc/hosts', os.path.join(h.path, 'resourcepacks', 'n_inlink', 'assets', 'a', 'c.txt'))
    r = subprocess.run([RUN], input='init\nscan\nlists\n', capture_output=True, text=True, errors='replace', env={**os.environ, 'RP_HOME': h.path})
    check('ranges ends well', r.returncode, 0)
    rows = [x for x in r.stdout.split('[')[1:]]
    found = {x.split('|')[0]: x.rsplit(']', 1)[0].split('|') for x in rows}
    for name, (_, compat) in cases.items():
        check(name, found.get('file/' + name, [0] * 5)[3], str(compat))
    for name in ('g_bom', 'g_text', 'z_folder.zip', 'z_slash.ZIP'):
        check(name, found.get('file/' + name, [0] * 5)[3], '0')
    check('text component', json.loads(found['file/g_text'][2]), {'text': 'a "b"', 'color': 'red'})
    check('plain text', json.loads(found['file/g_bom'][2]), 'd')
    check('title', found['file/g_bom'][1], 'g_bom')
    check('no packs', [x for x in found if x.startswith('file/n_')], [])
    ids = [x.split('|')[0] for x in rows]
    check('by id', ids[:-1], sorted(ids[:-1]))
    check('the jar is chosen', ids[-1], 'vanilla')


NEW = {'min_format': 104, 'max_format': 104}


def stack():
    """Which file wins: order, overlays, filters, .mcmeta, damaged files"""
    for kind in ('', '.zip'):
        h = Home('stack' + kind)
        put(h.path + '/jar', {T + 'a.png': png(16, 16), T + 'a.png.mcmeta': 'jar', T + 'b.png': 'jarb', T + 'c.png': 'jarc',
                              T + 'c.png.mcmeta': 'jarcm', 'assets/minecraft/lang/en_us.json': 'jarlang', 'assets/minecraft/x.json': 'jarx',
                              'assets/minecraft/hid/y.json': 'jary', 'assets/realms/hid/y.json': 'realms'})
        low = {
            'pack.mcmeta': meta(NEW, overlays={'entries': [
                {'directory': 'o1', 'min_format': 90, 'max_format': 104}, {'directory': 'o2', 'formats': [90, 110]},
                {'directory': 'o3', 'formats': 103}, {'directory': 'o4', 'min_format': [104, 1], 'max_format': 200},
                {'directory': '../up', 'formats': 104}, {'directory': '..', 'formats': 104}, 7, {'formats': 104},
                {'directory': 'o5', 'formats': {'min_inclusive': 104, 'max_inclusive': 104}}]}),
            'pack.png': png(3, 5),
            'assets/minecraft/x.json': 'low', 'o1/assets/minecraft/x.json': 'low1', 'o2/assets/minecraft/x.json': 'low2',
            'o3/assets/minecraft/x.json': 'low3', 'o4/assets/minecraft/x.json': 'low4', 'o5/assets/minecraft/only5.json': 'five',
            'assets/minecraft/lang/en_us.json': 'lowlang', 'assets/minecraft/hid/y.json': 'lowy', 'assets/other/z.txt': 'lowz',
            T + 'a.png': png(32, 32), T + 'b.png': png(8, 8), T + 'c.png.mcmeta': '{"a":1} trailing',
            'data/minecraft/no.json': 'data', 'assets/minecraft/empty.json': ''}
        high = {
            'pack.mcmeta': meta(NEW, filter={'block': [{'namespace': '^minecraft$', 'path': '^hid/'}, {'path': r'z\.t[xy]t+$'}]}),
            'assets/minecraft/lang/en_us.json': 'highlang', T + 'b.png': b'damaged', T + 'c.png': b'\x89PNG',
            'assets/minecraft/hid/own.json': 'own'}
        h.pack('low' + kind, low)
        h.pack('high' + kind, high)
        lo, hi = 'file/low' + kind, 'file/high' + kind
        want = {
            'init': '2', 'read assets/minecraft/x.json': '4:low2', 'layers assets/minecraft/x.json': '4:jarx 4:low2',
            'read assets/minecraft/only5.json': '4:five', 'read assets/minecraft/lang/en_us.json': '8:highlang',
            'layers assets/minecraft/lang/en_us.json': '7:jarlang 7:lowlang 8:highlang',
            'read assets/minecraft/hid/y.json': '-', 'layers assets/minecraft/hid/y.json': '-', 'read assets/minecraft/hid/own.json': '3:own',
            'layers assets/minecraft/hid/own.json': '- 3:own',
            'read assets/realms/hid/y.json': '6:realms', 'read assets/other/z.txt': '-', 'hides assets/minecraft/hid/y.json': '1',
            'hides assets/minecraft/x.json': '0', 'read assets/minecraft/none': '-', 'read data/minecraft/no.json': '-', 'read pack.mcmeta': '-',
            'read assets/minecraft/empty.json': '0:',
            'read ' + T + 'a.png.mcmeta': '-',              # the picture is the pack's, the animation the jar's
            'read ' + T + 'c.png.mcmeta': '7:{"a":1}',      # the picture is the jar's, high's cannot be decoded
            'read ' + T + 'c.png': '4:jarc', 'size ' + T + 'a.png': '1 16 16', 'size ' + T + 'b.png': '0 0 0',
        }
        order = list(want)
        h.options(['vanilla', lo, hi])
        out = h.run(order + ['read ' + T + 'b.png', 'find assets/minecraft/textures/', 'find assets/other', 'find assets/minecraft/hid'] +
                    ['icon 1 %d' % i for i in range(3)] + ['threads assets/minecraft/x.json'])
        for k, v in want.items():
            check(kind + ' ' + k, out[k][0], v)
        check('lower picture', out['read ' + T + 'b.png'][0].split(':')[0], str(len(png(8, 8))))
        check('textures listed', sorted(out['find assets/minecraft/textures/'][0].split()),
              sorted(T + x for x in ('a.png', 'b.png', 'c.png', 'c.png.mcmeta')))
        check('hidden not listed', out['find assets/other'][0], '')
        check('own listed', out['find assets/minecraft/hid'][0], 'assets/minecraft/hid/own.json')
        check('icon', [out['icon 1 %d' % i][0] for i in range(3)], ['-', '3x5', '-'])
        check('eight threads during reloads', out['threads assets/minecraft/x.json'][0], '0')
        # the other way round
        h.options(['vanilla', hi, lo])
        out = h.run(['init', 'read assets/minecraft/hid/y.json', 'layers assets/minecraft/hid/y.json', 'read assets/other/z.txt',
                     'layers assets/minecraft/lang/en_us.json'])
        check('order', [out[k][0] for k in out], ['2', '4:lowy', '- 4:lowy', '4:lowz', '7:jarlang 8:highlang 7:lowlang'])


def archives():
    """Odd archives that Java still reads"""
    h = Home('archives')
    files = {'pack.mcmeta': meta(NEW), 'assets/minecraft/a.txt': 'aaaa' * 50, 'assets/minecraft/b.txt': 'bbbb'}
    plain = packed(files)
    h.pack('stored.zip', packed(files, zipfile.ZIP_STORED))
    h.pack('before.zip', b'#!/bin/sh\n' * 9 + plain)
    h.pack('comment.zip', plain[:-2] + struct.pack('<H', 500) + b'c' * 500)
    h.pack('backslash.zip', packed({**{k: v for k, v in files.items() if 'a.txt' not in k}, 'assets\\minecraft\\a.txt': files['assets/minecraft/a.txt']}))
    end = plain.rfind(b'PK\5\6')
    h.pack('counts.zip', plain[:end + 4] + b'\xff' * 8 + plain[end + 12:])
    wrong = bytearray(plain)                               # sizes and checksums that lie, in both headers
    for at in range(len(wrong) - 4):
        if wrong[at:at + 4] == b'PK\1\2':
            wrong[at + 16:at + 20] = b'\1\2\3\4'
            wrong[at + 24:at + 28] = struct.pack('<I', 3)
        elif wrong[at:at + 4] == b'PK\3\4':
            wrong[at + 14:at + 18] = b'\1\2\3\4'
            wrong[at + 18:at + 26] = b'\xff' * 8
    h.pack('lies.zip', bytes(wrong))
    h.pack('names.zip', packed({**files, 'assets/minecraft/../../../x': 'bad', '/assets/minecraft/abs': 'bad', 'assets//minecraft/dd': 'bad',
                                'assets/minecraft/' + 'n' * 3000: 'bad', 'assets/minecraft/dir/': ''}))
    for name in sorted(os.listdir(h.path + '/resourcepacks')):
        h.options(['vanilla', 'file/' + name])
        out = h.run(['init', 'read assets/minecraft/a.txt', 'read assets/minecraft/b.txt', 'find a'])
        check(name, (out['init'][0], out['read assets/minecraft/a.txt'][0][:8], out['read assets/minecraft/b.txt'][0]), ('1', '200:aaaa', '4:bbbb'))
        check(name + ' files', sorted(out['find a'][0].split()), ['assets/minecraft/a.txt', 'assets/minecraft/b.txt'])
    # one that would unpack to more than a file may have
    big = Home('big')
    z = zlib.compressobj(9, zlib.DEFLATED, -15)
    data = b''.join(z.compress(bytes(1 << 20)) for _ in range(65)) + z.flush()
    name = b'assets/minecraft/big.txt'
    local = struct.pack('<IHHHHHIIIHH', 0x04034b50, 20, 0, 8, 0, 0, 0, len(data), 1, len(name), 0) + name + data
    central = struct.pack('<IHHHHHHIIIHHHHHII', 0x02014b50, 20, 20, 0, 8, 0, 0, 0, len(data), 1, len(name), 0, 0, 0, 0, 0, 0) + name
    m = meta(NEW).encode()
    ml = struct.pack('<IHHHHHIIIHH', 0x04034b50, 20, 0, 0, 0, 0, 0, len(m), len(m), 11, 0) + b'pack.mcmeta' + m
    mc = struct.pack('<IHHHHHHIIIHHHHHII', 0x02014b50, 20, 20, 0, 0, 0, 0, 0, len(m), len(m), 11, 0, 0, 0, 0, 0, len(local)) + b'pack.mcmeta'
    big.pack('bomb.zip', local + ml + central + mc + struct.pack('<IHHHHIIH', 0x06054b50, 0, 0, 2, 2, len(central + mc), len(local + ml), 0))
    put(big.path + '/jar', {'assets/minecraft/big.txt': 'jar'})
    big.options(['vanilla', 'file/bomb.zip'])
    out = big.run(['init', 'read assets/minecraft/big.txt'])
    check('unpacks to 65 MiB', (out['init'][0], out['read assets/minecraft/big.txt'][0]), ('1', '3:jar'))


def choice():
    """The lists of the screen and what options.txt keeps"""
    h = Home('choice')
    for n, p in {'a': NEW, 'b': NEW, 'c.zip': NEW, 'old': {'pack_format': 10}, 'later': {'min_format': 105, 'max_format': 106}}.items():
        h.pack(n, {'pack.mcmeta': meta(p), 'assets/minecraft/who.txt': n})
    put(h.path + '/jar', {'assets/minecraft/who.txt': 'jar'})

    def ids(lines, **kw):
        r = subprocess.run([RUN], input='\n'.join(lines) + '\nlists\n', capture_output=True, text=True, errors='replace', env={**os.environ, 'RP_HOME': h.path})
        check('ends well', r.returncode, 0)
        two = r.stdout[r.stdout.rindex('lists ='):].split('\n')
        got = [[x.split('|')[0].replace('file/', '') for x in t.split('[')[1:]] for t in two[:2]]
        got[0] = [x for x in got[0] if x not in ('programmer_art', 'high_contrast')]
        return got, r.stdout

    def saved():
        o = dict(x.split(':', 1) for x in open(h.path + '/options.txt').read().splitlines() if ':' in x)
        return json.loads(o['resourcePacks']), json.loads(o['incompatibleResourcePacks'])

    def row(name):
        return ids(['init', 'scan'])[1].rsplit('lists =', 1)[1].split('\n')[0].split('[')[1:].index(
            next(x for x in ids(['init', 'scan'])[1].rsplit('lists =', 1)[1].split('\n')[0].split('[')[1:] if x.startswith(name + '|')))

    everything = ['a', 'b', 'c.zip', 'later', 'old']
    check('nothing chosen', ids(['init', 'scan'])[0], [everything, ['vanilla']])
    check('select', ids(['init', 'scan', 'select %d' % row('file/b'), 'select %d' % row('file/a')])[0][1], ['a', 'b', 'vanilla'])
    base = ['init', 'scan', 'select %d' % row('file/b'), 'select %d' % row('file/a')]
    check('move down', ids(base + ['move 0 1'])[0][1], ['b', 'a', 'vanilla'])
    check('move up', ids(base + ['move 1 -1'])[0][1], ['b', 'a', 'vanilla'])
    check('move out', ids(base + ['move 0 -1', 'move 2 1', 'move 9 1'])[0][1], ['a', 'b', 'vanilla'])
    check('the jar stays', ids(base + ['unselect 2'])[0][1], ['a', 'b', 'vanilla'])
    check('unselect', ids(base + ['unselect 1'])[0], [['b', 'c.zip', 'later', 'old'], ['a', 'vanilla']])
    check('no such row', ids(base + ['unselect 7', 'select 99', 'select -1'])[0][1], ['a', 'b', 'vanilla'])
    check('cancel', ids(base + ['cancel'])[0], [everything, ['vanilla']])
    check('scan keeps', ids(base + ['scan'])[0][1], ['a', 'b', 'vanilla'])
    got, text = ids(base + ['commit', 'commit', 'read assets/minecraft/who.txt', 'apply', 'read assets/minecraft/who.txt', 'save'])
    check('commit says so once', [x for x in text.split('\n') if x.startswith('commit')], ['commit = 1', 'commit = 0'])
    check('active after apply', [x for x in text.split('\n') if x.startswith('read')],
          ['read assets/minecraft/who.txt = 3:jar', 'read assets/minecraft/who.txt = 1:a'])
    check('options', saved(), (['vanilla', 'file/b', 'file/a'], []))
    check('and back', ids(['init', 'scan'])[0][1], ['a', 'b', 'vanilla'])
    got, text = ids(['init', 'clear', 'apply', 'read assets/minecraft/who.txt', 'save'])
    check('clear', (got[1], text.count('clear = 1'), 'read assets/minecraft/who.txt = 3:jar' in text), (['vanilla'], 1, True))
    check('options after clear', saved(), (['vanilla'], []))
    base = ['init', 'scan', 'select %d' % row('file/old'), 'commit', 'save']
    ids(base)
    check('an old one is noted', saved(), (['vanilla', 'file/old'], ['file/old']))
    check('and stays', ids(['init', 'scan'])[0][1], ['old', 'vanilla'])
    h.options(['vanilla', 'file/old', 'file/gone', 'b', 'file/a', 'file/a'])
    got, text = ids(['init', 'read assets/minecraft/who.txt'])
    check('unconfirmed, gone, without file/, twice', got[1], ['a', 'b', 'vanilla'])
    h.options(['file/a', 'vanilla', 'file/b'])
    got, text = ids(['init', 'read assets/minecraft/who.txt'])
    check('one below the jar', (got[1], 'init = 1' in text), (['b', 'vanilla', 'a'], True))
    h.options(['vanilla', 'file/ä"\\ü.zip'])
    h.pack('ä"\\ü.zip', {'pack.mcmeta': meta(NEW)})
    ids(['init', 'commit', 'save'])
    check('odd name', len(saved()[0]), 2)
    check('odd name again', ids(['init'])[0][1][-1], 'vanilla')
    h.options([])
    check('empty list', ids(['init', 'scan'])[0][1], ['vanilla'])
    put(h.path, {'options.txt': 'resourcePacks:[7,{"a":1},"file/a",null]\n'})
    check('odd entries: the option is not read at all', ids(['init', 'scan'])[0][1], ['vanilla'])


def damage(rounds=60):
    """Archives with changed and missing bytes: nothing may end the game"""
    h = Home('damage')
    rng = random.Random(5)
    files = {'pack.mcmeta': meta(NEW, overlays={'entries': [{'directory': 'o', 'formats': 104}]}, filter={'block': [{'path': 'q+'}]}),
             T + 'a.png': png(16, 16), T + 'a.png.mcmeta': '{"animation":{}}', 'o/' + T + 'b.png': png(16, 32), 'assets/minecraft/lang/a.json': '{"a":"b"}'}
    good = [packed(files), packed(files, zipfile.ZIP_STORED)]
    lines = ['init', 'scan', 'lists', 'find assets', 'icon 1 0', 'icon 0 0', 'layers assets/minecraft/lang/a.json'] + ['read ' + T + x for x in ('a.png', 'a.png.mcmeta', 'b.png')]
    alive = 0
    for i in range(rounds):
        b = bytearray(good[i % 2])
        how = i // 2 % 4
        if how == 0:
            b = b[:rng.randrange(len(b))]
        elif how == 1:
            for _ in range(rng.randrange(1, 40)):
                b[rng.randrange(len(b))] = rng.randrange(256)
        elif how == 2:                                     # only the directory and what follows
            at = b.index(b'PK\1\2')
            for _ in range(rng.randrange(1, 12)):
                b[rng.randrange(at, len(b))] = rng.choice((0, 255, rng.randrange(256)))
        else:
            at, n = rng.randrange(len(b)), rng.randrange(1, 60)
            del b[at:at + n]
        h.pack('p.zip', bytes(b))
        h.options(['vanilla', 'file/p.zip'])
        out = h.run(lines, DYLD_INSERT_LIBRARIES='/usr/lib/libgmalloc.dylib', MALLOC_STRICT_SIZE='1')
        alive += out['init'][0] == '1'
    print('damaged archives: %d, of them still packs: %d' % (rounds, alive))


def solid(w, h, rgba):
    return png(w, h, rgba)


def models(rounds=40):
    """Models, block states, atlases and tile sizes from packs, on top of the player's own jar"""
    env = {**os.environ, 'TN': 'packmodel'}
    env.pop('RP_HOME', None)
    subprocess.run(['tools/t.sh', 'respack', 'assets', 'font', 'options', 'json', 'pack', MODEL], cwd=ROOT, check=True, env=env)
    prog = os.path.join(ROOT, 'build', 't_packmodel', 'run')
    h = Home('m_none')
    out = h.run(['load', 'mem', 'time', 'jar'] + ['tile block/stone', 'state minecraft:stone', 'item minecraft:apple'], prog)
    if 'load' not in out:
        print('models: SKIP')
        return
    none = out['load'][0].split()
    jar = out['jar'][0]
    check('without packs', (none[0], none[4:]), ('0', ['16', '16', '64']))
    print('no pack: layers %s, %s us, %s MB' % (none[1:4], out['time'][0], out['mem'][0]))
    M = 'assets/minecraft/'
    red, blue, green, clear = (255, 0, 0, 255), (0, 0, 255, 255), (0, 255, 0, 255), (0, 0, 0, 0)
    cube = lambda t: json.dumps({'parent': 'minecraft:block/cube_all', 'textures': {'all': t}})
    # one small pack with everything
    h = Home('m_small')
    h.pack('low.zip', {
        'pack.mcmeta': meta(NEW),
        T + 'block/stone.png': solid(16, 16, blue), T + 'block/dirt.png': solid(32, 32, red), T + 'block/gravel.png': solid(16, 48, red),
        T + 'block/gravel.png.mcmeta': '{"animation":{"frametime":2}}', T + 'block/sand.png': b'broken', T + 'item/apple.png': solid(8, 24, green),
        'assets/own/textures/block/thing.png': solid(16, 16, green), 'assets/own/models/block/thing.json': cube('own:block/thing'),
        M + 'blockstates/cobblestone.json': '{"variants":{"":{"model":"own:block/thing"}}}',
        M + 'blockstates/oak_log.json': json.dumps({'variants': {'axis=x': {'model': 'own:block/thing'}}}),
        M + 'blockstates/bricks.json': '{"variants":{"nonsense=1":{}}}', M + 'blockstates/glass.json': '{"variants":',
        M + 'models/block/andesite.json': cube('minecraft:other/dark'), T + 'other/dark.png': solid(16, 16, (9, 9, 9, 255)),
        M + 'items/diamond.json': '{"model":{"type":"minecraft:model","model":"own:block/thing"}}',
        M + 'models/item/emerald.json': '{"parent":"minecraft:item/generated","textures":{"layer0":"own:item/gem"}}',
        'assets/own/textures/item/gem.png': solid(16, 16, red), T + 'sheet.png': solid(32, 32, green),
        M + 'atlases/blocks.json': json.dumps({'sources': [
            {'type': 'single', 'resource': 'other/dark'}, {'type': 'minecraft:single', 'resource': 'block/dirt', 'sprite': 'own:renamed'},
            {'type': 'single', 'resource': 'nowhere/at_all'},
            {'type': 'unstitch', 'resource': 'sheet', 'divisor_x': 2, 'divisor_y': 2, 'regions': [
                {'sprite': 'own:part', 'x': 1, 'y': 1, 'width': 1, 'height': 1}, {'sprite': 'own:out', 'x': 1.5, 'y': 0, 'width': 1, 'height': 0.5},
                {'sprite': 'own:zero', 'x': 0, 'y': 0, 'width': 0, 'height': 1}]},
            {'type': 'filter', 'pattern': {'namespace': 'minecraft', 'path': '^block/cobble'}},
            {'type': 'directory', 'source': 'block', 'prefix': 'block/'}, {'type': 'filter', 'pattern': {'path': 'mossy_cobble'}}]}),
        M + 'atlases/items.json': '{"sources":[{"type":"unheard_of"},{"type":"filter","pattern":{}}]}'})
    h.pack('high', {'pack.mcmeta': meta(NEW, filter={'block': [{'namespace': 'minecraft', 'path': 'textures/block/granite.png$'}]}),
                    M + 'blockstates/oak_log.json': json.dumps({'variants': {'axis=z': {'model': 'minecraft:block/stone'}}})})
    h.options(['vanilla', 'file/low.zip', 'file/high'])
    ask = ['load', 'tile block/stone', 'tile block/dirt', 'tile block/gravel', 'tile item/apple', 'tile own:block/thing', 'tile block/sand', 'tile other/dark',
           'tile own:renamed', 'tile own:part', 'tile own:out', 'tile own:zero', 'tile block/cobblestone', 'tile block/mossy_cobblestone', 'tile block/granite',
           'tile own:item/gem', 'tile item/stick', 'tile nowhere/at_all', 'state minecraft:cobblestone', 'state minecraft:oak_log[axis=x]',
           'state minecraft:oak_log[axis=y]', 'state minecraft:oak_log[axis=z]', 'state minecraft:bricks', 'state minecraft:glass', 'state minecraft:andesite',
           'state minecraft:granite', 'item minecraft:diamond', 'item minecraft:emerald', 'state minecraft:sand']
    out = h.run(ask, prog)
    want = {
        'tile block/stone': '16 16 16 0 0000ffff 0', 'tile block/dirt': '32 32 64 2 ff0000ff 0', 'tile block/gravel': '16 16 16 0 ff0000ff 1',
        'tile item/apple': '8 24 64 2 00ff00ff 0', 'tile own:block/thing': '16 16 16 0 00ff00ff 0', 'tile other/dark': '16 16 16 0 090909ff 0',
        'tile own:renamed': '32 32 64 2 ff0000ff 0', 'tile own:part': '16 16 16 0 00ff00ff 0', 'tile own:out': '16 8 64 2 00ff00ff 0', 'tile own:zero': '-',
        'tile block/mossy_cobblestone': '-', 'tile block/granite': '-', 'tile own:item/gem': '16 16 16 1 ff0000ff 0', 'tile nowhere/at_all': '-',
        'state minecraft:cobblestone': 'own:block/thing:6', 'state minecraft:oak_log[axis=x]': 'own:block/thing:6',
        'state minecraft:oak_log[axis=z]': 'block/stone:6', 'state minecraft:andesite': 'other/dark:6',
        'state minecraft:bricks': 'block/bricks:6', 'state minecraft:glass': 'block/glass:6',
        'item minecraft:diamond': '1 own:block/thing:6', 'state minecraft:granite': 'missingno:6'}
    for k, v in want.items():
        check('models: ' + k, out[k][0], v)
    check('models: a broken picture leaves the jar\'s', out['tile block/sand'][0].split()[:4], ['16', '16', '16', '0'])
    check('models: the jar\'s atlas comes first, so the filter works on it and the directory puts it back', out['tile block/cobblestone'][0][:7], '16 16 1')
    check('models: a refused atlas file changes nothing', out['tile item/stick'][0][:9], '16 16 16 ')
    check('models: the third axis is the jar\'s', 'oak_log' in out['state minecraft:oak_log[axis=y]'][0], True)
    check('models: item of the pack', out['item minecraft:emerald'][0].split(':')[0:2], ['1 own', 'item/gem'])
    # whole packs of bigger pictures. Names come from the player's jar, pictures from here
    names = [n for n in zipfile.ZipFile(jar).namelist() if n.startswith((T + 'block/', T + 'item/')) and n.endswith('.png')]
    for side, expect in ((32, 64), (128, 128), (512, 128)):
        h = Home('m_%d' % side)
        picture = {c: solid(side, side, c) for c in (red, blue)}
        h.pack('big.zip', {'pack.mcmeta': meta(NEW), **{n: picture[red if '/block/' in n else blue] for n in names}})
        h.options(['vanilla', 'file/big.zip'])
        out = h.run(['load', 'mem', 'time', 'tile block/stone', 'tile item/stick', 'tile item/apple', 'load'], prog)
        got = out['load'][0].split()
        print('%dx%d pack: layers %s, sides %s, %s us, %s MB' % (side, side, got[1:4], got[4:], out['time'][0], out['mem'][0]))
        check('%d: nothing lost' % side, (got[0], sum(map(int, got[1:4]))), ('0', sum(map(int, none[1:4]))))
        check('%d: side' % side, set(got[4:]), {str(expect)})
        check('%d: pictures' % side, [out[k][0].split()[2] + out[k][0].split()[4] for k in ('tile block/stone', 'tile item/stick')],
              ['%dff0000ff' % expect, '%d0000ffff' % expect])
        check('%d: again' % side, out['load'][1], out['load'][0])
        shutil.rmtree(h.path)
    # one big picture among small ones keeps its size
    h = Home('m_one')
    h.pack('p', {'pack.mcmeta': meta(NEW), T + 'block/stone.png': solid(256, 256, red)})
    h.options(['vanilla', 'file/p'])
    out = h.run(['load', 'tile block/stone', 'tile block/dirt'], prog)
    check('one big one', (out['tile block/stone'][0], out['tile block/dirt'][0][:11]), ('256 256 256 2 ff0000ff 0', '16 16 16 0 '))
    # too much: refused, not the end of the game
    h = Home('m_much')
    h.pack('p', {'pack.mcmeta': meta(NEW), **{M + 'blockstates/stone.json': json.dumps({'variants': {'': [{'model': 'own:m%d' % i} for i in range(70000)]}})},
                 **{'assets/own/models/m1.json': '{}'}})
    h.options(['vanilla', 'file/p'])
    out = h.run(['load'], prog)
    print('70,000 models for one block:', out['load'][0])
    # changed and cut content
    rng = random.Random(7)
    good = {n: d for n, d in packed_files(os.path.join(OUT, 'm_small', 'resourcepacks', 'low.zip')).items()}
    refused = 0
    for i in range(rounds):
        files = dict(good)
        for n in files:
            if n == 'pack.mcmeta' or rng.random() < 0.5:
                continue
            b = bytearray(files[n])
            how = rng.randrange(3)
            if how == 0:
                b = b[:rng.randrange(len(b) + 1)]
            elif how == 1:
                for _ in range(rng.randrange(1, 5)):
                    b[rng.randrange(len(b))] = rng.choice(b'{}[]":,0-1eE.x\\ \0\xff')
            elif not n.endswith('.png'):                    # another value in the same place
                text = b.decode()
                for _ in range(2):
                    a, z = rng.choice([('16', '-1'), ('"', ''), ('1', '99999999999'), ('2', '0'), ('{', '['), ('}', ']'), ('model', 'x'), ('block', '../..'), ('own', 'OWN:'), ('1', '1e400'), ('"', '[["')])
                    text = text.replace(a, z, rng.randrange(1, 3))
                b = text.encode()
            files[n] = bytes(b)
        h = Home('m_bad')
        h.pack('p', files)
        h.options(['vanilla', 'file/p'])
        extra = {'DYLD_INSERT_LIBRARIES': '/usr/lib/libgmalloc.dylib'} if i % 8 == 0 else {}
        out = h.run(ask, prog, **extra)
        refused += out['load'][0] == '-1'
    print('packs with changed content: %d, refused as a whole: %d' % (rounds, refused))


def colours():
    """The biome colours from the packs' colour maps. The game's own maps, given once more by a pack, must give what
    tools/pack worked out from them with the game's own classes; that pack stays below build/"""
    env = {**os.environ, 'TN': 'packbiome', 'RP_HOME': '/nowhere'}
    subprocess.run(['tools/t.sh', 'biomecol', 'respack', 'assets', 'font', 'options', 'json', 'pack', 'density', 'noise', 'rng', 'model', 'mesher', 'blocks',
                    'nbt', 'level', 'world', 'light', 'jmath', 'jobs', 'gfx', 'save'], cwd=ROOT, env=env, stdout=subprocess.DEVNULL, check=True)
    prog = os.path.join(ROOT, 'build', 't_packbiome', 'run')
    def ask(h): return subprocess.run([prog], cwd=ROOT, env={**os.environ, 'RP_HOME': h.path}, stdout=subprocess.PIPE, check=True).stdout
    names = ['grass', 'foliage', 'dry_foliage']
    h = Home('c_none')
    none = ask(h)
    jar = h.run(['jar'], os.path.join(ROOT, 'build', 't_packmodel', 'run'))['jar'][0]
    with zipfile.ZipFile(jar) as z: own = {n: z.read(T + 'colormap/%s.png' % n) for n in names}
    h = Home('c_same')
    h.pack('same', {'pack.mcmeta': meta(NEW), **{T + 'colormap/%s.png' % n: own[n] for n in names}})
    h.options(['vanilla', 'file/same'])
    same = ask(h)
    row = lambda b, r: struct.unpack_from('<256I', b, r * 1024)
    check('colours: the same maps, the same colours', [i for i in range(2048) if none[i*4:i*4+4] != same[i*4:i*4+4]], [])
    shutil.rmtree(h.path)
    h = Home('c_red')
    h.pack('red.zip', {'pack.mcmeta': meta(NEW), T + 'colormap/grass.png': solid(256, 256, (255, 0, 0, 255)), T + 'colormap/foliage.png': solid(2, 2, (0, 255, 0, 255))})
    h.options(['vanilla', 'file/red.zip'])
    red = ask(h)
    check('colours: grass of the first biome of the pack', hex(row(red, 0)[2]), '0xff0000ff')
    check('colours: a map too small', hex(row(red, 1)[2]), hex(0xff18b548))
    for r in (2, 3, 4, 5, 6, 7): check('colours: row %d stays' % r, row(red, r), row(none, r))
    print('colours: %d of 256 grass entries changed' % sum(a != b for a, b in zip(row(red, 0), row(none, 0))))


# ---- texts: Horizon's lang.rs and json.rs once more, from their rules, to compare rplang.s with
class Bad(Exception): pass
class Lenient:
    ENDS = '/\\;#={}[]:, \t\f\r\n'
    def __init__(self, s): self.s, self.i = s, 0
    def ws(self):
        s = self.s
        while self.i < len(s):
            c = s[self.i]
            if c in ' \n\t\r': self.i += 1
            elif s[self.i:self.i + 2] == '/*':
                e = s.find('*/', self.i + 2)
                if e < 0: raise Bad
                self.i = e + 2
            elif c == '#' or s[self.i:self.i + 2] == '//':
                while self.i < len(s):
                    self.i += 1
                    if s[self.i - 1] in '\r\n': break
            else: return c
        return None
    def need(self):
        c = self.ws()
        if c is None: raise Bad
        return c
    def bare(self):
        a = self.i
        while self.i < len(self.s) and self.s[self.i] not in self.ENDS: self.i += 1
        if a == self.i: raise Bad
        return self.s[a:self.i]
    def quoted(self):
        q, out = self.s[self.i], []
        self.i += 1
        while True:
            if self.i >= len(self.s): raise Bad
            c = self.s[self.i]; self.i += 1
            if c == q: break
            if c == '\\':
                if self.i >= len(self.s): raise Bad
                c = self.s[self.i]; self.i += 1
                if c == 'u':
                    h = self.s[self.i:self.i + 4]
                    if len(h) < 4 or any(x not in '0123456789abcdefABCDEF' for x in h): raise Bad
                    self.i += 4
                    c = chr(int(h, 16))
                else: c = {'t': '\t', 'b': '\b', 'n': '\n', 'r': '\r', 'f': '\f'}.get(c, c)
            out.append(c)
        return ''.join(out).encode('utf-16-le', 'surrogatepass').decode('utf-16-le', 'replace')
    def name(self): return self.quoted() if self.need() in '"\'' else self.bare()
    def value(self, depth):
        if depth > 255: raise Bad
        c = self.need()
        if c == '{': return self.object(depth)
        if c == '[':
            self.i += 1
            if self.need() == ']': self.i += 1; return None
            while True:
                c = self.need()
                if c in ',;': self.i += 1; continue
                if c == ']': self.i += 1; return None
                self.value(depth + 1)
                c = self.need(); self.i += 1
                if c == ']': return None
                if c not in ',;': raise Bad
        if c in '"\'': return self.quoted()
        t = self.bare()
        return None if t.lower() == 'null' else t.lower() if t.lower() in ('true', 'false') else t
    def object(self, depth):
        self.i += 1
        out = []
        if self.need() == '}': self.i += 1
        else:
            while True:
                k = self.name()
                c = self.need(); self.i += 1
                if c == '=': self.i += self.s[self.i:self.i + 1] == '>'
                elif c != ':': raise Bad
                out.append((k, self.value(depth + 1)))
                c = self.need(); self.i += 1
                if c == '}': break
                if c not in ',;': raise Bad
        return out if depth == 0 else None


def lang_file(data):
    s = data.decode('utf-8', 'replace')
    p = Lenient(s[1:] if s.startswith('\ufeff') else s)
    try:
        v = p.object(0) if p.ws() == '{' else []
        if p.ws() is not None: return []
    except Bad: return []
    out = []
    for k, t in v:
        if t is None: break
        out.append((k.split('\0')[0], re.sub(r'%([0-9]+\$)?[0-9.]*[df]', lambda m: '%' + (m[1] or '') + 's', t.split('\0')[0])))
    return out


def lang(rounds=300):
    """Texts of packs against the reader above: made-up files, damaged ones, name spaces, the order, old keys"""
    subprocess.run(['tools/t.sh', 'rplang', 'respack', 'assets', 'font', 'options', 'json', 'pack', 'sounds'], cwd=ROOT, stdin=subprocess.DEVNULL,
                   env={**os.environ, 'RP_HOME': '/tmp'}, stdout=subprocess.DEVNULL, check=True)
    prog = os.path.join(ROOT, 'build', 't_rplang', 'run')
    L = 'assets/minecraft/lang/en_us.json'
    r = random.Random(5)
    h = Home('l_none')
    def ask(h, keys, again=False):
        p = subprocess.run([prog], cwd=ROOT, env={**os.environ, 'RP_HOME': h.path}, input=('!\n!\n' * again + ''.join(k + '\n' for k in keys)).encode(), stdout=subprocess.PIPE)
        check('lang: ends well', p.returncode, 0)
        rows = p.stdout.decode().split('\n')
        return rows[0].split(), dict(x.split('=', 1) for x in rows[1:-1] if '=' in x)
    base = ['gui.done', 'gui.cancel', 'menu.quit', 'key.jump', 'made.up']
    head, none = ask(h, base)
    check('lang: no packs, no table', head[3], '0')
    check('lang: unknown', none['made.up'], '(null)')
    jar = h.run(['jar'], os.path.join(ROOT, 'build', 't_packmodel', 'run'))['jar'][0]
    with zipfile.ZipFile(jar) as z: dep = json.loads(z.read('assets/minecraft/lang/deprecated.json'))
    old, new = next((a, b) for a, b in dep['renamed'].items() if ' ' not in a and b not in dep['renamed'])
    gone = dep['removed'][0]
    h.pack('one.zip', {'pack.mcmeta': meta(NEW), L: json.dumps({'gui.done': 'Fertig \u00fc \U0001f600', 'made.up': 'a%d b%5.2f c%1$d %%d %s 100%', old: 'by its old name', gone: 'x'}),
                       'assets/aaa/lang/en_us.json': '{"gui.cancel": "too early", "aaa.x": "ax", "gui.done": "no"}', 'assets/zzz/lang/en_us.json': '{"gui.cancel": "late"}'})
    h.pack('two', {'pack.mcmeta': meta(NEW), L: b"\xef\xbb\xbf# mine\n{menu.quit = 'Go \\\n away'; key.jump => Hop, n: 12.50, 't': TRUE, last: null, after: x}"})
    h.pack('bad', {'pack.mcmeta': meta(NEW), L: '{"gui.done": "broken", "menu.quit": "broken"'})
    h.options(['vanilla', 'file/one.zip', 'file/two', 'file/bad'])
    head, got = ask(h, base + [old, new, gone, 'aaa.x', 'n', 't', 'last', 'after'], True)
    want = {'gui.done': 'Fertig \u00fc \U0001f600', 'made.up': 'a%s b%s c%1$s %%s %s 100%', 'gui.cancel': 'late', 'menu.quit': 'Go \t away', 'key.jump': 'Hop', new: 'by its old name',
            old: '(null)', gone: '(null)', 'aaa.x': 'ax', 'n': '12.50', 't': 'true', 'last': '(null)', 'after': '(null)'}
    for k, v in want.items(): check('lang: ' + k, got.get(k), v)
    h.pack('new.zip', {'pack.mcmeta': meta(NEW), L: json.dumps({new: 'by its new name'})})
    h.options(['vanilla', 'file/new.zip'])
    check('lang: a new name alone', ask(h, [new])[1][new], ask(Home('l_none2'), [new])[1][new])
    # what the reader makes of text that is changed at random
    parts = ['"', "'", '\\', '\\u00e4', '\\ud83d\\ude00', '\\ud83d', '\\ude00x', '\\u12', '{', '}', '[', ']', ',', ';', ':', '=', '=>', '#', '//', '/*', '*/', '/', '\n', '\r', ' ', '\t', 'null',
             'True', 'x', '%d', '%1$d', '%.1f', '%$d', '%', '1', '.', '$', '\0', 'é', '€', '😀', b'\xff', b'\xe2\x28', b'\xf5', b'\xc0\x80']
    good = [b'{"k0":"a","k1":"b %d","k2":"c","k3":[1,{"z":[]}],"k4":"d"}', b"{k0:a;k1='b\\n';/* c */ k2=>\"d\" // e\n,k3:4.5,k4:true}", b'{"k0":"a","k1":"b","k2":"c","k3":"d","k4":"e","k0":"f"}']
    keys = ['k%d' % i for i in range(5)] + ['a', 'b', 'x', '1']
    n, used, texts = 0, 0, []
    for _ in range(rounds * 40):
        t = r.choice(good)
        for _ in range(r.choice([0, 1, 1, 2, 3, 5])):
            i = r.randrange(len(t) + 1)
            x = r.choice(parts)
            t = t[:i] + (x if isinstance(x, bytes) else x.encode()) + t[i + r.choice([0, 0, 1, 2]):]
        texts.append(t)
    for i in range(0, len(texts), 40):       # 40 files at once, each in its own name space with its own keys
        h = Home('l_fuzz')
        want, files = {}, {'pack.mcmeta': meta(NEW)}
        for j, t in enumerate(texts[i:i + 40]):
            t = re.sub(rb'k(?=[0-4])', b'q%02d.k' % j, t)
            files['assets/n%02d/lang/en_us.json' % j] = t
            e = lang_file(t)
            used += bool(e)
            for k, v in e: want[k] = v
        h.pack('p', files)
        h.options(['vanilla', 'file/p'])
        ks = [k for k in want if k and not any(c in k for c in '=\n!\r') and '\ufffd' not in k] + ['q%02d.%s' % (j, k) for j in range(40) for k in keys[:5]]
        got = ask(h, ks)[1]
        for k in ks:
            w = want.get(k, '(null)').replace('\n', '\t')
            g = got.get(k)
            if '\ufffd' in w: w, g = re.sub('\ufffd+', '\ufffd', w), re.sub('\ufffd+', '\ufffd', g or '')
            if w or g: check('lang: %r in file %r' % (k, texts[i + int(k[1:3]) if k[0] == 'q' else i]), g, w)
        n += 1
        shutil.rmtree(h.path)
    h = Home('l_big')
    h.pack('big.zip', {'pack.mcmeta': meta(NEW), L: json.dumps({'made.%d' % i: 'text number %d' % i for i in range(12000)}), 'assets/b/lang/en_us.json': '{' * 300000})
    h.pack('huge.zip', {'pack.mcmeta': meta(NEW), L: b'{"gui.done":"%s"}' % (b'x' * 5000000)})
    h.options(['vanilla', 'file/big.zip', 'file/huge.zip'])
    head, got = ask(h, ['made.0', 'made.11999', 'made.12000', 'gui.done'])
    check('lang: many', got, {'made.0': 'text number 0', 'made.11999': 'text number 11999', 'made.12000': '(null)', 'gui.done': none['gui.done']})
    print('lang: %d changed files, %d of them readable, 12,000 texts in %s us' % (len(texts), used, head[1]))


def ogg(seconds, hz, channels=1):
    """A made-up Ogg Vorbis file, or None without ffmpeg"""
    if not shutil.which('ffmpeg'): return None
    return subprocess.run(['ffmpeg', '-v', 'error', '-f', 'lavfi', '-i', 'sine=frequency=%d:duration=%f:sample_rate=44100' % (hz, seconds), '-ac', '2', '-strict', '-2',
                           '-c:a', 'vorbis', '-f', 'ogg', '-'], stdout=subprocess.PIPE).stdout


def sound_events(layers, exists):
    """Horizon's SoundRegistry from [(name space, text)]: {event: [(kind, name, weight, distance, volume, pitch, flags)]}"""
    def number(v, d, f):
        return f(v) if isinstance(v, (int, float)) and not isinstance(v, bool) else d
    def full(n): return n if ':' in n else 'minecraft:' + n
    events = {}
    for space, text in layers:
        try:
            parsed = []
            for name, d in json.loads(text).items():
                sub = d.get('subtitle')
                if sub is not None and not isinstance(sub, str): raise ValueError
                sounds = []
                for x in d.get('sounds', []):
                    if isinstance(x, str): x = {'name': x}
                    kind = x.get('type', 'file')
                    if kind not in ('file', 'event'): raise ValueError
                    e = (kind, full(x['name']), number(x.get('weight'), 1, int), number(x.get('attenuation_distance'), 16, int), number(x.get('volume'), 1.0, float),
                         number(x.get('pitch'), 1.0, float), (x.get('stream') is True) * 2 + (x.get('preload') is True) * 4 + (kind == 'event'))
                    if not isinstance(x['name'], str) or e[2] <= 0 or not e[4] > 0 or not e[5] > 0: raise ValueError
                    sounds.append(e)
                parsed.append((space + ':' + name, d.get('replace') in (True, 'true'), sounds))
        except (ValueError, KeyError, AttributeError, TypeError): continue
        for name, new, sounds in parsed:
            if new or name not in events: events[name] = []
            events[name] += [x for x in sounds if x[0] == 'event' or exists(x[1])]
    return events


def sounds():
    """sounds.json and .ogg files of packs: every event against the rules above, then playing, damage and reading again"""
    subprocess.run(['tools/t.sh', 'soundev', 'audio', 'jobs', 'sounds', 'pack', 'rng', 'json', 'respack', 'assets', 'font', 'options'], cwd=ROOT, stdin=subprocess.DEVNULL,
                   env={**os.environ, 'TN': 'packsound', 'RP_HOME': '/tmp'}, stdout=subprocess.DEVNULL, check=True)
    prog = os.path.join(ROOT, 'build', 't_packsound', 'run')
    mc = os.environ.get('MCASM_MINECRAFT_DIR') or os.path.expanduser('~/Library/Application Support/minecraft')
    index = json.load(open(os.path.join(mc, 'assets/indexes/36.json')))['objects']
    def own(name): h = index[name]['hash']; return os.path.join(mc, 'assets/objects', h[:2], h)
    game = open(own('minecraft/sounds.json')).read()
    J, S = 'assets/minecraft/sounds.json', 'assets/minecraft/sounds/'
    def ask(h, lines):
        p = subprocess.run([prog], cwd=ROOT, env={**os.environ, 'RP_HOME': h.path}, input='\n'.join(lines) + '\n', stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
        check('sounds: ends well', (p.returncode, p.stderr[-300:]), (0, p.stderr[-300:]))
        rows = p.stdout.split('\n')
        return rows[0], rows[1], dict(x.split(' = ', 1) for x in rows[2:-1] if ' = ' in x)
    beep = ogg(0.3, 440)
    if not beep: print('sounds: no ffmpeg, SKIP'); return
    long = ogg(3, 220)
    one = {'block.stone.break': {'sounds': ['mine/a', {'name': 'dig/stone1', 'volume': 0.5, 'pitch': 1.5, 'weight': 3, 'attenuation_distance': 40}, 'mine/none']},
           'block.stone.step': {'replace': True, 'subtitle': 'x.y', 'sounds': ['mine/a', 'mine/long']}, 'block.stone.hit': {'replace': True},
           'my.own': {'sounds': ['mine/a', {'name': 'extra:horn', 'type': 'event'}, {'name': 'block.stone.break', 'type': 'event'}]},
           'my.loop': {'sounds': [{'name': 'my.loop', 'type': 'event'}, 'mine/a']}, 'block.grass.break': {'replace': 'true', 'sounds': ['extra:horn/one']},
           'ui.button.click': {'sounds': [{'name': 'mine/long', 'stream': True}]}}
    extra = {'horn': {'sounds': [{'name': 'extra:horn/one', 'volume': 0.25}, 'horn/one']}, 'ui.button.click': {'sounds': ['extra:horn/one']}}
    two = {'block.stone.step': {'sounds': ['dig/stone2', {'name': 'extra:bad', 'preload': True}]}, 'my.own': {'sounds': ['step/stone1']}}
    packs = [{J: json.dumps(one), 'assets/extra/sounds.json': json.dumps(extra), S + 'mine/a.ogg': beep, S + 'mine/long.ogg': long, S + 'dig/stone1.ogg': beep,
              'assets/extra/sounds/horn/one.ogg': beep, 'assets/extra/sounds/bad.ogg': b'OggS' + b'\0' * 500},
             {J: json.dumps(two), S + 'mine/a.ogg': long},
             {J: '{"block.stone.break": {"replace": true, "sounds": [{"name": "dig/stone1", "volume": -1}]}}'}, {J: '{"block.stone.break": {"replace": true}'}]
    h = Home('s_none')
    h.options(['vanilla'])
    names = ['minecraft:' + n for n in json.loads(game)]
    names += [n for n in ('minecraft:my.own', 'minecraft:my.loop', 'extra:horn', 'extra:ui.button.click', 'minecraft:no.such')]
    def compare(title, h, layers, files, hidden=lambda n: False):
        def where(n): a, b = n.split(':'); return 'assets/%s/sounds/%s.ogg' % (a, b)
        def exists(n): return where(n) in files or n.startswith('minecraft:') and 'minecraft/sounds/%s.ogg' % n[10:] in index and not hidden(where(n))
        want = sound_events(layers, exists)
        first, again, got = ask(h, names)
        ids = {n: int(got[n].split()[1]) for n in names if got[n].startswith('id')}
        back = {i: n for n, i in ids.items()}
        wrong = 0
        for n in names:
            if n not in want: check(title + n, (got[n] == '' or ' weight 0' in got[n]), True); continue
            rows = got[n].split(' | ')[1:]
            have = []
            for x in rows:
                f = x.split()
                flags = int(f[3], 16)
                if flags & 1: have.append(('event', back.get(int(f[0]), '?'), None, int(f[2]), float(f[4]), float(f[5]), flags))
                elif f[1] != '0': have.append(('file', f[6], int(f[1]), int(f[2]), float(f[4]), float(f[5]), flags))
            def named(e):
                if e[0] == 'event': return (e[0], e[1], None) + tuple(round(v, 4) if isinstance(v, float) else v for v in e[3:])
                p = where(e[1])
                f = p if p in files else '%s.%d' % (index[p[7:]]['hash'][:8], index[p[7:]]['size'])
                return ('file', f) + tuple(round(v, 4) if isinstance(v, float) else v for v in e[2:])
            if have != [named(e) for e in want[n]]:
                wrong += 1
                if wrong < 4: check(title + n, have, [named(e) for e in want[n]])
        check(title + 'wrong events', wrong, 0)
        return first, again, got
    first, again, got = compare('sounds, no packs: ', h, [('minecraft', game)], set())
    print('sounds: %s; %s without packs' % (first, again))
    h = Home('s_packs')
    for i, p in enumerate(packs): h.pack('p%d%s' % (i, '.zip' if i & 1 == 0 else ''), {'pack.mcmeta': meta(NEW), **p})
    h.options(['vanilla'] + ['file/p%d%s' % (i, '.zip' if i & 1 == 0 else '') for i in range(4)])
    files = {n for p in packs for n in p}
    first, again, got = compare('sounds: ', h, [('extra', json.dumps(extra)), ('minecraft', game)] + [('minecraft', p[J]) for p in packs], files)
    print('sounds: %s with 4 packs' % again)
    _, _, got = ask(h, ['>minecraft:block.stone.break', '>minecraft:block.stone.step', '~minecraft:my.loop', '~extra:horn', '~minecraft:ui.button.click', '~minecraft:block.grass.break'])
    count = lambda n: tuple(int(x) for x in got[n].split()[1::2])
    n = len(json.loads(game)['block.stone.break']['sounds'])
    check('sounds: the broken one fails, once', count('>minecraft:block.stone.break')[1] + count('>minecraft:block.stone.step')[1], 1)
    check('sounds: loaded', count('>minecraft:block.stone.break')[0] >= n, True)
    for x in ('minecraft:my.loop', 'extra:horn', 'minecraft:block.grass.break', 'minecraft:ui.button.click'): check('sounds: plays ' + x, count('~' + x)[1:], (0, 1))
    # the same again and again: nothing is left behind
    run = ['~minecraft:my.loop', '~minecraft:block.stone.break', '!'] * 10
    _, _, got = ask(h, run + ['?'])
    a = int(got['?'])
    _, _, got = ask(h, run * 6 + ['?'])
    print('sounds: %d KB after 10 times, %d KB after 60' % (a, int(got['?'])))
    check('sounds: memory stays', int(got['?']) - a < 8000, True)
    # filters
    h = Home('s_filter')
    h.pack('f', {'pack.mcmeta': meta(NEW, filter={'block': [{'namespace': 'minecraft', 'path': 'sounds/dig/stone.*'}]})})
    h.options(['vanilla', 'file/f'])
    compare('sounds, filtered: ', h, [('minecraft', game)], set(), lambda p: p.startswith(S + 'dig/stone'))
    h = Home('s_filter2')
    h.pack('f', {'pack.mcmeta': meta(NEW, filter={'block': [{'path': 'sounds.json'}]}), J: '{"block.stone.hit": {"sounds": ["dig/stone1"]}}'})
    h.options(['vanilla', 'file/f'])
    compare('sounds, without the game\'s list: ', h, [('minecraft', '{"block.stone.hit": {"sounds": ["dig/stone1"]}}')], set())
    # damaged lists and files
    r = random.Random(3)
    from concurrent.futures import ThreadPoolExecutor
    jobs = ThreadPoolExecutor(4)
    runs = []
    for i in range(int(os.environ.get('ROUNDS', 40))):
        h = Home('s_damage%d' % i)
        t = bytearray(json.dumps(one).encode())
        for _ in range(r.randrange(1, 6)):
            k = r.randrange(len(t))
            t[k:k + r.randrange(3)] = r.choice([b'"', b'{', b'}', b'[', b']', b',', b':', b'\\', b'\0', b'9', b'-', b'e', b'\xff', b''])
        o = bytearray(beep)
        for _ in range(r.randrange(1, 30)): o[r.randrange(len(o))] = r.randrange(256)
        h.pack('d', {'pack.mcmeta': meta(NEW), J: bytes(t), S + 'mine/a.ogg': bytes(o[:r.randrange(len(o))] if i % 4 == 0 else o), S + 'mine/long.ogg': bytes(o)})
        h.options(['vanilla', 'file/d'])
        runs.append(jobs.submit(ask, h, ['minecraft:block.stone.break', '>minecraft:block.stone.break', '>minecraft:my.own', '>minecraft:block.stone.step', '~minecraft:my.loop', '~minecraft:ui.button.click', '!', '>minecraft:block.stone.step']))
    for x in runs: x.result()
    for i in range(len(runs)): shutil.rmtree(os.path.join(OUT, 's_damage%d' % i))


def packed_files(path):
    with zipfile.ZipFile(path) as z:
        return {n: z.read(n) for n in z.namelist()}


if not os.environ.get('RP_BUILT'):       # set it to run several of the kinds at once, after one run without
    subprocess.run(['tools/t.sh', 'respack', 'assets', 'font', 'options', 'json'], cwd=ROOT, check=True)
if sys.argv[1:2] == ['damage']:
    damage(int(sys.argv[2]) if len(sys.argv) > 2 else 60)
elif sys.argv[1:2] == ['models']:
    models(int(sys.argv[2]) if len(sys.argv) > 2 else 40)
elif sys.argv[1:2] == ['colours']:
    colours()
elif sys.argv[1:2] == ['sounds']:
    sounds()
elif sys.argv[1:2] == ['lang']:
    lang(int(sys.argv[2]) if len(sys.argv) > 2 else 20)
else:
    ranges()
    stack()
    archives()
    choice()
    damage()
print('respack: %d failures' % failures)
sys.exit(failures > 0)
