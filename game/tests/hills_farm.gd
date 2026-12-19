extends SceneTree
## 检查田园近景、草木锚点、分时动作和真实渲染画面。截图只由隔离脚本触发。
var town=preload("res://mill_hills/hills.tscn").instantiate()
var failed:=0

func _initialize() -> void:
	_run.call_deferred()

func check(ok:bool,msg:String) -> void:
	if ok:return
	push_error(msg)
	failed+=1

func tap(key:Key) -> void:
	var e:=InputEventKey.new()
	e.keycode=key
	e.pressed=true
	town._input(e)
	town._process(0.)

func shot(label:String) -> void:
	if DisplayServer.get_name()=="headless":return
	for i in 3:await process_frame
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	check(img.save_png("res://builds/verify/farm_"+label+".png")==OK,"截图失败 "+label)

func _sample(label:String) -> void:
	if DisplayServer.get_name()=="headless":return
	# 固定机位连续渲染，跳过首次管线创建。帧间隔包含垂直同步和系统调度。
	var elapsed:=PackedInt64Array()
	var last:=Time.get_ticks_usec()
	for i in 32:
		town._process(1./30.)
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		if i>=8:elapsed.append(now-last)
		last=now
	elapsed.sort()
	print(label," median interval ms=",elapsed[12]*.001,
		" calls=",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		" primitives=",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	if OS.get_environment("NOBI_HILLS_CLIP")!="farm":return
	var directory:="res://builds/verify/farm_clip/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	town.water_time=0.
	for frame in 120:
		town._process(1./24.)
		await RenderingServer.frame_post_draw
		var img:=root.get_texture().get_image()
		var number:=frame+(120 if label=="sheep" else 0)
		check(img.save_png(directory+"%03d.png"%number)==OK,"画面序列写入失败")

# 真实渲染时逐株读取实例矩阵，核对完整外景加载后的路面、牧场和土壤。
func _planted() -> void:
	if DisplayServer.get_name()=="headless":return
	var count:=0
	var bad:=0
	for patch:MultiMeshInstance3D in town.get_node("Wheat").get_children():
		var mm:=patch.multimesh
		for i in mm.instance_count:
			var xform:=patch.global_transform*mm.get_instance_transform(i)
			var p:=Vector2(xform.origin.x,xform.origin.z)
			if not xform.is_finite() or absf(town.ground_y(p)-xform.origin.y)>.002 or not town.walkable(p) or town._surface[town._surface_index(p)]!=0 or (p.x>=9. and p.y>=195.):
				bad+=1
			count+=1
	check(count>0 and bad==0,"麦田落点异常 %d/%d"%[bad,count])
	print("Wheat rendered instances=",count," invalid=",bad)

func _weights() -> void:
	for label in ["RoseWalk","Shoreline","WaterLilies","KitchenGardens","FlowerBorders","Square","HillsideSpring"]:
		var obj:MeshInstance3D=town.get_node(label)
		check(obj.material_override==town.plant_material,label+" 未接风场")
		var uv:PackedVector2Array=obj.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
		var fixed:=0
		var tips:=0
		for v in uv:
			if v.x>=0.:fixed+=1
			elif v.x<-.01:tips+=1
		check(fixed>0 and tips>0,label+" 根部和叶尖权重缺失")
		print(label," fixed=",fixed," tips=",tips)
	var walls:=0
	var verge:=0
	for obj in town.get_children():
		if not obj is MeshInstance3D:continue
		if obj.material_override==town.house_finish:
			for uv:Vector2 in obj.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]:
				if uv.x<-.001:
					walls+=1
					break
		elif str(obj.name).begins_with("Verge_"):
			check(obj.material_override==town.plant_material,"路缘材质")
			verge+=1
	check(walls>0 and verge>0,"未找到沿墙绿植或路缘")
	print("wind on facades=",walls," verge batches=",verge)

func _run() -> void:
	var start:=Time.get_ticks_msec()
	root.add_child(town)
	await process_frame
	town.set_process(false)
	print("Scene load + first frame ms=",Time.get_ticks_msec()-start)
	town.hud.visible=false
	_weights()
	_planted()
	check(town.hoofprints.size()==24,"蹄印数")
	check(town.flock.butterflies.size()==8,"粉蝶数")
	town.water_time=0.
	tap(KEY_F4)
	check(town.pos==town.FIELD_PATH,"田埂位置不可达")
	for foot:Vector3 in town.party.soles:
		check(town.walkable(Vector2(foot.x,foot.z)),"田埂队员落点受阻 "+str(foot))
	check(town.view.projection==Camera3D.PROJECTION_PERSPECTIVE,"近景透视")
	await shot("wheat")
	town._process(1.18)
	await shot("wave")
	await _sample("wheat")
	var wing:Transform3D=town.flock.wings[0].global_transform
	tap(KEY_TAB)
	tap(KEY_F4)
	town._process(.46)
	check(town.pos==town.FIELD_PATH and wing==town.flock.wings[0].global_transform,"开图期间近景跳转或粉蝶移动")
	tap(KEY_TAB)
	town.hud.visible=false
	town._process(.36)
	check(wing!=town.flock.wings[0].global_transform,"关图后粉蝶未恢复")
	tap(KEY_F4)
	check(town.pos==town.FOLD_PATH,"羊圈位置不可达")
	for foot:Vector3 in town.party.soles:
		check(town.walkable(Vector2(foot.x,foot.z)),"羊圈队员落点受阻 "+str(foot))
	town.water_time=.1
	town._process(0.)
	await shot("feeding")
	town._process(4.)
	await shot("sheep")
	await _sample("sheep")
	tap(KEY_T)
	await shot("night")
	tap(KEY_T)
	tap(KEY_HOME)
	check(town.scenic_offset==Vector3.ZERO,"复位失败")
	tap(KEY_F4)
	check(town.pos==town.FIELD_PATH,"田园巡览未循环")
	var mouse:=InputEventMouseMotion.new()
	mouse.relative=Vector2(51,0)
	town.rotating=true
	town._input(mouse)
	town.rotating=false
	town._process(.04)
	check(town.scenic_offset==Vector3.ZERO,"转镜后未回到跟随")
	# 专用量尺镜头，截取同一只羊和麦穗在近处的轮廓。
	town.party.visible=false
	town.view.fov=38.
	var animal:Node3D=town.flock.root.get_child(1)
	var focus:=animal.global_position+Vector3.UP*.877
	town.view.position=focus+animal.basis*Vector3(2.27,.58,2.56)
	town.view.look_at(focus)
	await shot("portrait")
	var grain:Vector3=town.xyz(Vector2(98,188),.75)
	town.view.position=grain+Vector3(1.28,.69,1.46)
	town.view.look_at(grain)
	await shot("ears")
	print("Farm failed=",failed)
	quit(int(failed>0))
