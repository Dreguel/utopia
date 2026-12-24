# Huit flocons de vraie neige (amas de cristaux), des plus nets aux plus flous.
import numpy as np, cv2, sys
r=np.random.default_rng(12); N=96; sh=np.zeros((N*2,N*4,4),np.uint8)
for k in range(8):
    a=np.zeros((N*4,N*4),np.float32); c=N*2
    for _ in range(70):
        p=r.normal(0,N*.42,2)*[1,r.uniform(.7,1)]+c; t=r.uniform(0,np.pi); L=r.uniform(.12,.42)*N
        d=np.array([np.cos(t),np.sin(t)])*L; b=np.zeros_like(a); cv2.line(b,tuple(int(v) for v in p-d),tuple(int(v) for v in p+d),float(r.uniform(.25,.6)),int(r.integers(8,22)),cv2.LINE_AA); a+=b
    a=cv2.GaussianBlur(a,(0,0),[9,9,11,13,18,26,38,50][k]); y,x=np.mgrid[0:N*4,0:N*4]; f=np.clip(1.9-np.hypot(x-c,y-c)/(N*1.0),0,1); a=a*f; a=np.clip(a/np.percentile(a[a>.02],93),0,1)
    a=cv2.resize(a,(N,N),interpolation=cv2.INTER_AREA); q=sh[(k//4)*N:(k//4+1)*N,(k%4)*N:(k%4+1)*N]; q[...,:3]=255; q[...,3]=(a*255).astype(np.uint8)
cv2.imwrite(sys.argv[1],sh)
