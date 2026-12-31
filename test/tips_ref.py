#!/usr/bin/env python3
"""What the components of a stack say in its tooltip, for test/t_tips.s: item_tooltip.rs and stations.rs build_stack_tooltip_lines of Horizon.
  tips_ref.py make   writes build/t_tips/cases.txt
  tips_ref.py        holds build/t_tips/lines.txt against the lines worked out here, letter by letter with color and slant."""
import json, os, pathlib, re, sys, zipfile
ROOT = pathlib.Path(__file__).resolve().parent.parent; D = ROOT / 'build/t_tips'
MC = pathlib.Path(os.environ.get('MCASM_MINECRAFT_DIR') or pathlib.Path.home() / 'Library/Application Support/minecraft')
JARS = [p for p in (MC / 'versions').glob('*26.4.1*/*.jar') if 'assets/minecraft/lang/en_us.json' in zipfile.ZipFile(p).namelist()]
if not JARS: print('SKIP: no Minecraft install'); sys.exit()
JARFILE = zipfile.ZipFile(JARS[0]); LANG = json.loads(JARFILE.read('assets/minecraft/lang/en_us.json'))
for a, b in json.loads(JARFILE.read('assets/minecraft/lang/deprecated.json'))['renamed'].items():
    if a in LANG: LANG[b] = LANG.pop(a)
W, G, D8, B, R, GREEN, PURPLE, AQUA, YELLOW = 'f78' + '9c25be'


def T(key, *a):
    """a translation as segments; an argument is a text or segments"""
    s = LANG.get(key, key); out = []; n = 0
    for p in re.split(r'(%(?:\d+\$)?s|%%)', s):
        if p == '%%': p = '%'
        elif re.fullmatch(r'%(\d+\$)?s', p):
            i = int(p[1:-2]) - 1 if '$' in p else n; n += '$' not in p; v = a[i] if i < len(a) else ''
            out += v if isinstance(v, list) else [(str(v), None, None)]; continue
        out.append((p, None, None))
    return out


def L(color, *parts, slant=False):
    """a line: parts without a color of their own take this one"""
    out = []
    for p in parts:
        for t, c, i in p if isinstance(p, list) else [(p, None, None)]: out += [(ch, c or color, slant if i is None else i) if ch != ' ' else (ch, 'f', False) for ch in t]
    return out


def S(text, color=None, slant=None): return [(text, color, slant)]
def name(item): return LANG.get('item.minecraft.' + item) or LANG['block.minecraft.' + item]
def N(item, color=W): return L(color, name(item))


def attr(kind, op, amount, key, color=None):
    return L(color or {'plus': B, 'take': R, 'equals': GREEN}[kind], ' ' if kind == 'equals' else '', T(f'attribute.modifier.{kind}.{op}', amount, T('attribute.name.' + key)))
def group(g): return [[], L(G, T('item.modifiers.' + g))]
SWORD = group('mainhand') + [attr('equals', 0, 7, 'attack_damage'), attr('equals', 0, '1.6', 'attack_speed')]
def mod(a, amount, op='add_value', slot='mainhand', id='x:y'): return '{type:"%s",id:"%s",amount:%sd,operation:"%s",slot:"%s"}' % (a, id, amount, op, slot)
def tag(name):
    out = []
    for v in json.loads(JARFILE.read(f'data/minecraft/tags/block/{name}.json'))['values']:
        v = v if isinstance(v, str) else v['id']; out += tag(v[11:]) if v[0] == '#' else [v[10:]]
    return sorted(out)


star = 'item.minecraft.firework_star.'; rocket = 'item.minecraft.firework_rocket.'; cross = 'item.minecraft.crossbow.projectile.'
def spawner(): return [[], L(G, T('block.minecraft.spawner.desc1')), L(B, ' ', T('block.minecraft.spawner.desc2'))]
def loaded(item, *more, color=W, slant=False, text=None):
    return [L(W, T(cross + 'single', S('[' + (text or name(item)) + ']', color, slant)))] + [L(G, '  ', l) for l in more]
SIGN = '{messages:[%s],color:"%s",has_glowing_text:%s}'

# (item, components, lines)
CASES = [
    # names
    ('stick', '[custom_name="Twig"]', [L(W, 'Twig', slant=True)]),
    ('stick', '[custom_name={text:"Red",color:"red",italic:false,extra:[{text:" and blue",color:"blue"}," end"]}]',
     [L(R, 'Red') + L('9', ' and blue') + L(R, ' end')]),
    ('stick', '[custom_name={translate:"item.minecraft.apple"},rarity="epic"]', [L('d', name('apple'), slant=True)]),
    ('stick', '[item_name={text:"Wand",color:"gold"},rarity="rare"]', [L('6', 'Wand')]),
    ('stick', '[item_name={text:"Wand"},rarity="uncommon"]', [L(YELLOW, 'Wand')]),
    ('player_head', '[profile="Somebody"]', [L(YELLOW, T('block.minecraft.player_head.named', 'Somebody')), L(G, T('component.profile.dynamic'))]),
    ('player_head', '[profile={name:"Somebody",id:[I;1,2,3,4],properties:[{name:"textures",value:"x"}]}]', [L(YELLOW, T('block.minecraft.player_head.named', 'Somebody'))]),
    ('player_head', '[profile={name:"Somebody"}]', [L(YELLOW, T('block.minecraft.player_head.named', 'Somebody')), L(G, T('component.profile.dynamic'))]),
    ('player_head', '[profile={name:"Somebody",id:[I;1,2,3,4]}]', [L(YELLOW, T('block.minecraft.player_head.named', 'Somebody'))]),
    ('shield', '[base_color="lime"]', [L(W, T('item.minecraft.shield.lime'))]),
    ('potion', '[item_name="Never",potion_contents="minecraft:water"]', [L(W, T('item.minecraft.potion.effect.water')), L(G, T('effect.none'))]),
    # hiding
    ('stick', '[lore=["a"],tooltip_display={hide_tooltip:true}]', []),
    ('stick', '[lore=["a"],tooltip_display={hidden_components:["minecraft:lore"]}]', [N('stick')]),
    ('diamond_sword', '[enchantments={"minecraft:sharpness":1},tooltip_display={hidden_components:["minecraft:enchantments","minecraft:attribute_modifiers"]}]', [L(AQUA, name('diamond_sword'))]),
    ('potion', '[potion_contents="minecraft:swiftness",tooltip_display={hidden_components:["minecraft:potion_contents"]}]', [L(W, T('item.minecraft.potion.effect.swiftness'))]),
    ('leather_helmet', '[dyed_color=255,tooltip_display={hidden_components:["minecraft:dyed_color","minecraft:attribute_modifiers"]}]', [N('leather_helmet')]),
    ('stick', '[unbreakable={},tooltip_display={hidden_components:["minecraft:unbreakable"]}]', [N('stick')]),
    # lore
    ('stick', '[lore=["plain",{text:"gold",color:"gold",italic:false},{text:"",extra:["a",{text:"b",color:"red",bold:false}]}]]',
     [N('stick'), L('5', 'plain', slant=True), L('6', 'gold'), L('5', 'a', slant=True) + L(R, 'b', slant=True)]),
    ('stick', '[unbreakable={},intangible_projectile={}]', [N('stick'), L(G, T('item.intangible')), L(B, T('item.unbreakable'))]),
    ('stick', '[container_loot={loot_table:"minecraft:chests/simple_dungeon"}]', [N('stick'), L(W, T('item.container.loot_table.unknown'))]),
    # fish
    ('tropical_fish_bucket', '[tropical_fish/pattern="flopper",tropical_fish/base_color="gray",tropical_fish/pattern_color="blue"]',
     [N('tropical_fish_bucket'), L(G, T('entity.minecraft.tropical_fish.predefined.2'), slant=True)]),
    ('tropical_fish_bucket', '[tropical_fish/pattern="kob",tropical_fish/base_color="lime",tropical_fish/pattern_color="red"]',
     [N('tropical_fish_bucket'), L(G, T('entity.minecraft.tropical_fish.type.kob'), slant=True), L(G, T('color.minecraft.lime'), ', ', T('color.minecraft.red'), slant=True)]),
    ('tropical_fish_bucket', '[tropical_fish/pattern="betty",tropical_fish/base_color="lime",tropical_fish/pattern_color="lime"]',
     [N('tropical_fish_bucket'), L(G, T('entity.minecraft.tropical_fish.type.betty'), slant=True), L(G, T('color.minecraft.lime'), slant=True)]),
    # crossbows
    ('crossbow', '[charged_projectiles=[{id:"minecraft:arrow",count:1}]]', [N('crossbow')] + loaded('arrow')),
    ('crossbow', '[charged_projectiles=[{id:"minecraft:arrow",count:1},{id:"minecraft:arrow",count:1},{id:"minecraft:arrow",count:1}]]',
     [N('crossbow'), L(W, T(cross + 'multiple', 3, name('arrow')))]),
    ('crossbow', '[charged_projectiles=[{id:"minecraft:arrow",count:1,components:{"minecraft:custom_name":"Dart","minecraft:enchantments":{"minecraft:punch":2},"minecraft:lore":["far"]}},{id:"minecraft:spectral_arrow",count:1}]]',
     [N('crossbow')] + loaded('', L(G, T('enchantment.minecraft.punch'), ' ', T('enchantment.level.2')), L('5', 'far', slant=True), color=AQUA, slant=True, text='Dart') + loaded('spectral_arrow')),
    ('crossbow', '[charged_projectiles=[{id:"minecraft:firework_rocket",count:1,components:{"minecraft:fireworks":{flight_duration:2b,explosions:[{shape:"star",colors:[I;11743532]}]}}}]]',
     [N('crossbow')] + loaded('firework_rocket', L(G, T(rocket + 'flight_duration', 2)), L(G, T(rocket + 'single_star', T(star + 'shape.star'))), L(G, '  ', T(star + 'red')))),
    # rockets and stars
    ('firework_rocket', '', [N('firework_rocket'), L(G, T(rocket + 'flight_duration', 1))]),
    ('firework_rocket', '[fireworks={flight_duration:3b,explosions:[{shape:"creeper",colors:[I;1973019,15790320],fade_colors:[I;1234],has_trail:true},{shape:"creeper",colors:[I;1973019,15790320],fade_colors:[I;1234],has_trail:true},{shape:"burst",colors:[I;4312372],has_twinkle:true}]}]',
     [N('firework_rocket'), L(G, T(rocket + 'flight_duration', 3)), L(G, T(rocket + 'multiple_stars', 2, T(star + 'shape.creeper'))),
      L(G, '  ', T(star + 'black'), ', ', T(star + 'white')), L(G, '  ', T(star + 'fade_to'), ' ', T(star + 'custom_color')), L(G, '  ', T(star + 'trail')),
      L(G, T(rocket + 'single_star', T(star + 'shape.burst'))), L(G, '  ', T(star + 'lime')), L(G, '  ', T(star + 'flicker'))]),
    ('firework_star', '[firework_explosion={shape:"large_ball",colors:[I;2437522],has_trail:true,has_twinkle:true}]',
     [N('firework_star'), L(G, T(star + 'shape.large_ball')), L(G, T(star + 'blue')), L(G, T(star + 'trail')), L(G, T(star + 'flicker'))]),
    # cubes and signs
    ('sulfur_cube_bucket', '[sulfur_cube_content={id:"minecraft:stone",count:1}]', [N('sulfur_cube_bucket'), L(G, T('entity.minecraft.sulfur_cube.content', name('stone')), slant=True)]),
    ('oak_sign', '[sign_text_front=' + SIGN % ('"a",{text:"b",color:"red"},"",""', 'black', '0b') + ']',
     [N('oak_sign'), L(G, T('sign.front_text')), L(W, '  a'), L(W, '  ') + L(R, 'b'), L(W, '  '), L(W, '  ')]),
    ('oak_sign', '[sign_text_back=' + SIGN % ('"","","",""', 'black', '0b') + ']', [N('oak_sign')]),
    ('oak_sign', '[sign_text_back=' + SIGN % ('"","","",""', 'black', '1b') + ']', [N('oak_sign'), L(G, T('sign.back_text'))] + [L(W, '  ')] * 4),
    # spawners
    ('spawner', '', [N('spawner')] + spawner()),
    ('spawner', '[block_entity_data={id:"minecraft:mob_spawner",SpawnData:{entity:{id:"minecraft:pig"}}}]', [N('spawner'), L(G, T('entity.minecraft.pig'))]),
    ('trial_spawner', '[block_entity_data={id:"minecraft:trial_spawner",SpawnData:{entity:{}}}]', [N('trial_spawner')] + spawner()),
    # adventure mode
    ('stick', '[can_break={blocks:"minecraft:stone"},can_place_on=[{blocks:["minecraft:dirt","minecraft:stone","minecraft:dirt"]}]]',
     [N('stick'), [], L(G, T('item.canBreak')), L(D8, name('stone')), [], L(G, T('item.canPlace')), L(D8, name('dirt')), L(D8, name('stone'))]),
    ('stick', '[can_break=[{blocks:"#minecraft:planks"},{blocks:"oak_planks"},{blocks:"minecraft:tnt"}]]',
     [N('stick'), [], L(G, T('item.canBreak'))] + [L(D8, name(b)) for b in tag('planks') + ['tnt']]),
    ('stick', '[can_break=[{blocks:"minecraft:stone"},{state:{lit:"true"}}]]', [N('stick'), [], L(G, T('item.canBreak')), L(G, T('item.canUse.unknown'))]),
    # attributes
    ('diamond_sword', '', [N('diamond_sword')] + SWORD),
    ('diamond_hoe', '', [N('diamond_hoe')] + group('mainhand') + [attr('equals', 0, 1, 'attack_damage'), attr('equals', 0, 4, 'attack_speed')]),
    ('netherite_boots', '', [N('netherite_boots')] + group('feet') + [attr('plus', 0, 3, 'armor'), attr('plus', 0, 3, 'armor_toughness'), attr('plus', 0, 1, 'knockback_resistance')]),
    ('diamond_sword', '[attribute_modifiers=[]]', [N('diamond_sword')]),
    ('diamond_sword', '[!attribute_modifiers]', [N('diamond_sword')]),
    ('stick', '[attribute_modifiers=[' + ','.join((mod('minecraft:max_health', 2.5), mod('minecraft:attack_damage', 3, id='minecraft:base_attack_damage'), mod('minecraft:movement_speed', -.125, 'add_multiplied_base', 'head'),
        mod('minecraft:gravity', .25, 'add_multiplied_total', 'armor'), mod('minecraft:burning_time', 1, slot='armor'), mod('minecraft:luck', 0, slot='legs'), mod('minecraft:scale', -.555, slot='any'))) + ']]',
     [N('stick')] + group('any') + [attr('take', 0, '0.56', 'scale', G)] + group('mainhand') + [attr('plus', 0, '2.5', 'max_health'), attr('equals', 0, 4, 'attack_damage')]
     + group('head') + [attr('take', 1, '12.5', 'movement_speed')] + group('armor') + [attr('plus', 2, 25, 'gravity', G), attr('plus', 0, 1, 'burning_time', R)]),
    ('diamond_pickaxe', '[enchantments={"minecraft:efficiency":5}]', [L(AQUA, name('diamond_pickaxe')), L(G, T('enchantment.minecraft.efficiency'), ' ', T('enchantment.level.5'))] + group('mainhand')
     + [attr('equals', 0, 5, 'attack_damage'), attr('equals', 0, '1.2', 'attack_speed'), attr('plus', 0, 26, 'mining_efficiency')]),
    ('stick', '[enchantments={"minecraft:swift_sneak":2}]', [L(AQUA, name('stick')), L(G, T('enchantment.minecraft.swift_sneak'), ' ', T('enchantment.level.2'))] + group('legs') + [attr('plus', 0, '0.3', 'sneaking_speed')]),
    ('stick', '[enchantments={"minecraft:depth_strider":3}]', [L(AQUA, name('stick')), L(G, T('enchantment.minecraft.depth_strider'), ' ', T('enchantment.level.3'))] + group('feet') + [attr('plus', 0, 1, 'water_movement_efficiency')]),
    # trims
    ('iron_chestplate', '[trim={pattern:"minecraft:coast",material:"minecraft:gold"},tooltip_display={hidden_components:["minecraft:attribute_modifiers"]}]',
     [N('iron_chestplate'), L(G, T('item.minecraft.smithing_template.upgrade')), L(G, ' ', T('trim_pattern.minecraft.coast')), L(G, ' ', T('trim_material.minecraft.gold'))]),
]


BLANK = ' ', W, False                                                  # nobody sees its color


def read(s):
    """a line with codes as letters with color and slant; other styles count as they stand"""
    out, c, i, k = [], W, False, 0
    while k < len(s):
        if s[k] == '§' and k + 1 < len(s):
            x = s[k + 1]; k += 2
            if x in '0123456789abcdef': c, i = x, False
            elif x == 'r': c, i = W, False
            elif x == 'o': i = True
            else: c += x
            continue
        out.append((s[k], c, i) if s[k] != ' ' else BLANK); k += 1
    return out


def show(l): return ''.join(a if k and l[k - 1][1:] == b else f'<{b[0]}{"/" * b[1]}>{a}' for k, (a, *b) in enumerate(map(lambda x: (x[0], tuple(x[1:])), l)) for b in b) if l else '(empty)'


if sys.argv[1:] == ['make']:
    D.mkdir(exist_ok=True); (D / 'cases.txt').write_text(''.join(f'{i} {c}\n' for i, c, _ in CASES))
    sys.exit()
got = [[read(l) for l in t.split('\n')[:-1]] for t in (D / 'lines.txt').read_text().split('\1')[:-1]]
bad = 0 if len(got) == len(CASES) else 1; n = 0
if bad: print(len(got), 'tooltips for', len(CASES), 'cases')
for (item, comps, want), have in zip(CASES, got):
    n += len(want)
    if have != want:
        bad += 1; print(item, comps)
        for k in range(max(len(have), len(want))):
            h, w = (show(x[k]) if k < len(x) else '-' for x in (have, want)); print('   ' if h == w else ' * ', h, '' if h == w else '   should be   ' + w)
print(f'tips_ref: {len(got)} tooltips, {n} lines, {bad} failures'); sys.exit(bool(bad))
