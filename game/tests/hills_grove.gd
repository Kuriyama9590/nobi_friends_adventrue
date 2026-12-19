extends SceneTree
## 只通过 verify_render.ps1 在隔离桌面截取同一批花草和树木的近景与街头机位。
var town=preload("res://mill_hills/hills.tscn").instantiate()
var failed:=0

func _initialize() -> void:
	_run.call_deferred()

func shot(label:String) -> void:
	if DisplayServer.get_name()=="headless":return
	for i in 3:await process_frame
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	if img.save_png("res://builds/verify/grove_"+label+".png")!=OK:
		push_error("无法写入 "+label)
		failed+=1

func check(ok:bool,msg:String) -> void:
	if ok:return
	push_error(msg)
	failed+=1

func key(code:Key) -> void:
	var event:=InputEventKey.new()
	event.keycode=code
	event.pressed=true
	town._input(event)
	town._process(0.)

func _run() -> void:
	root.add_child(town)
	await process_frame
	town.set_process(false)
	town.hud.visible=false
	town.minutes=540.
	await _tour(KEY_B,town.GROVES,["pine","pink","green","wood"])
	await _tour(KEY_N,town.MEADOWS,["daisy","buttercup","coral"])
	key(KEY_C)
	check(not town.street_view and town.view.size>=6.5,"退出花草特写时沿用了微距")
	key(KEY_C)
	key(KEY_HOME)
	check(town.scenic_offset==Vector3.ZERO,"复位失败")
	key(KEY_H)
	check(town.guide.position.x>=0. and town.guide.get_rect().end.x<=1280.,"操作提示越界 "+str(town.guide.size))
	key(KEY_F4)
	check(town.pos==town.FIELD_PATH,"田园巡览受影响")
	key(KEY_F3)
	check(town.pos==town.SCENERY[0][0],"外景巡览受影响")
	print("Grove views=",town.GROVES.size()+town.MEADOWS.size()," failed=",failed)
	quit(int(failed>0))

func _tour(code:Key,stops:Array,labels:Array) -> void:
	for i in labels.size():
		town.water_time=0.
		key(code)
		var row:Array=stops[i]
		var at:Vector2=row[0]
		var focus:Vector3=town.xyz(row[1],row[2])
		check(town.walkable(at) and town.pos==at,"站点落点 "+labels[i])
		check(town.view.projection==Camera3D.PROJECTION_PERSPECTIVE and town.look.is_equal_approx(focus),"近景构图 "+labels[i])
		for foot in town.party.soles:
			check(town.walkable(Vector2(foot.x,foot.z)),"伙伴落点 "+labels[i]+" "+str(foot))
		await shot(labels[i])
		if code==KEY_N and i==0:await _footprints(row[1])
		town._process(.72)
		await shot(labels[i]+"_gust")
		key(KEY_TAB)
		town._process(.5)
		check(is_equal_approx(town.canopy.get_shader_parameter("wind_time"),.72),"地图未暂停树冠")
		key(code)
		check(town.pos==at,"看地图时误跳转")
		key(KEY_TAB)
		town.hud.visible=false
		town._process(.25)
		check(is_equal_approx(town.canopy.get_shader_parameter("wind_time"),.97),"地图关闭后风未恢复")
		key(KEY_T)
		await shot(labels[i]+"_night")
		key(KEY_T)
		town.water_time=0.
		town.rotating=true
		var turn:=InputEventMouseMotion.new()
		town._input(turn)
		town.rotating=false
		town._process(0.)
		check(town.scenic_offset==Vector3.ZERO and town.pos==at,"未在站点恢复跟随")
		if code==KEY_N:
			# 牧场靠近围栏时会退回纵列，侧拍容易让两名伙伴完全重合。
			var screen_x:Array[float]=[]
			for foot in town.party.soles:
				screen_x.append(town.view.unproject_position(foot).x)
			screen_x.sort()
			for n in range(1,screen_x.size()):
				check(screen_x[n]-screen_x[n-1]>75.,"伙伴在街头重叠 "+labels[i])
		await shot(labels[i]+"_street")
	key(code)
	check(town.pos==stops[0][0],"巡览未循环")

# 固定风和镜头，只改变一个伙伴的草地参数，隔离检查每只脚下的可见形变。
func _footprints(p:Vector2) -> void:
	if DisplayServer.get_name()=="headless":return
	var size:=Vector2i(root.get_texture().get_size())
	var crop:=Rect2i(size/4,size/2)
	var rest:=root.get_texture().get_image().get_region(crop)
	var feet:PackedVector3Array=town.party.soles.duplicate()
	var trail:PackedVector2Array=town._grass_trail.duplicate()
	for i in feet.size():
		feet[i]=town.xyz(p,.035)
		trail[i]=p
		town.meadow.set_shader_parameter("feet",feet)
		town.meadow.set_shader_parameter("trail",trail)
		await shot("press_"+str(i))
		var pressed:=root.get_texture().get_image().get_region(crop)
		var delta:float=rest.compute_image_metrics(pressed,false).mean
		check(delta>1.,"脚步没有明显改变花草画面 "+str(i))
		print("Foot ",i," mean=",delta)
		feet[i]=town.party.soles[i]
		trail[i]=town._grass_trail[i]
	town._stir_grass(0.)
	await shot("released")
	var released:=root.get_texture().get_image().get_region(crop)
	check(rest.compute_image_metrics(released,false).mean<.1,"抬脚后同帧未恢复")
