# Congère de neige du thème Noël : rendue une fois dans Blender, fond transparent.
import bpy, math, sys, random
import numpy as np
from mathutils import Vector, noise
seed=int(sys.argv[-2]); out=sys.argv[-1]
bpy.ops.wm.read_factory_settings(use_empty=True); S=bpy.context.scene
nx,ny=1200,760; W,D=30.0,8.0
xs=np.linspace(-W/2,W/2,nx); ys=np.linspace(-16.0,D-1.0,ny); X,Y=np.meshgrid(xs,ys)
rng=np.random.default_rng(seed)
def fbm(x,y,f,o,g=.5):
    r=np.zeros_like(x); a=1
    for k in range(o):
        for _ in range(3):
            t=rng.uniform(0,6.28); w=f*rng.uniform(.7,1.3); r+=a*np.sin((x*math.cos(t)+y*math.sin(t))*w+rng.uniform(0,6.28)+.8*np.sin((y*math.cos(t)-x*math.sin(t))*w*.6+rng.uniform(0,6.28)))/3
        a*=g; f*=2.03
    return r
Z=.85*fbm(X,Y*1.2,.40,3,.36)+.012*fbm(X,Y,7,3,.5)
Z+=1.0*np.clip((Y+3)/5.0,0,1)-2.4*np.clip((Y-2.4)/4.6,0,1)**1.6   # dos arrondi : une seule ligne de crête
Z+=rng.normal(0,.0035,Z.shape)
v=np.stack([X,Y,Z],-1).reshape(-1,3); i=np.arange(nx*ny).reshape(ny,nx)
f=np.stack([i[:-1,:-1],i[:-1,1:],i[1:,1:],i[1:,:-1]],-1).reshape(-1,4)
me=bpy.data.meshes.new('n'); me.from_pydata(v.tolist(),[],f.tolist()); me.polygons.foreach_set('use_smooth',[True]*len(me.polygons)); o=bpy.data.objects.new('n',me); S.collection.objects.link(o)
m=bpy.data.materials.new('n'); m.use_nodes=True; nt=m.node_tree; p=nt.nodes['Principled BSDF']
p.inputs['Base Color'].default_value=(.94,.96,1,1); p.inputs['Roughness'].default_value=.62; p.inputs['Subsurface Weight'].default_value=.55; p.inputs['Subsurface Radius'].default_value=(.09,.13,.2); p.inputs['Subsurface Scale'].default_value=.6
n=nt.nodes.new('ShaderNodeTexNoise'); n.inputs['Scale'].default_value=55; n.inputs['Detail'].default_value=8; g=nt.nodes.new('ShaderNodeNewGeometry'); nt.links.new(g.outputs['Position'],n.inputs['Vector'])
b=nt.nodes.new('ShaderNodeBump'); b.inputs['Strength'].default_value=.35; b.inputs['Distance'].default_value=.035; nt.links.new(n.outputs[0],b.inputs['Height']); nt.links.new(b.outputs[0],p.inputs['Normal']); me.materials.append(m)
def sun(e,c,r,a): d=bpy.data.lights.new('s','SUN'); d.energy=e; d.color=c; d.angle=a; q=bpy.data.objects.new('s',d); q.rotation_euler=[math.radians(k) for k in r]; S.collection.objects.link(q)
sun(2.5,(1,.97,.93),(72,0,-68),.06)
w=bpy.data.worlds.new('w'); S.world=w; w.use_nodes=True; w.node_tree.nodes['Background'].inputs[0].default_value=(.50,.64,.95,1); w.node_tree.nodes['Background'].inputs[1].default_value=.42
c=bpy.data.cameras.new('c'); c.type='ORTHO'; c.ortho_scale=26; q=bpy.data.objects.new('c',c); q.location=(0,-20,5.4); q.rotation_euler=(math.radians(78),0,0); S.collection.objects.link(q); S.camera=q
r=S.render; r.engine='CYCLES'; r.film_transparent=True; r.resolution_x=2400; r.resolution_y=640; r.resolution_percentage=int(sys.argv[-3]); r.image_settings.file_format='PNG'; r.image_settings.color_mode='RGBA'
S.cycles.samples=40; S.cycles.use_denoising=True; S.view_settings.view_transform='Standard'; S.view_settings.exposure=.62; r.filepath=out; bpy.ops.render.render(write_still=True)
