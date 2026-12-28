extends SceneTree
## 由正式封面的两个书签进场，实走门口、雪人和后院。后台隔离，不使用发行存档。
const Life=preload("res://snow_street/life.tscn")
const Budget=preload("res://snow_street/mobile_budget.gd")
const STEP:=1./30.
var g
var fail:=0
var total:=0
var rendered:=false
var writes:=0
var folder:=""

func _initialize()->void:
	var args:=OS.get_cmdline_user_args()
	var base:=ProjectSettings.globalize_path("res://builds/verify/").replace("\\","/").to_lower()
	folder=OS.get_environment("APPDATA").replace("\\","/").simplify_path()+"/"
	var user:=OS.get_user_data_dir().replace("\\","/").simplify_path().to_lower()
	if "--isolated" not in args or "--mobile-budget" not in args or "--free-life" in args or AudioServer.get_driver_name()!="Dummy" or not folder.to_lower().begins_with(base) or not user.begins_with(folder.to_lower()):
		printerr("请用独立 builds/verify 目录和 Dummy 从正式封面运行")
		quit(2)
		return
	rendered=DisplayServer.get_name()!="headless"
	run.call_deferred()

func check(ok:bool,label:String)->void:
	total+=1
	if not ok:fail+=1
	print("PASS " if ok else "FAIL ",label)

func shot(label:String)->void:
	if not rendered:return
	for i in 4:await RenderingServer.frame_post_draw
	var im:=root.get_texture().get_image()
	check(not im.is_empty() and im.save_png(folder+label+".png")==OK,"实拍 "+label+" "+str(im.get_size()))
	print("VIEW ",label," scale=",root.scaling_3d_scale," far=",g.camera.far," visible=",root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)," shadow=",root.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))

func tap(b:Button)->void:
	var pos:=b.get_global_transform_with_canvas()*(.5*b.size)
	for down in [true,false]:
		var event:=InputEventScreenTouch.new()
		event.index=1
		event.position=pos
		event.pressed=down
		root.push_input(event,true)
	for i in 2:await process_frame

func boot(daily:bool,resume:=false)->bool:
	check(change_scene_to_packed(Life)==OK,"正式场景")
	await scene_changed
	g=current_scene
	g.set_process(false)
	await process_frame
	check(g.title.active and g.mobile_budget.active and g.ui.phone,"移动档从双书签启动")
	if not g.title.active:return false
	var panel=g.title.panel
	await tap(panel.daily_tab if daily else panel.story_tab)
	check(g.title.daily==daily,"选择日常" if daily else "选择圣诞")
	await tap(panel.resume if resume else panel.start)
	if g.welcome.active:await tap(g.welcome.panel.enter)
	check(not g.title.active and not g.welcome.active and g.autosave.active,"正式封面进场并启用自动保存")
	g.autosave.writing.connect(func():writes+=1)
	g._process(STEP)
	await process_frame
	return not g.title.active and not g.welcome.active

func reach(zone:int)->void:
	for i in 1500:
		g._process(.06)
		if g.sim.actor().zone==zone:break
		if i%10==0:await process_frame
	check(g.sim.actor().zone==zone,"实走抵达区域 %d"%zone)
	await process_frame

func idle()->void:
	for i in 1200:
		if not g.tale.busy():break
		g._process(.06)
		if i%15==0:await process_frame
	check(not g.tale.busy(),"队伍到齐")

func trace_has(steps:Array)->void:
	var log:String=g.mobile_budget.trace_text()
	var start:=0
	for s in steps:
		var at:=log.find(s,start)
		check(at>=0,"依次记录 "+s)
		if at>=0:start=at+s.length()

func push(name:String)->void:
	check(g.yard.active,"进入雪人 · "+name)
	if not g.yard.active:return
	for i in 20:g._process(STEP)
	await tap(g.yard.paper.primary)
	for i in 4:g._process(STEP)
	await tap(g.yard.paper.primary)
	g._process(STEP)
	check(g.yard.meter>0.,"触摸推进雪球 · "+name)
	await shot(name+"-yard")
	g.yard.close()
	check(not g.yard.active and g.ui.visible,"离开雪人")
	await process_frame

func daily_route()->void:
	if not await boot(true):return
	var b=g.mobile_budget
	check(g.sim.actor().zone==1 and not g.tale.guiding(),"日常厨房")
	check(g.autosave.has_auto(),"首份日常自动档")
	await shot("daily-kitchen")
	g.sim.visit("家门口")
	await reach(0)
	# 让定时轮询恰好到期。切换帧和下一帧不写，随后仍会保存。
	g.autosave._until=0.
	g.autosave._wait=0.
	g.autosave._changed=true
	var old_writes:=writes
	g._process(STEP)
	await process_frame
	check(writes==old_writes,"过门后下一帧仍留给街景")
	g._process(STEP)
	await process_frame
	check(writes>old_writes and g.autosave.error.is_empty(),"下一次轮询自动保存过门进度")
	await shot("daily-door")
	await idle()
	# 首次进入商店，确认店内细节没有提前挂载在出门那一帧。
	var shop:int=g.Shops.FIRST
	check(not g.winter_sun.decorated.has(shop),"出家门未装配小椿花舍")
	g.sim.order(shop,g.Shops.landing(shop),"进小椿花舍")
	await reach(shop)
	await idle()
	check(g.winter_sun.decorated.has(shop),"进店时才挂模型")
	await shot("daily-shop")
	g.shop_door()
	await reach(0)
	await idle()
	g.sim.visit("厨房")
	await reach(1)
	await idle()
	check(g.autosave.flush(g),"离开前保留室内进度")
	g.yard.visit()
	check(g.yard.walking,"日常前院邀约")
	await reach(0)
	var n:=writes
	g._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check(writes>n and g.autosave.error.is_empty(),"门口切后台立即保存")
	await shot("daily-outside")
	trace_has(["boot build=", "zone.begin walk 1>0", "zone.ready walk 1>0", "save.begin","save.end ok=1", "shop.begin zone=6", "shop.ready zone=6 ok=1", "yard.visit", "zone.begin yard 1>0", "system.event", "save.end ok=1"])
	if rendered:trace_has(["zone.draw1 walk 1>0","zone.draw4 walk 1>0","zone.draw1 yard 1>0","zone.draw4 yard 1>0"])
	var mode:bool=b.light
	b.toggle(g)
	check(b.light!=mode and root.mesh_lod_threshold==(4. if b.light else 2.5),"手动画面档")
	if not b.light:b.toggle(g)
	# 从封面的正式「继续」读回出门途中。旧的游戏对象退出时关闭诊断文件。
	if not await boot(true,true):return
	check(g.sim.actor().zone==0 and g.yard.walking,"恢复前院路上的日常自动档")
	check(g.mobile_budget.light and root.mesh_lod_threshold==4.,"轻量画面跨启动保留")
	for i in 600:
		g._process(.06)
		if g.yard.active:break
		if i%6==0:await process_frame
	await push("daily")
	trace_has(["yard.arrived story=0","yard.controls","yard.stage.begin","yard.model.begin","yard.model.ready","yard.stage.ready","yard.push ball=0","yard.leave"])
	g.sim.visit("厨房")
	await reach(1)
	await idle()
	g.mobile_budget.toggle(g)
	check(not g.mobile_budget.light,"恢复标准显示")
	var scale:=root.scaling_3d_scale
	g._notification(Node.NOTIFICATION_OS_MEMORY_WARNING)
	check(g.mobile_budget.light and root.scaling_3d_scale<=scale,"系统内存警告只降不升")
	trace_has(["memory.warning","memory.reduced"])
	var prefs:=ConfigFile.new()
	check(prefs.load(g.PREFS)==OK and prefs.get_value("graphics","light",true)==false,"自动降档不覆盖用户偏好")

func story_route()->void:
	if not await boot(false):return
	check(g.tale.guiding() and g.tale.st.key=="paper","圣诞开场")
	check(g.mobile_budget.light==("--light-street" in OS.get_cmdline_user_args()),"重启后采用已选画面档")
	# 这项专测把章节设到合影刚结束，实际行走从屋内开始。完整两日由 snow_tale_run 验证。
	g.tale.reset()
	g.tale.st.key="spring"
	g.tale.st.line=0
	g.tale.st.away=false
	g.tale.st.auto_read=false
	g.sim.minutes=1303.
	g.sim.date=24
	g.sim.done.erase("tale_cue")
	g.sim.done.erase("yard_snow")
	check(g.tale.Routes.go(g.sim,"photo",true),"布置圣诞合影落点")
	g.tale.go_to(false)
	g._update_view()
	g.ui.render()
	check(g.sim.actor().zone==1 and g.tale.moving,"圣诞夜间从客厅出发")
	await reach(0)
	await shot("story-door")
	for i in 900:
		g._process(.06)
		if not g.tale.moving:break
		if i%10==0:await process_frame
	check(g.tale.action=="bath" and g.tale.Routes.arrived(g.sim,"front_yard"),"实走到前院等齐五只")
	await tap(g.tale.paper.secondary)
	await push("story")
	await tap(g.tale.paper.primary)
	await reach(1)
	await reach(3)
	await shot("story-backyard")
	check(g.autosave.flush(g) and g.autosave.has_auto(),"后院保存故事自动档")
	trace_has(["zone.begin story 1>0","yard.arrived story=1","yard.push ball=0","yard.leave","zone.begin story 0>1","zone.begin story 1>3"])
	if rendered:trace_has(["zone.draw1 story 1>0","zone.draw4 story 1>0","zone.draw1 story 1>3","zone.draw4 story 1>3"])

func rotation()->void:
	var b=g.mobile_budget
	for i in 3:
		var tag:="test.roll%d"%i
		for j in 150:b.note(tag+" "+"x".repeat(160))
	var log:String=b.trace_text()
	check(FileAccess.file_exists(Budget.PREVIOUS) and log.contains("test.roll2") and not log.contains("test.roll0") and log.length()<=2*(Budget.TRACE_LIMIT+512),"两份诊断记录循环，旧记录淘汰")
	check(not log.contains(OS.get_environment("APPDATA")) and not log.contains("那谁按快门") and not log.contains("小椿花舍"),"没有记录存档路径、对白和任务文本")

func run()->void:
	await daily_route()
	await story_route()
	if g and is_instance_valid(g):
		var f:=FileAccess.open(folder+"diagnostics.txt",FileAccess.WRITE)
		if f:
			f.store_string(g.mobile_budget.trace_text())
			f.close()
		rotation()
		g.free()
	await process_frame
	await process_frame
	print("MOBILE_ROUTES ",total," checks, ",fail," failures")
	quit(int(fail>0))
