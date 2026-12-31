"""itemwire.s against a real server: every component on an item, our saved form next to the server's own.

    tools/mpserver/start.sh --seed 5 --distance 4 -- python3 -B test/remote_items.py
    python3 -B test/remote_items.py wire        without a server: our own stacks to the wire and back, then damaged bytes
"""
import struct, sys, time

import remote_live as live


class Reader:                           # NBT -> (type, value); compounds as dicts, lists as lists
    def __init__(self, data):
        self.d, self.at = data, 0

    def take(self, n):
        self.at += n
        return self.d[self.at - n:self.at]

    def num(self, f):
        return struct.unpack('>' + f, self.take(struct.calcsize(f)))[0]

    def text(self):
        return self.take(self.num('H')).decode('utf-8', 'surrogatepass').encode('utf-16', 'surrogatepass').decode('utf-16')

    def value(self, t):
        if t in (1, 2, 3, 4, 5, 6):
            return 'bhilfd'[t - 1], self.num('bhiqfd'[t - 1])
        if t == 8:
            return self.text()
        if t == 9:
            k, n = self.num('B'), self.num('i')
            out = [self.value(k) for _ in range(n)]
            return [v[''] if isinstance(v, dict) and list(v) == [''] else v for v in out]
        if t == 10:
            out = {}
            while k := self.num('B'):
                name = self.text()
                if name in out:
                    name += ' again'                # what is there twice shows as a difference
                out[name] = self.value(k)
            return out
        kind = {7: 'b', 11: 'i', 12: 'q'}[t]
        return [('l' if kind == 'q' else kind, self.num(kind)) for _ in range(self.num('i'))]


def blob(data):
    r = Reader(data)
    assert r.num('B') == 10 and r.text() == ''
    out = r.value(10)
    assert r.at == len(data), 'bytes left over'
    return out


def snbt(s):                            # the server's text -> the same values
    at = 0

    def blank():
        nonlocal at
        while at < len(s) and s[at] in ' \n':
            at += 1

    def word():
        nonlocal at
        blank()
        if s[at] in '"\'':
            q, out = s[at], ''
            at += 1
            while s[at] != q:
                if s[at] == '\\':
                    at += 1
                    if s[at] == 'n':
                        out += '\n'
                        at += 1
                        continue
                out += s[at]
                at += 1
            at += 1
            return out, True
        begin = at
        while at < len(s) and s[at] not in ',:]} ;\n':
            at += 1
        return s[begin:at], False

    def value():
        nonlocal at
        blank()
        if s[at] == '{':
            at += 1
            out = {}
            while True:
                blank()
                if s[at] == '}':
                    at += 1
                    return out
                if s[at] == ',':
                    at += 1
                    continue
                key = word()[0]
                blank()
                assert s[at] == ':', s[at - 20:at + 20]
                at += 1
                out[key] = value()
        if s[at] == '[':
            at += 1
            if s[at:at + 2] in ('B;', 'I;', 'L;'):
                at += 2
            out = []
            while True:
                blank()
                if s[at] == ']':
                    at += 1
                    return out
                if s[at] == ',':
                    at += 1
                    continue
                out.append(value())
        w, quoted = word()
        if quoted:
            return w
        if w in ('true', 'false'):
            return 'b', int(w == 'true')
        kind = w[-1].lower()
        try:
            if kind in 'bsl':
                return {'s': 'h'}.get(kind, kind), int(w[:-1])
            if kind in 'fd':
                return kind, struct.unpack('>f', struct.pack('>f', float(w[:-1])))[0] if kind == 'f' else float(w[:-1])
            return ('d', float(w)) if '.' in w or 'e' in w else ('i', int(w))
        except ValueError:
            return w

    return value()


ITEMS = r'''
diamond_sword[custom_name={text:"Käse 🧀",color:"gold",bold:true},lore=["one",{text:"two",color:"red"},[{text:"a"},"b"]],enchantments={sharpness:5,looting:2,mending:1},rarity=epic,damage=100,repair_cost=3]
diamond_pickaxe[enchantments={efficiency:5,unbreaking:3},unbreakable={},item_name={translate:"block.minecraft.stone"}]
enchanted_book[stored_enchantments={protection:4,"minecraft:silk_touch":1}]
leather_chestplate[dyed_color=16711935,trim={material:"minecraft:gold",pattern:"minecraft:sentry"},attribute_modifiers=[{type:"minecraft:armor",id:"a:b",amount:7.5,operation:"add_value",slot:"chest"},{type:"minecraft:max_health",id:"c",amount:0.25,operation:"add_multiplied_base",display:{type:"hidden"}},{type:"minecraft:scale",id:"d",amount:1,operation:"add_multiplied_total",slot:"hand",display:{type:"override",value:{text:"big"}}}]]
potion[potion_contents={potion:"minecraft:strong_healing"}]
splash_potion[potion_contents={custom_color:1193046,custom_name:"brew",custom_effects:[{id:"minecraft:speed",amplifier:2,duration:600,show_particles:false,ambient:true},{id:"minecraft:poison",duration:40,hidden_effect:{amplifier:1,duration:99}}]},potion_duration_scale=0.25]
written_book[written_book_content={title:"Title",author:"Me",generation:2,pages:["plain",{text:"red",color:"red"},[{text:"x"},{text:"y",bold:true}]],resolved:true}]
writable_book[writable_book_content={pages:["first","second page"]}]
filled_map[map_id=7,map_decorations={a:{type:"minecraft:red_x",x:1.5d,z:2.5d,rotation:90f}}]
bundle[bundle_contents=[{id:"minecraft:stone",count:12},{id:"minecraft:iron_sword",components:{"minecraft:damage":5,"minecraft:enchantments":{"minecraft:sharpness":1},"!minecraft:rarity":{}}},{id:"minecraft:bundle",components:{"minecraft:bundle_contents":[{id:"minecraft:dirt",count:3}]}}]]
shulker_box[container=[{slot:0,item:{id:"minecraft:apple",count:4}},{slot:26,item:{id:"minecraft:potion",components:{"minecraft:potion_contents":{potion:"minecraft:water"}}}}],lock={items:"minecraft:stick"}]
crossbow[charged_projectiles=[{id:"minecraft:firework_rocket",components:{"minecraft:fireworks":{flight_duration:2b,explosions:[{shape:"star",colors:[1,2],fade_colors:[3],has_trail:true}]}}}]]
firework_star[firework_explosion={shape:"creeper",colors:[255,65280],has_twinkle:true}]
firework_rocket[fireworks={flight_duration:3b,explosions:[{shape:"burst",colors:[5]},{shape:"large_ball"}]}]
stick[custom_data={a:1b,b:[1,2],c:{d:"e"},f:2.5d},custom_model_data={floats:[1.5f,2f],flags:[true,false],strings:["s"],colors:[255]},tooltip_display={hide_tooltip:false,hidden_components:["minecraft:enchantments","minecraft:unbreakable"]},enchantment_glint_override=true,max_stack_size=3,item_model="minecraft:blaze_rod",tooltip_style="a:b"]
stone[can_break={blocks:"minecraft:dirt"},can_place_on=[{blocks:"#minecraft:logs",state:{axis:"y"}},{blocks:["minecraft:stone","minecraft:oak_fence"],state:{level:{min:"1",max:"3"}},nbt:{Lock:"x"}}]]
apple[food={nutrition:3,saturation:1.5,can_always_eat:true},consumable={consume_seconds:0.5,animation:"drink",sound:"minecraft:entity.generic.eat",has_consume_particles:false,on_consume_effects:[{type:"minecraft:apply_effects",effects:[{id:"minecraft:regeneration",duration:100,amplifier:1}],probability:0.5},{type:"minecraft:remove_effects",effects:"minecraft:poison"},{type:"minecraft:remove_effects",effects:["minecraft:wither","minecraft:hunger"]},{type:"minecraft:clear_all_effects"},{type:"minecraft:teleport_randomly",diameter:8f},{type:"minecraft:play_sound",sound:{sound_id:"a:c",range:5f}}]},use_remainder={id:"minecraft:bowl"},use_cooldown={seconds:2.5,cooldown_group:"a:g"}]
iron_axe[tool={rules:[{blocks:"#minecraft:mineable/axe",speed:9f,correct_for_drops:true},{blocks:["minecraft:stone","minecraft:dirt"],speed:2f},{blocks:"minecraft:cobweb",correct_for_drops:false}],default_mining_speed:2f,damage_per_block:3,can_destroy_blocks_in_creative:false},weapon={item_damage_per_attack:2,disable_blocking_for_seconds:5f},max_damage=77,enchantable={value:9},repairable={items:["minecraft:stick","minecraft:stone"]},damage_resistant={types:"#minecraft:is_fire"}]
carved_pumpkin[equippable={slot:"head",equip_sound:"minecraft:item.armor.equip_iron",asset_id:"minecraft:iron",camera_overlay:"minecraft:misc/pumpkinblur",allowed_entities:"minecraft:player",dispensable:false,swappable:false,damage_on_hurt:false,equip_on_interact:true},glider={},death_protection={death_effects:[{type:"minecraft:clear_all_effects"}]}]
shield[base_color=red,banner_patterns=[{pattern:"minecraft:stripe_top",color:"blue"},{pattern:"minecraft:creeper",color:"lime"}],blocks_attacks={block_delay_seconds:0.25,damage_reductions:[{type:"#minecraft:is_fire",base:1f,factor:0.5f,horizontal_blocking_angle:45f}],item_damage:{threshold:2f,base:1f,factor:0.5f},bypassed_by:"#minecraft:bypasses_shield",block_sound:"minecraft:item.shield.block"}]
goat_horn[instrument="minecraft:sing_goat_horn"]
suspicious_stew[suspicious_stew_effects=[{id:"minecraft:blindness",duration:50},{id:"minecraft:saturation",duration:7}]]
compass[lodestone_tracker={target:{dimension:"minecraft:the_nether",pos:[I;-5,70,1234]},tracked:false}]
player_head[profile={name:"Someone",id:[I;1,2,3,4],properties:[{name:"textures",value:"abc",signature:"sig"}]},note_block_sound="minecraft:entity.pig.ambient"]
player_head[profile={name:"Other",texture:"minecraft:entity/player/slim/alex",model:"slim"}]
decorated_pot[pot_decorations={back:{id:"minecraft:angler_pottery_sherd"},front:{id:"minecraft:brick"}}]
beehive[bees=[{entity_data:{id:"minecraft:bee",Age:5},ticks_in_hive:3,min_ticks_in_hive:600}],block_state={honey_level:"5"}]
cow_spawn_egg[entity_data={id:"minecraft:cow",Glowing:1b,Tags:["x"]},minecraft:cow/variant="minecraft:cold"]
chest[block_entity_data={id:"minecraft:chest",Lock:"q"},container_loot={loot_table:"minecraft:chests/simple_dungeon",seed:5L}]
axolotl_bucket[bucket_entity_data={Age:-100},minecraft:axolotl/variant="cyan"]
tropical_fish_bucket[minecraft:tropical_fish/pattern="betty",minecraft:tropical_fish/base_color="pink",minecraft:tropical_fish/pattern_color="black"]
painting[minecraft:painting/variant="minecraft:kebab"]
oak_sign[sign_text_front={messages:["a",{text:"b",color:"red"},"",""],color:"green",has_glowing_text:true},waxed={}]
music_disc_cat[jukebox_playable="minecraft:pigstep",break_sound="minecraft:block.stone.break",!rarity,intangible_projectile={}]
ominous_bottle[ominous_bottle_amplifier=3,use_effects={can_sprint:true,interact_vibrations:false,speed_multiplier:0.5},minimum_attack_charge=0.5]
iron_spear[kinetic_weapon={contact_cooldown_ticks:7,delay_ticks:2,damage_conditions:{max_duration_ticks:50,min_speed:1f,min_relative_speed:2f},forward_movement:0.5,damage_multiplier:2f},piercing_weapon={deals_knockback:false,sound:"minecraft:item.spear.attack"},attack_range={max_reach:4f,hitbox_margin:0.5f},attack_animation={type:"stab",duration:9}]
'''.strip().split('\n')


def wire():
    live.LIVE = live.ROOT / f'build/t_remote/items{len(sys.argv)}'
    live.shutil.rmtree(live.LIVE, ignore_errors=True)
    (live.LIVE / 'home').mkdir(parents=True)
    c, read, dropped = live.Client(), 0, 0
    for i, item in enumerate(ITEMS):
        ok, out = c.do('wire minecraft:' + item, quiet=True)
        if not ok:
            live.check(f'{i} {item[:70]}', False, 'not understood')
            continue
        made, back = (line.split() for line in out[:2])
        ours, theirs = (blob(bytes.fromhex(v[2])) if len(v) > 2 else {} for v in (made, back))
        theirs.pop('net', None)
        theirs.pop('minecraft:damage', None)
        wrong = {k: (ours.get(k), theirs.get(k)) for k in ours.keys() | theirs.keys() if not fits(ours.get(k), theirs.get(k))}
        fine = not wrong and back[1] == '0' and out[2].startswith('read 0 creative 1 ')
        live.check(f'{i} {item.split("[")[0]}: {len(ours)} components', fine, '' if fine else (wrong, back[1], out[2]))
        if len(sys.argv) > 2:
            out = c.do('fuzz ' + sys.argv[2], quiet=True)[1]
            if len(out) > 1:
                print('   unsound:', out[0].split()[2])
            out = out[-1].split()
            read, dropped = read + int(out[1]), dropped + int(out[5])
            if out[3] != '0':
                live.check(f'   damaged {i}', False, out)
    if read:
        print(f'   {read} damaged stacks read, {dropped} components left out')
    print('client ended with', c.stop(), (live.LIVE / 'stderr.txt').read_text()[-300:])
    print(f'{len(live.bad)} failed: {live.bad}' if live.bad else 'all passed')
    sys.exit(bool(live.bad))


def full(name):
    return name if ':' in name else 'minecraft:' + name


def fits(made, back):
    """What came back is what was written: names may have gained "minecraft:", numbers their type, and left out fields their default."""
    if isinstance(made, tuple) and isinstance(back, tuple):
        return float(made[1]) == float(back[1])
    if isinstance(made, list) and isinstance(back, list):
        return len(made) == len(back) and all(map(fits, made, back))
    if isinstance(back, dict) and 'raw' in back and not (isinstance(made, dict) and 'raw' in made):
        return fits(made, back['raw'])
    if isinstance(made, dict) and isinstance(back, dict):
        there = {full(k): v for k, v in back.items()}
        return all(fits(v, there[full(k)]) if full(k) in there else v == ('b', 0) for k, v in made.items())
    return isinstance(made, str) and isinstance(back, str) and back in (made, full(made))


# what the server leaves out of its text and we write
LEFT_OUT = {'count': 1, 'components': {}, 'fade_colors': [], 'colors': [], 'has_trail': 0, 'has_twinkle': 0, 'can_be_sheared': 0, 'min_reach': 0,
            'min_creative_reach': 0, 'max_creative_reach': 5, 'mob_factor': 1}


def same(ours, theirs):
    """Equal, but for fields inside a component that have their default and are only in ours."""
    if isinstance(ours, dict) and isinstance(theirs, dict):
        return theirs.keys() <= ours.keys() and all(
            same(v, theirs[k]) if k in theirs else k in LEFT_OUT and LEFT_OUT[k] == (v[1] if isinstance(v, tuple) else v) for k, v in ours.items())
    if isinstance(ours, list) and isinstance(theirs, list):
        return len(ours) == len(theirs) and all(map(same, ours, theirs))
    return ours == theirs


def main():
    if sys.argv[1:2] == ['wire']:
        wire()
    live.shutil.rmtree(live.LIVE, ignore_errors=True)
    (live.LIVE / 'home').mkdir(parents=True)
    s = live.Server(live.os.environ.get('MP_NAME', 'server'))
    s.attach()
    c = live.Client()
    try:
        live.join(s, c)
        items(s, c)
        c.do('leave')
    finally:
        print('client ended with', c.stop())
    err = (live.LIVE / 'stderr.txt').read_text()
    live.check('nothing on stderr', not err.strip(), err[-300:])
    print(f'{len(live.bad)} failed: {live.bad}' if live.bad else 'all passed')
    sys.exit(bool(live.bad))


def items(s, c):
    s.command('gamemode creative AsmRemote')
    s.command('clear AsmRemote')
    given = []
    for i, item in enumerate(ITEMS):
        if i > 35:
            break
        out = s.command(f'item replace entity AsmRemote container.{i} with minecraft:{item}')
        ok = any('Replaced' in line for line in out)
        if not ok:
            live.check(f'{i} {item[:60]}', False, out)
        given.append(ok)
    time.sleep(1)
    c.do('wait 5', quiet=True)
    seen = set()
    for i, ok in enumerate(given):
        if not ok:
            continue
        name = ITEMS[i].split('[')[0]
        theirs = snbt(s.data('entity AsmRemote', f'Inventory[{{Slot:{i}b}}]')).get('components', {})
        dropped, data = c.do(f'blob {i}', quiet=True)[1][0].split()[1:] if theirs else (0, '')
        ours = blob(bytes.fromhex(data)) if data else {}
        ours.pop('net', None)
        theirs.pop('minecraft:damage', None)        # it lies in SK_DAMAGE
        seen |= set(theirs)
        wrong = {k: (ours.get(k), theirs.get(k)) for k in ours.keys() | theirs.keys() if not same(ours.get(k), theirs.get(k))}
        live.check(f'{i} {name}: {len(theirs)} components', not wrong and dropped in (0, '0'), (wrong, data) if wrong else f'dropped {dropped}' if wrong or dropped not in (0, '0') else '')
    print(f'   {len(seen)} different components')


if __name__ == '__main__':
    main()
