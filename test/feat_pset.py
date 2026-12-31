#!/usr/bin/env python3
"""Model of java.util.HashMap's iteration order for BlockPos keys, with tree bins, written against
the JDK's published behaviour (treeifyBin, putTreeVal, moveRootToFront, split) and not translated
from the assembly. Writes build/t_feat/pset.bin: per case u32 count, u32 trees, then count i32[3]
in insertion order (with repeats) and u32 distinct, distinct i32[3] in iteration order."""
import random, struct, sys
class N:
    __slots__=('k','h','nx','p','l','r','red')
    def __init__(s,k,h): s.k=k; s.h=h; s.nx=s.p=s.l=s.r=None; s.red=False
def hsh(k):
    x,y,z=k; v=((y+z*31)*31+x)&0xffffffff; v^=v>>16
    return v-(1<<32) if v>>31 else v
class Tree:                                   # recursive descent, textbook fix-up on parent links
    def __init__(s): s.root=None
    def rot(s,x,left):
        y=x.r if left else x.l
        c=y.l if left else y.r
        if left: x.r=c
        else: x.l=c
        if c: c.p=x
        y.p=x.p
        if not x.p: s.root=y
        elif x.p.l is x: x.p.l=y
        else: x.p.r=y
        if left: y.l=x
        else: y.r=x
        x.p=y
    def add(s,n):
        n.p=n.l=n.r=None; n.red=True
        key=lambda a:(a.h,a.k[1],a.k[2],a.k[0])
        q=s.root; par=None
        while q: par=q; left=key(n)<=key(q); q=q.l if left else q.r
        n.p=par
        if not par: s.root=n
        elif left: par.l=n
        else: par.r=n
        z=n
        while z.p and z.p.red:
            g=z.p.p; isl=g.l is z.p; u=g.r if isl else g.l
            if u and u.red: z.p.red=u.red=False; g.red=True; z=g; continue
            if (z.p.r is z)==isl: z=z.p; s.rot(z,isl)
            z.p.red=False; g.red=True; s.rot(g,not isl)
        s.root.red=False
        return par
class Set:
    def __init__(s): s.t=[[None,None] for _ in range(16)]; s.n=0; s.trees=0    # python list bins
    def order(s,b): return b
    def treeify(s,nodes):
        t=Tree(); s.trees+=1
        for q in nodes: t.add(q)
        nodes.remove(t.root); nodes.insert(0,t.root); return [nodes,t]
    def add(s,k):
        h=hsh(k); b=s.t[h&(len(s.t)-1)]
        if b[0] is None: b[0]=[N(k,h)]
        else:
            L=b[0]
            if any(q.k==k for q in L): return
            n=N(k,h)
            if b[1]:
                par=b[1].add(n); L.insert(L.index(par)+1,n); L.remove(b[1].root); L.insert(0,b[1].root)
            else:
                L.append(n)
                if len(L)>8:
                    if len(s.t)<64: s.grow()
                    else: b[0],b[1]=s.treeify(L)
        s.n+=1
        if s.n>len(s.t)*3//4: s.grow()
    def grow(s):
        o=len(s.t); new=[[None,None] for _ in range(2*o)]
        for j,(L,t) in enumerate(s.t):
            if not L: continue
            if len(L)==1: new[L[0].h&(2*o-1)]=[L,t]; continue
            lo=[q for q in L if not q.h&o]; hi=[q for q in L if q.h&o]
            for at,h,other in((j,lo,hi),(j+o,hi,lo)):
                if not h: continue
                if not t or len(h)<=6: new[at]=[h,None]
                elif other: new[at]=s.treeify(h)
                else: new[at]=[L,t]
        s.t=new
    def out(s): return [q.k for L,_ in s.t if L for q in L]
import os; os.makedirs('build/t_feat',exist_ok=True)
R=random.Random(7); out=open('build/t_feat/pset.bin','wb'); trees=0; n=0
def case(ks):
    global trees,n
    s=Set()
    for k in ks: s.add(k)
    o=s.out(); trees+=s.trees>0; n+=1
    out.write(struct.pack('<II',len(ks),s.trees)+b''.join(struct.pack('<3i',*k) for k in ks))
    out.write(struct.pack('<I',len(o))+b''.join(struct.pack('<3i',*k) for k in o))
    return s.trees
kept=0
for t in range(200000):                        # patches; keep some plain ones and all with trees
    big=R.random()<.7; m=30000 if big else 300
    ox,oz,oy=R.randint(-m,m),R.randint(-m,m),R.randint(-60,200); rx,rz,a=R.randint(2,8),R.randint(2,8),R.randint(0,5)
    ks=[(ox+x,oy+R.randint(-a,a),oz+z) for x in range(-rx,rx+1) for z in range(-rz,rz+1) if R.random()<.8]
    s=Set()
    if t<150: case(ks); continue
    if kept>=150: break
    c={}                                       # cheap filter: a crowded bucket at 64 or 128
    for k in ks[:97]:
        i=hsh(k)&63; c[i]=c.get(i,0)+1
    if c and max(c.values())>8 and len(ks)>30:
        for k in ks: s.add(k)
        if s.trees: case(ks); kept+=1
for t in range(60):                            # dense collisions: long lived, growing trees
    base=R.randint(-1000,1000); step=R.choice([64,128,256,1024,4096])
    ks=[(base+step*R.randint(-40,40),64+R.randint(0,1)*0,R.choice([0,64,128])) for _ in range(R.randint(20,400))]
    case(ks)
for t in range(20):                            # equal hashes: x+31, y-1
    ks=[(31*i+R.randint(0,1),100-i,R.randint(0,2)) for i in range(R.randint(9,60))]; R.shuffle(ks); case(ks)
out.close(); print(n,'cases,',trees,'with trees')
