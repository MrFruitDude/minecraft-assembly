#!/usr/bin/env python3
"""guestfile.py <folder of the modules' .o files> <output folder>: guests' player files. Builds t_guestfile.s with all modules but
main, gives the host and the guests files with something of their own under every key a module reads, and compares: the host's
file is the same before and after the guests' turns, a guest's file has his own and nothing of the others'."""
import glob, gzip, hashlib, os, shutil, struct, subprocess, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from nbtfile import read, write
OBJ, OUT = sys.argv[1:3]
ROOT = os.getcwd(); HERE = os.path.dirname(os.path.abspath(__file__)); SRC = os.path.join(os.path.dirname(HERE), 'src')
LIBS = '-lz -framework Metal -framework AppKit -framework QuartzCore -framework Foundation -framework CoreGraphics -framework AudioToolbox -framework Security'.split()
bad = []
def check(ok, what, *seen):
    print('%s  %s' % ('ok  ' if ok else 'FAIL', what), *(() if ok else ('  seen:',) + seen), flush=True)
    if not ok: bad.append(what)

shutil.rmtree(OUT, ignore_errors=True); os.makedirs(OUT)
exe = OUT + '/run'
for f in ('t_guestfile', 'harness'):
    turn = ['-Wa,-defsym,GC_TURN=1'] if '_gc_turn' in open(SRC + '/gamecmd.s').read() else []
    subprocess.run(['clang', '-arch', 'arm64', *turn, '-I', SRC + '/inc', '-I', SRC, '-I', 'build/gen', '-c', '%s/%s.s' % (HERE, f), '-o', '%s/%s.o' % (OUT, f)], check=True)
subprocess.run(['clang', '-arch', 'arm64', *[o for o in sorted(glob.glob(OBJ + '/*.o')) if os.path.basename(o) != 'main.o'],
                OUT + '/t_guestfile.o', OUT + '/harness.o', '-o', exe, *LIBS], check=True)
W = OUT + '/world'
def run(*a):
    r = subprocess.run([exe, *a], capture_output=True, text=True, cwd=ROOT, timeout=90)
    if r.returncode: print(r.stdout[-1500:], r.stderr[-500:]); bad.append('ended with %d' % r.returncode)
    return r.stdout
def path(u): return '%s/players/data/%s-%s-%s-%s-%s.dat' % (W, u[:8], u[8:12], u[12:16], u[16:20], u[20:])
def load(u): return read(gzip.open(path(u)).read())
def differ(a, b): return ['%s: %.120r / %.120r' % (k, a.get(k), b.get(k)) for k in sorted(set(a) | set(b)) if a.get(k) != b.get(k)]

run('make', W)
h = bytearray(hashlib.md5(b'OfflinePlayer:Host').digest()); h[6] = h[6] & 15 | 48; h[8] = h[8] & 63 | 128; HOST = h.hex()
base = load(HOST)

def boat(n): return ('C', {'Attach': ('I', [n] * 4), 'Entity': ('C', {'id': ('s', 'minecraft:oak_boat'), 'Pos': ('L', [('d', n + .5), ('d', 64.), ('d', 2.5)]), 'mark': ('i', n)})})
def item(what, n, slot): return ('C', {'Slot': ('b', slot), 'id': ('s', 'minecraft:' + what), 'count': ('i', n)})
def file(n, uuid, **more):
    """a player whose every value is his own: n is 1 to 9"""
    t = dict(base)
    t.update({'UUID': ('I', list(struct.unpack('>4i', bytes.fromhex(uuid)))), 'Pos': ('L', [('d', n + .25), ('d', 70. + n), ('d', -n - .25)]),
              'Motion': ('L', [('d', .01 * n), ('d', 0.), ('d', -.01 * n)]), 'Rotation': ('L', [('f', 10. * n), ('f', float(n))]), 'PortalCooldown': ('i', 100 + n),
              'Tags': ('L', [('s', 'tag%d' % n)]), 'RootVehicle': boat(n), 'other_mod:thing': ('C', {'n': ('i', n)}), 'horizon_asm:time_since_rest': ('i', 1000 * n),
              'Inventory': ('L', [item('diamond', n, n)]), 'EnderItems': ('L', [item('emerald', n, n)]), 'XpLevel': ('i', n), 'XpTotal': ('i', 10 * n), 'XpSeed': ('i', 77 * n),
              'Score': ('i', 11 * n), 'foodLevel': ('i', 10 + n), 'SelectedItemSlot': ('i', n - 1), 'Health': ('f', 10. + n), 'playerGameType': ('i', 0),
              'warden_spawn_tracker': ('C', {'warning_level': ('i', n % 4), 'ticks_since_last_warning': ('i', 100 * n), 'cooldown_ticks': ('i', n)}),
              'entered_nether_pos': ('L', [('d', float(n)), ('d', 60.), ('d', float(n))]), 'seenCredits': ('b', n & 1),
              'raid_omen_position': ('I', [n, 64, n]), 'recipeBook': ('C', {'recipes': ('L', [('s', 'minecraft:' + ['stick', 'torch', 'chest', 'ladder', 'bowl'][n % 5])]), 'toBeDisplayed': ('L', []),
                  'isGuiOpen': ('b', n & 1), 'isFilteringCraftable': ('b', n >> 1 & 1)}),
              'attributes': ('L', [('C', {'id': ('s', 'minecraft:luck'), 'base': ('d', float(n))}), ('C', {'id': ('s', 'other_mod:thing%d' % n), 'base': ('d', float(n))})]),
              'ShoulderEntityLeft': ('C', {'id': ('s', 'minecraft:parrot'), 'Variant': ('i', n % 5)}),
              'respawn': ('C', {'pos': ('I', [n, 65, n]), 'dimension': ('s', 'minecraft:overworld'), 'yaw': ('f', 0.), 'pitch': ('f', 0.), 'forced': ('b', 1)})})
    t.update(more); return t
def put(u, t):
    with gzip.open(path(u), 'wb') as f: f.write(write(t))
G = {k: ('%x' % (i + 10)) * 32 for i, k in enumerate(('one', 'two', 'nether', 'fast', 'nowhere', 'old'))}; G['new'] = '01234567' * 4; G['cut'] = '89abcdef' * 4
put(HOST, file(1, HOST))
put(G['one'], file(2, G['one'])); put(G['two'], file(3, G['two']))
put(G['nether'], file(4, G['nether'], Dimension=('s', 'minecraft:the_nether')))
put(G['fast'], file(5, G['fast'], Motion=('L', [('d', 10.5), ('d', -10.), ('d', -11.)])))
t = file(6, G['nowhere']); del t['Pos']; put(G['nowhere'], t)
put(G['old'], file(7, G['old'], DataVersion=('i', 100)))
put(G['cut'], file(8, G['cut'])); b = open(path(G['cut']), 'rb').read(); open(path(G['cut']), 'wb').write(b[:len(b) // 2])
before = {k: os.path.exists(path(u)) and open(path(u), 'rb').read() for k, u in dict(G, host=HOST).items()}
was = {k: load(u) for k, u in G.items() if k not in ('new', 'cut')}
order = ['one', 'two', 'new', 'nether', 'fast', 'nowhere', 'old', 'cut', 'one']
out = run('go', W, *[G[k] for k in order], HOST)
says = [l for l in out.split('\n') if l.startswith('guest ')]
print('\n'.join(says))
a, b = read(open(W + '/a.nbt', 'rb').read()), read(open(W + '/b.nbt', 'rb').read())
check(a == b, 'the host has nothing of the guests', *differ(a, b))
for k, want in (('one', 'load 1 save 0 at 2.25 72 -2.25 cooldown 102'), ('two', 'load 1 save 0 at 3.25 73 -3.25 cooldown 103'), ('new', 'load 0 save 0 at 0.5 64 0.5 cooldown 5'),
                ('nether', 'load 2 save 0 at 0.5 64 0.5 cooldown 104'), ('fast', 'load 1 save 0 at 5.25 75 -5.25 cooldown 105'), ('nowhere', 'load 2 save 0 at 0.5 64 0.5 cooldown 106'),
                ('old', 'load -1 save -1 at 0.5 64 0.5 cooldown 5'), ('cut', 'load -1 save -1 at 0.5 64 0.5 cooldown 5')):
    check(says[order.index(k)] == 'guest ' + want, 'guest %s' % k, says[order.index(k)])
check(says[-1].startswith('guest load -1 save -1'), "a guest with the host's UUID gets nothing", says[-1])
for k in ('old', 'cut'): check(open(path(G[k]), 'rb').read() == before[k], 'the file of guest %s is as it was' % k)
check(open(path(HOST), 'rb').read() == before['host'], "the host's file was not written")
def plain(t):
    """without what is left out when it is 0; the attributes have no order"""
    t = dict(t); t.pop('previousPlayerGameType', 0); t['recipeBook'] = ('C', {k: v for k, v in t['recipeBook'][1].items() if v != ('b', 0)})
    if 'attributes' in t: t['attributes'] = ('L', sorted(t['attributes'][1], key=str))
    return t
def same(what, a, b, *but):
    a, b = plain(a), plain(b)
    check({k for k in set(a) | set(b) if a.get(k) != b.get(k)} == set(but), what, *differ(a, b))
same("the host's file would be as it was", file(1, HOST), a)
PLACE = 'Pos', 'Motion'
for k, but in (('one', ()), ('two', ()), ('nether', PLACE + ('Dimension',)), ('fast', ('Motion',)), ('nowhere', PLACE)):
    same('the file of guest %s is as it was%s' % (k, but and ' but for ' + ', '.join(but) or ''), was[k], load(G[k]), *but)
check(load(G['fast'])['Motion'][1] == [('d', 0.), ('d', -10.), ('d', 0.)], 'a Motion over 10 is none', load(G['fast'])['Motion'])
# t_guestfile.s does not set the vitals of a new player: serve.s does
same('the file of a new guest has nothing of the others', base, load(G['new']), 'UUID', 'Air', 'Fire', 'Health', 'PortalCooldown', 'XpSeed', 'foodLevel', 'foodSaturationLevel')
if not bad: shutil.rmtree(OUT)
print('%d failed' % len(bad) if bad else 'all ok'); sys.exit(bool(bad))
