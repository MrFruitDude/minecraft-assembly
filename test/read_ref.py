# Books for test/t_read.s, into build/t_read/books.bin: u32 length and the NBT of an item's components, one after the other
import struct,os
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)),'..'))
def s(t): b=t.encode(); return struct.pack('>H',len(b))+b
def tag(v):
    if isinstance(v,str): return 8,s(v)
    if isinstance(v,int): return 3,struct.pack('>i',v)
    if isinstance(v,list):
        k={tag(x)[0] for x in v}
        if len(k)>1: v=[x if isinstance(x,dict) else {'':x} for x in v]; k={10}
        return 9,bytes([k.pop() if k else 0])+struct.pack('>i',len(v))+b''.join(tag(x)[1] for x in v)
    return 10,b''.join(bytes([tag(x)[0]])+s(n)+tag(x)[1] for n,x in v.items())+b'\0'
click=lambda t,a,**k: {'text':t,'click_event':dict(action=a,**k)}
links={'text':'','extra':[click('Jump\n','change_page',page=3),click('Site\n','open_url',url='https://example.org/a'),click('Run\n','run_command',command='/say hi'),
  dict(click('Copy\n','copy_to_clipboard',value='copied'),color='red',hover_event={'action':'show_text','value':'A tip'}),click('Far\n','change_page',page=99),
  click('Put\n','suggest_command',command='/no'),click('File\n','open_url',url='file:///etc'),click('Same','change_page',page=1)]}
long=' '.join('word%d'%i for i in range(200))
B=[{'minecraft:written_book_content':{'title':{'raw':'T'},'author':'A','pages':[{'raw':links},{'raw':long},{'raw':'The \u00a74last\u00a7r page','filtered':'no'}]}},
   {'minecraft:writable_book_content':{'pages':[{'raw':'plain text'},{'raw':'second'}]}},
   {'minecraft:written_book_content':{'title':{'raw':'T'},'author':'A','pages':['bare',{'text':'mixed'},{'raw':['a',{'text':'b','bold':True}]}]}},
   {'minecraft:written_book_content':{'title':{'raw':'T'},'author':'A','pages':[]}},
   {'minecraft:written_book_content':{'title':{'raw':'T'},'author':'A','pages':[{'raw':'x'*9000},{'raw':''}]}}]
os.makedirs('build/t_read',exist_ok=True)
with open('build/t_read/books.bin','wb') as f:
    for b in B: d=b'\x0a\0\0'+tag(b)[1]; f.write(struct.pack('<I',len(d))+d)
