#!/usr/bin/env python3
"""Compiles tools/pack/java/*Export.java against the player's own client jar and runs them into build/pack/export.
Heavy: about a minute. build.py runs it. Only exporters whose inputs changed run again.
Also runs Mojang's own data reports once; the tests check the pack against them."""
import hashlib, json, os, shutil, subprocess, sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SHA1 = 'c51ee711a01fe08367403248f57ab6be85b372ac'  # the official 26.4.1 client
MC = os.environ.get('MCASM_MINECRAFT_DIR') or os.path.expanduser('~/Library/Application Support/minecraft')
JDK = os.environ.get('MCASM_JDK') or '/Library/Java/JavaVirtualMachines/jdk-25.jdk/Contents/Home'
OUT = os.path.join(ROOT, 'build/pack/export')
WORK = os.path.join(ROOT, 'build/pack/work')
SRC = os.path.join(ROOT, 'tools/pack/java')
# Horizon's own exporters that write one file: class -> output, readable as ctx.export(output)
HORIZON_EXPORTS = {'VanillaBlockBehaviourExporter': 'block-behaviours.json', 'VanillaEntityModelExporter': 'entity-models.json',
                   'VanillaMobDataExporter': 'mob-data.json',
                   'VanillaStructureBlockExporter': 'structure-blocks.json'}
# What is kept of Mojang's reports: path in the report folder -> file in OUT
REPORTS = {'blocks.json': 'report_blocks.json', 'registries.json': 'report_registries.json',
           'biome_parameters/minecraft/overworld.json': 'report_biomes_overworld.json',
           'biome_parameters/minecraft/nether.json': 'report_biomes_nether.json'}
HORIZON = os.path.join(ROOT, 'reference/horizon/mods/horizon/src/test/java')


def sha1(path):
    h = hashlib.sha1()
    with open(path, 'rb') as f:
        while b := f.read(1 << 20):
            h.update(b)
    return h.hexdigest()


def client_jar():
    """The official jar in any version folder of the player's install, or exit."""
    base = os.path.join(MC, 'versions')
    for v in sorted(os.listdir(base)):
        d = os.path.join(base, v)
        if os.path.isdir(d):
            for n in sorted(os.listdir(d)):
                p = os.path.join(d, n)
                if n.endswith('.jar') and os.path.getsize(p) > 40e6 and sha1(p) == SHA1:
                    return p
    sys.exit('No official Minecraft 26.4.1 client jar found in ' + base)


def classpath(jar):
    """The jar and the macOS libraries its version file pins, each checked against its hash."""
    with open(os.path.join(MC, 'versions/26.4.1/26.4.1.json')) as f:
        libs = json.load(f)['libraries']
    cp = [jar]
    for l in libs:
        a = l.get('downloads', {}).get('artifact')
        if not a:
            continue
        p = os.path.join(MC, 'libraries', a['path'])
        if not os.path.exists(p) and l.get('rules'):
            continue  # another system's natives
        if sha1(p) != a['sha1']:
            sys.exit('Library does not match its official hash: ' + p)
        cp.append(p)
    return ':'.join(cp)


def key(path):
    """Cache key of one exporter: its source and the jar."""
    h = hashlib.sha256(SHA1.encode())
    with open(path, 'rb') as f:
        h.update(f.read())
    return h.hexdigest()


def source(n):
    return os.path.join(HORIZON, 'dev/horizonlab/parity', n + '.java') if n in HORIZON_EXPORTS else os.path.join(SRC, n + '.java')


def stale():
    """Exporters (and 'reports') that have to run."""
    todo = []
    for n in sorted(os.listdir(SRC)):
        if n.endswith('Export.java'):
            stamp = os.path.join(OUT, n[:-5] + '.key')
            if not os.path.exists(stamp) or open(stamp).read() != key(source(n[:-5])):
                todo.append(n[:-5])
    for n in HORIZON_EXPORTS:
        stamp = os.path.join(OUT, n + '.key')
        if not os.path.exists(stamp) or open(stamp).read() != key(source(n)):
            todo.append(n)
    if not all(os.path.exists(os.path.join(OUT, f)) for f in ['reports.key', *REPORTS.values()]):
        todo.append('reports')
    return todo


def main():
    todo = stale()
    if not todo:
        return
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(WORK, exist_ok=True)
    jar = client_jar()
    cp = classpath(jar)
    java = [JDK + '/bin/java', '-Xmx2g', '-Djava.awt.headless=true']
    failed = []
    for n in todo:
        print('export:', n, flush=True)
        if n == 'reports':
            gen = os.path.join(WORK, 'generated')
            shutil.rmtree(gen, ignore_errors=True)
            r = subprocess.run(java + ['-cp', cp, 'net.minecraft.data.Main', '--reports', '--output', gen], cwd=WORK)
            if r.returncode == 0:
                for f, to in REPORTS.items():
                    shutil.copy(os.path.join(gen, 'reports', f), os.path.join(OUT, to))
                shutil.rmtree(gen)
        else:
            classes = os.path.join(WORK, 'classes_' + n)
            shutil.rmtree(classes, ignore_errors=True)
            os.makedirs(classes)
            r = subprocess.run([JDK + '/bin/javac', '-proc:none', '-nowarn', '-encoding', 'UTF-8', '-cp', cp,
                                '-sourcepath', HORIZON, '-d', classes, source(n)], cwd=WORK)
            if r.returncode == 0:
                main_args = [n, OUT]
                if n in HORIZON_EXPORTS:
                    main_args = ['dev.horizonlab.parity.' + n, os.path.join(OUT, HORIZON_EXPORTS[n]), jar]
                r = subprocess.run(java + ['-cp', classes + ':' + cp] + main_args, cwd=WORK)
        if r.returncode:
            failed.append(n)
            continue
        with open(os.path.join(OUT, n + '.key'), 'w') as f:
            f.write('ok' if n == 'reports' else key(source(n)))
    if failed:
        sys.exit('export failed: ' + ' '.join(failed))


if __name__ == '__main__':
    main()
