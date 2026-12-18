extends SceneTree
## 走街机位、昼夜和水景的同位置复查。只在隔离桌面记录画面。
var town=preload("res://mill_hills/hills.tscn").instantiate()
var failed:=0
const STOPS:=[
	["home",Vector2(119,31.25),0.],
	["steps",Vector2(119,39),PI],
	["fountain",Vector2(137,81.4),-.76],
	["lake",Vector2(155,64),PI*.5],
	["arch",Vector2(48.6,91),0.],
	["lane",Vector2(120.4,92),.18],
	["square",Vector2(128,120),-.47],
	["bridge",Vector2(183,100),1.32],
	["quay",Vector2(174,136.8),-1.12],
	["gallery",Vector2(134,46.5),PI*.5],
	["shops",Vector2(110,97.5),.31],
	["mills",Vector2(63.1,56.6),1.24]]
func _initialize() -> void:
	_run.call_deferred()
func check(ok:bool,msg:String) -> void:
	if ok:return
	push_error(msg)
	failed+=1
func shot(label:String) -> void:
	if DisplayServer.get_name()=="headless":return
	for i in 3:await process_frame
	await RenderingServer.frame_post_draw
	var pic:=root.get_texture().get_image()
	check(pic.save_png("res://builds/verify/eye_"+label+".png")==OK,"无法保存 "+label)
func _key(key:Key) -> void:
	var event:=InputEventKey.new()
	event.keycode=key
	event.pressed=true
	town._input(event)
	town._process(0.)

# 用斜向房屋验证图集换行、背墙方向和远近层顺序，避免某个邻居的窗影贴到本栋。
func _facades() -> void:
	const HouseKit=preload("res://mill_hills/house_kit.gd")
	var center:=Vector3(49,3,30)
	var axes:=Basis(Vector3.UP,.7)
	var kit:=HouseKit.new(center,axes,10.,8.)
	var atlas:=HouseKit.new_atlas(5)
	var mesh:=MeshInstance3D.new()
	for i in 4:
		var side:=axes*Basis(Vector3.UP,[0.,PI,PI*.5,-PI*.5][i])
		var depth:=4. if i<2 else 5.
		for z:float in [.18+i*.12,.05]:
			kit.box(center+side*Vector3(0.,2.,depth+z),Vector3(.72,.45,.12),Color.WHITE,side)
	kit.stamp(atlas,4,mesh)
	mesh.free()
	for i in 4:
		var x:=int((i+.5)*HouseKit.SIDE)
		var y:=int(HouseKit.SIDE*.25)
		check(atlas.get_pixel(x,y).r==0.,"跨栋采样 "+str(i))
		check(absf(atlas.get_pixel(x,y+HouseKit.SIDE).r-(.24+i*.12))<.014,"构件深度或方向错误 "+str(i))
	var glass:=HouseKit.new(center,axes,10.,8.)
	glass.box(center,Vector3(1.5,1.25,.12),Color(1.,.82,.45,.08),axes)
	check(glass._indices.size()==36,"玻璃被误倒角")
	check(kit._indices.size()==8*44*3,"木梁未生成倒角")
	for i in glass._inks.size():check(is_equal_approx(glass._inks[i].a,.08),"玻璃标记丢失")

func _motion() -> void:
	_key(KEY_1)
	var wide:float=town.view.size
	_key(KEY_E)
	for i in 17:
		town._process(.03)
		check(town.view.size<=wide+.01,"近看途中镜头先退远")
	check(town.view.size<wide and town.focus=="05","近看没有拉近")
	_key(KEY_ESCAPE)
	town._process(.55)
	_key(KEY_7)
	var center:Vector3=town.basin.global_position+Vector3.UP
	check(town.view.is_position_in_frustum(center),"定位 7 没有对准喷泉")
	var jets=town.basin.jets
	var stream:MultiMesh=jets.get_node("Stream").multimesh
	var rings:MultiMesh=jets.get_node("Rings").multimesh
	# 无头后端不保存 MultiMesh 实例矩阵。时间、数量和参数在两种后端都测。
	var rendered:=DisplayServer.get_name()!="headless"
	var tip:=stream.get_instance_transform(3)
	var ring:=rings.get_instance_transform(0)
	check(stream.instance_count==185 and rings.instance_count==10,"水柱或落水环缺失")
	if rendered:
		for j in 5:
			var high:=0.
			for i in jets.BEADS:
				high=maxf(high,stream.get_instance_transform(j*jets.BEADS+i).origin.y)
			# 飞行时间在 1.014–1.20 秒内变化，理论峰高约 1.93–2.42 米。
			check(high>1.89 and high<2.5,"第 %d 道水柱峰高异常 %.3f 米" % [j+1,high])
	var start:float=town.water_time
	_key(KEY_TAB)
	town._process(.82)
	check(town.water_time==start and jets.elapsed==start and stream.get_instance_transform(3)==tip,"大地图未暂停水面")
	_key(KEY_TAB)
	town._process(.25)
	check(is_equal_approx(town.water_time,start+.25),"关图后水面未继续")
	check(jets.elapsed==town.water_time,"水柱时钟不同步")
	if rendered:check(stream.get_instance_transform(3)!=tip and rings.get_instance_transform(0)!=ring,"水柱和水环未继续")
	for mat:ShaderMaterial in [town.canopy,town.meadow]:
		check(is_equal_approx(mat.get_shader_parameter("wind_time"),town.water_time),"草木时钟不同步")
	for mat:ShaderMaterial in [town.landscape,town.basin.water]:
		check(is_equal_approx(mat.get_shader_parameter("water_time"),town.water_time),"水面时钟不同步")

# 近景巡检临时使用固定机位，保留周边建筑与阴影，隐藏队伍以免遮住货架。
func _village(film:bool) -> void:
	const DIR:="res://builds/verify/hills_village_clip"
	const SHOTS:=["pastry","train","stalls","orchard","willow","lakewalk"]
	if film:DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	town.party.visible=false
	town.minutes=540.
	town._lighting()
	town.view.fov=45.
	for item in [
		["pastry",117.05,94.,1.42,1.35,1.23,4.35],
		["train",102.54,93.,1.52,.7,.58,3.58],
		["bakery",114.19,29.,1.41,1.19,.67,3.97],
		["herbs",78.15,117.,1.53,-.58,.46,3.73],
		["stalls",224.5,132.,1.24,2.4,1.15,6.85],
		["bottles",234.5,128.,1.2,-1.1,.8,5.28],
		["ice",215.,130.,1.12,.64,.9,5.5],
		["old_oak",128.,113.,3.91,9.4,1.55,12.9],
		["orchard",230.,183.,2.44,-5.5,1.48,8.82],
		["willow",146.5,178.5,2.2,6.2,1.7,9.85],
		["path",120.7,39.1,.19,2.5,2.2,3.85],
		["hill",178.,100.,1.45,4.3,1.25,6.],
		["tower",81.5,17.,2.,3.,1.42,10.],
		["lakewalk",135.,81.,.32,-4.6,1.6,2.8]]:
		var aim:Vector3=town.xyz(Vector2(item[1],item[2]),item[3])
		town.view.position=aim+Vector3(item[4],item[5],item[6])
		town.view.look_at(aim)
		await shot("detail_"+item[0])
		if film and item[0] in SHOTS:
			for i in 60:
				var t:=smoothstep(0.,1.,i/59.)
				town.advance_outdoors(1./24.)
				var arm:=Vector3(item[4],item[5],item[6]).rotated(Vector3.UP,(t-.5)*.286)
				town.view.position=aim+arm*(1.05-.11*t)
				town.view.look_at(aim)
				await RenderingServer.frame_post_draw
				var img:=root.get_texture().get_image()
				var frame:=SHOTS.find(item[0])*60+i
				check(img.save_png(DIR+"/%03d.png"%frame)==OK,"保存近景帧失败")
	for id in ["N07","N36","N31","L06","H02","H11","N23","N42"]:
		var h:Dictionary=town.sites[id]
		var axes:=Basis(Vector3.UP,deg_to_rad(-h.angle))
		var side:=1. if int(id.right(2))%2 else -1.
		if h.kind=="门":side=-side
		var aim:Vector3=town.xyz(h.door,1.47)+axes.x*h.size.x*.305*side
		town.view.position=aim+axes*Vector3(.52,.44,3.34)
		town.view.look_at(aim)
		await shot("detail_"+id)
	town.party.visible=true

# 街头原机位转镜，每站四秒。最后一站加快从傍晚到亮灯的时间。
func _finish_clip() -> void:
	var dir:="res://builds/verify/hills_finish_clip"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	var frame:=0
	for label in ["home","bridge","shops"]:
		var stop:Array=STOPS.filter(func(item):return item[0]==label).front()
		town.reset_at(stop[1])
		town.scenic_offset=Vector3.ZERO
		town.party.place(town,stop[1],stop[2])
		for i in 96:
			var t:=smoothstep(0.,1.,i/95.)
			town.minutes=lerpf(974.,1140.,t) if label=="shops" else 540.
			town.yaw=stop[2]+(t-.5)*(.55 if label=="home" else .34)
			town._process(0. if i==0 else 1./24.)
			await RenderingServer.frame_post_draw
			var pic:=root.get_texture().get_image()
			check(pic.save_png(dir+"/%03d.png"%frame)==OK,"保存街头转镜失败")
			frame+=1

# 可选实机录制。近看段固定观察池心，末段回到廊下正常跟随机位。
func _clip() -> void:
	var dir:="res://builds/verify/hills_clip"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir))
	for frame in 216:
		var seconds:=frame/24.
		if frame==0:
			_key(KEY_7)
			town.minutes=540.
		if frame==60:town.party.visible=false
		if frame==144:
			town.reset_at(Vector2(134,46.5))
			town.yaw=PI*.5
			town.party.place(town,town.pos,town.yaw)
			town.party.visible=true
		if frame>=60 and frame<144:
			town.minutes=lerpf(990.,1200.,smoothstep(3.7,5.35,seconds))
		if frame>=144:town.yaw=PI*.5-.07+.085*sin((seconds-6.)*1.43)
		town._process(1./24.)
		if frame>=60 and frame<144:
			var target:Vector3=town.basin.position+Vector3.UP*.98
			var arm:=Vector3(0.,2.2,6.6).rotated(Vector3.UP,-.76+(seconds-2.5)*.14)
			town.view.position=target+arm
			town.view.fov=47.
			town.view.look_at(target)
		await RenderingServer.frame_post_draw
		var pic:=root.get_texture().get_image()
		check(pic.save_png(dir+"/%03d.png"%frame)==OK,"保存演示帧失败")

func _run() -> void:
	root.add_child(town)
	await process_frame
	town.set_process(false)
	town.hud.visible=false
	print("Street lamps ",town.lamp_points.size())
	check(town.lamp_points.size()>=65,"路灯不足")
	for p:Vector2 in town.lamp_points:check(not town.walkable(p),"柱脚缺碰撞 "+str(p))
	_facades()
	_motion()
	town.hud.visible=false
	for entry in STOPS:
		var label:String=entry[0]
		var at:Vector2=entry[1]
		town.reset_at(at)
		check(town.pos==at,label+" 定位失败")
		town.scenic_offset=Vector3.ZERO
		town.yaw=entry[2]
		town.party.place(town,at,town.yaw)
		town.minutes=540.
		town._process(0.)
		check(town.view.projection==Camera3D.PROJECTION_PERSPECTIVE,label+" 未使用街头镜头")
		check(not town.street_lamps.haze.visible and not town.pool_light.visible,"白天未熄灯")
		await shot(label)
		if label=="fountain":
			town._process(.23)
			await shot("fountain_motion")
		town.minutes=1200.
		town._lighting()
		check(town.street_lamps.haze.visible and town.pool_light.visible,"夜晚未点灯")
		check(town.street_lamps.lights.size()==5,"路灯补光灯池异常")
		await shot(label+"_night")
	if DisplayServer.get_name()!="headless":
		match OS.get_environment("NOBI_HILLS_CLIP"):
			"1":await _clip()
			"finish":await _finish_clip()
			"village","village_film":await _village(OS.get_environment("NOBI_HILLS_CLIP")=="village_film")
	print("WALK failures=",failed)
	quit(int(failed>0))
