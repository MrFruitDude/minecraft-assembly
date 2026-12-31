#!/usr/bin/env python3
"""Components for test/t_slot.s, as NBT compounds without their head: python3 -I test/slot_nbt.py > build/t_slot/nbt.inc"""
import struct
def s(v): b=v.encode(); return struct.pack('>H',len(b))+b
def tag(v):
    if isinstance(v,str): return 8,s(v)
    if isinstance(v,list):
        kinds={tag(x)[0] for x in v}; assert len(kinds)==1
        return 9,bytes([kinds.pop()])+struct.pack('>i',len(v))+b''.join(tag(x)[1] for x in v)
    return 10,b''.join(bytes([tag(x)[0]])+s(k)+tag(x)[1] for k,x in v.items())+b'\0'
P='minecraft:'
two=[{'pattern':P+'creeper','color':'red'},{'pattern':P+'border','color':'blue'}]
cases={
 'banner':{P+'banner_patterns':two},
 'inline':{P+'banner_patterns':[{'pattern':{'asset_id':P+'creeper','translation_key':'x'},'color':'red'}]},
 'many':{P+'banner_patterns':[{'pattern':P+'creeper','color':'red'}]*18},
 'odd':{P+'banner_patterns':[{'pattern':'other:creeper','color':'red'},{'pattern':P+'no_such','color':'red'}]},
 'shield':{P+'banner_patterns':two,P+'base_color':'lime'},
 'based':{P+'base_color':'lime'},
 'pot':{P+'pot_decorations':[P+'angler_pottery_sherd',P+'brick',P+'prize_pottery_sherd',P+'heart_pottery_sherd']},
 'potkeys':{P+'pot_decorations':{'front':P+'heart_pottery_sherd'}},
}
print('.section __TEXT,__const')
for k,v in cases.items():
    print(f'n_{k}: .byte '+','.join(map(str,tag(v)[1]))+f'\nn_{k}_end:')
print('.text')
