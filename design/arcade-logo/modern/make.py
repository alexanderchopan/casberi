"""The all-tentacle cursive as smooth vector shapes: one ink, true curves, any size.
Writes SVGs (on pink, and transparent) and matching large PNGs."""
import math
from pathlib import Path
from PIL import Image, ImageDraw
import numpy as np
Image.MAX_IMAGE_PIXELS=None
HERE=Path(__file__).parent
PINK,INK='#FA2D48','#060410'
X,BASE,LEAN,AX=60,198,.26,176; CX,CY=104,142

def spline(P,step=.4):
    """C2 cubic through the points (chord-length), resampled evenly."""
    P=np.array(P,float); h=np.hypot(*np.diff(P,axis=0).T)**.8; t=np.r_[0,np.cumsum(h)]; n=len(P)
    M=np.zeros((n,n)); R=np.zeros((n,2)); M[0,0]=M[-1,-1]=1
    for i in range(1,n-1):
        M[i,i-1:i+2]=h[i-1],2*(h[i-1]+h[i]),h[i]; R[i]=6*((P[i+1]-P[i])/h[i]-(P[i]-P[i-1])/h[i-1])
    m=np.linalg.solve(M,R); u=np.linspace(0,t[-1],3000); k=np.clip(np.searchsorted(t,u,'right')-1,0,n-2)
    a,b,H=(t[k+1]-u)[:,None],(u-t[k])[:,None],h[k][:,None]
    Q=(m[k]*a**3+m[k+1]*b**3)/(6*H)+(P[k]/H-m[k]*H/6)*a+(P[k+1]/H-m[k+1]*H/6)*b
    return even(Q,step)
def even(Q,step=.4,extra=None):
    d=np.r_[0,np.cumsum(np.hypot(*np.diff(Q,axis=0).T))]; s=np.linspace(0,d[-1],max(8,int(d[-1]/step)))
    out=np.stack([np.interp(s,d,Q[:,i]) for i in range(2)],1)
    return out if extra is None else (out,np.interp(s,d,extra))
def soft(w,k=41):
    k=min(k,len(w)//2*2-1); g=np.hanning(k+2)[1:-1]; return np.convolve(np.pad(w,k//2,mode='edge'),g/g.sum(),'valid')
def frame(q):
    g=np.gradient(q,axis=0); g/=np.hypot(*g.T)[:,None]; return g,np.stack([-g[:,1],g[:,0]],1)
def outline(q,w):
    g,n=frame(q); a,b=q+n*w[:,None]/2,q-n*w[:,None]/2
    def cap(c,r,t0): return [(c[0]+r*math.cos(t),c[1]+r*math.sin(t)) for t in np.linspace(t0,t0-math.pi,40)[1:-1]]
    e=math.atan2(n[-1][1],n[-1][0]); s=math.atan2(-n[0][1],-n[0][0])
    return [*map(tuple,a),*cap(q[-1],w[-1]/2,e),*map(tuple,b[::-1]),*cap(q[0],w[0]/2,s)]

# Points are (x, y) in x-heights from each letter's own left edge. A stroke runs straight
# through a join into the next letter, so no join shows. Free tip, taper rate, suckers.
OFF={'a':0,'s':1.16,'b':2.18,'e':3.28,'r':4.24,'i':5.36}
def on(c,*p): return [(x+OFF[c],y) for x,y in p]
L=[
 (on('a',(.78,.8),(.54,1.0),(.21,.84),(.05,.44),(.2,.03),(.47,.08),(.69,.48),(.81,1.0)),'',0,1),
 (on('a',(.81,1.0),(.73,.5),(.78,.09),(.97,.03))+on('s',(.05,.4),(.36,1.14)),'',0,1),
 (on('s',(.36,1.14),(.45,.84),(.66,.5),(.68,.17),(.45,-.03),(.23,.02),(.12,.2)),'end',.34,1),
 (on('s',(.4,-.026),(.5,-.0295),(.62,-.009),(.82,.1))+on('b',(.03,.45),(.17,.86)),'root',1.2,0),
 (on('b',(.6,1.6),(.77,1.7),(.75,1.92),(.53,2.0),(.32,1.8),(.2,1.32),(.12,.75),(.12,.22),(.34,-.02),(.62,.08),(.79,.5),(.65,.91),(.4,.86),(.22,.66),(.1,.46)),'start',.2,1),
 (on('b',(.25,-.015),(.39,-.026),(.54,-.012),(.78,.08))+on('e',(.08,.4),(.4,.5),(.62,.78),(.47,1.01),(.18,.84),(.06,.44),(.21,.04),(.5,-.02),(.76,.12))+on('r',(.1,.5),(.25,1.14)),'root',1.2,1),
 (on('r',(.25,1.14),(.34,.94),(.55,.86),(.74,.78),(.75,.5),(.71,.2),(.82,.01),(.99,.08))+on('i',(.05,.3),(.2,.56)),'',0,1),
 (on('i',(.27,1.04),(.25,.72),(.22,.36),(.29,.06),(.52,-.02),(.78,.13),(.93,.4)),'end',.3,1)]
at=lambda p:(AX+p[0]*X+p[1]*X*LEAN,BASE-p[1]*X)
S=[]                                          # (path, width, suckers?)
u=np.linspace(0,1,1200); a=np.radians(28-292*u); r=33+21*(1-np.exp(-2.6*u))/(1-math.exp(-2.6))
arm=np.stack([CX+r*np.cos(a)*1.02,CY+r*np.sin(a)],1); wa=2.6+23.4*u**.85
T=arm[-1]-arm[-4]; T/=np.hypot(*T); E=np.array(at((.06,.5))); v=np.linspace(0,1,600)[1:,None]
join=(1-v)**3*arm[-1]+3*v*(1-v)**2*(arm[-1]+T*18)+3*v*v*(1-v)*(E+[-34,19])+v**3*E
q,w=even(np.r_[arm,join],.4,np.r_[wa,wa[-1]+(12-wa[-1])*v[:,0]**1.3+7*v[:,0]*(1-v[:,0])**2]); S.append((q,soft(w,121),6.6))
for pts,tip,rate,cups in L:
    q=spline([at(p) for p in pts]); g,_=frame(q); w=soft(12.6+3.2*g[:,1],61)
    d=np.arange(len(q))*.4; d=d if tip in('start','root') else d[::-1]
    if tip: w=soft(np.minimum(w,2.6+d*rate),31)
    S.append((q,w,cups*(6.6 if tip in('start','end') else 10.4)))
DOT=5.6; dot=at((OFF['i']+.28,1.4))         # as big as the C's biggest suckers, and narrower than the stem

def place(k,cap,gap):                         # evenly spaced in each clear run of arm
    rings=[]
    for n,(q,w,cups) in enumerate(S):
        if not cups: continue
        g,nn=frame(q); bend=np.sign((np.gradient(g,axis=0)*nn).sum()) or 1
        R=np.minimum(w*k,cap); C=q+bend*nn*(w*.15)[:,None]; ok=(w>cups); dC=np.r_[.4,np.hypot(*np.diff(C,axis=0).T)]
        for i in range(0,len(q),3):
            near=[np.min(np.hypot(*(o[0]-C[i]).T)-o[1]/2) for m,o in enumerate(S) if m!=n]
            far=np.abs(np.arange(len(q))-i)*.4>24+w[i]*.4
            if far.any(): near.append(np.min(np.hypot(*(q[far]-C[i]).T)-w[far]/2))
            ok[i:i+3]&=min(near)>R[i]*.55
        edge=np.flatnonzero(np.diff(np.r_[0,ok.astype(int),0])).reshape(-1,2)
        for s,e in edge:
            pitch=R[s:e]*2+gap; tot=np.cumsum(dC[s:e]/pitch); m=int(tot[-1]+.35)
            if e-s<8: continue
            for j in range(max(m,1)): 
                i=s+min(int(np.searchsorted(tot,(j+.5)*tot[-1]/max(m,1))),e-s-1); rings.append((*C[i],R[i]))
    return rings
rings=place(.235,5.6,9.5)
IN=.54; RING=(DOT,DOT*IN); HEADER=(7,2.8)      # the i's dot is an open ring, a sucker and a bubble; a header needs it bigger to show

# One outline: fill every stroke on a fine grid, trace its edge, so no strokes overlap in the files.
G=16; LX,LY=30,62; W,H=int(575*G),int(158*G)
im=Image.new('L',(W,H)); d=ImageDraw.Draw(im); K=lambda p:(np.asarray(p)-[LX,LY])*G
for q,w,_ in S:
    n=frame(q)[1]; A,B=[K(q+t*n*w[:,None]/2) for t in (1,-1)]
    for k in range(len(q)-1): d.polygon([*map(tuple,(A[k],A[k+1],B[k+1],B[k]))],fill=255)
    for (a,b),t in zip(K(q),w/2*G): d.ellipse([a-t,b-t,a+t,b+t],fill=255)
def trace(f):
    """Closed loops along the edge between ink and ground, ink on a fixed side."""
    nxt={}; P=np.pad(f,1)
    for y,x in zip(*np.nonzero(P[1:-1,1:-1])):
        if not P[y,x+1]: nxt.setdefault((x,y),[]).append((x+1,y))
        if not P[y+1,x+2]: nxt.setdefault((x+1,y),[]).append((x+1,y+1))
        if not P[y+2,x+1]: nxt.setdefault((x+1,y+1),[]).append((x,y+1))
        if not P[y+1,x]: nxt.setdefault((x,y+1),[]).append((x,y))
    out=[]
    while nxt:
        a=next(iter(nxt)); c=[a]; p=a
        while True:
            q=nxt[p].pop(); 
            if not nxt[p]: del nxt[p]
            if q==a: break
            c.append(q); p=q
        out.append(np.array(c,float))
    return out
def smooth(c,k=33):                           # wipes the grid's steps; corners round by a hair
    g=np.hanning(k+2)[1:-1]; g/=g.sum()
    for _ in range(2): c=np.stack([np.convolve(np.pad(c[:,i],k//2,mode='wrap'),g,'valid') for i in (0,1)],1)
    return c[::5]/G+[LX,LY]
loops=[smooth(c) for c in trace(np.asarray(im)>127) if len(c)>200]
assert len(loops)==4, 'the outline and three closed letters'
area=lambda c:np.dot(c[:,0],np.roll(c[:,1],-1))-np.dot(c[:,1],np.roll(c[:,0],-1))
loops.sort(key=lambda c:-abs(area(c))); sign=np.sign(area(loops[0]))
P=np.concatenate(loops); x0,y0=P.min(0); x1,y1=P.max(0)
print('loops',len(loops),'suckers',len(rings))
def svg(view,bg,ink=INK,step=1,ring=RING):
    vx,vy,vw,vh=view
    p=''.join('M'+'L'.join(f'{a:.2f} {b:.2f}' for a,b in c[::step])+'Z' for c in loops)
    p+=''.join(f'M{a-q:.2f} {b:.2f}a{q:.2f} {q:.2f} 0 1 0 {2*q:.2f} 0a{q:.2f} {q:.2f} 0 1 0 {-2*q:.2f} 0Z' for a,b,q in [(a,b,q) for a,b,r in rings for q in (r,r*IN)]+[(*dot,q) for q in ring])
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{vx:.2f} {vy:.2f} {vw:.2f} {vh:.2f}" width="{vw*4:.0f}" height="{vh*4:.0f}" role="img" aria-label="Casberi">'
     +(f'<rect x="{vx:.2f}" y="{vy:.2f}" width="{vw:.2f}" height="{vh:.2f}" fill="{bg}"/>' if bg else '')
     +f'<path fill="{ink}" fill-rule="evenodd" d="{p}"/></svg>')
def png(view,W,bg,name,ss=3):
    vx,vy,vw,vh=view; H=round(W*vh/vw); k=W*ss/vw; im=Image.new('L',(W*ss,H*ss)); d=ImageDraw.Draw(im)
    for c in loops: d.polygon([((a-vx)*k,(b-vy)*k) for a,b in c],fill=255 if np.sign(area(c))==sign else 0)
    for a,b,r,F in [(*c,(0,255)) for c in rings]+[(*dot,DOT,(255,0))]:
        for q,f in zip((r,r*IN),F): d.ellipse([(a-vx-q)*k,(b-vy-q)*k,(a-vx+q)*k,(b-vy+q)*k],fill=f)
    m=im.resize((W,H),Image.BOX); ink=Image.new('RGBA',(W,H),INK)
    if bg: o=Image.new('RGB',(W,H),bg); o.paste(ink.convert('RGB'),(0,0),m)
    else: o=ink; o.putalpha(m)
    o.save(HERE/name,optimize=True); print(name,W,H)
w,h=x1-x0,y1-y0; vw=w/.8; vh=vw/2; full=((x0+x1)/2-vw/2,(y0+y1)/2-vh/2,vw,vh); tight=(x0-1,y0-1,w+2,h+2)
(HERE/'casberi-modern.svg').write_text(svg(full,PINK)); (HERE/'casberi-modern-transparent.svg').write_text(svg(tight,None))
png(full,8192,PINK,'casberi-modern-8k.png',4); png(tight,6000,None,'casberi-modern-transparent.png',4)
(HERE/'casberi-modern-pink.svg').write_text(svg(tight,None,PINK))
(HERE/'casberi-wordmark-web.svg').write_text(svg(tight,None,PINK,4))   # the website's: same shape, a quarter of the points
(HERE/'casberi-wordmark-header.svg').write_text(svg(tight,None,PINK,4,HEADER))
