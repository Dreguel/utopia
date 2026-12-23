"""Étalonnage : halo doux, léger voile d'objectif, courbe cinéma, grain fin."""
import os, sys
import cv2, numpy as np, OpenEXR
FPS=30
def grade(p,f):
    im=OpenEXR.File(p).channels()['RGB'].pixels[:,:,::-1].astype(np.float32); im=np.nan_to_num(im); h,w=im.shape[:2]
    b=np.minimum(cv2.resize(np.maximum(im-.75,0),(w//4,h//4),interpolation=cv2.INTER_AREA),12); acc=np.zeros_like(b)
    for s,g in ((1.5,.22),(6,.13),(20,.07),(70,.045)): acc+=g*cv2.GaussianBlur(b,(0,0),s*h/1080)
    im=im+cv2.resize(acc,(w,h),interpolation=cv2.INTER_LINEAR)
    x=im*1.05; x=(x*(2.51*x+.03))/(x*(2.43*x+.59)+.14)
    x=np.clip(x,0,1)**(1/2.2)
    t=f/FPS; x*=1-min(1,max(0,(t-3.35)/.55))**1.5
    rng=np.random.default_rng(f); g=cv2.resize(rng.normal(0,.011,(h//2,w//2)).astype(np.float32),(w,h)); x+=g[...,None]*(.4+.6*(1-x))*(x.mean()>0)
    return (np.clip(x,0,1)*255+.5).astype(np.uint8)
if __name__=='__main__':
    for f in sorted(os.listdir(sys.argv[1])):
        cv2.imwrite(f'{sys.argv[2]}/{f[:4]}.png',grade(f'{sys.argv[1]}/{f}',int(f[:4])),[cv2.IMWRITE_PNG_COMPRESSION,1])
