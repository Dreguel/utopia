# Une vraie bande 35 mm : 24 images inventées, perforations arrondies, piste son, marques de bord. bande.png (couleur + transparence) et images.jpg.
import cv2, numpy as np, glob
from PIL import Image, ImageDraw, ImageFont
P=cv2.imread('/home/claude/onde-repo/tool/biblio/planche.jpg'); r=np.random.default_rng(4)
def af(i,y):   # morceau d'affiche, sans son titre
    x0=(i%8)*480; y0=(i//8)*720; h=349; a=P[y0+int(y*720):y0+int(y*720)+h,x0:x0+480]; return cv2.resize(a,(704,512),interpolation=cv2.INTER_CUBIC)
S=[cv2.imread(f) for f in sorted(glob.glob('src/a*.png'))]
A=[(0,.36),(9,.38),(3,.12),(6,.30),(13,.12),(10,.10),(1,.25),(17,.16),(22,.18),(29,.26),(26,.10),(33,.22),(5,.10),(14,.12),(37,.27),(28,.36),(39,.16),(25,.30)]
im=[af(*a) for a in A]; [im.insert(k,S[j]) for k,j in ((2,2),(6,5),(10,3),(15,12),(18,4),(21,6))]; im=im[:24]
def dev(a):    # tirage film : contraste doux, halo, grain, bords arrondis
    f=a.astype(np.float32)/255; g=cv2.GaussianBlur(np.clip(f-.55,0,1),(0,0),14); f=f+g*np.array([.35,.55,1.0]); f=f**.92; f+=r.normal(0,.030,f.shape[:2])[...,None]; y,x=np.mgrid[-1:1:512j,-1:1:704j]; f*=(1-.28*(x*x+y*y)/2)[...,None]; return np.clip(f,0,1)
im=[dev(a) for a in im]
W,PI=1024,560; n=24     # 3,5 cm de large -> 1024 px ; pas d'image 1,914 cm -> 560
col=np.zeros((PI*n,W,3),np.float32); al=np.ones((PI*n,W),np.float32); col[:]=(.030,.026,.034)
ix0,ix1=236,236+650; ih=474
for k,a in enumerate(im):
    y=k*PI+(PI-ih)//2; b=cv2.resize(a,(ix1-ix0,ih),interpolation=cv2.INTER_AREA); m=np.zeros((ih,ix1-ix0),np.uint8); q=18; cv2.rectangle(m,(q,0),(m.shape[1]-q,ih),255,-1); cv2.rectangle(m,(0,q),(m.shape[1],ih-q),255,-1); [cv2.circle(m,c,q,255,-1) for c in((q,q),(m.shape[1]-q-1,q),(q,ih-q-1),(m.shape[1]-q-1,ih-q-1))]
    m=cv2.GaussianBlur(m,(0,0),1.2).astype(np.float32)[...,None]/255; col[y:y+ih,ix0:ix1]=col[y:y+ih,ix0:ix1]*(1-m)+b*m
# piste son : deux ondes claires
t=np.arange(PI*n); e=np.abs(np.sin(t*2*np.pi*7/(PI*n))*.5+np.sin(t*2*np.pi*23/(PI*n))*.3+np.sin(t*2*np.pi*61/(PI*n))*.2); s=e*(.45+.55*np.abs(np.sin(t*2*np.pi*937/(PI*n))))*15+1.5
xx=np.arange(W)
for c in (192,216): col[np.abs(xx[None,:]-c)<s[:,None]*.62]=(.75,.86,.92)
# marques de bord
big=Image.new('L',(PI*n,60),0); d=ImageDraw.Draw(big); f=ImageFont.truetype('Anton-Regular.ttf',30)
for k in range(n): d.text((k*PI+30,8),'UTOPIA  SAFETY FILM' if k%3==0 else '> %d'%(k+1),font=f,fill=255); d.text((k*PI+390,8),'%dA'%(k+1),font=f,fill=255)
mk=np.array(big).T[:, ::-1].astype(np.float32)/255
for x0 in (2,W-32):
    q=cv2.resize(mk,(30,PI*n),interpolation=cv2.INTER_AREA)[...,None]; col[:,x0:x0+30]=col[:,x0:x0+30]*(1-q)+np.array([.10,.50,.95])*q
# perforations : 4 par image, de chaque côté
pw,ph=82,58
for k in range(n*4):
    cy=int((k+.5)*PI/4)
    for cx in (98,W-98):
        m=np.zeros((ph*2,pw*2),np.uint8); q=13; a,b=pw//2,ph//2; cv2.rectangle(m,(a+q,b),(a+pw-q,b+ph),255,-1); cv2.rectangle(m,(a,b+q),(a+pw,b+ph-q),255,-1); [cv2.circle(m,c,q,255,-1,cv2.LINE_AA) for c in((a+q,b+q),(a+pw-q,b+q),(a+q,b+ph-q),(a+pw-q,b+ph-q))]
        y0,x0=cy-ph,cx-pw; Y=slice(max(0,y0),min(PI*n,y0+ph*2)); al[Y,x0:x0+pw*2]=np.minimum(al[Y,x0:x0+pw*2],1-m[Y.start-y0:Y.stop-y0]/255.)
out=np.dstack([np.clip(col,0,1)*255,al*255]).astype(np.uint8); cv2.imwrite('bande.png',out); print(out.shape)
sh=np.zeros((512*4,704*6,3),np.uint8)
for k,a in enumerate(im): sh[(k//6)*512:(k//6+1)*512,(k%6)*704:(k%6+1)*704]=a*255
cv2.imwrite('images.jpg',sh,[1,92])
v=out[:PI*4].copy(); v=(v[...,:3]*(v[...,3:]/255.)+np.array([200,220,240])*(1-v[...,3:]/255.)).astype(np.uint8); cv2.imwrite('v.jpg',cv2.resize(cv2.rotate(v,cv2.ROTATE_90_COUNTERCLOCKWISE),None,fx=.6,fy=.6,interpolation=cv2.INTER_AREA)); cv2.imwrite('v2.jpg',cv2.resize(sh,None,fx=.3,fy=.3,interpolation=cv2.INTER_AREA))
