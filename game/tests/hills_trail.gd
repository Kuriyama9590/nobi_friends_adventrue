extends SceneTree
## J 巡游的可见画面。仅 verify_render.ps1 在非交互桌面取帧，逻辑和分区另见 hills_life。
var town=preload("res://mill_hills/hills.tscn").instantiate()
var failed:=0
const NAMES:=["lamb","butterfly","vine","garden","lily","duck","fish","tit","chicken","pets"]

func _initialize() -> void:
	_run.call_deferred()

func check(ok:bool,msg:String) -> void:
	if ok:return
	failed+=1
	push_error(msg)

func _key(code:Key,reverse:=false) -> void:
	var event:=InputEventKey.new()
	event.keycode=code
	event.shift_pressed=reverse
	event.pressed=true
	town._input(event)
	town._process(0.)

func _shot(label:String) -> void:
	if DisplayServer.get_name()=="headless":return
	for i in 3:await process_frame
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	check(img.save_png("res://builds/verify/trail_"+label+".png")==OK,label+" 写入失败")

func _sample(label:String) -> void:
	if DisplayServer.get_name()=="headless":return
	var timings:=PackedInt64Array()
	var last:=Time.get_ticks_usec()
	for n in 40:
		town._process(1./30.)
		await RenderingServer.frame_post_draw
		var now:=Time.get_ticks_usec()
		if n>=8:timings.append(now-last)
		last=now
	timings.sort()
	print("TRAIL ",label," frame_ms median=",timings[16]*.001," p95=",timings[30]*.001,
		" calls=",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		" triangles=",RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))

# 从岸上每次入镜，母鸭朝向可能不同。跨一整圈检查三只鸭的头、喙和尾尖都在画内。
func _swim() -> void:
	var missed:=0
	var samples:=0
	var peak:=0.
	var difference:=0.
	var lake=town.life.lake
	var screen:Rect2=town.get_viewport().get_visible_rect()
	for angle in 4:
		town._life_index=4
		_key(KEY_J)
		for frame in 450:
			town._process(.05)
			var family:Array=lake.ducks
			# 无头模式下多实例读回的是单位矩阵，须在隔离渲染时核对实际写入。
			if DisplayServer.get_name()!="headless" and frame%5==0:
				for ring in 11:
					var strength:float=lake._ripples.get_instance_transform(ring).basis.y.length()
					peak=maxf(peak,strength)
					difference=maxf(difference,absf(strength-lake.ring_alpha(ring)))
			for i in family.size():
				var duck:Node3D=family[i]
				for tip:Vector3 in [Vector3(.34,.2,0),Vector3(.1,.41,0),Vector3(-.35,.12,0),Vector3.ZERO]:
					var p:=duck.to_global(tip*(1. if i==0 else .58))
					if town.view.is_position_behind(p) or not screen.has_point(town.view.unproject_position(p)):missed+=1
					samples+=1
		for j in 17:town._process(.1)
	print("TRAIL duck samples=",samples," out_of_view=",missed)
	check(missed==0,"鸭群游出画面")
	if DisplayServer.get_name()!="headless":
		print("TRAIL ripple peak=",peak," error=",difference)
		check(peak>.1 and peak<=.241 and difference<.001,"涟漪矩阵与实际强度不符")

func _film() -> void:
	const DIR:="res://builds/verify/trail_clip"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var frame:=0
	for i in range(NAMES.size()+1):
		if i==NAMES.size():_key(KEY_T)
		_key(KEY_J)
		if i==1:
			# 让这段从花心停栖开始，接到下一次展翅。
			while sin(.83*town.water_time)<.94:town._process(1./24.)
		for n in 48:
			town._process(1./24.)
			await RenderingServer.frame_post_draw
			var pic:=root.get_texture().get_image()
			check(pic.save_jpg(DIR+"/%04d.jpg"%frame,.97)==OK,"巡游录制失败")
			frame+=1
	print("TRAIL film frames=",frame)

func _run() -> void:
	root.add_child(town)
	await process_frame
	town.set_process(false)
	town.hud.visible=false
	if DisplayServer.get_name()!="headless" and OS.get_environment("NOBI_HILLS_CLIP")=="trail":
		await _film()
		quit(int(failed>0))
		return
	for i in NAMES.size():
		town.minutes=540.
		if i==0:town.water_time=1.23
		for j in 55:town._process(.08)
		_key(KEY_J)
		var row:Array=town.LIFE_STOPS[i]
		var label:String=NAMES[i]
		check(town.pos==row[0],"站位 "+label)
		check(town.guide.get_rect().end.x<1280.,"站名越界 "+label)
		check(town.look.distance_to(town._life_target())<.03,"机位 "+label)
		if i==0:
			town.hud.visible=true
			await _shot("route")
			town.hud.visible=false
		await _shot(label)
		if i in [0,5,7,9]:await _sample(label)
		_key(KEY_T)
		for j in 60:town._process(.08)
		await _shot(label+"_night")
		_key(KEY_T)
		_key(KEY_HOME)
		await _shot(label+"_street")
	_key(KEY_J)
	check(town.pos==town.LIFE_STOPS[0][0],"前进循环")
	_key(KEY_J,true)
	check(town.pos==town.LIFE_STOPS[-1][0],"后退循环")
	_key(KEY_H)
	check(town.guide.position.x>=0. and town.guide.get_rect().end.x<=1280.,"按键帮助越界")
	_swim()
	print("TRAIL stops=",NAMES.size()," errors=",failed)
	quit(int(failed>0))
