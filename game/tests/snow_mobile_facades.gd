extends SceneTree
## 在同一批建筑前，以约 1/4 屏幕像素的步幅转镜。固定天气和时钟，单独留一对静止帧。
## 使用 verify_render.ps1 -Test snow_mobile_facades，输出在隔离存档旁。
var g
var output:=""
var failed:=0
var count:=0

func _initialize()->void:
	var flags:=OS.get_cmdline_user_args()
	output=OS.get_environment("APPDATA").replace("\\","/").simplify_path()+"/"
	var base:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower()
	if not ["--isolated","--touch-preview","--mobile-budget","--free-life"].all(func(s):return s in flags) or not output.to_lower().begins_with(base) or not OS.get_user_data_dir().replace("\\","/").to_lower().begins_with(output.to_lower()) or AudioServer.get_driver_name()!="Dummy" or DisplayServer.get_name()=="headless":
		quit(2)
		return
	run.call_deferred()

func record_frame(label:String)->void:
	await RenderingServer.frame_post_draw
	var frame:=root.get_texture().get_image()
	if frame.is_empty() or frame.save_png(output+label+".png")!=OK:
		failed+=1
	else:count+=1

func sweep(label:String,eye:Vector3,aim:Vector3)->void:
	var camera:Camera3D=g.camera
	camera.look_at_from_position(eye,aim)
	var base:=camera.transform
	var step:=.5*tan(deg_to_rad(camera.fov*.5))/root.size.y
	for i in 5:await RenderingServer.frame_post_draw
	await record_frame(label+"-still")
	for i in 13:
		camera.basis=base.basis.rotated(Vector3.UP,step*i)
		await record_frame(label+"-%02d"%i)
	print("SWEEP ",label," scale=",root.scaling_3d_scale," msaa=",root.msaa_3d," size=",root.size," angle_step=",step)

func run()->void:
	g=load("res://snow_street/life.tscn").instantiate()
	root.add_child(g)
	g.set_process(false)
	await process_frame
	g.tale.begin_daily()
	g.sim.minutes=610.
	g.sim.actor().zone=0
	g.sim.actor().p=Vector2(11.,20.)
	g._update_view()
	var args:=OS.get_cmdline_user_args()
	var level:=0 if "--quality-light" in args else (2 if "--quality-high" in args else 1)
	g.mobile_budget.set_quality(g,level)
	if g.mobile_budget.quality!=level:failed+=1
	g.ui.hide()
	g.snow.hide()
	g.camera.projection=Camera3D.PROJECTION_PERSPECTIVE
	g.camera.h_offset=0.
	g.camera.fov=48.
	await sweep("house",Vector3(13.,3.6,27.),Vector3(10.,3.65,12.))
	await sweep("shops",Vector3(-8.,2.4,-34.),Vector3(-3.,2.75,-46.5))
	g.free()
	await process_frame
	print("MOBILE_FACADES ",count," frames, ",failed," failures")
	quit(int(failed>0 or count!=28))
