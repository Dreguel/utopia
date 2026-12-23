import bpy, bmesh, math, random, sys, os
from mathutils import Vector
HERE=os.path.dirname(os.path.abspath(__file__)); FONT=HERE+'/Anton-Regular.ttf'
FPS=24; DEBOUT='debout' in sys.argv
def lerp(a,b,k): return a+(b-a)*k
def cl(x): return max(0.,min(1.,x))
def ios(x): return -(math.cos(math.pi*x)-1)/2
def out3(x): return 1-(1-x)**3
def seg(t,a,b,f=ios): return f(cl((t-a)/(b-a)))
bpy.ops.wm.read_factory_settings(use_empty=True); S=bpy.context.scene
def link(o): S.collection.objects.link(o); return o
rnd=random.Random(11)
# ================= outils de nœuds
class N:
    def __init__(s,tree): s.t=tree; s.n=tree.nodes; s.l=tree.links
    def new(s,k,**p):
        q=s.n.new(k)
        for a,v in p.items(): setattr(q,a,v)
        return q
    def put(s,sock,v):
        if isinstance(v,bpy.types.NodeSocket): s.l.new(v,sock)
        elif v is not None: sock.default_value=v
    def m(s,op,a,b=None,c=None,clamp=False):
        q=s.new('ShaderNodeMath',operation=op,use_clamp=clamp)
        for i,v in enumerate((a,b,c)): s.put(q.inputs[i],v) if v is not None else None
        return q.outputs[0]
    def v(s,op,a,b=None,scale=None):
        q=s.new('ShaderNodeVectorMath',operation=op); s.put(q.inputs[0],a)
        if b is not None: s.put(q.inputs[1],b)
        if scale is not None: s.put(q.inputs['Scale'],scale)
        return q.outputs['Value'] if op in('LENGTH','DOT_PRODUCT','DISTANCE') else q.outputs[0]
    def xyz(s,v): q=s.new('ShaderNodeSeparateXYZ'); s.put(q.inputs[0],v); return q.outputs
    def comb(s,x,y,z):
        q=s.new('ShaderNodeCombineXYZ'); [s.put(q.inputs[i],k) for i,k in enumerate((x,y,z))]; return q.outputs[0]
    def noise(s,vec,sc,det=4,ro=.5,dim='3D',w=None):
        q=s.new('ShaderNodeTexNoise',noise_dimensions=dim); s.put(q.inputs['Vector'],vec); q.inputs['Scale'].default_value=sc; q.inputs['Detail'].default_value=det; q.inputs['Roughness'].default_value=ro
        if w is not None: s.put(q.inputs['W'],w)
        return q.outputs[0]
    def white(s,vec): q=s.new('ShaderNodeTexWhiteNoise',noise_dimensions='3D'); s.put(q.inputs['Vector'],vec); return q.outputs
    def mixc(s,f,a,b,mode='MIX'):
        q=s.new('ShaderNodeMix',data_type='RGBA',blend_type=mode); s.put(q.inputs[0],f); s.put(q.inputs[6],a); s.put(q.inputs[7],b); return q.outputs[2]
    def ramp(s,f,stops):
        q=s.new('ShaderNodeValToRGB'); e=q.color_ramp.elements; s.put(q.inputs[0],f)
        for i,(p,c) in enumerate(stops):
            x=e[i] if i<2 else e.new(p); x.position=p; x.color=(*c,1)
        return q.outputs[0]
# ================= réglages animés : un seul nœud Valeur par grandeur et par matière
ANIM={}
def anim(nt,name):
    q=nt.new('ShaderNodeValue'); ANIM.setdefault(name,[]).append(q.outputs[0]); return q.outputs[0]
def setv(name,v):
    for s in ANIM.get(name,[]): s.default_value=v
# ================= brume en altitude, calculée dans chaque matière (nette et sans bruit)
def fogged(mat,nt,shader):
    g=nt.new('ShaderNodeNewGeometry').outputs['Position']; cam=nt.comb(anim(nt,'cx'),anim(nt,'cy'),anim(nt,'cz'))
    d=nt.v('SUBTRACT',g,cam); L=nt.v('LENGTH',d); dz=nt.xyz(d)[2]; Hs=26.0
    u=nt.m('DIVIDE',dz,Hs); u=nt.m('ADD',u,.0007)
    k=nt.m('DIVIDE',nt.m('SUBTRACT',1,nt.m('EXPONENT',nt.m('MULTIPLY',u,-1))),u)
    base=nt.m('EXPONENT',nt.m('DIVIDE',nt.m('MULTIPLY',anim(nt,'cz'),-1),Hs))
    pat=nt.noise(nt.v('MULTIPLY',g,(.010,.010,.028)),1,4,.55,'4D',anim(nt,'drift'))
    pat=nt.m('MULTIPLY_ADD',nt.m('POWER',pat,2.4),4.2,.18)
    od=nt.m('MULTIPLY',nt.m('MULTIPLY',nt.m('MULTIPLY',k,base),L),nt.m('MULTIPLY',pat,anim(nt,'fog')))
    od=nt.m('ADD',od,nt.m('MULTIPLY',L,anim(nt,'haze')))
    f=nt.m('SUBTRACT',1,nt.m('EXPONENT',nt.m('MULTIPLY',od,-1)))
    sun=nt.v('DOT_PRODUCT',nt.v('NORMALIZE',d),nt.comb(anim(nt,'sx'),anim(nt,'sy'),anim(nt,'sz')))
    s1=nt.m('POWER',nt.m('MAXIMUM',sun,0),7); s2=nt.m('POWER',nt.m('MAXIMUM',sun,0),60)
    col=nt.mixc(nt.m('MULTIPLY',s1,anim(nt,'warm'),clamp=True),(.045,.055,.105,1),(1.0,.42,.20,1))
    em=nt.new('ShaderNodeEmission'); nt.put(em.inputs[0],col); nt.put(em.inputs[1],nt.m('MULTIPLY',anim(nt,'amb'),nt.m('MULTIPLY_ADD',s2,1.6,nt.m('MULTIPLY_ADD',s1,1.2,1))))
    mx=nt.new('ShaderNodeMixShader'); nt.put(mx.inputs[0],f); nt.l.new(shader,mx.inputs[1]); nt.l.new(em.outputs[0],mx.inputs[2])
    # reflets et lumière indirecte : sans brume (plus rapide)
    lp=nt.new('ShaderNodeLightPath'); m2=nt.new('ShaderNodeMixShader'); nt.l.new(lp.outputs['Is Camera Ray'],m2.inputs[0]); nt.l.new(shader,m2.inputs[1]); nt.l.new(mx.outputs[0],m2.inputs[2])
    o=nt.new('ShaderNodeOutputMaterial'); nt.l.new(m2.outputs[0],o.inputs[0])
def mat(name):
    m=bpy.data.materials.new(name); m.use_nodes=True; m.node_tree.nodes.clear(); return m,N(m.node_tree)
# ================= façades
def facade(name,floor,bay,letter=False):
    m,nt=mat(name); geo=nt.new('ShaderNodeNewGeometry'); pos=nt.xyz(geo.outputs['Position']); nor=nt.xyz(geo.outputs['True Normal'])
    isl=geo.outputs['Random Per Island'] if not letter else 0.37
    onx=nt.m('GREATER_THAN',nt.m('ABSOLUTE',nor[0]),.6); wall=nt.m('LESS_THAN',nt.m('ABSOLUTE',nor[2]),.5)
    u=nt.m('ADD',nt.m('MULTIPLY',pos[1],onx),nt.m('MULTIPLY',pos[0],nt.m('SUBTRACT',1,onx)))
    U=nt.m('DIVIDE',u,bay); V=nt.m('DIVIDE',pos[2],floor)
    fu,fv=nt.m('FRACT',U),nt.m('FRACT',V); iu,iv=nt.m('FLOOR',U),nt.m('FLOOR',V)
    # vitre = centre de la case ; montants verticaux et bandeaux d'étage en métal
    inx=nt.m('MULTIPLY',nt.m('GREATER_THAN',fu,.09),nt.m('LESS_THAN',fu,.91)); inz=nt.m('MULTIPLY',nt.m('GREATER_THAN',fv,.20),nt.m('LESS_THAN',fv,.93))
    glass=nt.m('MULTIPLY',nt.m('MULTIPLY',inx,inz),wall)
    r=nt.white(nt.comb(iu,iv,nt.m('ADD',nt.m('MULTIPLY',isl,97),nt.m('MULTIPLY',onx,13)))); r1=r[0]; rc=nt.xyz(r[1])
    # des étages entiers allumés, d'autres éteints
    fl=nt.white(nt.comb(nt.m('FLOOR',nt.m('DIVIDE',iu,7)),iv,nt.m('MULTIPLY',isl,31)))[0]
    lit=nt.m('LESS_THAN',r1,nt.m('MULTIPLY',nt.m('POWER',fl,1.6),anim(nt,'lit')))
    # l'intérieur : plafond plus clair, meubles sombres
    room=nt.m('MULTIPLY_ADD',nt.noise(nt.comb(nt.m('MULTIPLY',U,2.7),nt.m('MULTIPLY',V,2.2),nt.m('MULTIPLY',r1,40)),1.6,2),1.3,.05); room=nt.m('MULTIPLY',room,nt.m('MULTIPLY_ADD',fv,1.3,.15))
    warm=nt.ramp(rc[1],[(0,(1,.50,.20)),(1,(.65,.80,1)),(.45,(1,.66,.36)),(.8,(1,.86,.70))])
    e=nt.m('MULTIPLY',nt.m('MULTIPLY',nt.m('MULTIPLY',lit,glass),room),nt.m('MULTIPLY',nt.m('MULTIPLY_ADD',rc[2],1.4,.3),anim(nt,'win')))
    em=nt.new('ShaderNodeEmission'); nt.put(em.inputs[0],warm); nt.put(em.inputs[1],e); emi=em.outputs[0]
    if letter:
        # embrasement final : une vague court de U à A et allume toutes les vitres aux couleurs d'UTOPIA
        g=nt.ramp(nt.m('MULTIPLY_ADD',pos[0],1/W,.5,clamp=True),[(0,(.03,.26,1)),(1,(1,.05,.42)),(.5,(.26,.05,1))])
        front=nt.m('MULTIPLY_ADD',pos[2],.35,nt.m('MULTIPLY_ADD',r1,16,pos[0]))
        wv=nt.m('SUBTRACT',anim(nt,'wave'),front); on=nt.m('DIVIDE',wv,14,clamp=True); crest=nt.m('EXPONENT',nt.m('MULTIPLY',nt.m('ABSOLUTE',nt.m('DIVIDE',wv,16)),-1))
        facing=nt.m('LESS_THAN',nor[1],-.5)
        ge=nt.m('MULTIPLY',nt.m('MULTIPLY',glass,nt.m('MULTIPLY_ADD',facing,.8,.2)),nt.m('MULTIPLY_ADD',on,nt.m('MULTIPLY_ADD',rc[0],1.3,1.5),nt.m('MULTIPLY',crest,5)))
        e2=nt.new('ShaderNodeEmission'); nt.put(e2.inputs[0],nt.mixc(nt.m('MULTIPLY',crest,.5),g,(1,.9,1,1))); nt.put(e2.inputs[1],nt.m('MULTIPLY',ge,anim(nt,'glow')))
        ad=nt.new('ShaderNodeAddShader'); nt.l.new(emi,ad.inputs[0]); nt.l.new(e2.outputs[0],ad.inputs[1]); emi=ad.outputs[0]
    # verre : reflète le ciel, chaque panneau très légèrement de travers
    bump=nt.new('ShaderNodeBump'); bump.inputs['Strength'].default_value=.9; bump.inputs['Distance'].default_value=.12; nt.put(bump.inputs['Height'],nt.m('SUBTRACT',1,glass))
    tilt=nt.v('SCALE',nt.v('SUBTRACT',r[1],(.5,.5,.5)),scale=.022); nrm=nt.v('NORMALIZE',nt.v('ADD',bump.outputs[0],tilt))
    tone=nt.m('MULTIPLY_ADD',isl,.10,.05) if not letter else .10
    stone=nt.mixc(nt.noise(geo.outputs['Position'],.35,6,.6),(.05,.052,.06,1),(.16,.16,.175,1))
    p=nt.new('ShaderNodeBsdfPrincipled'); nt.put(p.inputs['Base Color'],nt.mixc(glass,stone if not letter else (.42,.43,.47,1),(.035,.045,.06,1)))
    nt.put(p.inputs['Metallic'],nt.m('MULTIPLY',nt.m('SUBTRACT',1,glass),.9) if letter else 0.0)
    nt.put(p.inputs['Roughness'],nt.m('MULTIPLY_ADD',glass,-.36 if letter else -.5,.40 if letter else .58)); p.inputs['Specular IOR Level'].default_value=.9; nt.put(p.inputs['Normal'],nrm)
    a=nt.new('ShaderNodeAddShader'); nt.l.new(p.outputs[0],a.inputs[0]); nt.l.new(emi,a.inputs[1]); fogged(m,nt,a.outputs[0]); return m
# ================= les six tours-lettres
H=100.0; DEPTH=26.0; GAP=7.0
f=bpy.data.fonts.load(FONT)
def letter(c):
    t=bpy.data.curves.new(c,'FONT'); t.font=f; t.body=c; t.size=1; t.resolution_u=20; o=link(bpy.data.objects.new(c,t)); bpy.context.view_layer.update()
    bb=[Vector(v) for v in o.bound_box]; return o,t,min(v.x for v in bb),max(v.x for v in bb),min(v.y for v in bb),max(v.y for v in bb)
tmp=letter('I'); K=H/(tmp[5]-tmp[4]); bpy.data.objects.remove(tmp[0])
LET=[]; x=0
for c in 'UTOPIA':
    o,t,x0,x1,y0,y1=letter(c); t.size=K; t.extrude=DEPTH/2; t.bevel_depth=.35; t.bevel_resolution=1; w=(x1-x0)*K; LET.append([o,x-x0*K,w,x]); x+=w+GAP-(3.5 if c in 'P' else 0)-(2 if c=='T' else 0)
W=x-GAP
for L in LET: L[0].location=(L[1]-W/2,0,.0); L[0].rotation_euler=(math.pi/2,0,0); L[3]+=L[2]/2-W/2
mL=facade('lettre',1.3,.72,True)
for L in LET: L[0].data.materials.append(mL)
OX=LET[2][3]; print('largeur',W,'centre O',OX)
# ================= la ville
mats=[facade('tour%d'%i,fl,b) for i,(fl,b) in enumerate([(1.5,1.1),(1.25,.8),(1.8,2.2),(1.35,.55)])]
roof,nt=mat('toit'); p=nt.new('ShaderNodeBsdfPrincipled'); p.inputs['Base Color'].default_value=(.05,.05,.055,1); p.inputs['Roughness'].default_value=.8; fogged(roof,nt,p.outputs[0])
red,nt=mat('feu'); e=nt.new('ShaderNodeEmission'); e.inputs[0].default_value=(1,.05,.02,1); nt.put(e.inputs[1],anim(nt,'blink')); fogged(red,nt,e.outputs[0])
bms=[bmesh.new() for _ in range(6)]
def box(b,cx,cy,z0,w,d,h,rot=0):
    c,s=math.cos(rot),math.sin(rot); vs=[]
    for z in (z0,z0+h):
        for sx,sy in ((-1,-1),(1,-1),(1,1),(-1,1)):
            a,q=sx*w/2,sy*d/2; vs.append(b.verts.new((cx+a*c-q*s,cy+a*s+q*c,z)))
    for q in ((4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)): b.faces.new([vs[i] for i in q])
PIT=24.0; ROAD=7.0
def tower(cx,cy,w,d,h):
    k=rnd.randrange(4); b=bms[k]; z=0; tiers=1 if h<18 else rnd.choice((1,2,2,3)); 
    if rnd.random()<.5: box(b,cx,cy,0,w,d,min(6,h*.3)); w*=.86; d*=.86
    for i in range(tiers):
        hh=h*(.62 if tiers>1 and i==0 else .24 if i==1 else .14) if tiers>1 else h
        box(b,cx,cy,z,w,d,hh); z+=hh; box(bms[4],cx,cy,z,w*1.012,d*1.012,.35)
        if i<tiers-1: w*=rnd.uniform(.66,.84); d*=rnd.uniform(.66,.84)
    for _ in range(rnd.randint(2,5)): box(bms[4],cx+rnd.uniform(-.3,.3)*w,cy+rnd.uniform(-.3,.3)*d,z,rnd.uniform(.08,.28)*w,rnd.uniform(.08,.28)*d,rnd.uniform(.6,2.2))
    if h>42 and rnd.random()<.6:
        a=rnd.uniform(6,18); box(bms[4],cx,cy,z,.5,.5,a*.6); box(bms[4],cx,cy,z+a*.6,.22,.22,a*.4); box(bms[5],cx,cy,z+a,.5,.5,.5)
AV=PIT*7  # avenue du deuxième plan
for i in range(-27,28):
    for j in range(-1,38):
        cx,cy=(i+.5)*PIT,34+j*PIT
        if cy<30 and abs(cx)<W/2+14: continue
        r=math.hypot(cx/420,(cy-150)/520); 
        if r>1.15: continue
        core=math.exp(-((abs(cx)-150)/110)**2-((cy-190)/190)**2); lim=34 if abs(cx)<W/2+10 and cy<140 else 200
        for sx,sy,sw in ([(0,0,1)] if rnd.random()<.45 else [(-.25,-.25,.46),(.25,-.25,.46),(-.25,.25,.46),(.25,.25,.46)]):
            h=(7+rnd.expovariate(1/9)+core*rnd.uniform(14,74))*(1.0 if sw==1 else .72); h=min(h,lim*rnd.uniform(.6,1))
            s=(PIT-ROAD)*sw; tower(cx+sx*(PIT-ROAD),cy+sy*(PIT-ROAD),s*rnd.uniform(.82,1),s*rnd.uniform(.82,1),h)
# front de mer : petits immeubles bas devant les lettres
for i in range(-34,35):
    if rnd.random()<.8: tower(i*9.2+rnd.uniform(-1,1),-24-rnd.uniform(0,5),rnd.uniform(4,7),rnd.uniform(4,6.5),rnd.uniform(2.5,8))
# toits des lettres : machines, coursives, héliport, antennes
TOP=[bmesh.new(),bmesh.new()]
def toit(cx,w,dense=1.0):
    d=DEPTH-2.5; box(TOP[0],cx,-d/2,H,w,.35,1.1); box(TOP[0],cx,d/2,H,w,.35,1.1); box(TOP[0],cx-w/2,0,H,.35,d,1.1); box(TOP[0],cx+w/2,0,H,.35,d,1.1)
    box(TOP[0],cx+rnd.uniform(-.2,.2)*w,rnd.uniform(-3,5),H,min(w*.45,12),8,4.2); box(TOP[0],cx+rnd.uniform(-.1,.1)*w,2,H+4.2,min(w*.25,6),4,1.8)
    for _ in range(int(w*2.2*dense)):
        a,b_=rnd.uniform(-.46,.46)*w,rnd.uniform(-.44,.44)*d; q=rnd.uniform(.7,2.6); box(TOP[0],cx+a,b_,H,q,q*rnd.uniform(.5,1.6),rnd.uniform(.5,1.7))
    for _ in range(5): box(TOP[0],cx+rnd.uniform(-.4,.4)*w,rnd.uniform(-.4,.4)*d,H+.25,rnd.uniform(.25,.5)*w,.35,.35)
    ax,ay=cx+rnd.uniform(-.3,.3)*w,rnd.uniform(0,7); ah=rnd.uniform(9,17); box(TOP[0],ax,ay,H,.55,.55,ah*.6); box(TOP[0],ax,ay,H+ah*.6,.22,.22,ah*.4); box(TOP[1],ax,ay,H+ah,.5,.5,.5)
    for sx in(-1,1): box(TOP[1],cx+sx*(w/2-.4),-d/2+.3,H+1.1,.3,.3,.3)
for (o_,_,w,cx),c in zip(LET,'UTOPIA'):
    if c=='U': toit(cx-w/2+w*.17,w*.29); toit(cx+w/2-w*.17,w*.29)
    elif c in 'TI': toit(cx,w*.94)
    elif c=='P': toit(cx-w*.17,w*.55)
    elif c=='A': toit(cx,w*.40)
TOPO=[]
for b,m_ in zip(TOP,(roof,red)):
    me=bpy.data.meshes.new('toits'); b.to_mesh(me); b.free(); me.materials.append(m_); TOPO.append(link(bpy.data.objects.new('toits',me)))
for b,m_ in zip(bms,mats+[roof,red]):
    me=bpy.data.meshes.new('ville'); b.to_mesh(me); b.free(); me.materials.append(m_); link(bpy.data.objects.new('ville',me))
# ================= sol : avenues et circulation
g,nt=mat('sol'); geo=nt.new('ShaderNodeNewGeometry'); pos=nt.xyz(geo.outputs['Position'])
def street(a,along,seed):
    c=nt.m('SUBTRACT',nt.m('FRACT',nt.m('ADD',nt.m('DIVIDE',a,PIT),.5)),.5); c=nt.m('MULTIPLY',c,PIT); idx=nt.m('FLOOR',nt.m('ADD',nt.m('DIVIDE',a,PIT),.5)); tot=None
    for off,sp,col in ((-1.5,-1,(1,.10,.04,1)),(-.7,-1.15,(1,.10,.04,1)),(.7,1.1,(1,.80,.55,1)),(1.5,1,(1,.80,.55,1))):
        ln=nt.m('LESS_THAN',nt.m('ABSOLUTE',nt.m('SUBTRACT',c,off)),.16)
        s=nt.m('ADD',nt.m('DIVIDE',along,2.6),nt.m('MULTIPLY',anim(nt,'time'),sp*5)); s=nt.m('ADD',s,nt.m('MULTIPLY',idx,7.31+off))
        r=nt.white(nt.comb(nt.m('FLOOR',s),idx,seed+off))[0]; car=nt.m('MULTIPLY',nt.m('LESS_THAN',r,.42),nt.m('LESS_THAN',nt.m('FRACT',s),.34)); k=nt.v('SCALE',col[:3],scale=nt.m('MULTIPLY',ln,car)); tot=k if tot is None else nt.v('ADD',tot,k)
    return tot
tr=nt.v('ADD',street(pos[0],pos[1],3.),street(nt.m('SUBTRACT',pos[1],34-PIT/2),pos[0],9.))
lamps=nt.m('MULTIPLY',nt.m('LESS_THAN',nt.v('LENGTH',nt.v('SUBTRACT',nt.v('FRACTION',nt.v('SCALE',geo.outputs['Position'],scale=1/6.)),(.5,.5,0))),.05),.6)
em=nt.new('ShaderNodeEmission'); nt.put(em.inputs[0],nt.v('ADD',nt.v('SCALE',tr,scale=22),nt.v('SCALE',(1,.62,.30),scale=nt.m('MULTIPLY',lamps,14)))); nt.put(em.inputs[1],anim(nt,'cars'))
p=nt.new('ShaderNodeBsdfPrincipled'); p.inputs['Base Color'].default_value=(.02,.021,.024,1); nt.put(p.inputs['Roughness'],nt.m('MULTIPLY_ADD',nt.noise(geo.outputs['Position'],.25,4),.5,.05))
a=nt.new('ShaderNodeAddShader'); nt.l.new(p.outputs[0],a.inputs[0]); nt.l.new(em.outputs[0],a.inputs[1]); fogged(g,nt,a.outputs[0])
def plane(x0,x1,y0,y1,z,m_):
    me=bpy.data.meshes.new('p'); me.from_pydata([(x0,y0,z),(x1,y0,z),(x1,y1,z),(x0,y1,z)],[],[(0,1,2,3)]); me.materials.append(m_); return link(bpy.data.objects.new('p',me))
plane(-520,520,-32,820,0,g); quay=bmesh.new(); box(quay,0,-32,-2.2,1040,1.2,2.6); me=bpy.data.meshes.new('q'); quay.to_mesh(me); me.materials.append(roof); link(bpy.data.objects.new('q',me))
# ================= eau
w_,nt=mat('eau'); P=nt.new('ShaderNodeNewGeometry').outputs['Position']; T=anim(nt,'time')
a1=nt.noise(nt.v('MULTIPLY',P,(.05,.11,0)),1,3,.5,'4D',nt.m('MULTIPLY',T,.35)); a2=nt.noise(nt.v('MULTIPLY',P,(.35,.75,0)),1,5,.6,'4D',nt.m('MULTIPLY',T,.8)); a3=nt.noise(nt.v('MULTIPLY',P,(2.2,4.0,0)),1,3,.6,'4D',nt.m('MULTIPLY',T,1.5))
bp=nt.new('ShaderNodeBump'); bp.inputs['Strength'].default_value=.55; bp.inputs['Distance'].default_value=1; nt.put(bp.inputs['Height'],nt.m('MULTIPLY_ADD',a1,.9,nt.m('MULTIPLY_ADD',a2,.24,nt.m('MULTIPLY',a3,.035))))
p=nt.new('ShaderNodeBsdfPrincipled'); p.inputs['Base Color'].default_value=(.006,.012,.020,1); p.inputs['Roughness'].default_value=.06; p.inputs['IOR'].default_value=1.33; nt.put(p.inputs['Normal'],bp.outputs[0]); fogged(w_,nt,p.outputs[0])
plane(-6000,6000,-6000,9000,-1.6,w_)
# ================= ciel : atmosphère physique + nuages d'altitude éclairés par en dessous
wd=bpy.data.worlds.new('w'); S.world=wd; wd.use_nodes=True; wd.node_tree.nodes.clear(); nt=N(wd.node_tree)
sky=nt.new('ShaderNodeTexSky'); print([e.identifier for e in sky.bl_rna.properties['sky_type'].enum_items]); sky.sky_type='MULTIPLE_SCATTERING'; sky.sun_disc=False; sky.sun_intensity=.35; sky.sun_size=math.radians(.9); sky.altitude=60; sky.air_density=1.2; sky.aerosol_density=1.8; sky.ozone_density=1.6
dr=nt.new('ShaderNodeTexCoord').outputs['Generated']; dd=nt.v('NORMALIZE',dr); q=nt.xyz(dd); up=nt.m('MAXIMUM',q[2],.012)
pl=nt.comb(nt.m('DIVIDE',q[0],nt.m('ADD',up,.05)),nt.m('DIVIDE',q[1],nt.m('ADD',up,.05)),0)
c1=nt.noise(nt.v('MULTIPLY',pl,(.55,1.1,1)),1,9,.60,'4D',nt.m('MULTIPLY',anim(nt,'time'),.012)); c2=nt.noise(nt.v('MULTIPLY',pl,(1.7,4.6,1)),1,7,.62)
cov=nt.m('MULTIPLY',nt.m('SUBTRACT',nt.m('MULTIPLY_ADD',c2,.35,c1),.62),4.2,clamp=True); cov=nt.m('MULTIPLY',cov,nt.m('MULTIPLY',nt.m('SUBTRACT',q[2],.015),9,clamp=True))
sd=nt.m('MAXIMUM',nt.v('DOT_PRODUCT',dd,nt.comb(anim(nt,'sx'),anim(nt,'sy'),anim(nt,'sz'))),0)
cc=nt.mixc(nt.m('POWER',sd,2.2),(.10,.085,.17,1),(2.2,.70,.38,1)); cc=nt.mixc(nt.m('POWER',sd,14),cc,(5.5,2.5,1.2,1))
skc=nt.v('SCALE',sky.outputs[0],scale=anim(nt,'sky')); cl_=nt.v('SCALE',cc,scale=anim(nt,'cloud'))
dot=nt.v('DOT_PRODUCT',dd,nt.comb(anim(nt,'sx'),anim(nt,'sy'),anim(nt,'sz')))
disc=nt.m('MULTIPLY',nt.m('SUBTRACT',dot,.99993),22000,clamp=True); halo=nt.m('POWER',nt.m('MAXIMUM',dot,0),900)
soleil=nt.v('SCALE',(1,.55,.26),scale=nt.m('MULTIPLY',nt.m('MULTIPLY_ADD',disc,26,nt.m('MULTIPLY',halo,1.1)),anim(nt,'disc')))
bg=nt.new('ShaderNodeBackground'); nt.put(bg.inputs[0],nt.v('ADD',nt.mixc(nt.m('MULTIPLY',cov,.85),skc,cl_),soleil)); o=nt.new('ShaderNodeOutputWorld'); nt.l.new(bg.outputs[0],o.inputs[0])
# soleil propre (le disque du ciel est très bruité)
sl=bpy.data.lights.new('sun','SUN'); sl.angle=math.radians(.8); so=link(bpy.data.objects.new('sun',sl))
# ================= caméra et plans
cam=bpy.data.cameras.new('c'); co=link(bpy.data.objects.new('c',cam)); S.camera=co; cam.sensor_fit='HORIZONTAL'; cam.clip_end=20000; cam.clip_start=.05; cam.dof.use_dof=True
CUTS=[0,5.0,9.4,13.4,17.2]; END=27.0
def pose(t):
    n=sum(t>=c for c in CUTS)-1; k=t-CUTS[n]; fs=8; roll=0
    if n==0:      # au ras de l'eau, vers la ville
        q=k/5.0; pos=Vector((lerp(-60,-20,q),lerp(-560,-330,q**1.15),lerp(3.2,7.5,q))); tg=Vector((-5,60,lerp(34,30,q))); lens=30; el=-1.6; foc=250; fog,haze,lit,win,sky_,amb,warm=.0045,.0007,.62,2.6,.34,.13,.8
    elif n==1:    # entre les tours, vers le soleil
        q=k/4.4; y=lerp(70,215,q); pos=Vector((AV+lerp(-1.6,1.2,ios(q)),y,lerp(9,20,q**1.4))); tg=pos+Vector((lerp(-.05,.05,q),1,lerp(.02,.12,q))); lens=22; el=1.2; foc=60; roll=lerp(-5,4,ios(q)); fog,haze,lit,win,sky_,amb,warm=.007,.0011,.50,1.5,.17,.30,1.2
    elif n==2:    # le long d'une façade géante, vers le ciel
        q=k/4.0; z=lerp(6,82,q**1.2); px=LET[0][3]-LET[0][2]/2-5; pos=Vector((px-lerp(5,9,q),-DEPTH/2-lerp(7,13,q),z)); tg=pos+Vector((lerp(.75,.95,q),lerp(.62,.42,q),lerp(.95,.25,q))); lens=24; el=2.2; foc=16; roll=lerp(8,-2,q); fog,haze,lit,win,sky_,amb,warm=.003,.0004,.42,1.4,.20,.25,1.2
    elif n==3:    # par-dessus les toits, le soleil sort
        q=k/3.8; a=lerp(-62,-22,ios(q)); d=lerp(84,104,q); pos=Vector((math.sin(math.radians(a))*d+OX,-math.cos(math.radians(a))*d+10,lerp(121,108,q))); tg=Vector((lerp(40,20,q)+OX,90,lerp(78,84,q))); lens=28; el=2.8; foc=130; fog,haze,lit,win,sky_,amb,warm=.012,.0006,.40,1.6,.15,.30,1.25
    else:         # le grand recul : la ville écrit UTOPIA
        q=seg(k,0,6.2,lambda x:1-(1-x)**2.6); d=lerp(95,(560 if DEBOUT else 372),q)+k*1.2; pos=Vector((lerp(OX-34,0,q),-d,lerp(9,(40 if DEBOUT else 30),q))); tg=Vector((lerp(OX+8,0,q),0,lerp(62,46,q))); lens=lerp(24,32,q); el=lerp(.4,4.7,seg(k,0,8.5,ios)); foc=d; roll=lerp(3,0,q); fog,haze,lit,win,sky_,amb,warm=.0055,.0003,lerp(.36,.22,seg(k,4,7)),1.5,lerp(.15,.105,seg(k,4.5,8)),lerp(.24,.12,seg(k,4.5,8)),1.1
    # soleil : dans l'axe du O au dernier plan
    az=math.atan2(OX-0,384) if n==4 else {0:.10,1:.0,2:.55,3:.30}[n]
    r=math.radians(el); sd_=Vector((math.sin(az)*math.cos(r),math.cos(az)*math.cos(r),math.sin(r)))
    sky.sun_elevation=r; sky.sun_rotation=az; so.rotation_euler=(-sd_).to_track_quat('-Z','Y').to_euler(); sl.energy=0 if el<0 else lerp(.8,2.6,cl(el/3)); sl.color=(1,.52,.26)
    for o_ in [L[0] for L in LET]+TOPO: o_.hide_render=n<2
    co.location=pos; rq=(tg-pos).to_track_quat('-Z','Y'); e=rq.to_euler(); co.rotation_euler=e; co.rotation_euler.rotate_axis('Z',math.radians(roll))
    cam.lens=lens; cam.dof.focus_distance=foc; cam.dof.aperture_fstop=.35 if n in(1,2) else 1.0
    for a_,v in dict(cx=pos.x,cy=pos.y,cz=max(pos.z,.1),sx=sd_.x,sy=sd_.y,sz=sd_.z,time=t,drift=t*.05,fog=fog,haze=haze,lit=lit,win=win,sky=sky_,amb=amb,warm=warm,cars=.45,disc=0 if el<0 else 1,cloud=sky_*1.15,blink=40*max(0,math.sin(t*3))**3,
        wave=lerp(-W/2-60,W/2+90,seg(k,5.2,7.6,ios)) if n==4 else -9999,glow=(1.25 if n==4 else 0)).items(): setv(a_,v)
S.render.engine='CYCLES'; C=S.cycles; C.device='CPU'; C.use_denoising=True; C.denoiser='OPENIMAGEDENOISE'; C.max_bounces=4; C.diffuse_bounces=1; C.glossy_bounces=3; C.transmission_bounces=0; C.use_adaptive_sampling=True; C.adaptive_threshold=.04; C.sample_clamp_indirect=4; C.caustics_reflective=False; C.caustics_refractive=False
S.view_settings.view_transform='Raw'; R=S.render; R.image_settings.file_format='OPEN_EXR'; R.image_settings.color_mode='RGB'; R.image_settings.color_depth='16'; R.image_settings.exr_codec='ZIP'; R.use_persistent_data=True
def render(frames,out,w,h,spp):
    R.resolution_x,R.resolution_y,R.resolution_percentage=w,h,100; C.samples=spp; R.fps=FPS; R.use_motion_blur=True; R.motion_blur_shutter=.5; os.makedirs(out,exist_ok=True)
    def h_(sc,*a):
        t=(sc.frame_current+sc.frame_subframe)/FPS; n=sum(sc.frame_current/FPS>=c for c in CUTS)-1
        # le flou de mouvement ne traverse jamais une coupe
        lo=CUTS[n]; hi=(CUTS+[99])[n+1]-1e-4; pose(min(max(t,lo),hi))
    bpy.app.handlers.frame_change_pre.append(h_)
    for f_ in frames:
        q=f'{out}/{f_:04d}.exr'
        if os.path.exists(q): continue
        S.frame_set(f_); R.filepath=q; bpy.ops.render.render(write_still=True)
a=sys.argv; render([int(v) for v in a[1].split(',')],a[2],int(a[3]),int(a[4]),int(a[5]))
