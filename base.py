import bpy, math, sys, os, random, numpy as np, warnings
from mathutils import Vector
warnings.filterwarnings('ignore')
SC,OUT=sys.argv[1],sys.argv[2]; FR=[int(f) for f in sys.argv[3].split(',')]; W=int(sys.argv[4]); SMP=int(sys.argv[5])
FPS=30; HIT=1.30; BELL=1.89
random.seed(4)
bpy.ops.wm.read_factory_settings(use_empty=True)
S=bpy.context.scene; S.render.engine='CYCLES'; C=S.cycles
C.samples=SMP; C.use_adaptive_sampling=True; C.adaptive_threshold=.02; C.use_denoising=True; C.max_bounces=7; C.volume_bounces=0; C.caustics_reflective=C.caustics_refractive=False; C.sample_clamp_indirect=5; C.seed=0
S.render.resolution_x=W; S.render.resolution_y=W*9//16
S.render.image_settings.file_format='OPEN_EXR'; S.render.image_settings.color_depth='16'; S.view_settings.view_transform='Raw'
def ease(t,a,b): x=min(1,max(0,(t-a)/(b-a))); return x*x*(3-2*x)
def out(t,a,b,p=3): x=min(1,max(0,(t-a)/(b-a))); return 1-(1-x)**p
def hit(t,k=4): return math.exp(-(t-HIT)*k) if t>=HIT else 0
def link(o): S.collection.objects.link(o); return o
def ob(n,d): return link(bpy.data.objects.new(n,d))
def aim(o,p): o.rotation_euler=(Vector(p)-o.location).to_track_quat('-Z','Y').to_euler()
class M:
    """matériau : petites aides pour brancher les nœuds"""
    def __init__(s,n,**k):
        s.m=bpy.data.materials.new(n); s.m.use_nodes=True; s.N=s.m.node_tree.nodes; s.L=s.m.node_tree.links; s.b=next(x for x in s.N if x.type=='BSDF_PRINCIPLED'); s.o=next(x for x in s.N if x.type=='OUTPUT_MATERIAL')
        for a,v in k.items(): s.b.inputs[a.replace('_',' ')].default_value=v
    def n(s,t,*ins,op=None,**k):
        x=s.N.new('ShaderNode'+t)
        if op: x.operation=op
        for a,v in k.items(): setattr(x,a,v)
        for i,v in enumerate(ins): s.p(x,i,v)
        return x
    def p(s,x,i,v):
        if v is None: return
        if hasattr(v,'outputs'): v=v.outputs[0]
        if hasattr(v,'is_output'): s.L.new(v,x.inputs[i])
        else: x.inputs[i].default_value=v
    def m1(s,op,a,b=None,c=None): return s.n('Math',a,b,c,op=op).outputs[0]
    def noise(s,v,sc,det=8,ro=.55,dist=0,w=None):
        x=s.n('TexNoise',noise_dimensions='4D' if w is not None else '3D'); s.p(x,'Vector',v); x.inputs['Scale'].default_value=sc; x.inputs['Detail'].default_value=det; x.inputs['Roughness'].default_value=ro; x.inputs['Distortion'].default_value=dist
        if w is not None: x.inputs['W'].default_value=w
        return x
    def rng(s,v,a,b,c=0,d=1,sm=True): return s.n('MapRange',v,a,b,c,d,interpolation_type='SMOOTHSTEP' if sm else 'LINEAR',clamp=True).outputs[0]
    def mix(s,f,a,b):
        x=s.N.new('ShaderNodeMix'); x.data_type='RGBA'; I=[i for i in x.inputs if i.enabled]; s.p2(I[0],f); s.p2(I[1],a); s.p2(I[2],b); return [o for o in x.outputs if o.enabled][0]
    def p2(s,i,v):
        if hasattr(v,'outputs'): v=v.outputs[0]
        if hasattr(v,'is_output'): s.L.new(v,i)
        else: i.default_value=v
    def set(s,n,v): s.p2(s.b.inputs[n],v)
    def pos(s): return s.n('NewGeometry').outputs['Position']
    def bump(s,h,dist,st=1,nr=None):
        x=s.n('Bump'); x.inputs['Distance'].default_value=dist; x.inputs['Strength'].default_value=st; s.p2(x.inputs['Height'],h)
        if nr is not None: s.p2(x.inputs['Normal'],nr)
        return x.outputs[0]
def emis(n,col,st=0):
    a=M(n); e=a.n('Emission'); e.inputs[0].default_value=(*col,1); e.inputs[1].default_value=st; a.L.new(e.outputs[0],a.o.inputs[0]); return a.m,e.inputs[1]
def area(n,loc,look,sx,sy,col,p=0,spread=None):
    d=bpy.data.lights.new(n,'AREA'); d.energy=p; d.color=col; d.shape='RECTANGLE'; d.size=sx; d.size_y=sy
    if spread: d.spread=math.radians(spread)
    o=ob(n,d); o.location=loc; aim(o,look); return o
def plane(sz,loc,m,rot=(0,0,0),sc=(1,1,1)):
    bpy.ops.mesh.primitive_plane_add(size=sz); q=bpy.context.object; q.location=loc; q.rotation_euler=rot; q.scale=sc; q.data.materials.append(m); return q
class Box:
    """boîte à lumière au bord fondu : son reflet est une lueur, pas un rectangle"""
    def __init__(s,sx,sy,col):
        a=M('box'); g=a.n('SeparateXYZ',a.n('TexCoord').outputs['Object']); f=lambda o:a.rng(a.m1('ABSOLUTE',o),.5,.02); k=a.m1('MULTIPLY',f(g.outputs[0]),f(g.outputs[1])); k=a.m1('MULTIPLY',k,0.); s.e=k.node.inputs[1]
        e=a.n('Emission'); e.inputs[0].default_value=(*col,1); a.L.new(k,e.inputs[1]); a.L.new(e.outputs[0],a.o.inputs[0]); s.o=plane(1,(0,0,0),a.m); s.o.scale=(sx,sy,1); s.o.visible_camera=False; s.o.visible_shadow=False
    def at(s,loc,look,e): s.o.location=loc; aim(s.o,look); s.e.default_value=e
def world(col=(0,0,0),s=1):
    w=bpy.data.worlds.new('w'); S.world=w; w.use_nodes=True; b=w.node_tree.nodes['Background']; b.inputs[0].default_value=(*col,1); b.inputs[1].default_value=s; return b
def text(s,font,width,track=1.0,ext=.01,bev=.002,m=None):
    c=bpy.data.curves.new(s,'FONT'); c.body=s; c.font=bpy.data.fonts.load(os.path.abspath(font)); c.size=1; c.space_character=track; c.resolution_u=16; o=ob('txt',c); bpy.context.view_layer.update()
    X=[v[0] for v in o.bound_box]; Y=[v[1] for v in o.bound_box]; k=width/(max(X)-min(X)); c.size=k; c.offset_x=-k*(max(X)+min(X))/2; c.offset_y=-k*(max(Y)+min(Y))/2; c.extrude=ext; c.bevel_depth=bev; c.bevel_resolution=3
    if m: o.data.materials.append(m)
    return o
cam=ob('cam',bpy.data.cameras.new('cam')); S.camera=cam; cam.data.sensor_width=36
def look(loc,at,lens,fstop=None,focus=None):
    cam.location=loc; aim(cam,at); cam.data.lens=lens; cam.data.dof.use_dof=bool(fstop)
    if fstop: cam.data.dof.aperture_fstop=fstop; cam.data.dof.focus_distance=focus or (Vector(at)-Vector(loc)).length
def go(U):
    for fr in FR:
        U(fr/FPS); bpy.context.view_layer.update(); S.render.filepath=f'{OUT}/{SC}_{fr:04d}.exr'; bpy.ops.render.render(write_still=True)
