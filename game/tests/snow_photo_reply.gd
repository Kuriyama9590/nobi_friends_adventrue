extends SceneTree
## 生活拍照成功 · Banban 接梗回归（snow-echotest23 · GLM 单）
##
## 契约：art.moments.notice_photo(game)，由 life.gd take_photo 成功且普通自由生活时调用。
## 无头不渲染，不走 take_photo，直接按契约调用 notice_photo，验证：
##   肯定  通知后静置约 3–5 秒恰有一次现有 portrait（Banban 领，优先 Bibi）；
##         不扣胶卷、不写相册、不动镜头、任务与队伍原样；
##   冷却  重复通知有冷却不连拍，冷却过期后可再来；重复通知不叠加、以最后一次为准；
##   否定  分队/切区/忙碌/菜单 时通知不触发；
##   不重放 进行中遇 分队/切区/远离/走开/忙碌/换人/菜单/读档 reset 收场，事后不重放；
##   控制组 不通知必不触发：隔离自然池（delay 拉满）+ 自然延迟两层对照。
## APPDATA 允许本仓库 game/builds/verify/ 下任意子目录（规范化前缀校验，
## 分隔符统一、大小写不敏感）；本轮证据只放 evening23/echo-glm 自己的独立目录。
## 结果只写 OUT_DIR（隔离 user://），不碰玩家档与隐私，全程无头静音。
## 只读生产代码；唯一改动为本文件。
##
## 运行示例（仓库根目录 PowerShell；子目录可换，只要在 game/builds/verify/ 下）：
##   $work="$PWD\game\builds\verify\evening23\echo-glm"
##   New-Item -ItemType Directory -Force "$work\userdata" | Out-Null
##   $env:APPDATA="$work\userdata"
##   & "$env:LOCALAPPDATA\Godot\4.8-stable\Godot_v4.8-stable_win64_console.exe" `
##     --headless --audio-driver Dummy --path game `
##     --log-file "$work\snow_photo_reply.log" --script res://tests/snow_photo_reply.gd

const Sim=preload("res://snow_street/life_state.gd")
const STEP:=.05
const SPAWN:=Vector2(10.,22.75)
const SLOT:="user://snow_photo_reply_test.cfg"
const OUT_DIR:="user://"
## 通知后 portrait 的静置窗口（实现 PHOTO_WAIT 3.1–4.8 秒，两端留少量容差）。
const LAT_MIN:=2.8
const LAT_MAX:=5.5

var app
var s
var art
var m
var checks:=0
var bad:=0
var skipped:=0
var notes:Array=[]

## user:// 必须落在工程根 game/builds/verify/ 之下（仿 snow_shop_shifts.gd：
## 工程绝对路径前缀校验，分隔符统一，Windows 大小写不敏感，以实际 user:// 为准）。
func verify_dir()->String:
	var user_dir:=ProjectSettings.globalize_path("user://").replace("\\","/").to_lower()
	var base:=ProjectSettings.globalize_path("res://builds/verify").replace("\\","/").to_lower()
	if base.ends_with("/"):base=base.substr(0,base.length()-1)
	if not user_dir.begins_with(base+"/"):return ""
	return user_dir

func _initialize():
	if DisplayServer.get_name()!="headless" or AudioServer.get_driver_name()!="Dummy":
		printerr("ABORT: 只允许 --headless --audio-driver Dummy")
		quit(2)
		return
	if verify_dir()=="":
		printerr("ABORT: user:// 未落在工程 game/builds/verify/ 隔离目录，拒绝运行：",OS.get_user_data_dir())
		quit(2)
		return
	print("隔离 user:// = ",verify_dir())
	run.call_deferred()

# ---------- 记录 ----------
func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:
		bad+=1
		print("FAIL ",label)
	return ok

func guard(ok:bool,label:String)->bool:
	if ok:return true
	skipped+=1
	print("FIXTURE-SKIP ",label)
	return false

func note(label:String)->void:
	notes.append(label)
	print("NOTE ",label)

func section(title:String)->void:
	print("── ",title)

# ---------- 帧驱动 ----------
func frames(n:int)->void:
	for i in n:await process_frame

func advance(sec:float)->void:
	var left:=sec
	while left>0.00001:
		app._process(minf(left,STEP))
		left-=STEP
	await frames(1)

## 逐步推进，返回 portrait 首次开始的秒数；窗口内没出现返回 -1。
func wait_portrait(limit:float)->float:
	var t:=0.
	while t<limit:
		app._process(STEP)
		t+=STEP
		if str(m.current.get("kind",""))=="portrait":return t
	return -1.0

# ---------- 场景夹具 ----------
## 五只停在同区可见位置：Banban 邻 Bibi（优先位），全员在领队 2.94 米圈内。
func place_all()->void:
	var spots:={0:SPAWN+Vector2(0,.5),3:SPAWN+Vector2(-.4,.1),2:SPAWN+Vector2(.6,.2),
		1:SPAWN+Vector2(-1.6,1.4),4:SPAWN+Vector2(1.7,1.2)}
	app.interrupt_moment()
	app.held.clear()
	app.ui.visible=true
	if app.ui.expanded:app.ui.toggle_menu()
	if app.ui.page!="":app.ui.show_page("")
	s.cancel()
	s.select(0)
	for i in 5:
		s.clear(i)
		s.people[i].zone=0
		s.people[i].p=spots[i]
		s.people[i].face=0.
		s.people[i].moving=false
	s.teams=[[0,1,2,3,4]]
	s.select(0)
	m.delay=9999.
	m.quiet=0.
	settle()

func settle()->void:
	app._update_view()
	app.ui.render()
	advance(.2)

# ---------- 不变量 ----------
func tasks_all()->Array:
	var out:=[]
	for i in 5:out.append(int(s.people[i].tasks.size()))
	return out

func snapshot()->Dictionary:
	return {"bag":s.bag.dump(),"money":int(s.bag.money),"book":s.book.duplicate(true),
		"photos":s.days.photos.duplicate(true),"stamps":int(s.days.stamps),"wave":int(s.days.wave),
		"cam":app.camera.global_transform,"tasks":tasks_all(),"teams":s.teams.duplicate(true),
		"film":int(s.bag.quantity(3,"胶卷"))}

func unchanged(snap:Dictionary,label:String)->void:
	check(snap.bag==s.bag.dump() and int(s.bag.money)==snap.money,"%s：背包与钱不动"%label)
	check(int(s.bag.quantity(3,"胶卷"))==snap.film,"%s：不扣胶卷"%label)
	check(s.book==snap.book,"%s：不写手帐相册记录"%label)
	check(s.days.photos==snap.photos and int(s.days.stamps)==snap.stamps and int(s.days.wave)==snap.wave,
		"%s：不写相册照片与印章"%label)
	check(app.camera.global_transform==snap.cam,"%s：不动镜头"%label)
	check(tasks_all()==snap.tasks,"%s：任务不动"%label)
	check(s.teams==snap.teams,"%s：队伍不动"%label)

# ---------- 主流程 ----------
func run():
	app=load("res://snow_street/life.tscn").instantiate()
	root.add_child(app)
	app.set_process(false)
	app.user_save=SLOT
	s=app.sim
	art=app.art
	m=art.moments
	app.ui.motion_off=true
	app.tick(0.)
	await frames(3)
	section("S0 · 开机与契约预检")
	check(m.has_method("notice_photo"),"契约接口 art.moments.notice_photo 在位")
	place_all()
	var walk:=true
	for i in 5:
		walk=walk and s.nav.allows(0,s.people[i].p)
	if not guard(walk,"夹具：五个站位都可站"):
		quit(2)
		return

	s1_control()
	await s2_positive()
	await s3_cooldown()
	await s4_no_stack()
	await s4_blockers()
	await s5_no_replay()
	summary()
	app.queue_free()
	await frames(2)
	quit(1 if bad else 0)

# ---------- S1 控制组：不通知必不触发 ----------
func s1_control()->void:
	section("S1 · 控制组（两层）")
	place_all()
	m.delay=9999.
	advance(6.0)
	check(m.current.is_empty(),"控制组A：隔离自然池，静置 6 秒无 portrait")
	m.delay=9.
	m.quiet=0.
	advance(LAT_MAX)
	check(m.current.is_empty(),"控制组B：自然延迟 9 秒起，%.1f 秒静置无 portrait"%LAT_MAX)
	m.delay=9999.

# ---------- S2 肯定：通知 → 静置 3–5 秒一次 portrait ----------
func s2_positive()->void:
	section("S2 · 通知触发 portrait")
	place_all()
	s.bag._add(3,"胶卷",1)
	var snap:=snapshot()
	m.notice_photo(app)
	var lat:float=wait_portrait(LAT_MAX+1.)
	if not check(lat>=LAT_MIN and lat<=LAT_MAX,"通知后静置 %.1f–%.1f 秒出现 portrait（实测 %.2f 秒）"%[LAT_MIN,LAT_MAX,lat]):
		if lat<0:note("窗口内未出现；当前 current=%s pending=%s"%[str(m.current),str(m.pending)])
	if check(str(m.current.get("kind",""))=="portrait" and int(m.current.get("lead",-1))==3,"Banban 领现有 portrait"):
		check(int(m.current.get("friend",-1))==2,"优先 Bibi（实测 friend=%d）"%int(m.current.get("friend",-1)))
		check(str(m.current.get("item",""))=="胶卷" and int(m.current.get("owner",-1))==3,"随身胶卷走既有胶卷变体且只读")
	var len:float=float(m.current.get("length",0.))
	advance(len+.5)
	check(m.current.is_empty(),"portrait 按时长收场")
	advance(1.0)
	check(m.current.is_empty(),"收场后不立即再来")
	unchanged(snap,"通知链路")
	place_all()

# ---------- S3 冷却：重复通知不连拍，冷却过期可再来 ----------
func s3_cooldown()->void:
	section("S3 · 重复通知冷却")
	m.notice_photo(app)
	advance(LAT_MAX+.5)
	check(m.current.is_empty(),"重复通知：%.1f 秒内不连拍"%LAT_MAX)
	var t:=0.
	var re:=0.
	while t<60.:
		app._process(STEP)
		t+=STEP
		if str(m.current.get("kind",""))=="portrait":
			re=t
			break
	await frames(1)
	if check(re>0. and re<=15.,"冷却过期后可再来（距二次通知实测 %.1f 秒）"%re):
		var len:float=float(m.current.get("length",0.))
		advance(len+.5)
		check(m.current.is_empty(),"二次 portrait 收场")
	else:
		note("重复通知 15 秒内未再起演：pending=%s photo_cool=%.2f"%[str(m.pending),m.photo_cool])
	place_all()

# ---------- S3b 重复通知不叠加，以最后一次为准 ----------
func s4_no_stack()->void:
	section("S3b · 重复通知不叠加")
	place_all()
	advance(9.5)
	m.notice_photo(app)
	advance(1.0)
	check(m.pending.is_empty()==false and m.current.is_empty(),"首次通知挂起等待中")
	m.notice_photo(app)
	var lat:float=wait_portrait(LAT_MAX+1.)
	if check(lat>=LAT_MIN and lat<=LAT_MAX,"重复通知以最后一次重挂静置（实测 %.2f 秒）"%lat):
		advance(float(m.current.get("length",0.))+.5)
		check(m.current.is_empty(),"仅一次 portrait 收场")
	advance(1.0)
	check(m.current.is_empty(),"没有叠加的第二场")
	place_all()

# ---------- S4 阻断：分队/切区/忙碌/菜单 时通知不触发 ----------
func s4_blockers()->void:
	section("S4 · 阻断矩阵")
	var plans:={
		"分队":func():s.detach(3),
		"切区":func():
			s.people[0].zone=1
			s.people[0].p=Vector2(6.,5.),
		"忙碌":func():
			s.people[3].busy="看绘本"
			s.people[3].remaining=99.,
		"菜单":func():app.ui.show_page("背包"),
	}
	for state in plans:
		place_all()
		plans[state].call()
		m.notice_photo(app)
		advance(LAT_MAX+.5)
		check(m.current.is_empty(),"阻断 · %s：通知不触发"%state)
		place_all()

# ---------- S5 不重放：进行中遇状态收场，事后不重放 ----------
func s5_no_replay()->void:
	section("S5 · 不重放矩阵")
	var plans:={
		"分队":func():s.detach(3),
		"切区":func():
			s.people[0].zone=1
			s.people[0].p=Vector2(6.,5.),
		"远离":func():s.people[2].p=SPAWN+Vector2(4.,0.),
		"走开":func():
			s.queue(2,0,SPAWN+Vector2(4.5,0.),"走开")
			s.queue(3,0,SPAWN+Vector2(4.5,1.2),"走开"),
		"忙碌":func():
			s.people[3].busy="看绘本"
			s.people[3].remaining=99.,
		"换人":func():app.set_hero(4),
		"菜单":func():app.ui.show_page("背包"),
		"读档reset":func():m.reset(),
	}
	for state in plans:
		place_all()
		m.notice_photo(app)
		var lat:float=wait_portrait(LAT_MAX+1.)
		if not guard(lat>0.,"S5 %s：portrait 先行出现（实测 %.2f 秒）"%[state,lat]):
			place_all()
			continue
		plans[state].call()
		advance(.4)
		check(m.current.is_empty(),"进行中遇 %s 立即收场"%state)
		place_all()
		advance(LAT_MAX+.5)
		check(m.current.is_empty() and not m.petting,"%s 之后不重放"%state)
	# reset 清冷却：reset 后再通知应能正常起演
	place_all()
	m.notice_photo(app)
	var lat:float=wait_portrait(LAT_MAX+1.)
	check(lat>0.,"读档 reset 清冷却：再次通知照常起演（实测 %.2f 秒）"%lat)
	if lat>0:
		advance(float(m.current.get("length",0.))+.5)
	place_all()

func summary()->void:
	var line:="Photo reply: %d checks, %d failures, %d fixture-skips"%[checks,bad,skipped]
	print(line)
	for item in notes:print("NOTE-记录: ",item)
	print("未测项: take_photo 成功路径的真实接线（无头不渲染拍照，直调契约覆盖不到调用点条件）")
	print("未测项: 真机/真渲染下的拍照成功通知表现")
	var f:=FileAccess.open(OUT_DIR+"snow_photo_reply_result.txt",FileAccess.WRITE)
	if f:
		f.store_line("life.tscn · notice_photo 契约 · %s"%Time.get_datetime_string_from_system())
		f.store_line("user:// = %s"%OS.get_user_data_dir())
		f.store_line("godot %s"%Engine.get_version_info().string)
		f.store_line(line)
		for item in notes:f.store_line("NOTE-记录: "+item)
		f.store_line("未测项: take_photo 成功路径的真实接线（无头不渲染拍照，直调契约覆盖不到调用点条件）")
		f.store_line("未测项: 真机/真渲染下的拍照成功通知表现")
		f.close()
