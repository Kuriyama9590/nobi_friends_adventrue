extends Node3D
## 静态场景、交通与街坊。所有资源随 Godot 场景打包。
const Cycle=preload("res://snow_street/cycle.gd")
@onready var district:Node3D=$District
var surface:ShaderMaterial
var ambience:=ShaderMaterial.new()
var sky_shader:=ShaderMaterial.new()
var pool_shader:=ShaderMaterial.new()
var spray:=MultiMesh.new()
var citrus:=preload("res://snow_street/citrus.gd").new()
var has_swimmers:=false
var last_time:=-INF
var confined:=false
var last_snow:=Vector3.INF
var last_flake_time:=-INF
var snow:MultiMeshInstance3D
var night:=false
var folk:Dictionary={}
var state:Dictionary
var clock:=2.9
var bell_time:=10.0
var paused:=false
var current_lights:Node3D
var keepers:=[]
var outdoors:=Node3D.new()
var scenery:=Environment.new()

func load_light_grid(source:Node3D,material:ShaderMaterial,inside:bool)->ImageTexture3D:
	var atlas:=Image.new()
	var err:=atlas.load_png_from_buffer(source.get_meta("radiance"))
	assert(err==OK)
	var slices:Array[Image]=[]
	var count:=40 if inside else 32
	var h:=floori(float(atlas.get_height())/count)
	for i in count:
		slices.append(atlas.get_region(Rect2i(0,i*h,atlas.get_width(),h)))
	var grid:=ImageTexture3D.new()
	err=grid.create(atlas.get_format(),atlas.get_width(),h,count,false,slices)
	assert(err==OK)
	material.set_shader_parameter("radiance_grid",grid)
	material.set_shader_parameter("house_grid",inside)
	return grid

func texture_for(key:String)->ImageTexture:
	var image:=Image.new()
	var error:=image.load_png_from_buffer(district.get_meta(key))
	assert(error==OK)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

func _ready()->void:
	# 除透明幕墙外，街景共用这一份场景内材质，图集也能在编辑器直接显示。
	var first:MultiMeshInstance3D=district.find_children("*","MultiMeshInstance3D")[0]
	surface=first.material_override
	add_child(outdoors)
	var volume:=load_light_grid(district,surface,false)
	pool_shader.set_shader_parameter("radiance_grid",volume)
	district.get_node("UpperFront/Glass").material_override.set_shader_parameter("radiance_grid",volume)
	lit_tiles.resize(46)
	surface.set_shader_parameter("tile_glow",lit_tiles)
	for ceiling in ["MusicLid","HallLid"]:district.get_node(ceiling).show()
	for k in ["Stop","Cross","Go","Amber"]:
		district.get_node(k).hide()
	for child in district.get_children():
		if child.name.begins_with("Friend"):
			folk[int(child.name.trim_prefix("Friend"))]=child
	# 柜台后是与街坊同一套骨架的店员。借用网格，单独摆放和转头。
	for i in 12:
		var clerk:Node3D=folk[[2,10,11,0,3,1,10,2,0,11,1,3][i]].duplicate()
		var row:=floori(i*.5)
		var side:=1. if i%2 else -1.
		var z:=-31.5+7.*row+(10. if row>=3 else 0.)
		clerk.position=Vector3(-49.+6.14*side,.943,z+(.73 if i%3 else -.79))
		clerk.rotation.y=-side*PI*.5
		clerk.scale=Vector3.ONE*1.24
		clerk.get_node("Shade").hide()
		outdoors.add_child(clerk)
		keepers.append(clerk)
	sky_shader.shader=preload("res://snow_street/sky.gdshader")
	sky_shader.set_shader_parameter("panorama",texture_for("sky"))
	var env:=scenery
	env.background_mode=Environment.BG_SKY
	env.sky=Sky.new()
	env.sky.sky_material=sky_shader
	env.tonemap_mode=Environment.TONE_MAPPER_LINEAR
	env.glow_enabled=true
	env.glow_intensity=.58
	env.glow_bloom=.085
	env.glow_blend_mode=Environment.GLOW_BLEND_MODE_ADDITIVE
	var backdrop:=WorldEnvironment.new()
	backdrop.environment=env
	add_child(backdrop)
	get_viewport().msaa_2d=Viewport.MSAA_DISABLED
	get_viewport().msaa_3d=Viewport.MSAA_2X
	_make_spring()
	_make_snow()
	_make_glints()
	tick(0.)

func _make_spring()->void:
	pool_shader.shader=preload("res://snow_street/spring.gdshader")
	var water:=MeshInstance3D.new()
	var plane:=PlaneMesh.new()
	plane.size=Vector2(5.65,4.16)
	plane.subdivide_width=62
	plane.subdivide_depth=44
	water.mesh=plane
	water.material_override=pool_shader
	water.position=Vector3(17.45,.506,-5.07)
	outdoors.add_child(water)
	var drops:=MultiMeshInstance3D.new()
	spray.transform_format=MultiMesh.TRANSFORM_3D
	spray.use_colors=true
	var bead:=SphereMesh.new()
	bead.radial_segments=16
	bead.rings=8
	bead.radius=1.
	bead.height=2.
	var tint:=ShaderMaterial.new()
	tint.shader=preload("res://snow_street/stream.gdshader")
	bead.material=tint
	spray.mesh=bead
	spray.instance_count=43
	drops.multimesh=spray
	outdoors.add_child(drops)
	for i in 43:
		var c:=Color("a8e5e5") if i<18 else Color("e9fafa")
		if i>=31:
			c=Color("508545") if i%2==0 else Color("ffcc38" if i%4==3 else "f0a425")
		spray.set_instance_color(i,c.srgb_to_linear())

func bead_at(i:int,pos:Vector3,size3:Vector3)->void:
	spray.set_instance_transform(i,Transform3D(Basis.from_scale(size3),pos))

func flow()->void:
	var feed:=Vector3(19.22,.506,-6.03)
	for i in 18:
		var u:=i/17.
		var r:=.041+.022*u+.009*sin(clock*15.-u*19.)
		bead_at(i,feed+Vector3(.009*sin(u*9.+clock*6.),.737*(1.-u),.067*sin(PI*u)),Vector3(r,.063,r))
	for i in 13:
		var a:=i*2.4
		var r:=.13+.064*sin(clock*5.2+i*.96)
		bead_at(18+i,feed+Vector3(cos(a)*r,.023+.019*sin(clock*6.+i),sin(a)*r),Vector3(.03,.024,.03))
	if not has_swimmers:float_citrus(PackedVector3Array())

func float_citrus(bodies:PackedVector3Array)->void:
	citrus.step(clock,bodies)
	for i in 6:
		var q:Vector2=citrus.points[i]+citrus.CENTER
		var p:=Vector3(q.x,.553+.015*sin(6.*q.x+q.y*4.+1.62*clock),q.y)
		bead_at(31+i*2,p,Vector3(.105,.093,.105))
		bead_at(32+i*2,p+Vector3(.023,.088,0),Vector3(.042,.017,.023))

var glints:=MultiMeshInstance3D.new()
var glint_mat:=ShaderMaterial.new()
func _make_glints()->void:
	var points:PackedVector4Array=district.get_meta("bulbs",PackedVector4Array())
	var colors:PackedColorArray=district.get_meta("bulb_colors",PackedColorArray())
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	mm.use_custom_data=true
	mm.mesh=QuadMesh.new()
	mm.instance_count=points.size()
	for i in points.size():
		var p:=points[i]
		var c:=colors[i]
		c.a=p.w
		mm.set_instance_transform(i,Transform3D(Basis.IDENTITY,Vector3(p.x,p.y,p.z)))
		mm.set_instance_custom_data(i,c)
	glints.multimesh=mm
	glint_mat.shader=preload("res://snow_street/lamplight.gdshader")
	glint_mat.render_priority=121
	glints.material_override=glint_mat
	glints.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glints)

func _make_snow()->void:
	snow=MultiMeshInstance3D.new()
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	var flake:=QuadMesh.new()
	var ice:=ShaderMaterial.new()
	ice.shader=preload("res://snow_street/flurries.gdshader")
	ice.set_shader_parameter("lamps",surface.get_shader_parameter("lights"))
	ice.render_priority=124
	flake.material=ice
	mm.mesh=flake
	mm.instance_count=1430
	for i in mm.instance_count:mm.set_instance_transform(i,Transform3D.IDENTITY)
	snow.multimesh=mm
	snow.custom_aabb=AABB(Vector3(-24,-1,-24),Vector3(48,16,48))
	snow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(snow)

func snowfall(eye:Vector3)->void:
	if last_flake_time==clock and last_snow==eye:return
	last_flake_time=clock
	last_snow=eye
	snow.position=Vector3(eye.x,0.,eye.z)
	snow.multimesh.mesh.material.set_shader_parameter("center",eye)
	snow.multimesh.mesh.material.set_shader_parameter("seconds",clock)

func set_night(value:bool)->void:
	night=value
	if district.has_node("House/Stones"):district.get_node("House/Stones").material_override.set_shader_parameter("night",float(value))
	ambience.set_shader_parameter("halo_strength",.73 if value else .43)
	district.get_node("UpperFront/Glass").material_override.set_shader_parameter("night",float(night))
	for mat in [surface,sky_shader,glint_mat,pool_shader,spray.mesh.material,snow.multimesh.mesh.material]:
		mat.set_shader_parameter("night",float(night))

# 只记录亮过的地砖。所有角色共用，单次上传，不把短暂的光效写入存档。
var lit_tiles:=PackedFloat32Array()
var glowing:=false
var contacts:=0
func press_tiles(pos:Vector2)->void:
	if absf(pos.y+45.36)>.546:return
	var x:=pos.x+49.
	var cell:=roundi((absf(x)-3.93)/.381)
	if cell<0 or cell>=23:return
	contacts|=1<<(cell+(23 if x>0 else 0))

func flush_tiles(dt:float)->void:
	if not glowing and not contacts:return
	glowing=false
	for i in 46:
		if contacts&(1<<i):lit_tiles[i]=1.
		else:lit_tiles[i]=maxf(0.,lit_tiles[i]-dt*1.33)
		if lit_tiles[i]>0.:glowing=true
	contacts=0
	surface.set_shader_parameter("tile_glow",lit_tiles)

var headlamps:=PackedVector4Array([Vector4.ZERO,Vector4.ZERO,Vector4.ZERO,Vector4.ZERO])
func tick(dt:float)->void:
	bell_time+=dt
	if not paused: clock+=dt
	var pivot:Node3D=district.get_node("Bell")
	pivot.rotation.z=-sin(bell_time*10.)*exp(-1.71*bell_time)*.586
	if confined:
		state=Cycle.sample(clock)
		surface.set_shader_parameter("seconds",clock)
		return
	if last_time==clock:return
	last_time=clock
	flow()
	state=Cycle.sample(clock)
	for mat in [surface,glint_mat,pool_shader]: mat.set_shader_parameter("seconds",clock)
	var light_name:String="Cross" if state.walk else {"red":"Stop","green":"Go","amber":"Amber"}[state.light]
	var next:Node3D=district.get_node(light_name)
	if next!=current_lights:
		if current_lights:current_lights.hide()
		current_lights=next
		next.show()
	for i in 4:district.get_node("Car%d"%i).hide()
	for i in 4:headlamps[i]=Vector4(256.,0.,0.,0.)
	for v in state.cars:
		var car:Node3D=district.get_node("Car%d"%posmod(v.id,4))
		var s:float=maxf(0.,v.x-99.)
		var bend:=minf(PI*.5,s/12.)
		car.position=Vector3(minf(v.x,99.)+12.*sin(bend),0,14.8+12.*cos(bend)-maxf(0.,s-6.*PI))
		car.rotation.y=bend
		car.get_node("Brake").visible=v.speed<.24
		car.get_node("Tail").visible=v.speed>=.24
		car.show()
		headlamps[posmod(v.id,4)]=Vector4(car.position.x,car.position.z,bend,1. if v.speed<.24 else .23)
	surface.set_shader_parameter("headlamps",headlamps)
	var tram:Node3D=district.get_node("Tram")
	tram.position.x=30.+fposmod(clock*3.6+42.,106.)
	tram.visible=tram.position.x>59. and tram.position.x<116.
	for i in keepers.size():
		var clerk:Node3D=keepers[i]
		clerk.get_node("Head").rotation.y=.33*sin(clock*1.05+i*5.)
		clerk.get_node("Head").position.y=.023*sin(clock*2.74+i)
		var paw:Node3D=clerk.get_node_or_null("PawR")
		if paw:paw.position.y=.15*maxf(.0,sin(clock*2.26+i*3.))
	for a in state.walkers:
		var body:Node3D=folk[a.n]
		body.position=Vector3(a.x,0,a.z)
		body.rotation.y=a.a
		var stride:float=sin(a.step)*a.pace
		var bob:float=.024*absf(stride)+.005*sin(2.7*clock+a.n)
		body.get_node("Head").rotation.y=a.get("look",0.)+.085*sin(1.39*clock+1.7*a.n)+.055*stride
		var tail:Node3D=body.get_node_or_null("Tail")
		if tail:tail.rotation.y=.12*sin(clock*3.66+a.n)
		for bone in ["Head","Torso","PawL","PawR","Tail"]:
			if body.has_node(bone):body.get_node(bone).position.y=bob
		for sign_i in [-1,1]:
			var foot:Node3D=body.get_node("Left" if sign_i<0 else "Right")
			foot.position=Vector3(0,maxf(0.,sign_i*cos(a.step))*.05*a.pace,.107*stride*sign_i)
			var paw:Node3D=body.get_node_or_null("PawL" if sign_i<0 else "PawR")
			if paw:paw.position.z=-.084*stride*sign_i
