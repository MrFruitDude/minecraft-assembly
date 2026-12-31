# the fall of a sulfur cube with a bouncy block, from living.rs travel_in_air and movement_restitution.rs
import numpy as np, sys
f=np.float32
B,F,D=(f(v) for v in map(float,sys.argv[1:4]))
def mod(fr,m): return min(max(f(1)-(f(1)-f(fr))*m,f(0)),f(1))
W=float(f(sys.argv[4]) if len(sys.argv)>4 else 0)
x,y,vx,vy=0.5,-55.0,0.3,0.0; G=0.08; ground=False; out=[]
floor=-60.0
for t in range(120):
    if vx*vx<9.0e-6: vx=0.0
    if abs(vy)<0.003: vy=0.0
    fr=mod(0.6,F) if ground else f(1)
    want=vy; got=max(vy,floor-y)
    # Entity.collide stops a box at the face
    y+=got; x+=vx
    ground=want!=got and want<0
    old=vy
    if want!=got:
        b=float(B)
        if -old<=G: b=0.0
        if b>0:
            k=got/old; g=k*G; d=1+k*(float(mod(0.98,D))-1); vy=(g-old)*d*b
        else: vy=(0-old)*1.0*0.0
    vy-=G
    drag=mod(0.91,D); h=fr*drag; v=mod(0.98,D)
    vx*=float(h); vy*=float(v)
    out.append((x,y))
for i in (4,9,14,19,29,39,59,79,99,119): print(i+1,repr(out[i][0]),repr(out[i][1]))
