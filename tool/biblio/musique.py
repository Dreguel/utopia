"""Musique de « La cité » (création originale) : ré mineur dans la nuit, ré majeur au lever du soleil."""
import sys, re, subprocess, numpy as np
sys.dont_write_bytecode=True; sys.path.insert(0,'/home/claude/onde-repo/tool'); import intro_sound as I
I.longueur(28.6); t,N,SR=I.t,I.N,I.SR; rng=np.random.default_rng(3)
CUT=[0,4.6,9.0,13.0,16.6]; UP=22.6
def tenu(a,b,up,down): return np.clip((t-a)/up,0,1)**1.5*np.clip((b+down-t)/down,0,1)**1.5*(t>=a)
def cordes(a,b,m,amp,up=.8,down=1.2,cut=1800,v=7):
    out=np.zeros((2,N)); i0,i1=int(max(0,a)*SR),min(N,int((b+down)*SR)); tt=t[i0:i1]
    for k in range(v):
        d=(k-(v-1)/2)*.055; vib=.09*np.sin(2*np.pi*(4.9+.25*k)*tt+k)*np.clip((tt-a-.5)/1.2,0,1)
        ph=2*np.pi*np.cumsum(I.hz(m+d+vib))/SR+rng.uniform(0,6); s=sum(np.sin(ph*h)/h**1.15 for h in range(1,13))
        g=.85*(k/(v-1)*2-1); q=(g+1)*np.pi/4; out[0,i0:i1]+=s*np.cos(q); out[1,i0:i1]+=s*np.sin(q)
    return amp/v*np.stack([I.filt(c,hi=cut) for c in out])*tenu(a,b,up,down)
def grave(at,amp):   # grosse percussion
    return I.boom(at,105,43,amp,.55)+I.thump(at,amp*.5,60,520,.16)+I.thump(at,amp*.16,900,3800,.05)
x=np.zeros((2,N))
# nuit sur l'eau : bourdon, souffle, notes de piano lointaines
for m,a in ((26,.30),(38,.20),(45,.09)): x+=cordes(0.2,9.0,m,a,2.8,1.5,520)
x+=np.stack([I.filt(rng.standard_normal(N),180,900),I.filt(rng.standard_normal(N),180,900)])*.018*tenu(0,4.6,2,2)*(1+.5*np.sin(t*.9))
for at,m in ((1.3,74),(2.2,77),(3.1,76),(4.0,69)): x+=I.bell(at,m,.075,1.8,.35,.3*np.sin(m))+I.bell(at,m-12,.05,2.0,.2)
# accords par plan : ré m, si b, sol m, la (tension), puis ré majeur
ch=[(4.6,9.0,(38,50,57,62,65)),(9.0,13.0,(34,46,58,62,65)),(13.0,16.6,(31,43,55,58,62,67)),(16.6,20.2,(33,45,57,62,64,69)),(20.2,UP,(33,45,57,61,64,69,73))]
for i,(a,b,ns) in enumerate(ch):
    for m in ns: x+=cordes(a,b,m,(.105 if m>45 else .19)*(1+.13*i),.35 if i<4 else .15,.5,1300+450*i)
# cordes piquées, de plus en plus denses
arp=[(62,65,69,65),(62,65,70,65),(62,67,70,67),(62,64,69,64),(61,64,69,73)]
for i,(a,b,_) in enumerate(ch):
    n=round((b-a)/0.16); st=(b-a)/n
    for j in range(n):
        at=a+j*st; m=arp[i][j%4]; g=(.05+.018*i)*(1.35 if j%4==0 else .85)
        for mm,gg in ((m-12,1),(m,.6 if i>0 else 0),(m+12,.35 if i>2 else 0)):
            if gg:
                i0=int(at*SR); L=int(.30*SR); tt=np.arange(min(L,N-i0))/SR; ph=2*np.pi*I.hz(mm)*tt; s=sum(np.sin(ph*h*(1+.0006*h))/h for h in range(1,11))*np.exp(-tt/.085)*np.minimum(1,tt/.006)
                p=.5*np.sin(j*1.7); q=(p+1)*np.pi/4; x[0,i0:i0+len(s)]+=g*gg*s*np.cos(q); x[1,i0:i0+len(s)]+=g*gg*s*np.sin(q)
# mélodie aux cors, puis tout l'orchestre
for a,b,m in ((9.1,10.9,62),(11.0,12.9,65),(13.1,14.8,67),(14.9,16.5,70),(16.7,19.0,69),(19.1,20.2,74),(20.2,21.4,73),(21.4,22.5,76)):
    x+=cordes(a,b,m-12,.20,.18,.4,1500,5)+cordes(a,b,m,.10,.2,.4,2400,5)
for c in CUT[1:]: x+=grave(c,.62)+I.aspire(c,.055,300,5000,.35)
for a,b,k in ((4.6,9.0,.88),(9.0,16.6,.63),(16.6,20.2,.45)):
    for at in np.arange(a+k,b-.1,k): x+=grave(at,.26)+grave(at+k*.375,.13)
r=20.2
while r<UP-.05: x+=grave(r,.12+.26*((r-20.2)/2.4)**1.5); r+=max(.075,.24-.07*(r-20.2))
x+=I.aspire(UP,.17,350,8500,.75)+I.glide(20.4,UP,38,62,.05)
# le mot s'allume
x+=grave(UP,1.0)+I.boom(UP,170,36,.6,1.3)
for m,a in ((26,.30),(38,.30),(45,.20),(50,.19),(57,.16),(62,.16),(66,.16),(69,.13),(74,.13),(78,.09),(81,.07)): x+=cordes(UP,26.0,m,a,.05,2.4,4200)
for m in (38,45,50,57,62,66): x+=I.brass(UP,m,.10,2.6)
for i,m in enumerate((74,78,81,86,90,93)): x+=I.bell(UP+.18+i*.17,m,.07,2.0,.7,.5*(-1)**i)
for at,m in ((24.5,81),(25.2,86)): x+=I.bell(at,m,.06,2.2,.5)
x+=grave(24.6,.4)
y=np.zeros((2,N))
y[:]=I.reverb(x,3.8,.34,5200); y=np.stack([I.filt(c,lo=28) for c in y]); y=np.tanh(y/np.abs(y).max()*1.9)
y*=np.clip((28.4-t)/2.4,0,1)
cmd=["ffmpeg","-hide_banner","-y","-f","s16le","-ar","48000","-ac","2","-i","-"]; pcm=lambda g:(np.clip(y.T*g,-1,1)*32767).astype('<i2').tobytes()
L=float(re.findall(r"I:\s+(-?[\d.]+) LUFS",subprocess.run([*cmd,"-af","ebur128","-f","null","-"],input=pcm(.8),capture_output=True).stderr.decode())[-1]); g=min(.8*10**((-16-L)/20),.86/np.abs(y).max()); print(L,g)
subprocess.run([*cmd,"-v","error","-c:a","aac","-b:a","192k","/home/claude/biblio/musique.m4a"],input=pcm(g),check=True)
