import bpy, math, random, sys, os
from mathutils import Vector
from fontTools.ttLib import TTFont
FONT='/home/claude/onde-repo/assets/fonts/Inter-Black.ttf'
if not os.path.exists(FONT): FONT='assets/fonts/Inter-Black.ttf'
HIT=1.30
DEBOUT='debout' in sys.argv  # téléphone tenu droit
def lerp(a,b,k): return a+(b-a)*k
def cl(x): return max(0.,min(1.,x))
def seg(t,a,b,f=lambda x:1-(1-x)**3): return f(cl((t-a)/(b-a)))
def io(x): return 4*x**3 if x<.5 else 1-(-2*x+2)**3/2
def ios(x): return -(math.cos(math.pi*x)-1)/2
def quint(x): return 1-(1-x)**5
bpy.ops.wm.read_factory_settings(use_empty=True)
S=bpy.context.scene
def srgb(h):
    v=[int(h[i:i+2],16)/255 for i in (0,2,4)]
    return tuple(c/12.92 if c<=.04045 else ((c+.055)/1.055)**2.4 for c in v)+(1,)
BLUE,VIO,PINK=srgb('6DB6FF'),srgb('9B72FF'),srgb('E873DC')
def link(o): S.collection.objects.link(o); return o
def mat(name):
    m=bpy.data.materials.new(name); m.use_nodes=True; n=m.node_tree.nodes; n.clear(); return m,n,m.node_tree.links
# ---------- logo
R=.118; U_H=1.0; HALF=.30; ARC=HALF
f=TTFont(FONT); upm=f['head'].unitsPerEm; cmap=f.getBestCmap(); hm=f['hmtx']; cap=f['OS/2'].sCapHeight/upm; size=1/cap
_t=bpy.data.curves.new('m','FONT'); _t.font=bpy.data.fonts.load(FONT); _t.body='I'; _o=bpy.data.objects.new('m',_t); S.collection.objects.link(_o); bpy.context.view_layer.update()
BS=1/_o.dimensions.y; bpy.data.objects.remove(_o)
adv=lambda c: hm[cmap[ord(c)]][0]/upm*size
WU=2*HALF+2*R; GAP=.085
KERN={'T':-.035,'O':-.0,'P':-.0,'I':0,'A':0}
W=WU+GAP+sum(adv(c)+KERN[c] for c in 'TOPIA')
X0=-W/2
# U : un vrai tube (courbe à profil rond)
def upath(n=160):
    top=U_H-R; bot=R+ARC; L1=top-bot; La=math.pi*ARC; T=2*L1+La; pts=[]
    for i in range(n+1):
        s=T*i/n
        if s<L1: p=(-HALF,top-s)
        elif s<L1+La:
            a=math.pi+(s-L1)/ARC; p=(ARC*math.cos(a),bot+ARC*math.sin(a))
        else: p=(HALF,bot+s-L1-La)
        pts.append(p)
    return pts
UP=upath(); UX=X0+WU/2
def grad_mat(name,emit=.35,rough=.24):
    m,n,l=mat(name)
    geo=n.new('ShaderNodeNewGeometry'); sep=n.new('ShaderNodeSeparateXYZ'); l.new(geo.outputs['Position'],sep.inputs[0])
    mr=n.new('ShaderNodeMapRange'); mr.inputs[1].default_value=X0; mr.inputs[2].default_value=-X0; l.new(sep.outputs[0],mr.inputs[0])
    cr=n.new('ShaderNodeValToRGB'); e=cr.color_ramp.elements; e[0].color=BLUE; e[1].color=PINK; x=e.new(.52); x.color=VIO; l.new(mr.outputs[0],cr.inputs[0])
    p=n.new('ShaderNodeBsdfPrincipled'); l.new(cr.outputs[0],p.inputs['Base Color']); p.inputs['Metallic'].default_value=1; p.inputs['Roughness'].default_value=rough
    p.inputs['Coat Weight'].default_value=.0; p.inputs['Anisotropic'].default_value=0
    l.new(cr.outputs[0],p.inputs['Emission Color']); p.inputs['Emission Strength'].default_value=emit
    o=n.new('ShaderNodeOutputMaterial'); l.new(p.outputs[0],o.inputs[0]); return m,p
mU,pU=grad_mat('U'); mL,pL=grad_mat('L',rough=.30)
cu=bpy.data.curves.new('U','CURVE'); cu.dimensions='3D'; cu.bevel_depth=R; cu.bevel_resolution=12; cu.use_fill_caps=False
sp=cu.splines.new('POLY'); sp.points.add(len(UP)-1)
for q,(x,z) in zip(sp.points,UP): q.co=(UX+x,0,z,1)
cu.bevel_factor_mapping_end='SPLINE'; cu.materials.append(mU); oU=link(bpy.data.objects.new('U',cu))
def ball(name,r,m,seg_=48):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r,segments=seg_,ring_count=seg_//2); o=bpy.context.object; o.name=name; bpy.ops.object.shade_smooth(); o.data.materials.append(m); return o
capA=ball('capA',R,mU); capA.location=(UX+UP[0][0],0,UP[0][1]); capB=ball('capB',R,mU)
nU=len(UP); L_,R_=[],[]
for i,(px,pz) in enumerate(UP):
    a=UP[max(0,i-1)]; b=UP[min(nU-1,i+1)]; tx,tz=b[0]-a[0],b[1]-a[1]; q=math.hypot(tx,tz); nx,nz_=-tz/q,tx/q
    L_.append((px+nx*R,pz+nz_*R)); R_.append((px-nx*R,pz-nz_*R))
def arc(c,a0,a1,k=24): return [(c[0]+R*math.cos(a0+(a1-a0)*i/k),c[1]+R*math.sin(a0+(a1-a0)*i/k)) for i in range(1,k)]
out=L_+arc(UP[-1],math.pi,0)+R_[::-1]+arc(UP[0],math.pi,0)
uf=bpy.data.curves.new('UF','CURVE'); uf.dimensions='2D'; uf.fill_mode='BOTH'; uf.extrude=.10; uf.bevel_depth=.014; uf.bevel_resolution=2; uf.offset=-.010
sp=uf.splines.new('POLY'); sp.points.add(len(out)-1); sp.use_cyclic_u=True
for q,(a,b) in zip(sp.points,out): q.co=(a,b,0,1)
uf.materials.append(mL); oF=link(bpy.data.objects.new('UF',uf)); oF.location=(UX,0,0); oF.rotation_euler=(math.pi/2,0,0)
# lettres
letters=[]; x=X0+WU+GAP
for c in 'TOPIA':
    t=bpy.data.curves.new(c,'FONT'); t.font=bpy.data.fonts.load(FONT,check_existing=True); t.body=c; t.size=BS
    t.extrude=.10; t.bevel_depth=.014; t.bevel_resolution=2; t.resolution_u=32; t.offset=-.010; t.materials.append(mL)
    o=link(bpy.data.objects.new('L'+c,t)); w=adv(c)
    e=link(bpy.data.objects.new('E'+c,None)); e.location=(x+w/2,0,0); o.parent=e; o.location=(-w/2,0,0); o.rotation_euler=(math.pi/2,0,0)
    letters.append((e,o)); x+=w+KERN[c]
# ---------- planète : roche sombre, relief visible en lumière rasante
PR=5.0 if DEBOUT else 4.3; PC=Vector((0,6.4,.5))
m,n,l=mat('planet'); tc=n.new('ShaderNodeTexCoord')
def noise(sc,det,ro=.55,dist=0):
    q=n.new('ShaderNodeTexNoise'); q.inputs['Scale'].default_value=sc; q.inputs['Detail'].default_value=det; q.inputs['Roughness'].default_value=ro; q.inputs['Distortion'].default_value=dist; l.new(tc.outputs['Object'],q.inputs['Vector']); return q
n1=noise(.55,13,.58,.8); n2=noise(2.4,10,.6,.3)
mx=n.new('ShaderNodeMath'); mx.operation='MULTIPLY_ADD'; l.new(n2.outputs[0],mx.inputs[0]); mx.inputs[1].default_value=.25; l.new(n1.outputs[0],mx.inputs[2])
bp=n.new('ShaderNodeBump'); bp.inputs['Strength'].default_value=.35; bp.inputs['Distance'].default_value=.10; l.new(mx.outputs[0],bp.inputs['Height'])
cr=n.new('ShaderNodeValToRGB'); cr.color_ramp.elements[0].position=.35; cr.color_ramp.elements[0].color=srgb('0B0A16'); cr.color_ramp.elements[1].position=.7; cr.color_ramp.elements[1].color=srgb('3A3357'); l.new(n1.outputs[0],cr.inputs[0])
p=n.new('ShaderNodeBsdfPrincipled'); l.new(cr.outputs[0],p.inputs['Base Color']); l.new(bp.outputs[0],p.inputs['Normal']); p.inputs['Roughness'].default_value=.62
o=n.new('ShaderNodeOutputMaterial'); l.new(p.outputs[0],o.inputs[0])
planet=ball('planet',PR,m,256); planet.location=PC
# atmosphère : fine coque lumineuse sur le bord
m,n,l=mat('atmo'); lw=n.new('ShaderNodeLayerWeight'); lw.inputs[0].default_value=.12
pw=n.new('ShaderNodeMath'); pw.operation='POWER'; pw.inputs[1].default_value=2.2; l.new(lw.outputs['Facing'],pw.inputs[0])
em=n.new('ShaderNodeEmission'); em.inputs[0].default_value=srgb('A889FF'); tr=n.new('ShaderNodeBsdfTransparent'); mixs=n.new('ShaderNodeMixShader'); o=n.new('ShaderNodeOutputMaterial')
l.new(pw.outputs[0],mixs.inputs[0]); l.new(tr.outputs[0],mixs.inputs[1]); l.new(em.outputs[0],mixs.inputs[2]); l.new(mixs.outputs[0],o.inputs[0]); atmoE=em
atmo=ball('atmo',PR*1.012,m,192); atmo.location=PC
for a in ('visible_diffuse','visible_glossy','visible_shadow'): setattr(atmo,a,False)
# ---------- couronne solaire (plan face caméra, derrière la planète)
m,n,l=mat('corona'); 
tc=n.new('ShaderNodeTexCoord'); ln=n.new('ShaderNodeVectorMath'); ln.operation='LENGTH'; l.new(tc.outputs['Object'],ln.inputs[0])
nz=n.new('ShaderNodeVectorMath'); nz.operation='NORMALIZE'; l.new(tc.outputs['Object'],nz.inputs[0])
def M(op,a,b=None,c=None,clamp=False):
    q=n.new('ShaderNodeMath'); q.operation=op; q.use_clamp=clamp
    for i,v in enumerate((a,b,c)):
        if v is None: continue
        if isinstance(v,(int,float)): q.inputs[i].default_value=v
        else: l.new(v,q.inputs[i])
    return q.outputs[0]
r0=n.new('ShaderNodeValue'); power=n.new('ShaderNodeValue'); spin=n.new('ShaderNodeValue')
def ang(sc,det,ro):
    q=n.new('ShaderNodeTexNoise'); q.noise_dimensions='4D'; q.inputs['Scale'].default_value=sc; q.inputs['Detail'].default_value=det; q.inputs['Roughness'].default_value=ro
    # la direction, un peu tordue par la distance : filaments courbes, pas des rayons de règle
    cmb=n.new('ShaderNodeVectorMath'); cmb.operation='ADD'; l.new(nz.outputs[0],cmb.inputs[0])
    w=n.new('ShaderNodeTexNoise'); w.inputs['Scale'].default_value=.16; w.inputs['Detail'].default_value=2; l.new(tc.outputs['Object'],w.inputs['Vector'])
    s=n.new('ShaderNodeVectorMath'); s.operation='SCALE'; s.inputs['Scale'].default_value=.55; l.new(w.outputs['Color'],s.inputs[0]); l.new(s.outputs[0],cmb.inputs[1])
    l.new(cmb.outputs[0],q.inputs['Vector']); l.new(spin.outputs[0],q.inputs['W']); return q.outputs[0]
d=M('MAXIMUM',M('SUBTRACT',ln.outputs['Value'],r0.outputs[0]),0)
big=ang(1.5,2,.5); fine=ang(7,6,.62)
fall=M('MULTIPLY_ADD',M('POWER',big,3.4),9.0,.22)           # longs jets larges, inégaux
halo=M('EXPONENT',M('MULTIPLY',M('DIVIDE',d,fall),-1))
fil=M('MULTIPLY_ADD',M('POWER',fine,4.0),9.0,.10)
inner=M('EXPONENT',M('MULTIPLY',d,-9))
a1=M('MULTIPLY',M('MULTIPLY',halo,fil),.62); 
cr=n.new('ShaderNodeValToRGB'); e=cr.color_ramp.elements; e[0].color=srgb('FFF3FF'); e[1].color=srgb('1B2A78'); e[1].position=1
for pos,c in ((.05,'D9B8FF'),(.22,'8A55F0'),(.55,'4332B8')): x=e.new(pos); x.color=srgb(c)
l.new(M('DIVIDE',d,7.0,clamp=True),cr.inputs[0])
dia=n.new('ShaderNodeValue'); dpos=n.new('ShaderNodeCombineXYZ'); dv=n.new('ShaderNodeVectorMath'); dv.operation='DISTANCE'; l.new(tc.outputs['Object'],dv.inputs[0]); l.new(dpos.outputs[0],dv.inputs[1])
dd=dv.outputs['Value']
perle=M('ADD',M('MULTIPLY',M('EXPONENT',M('MULTIPLY',M('POWER',dd,2),-5.0)),60),M('MULTIPLY',M('EXPONENT',M('MULTIPLY',dd,-1.5)),3.2))
tot=M('ADD',M('MULTIPLY',M('ADD',a1,M('MULTIPLY',inner,2.6)),power.outputs[0]),M('MULTIPLY',perle,dia.outputs[0]))
em=n.new('ShaderNodeEmission'); l.new(cr.outputs[0],em.inputs[0]); l.new(tot,em.inputs[1]); o=n.new('ShaderNodeOutputMaterial'); l.new(em.outputs[0],o.inputs[0])
bpy.ops.mesh.primitive_plane_add(size=60); corona=bpy.context.object; corona.data.materials.append(m)
for a in ('visible_diffuse','visible_shadow'): setattr(corona,a,False)
# ---------- étoiles et poussière
def emis(c,s):
    m,n,l=mat('e'); em=n.new('ShaderNodeEmission'); em.inputs[0].default_value=c; em.inputs[1].default_value=s; o=n.new('ShaderNodeOutputMaterial'); l.new(em.outputs[0],o.inputs[0]); return m,em
rnd=random.Random(4); stars=[]
sm=[emis(srgb(c),s) for c,s in (('FFFFFF',5),('C9D6FF',3),('E6C9FF',3))]
base=[]
for mm,_ in sm:
    bpy.ops.mesh.primitive_ico_sphere_add(radius=1,subdivisions=2); b=bpy.context.object; b.data.materials.append(mm); b.location=(0,-500,0); b.scale=(.001,)*3; base.append(b.data)
for i in range(420):
    o=link(bpy.data.objects.new('s',base[i%3])); o.location=(rnd.uniform(-26,26),rnd.uniform(13,17),rnd.uniform(-15,15)); o.scale=(.010+.026*rnd.random()**5,)*3
    o.visible_shadow=o.visible_diffuse=o.visible_glossy=False
dm,dE=emis(srgb('D9C6FF'),9); dust=[]
bpy.ops.mesh.primitive_ico_sphere_add(radius=1,subdivisions=2); bd=bpy.context.object; bd.data.materials.append(dm); bd.location=(0,-500,0); bd.scale=(.001,)*3
for i in range(90):
    o=link(bpy.data.objects.new('d',bd.data)); v=Vector((rnd.gauss(0,1),rnd.gauss(0,1)*.8,rnd.gauss(0,1))).normalized(); dust.append((o,v,rnd.random(),rnd.random(),(.0016+.0030*rnd.random()**2)))
    o.visible_shadow=o.visible_diffuse=o.visible_glossy=False
# tête de lumière
hm_,hE=emis(srgb('FFF6FF'),90); head=ball('head',.022,hm_,24); head.visible_shadow=False
def light(kind,name,**k):
    d=bpy.data.lights.new(name,kind)
    for a,v in k.items(): setattr(d,a,v)
    return link(bpy.data.objects.new(name,d)),d
hl,hld=light('POINT','hl',shadow_soft_size=.05,color=srgb('E2CBFF')[:3])
# ---------- éclairage : soleil derrière (bord de planète), grandes softbox pour les reflets
def aim(o,p): o.rotation_euler=(Vector(p)-o.location).to_track_quat('-Z','Y').to_euler()
rim,rimd=light('SUN','rim',angle=.25,color=srgb('E6D2FF')[:3]); rim.location=(7,20,9); aim(rim,PC)
rim2,rim2d=light('SUN','rim2',angle=.25,color=srgb('7F8CFF')[:3]); rim2.location=(-12,14,-3); aim(rim2,PC)
key,keyd=light('AREA','key',shape='RECTANGLE',size=5,size_y=1.2,color=srgb('F2EAFF')[:3]); key.location=(-2.5,-3.5,5); aim(key,(0,0,.5))
sweep,swd=light('AREA','sweep',shape='RECTANGLE',size=.7,size_y=5,color=(1,1,1))
fill,fd=light('AREA','fill',size=5,color=srgb('8FA8FF')[:3]); fill.location=(5,-5,-2.5); aim(fill,(0,0,.5))
back,bkd=light('AREA','back',shape='RECTANGLE',size=7,size_y=1.5,color=srgb('B58CFF')[:3]); back.location=(0,1.7,3.2); aim(back,(0,0,.4))
w=bpy.data.worlds.new('w'); S.world=w; w.use_nodes=True; w.node_tree.nodes['Background'].inputs[0].default_value=(.0009,.0008,.0022,1)
# les lampes du logo n'éclairent que le logo
lc=bpy.data.collections.new('logo')
for o_ in [oF,oU,capA,capB]+[o for _,o in letters]: lc.objects.link(o_)
for o_ in (key,sweep,fill,back): o_.light_linking.receiver_collection=lc
# ---------- caméra
cam=bpy.data.cameras.new('c'); co=link(bpy.data.objects.new('c',cam)); S.camera=co; cam.lens=50; cam.sensor_fit='HORIZONTAL'; cam.dof.use_dof=True
def camera(t):
    x=t-HIT
    pull=seg(t,HIT-.04,2.55,quint) if t>HIT-.04 else 0
    drift=ios(cl(t/3.6))
    az=lerp(lerp(-46,-15,seg(t,0,HIT,ios)),lerp(-10,1.5,drift),pull); el=lerp(lerp(-9,-2,seg(t,0,HIT,ios)),lerp(5,1.5,drift),pull)
    dist=lerp(lerp(2.9,3.9,seg(t,0,HIT,ios)),(lerp(9.3,8.7,drift) if DEBOUT else lerp(12.1,11.4,drift)),pull)
    tg=Vector((UX,0,.5)).lerp(Vector((0,0,.5)),pull)
    if x>0: k=.028*math.exp(-x/.13); az+=k*70*math.sin(x*47); el+=k*55*math.sin(x*39+1)
    a,e=math.radians(az),math.radians(el)
    pos=tg+Vector((math.sin(a)*math.cos(e),-math.cos(a)*math.cos(e),math.sin(e)))*dist
    return pos,tg,dist
def pose(t):
    x=t-HIT; pos,tg,dist=camera(t)
    co.location=pos; co.rotation_euler=(tg-pos).to_track_quat('-Z','Y').to_euler()
    cam.dof.focus_distance=(pos-Vector((UX,0,.5)).lerp(Vector((0,0,.5)),cl(x*2))).length; cam.dof.aperture_fstop=lerp(1.1,5.6,seg(t,HIT,2.2))
    # tracé du U
    dr=seg(t,.12,HIT,lambda q:q**1.35); k=dr*(len(UP)-1); i=min(int(k),len(UP)-2); fr=k-i
    hx=lerp(UP[i][0],UP[i+1][0],fr); hz=lerp(UP[i][1],UP[i+1][1],fr)
    cu.bevel_factor_end=max(.0005,dr); thin=.16; cu.bevel_depth=R*thin
    vis=.10<t<HIT+.02; oF.hide_render=t<HIT-.01; oF.scale=(1,1,lerp(.15,1,seg(t,HIT,HIT+.4)))
    for o in (oU,capA,capB): o.hide_render=not vis
    capA.scale=capB.scale=(thin,)*3; capB.location=(UX+hx,0,hz)
    head.location=(UX+hx,-.02,hz); hl.location=(UX+hx,-.22,hz)
    hon=seg(t,.02,.2)*(1-seg(t,HIT,HIT+.18)); head.scale=(max(.001,hon*(.9+.35*seg(t,.7,HIT))),)*3; hld.energy=26*hon*(1+1.5*seg(t,.8,HIT)); head.hide_render=hon<=0
    flash=math.exp(-x/.11) if x>=0 else 0
    pU.inputs['Emission Strength'].default_value=5.0*seg(t,.1,.4)
    # éclipse
    on=seg(t,HIT-.02,HIT+.5) if x>-.02 else 0
    power.outputs[0].default_value=on*(1+1.6*math.exp(-max(x,0)/.28)); spin.outputs[0].default_value=t*.05
    d=PC-pos; dl=d.length; ax=d/dl; corona.location=pos+ax*(dl+3.6); corona.rotation_euler=ax.to_track_quat('Z','Y').to_euler()
    r0.outputs[0].default_value=(dl+3.6)*math.tan(math.asin(PR/dl))
    q0=r0.outputs[0].default_value+.10; dpos.inputs[0].default_value=-q0*math.cos(math.radians(38)); dpos.inputs[1].default_value=q0*math.sin(math.radians(38))
    dia.outputs[0].default_value=seg(t,1.80,1.95)*(.42+.58*math.exp(-max(0,t-1.95)/.5)) if t>1.8 else 0
    atmoE.inputs[1].default_value=on*(1.1+3*flash); rimd.energy=on*(3+5*flash); rim2d.energy=on*.8
    # lettres
    pL.inputs['Emission Strength'].default_value=.24+4.5*flash
    for j,(e,o) in enumerate(letters):
        a=HIT+.20+j*.085; q=seg(t,a,a+.75,quint); e.rotation_euler=(0,0,math.radians(-105*(1-q))); e.location.y=3.2*(1-q); s=lerp(.72,1,q); e.scale=(s,)*3; e.location.z=.5*(1-s)
        o.hide_render=t<a
    keyd.energy=620*on; fd.energy=420*on; bkd.energy=200*on
    sx=lerp(-5.5,5.5,seg(t,2.05,3.15,ios)); sweep.location=(sx,-3.2,1.2); aim(sweep,(sx*.75,0,.5)); swd.energy=260*math.sin(math.pi*cl((t-2.05)/1.1))
    # poussière : aspirée vers le U, puis soufflée
    c=Vector((UX,0,.5))
    for o,v,a,b,s in dust:
        if x<0:
            r=(1.2+4.5*a)*(1-seg(t,.15+.5*b,HIT+.02,lambda q:q**2.4))+.05; o.location=c+v*r; o.scale=(s*seg(t,.1,.5),)*3
        else:
            r=.1+(1.5+7*a)*(1-math.exp(-x/.42))+x*.10; o.location=c+v*r; o.scale=(max(.0001,s*(1.1-seg(t,HIT+.3,HIT+2.2,ios))),)*3
# ---------- rendu
S.render.engine='CYCLES'; C=S.cycles; C.device='CPU'; C.use_denoising=True; C.denoiser='OPENIMAGEDENOISE'; C.max_bounces=5; C.diffuse_bounces=2; C.glossy_bounces=3; C.transparent_max_bounces=6
C.use_adaptive_sampling=True; C.adaptive_threshold=.03
S.view_settings.view_transform='Raw'; S.render.image_settings.file_format='OPEN_EXR'; S.render.image_settings.color_mode='RGB'; S.render.image_settings.color_depth='16'; S.render.image_settings.exr_codec='ZIP'
S.render.use_persistent_data=True
FPS=30
def render(frames,out,w,h,spp,blur=True):
    S.render.resolution_x=w; S.render.resolution_y=h; S.render.resolution_percentage=100; C.samples=spp; S.render.fps=FPS
    S.render.use_motion_blur=blur; S.render.motion_blur_shutter=.5
    os.makedirs(out,exist_ok=True)
    def h_(sc,*a): pose((sc.frame_current+sc.frame_subframe)/FPS)
    bpy.app.handlers.frame_change_pre.append(h_)
    for f in frames:
        p=f'{out}/{f:04d}.exr'
        if os.path.exists(p): continue
        S.frame_set(f); S.render.filepath=p; bpy.ops.render.render(write_still=True)
if __name__=='__main__':
    a=sys.argv; fr=[int(x) for x in a[1].split(',')] if ',' in a[1] or a[1].isdigit() else list(range(*map(int,a[1].split(':'))))
    render(fr,a[2],int(a[3]),int(a[4]),int(a[5]))
