# The other side of t_moves.s: moves_check.py STEP FOLDER. Worlds in the layout before 26.4.1, half moved ones, and players' files.
import gzip, hashlib, os, shutil, sys, uuid
from nbtfile import read, write
step, root = sys.argv[1:]
get = lambda f: read(gzip.open(f).read())
def put(f, L): open(f, 'wb').write(gzip.compress(write(L)))
def offline(name):
    b = bytearray(hashlib.md5(b'OfflinePlayer:' + name.encode()).digest()); b[6] = b[6] & 15 | 48; b[8] = b[8] & 63 | 128; return uuid.UUID(bytes=bytes(b))
ints = lambda u: ('I', [int.from_bytes(u.bytes[i:i+4], 'big', signed=True) for i in (0, 4, 8, 12)])
PLAYER, NOTCH, ACCOUNT, OTHER = offline('Player'), offline('Notch'), uuid.UUID('01234567-89ab-cdef-0123-456789abcdef'), offline('Friend')
assert str(PLAYER) == 'a01e3843-e521-3998-958a-f459800e4d11'
F = lambda r: r + '/level.dat'
P = lambda r, u, end='.dat': '%s/players/data/%s%s' % (r, u, end)
G = lambda r: r + '/data/minecraft/world_gen_settings.dat'
DIM = '/dimensions/minecraft/overworld'
PARTS = ('entities', 'asm_chunks', 'region')
def old(r):                             # as this game saved before: folders at the top, player and seed in level.dat
    L = get(F(r)); D = L['Data'][1]; p = get(P(r, PLAYER)); g = get(G(r))
    for k in ('horizon_asm:saved', 'singleplayer_uuid'): del D[k]
    for k in ('UUID', 'DataVersion'): del p[k]
    D['Player'] = ('C', p); D['WorldGenSettings'] = ('C', {'seed': g['data'][1]['seed']}); put(F(r), L)
    os.rename(r + DIM + '/region', r + '/region')
    for d in PARTS[:2]: os.mkdir(r + '/' + d); open(r + '/' + d + '/r.0.0.mca', 'wb').write(d.encode())
    open(r + '/asm_chunks/journal', 'wb').write(b'cut short')   # a save entsave.s has yet to finish
    for d in ('dimensions', 'players', 'data'): shutil.rmtree(r + '/' + d)
    for f in os.listdir(r):
        if f.startswith('level.dat_'): os.remove(r + '/' + f)
def whole(r, new):                      # every file once, in one place or the other
    for d in PARTS:
        a, b = (os.path.exists(q + '/' + d + '/r.0.0.mca') for q in (r, r + DIM)); assert a != b and (b or not new), (r, d, a, b)
        assert d == 'region' or open((r + DIM if b else r) + '/' + d + '/r.0.0.mca').read() == d
    a, b = (os.path.exists(q + '/region') for q in (r, r + DIM)); assert a or open(r + DIM + '/asm_chunks/journal').read() == 'cut short', r
    D = get(F(r))['Data'][1]
    if 'Player' in D: assert not new and 'WorldGenSettings' in D, r
    else:
        assert D['singleplayer_uuid'] == ints(PLAYER) == get(P(r, PLAYER))['UUID'] and get(G(r))['data'][1]['seed'] == ('l', 77), r
        assert 'Player' in get(F(r) + '_old')['Data'][1] or new, r
def player(r, u, x, name=None):         # a player's file with this place
    p = get(P(r, name or PLAYER)); p['UUID'] = ints(u); p['Pos'][1][0] = ('d', float(x)); put(P(r, u), p)
def names(r, u):
    L = get(F(r)); L['Data'][1].pop('singleplayer_uuid', 0)
    if u: L['Data'][1]['singleplayer_uuid'] = ints(u)
    put(F(r), L)
def at(r, u): p = get(P(r, u)); assert p['UUID'] == ints(u); return p['Pos'][1][0][1]
def named(r, u): return get(F(r))['Data'][1]['singleplayer_uuid'] == ints(u)
if step == 'old': old(root)
elif step == 'all':                     # what every kill has left, and what the next start has made of it
    n = 0
    for d in sorted(os.listdir(root)):
        if d.startswith('killed_'): whole(root + '/' + d, False); n += 1
        if d.startswith('after_'): whole(root + '/' + d, True)
    assert n > 20, n; print('moves: killed at %d places' % n, file=sys.stderr)
elif step == 'both': os.makedirs(root + DIM + '/region'); open(root + DIM + '/region/r.5.5.mca', 'wb').close()
elif step == 'stillboth': assert os.path.exists(root + '/region/r.0.0.mca') and os.path.exists(root + DIM + '/region/r.5.5.mca') and 'Player' in get(F(root))['Data'][1]
elif step == 'notyet': assert os.path.exists(root + '/region/r.0.0.mca') and not os.path.exists(root + DIM + '/region')
elif step == 'onlyold': os.replace(F(root), F(root) + '_old')
elif step == 'account':                 # moved to the account, the offline files put aside
    assert named(root, ACCOUNT) and at(root, ACCOUNT) == 8.5 and not os.path.exists(P(root, PLAYER))
    assert get(P(root, PLAYER, '.dat_offline'))['UUID'] == ints(PLAYER)
elif step in ('newer', 'older'):        # both have a file; the account's is newer or older
    names(root, PLAYER); player(root, PLAYER, 20, ACCOUNT); player(root, ACCOUNT, 30, ACCOUNT)
    os.utime(P(root, ACCOUNT), (1.7e9, 1.7e9 + (0.5 if step == 'newer' else -0.5))); os.utime(P(root, PLAYER), (1.7e9, 1.7e9))
elif step == 'other': names(root, OTHER); player(root, OTHER, 40, ACCOUNT); player(root, ACCOUNT, 50, ACCOUNT); shutil.copy(P(root, OTHER), root + '/other')
elif step == 'otherkept': assert named(root, ACCOUNT) and at(root, ACCOUNT) == 40 and open(P(root, OTHER), 'rb').read() == open(root + '/other', 'rb').read()
elif step == 'othergone': names(root, OTHER); player(root, ACCOUNT, 60, ACCOUNT); os.remove(P(root, OTHER))
elif step == 'server':                  # nobody is named and only somebody else has been here
    names(root, None); player(root, OTHER, 70, ACCOUNT); shutil.copy(P(root, OTHER), root + '/other')
    for f in os.listdir(root + '/players/data'):
        if not f.startswith(str(OTHER)): os.remove(root + '/players/data/' + f)
elif step == 'broken': names(root, OTHER); open(P(root, ACCOUNT), 'wb').write(b'no gzip')
elif step == 'isbroken': assert open(P(root, ACCOUNT), 'rb').read() == b'no gzip'
elif step == 'notch': assert named(root, NOTCH) and at(root, NOTCH) == 8.5
else: sys.exit('no such step')
