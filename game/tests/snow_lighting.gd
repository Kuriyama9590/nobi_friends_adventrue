extends SceneTree
## 时段与机位回归：核对 night/clock 状态、主材质参数，以及切换夜景和机位后步行位置、两层幕墙与原有街景不受影响。
var app
var failures:=0
var checks:=0
func _initialize()->void:run.call_deferred()

func expect(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func night_materials()->Array:
	return [app.surface,app.sky_shader,app.pool_shader,app.spray.mesh.material]

func run()->void:
	app=load("res://snow_street/street.tscn").instantiate()
	# 不读写玩家进度：用不存在的工程内路径，load_default 直接跳过。
	app.camera_file="res://builds/verify/snow_lighting-unused.cfg"
	root.add_child(app)
	app.set_process(false)
	await process_frame
	var district:Node3D=app.get_node("District")
	var batches:=district.find_children("*","MultiMeshInstance3D")
	var street_mat:ShaderMaterial=batches[0].material_override
	var lower:Node3D=district.get_node_or_null("LowerFront/Glass")
	var upper:Node3D=district.get_node_or_null("UpperFront/Glass")
	var curtain:=preload("res://snow_street/curtain_wall.gdshader")
	expect(district.has_node("House") and district.has_node("Market") and district.has_node("Shop"),"原有街景")
	expect(batches.filter(func(p):return p.material_override==street_mat).size()==batches.size()-2,"街景批次共用材质")
	expect(lower and upper and lower.material_override!=street_mat and upper.material_override==lower.material_override,"两层幕墙独立绘制")
	if lower==null or upper==null:
		print("snow_lighting ",checks," checks, ",failures," failures")
		quit(1)
		return
	expect(lower.material_override.shader==curtain and lower.material_override.render_priority>0
		and lower.multimesh.instance_count>0 and upper.multimesh.instance_count>0,"幕墙材质")
	expect(not app.night and app.clock>0. and app.state.has("light") and app.state.walkers.size()==19,"初始时段状态")
	app.walk_at(Vector2(-49,-41),0.)
	var spot:Array=[app.pose[0],app.pose[2]]
	var eye:Transform3D=app.camera.transform
	for on in [true,false]:
		app.toggle_night()
		expect(app.night==on and is_equal_approx(float(street_mat.get_shader_parameter("night")),float(on)),"夜灯开关")
		for m in night_materials():
			expect(is_equal_approx(float(m.get_shader_parameter("night")),float(on)),"night 传递到主材质")
		expect(is_equal_approx(app.pose[0],spot[0]) and is_equal_approx(app.pose[2],spot[1])
			and app.camera.transform.is_equal_approx(eye),"夜景不挪步行位置")
	for step in [[4.12,true,"red"],[11.65,false,"green"],[21.15,false,"amber"],[0.5,false,"red"]]:
		app.change_phase(step[0])
		expect(is_equal_approx(app.clock,step[0]) and app.state.walk==step[1] and app.state.light==step[2],"时段 %.2f"%step[0])
		expect(is_equal_approx(float(app.surface.get_shader_parameter("seconds")),step[0])
			and is_equal_approx(float(app.pool_shader.get_shader_parameter("seconds")),step[0]),"seconds %.2f"%step[0])
		expect(is_equal_approx(app.pose[0],spot[0]) and is_equal_approx(app.pose[2],spot[1]),"时段不挪步行位置")
	app.set_night(true)
	app.change_phase(4.12)
	expect(is_equal_approx(float(street_mat.get_shader_parameter("night")),1.),"时段切换保留夜色")
	app.set_night(false)
	var snap:Dictionary=app.snapshot()
	for place in ["商店街","街角小店","斑马线","桥与隧道"]:
		app.choose(place)
		for view in app.CLOSE.get(place,{}):
			app.aim(app.CLOSE[place][view])
			expect(app.camera.transform.is_finite(),"%s %s" % [place,view])
	app.restore_view(snap.duplicate(true))
	expect(app.walking and app.pose[0]==spot[0] and app.pose[2]==spot[1]
		and app.camera.transform.is_equal_approx(eye),"机位切换保留步行位置")
	expect(app.surface==street_mat and street_mat.shader==preload("res://snow_street/town.gdshader")
		and lower.material_override.shader==curtain and is_instance_valid(app.district.get_node("House")),"街景与幕墙未替换")
	print("snow_lighting ",checks," checks, ",failures," failures")
	quit(1 if failures else 0)
