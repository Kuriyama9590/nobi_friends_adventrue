extends "res://tests/snow_tale_supper.gd"
## 18:10 同一锅汤。无头测输入与恢复，隔离桌面另拍共享材质、灯光和楼层。
var rendered:=false
var folder:=""
var frames:=0
var compared:=0
var surface_probe:ShaderMaterial

# 仅在隔离实拍中临时给既有室内批次着色。渲染器负责深度测试，排除被人、窗外或界面挡住的像素。
# 紫色标出木地板和地毯所在高度，绿色标出一楼高于地毯的陈设和墙面。
const SURFACE_MASK:="""
uniform bool dark_control=false;
void fragment() {
	float world_y=world.y;
	vec3 band=vec3(0.0);
	if (world_y>=0.32 && world_y<0.59) band=vec3(1.0,0.0,1.0);
	else if (world_y>=0.59 && world_y<3.90) band=vec3(0.0,1.0,0.0);
	ALBEDO=vec3(0.0);
	EMISSION=dark_control?vec3(0.0):band;
}
"""

func _initialize()->void:
	var flags:=OS.get_cmdline_user_args()
	rendered=DisplayServer.get_name()!="headless"
	folder=OS.get_environment("APPDATA").replace("\\","/")
	var base:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower().trim_suffix("/")+"/"
	if not folder.to_lower().begins_with(base) or not OS.get_user_data_dir().replace("\\","/").to_lower().begins_with(folder.to_lower()+"/") \
			or AudioServer.get_driver_name()!="Dummy" or not ["--isolated","--free-life","--touch-preview"].all(func(arg):return arg in flags) \
			or (rendered and ("--mobile-budget" not in flags or not folder.get_base_dir().get_file().begins_with("lounge-"))):
		quit(2)
		return
	go.call_deferred()

func touch(at:Vector2,down:bool)->void:
	var event:=InputEventScreenTouch.new()
	event.index=7
	event.position=at
	event.pressed=down
	root.push_input(event,true)

func tap(button:Button)->void:
	await process_frame
	var pos:=button.get_global_transform_with_canvas()*(button.size*.5)
	check(button.is_visible_in_tree() and not button.disabled,"按钮可点 "+button.text)
	touch(pos,true)
	await process_frame
	touch(pos,false)
	await process_frame

func _central_light(shot:Image)->int:
	var pixels:=0
	for y in range(shot.get_height()/4,shot.get_height()*3/4,12):
		for x in range(shot.get_width()/10,shot.get_width()*9/10,12):
			if shot.get_pixel(x,y).get_luminance()>.24:pixels+=1
	return pixels

func _draw_probe()->Image:
	for n in 3:await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func _compare_surfaces(tag:String,original:Image,targets:Array[MultiMeshInstance3D])->void:
	if not surface_probe:
		# 室内批次须沿用正式顶点处理，直接用未解码顶点会把家具投成挡住房间的大块面。
		var original_code:String=game.interior.shader.code
		var cut:=original_code.find("void fragment()")
		if cut<0:
			check(false,"找不到室内材质的片元入口")
			return
		surface_probe=game.interior.duplicate() as ShaderMaterial
		var shader:=Shader.new()
		shader.code=original_code.left(cut)+SURFACE_MASK
		surface_probe.shader=shader
	var view:Transform3D=game.camera.global_transform
	var material:ShaderMaterial=game.interior
	for batch in targets:batch.material_override=surface_probe
	surface_probe.set_shader_parameter("dark_control",false)
	var mask:=await _draw_probe()
	surface_probe.set_shader_parameter("dark_control",true)
	var negative:=await _draw_probe()
	for batch in targets:batch.material_override=material
	var absent:Image
	if tag=="before":
		# 只隐藏原来可见的共享批次。与表面仍占据深度的纯黑反例分开。
		for batch in targets:batch.hide()
		absent=await _draw_probe()
		for batch in targets:batch.show()
	var again:=await _draw_probe()
	check(view.is_equal_approx(game.camera.global_transform) and targets.all(func(node):return node.material_override==material and node.is_visible_in_tree()),
			"同机位还原一楼共用材质 "+tag)
	var stable:=mask.get_size()==original.get_size() and negative.get_size()==mask.get_size() and again.get_size()==mask.get_size()
	check(stable,"原帧、分区、黑场反例与还原尺寸一致 "+tag)
	if not stable:return
	var seen:=[0,0]
	var lit:=[0,0]
	var recovered:=[0,0]
	var black:=[0,0]
	var flat:=[{},{}]
	var samples:=0
	for y in range(3,mask.get_height(),6):
		for x in range(3,mask.get_width(),6):
			samples+=1
			var color:=mask.get_pixel(x,y)
			var part:=-1
			if color.r>.82 and color.b>.82 and color.g<.13:part=0
			elif color.g>.82 and color.r<.13 and color.b<.13:part=1
			if part<0:continue
			seen[part]+=1
			var first:=original.get_pixel(x,y).get_luminance()
			var restored:=again.get_pixel(x,y).get_luminance()
			if first>.10:lit[part]+=1
			if restored>.10 and absf(first-restored)<.06:recovered[part]+=1
			if negative.get_pixel(x,y).get_luminance()<.06:black[part]+=1
			if absent:
				var rgb:=absent.get_pixel(x,y).to_html(false)
				flat[part][rgb]=flat[part].get(rgb,0)+1
	print("SUPPER_SURFACE ",tag," sample=",samples," seen=",seen," lit=",lit," restored=",recovered,
			" control_black=",black," center_in_control=",_central_light(negative))
	for i in 2:
		var label:String=["地板与地毯","陈设与墙面"][i]+" "+tag
		check(seen[i]>samples*.01,"可见面积超过百分之一 "+label)
		check(lit[i]>seen[i]*.75,"原帧本区有亮度 "+label)
		check(black[i]>seen[i]*.90,"只压黑共享表面时能检出 "+label)
		check(recovered[i]>seen[i]*.72,"还原材质回来后亮度稳定 "+label)
	if tag=="before":
		check(absent!=null and absent.get_size()==original.get_size() and absent.save_png(folder+"/control-absent.png")==OK,
				"保存未绘制共享表面的对照")
		for i in 2:
			var count:int=flat[i].values().max() if not flat[i].is_empty() else 0
			var mode=flat[i].find_key(count)
			print("SUPPER_ABSENT band=",i," mode=",mode," count=",count," samples=",seen[i]," center=",_central_light(absent))
			check(count>seen[i]*.25 and mode!="000000","隐藏批次露出成片背景，区别于纯黑 %d"%i)
		check(mask.save_png(folder+"/control-mask.png")==OK and negative.save_png(folder+"/control-black.png")==OK,
				"另存人工分区和黑场反例")
	compared+=1

func sample(tag:String)->void:
	var waiting:Array=sim.waiting_for_supper()
	print("SUPPER_STATE ",tag," t=",sim.minutes," wait=",tale.wait_for," line=",tale.st.line,
			" meeting=",sim.meeting," soup=",dishes()," waiting=",waiting,
			" queue=",sim.people.map(func(a):return a.tasks.size())," pos=",sim.people.map(func(a):return [a.zone,a.p]))
	if not rendered:return
	for n in 4:await RenderingServer.frame_post_draw
	var rooms:Node3D=game.get_node("Rooms")
	var batches:=0
	var shared:=0
	var targets:Array[MultiMeshInstance3D]=[]
	var local_lights:=0
	for mesh in rooms.find_children("*","MultiMeshInstance3D",true,false):
		if not mesh.is_visible_in_tree():continue
		batches+=1
		if mesh.material_override==game.interior:
			shared+=1
			targets.append(mesh)
	for light in game.find_children("*","Light3D",true,false):
		if light.is_visible_in_tree() and not light is DirectionalLight3D:local_lights+=1
	var grid=game.interior.get_shader_parameter("radiance_grid")
	var lamps=game.interior.get_shader_parameter("home_lights")
	var night=game.interior.get_shader_parameter("night")
	check(rooms.visible and not rooms.get_node("Upper").visible and shared>0,"一楼有可见的室内批次 "+tag)
	check(grid is ImageTexture3D and grid.get_depth()==40,"室内光照格完整 "+tag)
	check(lamps==Vector2(float(sim.tree_on),1.) and is_finite(night),"灯光参数 "+tag)
	var shot:=root.get_texture().get_image()
	var pixels:=_central_light(shot)
	check(pixels>300,"画面中央有亮部 "+tag)
	check(shot.save_png(folder+"/"+tag+".png")==OK,"保存 "+tag)
	await _compare_surfaces(tag,shot,targets)
	print("SUPPER_VIEW ",tag," size=",shot.get_size()," quality=",game.mobile_budget.quality,
			" camera=",game.camera.position," shared=",shared,"/",batches," lamps=",lamps," night=",night,
			" local_lights=",local_lights," bright=",pixels," backend=",RenderingServer.get_current_rendering_method())
	frames+=1

func trace_views()->PackedStringArray:
	var result:=PackedStringArray()
	for line in game.mobile_budget.trace_text().split("\n",false):
		if line.contains(" supper.view "):result.append(line)
	return result

func check_view(phase:String,prior_count:int)->void:
	if not game.mobile_budget.active:return
	var lines:=trace_views()
	check(lines.size()>prior_count,"阶段变化后留下新记录 "+phase)
	if lines.is_empty():return
	var line:=lines[-1]
	check(line.contains(" supper.view phase="+phase+" backend=") and line.contains(" quality=%d "%game.mobile_budget.quality),
			"固定阶段、后端及画质 "+phase)
	check(line.contains(" rooms=1 upper=0 batches=") and not line.contains(" shared=0 ") and line.contains(" grid=40 tree=%d fire=1 night="%int(sim.tree_on)),
			"一楼批次和光照记录 "+phase)
	check(line.to_utf8_buffer().size()==line.length() and not line.contains("user://") and not line.contains("pos=")
			and not sim.HEROES.any(func(hero):return line.contains(hero)),"不写入角色、正文、路径和位置 "+phase)

func go()->void:
	game=Life.instantiate()
	root.add_child(game)
	game.set_process(false)
	if rendered:
		var flags:=OS.get_cmdline_user_args()
		game.mobile_budget.set_quality(game,0 if "--quality-light" in flags else (2 if "--quality-high" in flags else 1))
	game.eve.audio=false
	game.user_save="user://supper_controls.cfg"
	tale=game.tale
	sim=game.sim
	tale.begin()
	reset_table()
	# 故事跳到晚饭时可能已经点亮树灯，明确构造从关到开的对照。
	sim.tree_on=false
	for n in 6:game._process(.06)
	var before:int=sim.dirty_dishes
	var stick=game.touch_walk.view
	var at:Vector2=stick.stick_center+Vector2.UP*stick.stick_radius*.65
	await sample("before")
	check(not sim.tree_on,"点灯前树灯确实关闭")
	check_view("dinner",0)
	var prior:=trace_views().size()
	check(not game.touch_walk.enabled and tale.options().secondary=="稍后再来","手动接管暂停，保留暂离")
	var order:Array=sim.teams.duplicate(true)
	for duration in [1,12]:
		touch(at,true)
		for n in duration:game._process(.06)
		touch(at,false)
		check(sim.teams==order and sim.meeting and not sim.manual and not tale.st.away,"推杆不打断集合 %d"%duration)
		check(sim.people[4].tasks.size()==1 and sim.people[4].tasks[0].kind=="围炉","最远伙伴仍在赴约")
	check(tale.keypress(KEY_W) and sim.meeting and not tale.st.away,"键盘也不悄悄离开")
	check(trace_views().size()==prior,"相同阶段不逐帧重复记录")
	if game.mobile_budget.active:
		sim.tree_on=true
		game._update_view()
		check(sim.tree_on,"打开树灯")
		await sample("light")
		check_view("dinner",prior)
		prior=trace_views().size()
		game._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		game._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		game._process(.04)
		await sample("resume")
		check_view("dinner",prior)
		prior=trace_views().size()
	# 仅模拟在远处掉队的一只。其余四只照常到桌边，随后重新集合。
	sim.clear(4)
	for n in 300:
		game._process(.06)
		if tale.wait_for=="blocked":break
	check(tale.wait_for=="blocked" and dishes()==1 and sim.dirty_dishes==before,"未到齐不扣汤")
	check(tale.options().text.contains(sim.HEROES[4]) and tale.options().primary=="继续集合","能认出没到的一只")
	await sample("blocked")
	check_view("blocked",prior)
	prior=trace_views().size()
	await tap(tale.paper.primary)
	check(sim.meeting and not tale.st.away,"按继续集合")
	game._process(.04)
	await sample("retry")
	check_view("dinner",prior)
	prior=trace_views().size()
	roundtrip()
	game._process(.04)
	check(sim.meeting and tale.wait_for=="dinner" and dishes()==1,"读回继续集合")
	await sample("reload")
	check_view("dinner",prior)
	prior=trace_views().size()
	finish_reunion(before)
	await sample("shared")
	check_view("shared",prior)
	roundtrip()
	finish_reunion(before)
	reset_table()
	before=sim.dirty_dishes
	game._process(.06)
	prior=trace_views().size()
	await tap(tale.paper.secondary)
	check(tale.st.away and not sim.meeting and not tale.busy() and dishes()==1,"集合中途明确暂离")
	check_view("away",prior)
	roundtrip()
	check(tale.st.away and not sim.meeting and dishes()==1,"暂离读档不重开")
	tale.resume()
	for n in 300:
		game._process(.08)
		if sim.story>0.:break
	check(sim.story>0. and dishes()==0,"回来分汤")
	tale.leave()
	check(tale.st.away and sim.story==0. and not sim.days.night.ending,"分汤后暂离不连播")
	tale.resume()
	finish_reunion(before)
	reset_table()
	sim.queue(1,1,sim.PARTY[1],"之后还要洗碗","洗碗","",1.)
	tale.leave()
	check(sim.people[1].tasks.size()==1 and sim.people[1].tasks[0].kind=="洗碗","暂离只撤围炉任务")
	check(frames==(7 if rendered else 0),"取证帧数")
	check(compared==frames,"七个状态逐帧核对两类表面")
	if not game.mobile_budget.active:
		check(not FileAccess.file_exists(game.mobile_budget.TRACE) and not FileAccess.file_exists(game.mobile_budget.PREVIOUS),"普通桌面无技术日志")
	print("SUPPER_CONTROLS ",checks," checks, ",faults," failures, ",frames," frames")
	game.queue_free()
	await process_frame
	quit(int(faults>0))
