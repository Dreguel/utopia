import sys, json, math, os
sys.argv=['x','0','o','1','1','1']
src=open('/home/claude/biblio/biblio.py').read()
src=src.replace('src2=src[src.index("S.render.engine=\'CYCLES\'"):]; exec(src2)','src2=src[src.index("S.render.engine=\'CYCLES\'"):src.index("def render(frames")]; exec(src2)').replace("os.path.abspath(__file__)","'/home/claude/biblio/x'")
exec(src)
YP=-.95-CD/2; ox=LET[2][2]-W/2
# étendue vue par la caméra pendant le plan
lo=[1e9,1e9]; hi=[-1e9,-1e9]; path=[]
for i in range(0,37):
    k=i/10; t=13.0+min(k,3.5999); pose(t); q=k/3.6; pos=co.location.copy(); R=co.rotation_euler.to_matrix(); path.append([k,*pos,*R.col[0],*R.col[1],*(-R.col[2])])
    for sx in(-1,1):
        for sy in(-1,1):
            d=R@Vector((sx*18/27,sy*18/27*.5625,-1)); s=(YP-pos.y)/d.y
            if s<0: print('horizon',i); continue
            p=pos+d*s; lo=[min(lo[0],p.x),min(lo[1],p.z)]; hi=[max(hi[0],p.x),max(hi[1],p.z)]
print('vue',lo,hi)
X0_,X1_=lo[0]-1,hi[0]+1; Z0_,Z1_=lo[1]-1,hi[1]+1
PX=44; w=int((X1_-X0_)*PX)//2*2; h=int((Z1_-Z0_)*PX)//2*2; print('planche',w,h)
cel=[]
for o,P,ar,ph,sp,sd,eu in CEL:
    if X0_-1<P.x<X1_+1 and Z0_-1<P.z<Z1_+1:
        a_=0 if ar==0 else .1+3.2*((ar-17)/5)**.8*sp
        if a_<3.7: cel.append([round((P.x-X0_)*PX,1),round((Z1_-P.z)*PX,1),round(a_,2),round(ph,2),round(sd,2)])
json.dump(dict(px=PX,x0=X0_,z1=Z1_,y=YP,w=w,h=h,cw=CW*PX,ch=CH*PX,cells=cel,ox=ox,path=path),open('plan.json','w')); print(len(cel),'cases')
pose(15.0)
for o,*_ in CEL: o.hide_render=True
for o,_ in FLY: o.hide_render=True
for o,*_ in DUST: o.hide_render=True
D=60; co.location=((X0_+X1_)/2,YP-D,(Z0_+Z1_)/2); co.rotation_euler=(math.pi/2,0,0); cam.sensor_width=36; cam.lens=36*D/(X1_-X0_); cam.dof.focus_distance=D; cam.dof.aperture_fstop=.16
for a_,v in dict(air=.0004).items(): setv(a_,v)
R_=S.render; R_.use_motion_blur=False; sc=float(os.environ.get('SC','1')); R_.resolution_x,R_.resolution_y=int(w*sc),int(h*sc); R_.resolution_percentage=100; C.samples=int(os.environ.get('SPP','32')); R_.filepath='/home/claude/biblio/plate/0360.exr'; bpy.ops.render.render(write_still=True)
