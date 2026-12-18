extends Node3D
## 所有路灯共用灯罩、灯芯和光晕。远处的落光烘入地面，近处另给角色和立面补光。
const Kit=preload("res://mill_3d/kit.gd")
const IRON:=Color("304344")
const BRASS:=Color("d39344")
const PATINA:=Color("33746a")
const OAK:=Color("74402b")
const UP:=Vector3.UP
const HEIGHT:=3.19
const ACTIVE:=5
var glass:=StandardMaterial3D.new()
var halo:=ShaderMaterial.new()
var lights:Array[OmniLight3D]=[]
var flames:=PackedVector3Array()
var last:=Vector2.INF
var night:=0.
var haze:=MultiMeshInstance3D.new()

func _frame() -> ArrayMesh:
	var k=Kit.new()
	k.cylinder(-UP*.27,UP*.24,.226,IRON,8,.20)
	k.cylinder(UP*.24,UP*.32,.211,BRASS,8,.17)
	k.cylinder(UP*.32,UP*.77,.17,IRON,8,.102)
	k.cylinder(UP*.77,UP*2.75,.097,OAK,10,.078)
	for h:float in [.76,.88,2.36,2.65]:
		k.cylinder(UP*h,UP*(h+.054),.123,BRASS,10)
	k.cylinder(UP*2.7,UP*2.85,.12,IRON,8,.32)
	k.cylinder(UP*2.85,UP*2.91,.316,BRASS,8,.29)
	for i in 4:
		var v:=Vector3.RIGHT.rotated(UP,TAU*(i+.5)/4.)
		k.beam(UP*2.91+v*.263,UP*3.48+v*.336,.036,.036,IRON)
		k.beam(UP*2.42,UP*2.8+v*.297,.041,.041,IRON)
		k.ball(UP*2.74+v*.24,Vector3.ONE*.047,BRASS,6)
	# 沿灯罩收口的铜箍，留出中间透亮的磨砂玻璃。
	for row:float in [.0,1.]:
		var y:=2.97+row*.422
		var r:=.26+row*.055
		k.cylinder(UP*y,UP*(y+.017),r,BRASS,8)
	for i in 4:
		var v:=Vector3.RIGHT.rotated(UP,TAU*i/4.)
		var edge:=UP*2.961+v*.268
		k.box(edge,Vector3(.077,.077,.026),BRASS,Basis(UP,PI*.5-TAU*i/4.)*Basis(Vector3.BACK,PI*.25))
	k.cylinder(UP*3.46,UP*3.54,.425,IRON,8)
	k.cylinder(UP*3.54,UP*3.58,.416,BRASS,8)
	k.cylinder(UP*3.58,UP*3.71,.406,PATINA,8,.174)
	k.cylinder(UP*3.71,UP*3.88,.174,PATINA,8,.044)
	k.ball(UP*3.89,Vector3.ONE*.08,BRASS,8)
	var post:MeshInstance3D=k.bake(self)
	var asset:ArrayMesh=post.mesh
	post.free()
	return asset

func _batch(node:MultiMeshInstance3D,asset:Mesh,bases:PackedVector3Array) -> void:
	var batch:=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.mesh=asset
	batch.instance_count=bases.size()
	for i in bases.size():
		batch.set_instance_transform(i,Transform3D(Basis.IDENTITY,bases[i]))
	node.multimesh=batch
	add_child(node)

func build(town) -> void:
	if town.lamp_points.is_empty():return
	var bases:=PackedVector3Array()
	var glow:=Image.create(town.width*2,town.depth*2,false,Image.FORMAT_R8)
	for p:Vector2 in town.lamp_points:
		var foot:Vector3=town.xyz(p)
		bases.append(foot)
		flames.append(foot+UP*HEIGHT)
		town._barrier(PackedVector2Array([p+Vector2(.16,.16),p+Vector2(-.16,.16),p-Vector2(.16,.16),p+Vector2(.16,-.16)]))
	var sources:=flames.duplicate()
	sources.append_array(town.pendants)
	for source in sources:
		var p:=Vector2(source.x,source.z)
		for y in range(maxi(0,int(p.y*2.)-11),mini(glow.get_height(),int(p.y*2.)+12)):
			for x in range(maxi(0,int(p.x*2.)-11),mini(glow.get_width(),int(p.x*2.)+12)):
				var d:=p.distance_to(Vector2(x+.5,y+.5)*.5)
				var value:=1.-smoothstep(.23,5.45,d)
				glow.set_pixel(x,y,Color(maxf(value*value,glow.get_pixel(x,y).r),0.,0.))
	town.landscape.set_shader_parameter("lamp_glow",ImageTexture.create_from_image(glow))
	var frame:=MultiMeshInstance3D.new()
	var post:=_frame()
	frame.material_override=ShaderMaterial.new()
	frame.material_override.shader=preload("res://mill_3d/finish.gdshader")
	_batch(frame,post,bases)
	var panes:=CylinderMesh.new()
	panes.radial_segments=8
	panes.top_radius=.31
	panes.bottom_radius=.236
	panes.height=.555
	var glaze:=GradientTexture2D.new()
	glaze.gradient=Gradient.new()
	glaze.gradient.offsets=PackedFloat32Array([0.,.23,.67,1.])
	glaze.gradient.colors=PackedColorArray([Color("966644"),Color("ffe7ad"),Color("fff5d9"),Color("c98b57")])
	glaze.width=4
	glaze.height=48
	glaze.fill_to=Vector2.DOWN
	glass.albedo_texture=glaze
	glass.roughness=1.
	glass.emission_enabled=true
	glass.emission=Color("ffcd70")
	glass.emission_texture=glaze
	panes.material=glass
	_batch(MultiMeshInstance3D.new(),panes,flames)
	flames=sources
	halo.shader=preload("res://mill_hills/lamp_halo.gdshader")
	var quad:=QuadMesh.new()
	quad.size=Vector2.ONE*2.78
	quad.material=halo
	haze.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_batch(haze,quad,flames)
	for i in mini(ACTIVE,flames.size()):
		var lamp:=OmniLight3D.new()
		lamp.omni_range=6.6
		lamp.omni_attenuation=1.32
		lamp.light_color=Color("ffbd68")
		lamp.light_specular=0.
		lights.append(lamp)
		add_child(lamp)

func lighting(amount:float) -> void:
	night=amount
	glass.emission_energy_multiplier=.075+night*1.45
	halo.set_shader_parameter("intensity",night)
	haze.visible=night>.001
	for lamp in lights:
		lamp.visible=haze.visible
		lamp.light_energy=night*2.9

func follow(p:Vector2) -> void:
	if night<=.001 or p.distance_squared_to(last)<1.:return
	last=p
	var nearest:Array[Vector3]=[]
	var scores:Array[float]=[]
	for point in flames:
		var d:=p.distance_squared_to(Vector2(point.x,point.z))
		var index:=scores.bsearch(d)
		if index>=lights.size():continue
		scores.insert(index,d)
		nearest.insert(index,point)
		if scores.size()>lights.size():
			scores.pop_back()
			nearest.pop_back()
	for i in lights.size():lights[i].position=nearest[i]-UP*.33
