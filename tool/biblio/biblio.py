import bpy, bmesh, math, random, sys, os
from mathutils import Vector, Matrix, Quaternion, Euler
HERE=os.path.dirname(os.path.abspath(__file__)); FONT=HERE+'/Anton-Regular.ttf'
src=open(HERE+'/cite.py').read(); exec(src[src.index('def lerp'):src.index('# ================= brume')])   # mêmes outils que « La cité »
FPS=24; DEBOUT='debout' in sys.argv; rnd=random.Random(21)
def mat(name): m=bpy.data.materials.new(name); m.use_nodes=True; m.node_tree.nodes.clear(); return m,N(m.node_tree)
def finish(m,nt,sh):   # léger voile d'air : la profondeur de la salle
    d=nt.new('ShaderNodeCameraData').outputs['View Distance']; lp=nt.new('ShaderNodeLightPath').outputs['Is Camera Ray']
    f=nt.m('MULTIPLY',nt.m('SUBTRACT',1,nt.m('EXPONENT',nt.m('MULTIPLY',d,nt.m('MULTIPLY',anim(nt,'air'),-1)))),lp)
    e=nt.new('ShaderNodeEmission'); e.inputs[0].default_value=(.16,.085,.040,1); nt.put(e.inputs[1],anim(nt,'airc')); x=nt.new('ShaderNodeMixShader'); nt.put(x.inputs[0],f); nt.l.new(sh,x.inputs[1]); nt.l.new(e.outputs[0],x.inputs[2]); o=nt.new('ShaderNodeOutputMaterial'); nt.l.new(x.outputs[0],o.inputs[0])
# ================= un film : boîtier, affiche devant, tranche sur le côté
CW,CH,CD=1.34,1.96,.17
def img(p): i=bpy.data.images.load(HERE+'/'+p); return i
film,nt=mat('film'); uv=nt.new('ShaderNodeUVMap'); uv.uv_map='UV'; ts=nt.new('ShaderNodeTexImage',image=img('planche.jpg')); tr=nt.new('ShaderNodeTexImage',image=img('tranches.jpg')); nt.l.new(uv.outputs[0],ts.inputs[0]); nt.l.new(uv.outputs[0],tr.inputs[0])
kind=nt.new('ShaderNodeAttribute',attribute_name='sorte').outputs['Fac']  # 0 plastique, 1 affiche, 2 tranche
c=nt.mixc(nt.m('GREATER_THAN',kind,.5),(.012,.012,.014,1),ts.outputs[0]); c=nt.mixc(nt.m('GREATER_THAN',kind,1.5),c,tr.outputs[0])
p=nt.new('ShaderNodeBsdfPrincipled'); nt.put(p.inputs['Base Color'],c); p.inputs['Roughness'].default_value=.42; p.inputs['Coat Weight'].default_value=.22; p.inputs['Coat Roughness'].default_value=.16
nt.put(p.inputs['Emission Color'],c); x=nt.xyz(nt.new('ShaderNodeNewGeometry').outputs['Position'])[0]; inlet=nt.new('ShaderNodeObjectInfo').outputs['Color']
nt.put(p.inputs['Emission Strength'],nt.m('MULTIPLY',nt.xyz(inlet)[0],nt.m('MULTIPLY',nt.m('GREATER_THAN',kind,.5),anim(nt,'film'))))
finish(film,nt,p.outputs[0])
def case(bm,uvl,at,i,M):
    """Ajoute un boîtier (face avant = -Y local, tranche = -X) transformé par M."""
    w,h,d=CW/2,CH/2,CD/2; v=[bm.verts.new(M@Vector((sx*w,sy*d,sz*h))) for sz in(-1,1) for sy in(-1,1) for sx in(-1,1)]
    a,b=i%8,i//8; u0,u1,v1,v0=a/8,(a+1)/8,1-b/5,1-(b+1)/5; s0,s1=i/40+.0012,(i+1)/40-.0012
    for q,k,co in (((0,1,5,4),1,((u0,v0),(u1,v0),(u1,v1),(u0,v1))),((3,2,6,7),1,((u0,v0),(u1,v0),(u1,v1),(u0,v1))),((2,0,4,6),2,((s0,0),(s1,0),(s1,1),(s0,1))),((1,3,7,5),0,None),((4,5,7,6),0,None),((2,3,1,0),0,None)):
        f=bm.faces.new([v[j] for j in q]); f[at]=float(k)
        for l,c_ in zip(f.loops,co or ((0,0),)*4): l[uvl].uv=c_
def newbm(): bm=bmesh.new(); return bm,bm.loops.layers.uv.new('UV'),bm.faces.layers.float.new('sorte')
def tomesh(bm,name,*ms):
    me=bpy.data.meshes.new(name); bm.to_mesh(me); bm.free(); [me.materials.append(q) for q in ms]; return me
ONE=[]
for i in range(40): bm,u_,a_=newbm(); case(bm,u_,a_,i,Matrix()); ONE.append(tomesh(bm,'film%d'%i,film))
# ================= bois, laiton, pierre
def wood(name,dark,light,rough):
    m,nt=mat(name); g=nt.new('ShaderNodeTexCoord').outputs['Object']; n1=nt.noise(nt.v('MULTIPLY',g,(1.6,1.6,.10)),1.3,8,.62); n2=nt.noise(nt.v('MULTIPLY',g,(9,9,.5)),2,4,.6)
    c=nt.ramp(nt.m('MULTIPLY_ADD',n2,.3,nt.m('MULTIPLY',n1,.8)),[(.36,dark),(.72,light)]); p=nt.new('ShaderNodeBsdfPrincipled'); nt.put(p.inputs['Base Color'],c); nt.put(p.inputs['Roughness'],nt.m('MULTIPLY_ADD',n2,.25,rough)); b=nt.new('ShaderNodeBump'); b.inputs['Strength'].default_value=.12; b.inputs['Distance'].default_value=.05; nt.put(b.inputs['Height'],n2); nt.put(p.inputs['Normal'],b.outputs[0]); finish(m,nt,p.outputs[0]); return m
bois=wood('bois',(.018,.008,.004),(.105,.045,.018),.28)
laiton,nt=mat('laiton'); p=nt.new('ShaderNodeBsdfPrincipled'); p.inputs['Base Color'].default_value=(.78,.50,.20,1); p.inputs['Metallic'].default_value=1; nt.put(p.inputs['Roughness'],nt.m('MULTIPLY_ADD',nt.noise(nt.new('ShaderNodeNewGeometry').outputs['Position'],1.5,5),.22,.16)); finish(laiton,nt,p.outputs[0])
lampe,nt=mat('lampe'); e=nt.new('ShaderNodeEmission'); e.inputs[0].default_value=(1,.56,.22,1); nt.put(e.inputs[1],anim(nt,'lamp')); nt.l.new(e.outputs[0],nt.new('ShaderNodeOutputMaterial').inputs[0])
sol,nt=mat('sol'); g=nt.new('ShaderNodeNewGeometry').outputs['Position']; q=nt.xyz(g); T=9.0
a=nt.m('DIVIDE',nt.m('ADD',q[0],q[1]),T*1.414); b=nt.m('DIVIDE',nt.m('SUBTRACT',q[0],q[1]),T*1.414); chk=nt.m('MODULO',nt.m('ADD',nt.m('ADD',nt.m('FLOOR',a),nt.m('FLOOR',b)),2000),2)
j=nt.m('MAXIMUM',nt.m('GREATER_THAN',nt.m('ABSOLUTE',nt.m('SUBTRACT',nt.m('FRACT',a),.5)),.493),nt.m('GREATER_THAN',nt.m('ABSOLUTE',nt.m('SUBTRACT',nt.m('FRACT',b),.5)),.493))
v_=nt.m('POWER',nt.m('ABSOLUTE',nt.m('SUBTRACT',nt.noise(g,.16,9,.6),.5)),.45); ve=nt.m('MULTIPLY',nt.m('SUBTRACT',1,v_),.55)
c=nt.mixc(chk,nt.mixc(ve,(.010,.009,.011,1),(.10,.08,.06,1)),nt.mixc(ve,(.17,.13,.095,1),(.05,.035,.025,1))); c=nt.mixc(j,c,(.30,.18,.07,1))
p=nt.new('ShaderNodeBsdfPrincipled'); nt.put(p.inputs['Base Color'],c); nt.put(p.inputs['Roughness'],nt.m('MULTIPLY_ADD',nt.noise(g,.5,5),.16,.02)); finish(sol,nt,p.outputs[0])
# ================= un module de bibliothèque (12 de large, 5 variantes), films sur la tranche et de face
MW,RH,DP=12.0,2.62,2.6; ROWS=11
def box(b,x0,x1,y0,y1,z0,z1,m=0):
    vs=[b.verts.new((x,y,z)) for z in(z0,z1) for y in(y0,y1) for x in(x0,x1)]
    for q in ((0,1,5,4),(1,3,7,5),(3,2,6,7),(2,0,4,6),(4,5,7,6),(2,3,1,0)): b.faces.new([vs[k] for k in q]).material_index=m
def module(k,rows=ROWS):
    r=random.Random(k*7+1); bm=bmesh.new(); H_=rows*RH+1.2
    for x in (0,MW): box(bm,x-.22,x+.22,-.25,DP,0,H_)
    box(bm,0,MW,DP-.12,DP,0,H_); box(bm,-.3,MW+.3,-.55,DP,0,1.0)
    for i in range(rows+1): box(bm,0,MW,-.05,DP,1.0+i*RH-.09,1.0+i*RH+.09); box(bm,.25,MW-.25,-.10,-.05,1.0+i*RH-.05,1.0+i*RH+.05,1)
    box(bm,-.4,MW+.4,-.7,DP,H_,H_+.7); box(bm,-.4,MW+.4,-.78,-.70,H_+.25,H_+.42,1); wm=tomesh(bm,'meuble',bois,laiton)
    bm,u_,a_=newbm()
    for i in range(rows):
        z=1.0+i*RH+.09+CH/2; x=.42
        while x<MW-.5:
            if r.random()<.10 and x<MW-CW-.6:      # film présenté de face
                case(bm,u_,a_,r.randrange(40),Matrix.Translation((x+CW/2+.1,.28+r.uniform(0,.1),z))@Matrix.Rotation(r.uniform(-.09,.03),4,'X')@Matrix.Rotation(r.uniform(-.05,.05),4,'Z')); x+=CW+.28
            else:                                  # rangée de tranches, jamais parfaitement alignées
                n=r.randint(9,26)
                for _ in range(n):
                    if x>MW-.45: break
                    t=r.gauss(0,.006); case(bm,u_,a_,r.randrange(40),Matrix.Translation((x+CD/2,CW/2+.08+abs(r.gauss(0,.05)),z))@Matrix.Rotation(t,4,'Y')@Matrix.Rotation(math.radians(90),4,'Z')); x+=CD+.012
                if r.random()<.25: x+=r.uniform(.2,.9)
    return wm,tomesh(bm,'films',film)
MOD=[module(k) for k in range(6)]; MT=ROWS*RH+1.9
gb=bmesh.new(); box(gb,-.4,MW+.4,-5.2,DP,0,.5); [box(gb,x-.09,x+.09,-5.0,-4.8,.5,3.3,1) for x in [i*MW/12 for i in range(13)]]; box(gb,-.4,MW+.4,-5.1,-4.7,3.3,3.5,1); box(gb,-.4,MW+.4,-5.3,-5.2,.05,.4,1); GAL=tomesh(gb,'galerie',bois,laiton)
lb=bmesh.new(); bmesh.ops.create_uvsphere(lb,u_segments=20,v_segments=12,radius=.42); LMP=tomesh(lb,'globe',lampe)
def put(me,M,col=(0,0,0,1)): o=link(bpy.data.objects.new(me.name,me)); o.matrix_world=M; o.color=col; return o
AIS=17.0      # demi-largeur de l'allée
Y0,Y1=-420,-40
SHELF=[]
def wall(M0,n,storeys):
    for i in range(n):
        for s in range(storeys):
            M=M0@Matrix.Translation((i*MW,0,s*(MT+.6))); a,b=MOD[rnd.randrange(6)]; put(a,M); put(b,M)
            if s: put(GAL,M@Matrix.Translation((0,0,-.55)))
            if i%2==0: put(LMP,M@Matrix.Translation((0,-1.15,MT*.62)))
nA=int((Y1-Y0)/MW); mark=set(S.collection.objects)
wall(Matrix.Translation((-AIS,Y0,0))@Matrix.Rotation(math.radians(90),4,'Z'),nA,3)
wall(Matrix.Translation((AIS,Y0+nA*MW,0))@Matrix.Rotation(math.radians(-90),4,'Z'),nA,3)
ALLEE=[o for o in S.collection.objects if o not in mark]
# la grande salle : mur du fond en arc et côtés
HALL=150
for k in range(-25,26):
    th=k*.1036; R=118; ctr=Vector((0,-48,0)); P=ctr+Vector((math.sin(th)*R,math.cos(th)*R,0))
    wall(Matrix.Translation(P)@Matrix.Rotation(-th,4,'Z')@Matrix.Translation((-MW/2,0,0)),1,3)
# coupole : nervures de laiton, verre bleu nuit, étoiles
ciel,nt=mat('ciel'); g=nt.new('ShaderNodeNewGeometry').outputs['Position']; dd=nt.v('NORMALIZE',nt.v('SUBTRACT',g,(0,-48,60))); z_=nt.xyz(dd)[2]
st=nt.new('ShaderNodeTexVoronoi'); nt.put(st.inputs['Vector'],dd); st.inputs['Scale'].default_value=34; star=nt.m('MULTIPLY',nt.m('LESS_THAN',st.outputs['Distance'],.055),nt.m('POWER',nt.xyz(st.outputs['Color'])[0],3))
nb=nt.m('POWER',nt.noise(dd,2.4,8,.6),3); cc=nt.v('ADD',nt.mixc(nt.m('POWER',z_,2),(.030,.022,.050,1),(.008,.014,.050,1)),nt.v('ADD',nt.v('SCALE',(.55,.25,.95),scale=nt.m('MULTIPLY',nb,.45)),nt.v('SCALE',(1,.9,.8),scale=nt.m('MULTIPLY',star,7))))
e=nt.new('ShaderNodeEmission'); nt.put(e.inputs[0],cc); e.inputs[1].default_value=1.0; nt.l.new(e.outputs[0],nt.new('ShaderNodeOutputMaterial').inputs[0])
RD=121; ZD=3*(MT+.6)+.5
b_=bmesh.new(); bmesh.ops.create_uvsphere(b_,u_segments=64,v_segments=32,radius=RD+3); [b_.faces.remove(f_) for f_ in [f_ for f_ in b_.faces if f_.calc_center_median().z<-1]]; o=put(tomesh(b_,'ciel',ciel),Matrix.Translation((0,-48,ZD))); o.visible_shadow=o.visible_diffuse=False; DOME=[o]
def arc_(pts,bev,cyc=False):
    q=bpy.data.curves.new('n','CURVE'); q.dimensions='3D'; q.bevel_depth=bev; q.bevel_resolution=2; z=q.splines.new('POLY'); z.points.add(len(pts)-1); z.use_cyclic_u=cyc
    for a_,p_ in zip(z.points,pts): a_.co=(*p_,1)
    q.materials.append(laiton); DOME.append(link(bpy.data.objects.new('n',q)))
for i in range(28): a_=i/28*2*math.pi; arc_([(RD*math.cos(e_)*math.cos(a_),-48+RD*math.cos(e_)*math.sin(a_),ZD+RD*math.sin(e_)) for e_ in [j_/20*1.40 for j_ in range(21)]],.75)
for j in range(8): e_=j/7*1.40; arc_([(RD*math.cos(e_)*math.cos(a_),-48+RD*math.cos(e_)*math.sin(a_),ZD+RD*math.sin(e_)) for a_ in [i/72*2*math.pi for i in range(72)]],.55 if 0<j<7 else 1.5,True)
me=bpy.data.meshes.new('sol'); me.from_pydata([(-400,-600,0),(400,-600,0),(400,300,0),(-400,300,0)],[],[(0,1,2,3)]); me.materials.append(sol); link(bpy.data.objects.new('sol',me))
# ================= les lettres : cadres en laiton remplis de films
HL=46.0; Z0=5.5; fnt=bpy.data.fonts.load(FONT)
def tx(c,size,ext,bev,off=0):
    t=bpy.data.curves.new(c,'FONT'); t.font=fnt; t.body=c; t.size=size; t.extrude=ext; t.bevel_depth=bev; t.offset=off; t.resolution_u=16; return t
def bounds(o): bpy.context.view_layer.update(); b=[Vector(v) for v in o.bound_box]; return min(v.x for v in b),max(v.x for v in b),min(v.y for v in b),max(v.y for v in b)
o=link(bpy.data.objects.new('m',tx('I',1,0,0))); b=bounds(o); K=HL/(b[3]-b[2]); bpy.data.objects.remove(o)
led,nt=mat('led'); x=nt.xyz(nt.new('ShaderNodeNewGeometry').outputs['Position'])[0]; w_=nt.new('ShaderNodeValue'); WV=w_
grad_=nt.ramp(nt.m('ADD',nt.m('MULTIPLY',x,1/136),.5,clamp=True),[(0,(.03,.26,1)),(1,(1,.05,.42)),(.5,(.26,.05,1))]); d=nt.m('SUBTRACT',anim(nt,'wave'),x); on=nt.m('DIVIDE',d,7,clamp=True); cr=nt.m('EXPONENT',nt.m('MULTIPLY',nt.m('ABSOLUTE',nt.m('DIVIDE',d,8)),-1))
e=nt.new('ShaderNodeEmission'); nt.put(e.inputs[0],nt.mixc(nt.m('MULTIPLY',cr,.6),grad_,(1,.95,1,1))); nt.put(e.inputs[1],nt.m('MULTIPLY_ADD',on,13,nt.m('MULTIPLY',cr,22))); nt.l.new(e.outputs[0],nt.new('ShaderNodeOutputMaterial').inputs[0])
fond,nt=mat('fond'); p=nt.new('ShaderNodeBsdfPrincipled'); p.inputs['Base Color'].default_value=(.012,.008,.006,1); p.inputs['Roughness'].default_value=.5; finish(fond,nt,p.outputs[0])
X=0; LET=[]
for c in 'UTOPIA':
    o=link(bpy.data.objects.new(c,tx(c,K,1.1,.0,-.35))); b=bounds(o); LET.append([c,o,X-b[0],b]); X+=b[1]-b[0]+3.4-(1.4 if c in'TP' else 0)
W=X-3.4; print('largeur',W); cells=[]; FRAME=[]
for c,o,dx,b in LET:
    M=Matrix.Translation((dx-W/2,0,Z0))@Matrix.Rotation(math.pi/2,4,'X'); o.matrix_world=M; o.data.materials.append(fond); o.location.y=.35
    # contour en laiton + filet lumineux derrière
    for nm,mt_,dep,y in (('cadre',laiton,.36,-.55),('filet',led,.17,-.98)):
        q=tx(c,K,0,dep); q.fill_mode='NONE'; q.materials.append(mt_); q.bevel_resolution=5; r=link(bpy.data.objects.new(nm,q)); r.matrix_world=M; r.location.y=y; FRAME.append(r)
    FRAME.append(o)
    # cases : là où la lettre est pleine
    me=bpy.data.meshes.new_from_object(o.evaluated_get(bpy.context.evaluated_depsgraph_get())); from mathutils.bvhtree import BVHTree
    bv=BVHTree.FromPolygons([v.co.copy() for v in me.vertices],[tuple(p.vertices) for p in me.polygons]); gx,gz=CW*1.03,CH*1.025
    ny=int(HL/gz); oy=(HL-ny*gz)/2
    def inside(px,py): return bv.ray_cast(Vector((px,py,50)),Vector((0,0,-1)))[0] is not None
    for r_ in range(ny):
        # chaque rangée est centrée dans les pleins de la lettre
        py=oy+(r_+.5)*gz; xs=[b[0]+k_*.12 for k_ in range(int((b[1]-b[0])/.12)+1)]; run=[]
        ok=[all(inside(px,py+s*CH*.44) for s in(-1,0,1)) for px in xs]
        for px,k_ in list(zip(xs,ok))+[(0,False)]:
            if k_: run.append(px)
            elif run:
                L=run[-1]-run[0]; n=int((L+.25)/gx)
                for q in range(n): cells.append(Vector((dx-W/2+run[0]+L/2+(q-(n-1)/2)*gx,-.95,Z0+py)))
                run=[]
print('films dans le mot',len(cells))
socle=bmesh.new(); box(socle,-W/2-5,W/2+5,-5,5,0,1.6); box(socle,-W/2-3,W/2+3,-3.4,3.4,1.6,3.2); box(socle,-W/2-2,W/2+2,-2.2,2.2,3.2,Z0-.1); box(socle,-W/2-5.05,W/2+5.05,-5.08,-5,1.2,1.4,1); FRAME.append(put(tomesh(socle,'socle',bois,laiton),Matrix()))
# ================= films qui volent
CUTS=[0,4.6,9.0,13.0,16.6]; HITT=22.6
CEL=[]
for i,P in enumerate(cells):
    r=random.Random(i); arr=17.0+5.0*((P.x+W/2)/W*.45+r.random()*.55)**.9
    if r.random()<.30: arr=0     # déjà en place quand on découvre le mot
    CEL.append((put(ONE[r.randrange(40)],Matrix.Translation(P)),P,arr,r.uniform(0,6.28),r.uniform(.7,1.3),r.uniform(-1,1),Euler((r.uniform(-9,9),r.uniform(-7,7),r.uniform(-9,9)))))
FLY=[]
for i in range(420):
    r=random.Random(900+i); FLY.append((put(ONE[(i*7+3)%40],Matrix()),r))
HERO=put(ONE[7],Matrix())
DUST=[]; dm,nt=mat('pous'); e=nt.new('ShaderNodeEmission'); e.inputs[0].default_value=(1,.72,.42,1); e.inputs[1].default_value=1.6; nt.l.new(e.outputs[0],nt.new('ShaderNodeOutputMaterial').inputs[0]); q=bmesh.new(); bmesh.ops.create_icosphere(q,subdivisions=1,radius=1); DM=tomesh(q,'pous',dm)
for i in range(170): o=put(DM,Matrix()); o.visible_shadow=o.visible_diffuse=o.visible_glossy=False; DUST.append((o,Vector((rnd.random(),rnd.random(),rnd.random())),rnd.uniform(.4,1)))
# ================= lumière
def light(kind,name,**k):
    d=bpy.data.lights.new(name,kind); [setattr(d,a,v) for a,v in k.items()]; return link(bpy.data.objects.new(name,d)),d
def aim(o,p): o.rotation_euler=(Vector(p)-o.location).to_track_quat('-Z','Y').to_euler()
WARM=(1,.66,.36)
for y in range(Y0,Y1+30,64):   # verrière au-dessus de l'allée
    o,d=light('AREA','v',shape='RECTANGLE',size=15,size_y=40,energy=26000,color=(1,.74,.48)); o.location=(0,y,104); aim(o,(0,y,0))
for sx in(-1,1):
    for y in range(Y0,Y1+1,48): o,d=light('AREA','l',shape='RECTANGLE',size=30,size_y=2,energy=3400,color=WARM); o.location=(sx*3,y,30); aim(o,(sx*AIS,y,14))
dome,dd=light('AREA','dome',shape='DISK',size=46,energy=110000,color=(1,.80,.58)); dome.location=(0,-26,128); aim(dome,(0,6,10))
face,fd=light('AREA','face',shape='RECTANGLE',size=90,size_y=16,energy=52000,color=(1,.82,.62)); face.location=(0,-92,62); aim(face,(0,0,24))
arr_,ad=light('AREA','contre',shape='RECTANGLE',size=120,size_y=12,energy=60000,color=(1,.55,.25)); arr_.location=(0,42,70); aim(arr_,(0,4,20))
macro,md=light('AREA','macro',shape='RECTANGLE',size=2.2,size_y=5,energy=0,color=(1,.90,.76))
wd=bpy.data.worlds.new('w'); S.world=wd; wd.use_nodes=True; wd.node_tree.nodes['Background'].inputs[0].default_value=(.012,.008,.006,1)
cam=bpy.data.cameras.new('c'); co=link(bpy.data.objects.new('c',cam)); S.camera=co; cam.sensor_fit='HORIZONTAL'; cam.clip_start=.02; cam.clip_end=3000; cam.dof.use_dof=True
GONE=Matrix.Translation((0,0,-900))
def M_(pos,rot): return Matrix.Translation(pos)@rot.to_matrix().to_4x4()
def pose(t):
    n=sum(t>=c for c in CUTS)-1; k=t-CUTS[n]; roll=0; air,airc=.0035,.9; lampv=14; film_=0; me_=0
    hero=GONE; fl=[GONE]*len(FLY)
    if n==0:    # tout près des tranches : la lumière glisse, un film s'éclaire et sort du rang
        q=k/4.6; y=-300+lerp(0,17,1-(1-q)**1.7); z=1.0+5*RH+1.1; pos=Vector((-AIS+lerp(3.1,6.0,ios(cl((k-2)/2.6))),y,z+lerp(-.35,.25,q))); tgt=Vector((-AIS+.1,y+lerp(3.6,1.6,ios(q)),z)); lens=38; foc=(tgt-pos).length; fst=.30; me_=260
        out=ios(cl((k-2.7)/1.5)); hy=-300+17.6; hero=M_(Vector((-AIS+.75+lerp(-1.2,2.5,out),hy,z+.12*out)),Euler((0,0,math.radians(lerp(0,82,ios(cl((k-3.1)/1.4)))))))
        macro.location=(-AIS+4.6,y+5.5,z+3.4); aim(macro,(-AIS,y+2.4,z)); foc=lerp(foc,(Vector((-AIS+2.4,hy,z))-pos).length,ios(cl((k-2.8)/1))); tgt=tgt.lerp(Vector((-AIS+1.6,hy,z)),ios(cl((k-2.6)/1.4)))
    elif n==1:  # l'allée à toute vitesse, les films jaillissent des deux côtés
        q=k/4.4; y=lerp(-405,-95,q**1.25); pos=Vector((lerp(-5,3,ios(q)),y,lerp(9,27,ios(q)))); tgt=pos+Vector((lerp(.10,-.05,q),1,lerp(.12,-.03,q))); lens=20; roll=lerp(-13,9,ios(q)); foc=30; fst=.6; air=.0042
        for i,(o,r) in enumerate(FLY):
            r=random.Random(900+i); sd=r.choice((-1,1)); yy=lerp(-395,-10,(i+.5)/len(FLY)); lead=y+r.uniform(26,62); a=(lead-yy)/r.uniform(34,60); a=max(0,a)
            if a<=0: continue
            zz=r.uniform(4,58); e=1-math.exp(-a*2.0); px=sd*(AIS+.4)*(1-e)+sd*r.uniform(4.0,13)*e; py=yy+max(0,a)**1.3*r.uniform(18,44); pz=zz+math.sin(a*3+i)*2.2+a*r.uniform(-2,7)
            fl[i]=M_(Vector((px,py,pz)),Euler((a*r.uniform(-2.2,2.2),a*r.uniform(-1.6,1.6),math.radians(-90*sd)*(1-e)+e*r.uniform(-.7,.7)+a*r.uniform(-1.4,1.4))))
    elif n==2:  # au cœur de la tornade de films, vers la verrière
        q=k/4.0; pos=Vector((0,-34,lerp(5,16,q))); ta=lerp(.9,2.6,ios(q)); tgt=pos+Vector((math.cos(ta),math.sin(ta),lerp(.75,2.3,ios(q)))); lens=18; roll=lerp(-10,16,q); foc=16; fst=.25; air=.003
        for i,(o,r) in enumerate(FLY):
            r=random.Random(300+i); h=(r.random()*150+k*r.uniform(16,26))%150; R=(r.random()**.6)*22+4.2; a=r.uniform(0,6.28)+k*(1.5+9/R)+h*.05
            fl[i]=M_(Vector((R*math.cos(a),-34+R*math.sin(a),h)),Euler((r.uniform(-.7,.7)+k*r.uniform(-1.3,1.3),r.uniform(-.6,.6)+.35,a+math.pi/2+r.uniform(-.8,.8)+k*r.uniform(-.8,.8))))
    elif n==3:  # tout près d'une lettre : les films se rangent, clac, clac
        q=k/3.6; ox=LET[2][2]-W/2; pos=Vector((ox+lerp(3,17,ios(q)),lerp(-9.5,-13.5,q),lerp(31,37,q))); tgt=Vector((ox+lerp(10,18,q),0,lerp(35,38,q))); lens=27; roll=lerp(7,-5,q); foc=(tgt-pos).length*.97; fst=.18; air=.002
    else:       # le grand recul
        q=1-(1-cl(k/6.4))**2.7; d=lerp(30,(258 if DEBOUT else 156),q)+k*.55; pos=Vector((lerp(-26,0,q),-d,lerp(38,27,q))); tgt=Vector((lerp(-14,0,q),0,lerp(34,(28 if DEBOUT else 27.5),q))); lens=lerp(24,33,q); roll=lerp(-6,0,q); foc=d; fst=1.2; air=lerp(.002,.0026,q); airc=.8
        for i,(o,r) in enumerate(FLY):      # quelques films encore en l'air autour
            r=random.Random(500+i); 
            if i>120: continue
            a=r.uniform(0,6.28)+t*r.uniform(.12,.3)*r.choice((-1,1)); R=r.uniform(60,104); h=r.uniform(34,98); fl[i]=M_(Vector((R*math.cos(a)*.95,14+abs(math.sin(a))*R*.45,h+math.sin(t*.7+i)*2)),Euler((t*r.uniform(-.7,.7),t*r.uniform(-.7,.7),r.uniform(0,6)+t*r.uniform(-.8,.8))))
    HERO.matrix_world=hero; HERO.color=(ios(cl((k-1.9)/1.0))*1.0 if n==0 else 0,0,0,1)
    for (o,_),M in zip(FLY,fl): o.color=({1:.25,2:.55}.get(n,.12),0,0,1); o.matrix_world=M; o.hide_render=M is GONE
    HERO.hide_render=hero is GONE
    show=n>=3
    for o in ALLEE: o.hide_render=n>=3
    for o in DOME: o.hide_render=n<2
    for o in FRAME: o.hide_render=not show
    for o,P,ar,ph,sp,sd,eu in CEL:
        o.hide_render=not show
        if not show: continue
        a_=ar if n==4 else (0 if ar==0 else CUTS[3]+.1+3.2*((ar-17)/5)**.8*sp)
        w=0 if a_==0 else max(0,a_-t)
        if w>3.2: o.hide_render=True; continue
        if w<=0:
            z=max(0,1-(t-a_)/.22) if a_ else 0; o.matrix_world=Matrix.Translation(P+Vector((0,.10*math.sin(z*math.pi),0))); g_=cl((lerp(-W/2-40,W/2+60,seg(t,HITT-.15,HITT+1.5,ios))-P.x)/9) if n==4 else 0; o.color=(z*z*.5+.80*g_,0,0,1)
        else:
            u=w/3.2; e=u**1.45; sw=Vector((math.cos(ph+u*4)*26*sd,-46-16*abs(math.sin(ph)),30*math.sin(ph)+18)); sm=min(1,u*3.0); o.matrix_world=M_(P+sw*e+Vector((0,-1.6*min(1,u*14),0)),Euler((eu.x*e,eu.y*e,eu.z*e))); o.color=(0,0,0,1)
    f=tgt-pos; box_=Vector((9,14,7)) if n==0 else Vector((60,70,46))
    for o,v,s in DUST:
        ax=f.normalized()*(box_.y*.52); p_=pos+ax+Vector(((v.x-.5)*box_.x,(v.y-.5)*box_.y,(v.z-.5)*box_.z))+Vector((math.sin(t*.3+v.x*9),math.cos(t*.25+v.y*9),math.sin(t*.2+v.z*9)))*(.15 if n==0 else .8); o.matrix_world=Matrix.LocRotScale(p_,None,Vector((1,1,1))*s*(.006 if n==0 else .030))
    co.location=pos; e=(tgt-pos).to_track_quat('-Z','Y').to_euler(); co.rotation_euler=e; co.rotation_euler.rotate_axis('Z',math.radians(roll)); cam.lens=lens; cam.dof.focus_distance=foc; cam.dof.aperture_fstop=fst
    md.energy=me_; dim=seg(t,HITT-.9,HITT+.5) if n==4 else 0
    fd.energy=lerp(52000,30000,dim); dd.energy=lerp(110000,34000,dim); ad.energy=lerp(60000,16000,dim)
    for a,v in dict(air=air+(.0022*dim),airc=airc*(1-.62*dim),lamp=lampv*(1-.35*dim),film=1.0,wave=lerp(-W/2-40,W/2+60,seg(t,HITT-.15,HITT+1.5,ios)) if n==4 else -9999).items(): setv(a,v)
src2=src[src.index("S.render.engine='CYCLES'"):]; exec(src2)
