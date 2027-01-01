extends Node3D
## 静态场景、交通与街坊。所有资源随 Godot 场景打包。
const NeighborWalk=preload("res://snow_street/neighbor_walk.gd")
var quiet_neighbors:=false
const Cycle=preload("res://snow_street/cycle.gd")
@onready var district:Node3D=$District
var surface:ShaderMaterial
var ambience:=ShaderMaterial.new()
var sky_shader:=ShaderMaterial.new()
var pool_shader:=ShaderMaterial.new()
var prize_glass:=ShaderMaterial.new()
var spray:=MultiMesh.new()
var drops:MultiMeshInstance3D
var citrus:=preload("res://snow_street/citrus.gd").new()
var has_swimmers:=false
var compact_street:=false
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
var dining:Array[Node3D]=[]
var trains:Array[Node3D]=[]
var north_cars:Array[Node3D]=[]
var north_delay:=0.
var strollers:Array[Node3D]=[]
var stroller_origins:=PackedVector3Array()
# 各组留在自己的街段，停下看摊时朝柜台转身，横街中间留给玩家。
const STROLLS=[[-28.,-20.,1],[-15.3,-9.4,2],[-5.2,3.4,1],[6.,12.,2],[15.8,24.7,1],[26.3,35.,2],[40.6,50.8,1]]
func _night_walk()->void:
	var id:=0
	stroller_origins.clear()
	for j in STROLLS.size():
		var path:Array=STROLLS[j]
		var phase:=clock*(.174+.009*(j%3))+2.57*j
		var swing:=sin(phase)
		var pace:=cos(phase)
		var x:=lerpf(path[0],path[1],.5+.5*swing)
		var z:=-43.13-.989*smoothstep(.5,1.,absf(swing))
		# 老食客与原有外摆保持原位，散步的街坊沿新桌南侧绕行。
		if j==2:z=lerpf(-40.62,z,smoothstep(2.16,3.69,absf(x+1.)))
		for k in path[2]:
			var body:=strollers[id]
			id+=1
			# 同伴一前一后，停下时并肩。
			var step:=sin(x*6.3+k*1.73)*absf(pace)
			body.position=Vector3(x+.94*k,.019 if body.has_meta(&"winter_kind") else .019+.033*absf(step),z+.58*k)
			stroller_origins.append(body.position)
			body.rotation.y=PI-clampf(pace*3.7,-1.57,1.57)
			if body.has_meta(&"winter_kind"):
				var face_look:=.13*sin(clock*1.72+j) if not quiet_neighbors else 0.
				NeighborWalk.apply(body,x*8.51+k*1.73,absf(pace),clock,face_look,quiet_neighbors)
				continue
			body.get_node("Head").rotation.y=.174*sin(clock*1.8+j)
			for side in [-1,1]:
				var foot:Node3D=body.get_node("Left" if side<0 else "Right")
				foot.position=Vector3(0,.041*maxf(0.,step*side),.114*step*side)
				var paw:Node3D=body.get_node_or_null("PawL" if side<0 else "PawR")
				if paw:paw.position.z=-.091*step*side

var exhaust:=ShaderMaterial.new()
var north_beams:=PackedVector4Array()
# 保持脚底原点。身高和围度分开，头部只跟随部分横向变化。
func dress_neighbor(body:Node3D,id:int,size_factor:float=1.)->void:
	var height:float=[.93,1.06,.86,1.02,.95,1.11,.82,1.03,.9,1.09,.97,.89][id%12]
	var width:float=[1.09,.94,.91,1.13,.88,1.04,.87,.98,1.11,.96,1.07,.92][id%12]
	body.scale=Vector3(width,height,width)*size_factor
	var head:Node3D=body.get_node("Head")
	var roundness:=lerpf(1.,height/width,.56)
	head.scale=Vector3(roundness,1.,roundness)

func _steam()->void:
	var sources:=[Vector3(5.,1.34,-50.983),Vector3(8.2,1.34,-50.983),Vector3(34.54,1.228,-46.86),
		Vector3(-25.154,1.942,-46.321),Vector3(-2.05,1.29,-52.75),Vector3(-.35,1.29,-52.75),
		Vector3(-1.69,1.08,-46.02),Vector3(.9,1.08,-46.02),Vector3(47,1.55,-46.77),
		Vector3(5.94,1.02,-47.16),Vector3(10.45,1.02,-47.16),Vector3(-1,1.04,-43.32)]
	var pots:=sources.size()
	sources.append_array([Vector3(-27.24,9.01,-51.26),Vector3(-3.24,11.93,-51.94),
		Vector3(19.54,6.09,-50.58),Vector3(44.2,9.01,-51.26)])
	if has_swimmers:sources.append(Vector3(10.904,11.065,6.686))
	var mesh:=QuadMesh.new()
	mesh.size=Vector2.ONE
	exhaust.shader=preload("res://snow_street/north_steam.gdshader")
	exhaust.render_priority=122
	mesh.material=exhaust
	var vapor:=MultiMesh.new()
	vapor.transform_format=MultiMesh.TRANSFORM_3D
	vapor.use_custom_data=true
	vapor.mesh=mesh
	vapor.instance_count=sources.size()*6
	for i in vapor.instance_count:
		var p:Vector3=sources[i/6]
		p.x+=.081*((i%3)-1)
		vapor.set_instance_transform(i,Transform3D(Basis.IDENTITY,p))
		vapor.set_instance_custom_data(i,Color(i*.1671,1. if i>=pots*6 else 0.,1. if i/6==3 else (.5 if i/6==pots+4 else .0)))
	var steam:=MultiMeshInstance3D.new()
	steam.multimesh=vapor
	steam.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	steam.extra_cull_margin=4.
	outdoors.add_child(steam)

var north_green:=false
var north_signal:Node3D

func on_north_crossing()->bool:
	return false
const CART_X=[-19.35,-16.65,-9.2,-6.55,5.,8.2,11.4,26.5,29.2,31.9,34.6]

func _make_north()->void:
	# 运营线路统一到北口高架的两条轨道，原河岸列车只保留原始场景资源。
	district.get_node("Tram").hide()
	_steam()
	north_beams.resize(6)
	for id in [0,11,2,10,1,3,11,2,0,1]:
		var guest:Node3D=folk[id].duplicate()
		outdoors.add_child(guest)
		dress_neighbor(guest,strollers.size()+2)
		strollers.append(guest)
	for i in CART_X.size():
		var clerk:Node3D=folk[[2,10,11,3,0,1,11,2,3,10,1][i]].duplicate()
		clerk.rotation=Vector3.ZERO
		clerk.position=Vector3(CART_X[i],.956,-51.7 if i>=4 and i<=6 else -47.58)
		dress_neighbor(clerk,i+3,.805)
		clerk.get_node("Shade").hide()
		outdoors.add_child(clerk)
		keepers.append(clerk)
	for i in 6:
		var vehicle:Node3D=district.get_node("Car%d"%(i%4)).duplicate()
		outdoors.add_child(vehicle)
		north_cars.append(vehicle)
	dining.assign(district.get_node("StoreNorth1/Dining").get_children())
	var car:Node3D=district.get_node("TramNorth")
	trains.append(car)
	for i in range(1,8):
		var copy:Node3D=car.duplicate()
		outdoors.add_child(copy)
		trains.append(copy)

func _move_north()->void:
	# 只延长桥下这一组信号。队尾未过完或领队停下拍照时，车辆仍等在停止线。
	var phase:=fposmod(clock-north_delay,24.)
	if on_north_crossing() and (phase>=7.95 or phase<1.):
		north_delay+=phase-7.95
		phase=7.95
	north_green=phase>=1. and phase<8.
	var aspect:="Cross" if north_green else "Stop" if phase<9. or phase>=23. else "Go" if phase<21. else "Amber"
	var lamp:=district.get_node("LampNorth"+aspect)
	if north_signal!=lamp:
		if north_signal:north_signal.hide()
		north_signal=lamp
		north_signal.show()
	_night_walk()
	exhaust.set_shader_parameter("seconds",clock)
	for v in preload("res://snow_street/north_cars.gd").sample(clock-north_delay):
		var vehicle:=north_cars[v.id]
		vehicle.visible=v.x<126. and v.z> -122.
		vehicle.position=Vector3(v.x,0.,v.z)
		vehicle.rotation.y=v.yaw
		vehicle.get_node("Brake").visible=v.brake
		vehicle.get_node("Tail").visible=not v.brake
		north_beams[v.id]=Vector4(v.x,v.z,v.yaw,1. if v.brake else .17)
	surface.set_shader_parameter("north_beams",north_beams)
	for i in trains.size():
		var sign_x:=1. if i<4 else -1.
		var radius:=60.-2.13*sign_x
		var head:=fposmod(clock*8.6+(103. if i<4 else 47.),286.)-133.
		var s:=(head-11.96*(i%4))*sign_x
		var a:=minf(s/radius,0.)
		var car:=trains[i]
		car.visible=s> -89. and s<106.
		car.position=Vector3(21.+radius*sin(a)+maxf(0.,s),8.832,-122.+radius*cos(a))
		car.rotation.y=a+(0. if i<4 else PI)

var outdoors:=Node3D.new()
var scenery:=Environment.new()

func load_light_grid(source:Node3D,material:ShaderMaterial,inside:bool)->ImageTexture3D:
	var atlas:=Image.new()
	var err:=atlas.load_png_from_buffer(source.get_meta("radiance"))
	assert(err==OK)
	var slices:Array[Image]=[]
	var count:=40 if inside else 32
	var h:=floori(float(atlas.get_height())/count)
	# 按整层二等分，保留垂直 32 层及原有归一化采样坐标，避免跨层混色。
	if compact_street and not inside and atlas.get_width()==400 and h==400:
		h=200
		atlas.resize(200,h*count,Image.INTERPOLATE_BILINEAR)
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
	if compact_street and key=="sky" and image.get_width()==4096:
		image.resize(2048,image.get_height()/2,Image.INTERPOLATE_BILINEAR)
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

# 十三台抓娃娃机共 26 块侧窗。只拆一楼的玻璃，保留原网格、实例矩阵和分区，
# 让其余实体（含阴影通道）能够在着色前剔除已被遮挡的像素。
func _prize_windows()->void:
	prize_glass.shader=preload("res://snow_street/prize_glass.gdshader")
	for part:MultiMeshInstance3D in district.get_node("Hall").find_children("Batch0","MultiMeshInstance3D",true,false):
		var mm:=part.multimesh
		if not mm.use_custom_data or mm.use_colors or mm.transform_format!=MultiMesh.TRANSFORM_3D:continue
		var source:=mm.buffer
		var panes:=PackedFloat32Array()
		var solids:=PackedFloat32Array()
		var first:=0
		# 每条实例由三行变换和一个 RGBA 自定义值构成，末位是材质号。
		for start in range(0,source.size(),16):
			if roundi(source[start+15])!=11:continue
			solids.append_array(source.slice(first,start))
			panes.append_array(source.slice(start,start+16))
			first=start+16
		if panes.is_empty():continue
		solids.append_array(source.slice(first))
		part.multimesh=_window_batch(mm.mesh,solids)
		var glass:=MultiMeshInstance3D.new()
		glass.name="PrizeWindows"
		glass.multimesh=_window_batch(mm.mesh,panes)
		glass.material_override=prize_glass
		glass.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.add_child(glass)

func _window_batch(mesh:Mesh,items:PackedFloat32Array)->MultiMesh:
	var batch:=MultiMesh.new()
	batch.transform_format=MultiMesh.TRANSFORM_3D
	batch.use_custom_data=true
	batch.mesh=mesh
	batch.instance_count=items.size()>>4
	if not items.is_empty():batch.buffer=items
	return batch

func _ready()->void:
	# 除幕墙和娃娃机玻璃外，街景共用一份材质。
	var first:MultiMeshInstance3D=district.find_children("*","MultiMeshInstance3D")[0]
	surface=first.material_override
	_prize_windows()
	add_child(outdoors)
	var volume:=load_light_grid(district,surface,false)
	pool_shader.set_shader_parameter("radiance_grid",volume)
	district.get_node("UpperFront/Glass").material_override.set_shader_parameter("radiance_grid",volume)
	lit_tiles.resize(46)
	surface.set_shader_parameter("tile_glow",lit_tiles)
	for ceiling in ["MusicLid","HallLid"]:district.get_node(ceiling).show()
	for k in ["Stop","Cross","Go","Amber"]:
		district.get_node(k).hide()
		district.get_node("LampNorth"+k).hide()
	for child in district.get_children():
		if child.name.begins_with("Friend"):
			folk[int(child.name.trim_prefix("Friend"))]=child
	for id in folk:dress_neighbor(folk[id],id)
	# 柜台后是与街坊同一套骨架的店员。借用网格，单独摆放和转头。
	for i in 12:
		var clerk:Node3D=folk[[2,10,11,0,3,1,10,2,0,11,1,3][i]].duplicate()
		var row:=floori(i*.5)
		var side:=1. if i%2 else -1.
		var z:=-31.5+7.*row+(10. if row>=3 else 0.)
		clerk.position=Vector3(-49.+6.14*side,.87,z+side*(1.41 if i%3 else .57))
		clerk.rotation.y=-side*PI*.5
		dress_neighbor(clerk,i,.916)
		clerk.get_node("Shade").hide()
		outdoors.add_child(clerk)
		keepers.append(clerk)
	_make_north()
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
	# 手机画面档稍后统一保存和还原原来的视口设置，不先创建一套用不到的采样目标。
	if not compact_street:
		get_viewport().msaa_2d=Viewport.MSAA_DISABLED
		get_viewport().msaa_3d=Viewport.MSAA_2X
	_make_spring()
	_make_snow()
	# 生活场景完成街区布局后再根据新的灯点生成光晕。
	if not has_swimmers:_make_glints()
	tick(0.)

func _make_spring()->void:
	pool_shader.shader=preload("res://snow_street/spring.gdshader")
	var water:=MeshInstance3D.new()
	water.mesh=preload("res://snow_street/winter_joinery.gd").unit("温泉水面原片")
	water.material_override=pool_shader
	water.position=Vector3(17.45,.506,-5.07)
	outdoors.add_child(water)
	drops=MultiMeshInstance3D.new()
	spray.transform_format=MultiMesh.TRANSFORM_3D
	spray.use_colors=true
	var tint:=ShaderMaterial.new()
	tint.shader=preload("res://snow_street/stream.gdshader")
	drops.material_override=tint
	spray.mesh=preload("res://snow_street/winter_joinery.gd").unit("街坊细圆珠")
	spray.instance_count=43
	drops.multimesh=spray
	drops.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	outdoors.add_child(drops)
	for i in 43:
		var c:=Color("a8e5e5") if i<18 else Color("e9fafa")
		if i>=31:
			c=Color("508545") if i%2==0 else Color("ffcc38" if i%4==3 else "f0a425")
		spray.set_instance_color(i,c.srgb_to_linear())

func bead_at(i:int,pos:Vector3,size3:Vector3)->void:
	# 动画给出各轴半径，Blender 共用圆珠的直径是一米。
	spray.set_instance_transform(i,Transform3D(Basis.from_scale(size3*2.),pos))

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
	ambience.set_shader_parameter("halo_strength",.73 if value else .43)
	set_twilight(float(value))

func set_twilight(weight:float)->void:
	if district.has_node("House/Stones"):district.get_node("House/Stones").material_override.set_shader_parameter("night",weight)
	district.get_node("UpperFront/Glass").material_override.set_shader_parameter("night",weight)
	for mat in [surface,sky_shader,glint_mat,pool_shader,prize_glass,drops.material_override,snow.multimesh.mesh.material]:
		mat.set_shader_parameter("night",weight)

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
# 家门口斑马线北端与队伍共用等候区。只让过街街坊在绘制时多走到人行道内侧，
# 路口的信号、行人时序、玩家碰撞及镜头都保持原值。漫步模式没有生活队伍。
var _curb_shift := Vector2.ZERO
var _curb_clock := -INF

func _give_way(body: Node3D, walker: Dictionary) -> float:
	var life = get("sim")
	if life == null: return walker.pace
	var elapsed := clampf(clock - _curb_clock, 0., .2)
	if clock < _curb_clock or clock - _curb_clock > .5: _curb_shift = Vector2.ZERO
	_curb_clock = clock
	var leader: Dictionary = life.actor()
	var dst := Vector2.ZERO
	if leader.zone == 0 and walker.z < 26.8:
		var lead: Vector2 = leader.p
		var near := 1. - smoothstep(1.8, 3.1, lead.distance_to(Vector2(walker.x, 23.5)))
		var side := -1. if lead.x > walker.x else 1.
		if _curb_shift.x != 0.: side = signf(_curb_shift.x)
		dst = Vector2(side * 1.15 * (1. - smoothstep(24.6, 26.8, walker.z)),
			-1.68 * (1. - smoothstep(23.5, 25.1, walker.z))) * near
	var old := _curb_shift
	_curb_shift = old.move_toward(dst, elapsed * 1.65)
	if _curb_shift == Vector2.ZERO: return walker.pace
	body.position += Vector3(_curb_shift.x, 0., _curb_shift.y)
	# 站定时若还在让路或归位，沿用街坊自己的迈步姿态，不让脚底平移。
	var step := old.distance_to(_curb_shift) / maxf(elapsed, .001)
	return maxf(walker.pace, minf(1., step / 1.65))

func tick(dt:float)->void:
	bell_time+=dt
	if not paused: clock+=dt
	var pivot:Node3D=district.get_node("Bell")
	pivot.rotation.z=-sin(bell_time*10.)*exp(-1.71*bell_time)*.586
	if confined:
		_move_north()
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
	_move_north()
	for i in dining.size():
		var person:=dining[i]
		var t:=clock*(3.8+i*.41 if i<2 else 1.4+i*.065)+i*2.51
		if i<2:
			person.position=Vector3(.076*sin(t),.034*(1.+cos(t)),.036*sin(t*.87))
		else:
			var sip:=smoothstep(.32,.98,sin(t))
			person.position=Vector3(.016*sin(t),.024*sip,.027*sip)
	for i in keepers.size():
		var clerk:Node3D=keepers[i]
		if not clerk.visible:continue
		var t:=clock*(.65+.043*(i%6))+i*4.3
		var calling:=smoothstep(.62,.97,sin(t))
		var arm:=sin(t*(2.5+.257*(i%4)))
		var head:Node3D=clerk.get_node("Head")
		head.rotation.y=.105*sin(t)+.109*sin(2.1*t+i)*calling
		head.rotation.x=.052*(1.-calling)-.038*calling
		head.position.y=.006*sin(t*2.4)+.008*calling
		var paw:Node3D=clerk.get_node_or_null("PawR")
		if paw:paw.position.y=calling*(.126+.04*arm) if i%3!=1 else .068*(1.+arm)
	for a in state.walkers:
		var body:Node3D=folk[a.n]
		body.position=Vector3(a.x,0,a.z)
		var pace:float=_give_way(body,a) if a.n==2 else a.pace
		body.rotation.y=a.a
		if body.has_meta(&"winter_kind"):
			NeighborWalk.apply(body,a.step,pace,clock,a.get("look",0.),quiet_neighbors)
			continue
		var stride:float=sin(a.step)*pace
		var bob:float=.024*absf(stride)+.005*sin(2.7*clock+a.n)
		body.get_node("Head").rotation.y=a.get("look",0.)+.085*sin(1.39*clock+1.7*a.n)+.055*stride
		var tail:Node3D=body.get_node_or_null("Tail")
		if tail:tail.rotation.y=.12*sin(clock*3.66+a.n)
		for bone in ["Head","Torso","PawL","PawR","Tail"]:
			if body.has_node(bone):body.get_node(bone).position.y=bob
		for sign_i in [-1,1]:
			var foot:Node3D=body.get_node("Left" if sign_i<0 else "Right")
			foot.position=Vector3(0,maxf(0.,sign_i*cos(a.step))*.05*pace,.107*stride*sign_i)
			var paw:Node3D=body.get_node_or_null("PawL" if sign_i<0 else "PawR")
			if paw:paw.position.z=-.084*stride*sign_i
