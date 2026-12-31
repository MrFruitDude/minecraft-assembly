"""Make Backup and Reset Icon of src/worldman.s against real folders: what Python's zipfile reads back is what was there.
usage: worldman.py BINARY SCRATCH     the binary: test/worldman.sh. Expected values: title/world_management.rs of Horizon"""
import calendar, fcntl, os, random, shutil, subprocess, sys, time, zipfile

BIN, T = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2])
bad = []


def check(name, ok, seen=''):
    if not ok: bad.append(name); print('FAIL  %s   seen: %s' % (name, str(seen)[:400]))
def run(folder, do='backup', **more):
    env = dict(os.environ, WM_DO=do, WM_SAVES=T + '/saves', WM_FOLDER=folder, TZ='America/Montreal', **{k: str(v) for k, v in more.items()})
    r = subprocess.run([BIN], env=env, capture_output=True, text=True, timeout=60)
    l = r.stdout.splitlines() or ['nothing']
    check('the program ends well (%s)' % folder, r.returncode == 0, (r.returncode, r.stdout, r.stderr))
    return l[0].split(' ', 2)[2] if l[0].startswith('ok ') else None, l[0]
def zips(): return sorted(os.listdir(T + '/backups')) if os.path.isdir(T + '/backups') else []
def write(world, name, data):
    p = '%s/saves/%s/%s' % (T, world, name); os.makedirs(os.path.dirname(p), exist_ok=True); open(p, 'wb').write(data)
def tree(world):
    root = '%s/saves/%s' % (T, world)
    return {world + '/' + os.path.relpath(os.path.join(d, f), root): open(os.path.join(d, f), 'rb').read()
            for d, _, fs in os.walk(root) for f in fs if f != 'session.lock'}
def same(name, world, path):
    with zipfile.ZipFile(path) as z:
        check(name + ': every sum is right', z.testzip() is None)
        got = {i.filename: z.read(i) for i in z.infolist()}; want = tree(world)
        check(name + ': the same files', sorted(got) == sorted(want), (sorted(set(got) ^ set(want))))
        check(name + ': the same bytes', got == want)
        i = z.infolist()[0]
        check(name + ': the head', (i.compress_type, i.date_time, i.external_attr >> 16) == (8, (1980, 1, 1, 0, 0, 0), 0o100644), (i.compress_type, i.date_time, oct(i.external_attr >> 16)))
    r = subprocess.run(['unzip', '-tqq', path], capture_output=True, text=True, env=dict(os.environ, LC_ALL='en_US.UTF-8')); check(name + ': unzip agrees', r.returncode == 0, r.stdout + r.stderr)


shutil.rmtree(T, ignore_errors=True); os.makedirs(T + '/saves')
R = random.Random(5)
write('A World', 'level.dat', b'level' * 50); write('A World', 'icon.png', b'\x89PNG'); write('A World', 'session.lock', b'\x26\x03'); write('A World', 'empty', b'')
write('A World', 'region/r.0.0.mca', R.randbytes(65536)); write('A World', 'region/r.-1.0.mca', R.randbytes(200001) + bytes(3000000))
write('A World', 'data/deep/er/session.lock', b'not here either'); write('A World', 'data/exact', bytes(65536 * 2)); write('A World', 'données/été.txt', 'é'.encode()); os.makedirs(T + '/saves/A World/nothing')
for i in range(300): write('A World', 'many/%03d-%s' % (i, 'x' * (i % 90)), R.randbytes(i))
NOW = calendar.timegm((2026, 7, 2, 12, 5, 7))      # 08:05:07 in Montreal
p, l = run('A World', WM_NOW=NOW)
check('its name', p == T + '/backups/2026-07-02_08-05-07_A World.zip', l)
if p: check('its size', l.split()[1] == str(os.path.getsize(p)), l); same('a backup', 'A World', p)
if p: check('only the name that needs it says UTF-8', {i.filename for i in zipfile.ZipFile(p).infolist() if i.flag_bits & 0x800} == {n for n in tree('A World') if not n.isascii()})
q, l = run('A World', WM_NOW=NOW); check('a second one of that second', q == T + '/backups/2026-07-02_08-05-07_A World (1).zip', l)
q, l = run('A World', WM_NOW=NOW); check('and a third', q == T + '/backups/2026-07-02_08-05-07_A World (2).zip', l)
if q: check('the same bytes each time', open(p, 'rb').read() == open(q, 'rb').read())
q, l = run('A World', WM_NOW=NOW + 1, WM_BIG=70000)
if q:
    same('zip64', 'A World', q); check('it is zip64', b'PK\x06\x06' in open(q, 'rb').read()[-200:] and b'PK\x06\x07' in open(q, 'rb').read()[-60:])
else: check('zip64', 0, l)
check('the plain one is not', p and b'PK\x06\x06' not in open(p, 'rb').read()[-200:])
q, l = run('A World', WM_NOW=0); check('the time of now', q and abs(time.mktime(time.strptime(os.path.basename(q)[:19], '%Y-%m-%d_%H-%M-%S')) - time.time()) < 4 * 86400, l)
os.makedirs(T + '/saves/Été 1'); q, l = run('Été 1', WM_NOW=NOW)
check('a world without a file', q and zipfile.ZipFile(q).namelist() == [], l)
write('Été 1', 'a', b'1'); q, l = run('Été 1', WM_NOW=NOW)
if q: same('a name beyond ASCII', 'Été 1', q)
check('and its name', q and q.endswith('/2026-07-02_08-05-07_Été 1 (1).zip'), l)

had = zips()
write('Links', 'level.dat', b'x'); os.symlink('/etc/hosts', T + '/saves/Links/data')
check('a link is refused', run('Links')[1] == 'failed Cannot back up symbolic link: %s/saves/Links/data' % T, run('Links')[1])
check('and no zip is left', zips() == had, zips())
os.symlink(T + '/saves/A World', T + '/saves/Top')
check('a world that is a link', run('Top')[1] == 'failed World folder is not a directory')
check('no such world', run('Nobody')[1] == 'failed No such file or directory (os error 2)', run('Nobody')[1])
for n in ('..', '.', '', 'A World/region'): check('no folder of the saves: %r' % n, run(n)[1] == 'failed Invalid world folder', run(n)[1])
with open(T + '/saves/A World/session.lock', 'r+b') as f:
    fcntl.flock(f, fcntl.LOCK_EX)
    for do in ('backup', 'reset'): check('open in another game: ' + do, run('A World', do)[1] == 'failed %s/saves/A World is already open in another instance' % T, run('A World', do)[1])
check('its picture is still there', os.path.exists(T + '/saves/A World/icon.png'))
write('A World', '.chunk-convert-world', b'native')
check('a conversion that is not finished', 'unfinished chunk storage conversion; re-run' in run('A World')[1], run('A World')[1]); os.remove(T + '/saves/A World/.chunk-convert-world')
write('A World', 'secret', b'1'); os.chmod(T + '/saves/A World/secret', 0)
check('a file that cannot be read', run('A World')[1] == 'failed Permission denied (os error 13)', run('A World')[1]); check('leaves no zip', zips() == had, zips()); os.remove(T + '/saves/A World/secret')

before = tree('A World')
check('Reset Icon', run('A World', 'reset')[1].startswith('ok')); after = tree('A World')
check('takes the picture and nothing else', set(before) - set(after) == {'A World/icon.png'} and all(before[k] == after[k] for k in after))
check('a second time there is none', run('A World', 'reset')[1] == 'failed No such file or directory (os error 2)')

shutil.rmtree(T + '/backups'); open(T + '/backups', 'w').write('not a directory')
check('a file in the place of the backups', run('A World')[1] == 'failed File exists (os error 17)', run('A World')[1])
check('that file stays', open(T + '/backups').read() == 'not a directory')
print('worldman: %d failures' % len(bad))
if not bad: shutil.rmtree(T)
sys.exit(bool(bad))
