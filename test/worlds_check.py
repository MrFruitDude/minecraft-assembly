# The other side of t_worlds.s: worlds_check.py STEP FOLDER. Edits and checks level.dat with a reader of its own.
import fcntl, gzip, os, shutil, struct, sys, time, zlib
from nbtfile import read, write
step, root = sys.argv[1:]
F = root + '/level.dat'
P = root + '/players/data/a01e3843-e521-3998-958a-f459800e4d11.dat'
G = root + '/data/minecraft/world_gen_settings.dat'
R = root + '/dimensions/minecraft/overworld/region'
get = lambda f: read(gzip.open(f).read())
def put(f, L): open(f, 'wb').write(gzip.compress(write(L)))
def load():                             # with the player and the seed's file in it, as the layout before 26.4.1 had them
    L = get(F); D = L['Data'][1]
    assert not {'Player', 'WorldGenSettings'} & set(D)
    D['Player'] = ('C', get(P)); D['WorldGenSettings'] = get(G)['data']
    assert D['singleplayer_uuid'] == D['Player'][1]['UUID'] == ('I', [-1608632253, -450807400, -1786055591, -2146546415])
    assert D['Player'][1]['DataVersion'] == get(G)['DataVersion'] == ('i', 5141)
    return L
def store(L):
    D = L['Data'][1]; put(P, D.pop('Player')[1]); g = get(G); g['data'] = D.pop('WorldGenSettings'); put(G, g); put(F, L)
MARK = ('C', {'who': ('s', 'a mod \U0001f600'), 'n': ('L', [('i', 1), ('i', 2)]), 'a': ('J', [1, -2])})
PLACES = lambda L: (L, L['Data'][1], L['Data'][1]['difficulty_settings'][1], L['Data'][1]['WorldGenSettings'][1], L['Data'][1]['Player'][1])
NEW = 'Umbenannt \u00e9\u20ac\U0001f600'
if step == 'lock':                      # exit 0: this process could take the lock
    f = open(root + '/session.lock', 'r+')
    try: fcntl.flock(f, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError: sys.exit(3)
elif step == 'new':
    D = load()['Data'][1]
    assert D['LevelName'] == ('s', 'Welt \U0001f600'), D['LevelName']
    assert D['GameType'] == D['Player'][1]['playerGameType'] == ('i', 1) and D['allowCommands'] == ('b', 1)
    assert D['difficulty_settings'] == ('C', {'difficulty': ('s', 'hard'), 'hardcore': ('b', 1), 'locked': ('b', 0)})
    assert D['Version'] == ('C', {'Name': ('s', '26.4.1'), 'Id': ('i', 5141), 'Snapshot': ('b', 0), 'Series': ('s', 'main')})
    assert D['horizon_asm:saved'] == D['LastPlayed']
    g = D['WorldGenSettings'][1]
    assert set(g) == {'seed', 'generate_structures', 'bonus_chest', 'dimensions'} and set(g['dimensions'][1]) == {'minecraft:overworld', 'minecraft:the_nether', 'minecraft:the_end'}
    assert g['dimensions'][1]['minecraft:the_nether'] == ('C', {'type': ('s', 'minecraft:the_nether'), 'generator': ('C', {'type': ('s', 'minecraft:noise'),
        'settings': ('s', 'minecraft:nether'), 'biome_source': ('C', {'type': ('s', 'minecraft:multi_noise'), 'preset': ('s', 'minecraft:nether')})})}), g
    assert D['LastPlayed'][0] == 'l' and abs(D['LastPlayed'][1] - time.time() * 1000) < 60000
elif step == 'foreign':                 # another game keeps the player but not our keys
    shutil.copy(F, F + '.ours'); L = get(F); L['Data'][1]['LastPlayed'] = ('l', 1); put(F, L)
elif step == 'dropped':                 # without our entry
    L = get(F); del L['Data'][1]['horizon_asm:saved']; put(F, L)
elif step == 'older':
    L = get(F); L['Data'][1]['DataVersion'] = ('i', 4325); put(F, L)
elif step == 'flat':                    # another kind of world, and back
    shutil.copy(F + '.ours', F); shutil.copy(G, G + '.ours'); g = get(G)
    g['data'][1]['dimensions'][1]['minecraft:overworld'][1]['generator'] = ('C', {'type': ('s', 'minecraft:flat'), 'settings': ('C', {})}); put(G, g)
elif step == 'notflat': os.rename(G + '.ours', G)
elif step == 'oldlayout':               # as this game saved before 26.4.1's layout
    L = load(); D = L['Data'][1]; del D['horizon_asm:saved'], D['singleplayer_uuid'], D['Player'][1]['UUID'], D['Player'][1]['DataVersion']
    seed = D['WorldGenSettings'][1]['seed']; D['WorldGenSettings'] = ('C', {'seed': seed, 'somemod:data': MARK}); put(F, L)
    os.remove(P); os.remove(G); os.rename(R, root + '/region'); os.mkdir(root + '/entities'); open(root + '/entities/r.0.0.mca', 'wb').close(); shutil.rmtree(root + '/dimensions')
elif step == 'twins':                   # the old layout, saved by another game since; the second one has chunks in both places
    for n in ('twin', 'twin2'):
        t = root + '/../' + n; shutil.rmtree(t, ignore_errors=True); shutil.copytree(root, t)
        L = get(t + '/level.dat'); L['Data'][1]['horizon_asm:saved'] = ('l', 5); L['Data'][1]['LastPlayed'] = ('l', 1); put(t + '/level.dat', L)
    r = t + R[len(root):]; os.makedirs(r); shutil.copy(t + '/region/r.0.0.mca', r + '/r.0.0.mca')
elif step == 'apart':                   # nothing was moved
    assert os.path.exists(root + '/region/r.0.0.mca') and os.path.exists(R + '/r.0.0.mca') and os.path.exists(root + '/entities/r.0.0.mca')
elif step == 'newlayout':
    assert os.path.exists(R + '/r.0.0.mca') and os.path.exists(R + '/../entities/r.0.0.mca') and not os.path.exists(root + '/region') and not os.path.exists(root + '/entities')
elif step == 'broken': open(F, 'wb').write(b'no gzip')
elif step == 'back': os.rename(F + '.ours', F)
elif step == 'packs': L = get(F); L['Data'][1]['DataPacks'] = MARK; put(F, L)
elif step == 'packs0': assert get(F)['Data'][1]['DataPacks'] == MARK
elif step == 'packs1': assert get(F)['Data'][1]['DataPacks'] == ('C', {'Enabled': ('s', 'mine')}) and gzip.open(F).read().count(b'DataPacks') == 1
elif step == 'player':
    a = gzip.open(P).read(); b = open(root + '/../player.nbt', 'rb').read()
    assert a == b and b'PortalCooldown\0\0\0\7' in a and b'somemod:data' in a, (len(a), len(b))
elif step in ('nether', 'end', 'overworld', 'nowhere'):
    p = get(P); p.pop('Dimension', 0)
    if step != 'nowhere': p['Dimension'] = ('s', 'minecraft:' + step.replace('nether', 'the_nether').replace('end', 'the_end'))
    put(P, p)
elif step == 'rename':                  # another program changes the name and adds what we do not know
    L = load()
    for c in PLACES(L): c['somemod:data'] = MARK
    L['Data'][1]['LevelName'] = ('s', NEW)
    store(L)
elif step == 'renamed':
    L = load()
    assert L['Data'][1]['LevelName'] == ('s', NEW), L['Data'][1]['LevelName']
    for i, c in enumerate(PLACES(L)): assert c.get('somemod:data') == MARK, i
elif step.startswith('mode'):           # modeXY: GameType X, playerGameType Y or - for none
    L = load(); D = L['Data'][1]
    D['GameType'] = ('i', int(step[4])); D['Player'][1].pop('playerGameType')
    if step[5] != '-': D['Player'][1]['playerGameType'] = ('i', int(step[5]))
    D['Player'][1]['horizon_asm:mode'] = ('i', 7)
    store(L)
elif step.startswith('is'):             # isX: both say X, and the old key is gone
    D = load()['Data'][1]; X = ('i', int(step[2]))
    assert D['GameType'] == D['Player'][1]['playerGameType'] == X and 'horizon_asm:mode' not in D['Player'][1], D['GameType']
elif step == 'unknown':                 # the one chunk of r.0.0 gets a block this game does not have
    n = R + '/r.0.0.mca'; b = bytearray(open(n, 'rb').read())
    at = [struct.unpack_from('>I', b, 4 * i)[0] for i in range(1024)]
    (i,) = [i for i in range(1024) if at[i]]; o = (at[i] >> 8) * 4096
    size, kind = struct.unpack_from('>IB', b, o); assert kind == 2
    c = zlib.decompress(b[o+5:o+4+size]); assert b'minecraft:air' in c
    c = zlib.compress(c.replace(b'minecraft:air', b'minecraft:xyz')); assert len(c) + 5 <= (at[i] & 255) * 4096
    b[o:o+5+len(c)] = struct.pack('>IB', len(c) + 1, 2) + c
    open(n, 'wb').write(b)
elif step == 'b':                       # the second world has nothing of the first
    L = load(); D = L['Data'][1]
    assert b'somemod' not in write(L) and 'Umbenannt' not in repr(L) and set(L) == {'Data'}
    assert D['LevelName'] == ('s', 'B') and D['GameType'] == D['Player'][1]['playerGameType'] == ('i', 0)
    assert D['difficulty_settings'] == ('C', {'difficulty': ('s', 'easy'), 'hardcore': ('b', 0), 'locked': ('b', 0)})
    assert D['allowCommands'] == ('b', 0) and D['initialized'] == ('b', 0) and 'spawn' not in D and D['WorldGenSettings'][1]['seed'] == ('l', 0)
else: sys.exit('no such step')
