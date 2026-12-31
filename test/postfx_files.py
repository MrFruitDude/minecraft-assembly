"""Input for t_postfx.s in build/t_postfx/in: the chains of the player's own jar, broken ones and a made-up one, each as N.json, and
what the pass list has to be (N.px, empty: refused), packed here by other code than postfx.s.   python3 -I test/postfx_files.py"""
import copy, json, os, struct, sys, zipfile
R = os.path.dirname(os.path.dirname(os.path.abspath(__file__))); sys.path.insert(0, R + '/tools/pack')
import export
D = R + '/build/t_postfx/in'; os.makedirs(D, exist_ok=True)
KINDS = [('invert', 'InvertConfig'), ('blit', 'BlitConfig'), ('bits', 'BitsConfig'), ('color_convolve', 'ColorConfig'), ('box_blur', 'BlurConfig'), ('spiderclip', 'SpiderConfig')]
bare = lambda n: n.removeprefix('minecraft:')


def block(us, room):
    """post_chain.rs pack_block"""
    b = b''
    for u in us:
        v = u['value'] if isinstance(u['value'], list) else [u['value']]
        align = {1: 4, 2: 8, 3: 16, 4: 16}[len(v)]
        b += bytes(-len(b) % align) + struct.pack('<%df' % len(v), *v)
    assert len(b) <= room; return b.ljust(room, b'\0')


def pack(c):
    names = ['main']; out = b''
    def pic(n):
        if bare(n) not in names: names.append(bare(n))
        return names.index(bare(n))
    for p in c['passes']:
        k = [n for n, _ in KINDS].index(bare(p['fragment_shader'])[5:]); turned = bare(p['vertex_shader']) == 'post/rotscale'; o = pic(p['output']); src = [0, 0]; flags = int(turned)
        for i in p['inputs']:
            w = ['In', 'Blur'].index(i['sampler_name']); src[w] = pic(i['target']); flags |= (2 << w) * bool(i.get('bilinear'))
        out += struct.pack('<8I', k, flags, *src, o, 0, 0, 0) + block(p['uniforms']['RotScaleConfig'] if turned else [], 32) + block(p['uniforms'][KINDS[k][1]], 64)
    return struct.pack('<4I', len(c['passes']), len(names), 0, 0) + out


z = zipfile.ZipFile(export.client_jar()); chains = {n: json.loads(z.read('assets/minecraft/post_effect/%s.json' % n)) for n in ('creeper', 'spider', 'invert')}
files = [(json.dumps(c, indent=i), pack(c)) for i, c in zip((None, 1, 2), chains.values())]
mix = {'targets': {'a': {}, 'b': {}}, 'passes': [  # vec3 after a float, names without a namespace, screenquad, the second picture smooth
    {'vertex_shader': 'core/screenquad', 'fragment_shader': 'post/box_blur', 'inputs': [{'sampler_name': 'In', 'target': 'main'}], 'output': 'minecraft:a', 'uniforms': {'BlurConfig': [{'type': 'float', 'value': -1.5e-1}, {'type': 'vec3', 'value': [1, 2, 3]}, {'type': 'float', 'value': 4}, {'type': 'vec2', 'value': [5, 6.25]}]}},
    {'vertex_shader': 'post/rotscale', 'fragment_shader': 'post/spiderclip', 'inputs': [{'sampler_name': 'Blur', 'target': 'a', 'bilinear': True}, {'sampler_name': 'In', 'target': 'minecraft:main', 'bilinear': False}], 'output': 'b', 'uniforms': {'RotScaleConfig': [{'type': 'vec4', 'value': [1, 2, 3, 4]}, {'type': 'vec4', 'value': [5, 6, 7, 8.5]}], 'SpiderConfig': [{'type': 'vec4', 'value': [9, 8, 7, 6]}]}},
    {'vertex_shader': 'core/screentriangle', 'fragment_shader': 'post/blit', 'inputs': [{'sampler_name': 'In', 'target': 'b'}], 'output': 'main', 'uniforms': {'BlitConfig': [{'type': 'vec4', 'value': [1, 1, 1, 1]}]}}]}
files.append((json.dumps(mix), pack(mix)))
def broken(change):
    c = copy.deepcopy(chains['creeper']); change(c); files.append((json.dumps(c), b''))
broken(lambda c: c['passes'][0].update(fragment_shader='minecraft:post/other'))
broken(lambda c: c['passes'][0].update(vertex_shader='minecraft:post/other'))
broken(lambda c: c['passes'][0].update(output='minecraft:main'))                       # reads what it writes
broken(lambda c: c['passes'][1].update(output='third'))                                # the world never comes back
broken(lambda c: c['passes'][0]['inputs'][0].pop('target'))
broken(lambda c: c['passes'][0]['uniforms'].clear())
broken(lambda c: c['passes'][0]['uniforms']['ColorConfig'][0].update(type='int', value=1))
broken(lambda c: c['passes'][0]['uniforms']['ColorConfig'].extend([{'type': 'vec4', 'value': [1, 2, 3, 4]}] * 2))  # too long
broken(lambda c: c['passes'][0]['uniforms']['ColorConfig'][1].update(value=[1, 2]))
broken(lambda c: c.update(passes=[]))
broken(lambda c: c.update(passes=c['passes'] * 9))                                     # 18 passes
files.append((json.dumps(chains['creeper'])[:-9], b''))                                # cut off
for i, (j, p) in enumerate(files):
    open('%s/%d.json' % (D, i), 'w').write(j); open('%s/%d.px' % (D, i), 'wb').write(p)
print(len(files), 'files')
