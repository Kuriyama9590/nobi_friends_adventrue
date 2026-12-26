"""Shared modeling palette and millimeter tools for editable winter props.
The front faces -Y. Parts and modifiers are kept separate in the source scene.
"""
import bpy, math, random
from math import sin,cos,sqrt,pi,radians,atan2,exp
from mathutils import Vector,Matrix
random.seed(128)
scene=bpy.context.scene
scene.render.engine="CYCLES"
scene.cycles.device='CPU'
scene.cycles.samples=12
scene.cycles.use_denoising=True
scene.cycles.max_bounces=6
scene.cycles.diffuse_bounces=3
scene.cycles.glossy_bounces=4
scene.cycles.sample_clamp_indirect=5
scene.render.resolution_x=1100;scene.render.resolution_y=1100
scene.render.resolution_percentage=100
scene.render.image_settings.file_format="PNG"
scene.render.image_settings.color_mode="RGB"
scene.view_settings.view_transform="AgX"
scene.view_settings.look='AgX - Very High Contrast'
scene.view_settings.exposure=-1.06
scene.render.film_transparent=False
scene.unit_settings.system='METRIC'
scene.unit_settings.length_unit='MILLIMETERS'
world=scene.world=bpy.data.worlds.new("Milk paper")
world.use_nodes=True
world.node_tree.nodes.get('Background').inputs[0].default_value=(.84,.9,1,1)
world.node_tree.nodes.get('Background').inputs[1].default_value=.235
U=.001
def V(x): return Vector(x)
def color(s):
 def channel(ch):
  a=int(ch,16)/255
  return a/12.92 if a<=.04045 else ((a+.055)/1.055)**2.4
 return tuple(channel(s[i:i+2]) for i in (0,2,4))+(1.,)
def mat(name,c,r=.35,m=0,coat=.12):
 a=bpy.data.materials.new(name);a.use_nodes=True
 a.diffuse_color=color(c);a.metallic=m;a.roughness=r
 p=a.node_tree.nodes.get('Principled BSDF')
 for k,v in [('Base Color',color(c)),('Metallic',m),('Roughness',r),('Coat Weight',coat),('Coat Roughness',.20)]:
  p.inputs[k].default_value=v
 return a
def grain(a,c0,c1,scale,intensity,n=4,stretch=(1,1,1),dist=.00009):
 nt=a.node_tree;nodes=nt.nodes
 p=nodes.get("Principled BSDF")
 uv=nodes.new("ShaderNodeTexCoord");uv.location=(-940,95)
 m=nodes.new("ShaderNodeVectorMath");m.operation='MULTIPLY';m.location=(-738,120)
 nt.links.new(uv.outputs["Generated"],m.inputs[0]);m.inputs[1].default_value=stretch
 nz=nodes.new("ShaderNodeTexNoise");nz.location=(-536,105)
 nt.links.new(m.outputs["Vector"],nz.inputs["Vector"]);nz.inputs["Scale"].default_value=scale;nz.inputs["Detail"].default_value=n;nz.inputs["Roughness"].default_value=.63
 ramp=nodes.new("ShaderNodeValToRGB");ramp.location=(-315,160)
 e=ramp.color_ramp.elements;e[0].color=color(c0);e[1].color=color(c1);e[0].position=.27;e[1].position=.73
 nt.links.new(nz.outputs["Fac"],ramp.inputs['Fac']);nt.links.new(ramp.outputs["Color"],p.inputs['Base Color'])
 bump=nodes.new("ShaderNodeBump");bump.location=(-240,-116);bump.inputs["Strength"].default_value=intensity;bump.inputs["Distance"].default_value=dist
 nt.links.new(nz.outputs["Fac"],bump.inputs["Height"]);nt.links.new(bump.outputs["Normal"],p.inputs["Normal"])
green=mat('01 · 深松绿烤漆','1B3839',.355,.22,.22)
grain(green,'0B2729','204344',56,.28,4,dist=.000135)
gshade=mat('02 · 阴面孔雀绿','102F31',.39,.15)
rim=mat('03 · 磨亮黄铜','DA9E52',.295,.86,.06)
grain(rim,'9F5D24','EBB963',29,.18,3,dist=.000085)
gold=mat('04 · 栗花金','E2A655',.34,.79,.03)
ox=mat('05 · 古铜内缘','75411C',.355,.69)
drk=mat('06 · 深棕细缝','422316',.52,.2)
red=mat('07 · 莓果红搪瓷','801820',.35,.21,.23)
red2=mat('08 · 栗红髹漆','651B22',.38,.17,.18)
white=mat('09 · 香草瓷','FFE4AE',.32,.04,.24)
paper=mat('10 · 杏仁奶油','FFE5B2',.44,.03)
wood=mat('11 · 山核桃木','693018',.415,.04,.075)
grain(wood,'2E1008','8A441E',3.38,.265,5,(1,2.2,15),.00015)
wood2=mat('12 · 抽屉横木纹','72311A',.39,.06,.09)
grain(wood2,'43180D','934421',3.5,.28,5,(.94,4,4.8),.00015)
chest=mat('13 · 栗实','7A2A13',.27,.02,.22)
grain(chest,'280902','73250D',3.1,.22,2,(6,6,.8))
vein=mat('14 · 栗叶刻线','A86020',.39,.52)
ivory=mat('15 · 柔光边','FFDE93',.30,.50)
ds=mat("棚拍 · 米灰",'F6F2E9',.88,0,0)
def newcoll(name):
 c=bpy.data.collections.new(name);scene.collection.children.link(c);return c
group=newcoll("01 主体")
def put(o,n,m=None,loc=(0,0,0),rot=None):
 group.objects.link(o);o.name=n;o.location=V(loc)*U
 if rot is not None:o.rotation_euler=rot
 if m is not None:o.data.materials.append(m)
 return o
def mesh(n,v,f,m,at=(0,0,0),bevel=0,sm=False,rot=None,segments=3):
 me=bpy.data.meshes.new(n);me.from_pydata([tuple(V(p)*U) for p in v],[],f);me.update()
 o=put(bpy.data.objects.new(n,me),n,m,at,rot)
 if sm:
  for poly in me.polygons:poly.use_smooth=True
 if bevel:
  mod=o.modifiers.new('手工倒角','BEVEL');mod.width=bevel*U;mod.segments=segments;mod.limit_method='ANGLE';mod.angle_limit=.45;mod.harden_normals=True
  w=o.modifiers.new('平面加权法线','WEIGHTED_NORMAL');w.keep_sharp=True
 return o
def extrude(n,m,poly,D,at=(0,0,0),axis='Y',b=0,rot=None):
 # XY -> Z, XZ -> -Y, YZ -> X
 a=list(poly)
 if sum(x*v-u*y for (x,y),(u,v) in zip(a,a[1:]+a[:1]))<0:a.reverse()
 N=len(a)
 def pt(x,y,z):
  if axis=='Y':return (x,-z,y)
  if axis=='X':return (z,x,y)
  return (x,y,z)
 v=[pt(x,y,z) for z in [-D*.5,D*.5] for x,y in a]
 f=[tuple(reversed(range(N))),tuple(range(N,N*2))]
 f+=[(i,(i+1)%N,(i+1)%N+N,i+N) for i in range(N)]
 o=mesh(n,v,f,m,at,b,False,rot)
 if N>15:
  for p in list(o.data.polygons)[2:]:p.use_smooth=True
  for e in o.data.edges:
   x,y=sorted(e.vertices)
   if y<N or x>=N:
    e.use_edge_sharp=True;continue
   u=(V(a[x])-V(a[x-1])).normalized();v=(V(a[(x+1)%N])-V(a[x])).normalized()
   if u.dot(v)<.91:e.use_edge_sharp=True
 return o
def box(n,m,at,size,b=0,rot=None):
 x,y,z=[v/2 for v in size]
 return extrude(n,m,[(-x,-y),(x,-y),(x,y),(-x,y)],2*z,at,'Z',b,rot)
def roundrect(a,b,r,steps=7):
 a=a/2-r;b=b/2-r
 return [(x+r*cos(pi/2*(i+j/steps)),y+r*sin(pi/2*(i+j/steps))) for i,(x,y) in enumerate([(a,b),(-a,b),(-a,-b),(a,-b)]) for j in range(steps+1)]
def block(n,m,loc,size,r=1,b=.5,axis='Z',rot=None):
 return extrude(n,m,roundrect(size[0],size[1],r),size[2],loc,axis,b,rot)
def tube(n,m,coords,r,loop=False,taper=None,res=3):
 c=bpy.data.curves.new(n,'CURVE');c.dimensions='3D';c.resolution_u=5;c.bevel_depth=r*U;c.bevel_resolution=res;c.use_fill_caps=True
 sp=c.splines.new('POLY');sp.points.add(len(coords)-1);sp.use_cyclic_u=loop
 for i,(p,co) in enumerate(zip(sp.points,coords)):
  p.co=(*tuple(V(co)*U),1.)
  if taper:p.radius=taper[i]
 return put(bpy.data.objects.new(n,c),n,m)
def ring(n,m,loc,R,w,axis='Y',N=64):
 a,b,c=loc
 def pt(t):
  u=R*cos(t);v=R*sin(t)
  if axis=='Y':return (a+u,b,c+v)
  if axis=='X':return (a,b+u,c+v)
  return (a+u,b+v,c)
 return tube(n,m,[pt(i*2*pi/N) for i in range(N)],w,True)
def outline(n,m,loc,wh,R,r):
 x,y,z=loc;return tube(n,m,[(x+a,y,z+b) for a,b in roundrect(*wh,R)],r,True)
def lathe(n,m,loc,points,N=48,rot=None,phase=0):
 v=[];f=[]
 for r,z in points:
  for k in range(N):
   t=2*pi*k/N+phase
   v.append((r*cos(t),r*sin(t),z))
 for j in range(len(points)-1):
  for i in range(N):
   a=j*N+i;b=j*N+(i+1)%N;f.append((a,b,b+N,a+N))
 f.append(tuple(reversed(range(N))));f.append(tuple(range(len(v)-N,len(v))))
 o=mesh(n,v,f,m,loc,sm=True,rot=rot)
 for p in list(o.data.polygons)[-2:]:p.use_smooth=False
 return o
def disc(n,m,at,r,h,b=.5,axis='Y',N=64,rot=None):
 if rot==None:rot={'Y':(pi/2,0,0),'X':(0,pi/2,0),'Z':(0,0,0)}[axis]
 b=min(b,.47*h,.4*r)
 p=[(r-b+b*cos(-pi*.5+i*pi/8),-h/2+b+b*sin(-pi*.5+i*pi/8)) for i in range(5)]
 p+=[(r-b+b*cos(i*pi/8),h/2-b+b*sin(i*pi/8)) for i in range(5)]
 return lathe(n,m,at,p,N,rot)
def oval(n,m,loc,axes,rot=None,N=24,L=12):
 v=[(0,0,-axes[2])]
 for j in range(1,L):
  phi=pi*(j/L-.5)
  for i in range(N):
   t=2*pi*i/N; v.append((axes[0]*cos(t)*cos(phi),axes[1]*sin(t)*cos(phi),axes[2]*sin(phi)))
 v.append((0,0,axes[2]));nf=len(v)-1
 f=[]
 for i in range(N):
  f.append((0,1+(i+1)%N,1+i))
  f.append((nf,nf-N+i,nf-N+(i+1)%N))
 for j in range(L-2):
  for i in range(N):
   p=1+j*N+i;q=1+j*N+(i+1)%N;f.append((p,q,q+N,p+N))
 return mesh(n,v,f,m,loc,sm=True,rot=rot)
def bez(c,N=16):
 a,b,d,e=map(V,c)
 return [a*(1-t)**3+b*(3*t*(1-t)**2)+d*(3*t*t*(1-t))+e*t**3 for t in [k/N for k in range(N+1)]]
def tread(path):
 return [(p[0],p[1]) for p in path]
def join(c,N=12):
 return [p for i in range(0,len(c)-3,3) for p in bez(c[i:i+4],N)[int(i>0):]]
