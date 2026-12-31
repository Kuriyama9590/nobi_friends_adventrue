extends SceneTree
## 无头手机预览。镜头基线来自同一帧独立相机上的原始构图和进场前的探索镜头。
## --isolated --free-life --touch-preview，新的 builds/verify 子目录。
const Shot=preload("res://snow_street/eve_camera.gd")
var game
var eve
var cam:Camera3D
var reference:=Camera3D.new()
var checks:=0
var failures:=0

func _initialize()->void:
	var base:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower()
	var user:=OS.get_user_data_dir().replace("\\","/").to_lower()
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy" or not user.begins_with(base) \
			or not ["--isolated","--free-life","--touch-preview"].all(func(flag):return flag in OS.get_cmdline_user_args()):
		quit(2)
		return
	run.call_deferred()

func check(ok:bool,message:String)->void:
	checks+=1
	if ok:return
	failures+=1
	printerr("FAIL ",message," scene=",eve.story.scene," phase=",eve.story.phase," v=",cam.v_offset)

func snapshot()->Array:
	return [cam.transform,cam.projection,cam.fov,cam.size,cam.h_offset,cam.v_offset,cam.get_camera_transform(),cam.get_camera_projection()]

func insets(edge:Vector3)->void:
	game.ui.touch.pad=edge.x
	game.ui.touch.safe_top=edge.y
	game.ui.touch.safe_bottom=edge.z

func compare(edge:Vector3,label:String)->void:
	Shot.compose(reference,eve.story,game.ui.motion_off)
	var size:=root.get_visible_rect().size
	var shift:=edge.z if eve.story.scene=="scarf" else 0.
	var expected:=-shift*reference.size/size.y
	check(cam.transform.is_equal_approx(reference.transform) and cam.projection==reference.projection \
			and is_equal_approx(cam.size,reference.size) and cam.h_offset==reference.h_offset,label+" 构图")
	check(is_equal_approx(cam.v_offset,expected),label+" 偏移 "+str(expected))
	for point in [Shot.CENTERS[eve.story.scene],game.art.models[0].parts.head.global_position,game.art.models[1].parts.head.global_position]:
		var projected:=cam.unproject_position(point)
		var initial:=reference.unproject_position(point)
		check(projected.distance_to(initial-Vector2(0,shift))<.02,label+" 投影")
		if eve.story.scene=="scarf":check(projected.y>edge.y+size.y*.09,label+" 头部避开顶部")
	if eve.story.phase=="wait" and eve.story.scene=="scarf":
		var point:Vector2=cam.unproject_position(eve.scene.anchors().tassel)
		check(point.distance_to(eve.hot.tassel)<.01,label+" 投影与热点")
		check(eve.controls.pick(eve,point)==("" if eve.paused else "tassel"),label+" 暂停禁选，恢复可点")
		check(eve.hud.areas.bobo.position.y-point.y>=16.,label+" 流苏与按钮间距")
		var safe:=Rect2(Vector2(edge.x,edge.y),size-Vector2(edge.x*2.,edge.y+edge.z))
		for area in eve.hud.areas.values():check(safe.encloses(area),label+" 按钮在安全区")
	print("CAM ",label," edge=",edge," view=",size," basis=",cam.transform.origin," size=",cam.size," v=",cam.v_offset," expected=",expected)

func resize(size:Vector2i,edge:Vector3)->void:
	root.size=size
	DisplayServer.window_set_size(size)
	await process_frame
	insets(edge)
	game._process(.06)
	compare(edge,"旋转 "+str(size))

func run()->void:
	root.size=Vector2i(1280,800)
	DisplayServer.window_set_size(root.size)
	game=load("res://snow_street/life.tscn").instantiate()
	root.add_child(game)
	game.set_process(false)
	game.eve.audio=false
	game.user_save="user://opening_camera.cfg"
	eve=game.eve
	cam=game.camera
	root.add_child(reference)
	await process_frame
	game._process(.06)
	var high:=Vector3(106,65,96)
	var small:=Vector3(.5,.25,.75)
	cam.v_offset=.035
	cam.h_offset=-.012
	var baseline:=snapshot()
	print("BASE ",baseline)
	for edge in [Vector3.ZERO,small,high,Vector3.ZERO]:
		insets(edge)
		check(eve.start("scarf"),"重复进入")
		compare(edge,"开场")
		for i in 31:game._process(.08)
		compare(edge,"待选")
		eve.leave()
		check(snapshot()==baseline,"回到原探索镜头")
	check(eve.start("scarf"),"旋转前进入")
	for i in 31:game._process(.08)
	await resize(Vector2i(1152,800),high)
	await resize(Vector2i(1920,800),small)
	eve.freeze(true)
	await resize(Vector2i(960,800),high)
	await resize(Vector2i(1280,800),high)
	eve.freeze(false)
	compare(high,"恢复")
	eve.leave()
	print("RETURN ",snapshot())
	check(snapshot()==baseline,"旋转后归还原镜头")
	for key in ["star","book","photo","midnight"]:
		check(eve.start(key),"单独进场 "+key)
		compare(high,"单独进场 "+key)
		eve.leave()
		check(snapshot()==baseline,"归还原镜头 "+key)
	check(eve.start("all"),"连播")
	for i in 180:
		if eve.story.scene=="star":break
		game._process(.08)
	check(eve.story.scene=="star","围巾自然切至星星")
	compare(high,"连播星星")
	eve.leave()
	check(snapshot()==baseline,"连播后归还原镜头")
	cam.v_offset=0.
	cam.h_offset=0.
	baseline=snapshot()
	check(eve.start("scarf"),"重新进入后主动退出")
	eve.leave()
	check(snapshot()==baseline,"归还无偏移的探索镜头")
	game.free()
	reference.free()
	await process_frame
	print("NYE_CAMERA checks=",checks," failures=",failures)
	quit(int(failures>0))
