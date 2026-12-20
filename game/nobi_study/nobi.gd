extends Node3D
## 原画像素为局部长度单位。头顶为一张连续的双瓣曲面，左右共用同一组控制点。
const Ink=preload("res://nobi_study/ink.gd")
const Fur=preload("res://nobi_study/fur.gdshader")
const Edge=preload("res://nobi_study/edge.gdshader")
# 下半张脸先放样。颊肉比耳根宽，侧面也要有收腰。
const HEAD_DEPTH:=.84
const BODY_DEPTH:=.94
const BACK_RATIO:=.93
const TAIL_SCALE:=.84
const OLD_TAIL_SCALE:=.90
const Shapes=preload("res://nobi_study/shapes.gd")
const COATS={"Nobi":0,"Bobo":1,"Bibi":2,"Banban":3}
var hero:="Nobi"
var ear_motion:=Transform3D.IDENTITY
var cat_tail:MeshInstance3D
const FOOT_OFFSET:=43.
var previous:=false:
	set(value):
		previous=value
		if is_node_ready() and hero=="Nobi":
			_update_version()
const CHEEKS=[
	Vector3(0,-55,0),Vector3(26,-54.1,28),Vector3(51,-51.5,46),Vector3(69,-48,58),
	Vector3(81,-44,65),Vector3(90,-36.5,70),Vector3(93.5,-26,73),Vector3(92.8,-16,73),
	Vector3(89,-7,72),Vector3(85.8,0,71.1),Vector3(88.1,11,70.3),Vector3(89,23,70)]
const BELLY=[
	Vector3(0,-31,0),Vector3(23,-31,17),Vector3(41,-31,30),
	Vector3(52,-28.6,37),Vector3(58,-19,42),Vector3(60,-5,44),Vector3(59,18,41),
	Vector3(47,28,34),Vector3(0,37,0)]
const BASE={
	"head":Vector3(0,109,0),"body":Vector3(0,39,0),
	"left_hand":Vector3(-61,42,10),"right_hand":Vector3(61,42,10),
	"left_foot":Vector3(-FOOT_OFFSET,10,6),"right_foot":Vector3(FOOT_OFFSET,10,6),"tail":Vector3(0,29,-44*BODY_DEPTH*BACK_RATIO)}
var parts:Dictionary={}
var surface:ShaderMaterial
var outline:ShaderMaterial
var ink:=Ink.new()
var canvas:=SubViewport.new()

func _arc(shoulder:Vector3,a:float,v:float) -> Vector3:
	# 耳冠从额头延到后脑，内侧短弧与外侧长弧在最高点水平相接。
	var x:=shoulder.x*sin(a)
	var d:=absf(x)-33.
	var height:=68.*sqrt(maxf(0.,1.-pow(d/56.,2.)))
	if d<0.:
		# 中缝最深处留小圆角，避免两条圆弧接出针尖。
		var inner:=(sqrt(x*x+9.)-3.)/(sqrt(33.*33.+9.)-3.)
		height=68.-16.*pow(maxf(0.,1.-inner),2.25)
	if hero=="Bibi":
		# 中缝略偏杏色一侧，白耳高、折耳低。耳根与后脑共用曲面。
		var white:=x<9.
		var peak:float=-35. if white else 45.
		var top:float=71. if white else 60.
		if (white and x<peak) or (not white and x>peak):
			height=top*sqrt(maxf(0.,1.-pow((x-peak)/(89.-absf(peak)),2.)))
		else:
			var u:=clampf((sqrt(pow(x-9.,2.)+3.)-sqrt(3.))/(absf(peak-9.)-sqrt(3.)),0.,1.)
			height=top-(top-43.)*pow(1.-u,2.35)
	elif hero=="Banban":
		# 由内侧拱弧接圆耳尖，外缘比内缘更陡。
		var u:=absf(x)
		if u<44.:
			height=66.-24.*pow(1.-u/44.,1.67)
		else:
			height=66.*pow(maxf(0.,1.-pow((u-44.)/45.,1.56)),.62)
	var rise:=height*sin(v)
	var t:=rise/68.
	var z:=shoulder.z*cos(a)*cos(v)*(1.+.24*t*t)
	# 正侧面最高点略靠后。沿耳沟向内渐收，避免前额鼓起成球。
	z*=1.-.21*smoothstep(.35,1.,t)*exp(-x*x/1120.)
	return Vector3(x,shoulder.y+rise,z-4.*t*t)

func _loft(profile:Array,is_head:bool,fruit:=false) -> ArrayMesh:
	var rings:Array[Vector3]=[]
	for i in profile.size()-1:
		var p:Vector3=profile[i]
		for j in 4:
			rings.append(p.cubic_interpolate(profile[i+1],profile[maxi(i-1,0)],profile[mini(i+2,profile.size()-1)],j*.25))
	rings.append(profile.back())
	var samples:=144 if is_head else 64
	var verts:=PackedVector3Array()
	var normals:=PackedVector3Array()
	var faces:=PackedInt32Array()
	var shoulder:=rings.size()-1
	var rows:=rings.size()+(28 if is_head else 0)
	for i in rows:
		for j in samples:
			var a:=TAU*j/samples
			var s:=sin(a)
			var c:=cos(a)
			var v:Vector3
			if i<=shoulder:
				var section:=rings[i]
				v=Vector3(section.x*s,section.y,section.z*c)
				if not is_head and not fruit:
					# 表情包正视时腹线平直。只沿前后方向收圆，不按左右位置抬高中央。
					v.y+=5.5*pow(v.z/38.,2.)*(1.-smoothstep(-29.,-7.,v.y))
					v.z*=BODY_DEPTH
			else:
				v=_arc(rings.back(),a,(i-shoulder)*PI/56.)
			# 正面朝局部 +Z。只让后脑与背部向中轴微收，在中轴处平滑相接。
			if v.z<0. and not fruit:
				v.z*=lerpf(1.,BACK_RATIO,smoothstep(0.,20.,-v.z))
				if not is_head:
					# 尾根下方收成圆弧，正面两脚之间的水平腹线不变。
					var rear:=smoothstep(3.,37.,-v.z)
					var low:=1.-smoothstep(-28.,-12.,v.y)
					v.z+=rear*(1.9*low+1.5*smoothstep(-6.,14.,v.y))
					v.y+=3.8*rear*rear*(1.-smoothstep(-24.,-6.,v.y))
			if is_head and hero=="Banban":
				v.x*=1.-.079*smoothstep(-19.,21.,v.y)
			if is_head and hero!="Nobi" and v.z>0.:
				# 正面宽度不变，侧面沿鼻梁内收，到口鼻再柔和地鼓起。
				var brow:=exp(-pow((v.y-16.)/24.,2.))
				var muzzle:=exp(-pow((v.y+24.)/22.,2.))
				v.z+=smoothstep(0.,64.,v.z)*(-2.8*brow+4.6*muzzle)
			verts.append(v)
			if i==0: continue
			var k:=i*samples+j
			var r:=i*samples+(j+1)%samples
			if i>1: faces.append_array([k-samples,k,r-samples])
			if i<rows-1 or is_head:faces.append_array([r-samples,k,r])
	for i in rows:
		for j in samples:
			var k:=i*samples+j
			var tangent:=verts[i*samples+(j+1)%samples]-verts[i*samples+(j+samples-1)%samples]
			var up:=verts[mini(i+1,rows-1)*samples+j]-verts[maxi(i-1,0)*samples+j]
			if is_head and i==rows-1:
				var mirror:=(samples+samples/2-j)%samples
				up=verts[(i-1)*samples+mirror]-verts[(i-1)*samples+j]
			var n:=tangent.cross(up).normalized()
			if i==0:n=Vector3.DOWN
			elif is_head and i>=shoulder and j in [samples/4,samples*3/4]:
				n=Vector3.RIGHT*signf(verts[k].x)
			elif not is_head and i==rows-1:n=Vector3.UP
			normals.append(n)
	var arrays:=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=verts
	arrays[Mesh.ARRAY_NORMAL]=normals
	arrays[Mesh.ARRAY_INDEX]=faces
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

func _ball(r:Vector3) -> ArrayMesh:
	var sphere:=SphereMesh.new()
	sphere.radius=1.
	sphere.height=2.
	sphere.radial_segments=48
	sphere.rings=24
	var arrays:=sphere.get_mesh_arrays()
	var v:PackedVector3Array=arrays[Mesh.ARRAY_VERTEX]
	var n:PackedVector3Array=arrays[Mesh.ARRAY_NORMAL]
	for i in v.size():
		v[i]*=r
		n[i]=(n[i]/r).normalized()
	arrays[Mesh.ARRAY_VERTEX]=v
	arrays[Mesh.ARRAY_NORMAL]=n
	arrays[Mesh.ARRAY_TANGENT]=null
	var mesh:=ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return mesh

func _piece(parent:Node3D,mesh:Mesh,color:Color,feature:int,weight:float) -> MeshInstance3D:
	var obj:=MeshInstance3D.new()
	obj.mesh=mesh
	var mat:=ShaderMaterial.new()
	mat.shader=Fur
	mat.set_shader_parameter("coat",color)
	mat.set_shader_parameter("feature",feature)
	var edge:=ShaderMaterial.new()
	edge.shader=Edge
	edge.set_shader_parameter("thickness",weight)
	edge.set_shader_parameter("folded_ear",feature==1 and hero=="Bibi")
	mat.next_pass=edge
	if feature==1:
		mat.set_shader_parameter("marking",COATS[hero])
		edge.set_shader_parameter("head",true)
		mat.set_shader_parameter("lines",canvas.get_texture())
		surface=mat
		outline=edge
	obj.material_override=mat
	parent.add_child(obj)
	return obj

func _init_face() -> void:
	canvas.name="Expressions"
	canvas.size=Vector2i(768,768)
	canvas.disable_3d=true
	canvas.msaa_2d=Viewport.MSAA_4X
	canvas.transparent_bg=true
	canvas.render_target_update_mode=SubViewport.UPDATE_ONCE
	add_child(canvas)
	ink.hero=hero
	ink.part="face"
	ink.position=Vector2(384,384)
	ink.scale=Vector2.ONE*4.
	canvas.add_child(ink)

func _ready() -> void:
	_init_face()
	for key:String in BASE:
		var joint:=Node3D.new()
		joint.name=key
		joint.position=BASE[key]
		parts[key]=joint
		add_child(joint)
	var skull:ArrayMesh=load("res://nobi_study/bibi_head.res") if hero=="Bibi" else _loft(CHEEKS,true)
	_piece(parts.head,skull,Color.WHITE,1,2.95)
	_piece(parts.body,_loft(BELLY,false),Color.WHITE,2,1.8)
	var paw:=_ball(Vector3(13.2,13.,13.2))
	var foot:=_ball(Vector3(16.,10.,15.))
	var paws:Color={"Nobi":Color("ceccd1"),"Bobo":Color("c8ab93"),"Bibi":Color("efcdb5"),"Banban":Color("c4c4c3")}[hero]
	for side in ["left","right"]:
		_piece(parts[side+"_hand"],paw,paws,3,1.87)
		_piece(parts[side+"_foot"],foot,paws,3,1.87)
	if hero=="Banban":
		cat_tail=_piece(parts.tail,Shapes.cat_tail(),paws,0,2.)
	else:
		_piece(parts.tail,_ball(Vector3(16.,14.,14.)),Color.WHITE,0,1.64)
		_update_version()

func _update_version() -> void:
	parts.tail.get_child(0).scale=Vector3.ONE*(OLD_TAIL_SCALE if previous else TAIL_SCALE)

func animate(pose:Dictionary,cel:String,t:float,walking:bool) -> void:
	for key:String in BASE:
		var shift:Transform3D=pose.get(key,Transform3D.IDENTITY)
		var pos:Vector3=BASE[key]
		if key.ends_with("foot"):
			shift.origin.y*=.97
		if key.ends_with("hand"):
			shift.origin.x+=signf(pos.x)*minf(5.,absf(shift.origin.z)*.28)
		shift.origin+=pos
		parts[key].transform=shift
	if ink.cel!=cel:
		ink.set_cel(cel)
		canvas.render_target_update_mode=SubViewport.UPDATE_ONCE
	var beat:=TAU*t/(.4 if walking else 3.2)
	var wobble:=sin(beat-.65)
	var flick:=wobble*(3.7 if walking else 1.)
	var spring:=sin(beat-.4)*(.016 if walking else .006)
	parts.head.scale*=Vector3(1.-spring*.5,1.+spring,HEAD_DEPTH*(1.-spring*.45))
	if hero=="Bibi":
		# 耳根固定，耳尖与脚步错峰轻摆。
		var hinge:=Shapes.EAR_HINGE
		# 向外摆动多一些，回落时避免圆耳腹压到脸侧。
		var swing:=(-.026-.082*wobble) if walking else -.018*wobble
		# 回摆末段逐渐减速，保留向外甩的弧度，避免耳背在迈步时穿过脸颊。
		if walking and swing>0.:
			swing=.024*tanh(swing/.024)
		var rot:=Basis(Vector3.RIGHT,swing)*Basis(Vector3.BACK,sin(beat)*(.05 if walking else .012))
		ear_motion=Transform3D(rot,hinge-rot*hinge)
		for mat in [surface,outline]:
			mat.set_shader_parameter("ear_motion",ear_motion)
	if cat_tail:
		cat_tail.rotation.y=.19*sin(beat*.5)
		cat_tail.rotation.z=.085*cos(beat*.5)
	for mat in [surface,outline]:
		mat.set_shader_parameter("flick",flick)
		mat.set_shader_parameter("breath",sin(beat*.5) if walking else 0.)
