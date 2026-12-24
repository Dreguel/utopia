"""Musique de l'intro « Pellicule » (création originale)."""
import sys, re, subprocess, numpy as np
sys.dont_write_bytecode=True; sys.path.insert(0,'/home/claude/onde-repo/tool'); import intro_sound as I
I.longueur(20.6); t,N,SR=I.t,I.N,I.SR; rng=np.random.default_rng(3)
CUT=[0,4.6,9.0,13.0,16.6]; HIT=17.0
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
# le projecteur : 24 griffes par seconde, moteur, défilement du film
st=lambda f,lo,hi: np.stack([I.filt(rng.standard_normal(N),lo,hi),I.filt(rng.standard_normal(N),lo,hi)])*f
clic=np.zeros((2,N))
for j,at in enumerate(np.arange(.45,10.6,1/24)):
    i0=int((at+rng.uniform(-.0012,.0012))*SR); L=int(.03*SR); tt=np.arange(L)/SR; g=(1 if j%2 else .72)*rng.uniform(.85,1.1)
    v=(np.sin(2*np.pi*(1900+240*(j%2))*tt)*.4+np.sin(2*np.pi*820*tt)*.6+rng.standard_normal(L)*.55)*np.exp(-tt/.0045)*g; clic[0,i0:i0+L]+=v; clic[1,i0:i0+L]+=v*.85
clic=np.stack([I.filt(c,500,5200) for c in clic]); lev=np.interp(t,[0,.4,1.4,4,4.05,7,7.05,10.6,20],[0,.0,.16,.13,.05,.07,.05,0,0]); x+=clic*lev
x+=st(1,120,480)*.05*np.interp(t,[0,.5,2,4,7,8],[0,.4,1,.8,.4,0])*(1+.35*np.sin(2*np.pi*24*t))
x+=st(1,2500,9000)*.012*tenu(.6,7,1,1)
# nappe grave, puis accords : ré mineur → si bémol → sol mineur → la → ré majeur
for m,a in ((26,.30),(38,.17),(45,.07)): x+=cordes(.2,7.0,m,a,2.2,1.0,480)
for at,m in ((1.5,74),(2.5,81),(3.3,77)): x+=I.bell(at,m,.05,1.8,.35,.4*np.sin(m))
CUTS=[0,4.0,7.0,10.6,13.8]
ch=[(4.0,7.0,(38,50,57,62)),(7.0,10.6,(34,46,58,62,65)),(10.6,13.8,(31,43,55,58,62,67)),(13.8,15.6,(33,45,57,62,64,69)),(15.6,HIT,(33,45,57,61,64,69,73))]
for i,(a,b,ns) in enumerate(ch):
    for m in ns: x+=cordes(a,b,m,(.095 if m>45 else .20)*(1+.16*i),.4 if i<3 else .15,.4,1100+520*i)
arp=[None,(62,65,70,65),(62,67,70,67),(62,64,69,64),(61,64,69,73)]
for i,(a,b,_) in enumerate(ch):
    if not arp[i]: continue
    n=round((b-a)/.15); d=(b-a)/n
    for j in range(n):
        at=a+j*d; m=arp[i][j%4]; g=(.045+.022*i)*(1.4 if j%4==0 else .85)
        for mm,gg in ((m-24,.9),(m-12,1),(m,.6 if i>1 else 0)):
            if gg:
                i0=int(at*SR); L=int(.28*SR); tt=np.arange(min(L,N-i0))/SR; ph=2*np.pi*I.hz(mm)*tt; q=sum(np.sin(ph*h*(1+.0006*h))/h for h in range(1,11))*np.exp(-tt/.075)*np.minimum(1,tt/.005); p=.5*np.sin(j*1.7); k=(p+1)*np.pi/4; x[0,i0:i0+len(q)]+=g*gg*q*np.cos(k); x[1,i0:i0+len(q)]+=g*gg*q*np.sin(k)
for a,b,m in ((7.1,8.8,62),(8.9,10.5,65),(10.7,12.1,67),(12.2,13.7,70),(13.9,15.5,69),(15.6,16.9,73)): x+=cordes(a,b,m-12,.20,.18,.35,1600,5)+cordes(a,b,m,.10,.2,.35,2600,5)
# la lampe s'allume dans l'objectif
x+=I.aspire(4.95,.07,250,5000,.8)+grave(4.95,.75)+I.boom(4.95,140,33,.35,1.4); x+=I.bell(4.97,86,.05,2.2,.6)
# les images claquent sur les lettres
bat=np.zeros((2,N)); r=10.6
while r<HIT-.12:
    i0=int(r*SR); L=int(.05*SR); tt=np.arange(L)/SR; v=rng.standard_normal(L)*np.exp(-tt/.011)*(.5+.5*rng.random()); bat[0,i0:i0+L]+=v*rng.uniform(.6,1); bat[1,i0:i0+L]+=v*rng.uniform(.6,1); r+=.125
x+=np.stack([I.filt(c,900,7000) for c in bat])*.11
for c in CUTS[1:]: x+=grave(c,.68)+I.aspire(c,.05,300,5000,.35)
for a,b,k in ((7.0,10.6,.60),(10.6,13.8,.60),(13.8,15.6,.45)):
    for at in np.arange(a+k,b-.1,k): x+=grave(at,.28)+grave(at+k*.375,.14)
r=15.6
while r<HIT-.05: x+=grave(r,.14+.30*((r-15.6)/1.4)**1.5); r+=max(.075,.22-.11*(r-15.6))
x+=I.aspire(HIT,.18,350,8500,.7)+I.glide(15.6,HIT,38,62,.05)
x[:,int((HIT-.09)*SR):int(HIT*SR)]*=.12      # un souffle de silence juste avant le choc
x+=grave(HIT,1.15)+I.boom(HIT,170,34,.75,1.5)
for m,a in ((26,.32),(38,.30),(45,.20),(50,.19),(57,.16),(62,.16),(66,.16),(69,.13),(74,.13),(78,.08)): x+=cordes(HIT,18.9,m,a,.03,1.3,4300)
for m in (38,45,50,57,62,66): x+=I.brass(HIT,m,.12,2.1)
for i,m in enumerate((74,81,86,90)): x+=I.bell(HIT+.55+i*.24,m,.055,1.7,.7,.5*(-1)**i)
y=np.zeros((2,N))
y[:]=I.reverb(x,3.8,.34,5200); y=np.stack([I.filt(c,lo=28) for c in y]); y=np.tanh(y/np.abs(y).max()*1.9)
y*=np.clip((20.4-t)/1.6,0,1)
cmd=["ffmpeg","-hide_banner","-y","-f","s16le","-ar","48000","-ac","2","-i","-"]; pcm=lambda g:(np.clip(y.T*g,-1,1)*32767).astype('<i2').tobytes()
L=float(re.findall(r"I:\s+(-?[\d.]+) LUFS",subprocess.run([*cmd,"-af","ebur128","-f","null","-"],input=pcm(.8),capture_output=True).stderr.decode())[-1]); g=min(.8*10**((-16-L)/20),.86/np.abs(y).max()); print(L,g)
subprocess.run([*cmd,"-v","error","-c:a","aac","-b:a","192k","/home/claude/pelli/musique.m4a"],input=pcm(g),check=True)
