"""Finition caméra : halo, rayons autour de la lampe, traînée d'objectif, franges, grain. python3 post.py entrée sortie"""
import os,sys,cv2,numpy as np
FPS=24; CUTS=[0,4.0,7.0,10.6,13.8]; HIT=17.0; FIN=20.0
def fini(im,f):
    t=f/FPS; h,w=im.shape[:2]; x=(im.astype(np.float32)/255)**2.2; lum=x.max(2)
    # lumière réellement vive seulement
    hi=x*np.clip((lum-.55)/.45,0,1)[...,None]; q=max(2,int(round(max(h,w)/480))); b=cv2.resize(hi,(w//q,h//q),interpolation=cv2.INTER_AREA); H,W=b.shape[:2]
    acc=np.zeros_like(b)
    for s,g in ((1.2,.10),(5,.07),(16,.045),(46,.022)): acc+=g*cv2.GaussianBlur(b,(0,0),s)
    acc+=cv2.GaussianBlur(b,(0,0),7)*np.float32([.01,.02,.08])          # halation rouge de la pellicule
    # traînée horizontale bleutée (objectif anamorphique)
    st=cv2.GaussianBlur(b,(0,0),sigmaX=W*.11,sigmaY=.8); acc+=st*np.float32([.62,.34,.24])*(.32 if t>=4 else .08)
    # rayons : flou vers l'extérieur depuis la source
    n=sum(t>=c for c in CUTS)-1
    if n>0 and b.max()>.05:
        m=cv2.GaussianBlur(b.sum(2),(0,0),3); cy,cx=np.unravel_index(m.argmax(),m.shape) if n in(1,2) else (H*.56,W*.5)
        r=b.copy(); k=1.0
        for i in range(6): M=np.float32([[1+.05*2**i/3,0,-cx*.05*2**i/3],[0,1+.05*2**i/3,-cy*.05*2**i/3]]); r=.5*r+.5*cv2.warpAffine(r,M,(W,H))
        acc+=cv2.GaussianBlur(r,(0,0),1.5)*np.float32([1.15,.72,.66] if n>2 else [.8,.8,.9])*(.16 if n==1 else .13)
    a=np.clip(cv2.resize(acc,(w,h),interpolation=cv2.INTER_CUBIC),0,1); x=x+a*(1-np.clip(x,0,1))
    # coup de lumière au choc
    k=t-HIT
    if k>=-1e-6: x+=np.float32([.95,.90,1.0])*.6*np.exp(-max(k,0)/.08)
    x=np.clip(x*1.06,0,1)**(1/2.2); x=x*1.02-.012
    # franges de couleur très légères au bord
    for c,s in ((0,1.0012),(2,.9988)): x[...,c]=cv2.warpAffine(x[...,c],np.float32([[s,0,w/2*(1-s)],[0,s,h/2*(1-s)]]),(w,h),flags=cv2.INTER_CUBIC,borderMode=cv2.BORDER_REPLICATE)
    y_,x_=np.mgrid[-1:1:h*1j,-1:1:w*1j].astype(np.float32); x*=(1-.30*np.clip((x_*x_+y_*y_)/2,0,1)**1.3)[...,None]
    r=np.random.default_rng(f); g=cv2.GaussianBlur(r.normal(0,1,(h,w)).astype(np.float32),(0,0),.7)*.015; x+=(g*(1.05-x.mean(2)*.7))[...,None]
    fade=min(1,t/.5)*(1-np.clip((t-(FIN-.75))/.7,0,1)); return (np.clip(x*fade,0,1)*255+r.random((h,w,1)))\
        .clip(0,255).astype(np.uint8)
if __name__=='__main__':
    os.makedirs(sys.argv[2],exist_ok=True)
    for n in sorted(os.listdir(sys.argv[1])):
        o=f'{sys.argv[2]}/{n}'
        if n.endswith('.png') and not os.path.exists(o): cv2.imwrite(o,fini(cv2.imread(f'{sys.argv[1]}/{n}'),int(n[:4])),[cv2.IMWRITE_PNG_COMPRESSION,1])
