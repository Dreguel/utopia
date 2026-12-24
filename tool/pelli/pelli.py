# Intro « Pellicule » : filmée de tout près, comme en vrai. 1 unité = 1 cm. python3 pelli.py -- <mode> …
import bpy, bmesh, math, random, sys, os
import numpy as np
from mathutils import Vector, Matrix, Euler
H=os.path.dirname(os.path.abspath(__file__)); FPS=24; DEBOUT='debout' in sys.argv
bpy.ops.wm.read_factory_settings(use_empty=True); S=bpy.context.scene
CUTS=[0,4.0,7.0,10.6,13.8]; HIT=17.0; FIN=20.0
def cl(x,a=0,b=1): return max(a,min(b,x))
def lerp(a,b,k): return a+(b-a)*k
def ios(x): x=cl(x); return x*x*(3-2*x)
def seg(t,a,b,f=lambda x:x): return f(cl((t-a)/(b-a)))
COL=[]
def coll(n): c=bpy.data.collections.new(n); S.collection.children.link(c); COL.append(c); return c
A,B,C,D=[coll(n) for n in 'ABCD']
def link(o,c): c.objects.link(o); return o
# ---- nœuds, en raccourci
class N:
    def __init__(s,t): s.t=t; s.l=t.links
    def new(s,k,**a): n=s.t.nodes.new(k); [setattr(n,x,y) for x,y in a.items()]; return n
    def put(s,i,v):
        if isinstance(v,bpy.types.NodeSocket): s.l.new(v,i)
        else: i.default_value=v
    def m(s,op,a,b=0,c=0,clamp=False): n=s.new('ShaderNodeMath',operation=op,use_clamp=clamp); [s.put(n.inputs[i],v) for i,v in enumerate((a,b,c))]; return n.outputs[0]
    def mix(s,f,a,b): n=s.new('ShaderNodeMix',data_type='RGBA'); s.put(n.inputs[0],f); s.put(n.inputs[6],a); s.put(n.inputs[7],b); return n.outputs[2]
    def noise(s,v,sc,det=4,r=.5): n=s.new('ShaderNodeTexNoise'); s.put(n.inputs['Vector'],v); n.inputs['Scale'].default_value=sc; n.inputs['Detail'].default_value=det; n.inputs['Roughness'].default_value=r; return n.outputs[0]
    def ramp(s,f,st):
        n=s.new('ShaderNodeValToRGB'); s.put(n.inputs[0],f); e=n.color_ramp.elements
        e[0].position,e[0].color=st[0][0],(*st[0][1],1); e[1].position,e[1].color=st[-1][0],(*st[-1][1],1)
        for p,c in st[1:-1]: q=e.new(p); q.color=(*c,1)
        return n.outputs[0]
    def scale(s,v,xyz): n=s.new('ShaderNodeMapping'); s.put(n.inputs[0],v); n.inputs['Scale'].default_value=xyz; return n.outputs[0]
    def pos(s): return s.new('ShaderNodeTexCoord').outputs['Object']
    def out(s,sh): s.l.new(sh,s.new('ShaderNodeOutputMaterial').inputs[0])
    def val(s,name,v=0): n=s.new('ShaderNodeValue'); n.label=name; n.outputs[0].default_value=v; VALS.setdefault(name,[]).append(n); return n.outputs[0]
VALS={}
def setv(n,v): [setattr(x.outputs[0],'default_value',v) for x in VALS.get(n,[])]
def mat(n): m=bpy.data.materials.new(n); m.use_nodes=True; m.node_tree.nodes.clear(); return m,N(m.node_tree)
def metal(name,color,rough,scr=.5,brush=None,dark=0):
    """Métal usé : traces de doigts, micro-rayures, usure."""
    m,n=mat(name); g=n.pos(); p=n.new('ShaderNodeBsdfPrincipled'); p.inputs['Metallic'].default_value=1
    smg=n.noise(g,.55,7,.62); fine=n.noise(n.scale(g,brush or (1,1,1)),26 if not brush else 9,6,.7)
    n.put(p.inputs['Base Color'],n.mix(n.m('MULTIPLY',smg,.35+dark),(*color,1),tuple(c*.55 for c in color)+(1,)))
    n.put(p.inputs['Roughness'],n.m('ADD',rough-.08,n.m('ADD',n.m('MULTIPLY',n.m('POWER',smg,2),.32*scr),n.m('MULTIPLY',fine,.16*scr))))
    b=n.new('ShaderNodeBump'); b.inputs['Strength'].default_value=.10*scr; b.inputs['Distance'].default_value=.02; n.put(b.inputs['Height'],fine); n.l.new(b.outputs[0],p.inputs['Normal'])
    if brush: p.inputs['Anisotropic'].default_value=.55
    n.out(p.outputs[0]); return m
acier=metal('acier',(.60,.60,.62),.20); noir=metal('noir',(.055,.055,.062),.30,.9); laiton=metal('laiton',(.83,.56,.25),.22,.8); chrome=metal('chrome',(.78,.79,.82),.08,.45)
def emi(name,color,key,k=1):
    m,n=mat(name); e=n.new('ShaderNodeEmission'); e.inputs[0].default_value=(*color,1); n.put(e.inputs[1],n.m('MULTIPLY',n.val(key,1),k)); n.out(e.outputs[0]); return m
# ---- la pellicule
def pellicule(name,key,glow,gloss=.10):
    m,n=mat(name); uv=n.new('ShaderNodeUVMap',uv_map='UV').outputs[0]; ad=n.new('ShaderNodeVectorMath',operation='ADD'); n.put(ad.inputs[0],uv); cb=n.new('ShaderNodeCombineXYZ'); n.put(cb.inputs[1],n.val(key,0)); n.l.new(cb.outputs[0],ad.inputs[1])
    im=bpy.data.images.load(H+'/bande.png',check_existing=True); im.alpha_mode='CHANNEL_PACKED'; tx=n.new('ShaderNodeTexImage',image=im); n.l.new(ad.outputs[0],tx.inputs[0])
    g=n.pos(); scr=n.noise(n.scale(g,(1,.03,1)),30,3,.6); smg=n.noise(g,.9,5,.6)
    # la lumière traverse l'image ; la face est brillante
    trn=n.new('ShaderNodeBsdfTranslucent'); n.put(trn.inputs[0],tx.outputs[0]); tr=n.new('ShaderNodeBsdfTransparent'); n.put(tr.inputs[0],n.mix(.35,(0,0,0,1),tx.outputs[0])); em=n.new('ShaderNodeEmission'); n.put(em.inputs[0],tx.outputs[0]); n.put(em.inputs[1],n.val(glow,1))
    a=n.new('ShaderNodeAddShader'); n.l.new(trn.outputs[0],a.inputs[0]); n.l.new(tr.outputs[0],a.inputs[1]); b=n.new('ShaderNodeAddShader'); n.l.new(a.outputs[0],b.inputs[0]); n.l.new(em.outputs[0],b.inputs[1])
    gl=n.new('ShaderNodeBsdfGlossy'); gl.inputs[0].default_value=(1,.97,1,1); n.put(gl.inputs['Roughness'],n.m('ADD',gloss-.04,n.m('ADD',n.m('MULTIPLY',smg,.10),n.m('MULTIPLY',n.m('GREATER_THAN',scr,.68),.12))))
    fr=n.new('ShaderNodeFresnel'); fr.inputs[0].default_value=1.52; x=n.new('ShaderNodeMixShader'); n.put(x.inputs[0],n.m('MULTIPLY',fr.outputs[0],1.0)); n.l.new(b.outputs[0],x.inputs[1]); n.l.new(gl.outputs[0],x.inputs[2])
    hole=n.new('ShaderNodeBsdfTransparent'); z=n.new('ShaderNodeMixShader'); n.put(z.inputs[0],tx.outputs[1]); n.l.new(hole.outputs[0],z.inputs[1]); n.l.new(x.outputs[0],z.inputs[2]); n.out(z.outputs[0]); return m
LONG=24*1.9; TOOTH=1.9/4
def ruban(pts,sides,name,m,c,nv=8,cup=.03):
    """pts : axe de la bande (cm) ; sides : direction de la largeur."""
    pts=np.array(pts,float); sides=np.array(sides,float); n=len(pts); d=np.r_[0,np.cumsum(np.linalg.norm(np.diff(pts,axis=0),axis=1))]; tan=np.gradient(pts,axis=0); nor=np.cross(tan,sides); nor/=np.linalg.norm(nor,axis=1)[:,None]
    u=np.linspace(-.5,.5,nv+1); V=(pts[:,None]+sides[:,None]*u[None,:,None]*3.5+nor[:,None]*(cup*(1-4*u*u))[None,:,None]).reshape(-1,3); i=np.arange(n*(nv+1)).reshape(n,nv+1); F=np.stack([i[:-1,:-1],i[:-1,1:],i[1:,1:],i[1:,:-1]],-1).reshape(-1,4)
    me=bpy.data.meshes.new(name); me.from_pydata(V.tolist(),[],F.tolist()); me.polygons.foreach_set('use_smooth',[True]*len(F)); uv=me.uv_layers.new(name='UV'); idx=F.reshape(-1); uv.data.foreach_set('uv',np.stack([(u+.5)[idx%(nv+1)],(d/LONG)[idx//(nv+1)]],-1).reshape(-1)); me.materials.append(m); return link(bpy.data.objects.new(name,me),c)
def tour(profile,name,m,c,axis='Y',n=128,mods=None):
    """Pièce tournée : profil (rayon, position le long de l'axe)."""
    bm=bmesh.new(); R=[]
    for k in range(n):
        a=2*math.pi*k/n; R.append([bm.verts.new({'Y':(r*math.cos(a),h,r*math.sin(a)),'Z':(r*math.cos(a),r*math.sin(a),h)}[axis]) for r,h in profile])
    for k in range(n):
        for j in range(len(profile)-1): f=bm.faces.new((R[k][j],R[(k+1)%n][j],R[(k+1)%n][j+1],R[k][j+1])); f.smooth=True
    bmesh.ops.recalc_face_normals(bm,faces=bm.faces); me=bpy.data.meshes.new(name); bm.to_mesh(me); bm.free(); me.materials.append(m); o=link(bpy.data.objects.new(name,me),c)
    b=o.modifiers.new('b','BEVEL'); b.width=.035; b.segments=3; b.limit_method='ANGLE'; b.angle_limit=.6; return o
def boite(x,y,z,m,name,c,bev=.05):
    bm=bmesh.new(); bmesh.ops.create_cube(bm,size=1); [setattr(v,'co',Vector((v.co.x*x,v.co.y*y,v.co.z*z))) for v in bm.verts]; me=bpy.data.meshes.new(name); bm.to_mesh(me); bm.free(); me.materials.append(m); o=link(bpy.data.objects.new(name,me),c); b=o.modifiers.new('b','BEVEL'); b.width=bev; b.segments=3; return o
def lampe(kind,name,c,energy,color,loc,to,**k):
    d=bpy.data.lights.new(name,kind); d.energy=energy; d.color=color; [setattr(d,a,v) for a,v in k.items()]; o=link(bpy.data.objects.new(name,d),c); o.location=loc; o.rotation_euler=(Vector(to)-Vector(loc)).to_track_quat('-Z','Y').to_euler(); return o
# ================= A : le tambour denté entraîne le film
R0=32*TOOTH/(2*math.pi)
film=pellicule('film','defil','lueur')
def chemin():
    P=[]; 
    for q in np.linspace(-26,0,90): P.append((-R0+.0+(q*q)*.004*0,0,-q*1.0)) if False else P.append((-R0-(abs(q)**1.6)*.035,0,abs(q)))
    for a in np.linspace(math.pi,2*math.pi,90)[1:]: P.append((R0*math.cos(a),0,R0*math.sin(a)))
    for q in np.linspace(0,26,90)[1:]: P.append((R0+(q**1.6)*.030,0,q))
    return P
pa=chemin(); ruban(pa,[(0,1,0)]*len(pa),'bandeA',film,A)
TB=bpy.data.objects.new('tambour',None); link(TB,A)
for sy in(-1,1):
    o=tour([(0.55,sy*1.15),(R0-.62,sy*1.15),(R0-.50,sy*1.02),(R0-.03,sy*1.02),(R0-.03,sy*1.72),(R0-.35,sy*1.80),(R0-.5,sy*1.72),(.9,sy*1.72),(.9,sy*2.1),(.55,sy*2.1)],'jante',acier,A); o.parent=TB
    for k in range(32):
        bm=bmesh.new(); bmesh.ops.create_cube(bm,size=1); w=[]
        for v in bm.verts: up=v.co.z>0; s=.50 if up else 1; v.co=Vector((v.co.x*.155*s,v.co.y*.20*(.75 if up else 1),v.co.z*.20+.07))
        me=bpy.data.meshes.new('dent'); bm.to_mesh(me); bm.free(); me.materials.append(chrome); d=link(bpy.data.objects.new('dent',me),A); b=d.modifiers.new('b','BEVEL'); b.width=.035; b.segments=3; a=2*math.pi*(k+.5)/32
        d.matrix_world=Matrix.Rotation(-a,4,'Y')@Matrix.Translation((R0-.02,sy*1.424,0))@Matrix.Rotation(math.pi/2,4,'Y'); d.parent=TB
    for k in range(6):   # trous d'allègement : vis en laiton
        a=2*math.pi*k/6; v=tour([(0,.16),(.17,.16),(.20,.10),(.20,-.1)],'vis',laiton,A,n=24); v.matrix_world=Matrix.Translation((1.45*math.cos(a),sy*1.74,1.45*math.sin(a)))@(Matrix.Identity(4) if sy>0 else Matrix.Rotation(math.pi,4,'X')); v.parent=TB
ax=tour([(0,-9),(.5,-9),(.5,9),(0,9)],'axe',chrome,A,n=48)
# lumière dans le tambour : la fenêtre du projecteur
fen=emi('fenetre',(1,.80,.56),'fen'); o=tour([(R0-.75,-1.0),(R0-.75,1.0)],'coeur',fen,A); 
for x,z,r in ((-7.6,8.4,1.1),(8.2,7.2,1.1),(-9.5,-4.5,2.6),(10.5,-6.5,3.4)):
    o=tour([(0,-1.95),(r*.55,-1.95),(r,-1.9),(r,-1.62),(r*.86,-1.55),(r*.86,1.55),(r,1.62),(r,1.9),(r*.55,1.95),(0,1.95)],'galet',chrome if r<2 else noir,A); o.location=(x,.6,z)
pl=boite(60,1.2,60,noir,'platine',A); pl.location=(0,5.6,0)
for x,z in ((-6,-8),(6.5,-3.5),(-5,3),(5.4,12)): v=tour([(0,0),(.42,0),(.48,.1),(.48,.35)],'vis',acier,A,n=6 if x>0 else 40); v.location=(x,4.75,z)
boke=emi('boke',(1,.52,.20),'boke')
for k in range(16):
    r=random.Random(k); b=tour([(0,0),(.10,.02),(.12,.1)],'led',boke,A,n=16); b.location=(r.uniform(-22,22),4.8,r.uniform(-14,16))
LA=[lampe('AREA','cleA',A,9000,(1,.86,.70),(-9,-13,10),(0,0,-1),shape='RECTANGLE',size=3,size_y=14),lampe('AREA','bleuA',A,7000,(.35,.50,1),(12,-7,3),(0,0,0),shape='RECTANGLE',size=2,size_y=12),lampe('AREA','bas',A,2600,(1,.55,.75),(0,-6,-13),(0,0,-1),shape='RECTANGLE',size=12,size_y=2)]
# ================= B : l'objectif du projecteur
E_=Matrix.Rotation(0,4,'X')
tour([(6.2,9),(6.2,3.2),(6.0,3.0),(6.0,2.2),(6.35,2.0),(6.35,-.2),(6.15,-.4),(5.75,-.4),(5.62,-.15),(5.55,.9),(4.9,1.1),(4.82,1.6)],'fut',noir,B,n=256)
tour([(5.78,-.42),(5.70,-.50),(5.60,-.42)],'filet',laiton,B,n=256)
for k in range(110):     # molletage
    a=2*math.pi*k/110; b=boite(.20,1.5,.22,noir,'cran',B,.05); b.matrix_world=Matrix.Rotation(-a,4,'Y')@Matrix.Translation((6.36,1.0,0))
def verre(name,tint,f0):
    m,n=mat(name); g=n.new('ShaderNodeBsdfGlossy'); n.put(g.inputs[0],(*tint,1)); sm=n.noise(n.pos(),.5,6,.62); n.put(g.inputs['Roughness'],n.m('ADD',.0,n.m('MULTIPLY',n.m('POWER',sm,4),.22))); t=n.new('ShaderNodeBsdfTransparent'); t.inputs[0].default_value=(.97,.98,1,1); fr=n.new('ShaderNodeFresnel'); fr.inputs[0].default_value=1.5
    x=n.new('ShaderNodeMixShader'); n.put(x.inputs[0],n.m('ADD',f0,fr.outputs[0],clamp=True)); n.l.new(t.outputs[0],x.inputs[1]); n.l.new(g.outputs[0],x.inputs[2]); n.out(x.outputs[0]); return m
def lentille(r,h,R,y,m,name,s=-1): return tour([(max(.001,r*i/28),y+s*(math.sqrt(R*R-(r*i/28)**2)-math.sqrt(R*R-r*r))) for i in range(29)],name,m,B,n=160)
lentille(5.5,0,9,.9,verre('v1',(.62,.45,1),.05),'l1'); lentille(4.8,0,-0+12,2.4,verre('v2',(.35,.9,.65),.05),'l2',1); lentille(4.2,0,8,4.2,verre('v3',(1,.62,.30),.06),'l3'); lentille(3.4,0,7,6.0,verre('v4',(.4,.6,1),.06),'l4',1)
for y,r in ((2.6,4.75),(4.4,4.1),(6.2,3.3)): tour([(6,y),(r,y),(r-.05,y+.12),(r+.05,y+.5)],'bague',noir,B,n=160)
for k in range(11):      # iris
    a=2*math.pi*k/11; bm=bmesh.new(); P=[(1.5*math.cos(q)+0,0,1.5*math.sin(q)) for q in np.linspace(0,1.3,10)]+[(4.4*math.cos(q),0,4.4*math.sin(q)) for q in np.linspace(1.5,-.35,10)]; bm.faces.new([bm.verts.new(p) for p in P]); me=bpy.data.meshes.new('lame'); bm.to_mesh(me); bm.free(); me.materials.append(noir); o=link(bpy.data.objects.new('lame',me),B); o.matrix_world=Matrix.Rotation(a,4,'Y')@Matrix.Translation((0,5.0+.02*k,0))@Matrix.Rotation(.05,4,'X')
arc=emi('arc',(1,.86,.66),'arc'); tour([(0,8.4),(1.9,8.4)],'feu',arc,B)
FNT=bpy.data.fonts.load(H+'/Anton-Regular.ttf'); blanc=emi('blanc',(.85,.86,.90),'grav',.22)
def autour(txt,r,a0,size,y):
    a=a0
    for ch in txt:
        q=bpy.data.curves.new('g','FONT'); q.font=FNT; q.body=ch; q.size=size; q.align_x='CENTER'; q.materials.append(blanc); o=link(bpy.data.objects.new('g',q),B); o.matrix_world=Matrix.Rotation(a,4,'Y')@Matrix.Translation((0,y,r))@Matrix.Rotation(math.pi/2,4,'X'); a+=size*(.62 if ch!=' ' else .45)/r
autour('UTOPIA CINEMA LENS  50 mm  1:1.4  No 1224',5.86,-1.0,.27,-.415)
LB=[lampe('AREA','b1',B,5200,(1,.80,.62),(-13,-13,11),(0,0,0),shape='RECTANGLE',size=3,size_y=16),lampe('AREA','b2',B,5200,(.32,.46,1),(14,-9,3),(0,0,0),shape='RECTANGLE',size=2.5,size_y=16),lampe('AREA','b3',B,1500,(1,.35,.65),(1,-9,-14),(0,0,0),shape='RECTANGLE',size=12,size_y=1.5)]
# ================= C : les rubans de film dans le faisceau
filmC=pellicule('filmC','defilC','lueurC',.12)
for k in range(15):
    r=random.Random(40+k); P=[]; Q=[]; ph=r.uniform(0,6.28); R=r.uniform(7,24); tw=r.uniform(.022,.040)*r.choice((-1,1)); wob=r.uniform(.05,.09); roll=r.uniform(0,6.28); vr=r.uniform(-.05,.05)
    for y in np.linspace(-15,150,420):
        a=ph+y*tw; rr=R*(1+.24*math.sin(y*wob+ph*3)); P.append((rr*math.cos(a),y,rr*math.sin(a)*.72)); b=roll+y*vr+.8*math.sin(y*.045+ph); Q.append((math.cos(b),.0,math.sin(b)))
    P=np.array(P); T=np.gradient(P,axis=0); T/=np.linalg.norm(T,axis=1)[:,None]; Q=np.array(Q); Q-=T*(Q*T).sum(1)[:,None]; Q/=np.linalg.norm(Q,axis=1)[:,None]; o=ruban(P,Q,'rub',filmC,C)
    for l in o.data.uv_layers[0].data: l.uv[1]+=k*.137
soleil=emi('soleil',(1,.84,.64),'soleil'); o=tour([(0,0),(3.2,0)],'soleil',soleil,C); o.location=(0,150,0)
LC=[lampe('AREA','c1',C,420000,(1,.80,.58),(0,165,4),(0,0,0),shape='DISK',size=14),lampe('AREA','c2',C,60000,(.30,.45,1),(-46,30,16),(0,55,0),shape='RECTANGLE',size=8,size_y=60),lampe('AREA','c3',C,46000,(1,.25,.62),(46,60,-14),(0,75,0),shape='RECTANGLE',size=8,size_y=60)]
# ================= D : les lettres, acier massif brossé
HL=20.0; face,n=mat('face'); geo=n.new('ShaderNodeNewGeometry'); g=geo.outputs['Position']; p=n.new('ShaderNodeBsdfPrincipled'); p.inputs['Metallic'].default_value=1; p.inputs['Anisotropic'].default_value=.7
br=n.noise(n.scale(g,(.10,1,5.5)),7,7,.72); smg=n.noise(g,.12,8,.62); scr=n.noise(n.scale(g,(1,1,.05)),9,3,.6)
n.put(p.inputs['Base Color'],n.mix(n.m('MULTIPLY',smg,.6),(.74,.75,.79,1),(.40,.41,.46,1))); n.put(p.inputs['Roughness'],n.m('ADD',.13,n.m('ADD',n.m('MULTIPLY',br,.20),n.m('MULTIPLY',n.m('POWER',smg,3),.35)))); bp=n.new('ShaderNodeBump'); bp.inputs['Strength'].default_value=.16; bp.inputs['Distance'].default_value=.05; n.put(bp.inputs['Height'],n.m('ADD',br,n.m('MULTIPLY',n.m('GREATER_THAN',scr,.70),-.6))); n.l.new(bp.outputs[0],p.inputs['Normal'])
# les images projetées glissent sur le métal, puis s'éteignent
sx=n.new('ShaderNodeSeparateXYZ'); n.put(sx.inputs[0],g); cb=n.new('ShaderNodeCombineXYZ'); n.put(cb.inputs[0],n.m('DIVIDE',sx.outputs[0],n.val('larg',27.5))); n.put(cb.inputs[1],n.m('DIVIDE',sx.outputs[2],HL))
fx=n.m('ADD',cb.inputs[0].links[0].from_socket,n.val('glisse',0)); case=n.m('FLOOR',fx); u=n.m('FRACT',fx); idx=n.m('MODULO',n.m('ADD',n.m('MULTIPLY',case,7),n.val('image',0)),24); idx=n.m('MODULO',n.m('ADD',idx,240),24)
v=n.m('FRACT',n.m('ADD',cb.inputs[1].links[0].from_socket,n.val('saute',0))); q=n.new('ShaderNodeCombineXYZ'); n.put(q.inputs[0],n.m('DIVIDE',n.m('ADD',n.m('MODULO',idx,6),n.m('ADD',n.m('MULTIPLY',u,.985),.0075)),6)); n.put(q.inputs[1],n.m('SUBTRACT',1,n.m('DIVIDE',n.m('ADD',n.m('FLOOR',n.m('DIVIDE',idx,6)),n.m('SUBTRACT',1,n.m('ADD',n.m('MULTIPLY',v,.98),.01))),4)))
tx=n.new('ShaderNodeTexImage',image=bpy.data.images.load(H+'/images.jpg')); n.l.new(q.outputs[0],tx.inputs[0]); nz=n.new('ShaderNodeSeparateXYZ'); n.put(nz.inputs[0],geo.outputs['Normal'])
fc=n.m('MULTIPLY',n.m('ABSOLUTE',nz.outputs[1]),n.m('ADD',.62,n.m('MULTIPLY',br,.75))); n.put(p.inputs['Emission Color'],tx.outputs[0]); n.put(p.inputs['Emission Strength'],n.m('MULTIPLY',fc,n.val('projo',1))); n.out(p.outputs[0])
flanc=metal('flanc',(.30,.31,.36),.16,.6)
X=0; LET=[]
def txt(c,size,ext,bev,off): t=bpy.data.curves.new(c,'FONT'); t.font=FNT; t.body=c; t.size=size; t.extrude=ext; t.bevel_depth=bev; t.bevel_resolution=5; t.offset=off; t.resolution_u=24; return t
o=link(bpy.data.objects.new('m',txt('I',1,0,0,0)),D); bpy.context.view_layer.update(); K=HL/o.dimensions.y; bpy.data.objects.remove(o)
for c in 'UTOPIA':
    o=link(bpy.data.objects.new(c,txt(c,K,2.0,.30,-.30)),D); bpy.context.view_layer.update(); bb=[Vector(v) for v in o.bound_box]; x0=min(v.x for v in bb); x1=max(v.x for v in bb); o.data.materials.append(face); LET.append((o,X-x0)); X+=x1-x0+1.5-(.7 if c in 'TP' else 0)
W=X-1.5
for o,dx in LET: o.matrix_world=Matrix.Translation((dx-W/2,0,.05))@Matrix.Rotation(math.pi/2,4,'X')
sol,n=mat('sol'); p=n.new('ShaderNodeBsdfPrincipled'); p.inputs['Base Color'].default_value=(.006,.006,.008,1); g=n.pos(); w=n.noise(g,.045,6,.6); n.put(p.inputs['Roughness'],n.ramp(w,[(.36,(.03,)*3),(.60,(.30,)*3)])); b=n.new('ShaderNodeBump'); b.inputs['Strength'].default_value=.12; b.inputs['Distance'].default_value=.06; n.put(b.inputs['Height'],n.noise(g,1.6,6,.6)); n.l.new(b.outputs[0],p.inputs['Normal']); n.out(p.outputs[0])
me=bpy.data.meshes.new('sol'); me.from_pydata([(-900,-500,0),(900,-500,0),(900,700,0),(-900,700,0)],[],[(0,1,2,3)]); me.materials.append(sol); link(bpy.data.objects.new('sol',me),D)
fd=emi('fond',(1,.74,.48),'fond'); o=tour([(0,0),(5.5,0)],'lampeD',fd,D); o.location=(0,150,17)
LD={'cle':lampe('AREA','cle',D,0,(1,.90,.80),(-30,-55,62),(0,0,9),shape='RECTANGLE',size=70,size_y=10),'g':lampe('AREA','g',D,0,(.16,.32,1),(-74,-7,18),(0,3,10),shape='RECTANGLE',size=8,size_y=44),'d':lampe('AREA','d',D,0,(1,.16,.50),(74,-7,18),(0,3,10),shape='RECTANGLE',size=8,size_y=44),'haut':lampe('AREA','haut',D,0,(.62,.46,1),(0,26,60),(0,0,12),shape='RECTANGLE',size=110,size_y=6),'balai':lampe('AREA','balai',D,0,(1,.95,.9),(0,-34,26),(0,0,10),shape='RECTANGLE',size=3.5,size_y=40)}
if DEBOUT:   # image haute : le sol ne reflète que les lettres et la lampe, pas les projecteurs du studio
    seul=bpy.data.collections.new('lettres'); [seul.objects.link(o) for o,_ in LET]
    for o in LD.values(): o.light_linking.receiver_collection=seul
pous=emi('pous',(1,.80,.58),'pous'); bm=bmesh.new(); bmesh.ops.create_icosphere(bm,subdivisions=1,radius=1); PM=bpy.data.meshes.new('p'); bm.to_mesh(PM); bm.free(); PM.materials.append(pous); PO=[]
for k in range(130):
    r=random.Random(k); o=link(bpy.data.objects.new('p',PM),S.collection); o.visible_shadow=o.visible_glossy=o.visible_diffuse=False; PO.append((o,Vector((r.random(),r.random(),r.random())),r.uniform(.5,1.2)))
wd=bpy.data.worlds.new('w'); S.world=wd; wd.use_nodes=True; WB=wd.node_tree.nodes['Background']; WB.inputs[0].default_value=(.10,.11,.16,1); WB.inputs[1].default_value=.05
cam=bpy.data.cameras.new('c'); co=link(bpy.data.objects.new('c',cam),S.collection); S.camera=co; cam.clip_start=.05; cam.clip_end=3000; cam.dof.use_dof=True; cam.dof.aperture_blades=9
cam.sensor_fit='HORIZONTAL'
def pose(t):
    n=sum(t>=c for c in CUTS)-1; k=t-CUTS[n]; L=(CUTS+[FIN])[n+1]-CUTS[n]; q=k/L; roll=0
    for i,c in enumerate(COL): c.hide_render=i!=min(n,3)
    N_=1.0
    if n==0:     # macro : le film arrive dans le noir, la lampe s'allume
        s=k*1.35+.55*max(0,k-2.0)**2; setv('defil',s/LONG); TB.rotation_euler=(0,s/R0,0); on=seg(k,.35,1.5,ios); fl=1-.10*(int(t*24)%3==0)
        setv('fen',18*on*fl); setv('lueur',.60*on); setv('boke',5*on)
        pos=Vector((lerp(-5.0,3.6,ios(q)),lerp(-6.4,-4.3,q),lerp(-6.9,-8.6,q))); tgt=Vector((lerp(-1.1,.5,ios(q)),lerp(-.55,-.15,q),lerp(-1.9,-1.7,q))); lens=50; N_=9; foc=(Vector((lerp(-1.2,.7,ios(q)),-.6,-R0+.2))-pos).length; roll=lerp(-16,3,ios(q)); box=(7,7,6); amb=.6
        for l,e in zip(LA,(9000,7000,2600)): l.data.energy=e*lerp(.07,.26,on)
    elif n==1:   # l'objectif s'allume, face à nous
        on=seg(k,.7,1.9,lambda x:cl(x)**2); setv('arc',lerp(.05,60,on)*(1-.08*(int(t*24)%3==0))); setv('grav',lerp(.35,1.2,on))
        pos=Vector((lerp(-9.5,-1.2,ios(q)),lerp(-14.5,-17.5,q),lerp(4.2,.6,ios(q)))); tgt=Vector((lerp(-1.6,0,ios(q)),1,lerp(.8,0,ios(q)))); lens=lerp(50,44,q); N_=5; foc=(Vector((-1.5,-.4,0))-pos).length; roll=lerp(9,0,ios(q)); box=(16,12,12); amb=.5
        for l,e in zip(LB,(5200,5200,1500)): l.data.energy=e*lerp(1,.45,on)
    elif n==2:   # au milieu des rubans, vers la lumière
        y=lerp(-6,80,q**1.15); pos=Vector((3.2*math.sin(k*.9),y,2.0*math.cos(k*.8))); tgt=Vector((1.5*math.sin(k*.9+.7),y+30,1.2*math.cos(k*.8+.6))); lens=24; N_=6.5; foc=15; roll=lerp(-24,22,ios(q)); setv('soleil',30); setv('lueurC',.75); setv('defilC',t*.05); box=(26,40,20); amb=.45
    else:
        s=t-CUTS[3]; setv('image',int(t*FPS/3)*5%24); setv('saute',(1-ios(cl((t*FPS%3)/1.2)))*.0); hit=t-HIT
        pr=1.25*(1-seg(t,HIT-.05,HIT+.35,ios))*seg(s,0,.3); setv('projo',pr*(1-.07*(int(t*24)%2)))
        if n==3: q=k/L; setv('larg',25); setv('glisse',t*.42); pos=Vector((lerp(-44,-4,ios(q)*.6+q*.4),lerp(-17,-25,q),lerp(3.6,12,q))); tgt=pos+Vector((lerp(17,8,q),14.5,lerp(5.0,-.8,q))); lens=27; N_=3.4; foc=(Vector((tgt.x,-2.3,tgt.z))-pos).length; roll=lerp(-11,5,ios(q)); box=(34,24,20)
        else:
            q=1-(1-cl(k/(HIT-CUTS[4]+.5)))**2.6; setv('larg',27.5); setv('glisse',CUTS[4]*.42+(t-CUTS[4])*.42); d=lerp(24,116,q)+max(0,hit)*1.3; pos=Vector((lerp(9,0,q),-d,lerp(12,8.0,q))); tgt=Vector((lerp(5,0,q),0,lerp(11,11.2,q))); lens=lerp(30,56,q); N_=lerp(2.2,5,q); foc=(Vector((0,-2.3,10))-Vector((0,pos.y,pos.z))).length; roll=lerp(-4,0,q); box=(110,70,46)
        h=seg(t,HIT-.04,HIT+.12); fl=math.exp(-max(0,hit)/.35)*h; w=1 if n==4 else .0
        LD['cle'].data.energy=lerp(16000,150000,h)+260000*fl; LD['g'].data.energy=lerp(60000,360000,h); LD['d'].data.energy=lerp(50000,330000,h); LD['haut'].data.energy=lerp(40000,420000,h)
        sw=seg(t,HIT+.55,HIT+1.9,ios); LD['balai'].location.x=lerp(-62,62,sw); LD['balai'].rotation_euler=(Vector((LD['balai'].location.x,0,10))-LD['balai'].location).to_track_quat('-Z','Y').to_euler(); LD['balai'].data.energy=30000*math.sin(math.pi*sw)
        setv('fond',lerp(16,60,h)*lerp(.4,1,q if n==4 else 0)+140*fl); amb=.35
    if DEBOUT: lens*=(1.75,1.42,1.15,1.9,lerp(1.75,1.13,ios(cl(k/2.6))))[n]
    cam.lens=lens; f=(tgt-pos); setv('pous',amb)
    for o,v,s in PO:
        a=f.normalized()*(box[1]*.55); P=pos+a+Vector(((v.x-.5)*box[0]+.5*math.sin(t*.4+v.y*9),(v.y-.5)*box[1],(v.z-.5)*box[2]+.4*math.sin(t*.3+v.x*9)+t*.08)); o.matrix_world=Matrix.Translation(P)@Matrix.Scale(s*.0011*box[1]*(1 if n else 1.3),4)
    co.location=pos; e=f.to_track_quat('-Z','Y').to_euler(); co.rotation_euler=e; co.rotation_euler.rotate_axis('Z',math.radians(roll)); cam.dof.focus_distance=foc; cam.dof.aperture_fstop=N_/100
R=S.render; R.engine='CYCLES'; cy=S.cycles; cy.device='CPU'; cy.use_adaptive_sampling=True; cy.adaptive_threshold=.03; cy.max_bounces=8; cy.transparent_max_bounces=24; cy.glossy_bounces=5; cy.diffuse_bounces=2; cy.caustics_reflective=cy.caustics_refractive=False; cy.sample_clamp_indirect=6; cy.use_denoising=True; cy.denoiser='OPENIMAGEDENOISE'; cy.denoising_input_passes='RGB_ALBEDO_NORMAL'
S.view_settings.view_transform='AgX'; S.view_settings.look='AgX - Medium High Contrast'; S.view_settings.exposure=0; R.image_settings.file_format='PNG'; R.use_persistent_data=True; R.use_motion_blur=True; R.motion_blur_shutter=.5
def render(w,h,spp,t,out):
    R.resolution_x,R.resolution_y=w,h; cy.samples=spp; f=int(round(t*FPS)); 
    # flou de mouvement : positions avant et après
    for o in [co,TB]:
        o.animation_data_clear()
    c0=max(c for c in CUTS if c<=t+1e-6)
    for d in (-1,1,0):
        tt=t+d/FPS; tt=min(max(tt,c0),([c for c in CUTS if c>t+1e-6]+[FIN])[0]-1e-3); pose(tt if d else t)
        for p_ in ('location','rotation_euler'): co.keyframe_insert(p_,frame=100+d); TB.keyframe_insert(p_,frame=100+d)
    S.frame_set(100); pose_vals=t; pose(t); S.frame_set(100); R.filepath=out; bpy.ops.render.render(write_still=True)
if __name__=='__main__':
    a=sys.argv[sys.argv.index('--')+1:]
    if a[0]=='test':
        w=int(a[1]); h=(w*1950//900 if DEBOUT else w*9//16)//2*2
        for t in map(float,a[3].split(',')): render(w,h,int(a[2]),t,H+'/t/%s%05.2f.png'%('d' if DEBOUT else 'p',t)); print('ok',t,flush=True)
    else:   # images i, i+pas, … ; reprend où il en était
        w,h,spp,i0,pas,out=int(a[1]),int(a[2]),int(a[3]),int(a[4]),int(a[5]),a[6]; os.makedirs(out,exist_ok=True)
        for i in range(i0,int(FIN*FPS),pas):
            f=out+'/%04d.png'%i
            if not os.path.exists(f): render(w,h,spp,i/FPS,f); print('ok',i,flush=True)
