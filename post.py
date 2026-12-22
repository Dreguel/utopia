import sys,cv2,numpy as np,OpenEXR
def rd(p):
    c=OpenEXR.File(p).channels(); a=c.get('RGB') or c.get('RGBA'); a=a.pixels[...,:3] if a is not None else np.dstack([c[k].pixels for k in 'RGB']); return np.nan_to_num(np.minimum(a[...,::-1].astype(np.float32),80))
# exposition, lumière diffuse, seuil, trainée horizontale, saturation
CFG=dict(sertir=(1.18,1.2,.8,.03,1.10),marbre=(1.15,1.0,.8,.0,1.0),contrejour=(.95,1.3,.7,.0,1.0),desert=(1.0,1.0,1.0,.0,1.06),soie=(1.25,.7,.8,.0,1.0),neon=(1.25,1.35,.6,.02,1.05),planete=(1.15,.9,.8,.012,1.05))
def grade(im,sc,rng):
    ex,bl,th,sk,sa=CFG[sc]; h,w=im.shape[:2]; u=w/960; s=cv2.resize(im,(w//4,h//4),interpolation=cv2.INTER_AREA); b=np.maximum(s-th,0)
    g=.09*cv2.GaussianBlur(b,(0,0),2*u)+.06*cv2.GaussianBlur(b,(0,0),8*u)+.045*cv2.GaussianBlur(b,(0,0),26*u)
    if sk: g+=sk*cv2.GaussianBlur(np.maximum(s-5,0),(0,0),sigmaX=30*u,sigmaY=1.7*u)
    im=im+cv2.resize(g*bl,(w,h),interpolation=cv2.INTER_LINEAR); y,x=np.mgrid[0:h,0:w].astype(np.float32); im=im*(1-.85*((x/w-.5)**2+(y/h-.5)**2))[...,None]
    im=im*ex; l=im@np.array([.11,.59,.30],np.float32); im=np.maximum(l[...,None]+(im-l[...,None])*sa,0); mx=im.max(2,keepdims=True); im=im+np.maximum(mx-1.5,0)*.10
    o=np.clip((im*(2.51*im+.03))/(im*(2.43*im+.59)+.14),0,1)**(1/2.2); return np.clip(o*255+rng.normal(0,1.6,(h,w))[...,None],0,255).astype(np.uint8)
if __name__=='__main__':
    r=np.random.default_rng(0)
    for p in sys.argv[1:]: cv2.imwrite(p[:-4]+'.png',grade(rd(p),p.split('/')[-1].split('_')[0],r))
