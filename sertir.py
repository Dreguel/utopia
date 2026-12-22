from base import *
import cv2
from mathutils import Quaternion,Matrix
from PIL import Image,ImageDraw,ImageFont
C.max_bounces=5; world((.0003,.0004,.0009))
# ---------- lettres taillées en biseau (arête centrale), à partir de la distance au bord
PX=3600; WW=4.85; INS=215; f=ImageFont.truetype('Bebas.ttf',1330)
try: f.set_variation_by_axes([600])
except Exception: pass
im=Image.new('L',(PX+900,1300),0); dr=ImageDraw.Draw(im); TR=78; tot=sum(f.getlength(c) for c in 'UTOPIA')+TR*5+INS; x=(im.width-tot)/2; ub=None
for ch in 'UTOPIA':
    dr.text((x,1130),ch,font=f,fill=255,anchor='ls')
    if ch=='U': bb=f.getbbox('U',anchor='ls'); ub=(x+bb[0],x+bb[2],1130+bb[1],1130+bb[3])
    x+=f.getlength(ch)+TR
    if ch=='U': # U élargi : on écarte les deux branches pour y loger la planète
        q=np.asarray(im).copy(); mx_=int((ub[0]+ub[1])/2); q2=np.zeros_like(q); q2[:,:mx_]=q[:,:mx_]; q2[:,mx_:mx_+INS]=q[:,mx_:mx_+1]; q2[:,mx_+INS:]=q[:,mx_:-INS]; im=Image.fromarray(q2); dr=ImageDraw.Draw(im); ub=(ub[0],ub[1]+INS,ub[2],ub[3]); x+=INS
a=np.asarray(im); ys,xs=np.nonzero(a>127); sc=WW/(xs.max()-xs.min()); cx=(xs.max()+xs.min())/2; cz=(ys.max()+ys.min())/2
big=cv2.resize(a,None,fx=1,fy=1); D=cv2.distanceTransform((big>127).astype(np.uint8),cv2.DIST_L2,cv2.DIST_MASK_PRECISE); H=cv2.GaussianBlur(D,(0,0),1.1); ins=D>0
# intérieur du U à mi-hauteur : place de la planète
mid=int((ub[2]+ub[3])/2); row=np.nonzero(a[mid,int(ub[0]):int(ub[1])]>127)[0]; gap=np.argmax(np.diff(row)); gl=ub[0]+row[gap]; gr=ub[0]+row[gap+1]; r=(gr-gl)/2*sc*.93; SEAT=Vector((((gl+gr)/2-cx)*sc,-.02,-(mid-cz)*sc+.02)); print('siege',SEAT,r)
h_,w_=ins.shape; idx=-np.ones((h_+1,w_+1),int); cell=ins; vm=np.zeros((h_+1,w_+1),bool); vm[:-1,:-1]|=cell; vm[1:,:-1]|=cell; vm[:-1,1:]|=cell; vm[1:,1:]|=cell; yy,xx=np.nonzero(vm); idx[yy,xx]=np.arange(len(yy)); Hv=np.pad(H,((0,1),(0,1)),'edge')[yy,xx]
V=np.stack([(xx-cx)*sc,-np.minimum(Hv*sc,.052)*.80-.035,-(yy-cz)*sc],1); cy_,cx_=np.nonzero(cell); F=np.stack([idx[cy_,cx_],idx[cy_+1,cx_],idx[cy_+1,cx_+1],idx[cy_,cx_+1]],1)
me=bpy.data.meshes.new('mot'); me.vertices.add(len(V)); me.vertices.foreach_set('co',V.astype(np.float32).ravel()); me.loops.add(len(F)*4); me.loops.foreach_set('vertex_index',F.astype(np.int32).ravel()); me.polygons.add(len(F)); me.polygons.foreach_set('loop_start',np.arange(0,len(F)*4,4,dtype=np.int32)); me.polygons.foreach_set('use_smooth',np.ones(len(F),bool)); me.update(calc_edges=True); MOT=ob('mot',me)
# flancs : même tracé, extrudé vers l'arrière
back=bpy.data.meshes.new('dos'); cs,_=cv2.findContours((a>127).astype(np.uint8),cv2.RETR_CCOMP,cv2.CHAIN_APPROX_TC89_KCOS); vs=[];fs=[]
for c in cs:
    c=c[:,0].astype(float); n=len(c); j=len(vs); vs+=[((p[0]+.5-cx)*sc,-.035,-(p[1]+.5-cz)*sc) for p in c]+[((p[0]+.5-cx)*sc,.10,-(p[1]+.5-cz)*sc) for p in c]; fs+=[(j+i,j+(i+1)%n,j+n+(i+1)%n,j+n+i) for i in range(n)]
back.from_pydata(vs,[],fs); DOS=ob('dos',back)
g=M('or',Metallic=1.0,Roughness=.20); P=g.pos(); sx=g.n('SeparateXYZ',P).outputs[0]
gold=g.n('ValToRGB',g.rng(sx,-2.5,2.5,0,1,False)); E=gold.color_ramp.elements; E[0].color=(1,.76,.38,1); E[1].color=(1,.56,.34,1); E.new(.5).color=(1,.67,.31,1)
fr=g.n('MapRange',g.m1('ADD',sx,g.m1('MULTIPLY',g.noise(P,4,4).outputs[0],.35)),0,.3,0,1); front=[fr.inputs[1],fr.inputs[2]]; on=fr.outputs[0]
g.set('Base Color',g.mix(on,(.030,.034,.050,1),gold)); g.set('Roughness',g.m1('ADD',.17,g.m1('MULTIPLY',g.noise(P,14,6).outputs[0],.10))); g.set('Emission Color',(1,.50,.16,1)); ge=g.m1('MULTIPLY',g.m1('MULTIPLY',on,g.m1('SUBTRACT',1,on)),30); g.set('Emission Strength',ge)
g.set('Normal',g.bump(g.noise(P,55,3).outputs[0],.0010,.35)); MOT.data.materials.append(g.m); DOS.data.materials.append(g.m)
# ---------- planète
def tex(m,p,data=False):
    x=m.n('TexImage'); x.image=bpy.data.images.load(os.path.abspath(p)); x.interpolation='Cubic'
    if data: x.image.colorspace_settings.name='Non-Color'
    m.p2(x.inputs['Vector'],m.n('TexCoord').outputs['UV']); return x
def ball(n,R,m):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=R,segments=512,ring_count=256); o=bpy.context.object; o.name=n; bpy.ops.object.shade_smooth(); o.data.materials.append(m); return o
SN=[]
def sdot(m):
    x=m.n('VectorMath',op='DOT_PRODUCT'); m.p2(x.inputs[0],m.n('NewGeometry').outputs['Normal']); SN.append(x.inputs[1]); return x.outputs['Value']
e=M('terre'); hs=e.n('HueSaturation'); hs.inputs['Saturation'].default_value=1.15; hs.inputs['Value'].default_value=1.3; e.p2(hs.inputs['Color'],tex(e,'day.jpg')); e.set('Base Color',hs); wt=tex(e,'water.png',True); e.set('Roughness',e.m1('SUBTRACT',.85,e.m1('MULTIPLY',wt,.50))); e.set('Specular IOR Level',e.m1('MULTIPLY',wt,.55)); e.set('Normal',e.bump(tex(e,'topo.png',True),.005,.8))
lum=e.n('RGBToBW',tex(e,'night.jpg')); ob_=e.n('TexCoord').outputs['Object']; gr1=e.rng(e.noise(ob_,620,2,.5).outputs[0],.40,.66,.25,2.4); gr2=e.rng(e.noise(ob_,170,3,.6).outputs[0],.35,.65,.5,1.5); city=e.m1('MULTIPLY',e.m1('MULTIPLY',e.m1('POWER',e.rng(lum,.027,.22,0,1,False),.80),gr1),gr2); city=e.m1('MULTIPLY',city,e.rng(sdot(e),.06,-.10)); cit=e.m1('MULTIPLY',city,5.); cstr=cit.node.inputs[1]; e.set('Emission Color',(1,.56,.22,1)); e.set('Emission Strength',cit); T=ball('terre',r,e.m)
c=M('nuages',Roughness=1.0); c.set('Base Color',(.95,.97,1,1)); c.set('Alpha',c.m1('MULTIPLY',tex(c,'clouds.png').outputs['Alpha'],.92)); N=ball('nuages',r*1.0055,c.m)
a_=M('air'); a_.N.remove(a_.b); lw=a_.n('LayerWeight'); lw.inputs[0].default_value=.5; fc=lw.outputs['Facing']; sd=sdot(a_); lit=a_.rng(sd,-.32,.45); warm=a_.rng(sd,-.26,.10)
prof=a_.m1('MULTIPLY',a_.m1('POWER',fc,5.0),a_.rng(fc,1.0,.90)); k=a_.m1('MULTIPLY',a_.m1('MULTIPLY',prof,a_.m1('ADD',lit,.030)),5.); air=k.node.inputs[1]; em=a_.n('Emission'); a_.L.new(a_.mix(warm,(1,.30,.10,1),(.13,.42,1,1)),em.inputs[0]); a_.L.new(k,em.inputs[1]); ad=a_.n('AddShader'); a_.L.new(em.outputs[0],ad.inputs[0]); a_.L.new(a_.n('BsdfTransparent').outputs[0],ad.inputs[1]); a_.L.new(ad.outputs[0],a_.o.inputs[0]); A=ball('air',r*1.024,a_.m); A.visible_shadow=False
for o_ in(T,N,A): o_.location=SEAT
# ---------- ciel : sphère d'étoiles + nébuleuse bleu nuit
v=M('ciel'); d=v.n('VectorMath',v.pos(),op='NORMALIZE').outputs[0]; vo=v.n('TexVoronoi'); v.p2(vo.inputs['Vector'],d); vo.inputs['Scale'].default_value=95; s1=v.rng(vo.outputs['Distance'],.055,.0); br=v.m1('POWER',v.n('SeparateXYZ',vo.outputs['Color']).outputs[0],9.); st=v.m1('MULTIPLY',v.m1('MULTIPLY',s1,br),26.)
n1=v.rng(v.noise(d,2.1,10,.62,.6).outputs[0],.46,.80); n2=v.noise(d,1.2,4,.5,.4).outputs[0]; neb=v.mix(v.rng(n2,.40,.62),(.02,.10,.34,1),(.20,.05,.26,1)); e1=v.n('Emission'); v.L.new(neb,e1.inputs[0]); v.L.new(v.m1('MULTIPLY',n1,.13),e1.inputs[1]); e2=v.n('Emission'); e2.inputs[0].default_value=(.85,.92,1,1); v.L.new(st,e2.inputs[1]); ad=v.n('AddShader'); v.L.new(e1.outputs[0],ad.inputs[0]); v.L.new(e2.outputs[0],ad.inputs[1]); v.L.new(ad.outputs[0],v.o.inputs[0]); K=ball('ciel',60,v.m)
K.visible_diffuse=False; K.visible_shadow=False
sm,ss=emis('soleil',(1,.80,.52)); SO=ball('soleil',.75,sm); SO.visible_shadow=False; SO.visible_diffuse=False; SO.visible_glossy=False
sl=bpy.data.lights.new('s','SUN'); sl.angle=math.radians(.9); sl.color=(1,.90,.76); so=ob('s',sl)
B0=Box(21,3.4,(1,.86,.66)); B1=Box(17,2.8,(.36,.55,1)); B2=Box(3,6,(1,.62,.40)); B3=Box(19,5.5,(1,.84,.62)); sw=Box(1.0,6,(1,.95,.86))
# ---------- poussière d'or
pm,pe=emis('poussiere',(1,.62,.26)); rs=np.random.default_rng(6); n=520; a0=rs.uniform(0,2*np.pi,n); sp=np.abs(rs.normal(0,1,n))*1.5+.25; q0=np.stack([np.full(n,SEAT.x),np.full(n,-.12),np.full(n,SEAT.z)],1); dv=np.stack([np.cos(a0)*sp*1.7+.55,-rs.uniform(0,1.3,n),np.sin(a0)*sp*.75],1); sz=rs.uniform(.0018,.0060,n); tw=rs.uniform(0,6.3,n)
pme=bpy.data.meshes.new('p'); pme.from_pydata([(0,0,0)]*(n*4),[],[(4*i,4*i+1,4*i+2,4*i+3) for i in range(n)]); PO=ob('p',pme); PO.data.materials.append(pm); PO.visible_shadow=False
# ---------- caméra : orbite basse, puis aspirée en arrière
def lookq(fw,up): fw=fw.normalized(); rt=fw.cross(up).normalized(); u_=rt.cross(fw); return Matrix((rt,u_,-fw)).transposed().to_quaternion()
AZ=math.radians(24.5)
def camera(t):
    k=.35*ease(t,HIT+.06,2.14)+.65*out(t,HIT+.06,2.35,3.0) if t>HIT+.06 else 0
    d0=1.095+.020*t; D=8.5-.36*out(t,2.0,3.8,1.6); dist=d0*r*((D/(d0*r))**k)
    s=.10-.34*ease(t,-.6,HIT+.2)*(1-k) # défilement le long de l'orbite
    p0=Vector((math.sin(s)*.9,-math.cos(s),.10)).normalized(); p1=Vector((-SEAT.x/8.7*.92+.06*(1-out(t,2,3.8,1.6)),-1,.045)).normalized(); dr_=p0.slerp(p1,k); pos=SEAT*1.0+dr_*dist
    tan=Vector((math.cos(s),math.sin(s),.10)); tan=(tan-dr_*tan.dot(dr_)).normalized(); dl=max(dist,r*1.001); dp=math.acos(r/dl); H_=SEAT+(dr_*math.cos(dp)+tan*math.sin(dp))*r*(1-.012*(1-k))
    aim_=H_.lerp(SEAT,ease(k,.0,.42)).lerp(Vector((0,0,-.03)),ease(k,.50,1.0)); up_=p0.lerp(Vector((0,0,1)),ease(k,.0,.55)); return pos,lookq(aim_-pos,up_)
cam.rotation_mode='QUATERNION'; cam.data.clip_start=.002; prev=None
for i in range(-1,112):
    p,q=camera(i/FPS)
    if prev and prev.dot(q)<0: q=-q
    prev=q.copy(); cam.location=p; cam.rotation_quaternion=q; cam.keyframe_insert('location',frame=i+1); cam.keyframe_insert('rotation_quaternion',frame=i+1)
S.render.use_motion_blur=True; S.render.motion_blur_shutter=.45
def U(t):
    h=hit(t,3.0); u=max(0,t-HIT); bl=math.exp(-(t-BELL)*4) if t>=BELL else 0; al=out(t,BELL-.03,BELL+.5)
    # le soleil passe l'horizon au choc puis balaie la planète
    p,_=camera(min(t,HIT)); cc=(p-SEAT); dip=math.acos(min(1,r/cc.length)); up0=cc.normalized(); s_=.10-.34*ease(min(t,HIT),-.6,HIT+.2); tn=Vector((math.cos(s_),math.sin(s_),.10)); tn=(tn-up0*tn.dot(up0)).normalized()
    el=-dip+math.radians(-7.5+8.6*ease(t,.25,HIT+.04)); S0=tn*math.cos(el)+up0*math.sin(el); S1=Vector((.66,-.55,.51)).normalized(); w=ease(t,HIT+.14,2.12); sun=S0.normalized().slerp(S1,w)
    for i in SN: i.default_value=sun
    so.rotation_euler=sun.to_track_quat('Z','Y').to_euler(); sl.energy=4.6+2*h; SO.location=p*0+cam_pos(t)+sun*50; ss.default_value=(30+260*h+30*ease(t,HIT-.1,HIT)) if w<.98 else 0
    k_=ease(t,HIT,2.0); air.default_value=1.5+5.0*k_+4*h; A.scale=(.989+.011*k_,)*3; MOT.hide_render=DOS.hide_render=t<HIT+.20; cstr.default_value=13*(1-ease(t,HIT,2.2))+3
    ry=4.22+t*.085; tl=math.radians(41-13*ease(t,HIT,2.6))
    for o_,x in((T,0),(N,.05*t),(A,0)): o_.rotation_euler=(tl,0,ry+x)
    x0=SEAT.x-.9+ (6.6*out(t,BELL-.02,BELL+.62,1.8) if t>BELL-.02 else -1.5); front[0].default_value=x0+.10; front[1].default_value=x0-.35
    pre=ease(t,HIT+.15,BELL); B0.at((-1.2,-5.5,5.6),(-.6,0,.1),.16*pre+2.9*al+3.2*bl); B1.at((0,-5.5,-4.6),(0,0,0),.16*pre+.85*al); B2.at((7,-3,1),(0,0,0),.3*pre+1.5*al)
    B3.at((1.2,-10,2.0),(0,0,0),1.25*al+1.5*bl)
    m=ease(t,BELL+.28,BELL+1.15); sw.at((-7+14*m,-3.4,2.2),(-2.5+5*m,0,0),11*math.sin(math.pi*m))
    v_=max(0,t-BELL); X=q0+dv*((1-math.exp(-v_*1.5))/1.5*1.25)[...] if False else q0+dv*((1-math.exp(-v_*1.5))*.85); X[:,2]+=.04*np.sin(tw+t*1.3)*min(1,v_*2); pe.default_value=(9*(1-ease(t,BELL+.9,BELL+2.0))*.8+1.6) if v_>0 else 0; z=sz*(1 if v_>0 else 0)*(.6+.4*np.sin(tw+t*7)); Q=np.stack([X+np.stack([a*z,0*z,b*z],1) for a,b in((-1,0),(0,-1),(1,0),(0,1))],1).reshape(-1,3); pme.vertices.foreach_set('co',Q.astype(np.float32).ravel()); pme.update()
def cam_pos(t): return camera(t)[0]
for fr_ in FR:
    S.frame_set(fr_+1); U(fr_/FPS); bpy.context.view_layer.update(); S.render.filepath=f'{OUT}/{SC}_{fr_:04d}.exr'; bpy.ops.render.render(write_still=True)
