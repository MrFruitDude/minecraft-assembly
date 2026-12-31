"""Finds writes that run over the end of their variable into the next one:  python3 test/overrun.py [BINARY]
screens.s once cleared 8 bytes too many behind _gfx_back; the linker had put weather.s's hook there, and rain did nothing any more.
Only sees writes whose address stands in the code (ADR and an offset), not loops or sizes given to memset."""
import bisect,re,subprocess,sys
B=sys.argv[1] if len(sys.argv)>1 else 'build/round/linked'
# looked at: these stand right behind each other in one file, and are meant to be written together
MEANT={('em_foil','em_glint'),('em_dbe','em_dba'),('_se_walked','ticks'),('mask','mask_w'),('cells','ncells'),('_sky_boss','_sky_bossfog'),('gl_lvl','gl_pl'),('dq_head','dq_tail')}
syms=[]
for l in subprocess.run(['nm','-n',B],capture_output=True,text=True).stdout.splitlines():
    p=l.split()
    if len(p)==3 and p[1] in 'bBdDsS': syms.append((int(p[0],16),p[2]))
A=[s[0] for s in syms]; U=sorted(set(A))
def at(a): return syms[bisect.bisect_right(A,a)-1][1]
def nxt(a): return U[bisect.bisect_right(U,a)] if a<U[-1] else 1<<60
SZ={'x':8,'w':4,'q':16,'d':8,'s':4,'h':2,'b':1}
regs={}; base={}; fn=''; seen=0; hits=0
P=subprocess.Popen(['otool','-tV',B],stdout=subprocess.PIPE,text=True)
def k(r): return 'x'+r[1:]
for l in P.stdout:
    l=l.rstrip('\n')
    if '\t' not in l:
        if l.endswith(':'): fn=l[:-1]; regs={}
        continue
    p=l.split('\t'); op=p[1]; a=p[2] if len(p)>2 else ''
    m=re.search(r'; (0x\w+)',a); a=a.split(';')[0].strip(); f=[x.strip() for x in a.split(',')]
    if op=='adrp' and m: regs[f[0]]=(int(m[1],16),0); continue
    if op=='add' and len(f)==3 and f[2][0]=='#':
        v=regs.get(f[1]); regs.pop(k(f[0]),None)
        if v and f[0][0]=='x': regs[f[0]]=(v[0]+int(f[2][1:],0),1)
        continue
    if op=='mov' and len(f)==2:
        v=regs.get(f[1]); regs.pop(k(f[0]),None)
        if v: regs[f[0]]=v
        continue
    if op in('bl','blr'):
        for i in range(18): regs.pop('x%d'%i,None)
        continue
    if op in('str','stp','stur','strh','strb','sturh','sturb'):
        q=re.match(r'^(.*?)\[(\w+)(?:, #(-?0x\w+))?\](!|, #.*)?$',a)
        if q:
            v=regs.get(q[2]); rs=[x.strip() for x in q[1].split(',') if x.strip()]
            if v:
                o=int(q[3],0) if q[3] else 0
                n=len(rs)*(1 if op.endswith('b') else 2 if op.endswith('h') else SZ[rs[0][0]])
                s=v[0]+o; e=s+n; seen+=1
                b=v[0] if v[1] else s                     # the object: what the full address names
                lim=nxt(b)
                if e>lim and lim-b<0x100000 and s-lim<64 and (at(b),at(lim)) not in MEANT: hits+=1; print('%-24s %s %-34s %s+%d..%d, room %d, then %s'%(fn,p[0][-6:],op+' '+a,at(b),s-A[bisect.bisect_right(A,b)-1],e-A[bisect.bisect_right(A,b)-1],lim-A[bisect.bisect_right(A,b)-1],at(lim)))
            if q[4]: regs.pop(q[2],None)
        continue
    if op[:2]=='b.' or op in('b','ret','cmp','cbz','cbnz','tbz','tbnz','ccmp','cmn','tst','fcmp'):
        continue
    if op in('ldp',): regs.pop(k(f[1]),None)
    if f and f[0]: regs.pop(k(f[0]),None)
print(seen,'stores with a known address,',hits,'over the end')
sys.exit(hits>0)
