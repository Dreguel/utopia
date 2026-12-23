"""40 affiches de films imaginaires (créations originales) → planche.jpg (8×5) et tranches.jpg."""
import numpy as np, cv2, cairocffi as cairo, math, glob, os
W,H=480,720; G='/usr/share/fonts/truetype/google-fonts/'
rng=np.random.default_rng(5)
def fbm(w,h,sc,oct=6,seed=0,ax=1.0):
    r=np.random.default_rng(seed); out=np.zeros((h,w),np.float32); a=1;tot=0
    for o in range(oct):
        gw,gh=max(2,int(sc*2**o)+1),max(2,int(sc*ax*h/w*2**o)+1); out+=a*cv2.resize(r.random((gh,gw)).astype(np.float32),(w,h),interpolation=cv2.INTER_CUBIC); tot+=a; a*=.52
    return out/tot
def hexc(h): return np.float32([int(h[i:i+2],16)/255 for i in(0,2,4)])
def grad(stops):
    y=np.linspace(0,1,H); ps=[p for p,_ in stops]; cs=np.stack([hexc(c) for _,c in stops]); return np.stack([np.interp(y,ps,cs[:,k]) for k in range(3)],1).astype(np.float32)[:,None].repeat(W,1)
yy,xx=np.mgrid[0:H,0:W].astype(np.float32)
def glow(im,x,y,r,c,a=1): d=np.hypot(xx-x*W,yy-y*H)/(r*W); im+=np.exp(-d*d*2)[...,None]*hexc(c)*a; return im
def disc(im,x,y,r,c,soft=1.2): d=np.hypot(xx-x*W,yy-y*H)-r*W; k=np.clip(.5-d/soft,0,1)[...,None]; im[:]=im*(1-k)+hexc(c)*k; return im
def clouds(im,c,cov=.5,seed=0,a=.8,ax=3.,sc=3,y0=0,y1=1):
    n=np.clip((fbm(W,H,sc,7,seed,ax)-cov)*5,0,1)*np.clip((yy/H-y0)*8,0,1)*np.clip((y1-yy/H)*8,0,1); return im*(1-a*n[...,None])+hexc(c)*a*n[...,None]
def ridge(im,base,amp,c,seed,rough=5,haze=None):
    n=fbm(W,4,rough,7,seed)[0]; top=(base-amp*(n-.35)*2)*H; k=np.clip(yy-top[None],0,1)[...,None]; col=hexc(c)[None,None]*np.ones_like(im)
    if haze is not None: q=np.clip((yy-top[None])/(.28*H),0,1)[...,None]; col=col*(1-q)+hexc(haze)*q
    im[:]=im*(1-k)+col*k; return im
def vec(im,fn,c='000000',a=1.,blur=0):
    s=cairo.ImageSurface(cairo.FORMAT_A8,W,H); x=cairo.Context(s); fn(x); s.flush(); m=np.frombuffer(s.get_data(),np.uint8).reshape(H,s.get_stride())[:,:W].astype(np.float32)/255
    if blur: m=cv2.GaussianBlur(m,(0,0),blur)
    m=(m*a)[...,None]; im[:]=im*(1-m)+hexc(c)*m; return im
def person(x,cx,cy,h,coat=True):
    s=h/100; x.save(); x.translate(cx*W,cy*H); x.scale(s,s); x.arc(0,-92,7.5,0,7); x.fill()
    x.move_to(-3,-86); x.curve_to(-14,-82,-15,-78,-16,-64); x.line_to(-15,-40); x.curve_to(-16,-30,-17,-22,-15,-16) if coat else x.line_to(-10,-40)
    x.line_to(-8,-17); x.line_to(-8,0); x.line_to(-2,0); x.line_to(0,-20); x.line_to(3,0); x.line_to(9,0); x.line_to(8,-17); x.line_to(14,-16); x.curve_to(16,-30,14,-40,15,-64); x.curve_to(15,-78,13,-82,3,-86); x.close_path(); x.fill(); x.restore()
def tree(x,cx,cy,h,seed=1):
    r=np.random.default_rng(seed)
    def br(px,py,a,l,w):
        if l<3: return
        qx,qy=px+math.cos(a)*l,py+math.sin(a)*l; x.set_line_width(w); x.move_to(px,py); x.line_to(qx,qy); x.stroke()
        for d in (-1,1): br(qx,qy,a+d*r.uniform(.22,.6),l*r.uniform(.66,.82),w*.68)
    x.set_line_cap(1); br(cx*W,cy*H,-math.pi/2,h*.27,h*.05)
def fir(x,cx,cy,h):
    for i in range(6):
        t=i/6; x.move_to(cx*W,(cy*H)-h*(1-t*.8)); w=h*(.06+.17*t); y=cy*H-h*(.80-t*.8); x.line_to(cx*W+w,y); x.line_to(cx*W-w,y); x.close_path(); x.fill()
def photo(p,crop,tint=None,dark=1.):
    im=cv2.imread(p)[:,:,::-1].astype(np.float32)/255; h,w=im.shape[:2]; cx,cw=crop; tw=int(h*W/H*cw); x0=int(np.clip(cx*w-tw/2,0,w-tw)); th=int(tw*H/W); y0=max(0,(h-th)//2); im=cv2.resize(im[y0:y0+th,x0:x0+tw],(W,H),interpolation=cv2.INTER_CUBIC)*dark
    if tint: l=im.mean(2,keepdims=True); im=im*.45+l*hexc(tint)*1.3*.55*1.6
    return im
C='/home/claude/cite/p/'; E3='/home/claude/intro3d_v2/p1/'
S=[]
def add(title,fn,font='Anton',tc='FFFFFF',pos='bas',sub='',spine='14161C',size=1.): S.append((title,fn,font,tc,pos,sub,spine,size))
def f(*a): return lambda: a
# ---- scènes
def s_desert():
    im=grad([(0,'1B2A5A'),(.45,'E0764A'),(.62,'FFD08A'),(1,'FFD08A')]); im=clouds(im,'FF9E6A',.52,3,.6,y1=.55); im=glow(im,.66,.55,.5,'FFB060',.6); im=disc(im,.66,.53,.12,'FFF0C0'); im=ridge(im,.66,.10,'B0522F',5,2,'8A3A28'); im=ridge(im,.80,.12,'6A2A22',9,1.4,'32121A'); return vec(im,lambda x:person(x,.36,.80,78),'1A0A10')
def s_mer():
    im=grad([(0,'05101F'),(.5,'123A5C'),(.56,'5FA6B8'),(.57,'0C2C42'),(1,'020A14')]); im=clouds(im,'2A5674',.5,8,.7,y1=.54); im=glow(im,.5,.30,.5,'BFE6F0',.5); im=disc(im,.5,.28,.11,'F2FBFF'); n=fbm(W,H,10,5,4,9); im+=((yy/H>.57)*np.exp(-((xx/W-.5)/.10)**2)*np.clip(n-.45,0,1)*3.2)[...,None]*hexc('CFEFFA')
    return vec(im,lambda x:(x.move_to(.40*W,.60*H),x.curve_to(.45*W,.635*H,.55*W,.635*H,.60*W,.60*H),x.close_path(),x.fill(),x.rectangle(.498*W,.50*H,2.5,.10*H),x.fill(),person(x,.46,.605,38)),'04090F')
def s_foret(c1='0B1F1A',c2='9FD8B0',c3='030A08',who=True):
    im=grad([(0,c1),(.6,c2),(1,c1)]); im=glow(im,.5,.55,.55,c2,.5); r=np.random.default_rng(3)
    for L in range(4):
        k=L/3; col=hexc(c2)*(1-k)*.75+hexc(c3)*k; hx=''.join('%02X'%int(np.clip(v,0,1)*255) for v in col); im=vec(im,lambda x:[fir(x,r.uniform(-.05,1.05),.74+.10*L,r.uniform(240,430)*(1+.35*L)) for _ in range(9-L*2) if True],hx)
        im=clouds(im,c2,.55,L,.35,5,2,.45,.95)
    im[int(.86*H):]=im[int(.86*H):]*.3+hexc(c3)*.7
    return vec(im,lambda x:person(x,.5,.88,92),'020504') if who else im
def s_eclipse():
    im=np.ones((H,W,3),np.float32)*hexc('05040C'); d=np.hypot(xx-.5*W,yy-.42*H)/W; a=np.arctan2(yy-.42*H,xx-.5*W); n=fbm(720,8,14,5,6)[0]; q=np.interp((a+np.pi)/(2*np.pi)*719,np.arange(720),n); im+=(np.exp(-np.clip(d-.27,0,9)/(.02+.16*q**2.2))*(d>.27))[...,None]*hexc('C8A8FF')*1.25; return disc(im,.5,.42,.272,'030208',2)
def s_ville(i,cx,tint=None,d=1.): return lambda: photo(C+i,(cx,1.),tint,d)
def s_maison():
    im=grad([(0,'0A0D1E'),(.7,'3B3F74'),(1,'0B0B18')]); im=clouds(im,'5A5E96',.5,12,.6); im=disc(im,.72,.2,.13,'E8E6D0'); im=ridge(im,.80,.10,'07070F',2,2); im=vec(im,lambda x:(x.rectangle(.34*W,.50*H,.30*W,.28*H),x.fill(),x.move_to(.30*W,.505*H),x.line_to(.49*W,.37*H),x.line_to(.68*W,.505*H),x.fill(),x.rectangle(.56*W,.38*H,.04*W,.10*H),x.fill(),tree(x,.14,.82,260,4),tree(x,.88,.84,230,9)),'06060D')
    for wx,wy in ((.40,.56),(.53,.56),(.40,.66)): im=vec(im,lambda x:(x.rectangle(wx*W,wy*H,.055*W,.055*H),x.fill()),'FFC860'); im=glow(im,wx+.027,wy+.027,.10,'FF9A30',.35)
    return im
def s_route():
    im=grad([(0,'2A0F3A'),(.5,'F0567A'),(.56,'FFB870'),(1,'1A0A20')]); im=disc(im,.5,.50,.20,'FFE2A0'); 
    for i in range(7): im[int((.49+i*.022)*H):int((.49+i*.022)*H)+2+i]=im[int(.45*H),0]*.9
    im=ridge(im,.60,.05,'5A1A4A',6,4); k=(yy/H>.585)[...,None]; im=np.where(k,hexc('1A0A20')*np.ones_like(im),im); im=vec(im,lambda x:(x.move_to(.485*W,.585*H),x.line_to(.515*W,.585*H),x.line_to(1.0*W,H),x.line_to(0,H),x.fill()),'2C1430')
    return vec(im,lambda x:[(x.move_to((.5-.004*(1+9*a))*W,(.585+.415*a**1.6)*H),x.line_to((.5+.004*(1+9*a))*W,(.585+.415*a**1.6)*H),x.line_to((.5+.004*(1+9*b))*W,(.585+.415*b**1.6)*H),x.line_to((.5-.004*(1+9*b))*W,(.585+.415*b**1.6)*H),x.fill()) for a,b in ((.12,.2),(.3,.42),(.55,.72),(.86,1))],'FFD9A0')
def s_espace(c1='0A0616',c2='7A3FF0',c3='F07AB0',seed=7):
    n=fbm(W,H,3,8,seed); m=fbm(W,H,4,8,seed+1); im=np.ones((H,W,3),np.float32)*hexc(c1); im+=np.clip(n-.45,0,1)[...,None]*3.4*hexc(c2)+np.clip(m-.52,0,1)[...,None]*3.6*hexc(c3); r=np.random.default_rng(seed); 
    st=(r.random((H,W))>.9975)*r.random((H,W)); im+=cv2.GaussianBlur(st.astype(np.float32),(0,0),.8)[...,None]*3.5; return im
def s_astro(): im=s_espace('04070F','1F6AA8','E8A25A',21); im=disc(im,.72,.95,.62,'0A1420',3); d=np.hypot(xx-.72*W,yy-.95*H)/(.62*W); im+=(np.exp(-np.clip(d-1,0,9)*22)*(d>1))[...,None]*hexc('8FD0FF')*.9; return vec(im,lambda x:person(x,.40,.62,70),'000000')
def s_neige():
    im=grad([(0,'8FA6BE'),(.55,'DCE6EE'),(1,'F6FAFC')]); im=ridge(im,.52,.20,'7C93AC',14,3,'C8D6E2'); im=ridge(im,.66,.10,'5D748E',22,4,'E6EEF4'); im=vec(im,lambda x:[fir(x,a,b,c) for a,b,c in ((.1,.80,150),(.2,.78,110),(.86,.81,170),(.95,.79,120))],'22303E'); im=vec(im,lambda x:person(x,.5,.86,64),'8E1420'); r=np.random.default_rng(2)
    return vec(im,lambda x:[(x.arc(r.uniform(0,W),r.uniform(0,H),r.uniform(1,3.4),0,7),x.fill()) for _ in range(260)],'FFFFFF',.85,.6)
def s_oeil(c='E8B030'):
    im=np.ones((H,W,3),np.float32)*hexc('07070A'); d=np.hypot(xx-.5*W,yy-.44*H)/(.36*W); a=np.arctan2(yy-.44*H,xx-.5*W); r=np.random.default_rng(1); n=np.interp((a+np.pi)/(2*np.pi)*400,np.arange(401),np.r_[r.random(400),.5]); iris=np.clip((1-d)*8,0,1)*np.clip((d-.36)*12,0,1)*(.35+.9*n*(1.2-d)); im+=iris[...,None]*hexc(c)*1.5; return disc(im,.40,.36,.035,'FFFFFF',6)
def s_ondes():
    im=np.ones((H,W,3),np.float32)*hexc('F2E6D0')
    for i in range(16,0,-1): im=disc(im,.5,.43,.035*i,('D8432B','F2E6D0')[i%2])
    return vec(im,lambda x:person(x,.5,.515,120),'14141A')
def s_escalier():
    im=np.ones((H,W,3),np.float32)*hexc('F0B62A')
    return vec(im,lambda x:(x.move_to(0,.78*H),[ (x.line_to(i/9*W,(.78-i*.055)*H),x.line_to((i+1)/9*W,(.78-i*.055)*H)) for i in range(9)],x.line_to(W,H),x.line_to(0,H),x.fill(),person(x,.61,.505,104)),'1C1620')
def s_phare():
    im=grad([(0,'0C1424'),(.6,'2E5468'),(1,'060C14')]); im=clouds(im,'42707F',.48,31,.7); b=np.arctan2(yy-.35*H,xx-.52*W); im+=(np.exp(-((np.abs(b)-.22)/.10)**2)*np.exp(-np.hypot(xx-.52*W,yy-.35*H)/(.8*W)))[...,None]*hexc('FFF0B0')*1.1; im=ridge(im,.82,.08,'05080D',4,3); return glow(vec(im,lambda x:(x.move_to(.47*W,.80*H),x.line_to(.495*W,.38*H),x.line_to(.545*W,.38*H),x.line_to(.57*W,.80*H),x.fill(),x.rectangle(.49*W,.33*H,.06*W,.04*H),x.fill(),x.move_to(.485*W,.33*H),x.line_to(.52*W,.30*H),x.line_to(.555*W,.33*H),x.fill()),'05080D'),.52,.35,.06,'FFF6D0',1.6)
def s_arbre():
    im=grad([(0,'F6C9A8'),(.6,'E77C6A'),(1,'5A1E3A')]); im=disc(im,.5,.42,.34,'FFF1D8',2); im=ridge(im,.80,.05,'3A1028',8,2); return vec(im,lambda x:(tree(x,.5,.82,470,12),person(x,.70,.83,56)),'2A0A1E')
def s_montagne():
    im=grad([(0,'0E2036'),(.5,'E89A6A'),(1,'F0C090')]); im=clouds(im,'FFC8A0',.5,17,.6,y1=.5)
    for i,(b,a,c) in enumerate(((.46,.24,'7A6A84'),(.58,.18,'54506E'),(.70,.14,'2F3350'),(.84,.10,'10162A'))): im=ridge(im,b,a,c,30+i,3+i,'C89080' if i<2 else None)
    return im
def s_visages(a,b):
    im=grad([(0,a),(1,b)]);
    def face(x,cx,fl):
        x.save(); x.translate(cx*W,.46*H); x.scale(fl*3.5,3.5); x.move_to(-30,60); x.curve_to(-26,40,-10,40,-8,28); x.curve_to(-12,25,4,27,6,24); x.curve_to(8,21,6,19,7,17); x.curve_to(10,15,8,13,8,12); x.curve_to(14,10,9,3,8,-1); x.curve_to(9,-8,8,-16,2,-24); x.curve_to(-10,-38,-34,-34,-40,-16); x.curve_to(-46,4,-34,14,-36,30); x.curve_to(-40,44,-60,46,-64,60); x.close_path(); x.fill(); x.restore()
    im=vec(im,lambda x:face(x,.36,1),b); return vec(im,lambda x:face(x,.66,-1),a,.88)
def s_neon():
    im=photo(C+'v165.png',(.5,.9),'5040FF',.55); im=glow(im,.5,.4,.5,'FF2A9A',.35); im=vec(im,lambda x:(x.set_line_width(7),x.arc(.5*W,.40*H,.26*W,0,7),x.stroke()),'FF5AB8',1,7); im=vec(im,lambda x:(x.set_line_width(4),x.arc(.5*W,.40*H,.26*W,0,7),x.stroke()),'FFE6F4'); return vec(im,lambda x:person(x,.5,.62,190),'08050E')
def tint(fn,c,k=.6): return lambda: (lambda im: im*(1-k)+im.mean(2,keepdims=True)*hexc(c)*1.7*k)(fn())
F=dict(A='Anton',B='BebasNeue',I='Inter')
add('LES SABLES',s_desert,'A','FFF0D0','haut','UN FILM DE LÉA MARCHAND','C2572E'); add('AU LARGE',s_mer,'B','E6F6FF','haut','LA MER N’OUBLIE RIEN','0F3350'); add('SOUS-BOIS',s_foret,'A','EAF7EC','haut','N’ENTREZ PAS APRÈS MINUIT','12382C'); add('TOTALITÉ',s_eclipse,'B','FFFFFF','bas','SEPT MINUTES DE NUIT','2A1A5A')
add('LE DERNIER ÉTAGE',s_ville('0395.png',.62),'A','FFD9A0','bas','','A85A20',.8); add('LA MAISON VIDE',s_maison,'A','FFE0A0','bas','QUELQU’UN A LAISSÉ LA LUMIÈRE','20224A',.85); add('PLEIN SUD',s_route,'A','FFF2C8','haut','','D8436A'); add('NÉBULA',s_espace,'B','FFFFFF','centre','L’ESPACE A UNE MÉMOIRE','4A2A9A',1.2)
add('SEULS LÀ-HAUT',s_astro,'B','DCEBFF','haut','','143A5E'); add('BLANC',s_neige,'A','8E1420','haut','','DDE6EE',1.3); add('TÉMOIN',s_oeil,'A','F0C050','bas','IL A TOUT VU','15130C',1.1); add('VERTIGES',s_ondes,'A','14141A','bas','','D8432B')
add('LA MARCHE',s_escalier,'A','1C1620','haut','UNE COMÉDIE QUI MONTE','F0B62A'); add('LE GARDIEN DU PHARE',s_phare,'B','FFF3C4','bas','','1E3E50',.85); add('RACINES',s_arbre,'A','FFF1D8','bas','','C85A54'); add('LES CIMES',s_montagne,'A','FFFFFF','haut','','3A3F60')
add('ELLE ET LUI',lambda:s_visages('E8505A','2A1A4A'),'B','FFFFFF','bas','','7A2A5A'); add('MINUIT ROSE',s_neon,'A','FFD0EC','bas','','C8287A'); add('AURORE',s_ville('v90.png',.30,'FF9A5A'),'B','FFFFFF','haut','','D87A40'); add('MÉTAL FROID',s_ville('v235.png',.45,'5A8AFF',.9),'A','D8E4FF','haut','','2A3E70',.9)
add('LE SIGNAL',lambda:s_espace('020A0C','0FA890','C8F060',33),'A','E8FFF0','bas','IL VIENT DE PARTOUT','0C6A5C'); add('ORAGE',tint(s_phare,'8A7AFF'),'A','F0ECFF','haut','','3E3480',1.2); add('LA RIVIÈRE ROUGE',tint(s_mer,'FF3A2A',.85),'B','FFE0D0','haut','','8A1A14',.9); add('CHLOROPHYLLE',lambda:s_foret('1A2A08','E0F07A','0A1004'),'B','FBFFD8','haut','','6A8A1E',.95)
add('SOLEIL NOIR',tint(s_eclipse,'FF8A2A',.95),'A','FFE0B0','bas','','B84A0C'); add('DUEL AU CRÉPUSCULE',tint(s_desert,'FF5030',.6),'A','FFE8C0','haut','','7A1E14',.72); add('IRIS',lambda:s_oeil('3AB0FF'),'B','D0ECFF','bas','','0F2C4A',1.4); add('PARALLÈLES',lambda:s_visages('F0C040','1A6A6A'),'A','1A2A2A','bas','','1A7A74')
add('L’HIVER DERNIER',tint(s_neige,'4A6AFF',.5),'B','1A2A5A','haut','','6A86C8'); add('ASCENSION',tint(s_montagne,'FF5A9A',.6),'A','FFF0F6','haut','','B83A70'); add('LA FUGUE',tint(s_escalier,'FF4A5A',.9),'A','FFFFFF','haut','','D83A4A',1.1); add('ORBITE 9',tint(s_astro,'B07AFF',.6),'B','F0E6FF','haut','','4A2A78')
add('NOCTURNE',tint(s_maison,'2ACAB0',.8),'B','DFFFF8','bas','','0E4A48',1.1); add('KILOMÈTRE ZÉRO',tint(s_route,'3A8AFF',.8),'A','E0F0FF','haut','','1E4A9A',.85); add('AMBRE',tint(s_arbre,'FFB020',.8),'A','FFF6D8','bas','','D89014',1.2); add('LE CERCLE',tint(s_ondes,'3AB07A',.8),'A','0A2A1C','bas','','2A8A5C')
add('TOUR DE NUIT',s_ville('0340.png',.7),'B','FFE6B8','haut','','5A3414',.95); add('ÉTOILE FILANTE',lambda:s_espace('0A0408','F04030','FFC040',52),'A','FFFFFF','haut','','C83A1E',.8); add('BRUME',lambda:s_foret('3A4650','C8D4DA','10161A'),'A','FFFFFF','centre','','74858F',1.2); add('UTOPIA',s_ville('v165.png',.5),'A','FFFFFF','bas','LE FILM','6A3AE0',1.1)
FT={'A':'/home/claude/cite/Anton-Regular.ttf','B':'/home/claude/cite/BebasNeue-Regular.ttf','I':'/home/claude/onde-repo/assets/fonts/Inter-Bold.ttf'}
from PIL import Image, ImageDraw, ImageFont
def finish(i):
    t,fn,fo,tc,pos,sub,sp,sz=S[i]; im=fn(); g=np.random.default_rng(i).normal(0,.02,(H,W,1)); v=1-.55*(((xx/W-.5)**2+(yy/H-.5)**2)*1.4)[...,None]; im=np.clip(im*v+g,0,1)
    y={'haut':.045,'bas':.80,'centre':.40}[pos]; k=np.exp(-((yy/H-(y+.08))/.13)**2)[...,None]; lum=np.mean([int(tc[a:a+2],16) for a in(0,2,4)]); im=im*(1-.38*k) if lum>120 else im*(1-.2*k)+.2*k
    p=Image.fromarray((im*255).astype(np.uint8)); d=ImageDraw.Draw(p); fs=10
    while True:
        ft=ImageFont.truetype(FT[fo],fs+4)
        if d.textlength(t,font=ft)>W*.86*min(1,sz) or fs>150*sz: break
        fs+=4
    ft=ImageFont.truetype(FT[fo],fs); bb=d.textbbox((0,0),t,font=ft); th=bb[3]-bb[1]; ty=y*H if pos!='bas' else .925*H-th-(18 if sub else 0); d.text((W/2-(bb[0]+bb[2])/2,ty-bb[1]),t,font=ft,fill='#'+tc)
    if sub: f2=ImageFont.truetype(FT['I'],15); d.text((W/2,ty+th+10),sub,font=f2,fill='#'+tc,anchor='ma')
    f3=ImageFont.truetype(FT['B'],13); d.text((W/2,H*.965),'UN FILM PRÉSENTÉ PAR UTOPIA   ·   IMAGE   ·   MUSIQUE   ·   MONTAGE',font=f3,fill='#'+tc,anchor='mm'); return p
sheet=Image.new('RGB',(W*8,H*5)); sw,sh=72,H; sp=Image.new('RGB',(sw*40,sh))
for i in range(40):
    p=finish(i); sheet.paste(p,((i%8)*W,(i//8)*H)); t,_,fo,tc,*_r=S[i]; c=S[i][6]; a=Image.new('RGB',(sh,sw),'#'+c); d=ImageDraw.Draw(a); L=np.mean([int(c[k:k+2],16) for k in(0,2,4)]); ink='#15151A' if L>150 else '#F4EEE2'; fs=50
    while d.textlength(t,font=ImageFont.truetype(FT[fo],fs))>sh*.70: fs-=2
    d.text((sh*.09,sw/2+1),t,font=ImageFont.truetype(FT[fo],fs),fill=ink,anchor='lm'); d.rectangle((sh*.88,sw*.22,sh*.945,sw*.78),outline=ink,width=3); d.line((sh*.045,sw*.2,sh*.045,sw*.8),fill=ink,width=4); sp.paste(a.rotate(-90,expand=True),(i*sw,0))
sheet.save('planche.jpg',quality=93); sp.save('tranches.jpg',quality=94); sheet.resize((1600,1500)).save('/tmp/planche.png')
